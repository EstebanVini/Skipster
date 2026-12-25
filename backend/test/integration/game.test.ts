/**
 * Integración real (requiere `docker compose up -d` y backend/.env): HTTP + Socket.IO + PG + Mongo + Redis.
 * 1 host + 2 equipos juegan una partida completa; se verifica que ningún equipo reciba la canción activa.
 */
import assert from "node:assert/strict";
import type { AddressInfo } from "node:net";
import { after, before, test } from "node:test";
import { io as connect, type Socket } from "socket.io-client";
import { buildApp } from "../../src/app.js";
import { connectAll, disconnectAll, prisma, redis } from "../../src/config/db.js";
import { settingsSchema } from "../../src/modules/game/contract.js";
import { isSlotCorrect } from "../../src/modules/game/engine.js";
import { createMatch, ensureMatchIndexes, findMatch, matches } from "../../src/modules/game/match.model.js";
import type { HostView, TeamView } from "../../src/modules/game/sanitize.js";

const PLAYLIST = "ITEST0skipster";
const YEARS = [1965, 1978, 1984, 1991, 1999, 2004, 2012, 2020];
let base = "";
let built: Awaited<ReturnType<typeof buildApp>>;
const sockets: Socket[] = [];

before(async () => {
  await connectAll();
  await ensureMatchIndexes();
  await redis.del("ratelimit:rooms:127.0.0.1", "ratelimit:roomget:127.0.0.1", "ratelimit:join:127.0.0.1", "ratelimit:join:::ffff:127.0.0.1");
  await prisma.playlist.upsert({ where: { id: PLAYLIST }, create: { id: PLAYLIST, name: "Test", trackCount: YEARS.length }, update: {} });
  for (const [i, year] of YEARS.entries()) {
    const spotifyId = `ITEST0track${i}`;
    const data = { title: `T${i}`, artist: `A${i}`, album: `Album${i}`, releaseYear: year, isPlayable: true, enrichmentSource: "manual" };
    await prisma.track.upsert({ where: { spotifyId }, create: { spotifyId, ...data }, update: data });
    await prisma.playlistTrack.upsert({
      where: { playlistId_trackSpotifyId: { playlistId: PLAYLIST, trackSpotifyId: spotifyId } },
      create: { playlistId: PLAYLIST, trackSpotifyId: spotifyId },
      update: {},
    });
  }
  built = await buildApp();
  await built.app.listen({ port: 0, host: "127.0.0.1" });
  base = `http://127.0.0.1:${(built.app.server.address() as AddressInfo).port}`;
});

after(async () => {
  for (const s of sockets) s.disconnect();
  await built?.app.close();
  await prisma.track.deleteMany({ where: { spotifyId: { startsWith: "ITEST0" } } });
  await prisma.playlist.deleteMany({ where: { id: PLAYLIST } });
  await matches().deleteMany({ "teams.name": { $regex: "^ITEST" } });
  await disconnectAll();
});

async function client() {
  const s = connect(base, { transports: ["websocket"], forceNew: true });
  sockets.push(s);
  await new Promise<void>((res, rej) => s.once("connect", res).once("connect_error", rej));
  return s;
}

/** Último estado recibido por el socket, y espera por uno que cumpla `pred`. */
function track<T>(s: Socket, event: string) {
  let last: T | undefined;
  const waiters: [(v: T) => boolean, (v: T) => void][] = [];
  s.on(event, (v: T) => {
    last = v;
    for (const w of [...waiters]) if (w[0](v)) (waiters.splice(waiters.indexOf(w), 1), w[1](v));
  });
  return {
    get last() {
      return last;
    },
    until: (pred: (v: T) => boolean) =>
      new Promise<T>((res, rej) => {
        if (last && pred(last)) return res(last);
        const t = setTimeout(() => rej(new Error(`timeout esperando ${event}`)), 8_000);
        waiters.push([pred, (v) => (clearTimeout(t), res(v))]);
      }),
  };
}

const ack = (s: Socket, event: string, payload: unknown) =>
  s.timeout(5_000).emitWithAck(event, payload) as Promise<{ ok: boolean; code?: string; teamId?: string; reconnectToken?: string }>;

test("HTTP: crear y consultar sala, validación de import", async () => {
  const res = await fetch(`${base}/api/rooms`, { method: "POST", headers: { "content-type": "application/json" }, body: "{}" });
  assert.equal(res.status, 201);
  const room = (await res.json()) as { roomCode: string; hostToken: string; inviteUrl: string };
  assert.match(room.roomCode, /^SKP-\d{4}$/);
  assert.ok(room.inviteUrl.endsWith(`/join/${room.roomCode}`));
  const get = (await (await fetch(`${base}/api/rooms/${room.roomCode}`)).json()) as { joinable: boolean };
  assert.equal(get.joinable, true);
  assert.equal((await fetch(`${base}/api/rooms/SKP-0000`)).status, 404);
  assert.equal((await fetch(`${base}/api/rooms/../../etc`)).status, 404);

  const bad = await fetch(`${base}/api/playlists/import`, {
    method: "POST",
    headers: { "content-type": "application/json" },
    body: JSON.stringify({ url: "https://evil.com/playlist/abc" }),
  });
  assert.equal(bad.status, 400);
  assert.equal(((await bad.json()) as { error: { code: string } }).error.code, "INVALID_PLAYLIST_URL");
  const health = (await (await fetch(`${base}/health`)).json()) as Record<string, string>;
  assert.deepEqual(health, { pg: "ok", mongo: "ok", redis: "ok" });
});

test("Socket.IO: partida completa 1 host + 2 equipos sin fugas", async () => {
  const res = await fetch(`${base}/api/rooms`, {
    method: "POST",
    headers: { "content-type": "application/json" },
    // 100 (Sí) + 50 (bono) = objetivo: la partida termina al calificar el bono, sin esperar al siguiente turno.
    body: JSON.stringify({ settings: { targetPoints: 150, initialCards: 1, winCondition: "POINTS" } }),
  });
  const { roomCode, hostToken } = (await res.json()) as { roomCode: string; hostToken: string };

  const host = await client();
  const hostState = track<HostView>(host, "room:state_host");
  assert.equal((await ack(host, "room:join_host", { roomCode, hostToken: crypto.randomUUID() })).code, "UNAUTHORIZED");
  assert.equal((await ack(host, "room:join_host", { roomCode, hostToken })).ok, true);

  const teams = await Promise.all(
    ["ITEST Rojo", "ITEST Azul"].map(async (teamName) => {
      const s = await client();
      const state = track<TeamView>(s, "room:state_team");
      const leaks: string[] = [];
      s.on("room:state_team", (v: TeamView) => {
        const revealed = v.status === "TURN_SUMMARY" || v.status === "GAME_OVER";
        if (!revealed && v.currentTurn?.track) leaks.push(v.status);
      });
      const r = await ack(s, "room:join_team", { roomCode, teamName });
      assert.equal(r.ok, true);
      await ack(s, "lobby:update_team", { roomCode, players: [{ name: "Ana", playlistIds: [PLAYLIST] }] });
      assert.equal((await ack(s, "lobby:toggle_ready", { roomCode, isReady: true })).ok, true);
      return { s, state, leaks, teamId: r.teamId!, token: r.reconnectToken! };
    }),
  );
  const [red, blue] = teams as [(typeof teams)[0], (typeof teams)[0]];

  // Un equipo no puede ejecutar acciones de host.
  assert.equal((await ack(red.s, "game:start", { roomCode })).code, "FORBIDDEN");
  assert.equal((await ack(host, "game:start", { roomCode })).ok, true);

  let h = await hostState.until((v) => v.status === "TURN_AUDIO_PLAYBACK");
  const active = h.currentTurn!.activeTeamId === red.teamId ? red : blue;
  const idle = active === red ? blue : red;

  // Solo el equipo activo puede actuar.
  assert.equal((await ack(idle.s, "team:use_skip", { roomCode })).code, "NOT_YOUR_TURN");
  // Sin fichas no hay skip (ya no se paga con puntos).
  assert.equal((await ack(active.s, "team:use_skip", { roomCode })).code, "NO_SKIPS");

  // Playlists en plena partida: solo el host; el mazo se rearma sin las ya jugadas y nunca queda vacío.
  const remaining = h.deckRemaining;
  const none = { roomCode, teamId: red.teamId, players: [] };
  assert.equal((await ack(red.s, "host:update_team", none)).code, "FORBIDDEN");
  assert.equal((await ack(host, "host:update_team", none)).ok, true);
  h = await hostState.until((v) => v.teams.find((t) => t.teamId === red.teamId)!.players.length === 0);
  assert.equal(h.deckRemaining, remaining); // Azul aporta la misma playlist
  assert.equal((await ack(host, "host:update_team", { ...none, teamId: blue.teamId })).code, "NOT_ENOUGH_TRACKS");
  assert.equal((await ack(host, "host:update_team", { ...none, players: [{ name: "Ana", playlistIds: [PLAYLIST] }] })).ok, true);

  await ack(host, "host:embed_closed", { roomCode });
  h = await hostState.until((v) => v.status === "TURN_GUESSING_TIMER");
  // Recorrido guiado (activo por defecto): en la primera ronda el timer espera a host:start_timer.
  assert.equal(h.currentTurn!.timerEndsAt, null);
  assert.equal((await ack(red.s, "host:start_timer", { roomCode })).code, "FORBIDDEN");
  assert.equal((await ack(host, "host:start_timer", { roomCode })).ok, true);
  h = await hostState.until((v) => v.currentTurn?.timerEndsAt != null);
  assert.ok(h.currentTurn!.timerEndsAt! > Date.now());

  const tl = h.teams.find((t) => t.teamId === active.teamId)!.timeline;
  const slot = [...Array(tl.length + 1).keys()].find((i) => isSlotCorrect(tl, i, h.currentTurn!.track!.releaseYear))!;
  // select_slot antes de calificar: el estado aún es TURN_GUESSING_TIMER.
  assert.equal((await ack(active.s, "team:select_slot", { roomCode, slotIndex: slot })).code, "INVALID_STATE");
  assert.equal((await ack(host, "host:grade_turn", { roomCode, grade: "YES" })).ok, true);
  h = await hostState.until((v) => v.status === "TEAM_PLACEMENT");
  assert.equal(h.currentTurn!.timerEndsAt, null);
  assert.equal(h.currentTurn!.hostGrade, "YES");
  assert.equal((await ack(active.s, "team:select_slot", { roomCode, slotIndex: slot })).ok, true);
  const bonus = await active.state.until((v) => v.status === "BONUS_DECISION");
  assert.equal(bonus.currentTurn!.track, null);

  // Reconexión con token a mitad del turno: recupera su sesión y el socket viejo queda fuera.
  const replaced = new Promise<{ code: string }>((r) => active.s.once("room:error", r));
  const again = await client();
  const againState = track<TeamView>(again, "room:state_team");
  const re = await ack(again, "room:join_team", { roomCode, reconnectToken: active.token });
  assert.equal(re.teamId, active.teamId);
  assert.equal((await replaced).code, "SESSION_REPLACED");
  assert.equal((await ack(again, "room:join_team", { roomCode, reconnectToken: crypto.randomUUID(), teamName: "x" })).code, "INVALID_TOKEN");
  assert.equal((await againState.until((v) => v.status === "BONUS_DECISION")).myTeamId, active.teamId);
  await ack(again, "team:bonus_decision", { roomCode, attemptBonus: true });
  await ack(host, "host:grade_bonus", { roomCode, approved: true });

  const over = await idle.state.until((v) => v.status === "GAME_OVER");
  assert.ok(over.currentTurn!.track, "la canción se revela al terminar");
  assert.equal(over.teams.find((t) => t.teamId === active.teamId)!.score, 150);
  assert.deepEqual(over.winnerTeamIds, [active.teamId]);
  assert.equal((await ack(host, "host:next_turn", { roomCode })).code, "INVALID_STATE");
  assert.deepEqual([...red.leaks, ...blue.leaks], []);
});

test("host expulsa equipo en el lobby y el socket expulsado queda fuera", async () => {
  const res = await fetch(`${base}/api/rooms`, { method: "POST", headers: { "content-type": "application/json" }, body: "{}" });
  const { roomCode, hostToken } = (await res.json()) as { roomCode: string; hostToken: string };
  const host = await client();
  const hostState = track<HostView>(host, "room:state_host");
  await ack(host, "room:join_host", { roomCode, hostToken });
  const intruder = await client();
  const { teamId } = await ack(intruder, "room:join_team", { roomCode, teamName: "ITEST intruso" });
  await hostState.until((v) => v.teams.length === 1);
  const kicked = new Promise<void>((r) => intruder.once("disconnect", () => r()));
  assert.equal((await ack(host, "host:kick_team", { roomCode, teamId })).ok, true);
  await kicked;
  assert.equal((await hostState.until((v) => v.teams.length === 0)).teams.length, 0);
});

test("app.close() no se cuelga con clientes conectados", async () => {
  const extra = await buildApp();
  await extra.app.listen({ port: 0, host: "127.0.0.1" });
  const url = `http://127.0.0.1:${(extra.app.server.address() as AddressInfo).port}`;
  const s = connect(url, { transports: ["websocket"], forceNew: true, reconnection: false });
  await new Promise<void>((r) => s.once("connect", () => r()));
  const started = Date.now();
  await extra.app.close();
  assert.ok(Date.now() - started < 2_000);
  s.disconnect();
});

test("timer autoritativo: se re-arma al reiniciar y expira hacia STEAL_WINDOW", async () => {
  const res = await fetch(`${base}/api/rooms`, { method: "POST", headers: { "content-type": "application/json" }, body: "{}" });
  const { roomCode } = (await res.json()) as { roomCode: string };
  const card = { spotifyId: "x", title: "x", artist: "x", album: null, releaseYear: 2000, coverUrl: null };
  await matches().updateOne(
    { roomCode },
    {
      $set: {
        status: "TURN_GUESSING_TIMER",
        teams: [0, 1].map((i) => ({
          teamId: `t${i}`, name: `ITEST t${i}`, socketId: null, reconnectToken: crypto.randomUUID(),
          isReady: true, score: 0, skips: 0, skipsUsed: 0, players: [], timeline: [card],
        })),
        currentTurn: {
          turnNumber: 1, activeTeamIndex: 0, track: { ...card, spotifyId: "y", sourcePlaylistOwner: null },
          skipUsed: false, selectedSlotIndex: null, timerEndsAt: new Date(Date.now() + 300),
          hostGrade: null, timelineCorrect: null, bonusAttempted: false, bonusApproved: null,
          stealerTeamId: null, stealApproved: null, stealSlotIndex: null, stealTimelineCorrect: null,
        },
      },
    },
  );
  await built.game.recover();
  await new Promise((r) => setTimeout(r, 800));
  const after = await findMatch(roomCode);
  assert.equal(after?.status, "STEAL_WINDOW");
  assert.equal(after?.currentTurn?.hostGrade, "NO");
  assert.ok(after?.currentTurn?.timerEndsAt, "la ventana de robo trae su cuenta atrás");
});

async function newRoom() {
  const res = await fetch(`${base}/api/rooms`, { method: "POST", headers: { "content-type": "application/json" }, body: "{}" });
  return (await res.json()) as { roomCode: string; hostToken: string };
}

test("host:update_settings valida rol, rango y solo funciona en LOBBY", async () => {
  const { roomCode, hostToken } = await newRoom();
  const host = await client();
  const hostState = track<HostView>(host, "room:state_host");
  await ack(host, "room:join_host", { roomCode, hostToken });
  const team = await client();
  await ack(team, "room:join_team", { roomCode, teamName: "ITEST ajustes" });

  const upd = (settings: unknown, who = host) => ack(who, "host:update_settings", { roomCode, settings });
  assert.equal((await upd({ turnTimerSeconds: 60 }, team)).code, "FORBIDDEN");
  assert.equal((await upd({ turnTimerSeconds: 5 })).code, "INVALID_INPUT");
  assert.equal((await upd({ turnTimerSeconds: 301 })).code, "INVALID_INPUT");
  assert.equal((await upd({ turnTimerSeconds: 45.5 })).code, "INVALID_INPUT");
  assert.equal((await upd({ gameMode: "NOPE" })).code, "INVALID_INPUT");
  assert.equal((await upd({ initialCards: 3, targetTimelineLength: 2 })).code, "INVALID_INPUT");
  assert.equal((await ack(host, "host:update_settings", { roomCode, settings: "x" })).code, "INVALID_INPUT");
  assert.equal((await upd({ turnTimerSeconds: 60, gameMode: "TRIVIA", deckMode: "OWN", winCondition: "POINTS", targetPoints: 500 })).ok, true);
  const st = (await hostState.until((v) => v.settings.turnTimerSeconds === 60)).settings;
  assert.deepEqual([st.gameMode, st.deckMode, st.winCondition, st.targetPoints, st.pointsExact], ["TRIVIA", "OWN", "POINTS", 500, 100]);
  assert.equal((await upd({ targetPoints: 900 })).ok, true); // fusiona: lo demás se conserva
  assert.equal((await findMatch(roomCode))?.settings.turnTimerSeconds, 60);
  assert.equal((await findMatch(roomCode))?.settings.targetPoints, 900);

  await matches().updateOne({ roomCode }, { $set: { status: "TURN_SUMMARY" } });
  assert.equal((await ack(host, "host:update_settings", { roomCode, settings: { turnTimerSeconds: 90 } })).code, "INVALID_STATE");
  assert.equal((await findMatch(roomCode))?.settings.turnTimerSeconds, 60);
  await matches().deleteOne({ roomCode });
});

test("host:cancel_room borra la sala, avisa a los equipos y desconecta", async () => {
  const { roomCode, hostToken } = await newRoom();
  const host = await client();
  await ack(host, "room:join_host", { roomCode, hostToken });
  const team = await client();
  await ack(team, "room:join_team", { roomCode, teamName: "ITEST cancelada" });

  assert.equal((await ack(team, "host:cancel_room", { roomCode })).code, "FORBIDDEN");
  const error = new Promise<{ code: string; message: string }>((r) => team.once("room:error", r));
  const gone = new Promise<void>((r) => team.once("disconnect", () => r()));
  assert.equal((await ack(host, "host:cancel_room", { roomCode })).ok, true);
  assert.deepEqual(await error, { code: "ROOM_CANCELLED", message: "El host canceló la sala" });
  await gone;
  assert.equal(await findMatch(roomCode), null);
  assert.equal((await fetch(`${base}/api/rooms/${roomCode}`)).status, 404);
});

test("sala sin actividad 15 min: el barrido la borra y avisa a host y equipos", async () => {
  // Directo en Mongo: POST /api/rooms tiene tope de 10 por minuto y los demás tests ya lo usan.
  const { roomCode, hostToken } = await createMatch(settingsSchema.parse({}));
  const host = await client();
  await ack(host, "room:join_host", { roomCode, hostToken });
  const team = await client();
  await ack(team, "room:join_team", { roomCode, teamName: "ITEST inactiva" });
  const fresh = await createMatch(settingsSchema.parse({}));

  const errors = [host, team].map((s) => new Promise<{ code: string; message: string }>((r) => s.once("room:error", r)));
  const gone = [host, team].map((s) => new Promise<void>((r) => s.once("disconnect", () => r())));
  await matches().updateOne({ roomCode }, { $set: { updatedAt: new Date(Date.now() - 16 * 60_000) } });
  await built.game.sweepIdle();
  for (const e of await Promise.all(errors)) assert.deepEqual(e, { code: "ROOM_CANCELLED", message: "La sala se canceló por inactividad" });
  await Promise.all(gone);
  assert.equal(await findMatch(roomCode), null);
  assert.notEqual(await findMatch(fresh.roomCode), null, "una sala reciente no se toca");
  await matches().deleteOne({ roomCode: fresh.roomCode });
});

// Una sola sala para ambos casos: POST /api/rooms tiene tope de 10/min por IP.
test("lobby:rename_team (solo el propio equipo, sin choques) y host:cancel_room con la partida iniciada", async () => {
  const { roomCode, hostToken } = await newRoom();
  const host = await client();
  const hostState = track<HostView>(host, "room:state_host");
  await ack(host, "room:join_host", { roomCode, hostToken });
  const [a, b] = [await client(), await client()];
  await ack(a, "room:join_team", { roomCode, teamName: "ITEST Uno" });
  const { teamId: bId } = await ack(b, "room:join_team", { roomCode, teamName: "ITEST Dos" });
  assert.equal((await ack(a, "lobby:rename_team", { roomCode, teamName: "ITEST Rockeros" })).ok, true);
  assert.equal((await ack(b, "lobby:rename_team", { roomCode, teamName: "itest rockeros" })).code, "NAME_TAKEN");
  assert.equal((await ack(a, "lobby:rename_team", { roomCode, teamId: bId, teamName: "ITEST Hack" })).code, "FORBIDDEN");
  assert.equal((await ack(a, "lobby:rename_team", { roomCode, teamName: " " })).code, "INVALID_INPUT");
  const h = await hostState.until((v) => v.teams.some((t) => t.name === "ITEST Rockeros"));
  assert.deepEqual(h.teams.map((t) => t.name), ["ITEST Rockeros", "ITEST Dos"]);

  await matches().updateOne({ roomCode }, { $set: { status: "TURN_SUMMARY" } });
  const notice = new Promise<{ code: string }>((r) => b.once("room:error", r));
  assert.equal((await ack(a, "host:cancel_room", { roomCode })).code, "FORBIDDEN");
  assert.equal((await ack(host, "host:cancel_room", { roomCode })).ok, true);
  assert.equal((await notice).code, "ROOM_CANCELLED");
  assert.equal(await findMatch(roomCode), null);
});

test("Socket.IO: robo tras NO del host, sin fugas de la canción", async () => {
  const { roomCode, hostToken } = await newRoom();
  const host = await client();
  const hostState = track<HostView>(host, "room:state_host");
  await ack(host, "room:join_host", { roomCode, hostToken });
  const teams = await Promise.all(
    ["ITEST Robo1", "ITEST Robo2"].map(async (teamName) => {
      const s = await client();
      const state = track<TeamView>(s, "room:state_team");
      const leaks: string[] = [];
      s.on("room:state_team", (v: TeamView) => {
        if (v.status !== "TURN_SUMMARY" && v.status !== "GAME_OVER" && v.currentTurn?.track) leaks.push(v.status);
      });
      const r = await ack(s, "room:join_team", { roomCode, teamName });
      await ack(s, "lobby:update_team", { roomCode, players: [{ name: "Ana", playlistIds: [PLAYLIST] }] });
      await ack(s, "lobby:toggle_ready", { roomCode, isReady: true });
      return { s, state, leaks, teamId: r.teamId! };
    }),
  );
  assert.equal((await ack(host, "game:start", { roomCode })).ok, true);
  let h = await hostState.until((v) => v.status === "TURN_AUDIO_PLAYBACK");
  const active = h.currentTurn!.activeTeamId === teams[0]!.teamId ? teams[0]! : teams[1]!;
  const thief = active === teams[0] ? teams[1]! : teams[0]!;
  await ack(host, "host:embed_closed", { roomCode });
  await hostState.until((v) => v.status === "TURN_GUESSING_TIMER");
  assert.equal((await ack(host, "host:grade_turn", { roomCode, grade: "NO" })).ok, true);
  const win = await thief.state.until((v) => v.status === "STEAL_WINDOW");
  assert.equal(win.currentTurn!.track, null);
  assert.equal((await ack(active.s, "team:steal", { roomCode })).code, "CANNOT_STEAL");
  assert.equal((await ack(host, "team:steal", { roomCode })).code, "FORBIDDEN");
  assert.equal((await ack(thief.s, "team:steal", { roomCode })).code, "NO_SKIPS");
  await matches().updateOne({ roomCode, "teams.teamId": thief.teamId }, { $set: { "teams.$.skips": 1 } });
  assert.equal((await ack(thief.s, "team:steal", { roomCode })).ok, true);
  assert.equal((await ack(thief.s, "team:steal", { roomCode })).code, "INVALID_STATE");
  h = await hostState.until((v) => v.status === "HOST_STEAL_GRADING");
  assert.equal(h.currentTurn!.stealerTeamId, thief.teamId);
  assert.equal((await ack(thief.s, "host:grade_steal", { roomCode, approved: true })).code, "FORBIDDEN");
  assert.equal((await ack(host, "host:grade_steal", { roomCode, approved: true })).ok, true);
  // Línea vacía del ladrón: la carta se coloca sola, sin STEAL_PLACEMENT.
  const summary = await thief.state.until((v) => v.status === "TURN_SUMMARY");
  assert.equal(summary.currentTurn!.stealTimelineCorrect, true);
  assert.equal(summary.teams.find((t) => t.teamId === thief.teamId)!.score, 50);
  assert.ok(summary.currentTurn!.track);
  assert.deepEqual([...teams[0]!.leaks, ...teams[1]!.leaks], []);
});

test("join_team sin nombre asigna Equipo N y GET devuelve nextTeamName", async () => {
  const { roomCode, hostToken } = await newRoom();
  const get = async () => ((await (await fetch(`${base}/api/rooms/${roomCode}`)).json()) as { nextTeamName: string }).nextTeamName;
  assert.equal(await get(), "Equipo 1");
  const host = await client();
  const hostState = track<HostView>(host, "room:state_host");
  await ack(host, "room:join_host", { roomCode, hostToken });
  assert.equal((await ack(await client(), "room:join_team", { roomCode })).ok, true);
  assert.equal(await get(), "Equipo 2");
  assert.equal((await ack(await client(), "room:join_team", { roomCode })).ok, true);
  assert.deepEqual((await hostState.until((v) => v.teams.length === 2)).teams.map((t) => t.name), ["Equipo 1", "Equipo 2"]);
  await matches().deleteOne({ roomCode });
});

test("Socket.IO: Trivia con buzz, ventana de robo, robo colocado solo y expiración automática", async () => {
  const { roomCode, hostToken } = await newRoom();
  const host = await client();
  const hostState = track<HostView>(host, "room:state_host");
  await ack(host, "room:join_host", { roomCode, hostToken });
  assert.equal((await ack(host, "host:update_settings", { roomCode, settings: { gameMode: "TRIVIA", guidedTour: false } })).ok, true);
  const teams = await Promise.all(
    [1, 2].map(async (n) => {
      const s = await client();
      const state = track<TeamView>(s, "room:state_team");
      const leaks: string[] = [];
      s.on("room:state_team", (v: TeamView) => {
        if (v.status !== "TURN_SUMMARY" && v.status !== "GAME_OVER" && v.currentTurn?.track) leaks.push(v.status);
        if (JSON.stringify(v).includes("ownerTeamIds")) leaks.push("ownerTeamIds");
      });
      const r = await ack(s, "room:join_team", { roomCode, teamName: `ITEST Trivia${n}` });
      await ack(s, "lobby:update_team", { roomCode, players: [{ name: "Ana", playlistIds: [PLAYLIST] }] });
      await ack(s, "lobby:toggle_ready", { roomCode, isReady: true });
      return { s, state, leaks, teamId: r.teamId! };
    }),
  );
  const [a, b] = teams as [(typeof teams)[0], (typeof teams)[0]];
  assert.equal((await ack(host, "game:start", { roomCode })).ok, true);
  let h = await hostState.until((v) => v.status === "TURN_AUDIO_PLAYBACK");
  assert.equal(h.currentTurn!.activeTeamId, null);
  assert.equal((await ack(host, "team:buzz", { roomCode })).code, "FORBIDDEN");

  // El audio se cierra sin buzz → TRIVIA_BUZZ; el primero en pulsar toma el turno.
  await ack(host, "host:embed_closed", { roomCode });
  await hostState.until((v) => v.status === "TRIVIA_BUZZ");
  assert.equal((await ack(a.s, "team:buzz", { roomCode })).ok, true);
  assert.equal((await ack(b.s, "team:buzz", { roomCode })).code, "INVALID_STATE");
  h = await hostState.until((v) => v.status === "TURN_GUESSING_TIMER");
  assert.equal(h.currentTurn!.activeTeamId, a.teamId);
  assert.ok(h.currentTurn!.timerEndsAt! > Date.now());

  // NO del host: A pierde 25, abre la ventana de 5 s; B roba, se aprueba y coloca.
  await ack(host, "host:grade_turn", { roomCode, grade: "NO" });
  h = await hostState.until((v) => v.status === "STEAL_WINDOW");
  assert.equal(h.teams.find((t) => t.teamId === a.teamId)!.score, -25);
  const left = h.currentTurn!.timerEndsAt! - Date.now();
  assert.ok(left > 3_000 && left <= 5_000, `ventana ${left}`);
  await matches().updateOne({ roomCode, "teams.teamId": b.teamId }, { $set: { "teams.$.skips": 1 } });
  assert.equal((await ack(b.s, "team:steal", { roomCode })).ok, true);
  h = await hostState.until((v) => v.status === "HOST_STEAL_GRADING");
  assert.equal(h.currentTurn!.timerEndsAt, null);
  const year = h.currentTurn!.track!.releaseYear;
  await ack(host, "host:grade_steal", { roomCode, approved: true });
  // Línea vacía: la carta robada se coloca sola en el hueco 0.
  const summary = await b.state.until((v) => v.status === "TURN_SUMMARY");
  const bt = summary.teams.find((t) => t.teamId === b.teamId)!;
  assert.equal(bt.skips, 1);
  assert.deepEqual(bt.timeline.map((c) => c.releaseYear), [year]);
  assert.equal(bt.score, 50);
  assert.equal(summary.currentTurn!.stealTimelineCorrect, true);
  await ack(host, "host:next_turn", { roomCode });
  await hostState.until((v) => v.status === "TURN_AUDIO_PLAYBACK" && v.currentTurn!.turnNumber === 2);

  // Nadie roba: la ventana vence sola (~5 s) y pasa al turno 3.
  await ack(host, "host:embed_closed", { roomCode });
  await ack(b.s, "team:buzz", { roomCode });
  await hostState.until((v) => v.status === "TURN_GUESSING_TIMER");
  await ack(host, "host:grade_turn", { roomCode, grade: "NO" });
  await hostState.until((v) => v.status === "STEAL_WINDOW");
  h = await hostState.until((v) => v.status === "TURN_AUDIO_PLAYBACK" && v.currentTurn!.turnNumber === 3);
  assert.equal(h.currentTurn!.activeTeamId, null);
  assert.deepEqual([...a.leaks, ...b.leaks], []);
  await matches().deleteOne({ roomCode });
});

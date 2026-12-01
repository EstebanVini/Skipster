import assert from "node:assert/strict";
import { test } from "node:test";
import { apply, isSlotCorrect } from "../src/modules/game/engine.js";
import { lobby, must, started, track } from "./helpers.js";

const card = (y: number) => ({ ...track(String(y), y) });

test("isSlotCorrect: bordes ±∞ e igualdad con cartas adyacentes", () => {
  const tl = [card(1990), card(2000)];
  assert.equal(isSlotCorrect(tl, 0, 1800), true); // antes de la primera
  assert.equal(isSlotCorrect(tl, 0, 1995), false);
  assert.equal(isSlotCorrect(tl, 1, 1995), true); // entre
  assert.equal(isSlotCorrect(tl, 2, 2024), true); // después de la última
  assert.equal(isSlotCorrect(tl, 2, 1999), false);
  // Mismo año que la carta adyacente: ambos lados valen.
  assert.equal(isSlotCorrect(tl, 0, 1990), true);
  assert.equal(isSlotCorrect(tl, 1, 1990), true);
  assert.equal(isSlotCorrect(tl, 1, 2000), true);
  assert.equal(isSlotCorrect(tl, 2, 2000), true);
  assert.equal(isSlotCorrect(tl, 3, 2000), false); // fuera de rango
  assert.equal(isSlotCorrect([], 0, 1500), true);
});

test("lobby: no inicia sin 2 equipos listos, nombres únicos, ready exige playlist", () => {
  let m = lobby();
  m = must(m, { type: "JOIN_TEAM", teamId: "A", name: "Rojo", reconnectToken: "t", socketId: null });
  const dup = apply(m, { type: "JOIN_TEAM", teamId: "B", name: "rojo", reconnectToken: "t2", socketId: null }, new Date());
  assert.equal(dup.ok || dup.code, "NAME_TAKEN");
  const noPl = apply(m, { type: "TOGGLE_READY", teamId: "A", isReady: true }, new Date());
  assert.equal(noPl.ok || noPl.code, "NO_PLAYLISTS");
  const start = apply(m, { type: "START", deck: [track("x", 2000)] }, new Date());
  assert.equal(start.ok || start.code, "NOT_ENOUGH_TEAMS");
});

test("KICK_TEAM solo en LOBBY; settings rechaza initialCards >= targetTimelineLength", async () => {
  let m = lobby();
  m = must(m, { type: "JOIN_TEAM", teamId: "A", name: "Rojo", reconnectToken: "t", socketId: "s" });
  assert.equal(must(m, { type: "KICK_TEAM", teamId: "A" }).teams.length, 0);
  const inGame = apply(started([], track("song", 1995)), { type: "KICK_TEAM", teamId: "A" }, new Date());
  assert.equal(inGame.ok || inGame.code, "INVALID_STATE");
  const { settingsSchema } = await import("../src/modules/game/contract.js");
  assert.equal(settingsSchema.safeParse({ initialCards: 3, targetTimelineLength: 2 }).success, false);
  assert.equal(settingsSchema.safeParse({ initialCards: 1, targetTimelineLength: 2 }).success, true);
});

test("START reparte carta inicial y abre turno 1 del primer equipo", () => {
  const m = started([], track("song", 1995));
  assert.equal(m.status, "TURN_AUDIO_PLAYBACK");
  assert.deepEqual(m.teams.map((t) => t.timeline.map((c) => c.releaseYear)), [[2000], [1990]]);
  assert.equal(m.currentTurn?.activeTeamIndex, 0);
  assert.equal(m.currentTurn?.track?.spotifyId, "song");
  assert.deepEqual(m.deck.usedTrackIds, ["initA", "initB", "song"]);
});

test("turno completo: acierto + Sí → bono aprobado mantiene carta y suma", () => {
  let m = started([track("next", 1980)], track("song", 1995));
  m = must(m, { type: "EMBED_CLOSED" }, new Date(1_000));
  assert.equal(m.status, "TURN_GUESSING_TIMER");
  assert.equal(m.currentTurn?.timerEndsAt?.getTime(), 31_000);
  m = must(m, { type: "GRADE_TURN", grade: "YES" });
  assert.equal(m.status, "TEAM_PLACEMENT");
  assert.equal(m.currentTurn?.timerEndsAt, null);
  m = must(m, { type: "SELECT_SLOT", teamId: "A", slotIndex: 0 });
  assert.equal(m.status, "BONUS_DECISION");
  assert.equal(m.teams[0]!.score, 100);
  assert.deepEqual(m.teams[0]!.timeline.map((c) => c.releaseYear), [1995, 2000]);
  m = must(m, { type: "BONUS_DECISION", teamId: "A", attempt: true });
  m = must(m, { type: "GRADE_BONUS", approved: false });
  assert.equal(m.status, "TURN_SUMMARY");
  assert.equal(m.teams[0]!.score, 75); // 100 - 25
  assert.equal(m.teams[0]!.timeline.length, 2); // el bono fallido no quita la carta
  m = must(m, { type: "NEXT_TURN" });
  assert.equal(m.currentTurn?.activeTeamIndex, 1);
  assert.equal(m.currentTurn?.turnNumber, 2);
  assert.equal(m.currentTurn?.track?.spotifyId, "next");
});

test("puntuación: Parcial +50 sin bono; colocación incorrecta 0, sin carta y abre robo", () => {
  {
    let m = started([], track("song", 2010));
    m = must(m, { type: "EMBED_CLOSED" });
    m = must(m, { type: "GRADE_TURN", grade: "PARTIAL" });
    m = must(m, { type: "SELECT_SLOT", teamId: "A", slotIndex: 1 });
    assert.equal(m.status, "TURN_SUMMARY");
    assert.equal(m.teams[0]!.score, 50);
    assert.equal(m.teams[0]!.timeline.length, 2);
  }
  let m = started([], track("song", 2010));
  m = must(m, { type: "EMBED_CLOSED" });
  m = must(m, { type: "GRADE_TURN", grade: "YES" });
  m = must(m, { type: "SELECT_SLOT", teamId: "A", slotIndex: 0 }); // 2010 antes de 2000: incorrecto
  assert.equal(m.status, "STEAL_WINDOW");
  assert.equal(m.currentTurn?.timelineCorrect, false);
  assert.equal(m.teams[0]!.score, 0);
  assert.equal(m.teams[0]!.timeline.length, 1);
});

test("bonusOnPartial habilita el bono con Parcial", () => {
  let m = started([], track("song", 2010), { bonusOnPartial: true });
  m = must(m, { type: "EMBED_CLOSED" });
  m = must(m, { type: "GRADE_TURN", grade: "PARTIAL" });
  m = must(m, { type: "SELECT_SLOT", teamId: "A", slotIndex: 1 });
  assert.equal(m.status, "BONUS_DECISION");
});

test("skip: resta puntos, cambia canción, máximo 1 por turno, solo el equipo activo", () => {
  let m = started([track("b", 1970), track("a", 1960)], track("song", 1995));
  const other = apply(m, { type: "USE_SKIP", teamId: "B" }, new Date());
  assert.equal(other.ok || other.code, "NOT_YOUR_TURN");
  m = must(m, { type: "EMBED_CLOSED" });
  m = must(m, { type: "USE_SKIP", teamId: "A" });
  assert.equal(m.status, "TURN_AUDIO_PLAYBACK");
  assert.equal(m.currentTurn?.timerEndsAt, null);
  assert.equal(m.currentTurn?.track?.spotifyId, "a");
  assert.equal(m.teams[0]!.score, -25);
  const again = apply(m, { type: "USE_SKIP", teamId: "A" }, new Date());
  assert.equal(again.ok || again.code, "SKIP_USED");
});

test("skip con mazo vacío falla sin cobrar", () => {
  const m = started([], track("song", 1995));
  const r = apply(m, { type: "USE_SKIP", teamId: "A" }, new Date());
  assert.equal(r.ok || r.code, "DECK_EMPTY");
});

test("timer: expiración prematura se ignora; al vencer pasa a STEAL_WINDOW con hostGrade NO", () => {
  let m = started([], track("song", 1995));
  m = must(m, { type: "EMBED_CLOSED" }, new Date(0));
  const early = apply(m, { type: "TIMER_EXPIRED" }, new Date(10_000));
  assert.equal(early.ok || early.code, "TIMER_NOT_EXPIRED");
  m = must(m, { type: "TIMER_EXPIRED" }, new Date(30_000));
  assert.equal(m.status, "STEAL_WINDOW");
  assert.equal(m.currentTurn?.hostGrade, "NO");
  assert.equal(m.currentTurn?.timerEndsAt, null);
  const late = apply(m, { type: "GRADE_TURN", grade: "YES" }, new Date(30_001));
  assert.equal(late.ok || late.code, "INVALID_STATE");
  const place = apply(m, { type: "SELECT_SLOT", teamId: "A", slotIndex: 0 }, new Date(30_001));
  assert.equal(place.ok || place.code, "INVALID_STATE");
  assert.equal(m.teams[0]!.timeline.length, 1);
  assert.equal(m.teams[0]!.score, 0);
});

test("grade antes de expirar detiene el timer; una expiración tardía falla", () => {
  let m = started([], track("song", 1995));
  m = must(m, { type: "EMBED_CLOSED" }, new Date(0));
  m = must(m, { type: "GRADE_TURN", grade: "PARTIAL" }, new Date(5_000));
  assert.equal(m.status, "TEAM_PLACEMENT");
  assert.equal(m.currentTurn?.timerEndsAt, null);
  assert.equal(m.currentTurn?.hostGrade, "PARTIAL");
  const r = apply(m, { type: "TIMER_EXPIRED" }, new Date(30_000));
  assert.equal(r.ok || r.code, "INVALID_STATE");
});

test("select_slot solo en TEAM_PLACEMENT y solo el equipo activo", () => {
  let m = started([], track("song", 1995));
  for (const state of [m, (m = must(m, { type: "EMBED_CLOSED" }))]) {
    const r = apply(state, { type: "SELECT_SLOT", teamId: "A", slotIndex: 0 }, new Date());
    assert.equal(r.ok || r.code, "INVALID_STATE");
  }
  m = must(m, { type: "GRADE_TURN", grade: "YES" });
  const other = apply(m, { type: "SELECT_SLOT", teamId: "B", slotIndex: 0 }, new Date());
  assert.equal(other.ok || other.code, "NOT_YOUR_TURN");
  const bad = apply(m, { type: "SELECT_SLOT", teamId: "A", slotIndex: 2 }, new Date());
  assert.equal(bad.ok || bad.code, "INVALID_SLOT");
});

test("línea vacía (initialCards 0) acepta el slot 0 y la línea persiste entre turnos", () => {
  let m = started([track("next", 1980)], track("song", 1995), { initialCards: 0 });
  assert.deepEqual(m.teams.map((t) => t.timeline.length), [0, 0]);
  m = must(m, { type: "EMBED_CLOSED" });
  m = must(m, { type: "GRADE_TURN", grade: "YES" });
  m = must(m, { type: "SELECT_SLOT", teamId: "A", slotIndex: 0 });
  assert.equal(m.currentTurn?.timelineCorrect, true);
  assert.equal(m.teams[0]!.score, 100);
  m = must(m, { type: "BONUS_DECISION", teamId: "A", attempt: false });
  m = must(m, { type: "NEXT_TURN" }); // turno de B
  m = must(m, { type: "EMBED_CLOSED" });
  m = must(m, { type: "GRADE_TURN", grade: "PARTIAL" });
  m = must(m, { type: "SELECT_SLOT", teamId: "B", slotIndex: 0 });
  assert.deepEqual(m.teams.map((t) => t.timeline.map((c) => c.releaseYear)), [[1995], [1980]]);
});

test("UPDATE_SETTINGS cambia turnTimerSeconds solo en LOBBY", () => {
  const m = must(lobby(), { type: "UPDATE_SETTINGS", turnTimerSeconds: 90 });
  assert.equal(m.settings.turnTimerSeconds, 90);
  const r = apply(started([], track("song", 1995)), { type: "UPDATE_SETTINGS", turnTimerSeconds: 90 }, new Date());
  assert.equal(r.ok || r.code, "INVALID_STATE");
});

test("initialCards vale 0 por defecto", () => {
  assert.equal(lobby().settings.initialCards, 0);
});

test("acciones fuera de estado son rechazadas sin mutar", () => {
  const m = started([], track("song", 1995));
  for (const a of [{ type: "NEXT_TURN" }, { type: "GRADE_TURN", grade: "YES" }, { type: "GRADE_BONUS", approved: true }] as const) {
    const r = apply(m, a, new Date());
    assert.equal(r.ok || r.code, "INVALID_STATE");
  }
  assert.equal(m.status, "TURN_AUDIO_PLAYBACK");
});

test("victoria al alcanzar targetTimelineLength; mazo agotado termina por puntaje", () => {
  let m = started([track("x", 1950)], track("song", 1995), { targetTimelineLength: 2 });
  m = must(m, { type: "EMBED_CLOSED" });
  m = must(m, { type: "GRADE_TURN", grade: "PARTIAL" });
  m = must(m, { type: "SELECT_SLOT", teamId: "A", slotIndex: 0 });
  m = must(m, { type: "NEXT_TURN" });
  assert.equal(m.status, "GAME_OVER");
  assert.deepEqual(m.winnerTeamIds, ["A"]);

  let n = started([], track("song", 1995));
  n = must(n, { type: "EMBED_CLOSED" });
  n = must(n, { type: "GRADE_TURN", grade: "PARTIAL" });
  n = must(n, { type: "SELECT_SLOT", teamId: "A", slotIndex: 0 });
  n = must(n, { type: "NEXT_TURN" });
  assert.equal(n.status, "GAME_OVER");
  assert.deepEqual(n.winnerTeamIds, ["A"]);
});

test("mazo agotado con empate → varios ganadores", () => {
  let m = started([], track("song", 1995));
  m = must(m, { type: "EMBED_CLOSED" });
  m = must(m, { type: "GRADE_TURN", grade: "PARTIAL" });
  m = must(m, { type: "SELECT_SLOT", teamId: "A", slotIndex: 1 }); // 1995 después de 2000: incorrecto, 0 pts
  m = must(m, { type: "NEXT_TURN" }); // STEAL_WINDOW: nadie roba
  assert.equal(m.status, "GAME_OVER");
  assert.deepEqual(m.winnerTeamIds, ["A", "B"]);
});

test("apply no muta el estado de entrada", () => {
  const m = started([], track("song", 1995));
  const snapshot = structuredClone(m);
  must(m, { type: "EMBED_CLOSED" });
  assert.deepEqual(m, snapshot);
});

test("calificar tras vencer el tiempo (antes de TIMER_EXPIRED) cuenta como NO", () => {
  let m = started([], track("song", 1995));
  m = must(m, { type: "EMBED_CLOSED" }, new Date(0));
  m = must(m, { type: "GRADE_TURN", grade: "YES" }, new Date(31_000));
  assert.equal(m.currentTurn?.hostGrade, "NO");
  assert.equal(m.status, "STEAL_WINDOW");
});

test("TEAM_PLACEMENT: el host solo puede saltar el turno si el equipo activo está desconectado", () => {
  let m = started([track("next", 2001)], track("song", 1995));
  m = must(m, { type: "EMBED_CLOSED" }, new Date(0));
  m = must(m, { type: "GRADE_TURN", grade: "YES" }, new Date(1_000));
  m = must(m, { type: "SET_TEAM_SOCKET", teamId: "A", socketId: "s1" });
  const blocked = apply(m, { type: "NEXT_TURN" }, new Date(2_000));
  assert.equal(blocked.ok || blocked.code, "INVALID_STATE");
  m = must(m, { type: "SET_TEAM_SOCKET", teamId: "A", socketId: null });
  m = must(m, { type: "NEXT_TURN" }, new Date(3_000));
  assert.equal(m.status, "TURN_AUDIO_PLAYBACK");
  assert.equal(m.currentTurn?.activeTeamIndex, 1);
});

/** Turno de A que falla: el host marca NO. */
const stealWindow = () => {
  let m = started([track("next", 2001)], track("song", 1995));
  m = must(m, { type: "EMBED_CLOSED" });
  return must(m, { type: "GRADE_TURN", grade: "NO" });
};

test("NO del host: sin colocación, sin carta, 0 puntos y se abre el robo", () => {
  const m = stealWindow();
  assert.equal(m.status, "STEAL_WINDOW");
  assert.equal(m.currentTurn?.timelineCorrect, false);
  assert.equal(m.currentTurn?.stealerTeamId, null);
  assert.equal(m.currentTurn?.stealApproved, null);
  assert.equal(m.teams[0]!.timeline.length, 1);
  assert.equal(m.teams[0]!.score, 0);
});

test("colocación incorrecta con Sí → STEAL_WINDOW sin carta ni puntos", () => {
  let m = started([], track("song", 2010));
  m = must(m, { type: "EMBED_CLOSED" });
  m = must(m, { type: "GRADE_TURN", grade: "YES" });
  m = must(m, { type: "SELECT_SLOT", teamId: "A", slotIndex: 0 });
  assert.equal(m.status, "STEAL_WINDOW");
  assert.equal(m.teams[0]!.timeline.length, 1);
  assert.equal(m.teams[0]!.score, 0);
});

test("robo aprobado suma y rechazado resta al ladrón; la línea no cambia", () => {
  for (const [approved, pts] of [[true, 50], [false, -25]] as const) {
    let m = stealWindow();
    m = must(m, { type: "STEAL", teamId: "B" });
    assert.equal(m.status, "HOST_STEAL_GRADING");
    assert.equal(m.currentTurn?.stealerTeamId, "B");
    m = must(m, { type: "GRADE_STEAL", approved });
    assert.equal(m.status, "TURN_SUMMARY");
    assert.equal(m.currentTurn?.stealApproved, approved);
    assert.equal(m.teams[1]!.score, pts);
    assert.equal(m.teams[0]!.score, 0);
    assert.deepEqual(m.teams.map((t) => t.timeline.length), [1, 1]);
  }
});

test("el equipo activo no puede robar y el segundo ladrón falla", () => {
  let m = stealWindow();
  const own = apply(m, { type: "STEAL", teamId: "A" }, new Date());
  assert.equal(own.ok || own.code, "CANNOT_STEAL");
  m = must(m, { type: "STEAL", teamId: "B" });
  const second = apply(m, { type: "STEAL", teamId: "B" }, new Date());
  assert.equal(second.ok || second.code, "INVALID_STATE");
  const early = apply(started([], track("s", 1990)), { type: "STEAL", teamId: "B" }, new Date());
  assert.equal(early.ok || early.code, "INVALID_STATE");
  const grade = apply(stealWindow(), { type: "GRADE_STEAL", approved: true }, new Date());
  assert.equal(grade.ok || grade.code, "INVALID_STATE");
});

test("NEXT_TURN desde STEAL_WINDOW (nadie roba) avanza; en HOST_STEAL_GRADING no", () => {
  const m = stealWindow();
  const next = must(m, { type: "NEXT_TURN" });
  assert.equal(next.status, "TURN_AUDIO_PLAYBACK");
  assert.equal(next.currentTurn?.activeTeamIndex, 1);
  assert.equal(next.currentTurn?.stealerTeamId, null);
  const grading = must(m, { type: "STEAL", teamId: "B" });
  const r = apply(grading, { type: "NEXT_TURN" }, new Date());
  assert.equal(r.ok || r.code, "INVALID_STATE");
});

test("pointsStealWin/pointsStealFail: defaults y rangos", async () => {
  const { settingsSchema } = await import("../src/modules/game/contract.js");
  const s = settingsSchema.parse({});
  assert.equal(s.pointsStealWin, 50);
  assert.equal(s.pointsStealFail, -25);
  assert.ok(!("pointsTimelineOnly" in s));
  assert.equal(settingsSchema.safeParse({ pointsStealWin: -1 }).success, false);
  assert.equal(settingsSchema.safeParse({ pointsStealFail: 1 }).success, false);
});

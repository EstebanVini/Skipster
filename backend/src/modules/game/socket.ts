/**
 * Handlers Socket.IO (maestro §7.2). Flujo de cada evento:
 * validar payload (Zod) → verificar rol del socket → cola de la sala → engine.apply → guardar → emitir vistas sanitizadas.
 */
import { randomInt, randomUUID, timingSafeEqual } from "node:crypto";
import type { DefaultEventsMap, Server, Socket } from "socket.io";
import { redis } from "../../config/db.js";
import { env } from "../../config/env.js";
import { AppError as GameError } from "../../middlewares/errors.js";
import { hitLimit } from "../../middlewares/rateLimit.js";
import { getPlayableTracks } from "../music/playlistService.js";
import { payloads, type ClientEvent, type DeckTrack, type Match, type Player } from "./contract.js";
import { apply, nextTeamName, spreadDeck, type Action } from "./engine.js";
import { deleteMatch, findMatch, matches, saveMatch } from "./match.model.js";
import { toHostView, toTeamView } from "./sanitize.js";

interface SocketData {
  roomCode?: string;
  role?: "host" | "team";
  teamId?: string;
}
type GameSocket = Socket<DefaultEventsMap, DefaultEventsMap, DefaultEventsMap, SocketData>;
type Ack = (res: Record<string, unknown>) => void;

const hostRoom = (code: string) => `${code}:host`;
const teamRoom = (code: string, teamId: string) => `${code}:team:${teamId}`;

const sameToken = (a: string, b: string) => {
  const x = Buffer.from(a);
  const y = Buffer.from(b);
  return x.length === y.length && timingSafeEqual(x, y);
};

// ---- Serialización por sala ----
// ponytail: cola y timers en memoria, válidos con 1 instancia; Redis lock + @socket.io/redis-adapter al escalar.
const queues = new Map<string, Promise<unknown>>();
function enqueue<T>(key: string, task: () => Promise<T>): Promise<T> {
  const run = (queues.get(key) ?? Promise.resolve()).then(task, task);
  const tail = run.catch(() => undefined);
  queues.set(key, tail);
  void tail.then(() => queues.get(key) === tail && queues.delete(key));
  return run;
}

const timers = new Map<string, NodeJS.Timeout>();

/** Tope del mazo: una partida nunca usa tantas canciones y acota el coste de spreadDeck (O(n²)). */
const MAX_DECK = 1000;

/** Una sala (lobby o partida) sin ninguna acción durante este tiempo se cancela sola. */
const IDLE_ROOM_MS = 15 * 60_000;

/** IP real del cliente. Con TRUST_PROXY se usa la última entrada de X-Forwarded-For (la que agrega nuestro proxy). */
function clientIp(socket: GameSocket): string {
  const fwd = socket.handshake.headers["x-forwarded-for"];
  if (env.TRUST_PROXY && typeof fwd === "string") return fwd.split(",").at(-1)!.trim();
  return socket.handshake.address;
}

/** Rate limit fail-open: si Redis cae, la partida sigue; el límite protege de abuso, no debe tumbar el juego. */
async function limit(key: string, max: number, windowSec: number) {
  const limited = await hitLimit(redis, key, max, windowSec).catch((err: unknown) => {
    console.warn("[ratelimit] Redis no disponible; se permite el evento:", err instanceof Error ? err.message : err);
    return false;
  });
  if (limited) throw new GameError("RATE_LIMITED", "Demasiadas acciones, espera unos segundos", 429);
}

export function createGameServer(io: Server) {
  let closing = false;

  function broadcast(m: Match) {
    io.to(hostRoom(m.roomCode)).emit("room:state_host", toHostView(m));
    for (const t of m.teams) io.to(teamRoom(m.roomCode, t.teamId)).emit("room:state_team", toTeamView(m, t.teamId));
  }

  /** Aplica una acción dentro de la cola de la sala. `build` puede devolver null para no hacer nada. */
  function mutate(roomCode: string, build: (m: Match) => Action | null | Promise<Action | null>): Promise<Match> {
    return enqueue(roomCode, async () => {
      const current = await findMatch(roomCode);
      if (!current) throw new GameError("ROOM_NOT_FOUND", "La sala no existe");
      const action = await build(current);
      if (!action) return current;
      const result = apply(current, action, new Date());
      if (!result.ok) throw new GameError(result.code, result.message);
      await saveMatch(result.match);
      syncTimer(result.match);
      broadcast(result.match);
      return result.match;
    });
  }

  /**
   * Un solo timer por sala según el estado: TURN_GUESSING_TIMER → TIMER_EXPIRED; STEAL_WINDOW → STEAL_EXPIRED;
   * BONUS_DECISION → BONUS_EXPIRED.
   * Se llama tras cada mutación, así que cualquier cambio de estado (steal a tiempo, grade...) limpia el timer previo.
   */
  function syncTimer(m: Match) {
    clearTimeout(timers.get(m.roomCode));
    timers.delete(m.roomCode);
    const endsAt = m.currentTurn?.timerEndsAt;
    if (!endsAt) return;
    const expiry: Partial<Record<Match["status"], Action>> = {
      TURN_GUESSING_TIMER: { type: "TIMER_EXPIRED" },
      STEAL_WINDOW: { type: "STEAL_EXPIRED" },
      BONUS_DECISION: { type: "BONUS_EXPIRED" },
    };
    const expire = expiry[m.status];
    if (!expire) return;
    const delay = Math.max(0, endsAt.getTime() - Date.now());
    timers.set(
      m.roomCode,
      setTimeout(() => {
        timers.delete(m.roomCode);
        mutate(m.roomCode, () => expire)
          .then(() => {
            if (expire.type === "TIMER_EXPIRED") io.to(m.roomCode).emit("timer:expired", { roomCode: m.roomCode });
          })
          .catch((err: unknown) => {
            // Si el equipo ya bloqueó su slot, usó Skip o alguien robó a tiempo, la expiración ya no aplica.
            if (err instanceof GameError && (err.code === "INVALID_STATE" || err.code === "ROOM_NOT_FOUND")) return;
            // Cualquier otro fallo (reloj, Mongo caído) no puede dejar la sala atascada: re-leer y reprogramar.
            console.error("[timer]", err);
            setTimeout(() => {
              if (closing) return;
              findMatch(m.roomCode)
                .then((fresh) => fresh && syncTimer(fresh))
                .catch((e: unknown) => console.error("[timer retry]", e));
            }, 1_000);
          });
      }, delay),
    );
  }

  /** La sala ya se borró: limpia su timer, avisa a `notify` y desconecta a todos sus sockets. */
  function closeRoom(roomCode: string, notify: { emit: (ev: string, data: unknown) => unknown }, message: string) {
    clearTimeout(timers.get(roomCode));
    timers.delete(roomCode);
    notify.emit("room:error", { code: "ROOM_CANCELLED", message });
    io.in(roomCode).disconnectSockets(true);
  }

  /** Borra las salas sin ninguna mutación en IDLE_ROOM_MS (lobby o partida) y echa a quien siga conectado. */
  async function sweepIdle() {
    const cutoff = () => new Date(Date.now() - IDLE_ROOM_MS);
    const idle = await matches().find({ updatedAt: { $lt: cutoff() } }, { projection: { _id: 0, roomCode: 1 } }).toArray();
    for (const { roomCode } of idle) {
      if (closing) return;
      try {
        // Dentro de la cola: una acción que llegue justo ahora gana y la sala sigue viva.
        const { deletedCount } = await enqueue(roomCode, () => matches().deleteOne({ roomCode, updatedAt: { $lt: cutoff() } }));
        if (deletedCount) closeRoom(roomCode, io.to(roomCode), "La sala se canceló por inactividad");
      } catch (err) {
        console.error("[idle sweep]", roomCode, err); // una sala con problemas no frena a las demás
      }
    }
  }
  const sweeper = setInterval(() => {
    sweepIdle().catch((err: unknown) => console.error("[idle sweep]", err));
  }, 60_000);
  sweeper.unref();

  /** `played`: ya jugadas (rearmado a media partida); se excluyen antes del tope MAX_DECK. */
  async function buildDeck(teams: Match["teams"], played: string[] = []): Promise<DeckTrack[]> {
    const ownerOf = new Map<string, string>();
    // Personas que aportaron cada playlist (para no repetir persona 3 veces seguidas).
    const peopleOf = new Map<string, string[]>();
    // Equipos dueños de cada playlist (para deckMode OWN / INVERTED). Solo servidor.
    const teamsOf = new Map<string, string[]>();
    for (const t of teams) {
      for (const p of t.players) {
        for (const id of p.playlistIds) {
          if (!ownerOf.has(id)) ownerOf.set(id, p.name);
          peopleOf.set(id, [...(peopleOf.get(id) ?? []), `${t.teamId}:${p.name}`]);
          teamsOf.set(id, [...new Set([...(teamsOf.get(id) ?? []), t.teamId])]);
        }
      }
    }
    const tracks = await getPlayableTracks([...ownerOf.keys()], new Set(played));
    // Fisher–Yates con azar criptográfico: el orden del mazo no debe ser predecible.
    for (let i = tracks.length - 1; i > 0; i--) {
      const j = randomInt(i + 1);
      [tracks[i], tracks[j]] = [tracks[j]!, tracks[i]!];
    }
    const spread = spreadDeck(tracks.slice(0, MAX_DECK), (t) => [
      ...t.playlistIds.map((id) => `pl:${id}`),
      ...t.playlistIds.flatMap((id) => (peopleOf.get(id) ?? []).map((who) => `who:${who}`)),
    ]);
    // `draw` saca del final: se invierte para que el orden de juego sea el de spreadDeck.
    return spread.reverse().map(({ playlistIds, ...card }) => ({
      ...card,
      sourcePlaylistOwner: ownerOf.get(playlistIds[0] ?? "") ?? null,
      ownerTeamIds: [...new Set(playlistIds.flatMap((id) => teamsOf.get(id) ?? []))],
    }));
  }

  /** Une el socket a sus salas y expulsa a la sesión anterior del mismo rol (una sola pestaña activa). */
  function bind(socket: GameSocket, roomCode: string, role: "host" | "team", previousSocketId: string | null, teamId?: string) {
    if (previousSocketId && previousSocketId !== socket.id) {
      // Avisar antes de cortar: el cliente viejo no debe re-unirse (si no, dos pestañas se expulsan en bucle).
      io.to(previousSocketId).emit("room:error", { code: "SESSION_REPLACED", message: "Abriste la partida en otro dispositivo" });
      io.in(previousSocketId).disconnectSockets(true);
    }
    for (const r of socket.rooms) if (r !== socket.id) void socket.leave(r);
    socket.data = { roomCode, role, ...(teamId ? { teamId } : {}) };
    void socket.join([roomCode, role === "host" ? hostRoom(roomCode) : teamRoom(roomCode, teamId!)]);
  }

  async function handle(socket: GameSocket, event: ClientEvent, raw: unknown, ack?: Ack) {
    const parsed = payloads[event].safeParse(raw);
    if (!parsed.success) throw new GameError("INVALID_INPUT", "Datos inválidos");
    const p = parsed.data as Record<string, unknown> & { roomCode: string };
    const { roomCode } = p;
    // Spam de eventos: cada uno escribe en Mongo y hace broadcast.
    if (!event.startsWith("room:join")) {
      await limit(`ratelimit:socket:${socket.id}`, 40, 10);
      // Tope por IP (holgado para un grupo en el mismo Wi-Fi): reconectar no reinicia el contador.
      await limit(`ratelimit:events:${clientIp(socket)}`, 300, 10);
    }
    // Escaneo de salas/tokens: solo cuentan joins nuevos o fallidos; reconectar con token válido es gratis
    // (varios teléfonos en el mismo Wi-Fi comparten IP y reconectan cada vez que se bloquea la pantalla).
    const joinLimit = () => limit(`ratelimit:join:${clientIp(socket)}`, 20, 60);

    if (event === "room:join_host") {
      const hostToken = p.hostToken as string;
      let previous: string | null = null;
      await mutate(roomCode, (m) => {
        if (!sameToken(m.hostToken, hostToken)) throw new GameError("UNAUTHORIZED", "Token de host inválido");
        previous = m.hostSocketId;
        return { type: "SET_HOST_SOCKET", socketId: socket.id };
      }).catch(async (err: unknown) => {
        await joinLimit();
        throw err;
      });
      bind(socket, roomCode, "host", previous);
      // Emitir tras unirse a la sala: el broadcast de mutate pudo llegar antes del join.
      const m = await findMatch(roomCode);
      if (m) socket.emit("room:state_host", toHostView(m));
      return ack?.({ ok: true });
    }

    if (event === "room:join_team") {
      const { teamName, reconnectToken } = p as { teamName?: string; reconnectToken?: string };
      const current = await findMatch(roomCode);
      const existing = reconnectToken ? current?.teams.find((t) => sameToken(t.reconnectToken, reconnectToken)) : undefined;
      if (!existing) await joinLimit();
      if (!current) throw new GameError("ROOM_NOT_FOUND", "La sala no existe");
      // Token desconocido (equipo expulsado o sala recreada): el cliente debe borrar su sesión guardada.
      if (reconnectToken && !existing) throw new GameError("INVALID_TOKEN", "Tu sesión ya no es válida; únete de nuevo");
      const teamId = existing?.teamId ?? randomUUID();
      const token = existing?.reconnectToken ?? randomUUID();
      let previous: string | null = null;
      // Una sola mutación: o el equipo queda creado y conectado, o no queda nada.
      await mutate(roomCode, (m) => {
        previous = m.teams.find((t) => t.teamId === teamId)?.socketId ?? null;
        return existing
          ? { type: "SET_TEAM_SOCKET", teamId, socketId: socket.id }
          : { type: "JOIN_TEAM", teamId, name: teamName ?? nextTeamName(m.teams), reconnectToken: token, socketId: socket.id };
      });
      bind(socket, roomCode, "team", previous, teamId);
      const m = await findMatch(roomCode);
      if (m) socket.emit("room:state_team", toTeamView(m, teamId));
      return ack?.({ ok: true, teamId, reconnectToken: token });
    }

    // ---- Eventos que requieren haberse unido ----
    const { data } = socket;
    if (data.roomCode !== roomCode) throw new GameError("NOT_JOINED", "Primero únete a la sala");
    const needsHost = event === "game:start" || event.startsWith("host:");
    if (needsHost !== (data.role === "host")) throw new GameError("FORBIDDEN", "Tu rol no puede hacer esa acción");
    const teamId = data.teamId ?? "";
    if (!needsHost && "teamId" in p && p.teamId !== undefined && p.teamId !== teamId) throw new GameError("FORBIDDEN", "Equipo incorrecto");

    if (event === "host:cancel_room") {
      await enqueue(roomCode, async () => {
        const m = await findMatch(roomCode);
        if (!m) throw new GameError("ROOM_NOT_FOUND", "La sala no existe");
        await deleteMatch(roomCode);
      });
      ack?.({ ok: true });
      // Avisa a todos menos a quien canceló (también a otras pestañas del host).
      closeRoom(roomCode, io.to(roomCode).except(socket.id), "El host canceló la sala");
      return;
    }

    // playerId estable por nombre para que el cliente pueda usarlo como key.
    const playersOf = (m: Match, id: string): Player[] =>
      (p.players as { name: string; playlistIds: string[] }[]).map((pl) => ({
        playerId: m.teams.find((t) => t.teamId === id)?.players.find((x) => x.name === pl.name)?.playerId ?? randomUUID(),
        name: pl.name,
        playlistIds: [...new Set(pl.playlistIds)],
      }));

    const actions: Record<string, (m: Match) => Action | Promise<Action>> = {
      "lobby:update_team": (m) => ({ type: "UPDATE_TEAM", teamId, players: playersOf(m, teamId) }),
      // Partida en curso: el mazo restante se rearma con las playlists nuevas (el motor quita las ya jugadas).
      "host:update_team": async (m) => {
        const id = p.teamId as string;
        // Rearmar el mazo cuesta (lee todas las playlists y bloquea la cola de la sala): tope propio y chequeos antes.
        await limit(`ratelimit:rebuild:${roomCode}`, 10, 60);
        if (!m.teams.some((t) => t.teamId === id)) throw new GameError("TEAM_NOT_FOUND", "Equipo no encontrado");
        if (m.status === "LOBBY" || m.status === "GAME_OVER") throw new GameError("INVALID_STATE", "Esa acción no está disponible en este momento");
        const players = playersOf(m, id);
        const teams = m.teams.map((t) => (t.teamId === id ? { ...t, players } : t));
        return { type: "UPDATE_PLAYLISTS", teamId: id, players, deck: await buildDeck(teams, m.deck.usedTrackIds) };
      },
      "lobby:rename_team": () => ({ type: "RENAME_TEAM", teamId, name: p.teamName as string }),
      "lobby:toggle_ready": () => ({ type: "TOGGLE_READY", teamId, isReady: p.isReady as boolean }),
      // Precondiciones antes de leer playlists: armar el mazo cuesta y el motor las volvería a rechazar.
      "game:start": async (m) => {
        const precheck = apply(m, { type: "START", deck: [] }, new Date());
        if (!precheck.ok && precheck.code !== "NOT_ENOUGH_TRACKS") throw new GameError(precheck.code, precheck.message);
        return { type: "START", deck: await buildDeck(m.teams) };
      },
      "host:embed_closed": () => ({ type: "EMBED_CLOSED" }),
      "team:buzz": () => ({ type: "BUZZ", teamId }),
      "team:use_skip": () => ({ type: "USE_SKIP", teamId }),
      "team:select_slot": () => ({ type: "SELECT_SLOT", teamId, slotIndex: p.slotIndex as number }),
      "host:grade_turn": () => ({ type: "GRADE_TURN", grade: p.grade as "YES" | "PARTIAL" | "NO" }),
      "team:bonus_decision": () => ({ type: "BONUS_DECISION", teamId, attempt: p.attemptBonus as boolean }),
      "host:grade_bonus": () => ({ type: "GRADE_BONUS", approved: p.approved as boolean }),
      "team:steal": () => ({ type: "STEAL", teamId }),
      "host:grade_steal": () => ({ type: "GRADE_STEAL", approved: p.approved as boolean }),
      "host:next_turn": () => ({ type: "NEXT_TURN" }),
      "host:start_timer": () => ({ type: "START_TIMER" }),
      "host:kick_team": () => ({ type: "KICK_TEAM", teamId: p.teamId as string }),
      "host:update_settings": () => ({ type: "UPDATE_SETTINGS", settings: p.settings as Record<string, unknown> }),
    };
    await mutate(roomCode, actions[event]!);
    if (event === "host:kick_team") {
      const room = teamRoom(roomCode, p.teamId as string);
      io.to(room).emit("room:error", { code: "KICKED", message: "El host te sacó de la sala" });
      io.in(room).disconnectSockets(true);
    }
    ack?.({ ok: true });
  }

  io.on("connection", (socket: GameSocket) => {
    for (const event of Object.keys(payloads) as ClientEvent[]) {
      socket.on(event, (raw: unknown, maybeAck: unknown) => {
        const ack = typeof maybeAck === "function" ? (maybeAck as Ack) : undefined;
        handle(socket, event, raw, ack).catch((err: unknown) => {
          const e = err instanceof GameError ? err : new GameError("INTERNAL", "Error interno del servidor");
          if (!(err instanceof GameError)) console.error(`[socket ${event}]`, err);
          // Un solo canal por error: el ack si el cliente lo pidió (emitWithAck); si no, room:error.
          if (ack) ack({ ok: false, code: e.code, message: e.message });
          else socket.emit("room:error", { code: e.code, message: e.message });
        });
      });
    }

    socket.on("disconnect", () => {
      const { roomCode, role, teamId } = socket.data;
      // Al apagar el servidor no se escribe: el estado queda para reconectar al volver.
      if (!roomCode || closing) return;
      // Solo se marca desconectado si este socket sigue siendo el vigente (no uno reemplazado).
      mutate(roomCode, (m) => {
        if (role === "host") return m.hostSocketId === socket.id ? { type: "SET_HOST_SOCKET", socketId: null } : null;
        const t = m.teams.find((x) => x.teamId === teamId);
        return t?.socketId === socket.id ? { type: "SET_TEAM_SOCKET", teamId: t.teamId, socketId: null } : null;
      }).catch((err: unknown) => {
        if (!(err instanceof GameError)) console.error("[socket disconnect]", err);
      });
    });
  });

  return {
    sweepIdle,
    /**
     * Al arrancar: nadie está conectado todavía (el apagado no escribe desconexiones), el reloj de inactividad
     * se reinicia (un apagado largo no es inactividad de los jugadores) y se re-arman
     * los timers de partidas que quedaron en TURN_GUESSING_TIMER, STEAL_WINDOW o BONUS_DECISION.
     */
    async recover() {
      await matches().updateMany({}, { $set: { hostSocketId: null, "teams.$[].socketId": null, updatedAt: new Date() } });
      for await (const m of matches().find({ status: { $in: ["TURN_GUESSING_TIMER", "STEAL_WINDOW", "BONUS_DECISION"] } }, { projection: { _id: 0 } })) syncTimer(m);
    },
    /** Detiene timers y espera las mutaciones en curso antes de cerrar las bases. */
    async close() {
      closing = true;
      clearInterval(sweeper);
      for (const t of timers.values()) clearTimeout(t);
      timers.clear();
      await Promise.all(queues.values());
    },
  };
}

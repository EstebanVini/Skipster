/**
 * Motor de juego puro (sin I/O ni azar): `apply(match, action, now)` devuelve el siguiente estado o un error.
 * Implementa la máquina de estados (§2.4), la validación de la línea del tiempo (§2.2) y la puntuación (§2.3).
 * Autorización de rol (host vs equipo) la hace socket.ts; aquí solo se valida que el equipo sea el activo.
 */
import { settingsSchema, type Card, type DeckTrack, type Grade, type Match, type Player, type Status, type Team, type Turn, type TurnTrack } from "./contract.js";

export const MAX_TEAMS = 8;
/** Ventana de robo. ponytail: constante fija, no es un ajuste. */
export const STEAL_WINDOW_MS = 5_000;

export type Action =
  | { type: "SET_HOST_SOCKET"; socketId: string | null }
  | { type: "SET_TEAM_SOCKET"; teamId: string; socketId: string | null }
  | { type: "JOIN_TEAM"; teamId: string; name: string; reconnectToken: string; socketId: string | null }
  | { type: "KICK_TEAM"; teamId: string }
  /** Parcial sin validar: el motor lo fusiona y valida con settingsSchema. */
  | { type: "UPDATE_SETTINGS"; settings: Record<string, unknown> }
  | { type: "UPDATE_TEAM"; teamId: string; players: Player[] }
  | { type: "RENAME_TEAM"; teamId: string; name: string }
  /** El host cambia las playlists de un equipo en plena partida; `deck` = mazo rearmado (barajado) con las nuevas. */
  | { type: "UPDATE_PLAYLISTS"; teamId: string; players: Player[]; deck: DeckTrack[] }
  | { type: "TOGGLE_READY"; teamId: string; isReady: boolean }
  /** `deck` ya barajado por el llamador. */
  | { type: "START"; deck: DeckTrack[] }
  | { type: "EMBED_CLOSED" }
  | { type: "BUZZ"; teamId: string }
  | { type: "USE_SKIP"; teamId: string }
  | { type: "SELECT_SLOT"; teamId: string; slotIndex: number }
  | { type: "TIMER_EXPIRED" }
  | { type: "GRADE_TURN"; grade: Grade }
  | { type: "BONUS_DECISION"; teamId: string; attempt: boolean }
  | { type: "BONUS_EXPIRED" }
  | { type: "GRADE_BONUS"; approved: boolean }
  | { type: "STEAL"; teamId: string }
  | { type: "GRADE_STEAL"; approved: boolean }
  | { type: "STEAL_EXPIRED" }
  | { type: "NEXT_TURN" }
  | { type: "START_TIMER" };

export type Result = { ok: true; match: Match } | { ok: false; code: string; message: string };

const fail = (code: string, message: string): Result => ({ ok: false, code, message });

/** Regla básica §2.2: válido si Y_izq ≤ Y ≤ Y_der (extremos ±∞). */
function basicSlot(timeline: Card[], slotIndex: number, year: number): boolean {
  const left = slotIndex > 0 ? timeline[slotIndex - 1]!.releaseYear : -Infinity;
  const right = slotIndex < timeline.length ? timeline[slotIndex]!.releaseYear : Infinity;
  return left <= year && year <= right;
}

/**
 * §2.2 + años repetidos: un hueco dentro de un tramo del mismo año equivale a todo el tramo,
 * así que vale si lo es el hueco previo al tramo o el posterior.
 */
export function isSlotCorrect(timeline: Card[], slotIndex: number, year: number): boolean {
  if (slotIndex < 0 || slotIndex > timeline.length) return false;
  if (basicSlot(timeline, slotIndex, year)) return true;
  if (slotIndex === 0 || slotIndex === timeline.length) return false;
  const y = timeline[slotIndex]!.releaseYear;
  if (timeline[slotIndex - 1]!.releaseYear !== y) return false;
  let start = slotIndex;
  while (start > 0 && timeline[start - 1]!.releaseYear === y) start--;
  let end = slotIndex;
  while (end < timeline.length && timeline[end]!.releaseYear === y) end++;
  return basicSlot(timeline, start, year) || basicSlot(timeline, end, year);
}

/**
 * Reordena un mazo ya barajado para que no salgan 3 canciones seguidas con un grupo en común (playlist o persona).
 * Si ya no queda otra opción (p. ej. todo lo que resta es de una sola playlist), se repite. Devuelve el orden de juego.
 */
export function spreadDeck<T>(deck: T[], groupsOf: (t: T) => string[]): T[] {
  const pool = deck.map((t) => ({ t, groups: [...new Set(groupsOf(t))] }));
  const out: typeof pool = [];
  while (pool.length > 0) {
    const [a, b] = [out.at(-1), out.at(-2)];
    const blocked = new Set(a && b ? a.groups.filter((g) => b.groups.includes(g)) : []);
    const i = pool.findIndex((x) => !x.groups.some((g) => blocked.has(g)));
    out.push(pool.splice(Math.max(i, 0), 1)[0]!);
  }
  return out.map((x) => x.t);
}

/** Nombre automático `Equipo N` (N = equipos + 1, sube mientras esté tomado). */
export function nextTeamName(teams: { name: string }[]): string {
  let n = teams.length + 1;
  while (teams.some((t) => t.name.toLowerCase() === `equipo ${n}`)) n++;
  return `Equipo ${n}`;
}

const toCard = ({ spotifyId, title, artist, album, releaseYear, coverUrl }: TurnTrack): Card => ({
  spotifyId,
  title,
  artist,
  album,
  releaseYear,
  coverUrl,
});

function insertSorted(timeline: Card[], card: Card) {
  const i = timeline.findIndex((c) => c.releaseYear > card.releaseYear);
  timeline.splice(i === -1 ? timeline.length : i, 0, card);
}

/** deckMode: en TRIVIA siempre MIXED. OWN = solo playlists del equipo; INVERTED = solo las de otros. */
function usableFor(m: Match, t: DeckTrack, teamId: string | undefined): boolean {
  if (m.settings.gameMode === "TRIVIA" || m.settings.deckMode === "MIXED" || !teamId) return true;
  const owned = t.ownerTeamIds.includes(teamId);
  return m.settings.deckMode === "OWN" ? owned : !owned;
}

/** Saca la última canción válida para el equipo (el mazo viene barajado). `ownerTeamIds` no pasa al turno. */
function draw(m: Match, teamIndex: number): TurnTrack | null {
  const teamId = m.teams[teamIndex]?.teamId;
  for (let i = m.deck.remaining.length - 1; i >= 0; i--) {
    if (!usableFor(m, m.deck.remaining[i]!, teamId)) continue;
    const { ownerTeamIds, ...track } = m.deck.remaining.splice(i, 1)[0]!;
    void ownerTeamIds;
    m.deck.usedTrackIds.push(track.spotifyId);
    return track;
  }
  return null;
}

function gameOverByScore(m: Match) {
  m.status = "GAME_OVER";
  const top = Math.max(...m.teams.map((t) => t.score));
  m.winnerTeamIds = m.teams.filter((t) => t.score === top).map((t) => t.teamId);
}

function startTurn(m: Match, teamIndex: number, turnNumber: number) {
  // Trivia: nadie tiene el turno hasta que alguien pulsa el botón.
  const idx = m.settings.gameMode === "TRIVIA" ? -1 : teamIndex;
  const track = draw(m, idx);
  if (!track) return gameOverByScore(m);
  m.status = "TURN_AUDIO_PLAYBACK";
  m.currentTurn = {
    turnNumber,
    activeTeamIndex: idx,
    track,
    skipUsed: false,
    selectedSlotIndex: null,
    timerEndsAt: null,
    hostGrade: null,
    timelineCorrect: null,
    bonusAttempted: false,
    bonusApproved: null,
    stealerTeamId: null,
    stealApproved: null,
    stealSlotIndex: null,
    stealTimelineCorrect: null,
  };
}

/** Arranca el timer de adivinanza; en la primera ronda con recorrido guiado queda pausado (host:start_timer). */
function startGuessing(m: Match, turn: Turn, now: Date) {
  m.status = "TURN_GUESSING_TIMER";
  const paused = m.settings.guidedTour && turn.turnNumber <= m.teams.length;
  turn.timerEndsAt = paused ? null : new Date(now.getTime() + m.settings.turnTimerSeconds * 1000);
}

/** Abre el robo con su cuenta atrás de 5 s; el servidor avanza solo al vencer (STEAL_EXPIRED). */
function openSteal(m: Match, turn: Turn, now: Date) {
  m.status = "STEAL_WINDOW";
  turn.timerEndsAt = new Date(now.getTime() + STEAL_WINDOW_MS);
}

/** Solo en Trivia fallar cuesta puntos al equipo que tomó el turno. */
function triviaPenalty(m: Match, team: Team | undefined) {
  if (m.settings.gameMode === "TRIVIA" && team) team.score += m.settings.pointsTriviaFail;
}

/** Equipos que cumplen winCondition; si varios, los de más puntos (empate = varios). */
function winners(m: Match): string[] {
  const { winCondition, targetTimelineLength, targetPoints } = m.settings;
  const done = m.teams.filter((t) => {
    const cards = t.timeline.length >= targetTimelineLength;
    const points = t.score >= targetPoints;
    return winCondition === "CARDS" ? cards : winCondition === "POINTS" ? points : cards && points;
  });
  const top = Math.max(...done.map((t) => t.score));
  return done.filter((t) => t.score === top).map((t) => t.teamId);
}

function advance(m: Match, turn: Turn) {
  startTurn(m, (turn.activeTeamIndex + 1) % m.teams.length, turn.turnNumber + 1);
}

const hasTrack = (t: Turn | null): t is Turn & { track: TurnTrack } => !!t?.track;

/** Colocación del equipo activo: puntos y bono si acierta; si no, robo. */
function place(m: Match, turn: Turn & { track: TurnTrack }, team: Team, slotIndex: number, now: Date) {
  const s = m.settings;
  const correct = isSlotCorrect(team.timeline, slotIndex, turn.track.releaseYear);
  turn.selectedSlotIndex = slotIndex;
  turn.timelineCorrect = correct;
  if (!correct) {
    triviaPenalty(m, team);
    return openSteal(m, turn, now);
  }
  insertSorted(team.timeline, toCard(turn.track));
  team.score += turn.hostGrade === "YES" ? s.pointsExact : s.pointsPartial;
  const bonus = turn.hostGrade === "YES" || (turn.hostGrade === "PARTIAL" && s.bonusOnPartial);
  m.status = bonus ? "BONUS_DECISION" : "TURN_SUMMARY";
  if (bonus) turn.timerEndsAt = new Date(now.getTime() + s.bonusDecisionSeconds * 1000);
}

/** El ladrón coloca la carta en su propia línea. */
function stealPlace(m: Match, turn: Turn & { track: TurnTrack }, thief: Team, slotIndex: number) {
  const ok = isSlotCorrect(thief.timeline, slotIndex, turn.track.releaseYear);
  turn.stealSlotIndex = slotIndex;
  turn.stealTimelineCorrect = ok;
  if (ok) insertSorted(thief.timeline, toCard(turn.track));
  thief.score += ok ? m.settings.pointsStealWin : m.settings.pointsStealFail;
  m.status = "TURN_SUMMARY";
}

/** La partida termina en cuanto un equipo cumple el objetivo, aunque sea a mitad de turno. */
export function apply(match: Match, action: Action, now: Date): Result {
  const r = step(match, action, now);
  if (!r.ok || r.match.status === "LOBBY" || r.match.status === "GAME_OVER") return r;
  const won = winners(r.match);
  if (won.length > 0) {
    r.match.status = "GAME_OVER";
    r.match.winnerTeamIds = won;
    if (r.match.currentTurn) r.match.currentTurn.timerEndsAt = null;
  }
  return r;
}

function step(match: Match, action: Action, now: Date): Result {
  const m = structuredClone(match);
  m.updatedAt = now;
  const turn = m.currentTurn;
  const activeTeam = turn ? m.teams[turn.activeTeamIndex] : undefined;
  const expect = (...statuses: Status[]) => statuses.includes(m.status);
  const wrongState = () => fail("INVALID_STATE", "Esa acción no está disponible en este momento");
  const notYourTurn = () => fail("NOT_YOUR_TURN", "No es el turno de tu equipo");
  const team = (teamId: string) => m.teams.find((t) => t.teamId === teamId);

  switch (action.type) {
    case "SET_HOST_SOCKET":
      m.hostSocketId = action.socketId;
      return { ok: true, match: m };

    case "SET_TEAM_SOCKET": {
      const t = team(action.teamId);
      if (!t) return fail("TEAM_NOT_FOUND", "Equipo no encontrado");
      t.socketId = action.socketId;
      return { ok: true, match: m };
    }

    case "JOIN_TEAM": {
      if (!expect("LOBBY")) return fail("GAME_STARTED", "La partida ya comenzó");
      if (m.teams.length >= MAX_TEAMS) return fail("ROOM_FULL", "La sala está llena");
      if (m.teams.some((t) => t.name.toLowerCase() === action.name.toLowerCase())) {
        return fail("NAME_TAKEN", "Ya existe un equipo con ese nombre");
      }
      m.teams.push({
        teamId: action.teamId,
        name: action.name,
        socketId: action.socketId,
        reconnectToken: action.reconnectToken,
        isReady: false,
        score: 0,
        skips: 0,
        skipsUsed: 0,
        players: [],
        timeline: [],
      });
      return { ok: true, match: m };
    }

    case "KICK_TEAM": {
      if (!expect("LOBBY")) return wrongState();
      if (!team(action.teamId)) return fail("TEAM_NOT_FOUND", "Equipo no encontrado");
      m.teams = m.teams.filter((t) => t.teamId !== action.teamId);
      return { ok: true, match: m };
    }

    case "UPDATE_SETTINGS":
      if (!expect("LOBBY")) return wrongState();
      {
        const next = { ...m.settings, ...action.settings };
        // Al cambiar de modo, el objetivo de puntos toma el de ese modo (Trivia 500, Clásico 1000) salvo que venga en el parcial.
        if (next.gameMode !== m.settings.gameMode && !("targetPoints" in action.settings)) {
          next.targetPoints = next.gameMode === "TRIVIA" ? 500 : 1000;
        }
        const merged = settingsSchema.safeParse(next);
        if (!merged.success) return fail("INVALID_INPUT", "Ajustes inválidos");
        m.settings = merged.data;
      }
      return { ok: true, match: m };

    case "UPDATE_TEAM": {
      if (!expect("LOBBY")) return wrongState();
      const t = team(action.teamId);
      if (!t) return fail("TEAM_NOT_FOUND", "Equipo no encontrado");
      t.players = action.players;
      return { ok: true, match: m };
    }

    case "UPDATE_PLAYLISTS": {
      if (expect("LOBBY", "GAME_OVER")) return wrongState();
      const t = team(action.teamId);
      if (!t) return fail("TEAM_NOT_FOUND", "Equipo no encontrado");
      // Las ya jugadas (incluida la del turno y las cartas iniciales) no vuelven a salir.
      const remaining = action.deck.filter((d) => !m.deck.usedTrackIds.includes(d.spotifyId));
      // Como en START: con OWN/INVERTED cada equipo necesita canciones propias (si no, la partida acabaría en su turno).
      if (m.teams.some((x) => !remaining.some((d) => usableFor(m, d, x.teamId)))) {
        return fail("NOT_ENOUGH_TRACKS", "Con esas playlists algún equipo se queda sin canciones por jugar");
      }
      t.players = action.players;
      m.deck.remaining = remaining;
      return { ok: true, match: m };
    }

    case "RENAME_TEAM": {
      if (!expect("LOBBY")) return wrongState();
      const t = team(action.teamId);
      if (!t) return fail("TEAM_NOT_FOUND", "Equipo no encontrado");
      if (m.teams.some((x) => x !== t && x.name.toLowerCase() === action.name.toLowerCase())) {
        return fail("NAME_TAKEN", "Ya existe un equipo con ese nombre");
      }
      t.name = action.name;
      return { ok: true, match: m };
    }

    case "TOGGLE_READY": {
      if (!expect("LOBBY")) return wrongState();
      const t = team(action.teamId);
      if (!t) return fail("TEAM_NOT_FOUND", "Equipo no encontrado");
      if (action.isReady && !t.players.some((p) => p.playlistIds.length > 0)) {
        return fail("NO_PLAYLISTS", "Agrega al menos una playlist antes de marcar listo");
      }
      t.isReady = action.isReady;
      return { ok: true, match: m };
    }

    case "START": {
      if (!expect("LOBBY")) return wrongState();
      if (m.teams.length < 2) return fail("NOT_ENOUGH_TEAMS", "Se necesitan al menos 2 equipos");
      if (!m.teams.every((t) => t.isReady)) return fail("TEAMS_NOT_READY", "Todos los equipos deben estar listos");
      const needed = m.teams.length * m.settings.initialCards + 1;
      if (action.deck.length < needed) {
        return fail("NOT_ENOUGH_TRACKS", `Se necesitan al menos ${needed} canciones jugables (si acaban de importar playlists, espera unos segundos: se siguen procesando)`);
      }
      m.deck = { remaining: [...action.deck], usedTrackIds: [] };
      // Cada equipo necesita sus cartas iniciales y al menos una canción para jugar según deckMode.
      const perTeam = m.settings.initialCards + 1;
      if (m.teams.some((t) => action.deck.filter((d) => usableFor(m, d, t.teamId)).length < perTeam)) {
        return fail("NOT_ENOUGH_TRACKS", `Cada equipo necesita al menos ${perTeam} canciones jugables (si acaban de importar playlists, espera unos segundos: se siguen procesando)`);
      }
      for (const [idx, t] of m.teams.entries()) {
        t.score = 0;
        t.skips = 0;
        t.skipsUsed = 0;
        t.timeline = [];
        for (let i = 0; i < m.settings.initialCards; i++) {
          const card = draw(m, idx);
          if (!card) return fail("NOT_ENOUGH_TRACKS", "No hay canciones suficientes para las cartas iniciales");
          insertSorted(t.timeline, toCard(card));
        }
      }
      startTurn(m, 0, 1);
      // Las cartas iniciales consumen canciones compartidas: si al primer equipo no le queda ninguna, no se arranca.
      if (m.status === "GAME_OVER") return fail("NOT_ENOUGH_TRACKS", "No quedan canciones suficientes tras repartir las cartas iniciales");
      return { ok: true, match: m };
    }

    case "EMBED_CLOSED":
      if (!expect("TURN_AUDIO_PLAYBACK") || !turn) return wrongState();
      if (turn.activeTeamIndex === -1) {
        // Trivia sin turno: el audio terminó y se espera el primer buzz.
        m.status = "TRIVIA_BUZZ";
        return { ok: true, match: m };
      }
      startGuessing(m, turn, now);
      return { ok: true, match: m };

    case "BUZZ": {
      // El primero gana: la cola de la sala serializa; el segundo ya ve TURN_GUESSING_TIMER (INVALID_STATE).
      if (m.settings.gameMode !== "TRIVIA" || !expect("TURN_AUDIO_PLAYBACK", "TRIVIA_BUZZ") || !turn) return wrongState();
      if (turn.activeTeamIndex !== -1) return wrongState();
      const idx = m.teams.findIndex((t) => t.teamId === action.teamId);
      if (idx < 0) return fail("TEAM_NOT_FOUND", "Equipo no encontrado");
      turn.activeTeamIndex = idx;
      startGuessing(m, turn, now);
      return { ok: true, match: m };
    }

    case "USE_SKIP": {
      if (!expect("TURN_AUDIO_PLAYBACK", "TURN_GUESSING_TIMER") || !turn || !activeTeam) return wrongState();
      if (activeTeam.teamId !== action.teamId) return notYourTurn();
      if (turn.skipUsed) return fail("SKIP_USED", "Ya usaste el Skip en este turno");
      // Solo con fichas: ya no se puede pagar el skip con puntos.
      if (activeTeam.skips < 1) return fail("NO_SKIPS", "Necesitas una ficha de Skip");
      const next = draw(m, turn.activeTeamIndex);
      if (!next) return fail("DECK_EMPTY", "No quedan canciones para saltar");
      // En Trivia el turno se conserva.
      activeTeam.skips--;
      activeTeam.skipsUsed++;
      Object.assign(turn, { track: next, skipUsed: true, selectedSlotIndex: null, timerEndsAt: null });
      m.status = "TURN_AUDIO_PLAYBACK";
      return { ok: true, match: m };
    }

    case "GRADE_TURN":
      // El host califica mientras corre el timer; calificar lo detiene.
      if (!expect("TURN_GUESSING_TIMER") || !turn) return wrongState();
      // Una calificación que llega tras vencer el tiempo (antes de que corra TIMER_EXPIRED) cuenta como NO.
      // Con el timer pausado (recorrido guiado) se puede calificar igual.
      turn.hostGrade = turn.timerEndsAt && now.getTime() >= turn.timerEndsAt.getTime() ? "NO" : action.grade;
      turn.timerEndsAt = null;
      // NO: sin colocación ni carta ni puntos; se abre el robo.
      if (turn.hostGrade === "NO") {
        turn.timelineCorrect = false;
        triviaPenalty(m, activeTeam);
        openSteal(m, turn, now);
      } else {
        if (turn.hostGrade === "YES" && activeTeam) activeTeam.skips++;
        m.status = "TEAM_PLACEMENT";
        // Línea vacía: solo hay un hueco, la carta se coloca sola.
        if (activeTeam?.timeline.length === 0 && hasTrack(turn)) place(m, turn, activeTeam, 0, now);
      }
      return { ok: true, match: m };

    case "START_TIMER":
      if (!expect("TURN_GUESSING_TIMER") || !turn) return wrongState();
      // Idempotente: si ya corre (otro dispositivo del host lo arrancó) no se reinicia.
      turn.timerEndsAt ??= new Date(now.getTime() + m.settings.turnTimerSeconds * 1000);
      return { ok: true, match: m };

    case "TIMER_EXPIRED":
      if (!expect("TURN_GUESSING_TIMER") || !turn?.timerEndsAt) return wrongState();
      // setTimeout puede adelantarse ~1 ms; una expiración vieja/prematura se ignora.
      if (now.getTime() + 100 < turn.timerEndsAt.getTime()) return fail("TIMER_NOT_EXPIRED", "El tiempo aún no termina");
      turn.hostGrade = "NO";
      turn.timelineCorrect = false;
      triviaPenalty(m, activeTeam);
      openSteal(m, turn, now);
      return { ok: true, match: m };

    case "SELECT_SLOT": {
      if (expect("STEAL_PLACEMENT")) {
        const thief = team(turn?.stealerTeamId ?? "");
        if (!hasTrack(turn) || !thief) return wrongState();
        if (thief.teamId !== action.teamId) return notYourTurn();
        if (action.slotIndex > thief.timeline.length) return fail("INVALID_SLOT", "Posición inválida");
        stealPlace(m, turn, thief, action.slotIndex);
        return { ok: true, match: m };
      }
      if (!expect("TEAM_PLACEMENT") || !hasTrack(turn) || !turn.hostGrade || !activeTeam) return wrongState();
      if (activeTeam.teamId !== action.teamId) return notYourTurn();
      if (action.slotIndex > activeTeam.timeline.length) return fail("INVALID_SLOT", "Posición inválida");
      place(m, turn, activeTeam, action.slotIndex, now);
      return { ok: true, match: m };
    }

    case "BONUS_DECISION":
      if (!expect("BONUS_DECISION") || !turn || !activeTeam) return wrongState();
      if (activeTeam.teamId !== action.teamId) return notYourTurn();
      // Una decisión que llega tras vencer el tiempo (antes de BONUS_EXPIRED) cuenta como pasar.
      turn.bonusAttempted = action.attempt && (!turn.timerEndsAt || now.getTime() < turn.timerEndsAt.getTime());
      turn.timerEndsAt = null;
      m.status = turn.bonusAttempted ? "HOST_BONUS_GRADING" : "TURN_SUMMARY";
      return { ok: true, match: m };

    case "BONUS_EXPIRED":
      if (!expect("BONUS_DECISION") || !turn?.timerEndsAt) return wrongState();
      if (now.getTime() + 100 < turn.timerEndsAt.getTime()) return fail("TIMER_NOT_EXPIRED", "El tiempo aún no termina");
      turn.bonusAttempted = false;
      turn.timerEndsAt = null;
      m.status = "TURN_SUMMARY";
      return { ok: true, match: m };

    case "GRADE_BONUS":
      if (!expect("HOST_BONUS_GRADING") || !turn || !activeTeam) return wrongState();
      // El bono nunca quita la carta: solo suma o resta puntos.
      activeTeam.score += action.approved ? m.settings.pointsBonusWin : m.settings.pointsBonusFail;
      turn.bonusApproved = action.approved;
      m.status = "TURN_SUMMARY";
      return { ok: true, match: m };

    case "STEAL": {
      if (!expect("STEAL_WINDOW") || !turn) return wrongState();
      // Un robo que llega tras vencer la ventana (antes de STEAL_EXPIRED) ya no cuenta.
      if (turn.timerEndsAt && now.getTime() >= turn.timerEndsAt.getTime()) return wrongState();
      if (!team(action.teamId)) return fail("TEAM_NOT_FOUND", "Equipo no encontrado");
      if (activeTeam?.teamId === action.teamId) return fail("CANNOT_STEAL", "No puedes robar tu propio turno");
      const thief = team(action.teamId)!;
      if (thief.skips < 1) return fail("NO_SKIPS", "Necesitas una ficha de Skip para robar");
      // El primero gana: la cola de la sala serializa y un segundo intento ya ve HOST_STEAL_GRADING (INVALID_STATE).
      thief.skips--;
      thief.skipsUsed++;
      turn.timerEndsAt = null;
      turn.stealerTeamId = action.teamId;
      m.status = "HOST_STEAL_GRADING";
      return { ok: true, match: m };
    }

    case "GRADE_STEAL": {
      if (!expect("HOST_STEAL_GRADING") || !turn) return wrongState();
      const thief = team(turn.stealerTeamId ?? "");
      if (!thief) return wrongState();
      turn.stealApproved = action.approved;
      if (action.approved) {
        // Título correcto: gana ficha de skip y coloca la carta (puntos al colocar).
        thief.skips++;
        m.status = "STEAL_PLACEMENT";
        if (thief.timeline.length === 0 && hasTrack(turn)) stealPlace(m, turn, thief, 0);
      } else {
        thief.score += m.settings.pointsStealFail;
        m.status = "TURN_SUMMARY";
      }
      return { ok: true, match: m };
    }

    case "STEAL_EXPIRED":
      if (!expect("STEAL_WINDOW") || !turn) return wrongState();
      // Una expiración prematura (setTimeout adelantado) se ignora.
      if (turn.timerEndsAt && now.getTime() + 100 < turn.timerEndsAt.getTime()) return fail("TIMER_NOT_EXPIRED", "El tiempo aún no termina");
      turn.timerEndsAt = null;
      advance(m, turn);
      return { ok: true, match: m };

    case "NEXT_TURN": {
      // STEAL_WINDOW: el host decide que nadie roba. TRIVIA_BUZZ: nadie pulsó el botón.
      // ponytail: salida de emergencia si el equipo (activo o ladrón) se fue en plena colocación; sin timer propio.
      // Va directo al siguiente turno (sin abrir robo): más simple y no deja la sala esperando al host dos veces.
      const stuck =
        (expect("TEAM_PLACEMENT") && activeTeam?.socketId === null) ||
        (expect("STEAL_PLACEMENT") && team(turn?.stealerTeamId ?? "")?.socketId === null);
      if (!(expect("TURN_SUMMARY", "STEAL_WINDOW", "TRIVIA_BUZZ") || stuck) || !turn) return wrongState();
      if (stuck && expect("TEAM_PLACEMENT")) turn.timelineCorrect = false;
      turn.timerEndsAt = null;
      advance(m, turn);
      return { ok: true, match: m };
    }
  }
}

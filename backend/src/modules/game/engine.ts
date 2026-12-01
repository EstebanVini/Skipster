/**
 * Motor de juego puro (sin I/O ni azar): `apply(match, action, now)` devuelve el siguiente estado o un error.
 * Implementa la máquina de estados (§2.4), la validación de la línea del tiempo (§2.2) y la puntuación (§2.3).
 * Autorización de rol (host vs equipo) la hace socket.ts; aquí solo se valida que el equipo sea el activo.
 */
import type { Card, Grade, Match, Player, Status, TurnTrack } from "./contract.js";

export const MAX_TEAMS = 8;

export type Action =
  | { type: "SET_HOST_SOCKET"; socketId: string | null }
  | { type: "SET_TEAM_SOCKET"; teamId: string; socketId: string | null }
  | { type: "JOIN_TEAM"; teamId: string; name: string; reconnectToken: string; socketId: string | null }
  | { type: "KICK_TEAM"; teamId: string }
  | { type: "UPDATE_SETTINGS"; turnTimerSeconds: number }
  | { type: "UPDATE_TEAM"; teamId: string; players: Player[] }
  | { type: "TOGGLE_READY"; teamId: string; isReady: boolean }
  /** `deck` ya barajado por el llamador. */
  | { type: "START"; deck: TurnTrack[] }
  | { type: "EMBED_CLOSED" }
  | { type: "USE_SKIP"; teamId: string }
  | { type: "SELECT_SLOT"; teamId: string; slotIndex: number }
  | { type: "TIMER_EXPIRED" }
  | { type: "GRADE_TURN"; grade: Grade }
  | { type: "BONUS_DECISION"; teamId: string; attempt: boolean }
  | { type: "GRADE_BONUS"; approved: boolean }
  | { type: "STEAL"; teamId: string }
  | { type: "GRADE_STEAL"; approved: boolean }
  | { type: "NEXT_TURN" };

export type Result = { ok: true; match: Match } | { ok: false; code: string; message: string };

const fail = (code: string, message: string): Result => ({ ok: false, code, message });

/** §2.2: válido si Y_izq ≤ Y ≤ Y_der (extremos ±∞). */
export function isSlotCorrect(timeline: Card[], slotIndex: number, year: number): boolean {
  if (slotIndex < 0 || slotIndex > timeline.length) return false;
  const left = slotIndex > 0 ? timeline[slotIndex - 1]!.releaseYear : -Infinity;
  const right = slotIndex < timeline.length ? timeline[slotIndex]!.releaseYear : Infinity;
  return left <= year && year <= right;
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

function draw(m: Match): TurnTrack | null {
  const track = m.deck.remaining.pop() ?? null;
  if (track) m.deck.usedTrackIds.push(track.spotifyId);
  return track;
}

function gameOverByScore(m: Match) {
  m.status = "GAME_OVER";
  const top = Math.max(...m.teams.map((t) => t.score));
  m.winnerTeamIds = m.teams.filter((t) => t.score === top).map((t) => t.teamId);
}

function startTurn(m: Match, teamIndex: number, turnNumber: number) {
  const track = draw(m);
  if (!track) return gameOverByScore(m);
  m.status = "TURN_AUDIO_PLAYBACK";
  m.currentTurn = {
    turnNumber,
    activeTeamIndex: teamIndex,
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
  };
}

export function apply(match: Match, action: Action, now: Date): Result {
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
      m.settings.turnTimerSeconds = action.turnTimerSeconds;
      return { ok: true, match: m };

    case "UPDATE_TEAM": {
      if (!expect("LOBBY")) return wrongState();
      const t = team(action.teamId);
      if (!t) return fail("TEAM_NOT_FOUND", "Equipo no encontrado");
      t.players = action.players;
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
        return fail("NOT_ENOUGH_TRACKS", `Se necesitan al menos ${needed} canciones jugables`);
      }
      m.deck = { remaining: [...action.deck], usedTrackIds: [] };
      for (const t of m.teams) {
        t.score = 0;
        t.timeline = [];
        for (let i = 0; i < m.settings.initialCards; i++) insertSorted(t.timeline, toCard(draw(m)!));
      }
      startTurn(m, 0, 1);
      return { ok: true, match: m };
    }

    case "EMBED_CLOSED":
      if (!expect("TURN_AUDIO_PLAYBACK") || !turn) return wrongState();
      m.status = "TURN_GUESSING_TIMER";
      turn.timerEndsAt = new Date(now.getTime() + m.settings.turnTimerSeconds * 1000);
      return { ok: true, match: m };

    case "USE_SKIP": {
      if (!expect("TURN_AUDIO_PLAYBACK", "TURN_GUESSING_TIMER") || !turn || !activeTeam) return wrongState();
      if (activeTeam.teamId !== action.teamId) return notYourTurn();
      if (turn.skipUsed) return fail("SKIP_USED", "Ya usaste el Skip en este turno");
      const next = draw(m);
      if (!next) return fail("DECK_EMPTY", "No quedan canciones para saltar");
      activeTeam.score += m.settings.pointsSkipPenalty;
      Object.assign(turn, { track: next, skipUsed: true, selectedSlotIndex: null, timerEndsAt: null });
      m.status = "TURN_AUDIO_PLAYBACK";
      return { ok: true, match: m };
    }

    case "GRADE_TURN":
      // El host califica mientras corre el timer; calificar lo detiene.
      if (!expect("TURN_GUESSING_TIMER") || !turn?.timerEndsAt) return wrongState();
      // Una calificación que llega tras vencer el tiempo (antes de que corra TIMER_EXPIRED) cuenta como NO.
      turn.hostGrade = now.getTime() >= turn.timerEndsAt.getTime() ? "NO" : action.grade;
      turn.timerEndsAt = null;
      // NO: sin colocación ni carta ni puntos; se abre el robo.
      if (turn.hostGrade === "NO") turn.timelineCorrect = false;
      m.status = turn.hostGrade === "NO" ? "STEAL_WINDOW" : "TEAM_PLACEMENT";
      return { ok: true, match: m };

    case "TIMER_EXPIRED":
      if (!expect("TURN_GUESSING_TIMER") || !turn?.timerEndsAt) return wrongState();
      // setTimeout puede adelantarse ~1 ms; una expiración vieja/prematura se ignora.
      if (now.getTime() + 100 < turn.timerEndsAt.getTime()) return fail("TIMER_NOT_EXPIRED", "El tiempo aún no termina");
      turn.hostGrade = "NO";
      turn.timelineCorrect = false;
      turn.timerEndsAt = null;
      m.status = "STEAL_WINDOW";
      return { ok: true, match: m };

    case "SELECT_SLOT": {
      if (!expect("TEAM_PLACEMENT") || !turn?.track || !turn.hostGrade || !activeTeam) return wrongState();
      if (activeTeam.teamId !== action.teamId) return notYourTurn();
      if (action.slotIndex > activeTeam.timeline.length) return fail("INVALID_SLOT", "Posición inválida");
      const s = m.settings;
      const correct = isSlotCorrect(activeTeam.timeline, action.slotIndex, turn.track.releaseYear);
      turn.selectedSlotIndex = action.slotIndex;
      turn.timelineCorrect = correct;
      if (!correct) {
        m.status = "STEAL_WINDOW";
        return { ok: true, match: m };
      }
      activeTeam.timeline.splice(action.slotIndex, 0, toCard(turn.track));
      activeTeam.score += (turn.hostGrade === "YES" ? s.pointsExact : s.pointsPartial);
      const bonus = turn.hostGrade === "YES" || (turn.hostGrade === "PARTIAL" && s.bonusOnPartial);
      m.status = bonus ? "BONUS_DECISION" : "TURN_SUMMARY";
      return { ok: true, match: m };
    }

    case "BONUS_DECISION":
      if (!expect("BONUS_DECISION") || !turn || !activeTeam) return wrongState();
      if (activeTeam.teamId !== action.teamId) return notYourTurn();
      turn.bonusAttempted = action.attempt;
      m.status = action.attempt ? "HOST_BONUS_GRADING" : "TURN_SUMMARY";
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
      if (!team(action.teamId)) return fail("TEAM_NOT_FOUND", "Equipo no encontrado");
      if (activeTeam?.teamId === action.teamId) return fail("CANNOT_STEAL", "No puedes robar tu propio turno");
      // El primero gana: la cola de la sala serializa y un segundo intento ya ve HOST_STEAL_GRADING (INVALID_STATE).
      turn.stealerTeamId = action.teamId;
      m.status = "HOST_STEAL_GRADING";
      return { ok: true, match: m };
    }

    case "GRADE_STEAL": {
      if (!expect("HOST_STEAL_GRADING") || !turn) return wrongState();
      const thief = team(turn.stealerTeamId ?? "");
      if (!thief) return wrongState();
      // Solo puntos: la carta no pasa a la línea del ladrón.
      thief.score += action.approved ? m.settings.pointsStealWin : m.settings.pointsStealFail;
      turn.stealApproved = action.approved;
      m.status = "TURN_SUMMARY";
      return { ok: true, match: m };
    }

    case "NEXT_TURN": {
      // STEAL_WINDOW: el host decide que nadie roba.
      // ponytail: salida de emergencia si el equipo activo se fue en plena colocación; sin timer propio.
      // Va directo al siguiente turno (sin abrir robo): más simple y no deja la sala esperando al host dos veces.
      const stuck = expect("TEAM_PLACEMENT") && activeTeam?.socketId === null;
      if (!(expect("TURN_SUMMARY", "STEAL_WINDOW") || stuck) || !turn) return wrongState();
      if (stuck) turn.timelineCorrect = false;
      const winner = m.teams.find((t) => t.timeline.length >= m.settings.targetTimelineLength);
      if (winner) {
        m.status = "GAME_OVER";
        m.winnerTeamIds = [winner.teamId];
        return { ok: true, match: m };
      }
      startTurn(m, (turn.activeTeamIndex + 1) % m.teams.length, turn.turnNumber + 1);
      return { ok: true, match: m };
    }
  }
}

/**
 * ÚNICO punto por donde el estado sale hacia los clientes (anti-cheat, maestro §3.3).
 * Se construye por lista blanca: nunca salen tokens, socketIds ni el mazo.
 */
import type { Card, Match, Status, Team } from "./contract.js";

/** Estados en los que los equipos pueden ver la canción del turno (no en el robo: deben adivinarla). */
const REVEALED: Status[] = ["TURN_SUMMARY", "GAME_OVER"];
/** Durante el bono el equipo adivina el álbum: se ocultan álbum, portada e id (abriría el track en Spotify). */
const BONUS: Status[] = ["BONUS_DECISION", "HOST_BONUS_GRADING"];

const publicTeam = (t: Team, timeline: Card[]) => ({
  teamId: t.teamId,
  name: t.name,
  connected: t.socketId !== null,
  isReady: t.isReady,
  score: t.score,
  skips: t.skips,
  skipsUsed: t.skipsUsed,
  players: t.players.map((p) => ({ playerId: p.playerId, name: p.name, playlistIds: [...p.playlistIds] })),
  timeline: timeline.map((c) => ({ ...c })),
});

function base(m: Match) {
  return {
    roomCode: m.roomCode,
    status: m.status,
    settings: { ...m.settings },
    deckRemaining: m.deck.remaining.length,
    winnerTeamIds: [...m.winnerTeamIds],
    serverNow: Date.now(),
  };
}

function turnBase(m: Match) {
  const t = m.currentTurn;
  if (!t) return null;
  return {
    turnNumber: t.turnNumber,
    // -1 (Trivia sin buzz) no existe en teams: sale null.
    activeTeamId: m.teams[t.activeTeamIndex]?.teamId ?? null,
    skipUsed: t.skipUsed,
    selectedSlotIndex: t.selectedSlotIndex,
    timerEndsAt: t.timerEndsAt?.getTime() ?? null,
    hostGrade: t.hostGrade,
    timelineCorrect: t.timelineCorrect,
    bonusAttempted: t.bonusAttempted,
    bonusApproved: t.bonusApproved,
    stealerTeamId: t.stealerTeamId,
    stealApproved: t.stealApproved,
    stealSlotIndex: t.stealSlotIndex,
    stealTimelineCorrect: t.stealTimelineCorrect,
  };
}

export function toHostView(m: Match) {
  const turn = turnBase(m);
  return {
    ...base(m),
    role: "host" as const,
    teams: m.teams.map((t) => publicTeam(t, t.timeline)),
    currentTurn: turn && { ...turn, track: m.currentTurn?.track ? { ...m.currentTurn.track } : null },
  };
}

export function toTeamView(m: Match, myTeamId: string) {
  const turn = turnBase(m);
  const activeId = m.currentTurn?.track?.spotifyId;
  const hideAlbum = BONUS.includes(m.status);
  const scrub = (cards: Card[]) =>
    hideAlbum ? cards.map((c) => (c.spotifyId === activeId ? { ...c, spotifyId: "", album: null, coverUrl: null } : c)) : cards;
  return {
    ...base(m),
    role: "team" as const,
    myTeamId,
    teams: m.teams.map((t) => publicTeam(t, scrub(t.timeline))),
    currentTurn: turn && {
      ...turn,
      track: REVEALED.includes(m.status) && m.currentTurn?.track ? { ...m.currentTurn.track } : null,
    },
  };
}

export type HostView = ReturnType<typeof toHostView>;
export type TeamView = ReturnType<typeof toTeamView>;

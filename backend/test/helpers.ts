import { settingsSchema, type DeckTrack, type Match, type TurnTrack } from "../src/modules/game/contract.js";
import { apply, type Action } from "../src/modules/game/engine.js";

export const track = (id: string, year: number): TurnTrack => ({
  spotifyId: id,
  title: `Title ${id}`,
  artist: `Artist ${id}`,
  album: `Album ${id}`,
  releaseYear: year,
  coverUrl: `https://img/${id}`,
  sourcePlaylistOwner: "Ana",
});

/** Canción del mazo con equipos dueños (solo para tests de deckMode). */
export const owned = (t: TurnTrack, ownerTeamIds: string[]): DeckTrack => ({ ...t, ownerTeamIds });
const toDeck = (t: TurnTrack | DeckTrack): DeckTrack => ({ ownerTeamIds: [], ...t });

export function lobby(settings: Partial<Match["settings"]> = {}): Match {
  const now = new Date(0);
  return {
    roomCode: "SKP-1234",
    hostSocketId: null,
    hostToken: "00000000-0000-4000-8000-000000000000",
    status: "LOBBY",
    // Los tests usan el timer inmediato salvo que pidan el recorrido guiado.
    settings: settingsSchema.parse({ guidedTour: false, ...settings }),
    teams: [],
    deck: { remaining: [], usedTrackIds: [] },
    currentTurn: null,
    winnerTeamIds: [],
    createdAt: now,
    updatedAt: now,
  };
}

export function must(m: Match, action: Action, now = new Date(1_000)): Match {
  const r = apply(m, action, now);
  if (!r.ok) throw new Error(`${action.type} falló: ${r.code}`);
  return r.match;
}

/**
 * Partida con equipos A y B listos. El mazo se saca con pop(): el último elemento sale primero.
 * Cartas iniciales (initialCards: 1 salvo que se indique): A recibe 2000, B recibe 1990. Primera canción del turno: `first`.
 */
export function started(rest: (TurnTrack | DeckTrack)[], first: TurnTrack | DeckTrack, settings: Partial<Match["settings"]> = {}): Match {
  let m = lobby({ initialCards: 1, ...settings });
  for (const id of ["A", "B"]) {
    m = must(m, { type: "JOIN_TEAM", teamId: id, name: `Team ${id}`, reconnectToken: `tok-${id}`, socketId: null });
    m = must(m, { type: "UPDATE_TEAM", teamId: id, players: [{ playerId: `p${id}`, name: `P${id}`, playlistIds: ["pl"] }] });
    m = must(m, { type: "TOGGLE_READY", teamId: id, isReady: true });
  }
  const initial = m.settings.initialCards > 0 ? [track("initB", 1990), track("initA", 2000)] : [];
  return must(m, { type: "START", deck: [...rest, first, ...initial].map(toDeck) });
}

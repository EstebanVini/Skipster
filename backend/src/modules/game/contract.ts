/**
 * Contrato congelado (B2.0) entre backend y Flutter. Fuente: maestro §6.2 y §7.2.
 * Diferencias con el maestro, a propósito:
 *  - `deck.remaining` guarda la canción completa (no solo el id) para que el motor sea puro.
 *  - Todos los eventos responden por *ack*: `{ ok: true, teamId?, reconnectToken? }` o `{ ok: false, code, message }`.
 *    El cliente debe usar `emitWithAck`; `room:error` queda para avisos no solicitados
 *    (`KICKED`, `SESSION_REPLACED`) y para eventos emitidos sin ack.
 *  - `room:join_team` con un `reconnectToken` desconocido falla con `INVALID_TOKEN` (borrar la sesión guardada).
 *  - Los estados incluyen `serverNow` (ms) para que el cliente corrija el desfase de reloj del timer.
 *  - Settings extra: `initialCards` (cartas iniciales por equipo) y `bonusOnPartial`.
 *  - `timerEndsAt` y `serverNow` salen como epoch en milisegundos.
 *  - `winnerTeamIds: string[]` en lugar de `winnerTeamId` para representar empates.
 *  - Evento extra `host:kick_team { roomCode, teamId }` (solo en LOBBY) para sacar equipos intrusos.
 *  - `host:update_settings { roomCode, settings: <parcial de ajustes> }` (solo LOBBY; se fusiona con los
 *    actuales y se valida con `settingsSchema`; `INVALID_INPUT` si no cumple) y `host:cancel_room { roomCode }`
 *    (avisa a los equipos con `room:error` `ROOM_CANCELLED` y borra la sala).
 *  - `room:join_team.teamName` es opcional: sin nombre el servidor asigna `Equipo N` (único).
 *  - Flujo clásico: TURN_AUDIO_PLAYBACK → TURN_GUESSING_TIMER → grade_turn YES/PARTIAL ⇒ TEAM_PLACEMENT → select_slot.
 *    grade_turn NO, timer vencido o colocación incorrecta ⇒ STEAL_WINDOW (5 s: `timerEndsAt`; al vencer el servidor
 *    avanza solo al siguiente turno con STEAL_EXPIRED).
 *    STEAL_WINDOW → team:steal (equipo no activo, gasta 1 ficha de Skip, el primero gana) → HOST_STEAL_GRADING →
 *    host:grade_steal: aprobado ⇒ STEAL_PLACEMENT (el ladrón elige hueco con team:select_slot) → TURN_SUMMARY;
 *    rechazado ⇒ `pointsStealFail` y TURN_SUMMARY. host:next_turn en STEAL_WINDOW = nadie roba.
 *  - Modo TRIVIA (`gameMode`): `activeTeamIndex = -1` (sanitize: `activeTeamId: null`) hasta que un equipo envía
 *    `team:buzz` en TURN_AUDIO_PLAYBACK o TRIVIA_BUZZ (audio ya cerrado); el primero toma el turno y arranca su timer
 *    (TURN_GUESSING_TIMER). Falla (NO, timer, colocación incorrecta) ⇒ `pointsTriviaFail`. host:next_turn vale en TRIVIA_BUZZ.
 *  - Skip: `Team.skips` son fichas (se gana 1 con grade YES o robo aprobado); saltar exige ficha (`NO_SKIPS` sin fichas).
 *    `pointsSkipPenalty` ya no se usa; sigue en los ajustes para no romper APKs viejos que lo leen.
 *    Robar cuesta 1 ficha (`NO_SKIPS` sin fichas). `Team.skipsUsed` cuenta las fichas gastadas (skip o robo).
 *  - Mazo: cada canción del deck lleva `ownerTeamIds` (solo servidor; nunca sale por sanitize ni pasa a Turn.track).
 *  - BONUS_DECISION tiene cuenta atrás (`timerEndsAt` = ahora + `bonusDecisionSeconds`); al vencer el servidor pasa
 *    solo (BONUS_EXPIRED ⇒ TURN_SUMMARY sin intento de bono).
 *  - Recorrido guiado (`guidedTour`): en la primera ronda (turnNumber <= nº de equipos) TURN_GUESSING_TIMER empieza
 *    con `timerEndsAt = null` (pausado) hasta `host:start_timer`; se puede calificar igual con el timer pausado.
 *  - Victoria: `winCondition` BOTH | POINTS | CARDS con `targetPoints` y `targetTimelineLength`; se revisa tras cada
 *    acción, así que la partida termina en cuanto un equipo cumple (aunque sea a mitad de turno).
 *  - Línea vacía: al calificar YES/PARTIAL (o aprobar un robo) la carta se coloca sola en el hueco 0.
 *  - Al cambiar `gameMode` sin `targetPoints` en el parcial, el objetivo pasa a 500 (Trivia) o 1000 (Clásico).
 *  - `lobby:rename_team { roomCode, teamName }` (solo LOBBY; `NAME_TAKEN` si choca).
 *  - `host:cancel_room` vale en cualquier estado (también con la partida iniciada).
 *  - `host:update_team { roomCode, teamId, players }` (partida en curso): el host cambia las playlists de un equipo;
 *    el mazo restante se rearma con las playlists nuevas (sin las canciones ya jugadas). `NOT_ENOUGH_TRACKS` si queda vacío.
 */
import { z } from "zod";

export type Status =
  | "LOBBY"
  | "TURN_AUDIO_PLAYBACK"
  | "TURN_GUESSING_TIMER"
  | "TEAM_PLACEMENT"
  | "BONUS_DECISION"
  | "HOST_BONUS_GRADING"
  | "TRIVIA_BUZZ"
  | "STEAL_WINDOW"
  | "HOST_STEAL_GRADING"
  | "STEAL_PLACEMENT"
  | "TURN_SUMMARY"
  | "GAME_OVER";
export type Grade = "YES" | "PARTIAL" | "NO";

export const settingsObject = z.object({
  targetTimelineLength: z.int().min(2).max(50).default(10),
  turnTimerSeconds: z.int().min(10).max(300).default(30),
  /** Segundos que tiene el equipo para decidir si intenta el bono de álbum; al vencer, pasa. */
  bonusDecisionSeconds: z.int().min(3).max(60).default(10),
  initialCards: z.int().min(0).max(3).default(0),
  bonusOnPartial: z.boolean().default(false),
  pointsExact: z.int().min(0).max(1000).default(100),
  pointsPartial: z.int().min(0).max(1000).default(50),
  pointsSkipPenalty: z.int().min(-1000).max(0).default(-75),
  pointsBonusWin: z.int().min(0).max(1000).default(50),
  pointsBonusFail: z.int().min(-1000).max(0).default(-25),
  pointsStealWin: z.int().min(0).max(1000).default(50),
  pointsStealFail: z.int().min(-1000).max(0).default(-25),
  pointsTriviaFail: z.int().min(-1000).max(0).default(-25),
  gameMode: z.enum(["CLASSIC", "TRIVIA"]).default("CLASSIC"),
  deckMode: z.enum(["MIXED", "OWN", "INVERTED"]).default("MIXED"),
  winCondition: z.enum(["BOTH", "POINTS", "CARDS"]).default("BOTH"),
  targetPoints: z.int().min(50).max(100000).default(1000),
  /** Recorrido guiado en la primera ronda; pausa el timer de adivinanza hasta `host:start_timer`. */
  guidedTour: z.boolean().default(true),
  /** El celular del host pasa entre equipos (solo cambia la UI del host). */
  passHost: z.boolean().default(false),
});
export const settingsSchema = settingsObject
  // Si no, los equipos "ganan" con sus cartas iniciales en el primer turno.
  .refine((s) => s.initialCards < s.targetTimelineLength, {
    message: "initialCards debe ser menor que targetTimelineLength",
  });
export type Settings = z.infer<typeof settingsSchema>;

export interface Card {
  spotifyId: string;
  title: string;
  artist: string;
  album: string | null;
  releaseYear: number;
  coverUrl: string | null;
}

export interface TurnTrack extends Card {
  /** Nombre del jugador que aportó la playlist. */
  sourcePlaylistOwner: string | null;
}

/** Canción del mazo: solo vive en el servidor. `ownerTeamIds` = equipos cuyas playlists la contienen. */
export interface DeckTrack extends TurnTrack {
  ownerTeamIds: string[];
}

export interface Player {
  playerId: string;
  name: string;
  playlistIds: string[];
}

export interface Team {
  teamId: string;
  name: string;
  socketId: string | null;
  reconnectToken: string;
  isReady: boolean;
  score: number;
  /** Fichas de Skip (gratis). */
  skips: number;
  /** Fichas gastadas en la partida (skip o robo). */
  skipsUsed: number;
  players: Player[];
  /** Siempre ordenada ascendentemente por releaseYear. */
  timeline: Card[];
}

export interface Turn {
  turnNumber: number;
  /** -1 en modo TRIVIA hasta que un equipo pulsa el botón (`team:buzz`). */
  activeTeamIndex: number;
  track: TurnTrack | null;
  skipUsed: boolean;
  selectedSlotIndex: number | null;
  timerEndsAt: Date | null;
  hostGrade: Grade | null;
  timelineCorrect: boolean | null;
  bonusAttempted: boolean;
  bonusApproved: boolean | null;
  stealerTeamId: string | null;
  stealApproved: boolean | null;
  /** Hueco elegido por el ladrón en STEAL_PLACEMENT. */
  stealSlotIndex: number | null;
  stealTimelineCorrect: boolean | null;
}

export interface Match {
  roomCode: string;
  hostSocketId: string | null;
  hostToken: string;
  status: Status;
  settings: Settings;
  teams: Team[];
  deck: { remaining: DeckTrack[]; usedTrackIds: string[] };
  currentTurn: Turn | null;
  /** Varios ids = empate (mazo agotado con puntajes iguales). */
  winnerTeamIds: string[];
  createdAt: Date;
  updatedAt: Date;
}

// ---- Payloads cliente → servidor (validados con Zod en socket.ts) ----

export const ROOM_CODE_RE = /^SKP-\d{4}$/;
const roomCode = z.string().regex(ROOM_CODE_RE);
const token = z.uuid();
// Sin caracteres de control/invisibles ni espacios repetidos: "Equipo 1\u200B" no debe pasar por otro nombre.
const name = z
  .string()
  .max(200)
  .transform((s) => s.normalize("NFKC").replace(/[\p{C}\p{Zl}\p{Zp}]/gu, "").replace(/\s+/g, " ").trim())
  .pipe(z.string().min(1).max(40));

const players = z
  .array(z.object({ name, playlistIds: z.array(z.string().regex(/^[a-zA-Z0-9]{1,64}$/)).max(10) }))
  .max(10);

export const payloads = {
  "room:join_host": z.object({ roomCode, hostToken: token }),
  "room:join_team": z.object({ roomCode, teamName: name.optional(), reconnectToken: token.optional() }),
  "lobby:update_team": z.object({ roomCode, teamId: z.string().optional(), players }),
  "lobby:rename_team": z.object({ roomCode, teamId: z.string().optional(), teamName: name }),
  "lobby:toggle_ready": z.object({ roomCode, teamId: z.string().optional(), isReady: z.boolean() }),
  "game:start": z.object({ roomCode }),
  "host:embed_closed": z.object({ roomCode }),
  "team:use_skip": z.object({ roomCode }),
  "team:select_slot": z.object({ roomCode, slotIndex: z.int().min(0).max(100) }),
  "host:grade_turn": z.object({ roomCode, grade: z.enum(["YES", "PARTIAL", "NO"]) }),
  "team:bonus_decision": z.object({ roomCode, attemptBonus: z.boolean() }),
  "host:grade_bonus": z.object({ roomCode, approved: z.boolean() }),
  "team:steal": z.object({ roomCode }),
  "host:grade_steal": z.object({ roomCode, approved: z.boolean() }),
  "host:next_turn": z.object({ roomCode }),
  "host:start_timer": z.object({ roomCode }),
  "host:kick_team": z.object({ roomCode, teamId: z.uuid() }),
  "team:buzz": z.object({ roomCode }),
  // ponytail: parcial sin validar aquí (`.partial()` de Zod 4 rellena defaults y pisaría ajustes); valida el motor con settingsSchema.
  "host:update_settings": z.object({ roomCode, settings: z.record(z.string().max(40), z.unknown()) }),
  "host:cancel_room": z.object({ roomCode }),
  "host:update_team": z.object({ roomCode, teamId: z.uuid(), players }),
} as const;
export type ClientEvent = keyof typeof payloads;

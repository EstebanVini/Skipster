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
 *  - Eventos extra solo en LOBBY: `host:update_settings { roomCode, turnTimerSeconds }` y `host:cancel_room { roomCode }`
 *    (esta última avisa a los equipos con `room:error` `ROOM_CANCELLED` y borra la sala).
 *  - Flujo del turno: TURN_AUDIO_PLAYBACK → TURN_GUESSING_TIMER → grade_turn YES/PARTIAL ⇒ TEAM_PLACEMENT → select_slot.
 *    grade_turn NO o timer vencido ⇒ STEAL_WINDOW (sin colocación); colocación incorrecta ⇒ STEAL_WINDOW.
 *    STEAL_WINDOW → team:steal (equipo no activo, el primero gana) → HOST_STEAL_GRADING → host:grade_steal → TURN_SUMMARY;
 *    o host:next_turn (nadie roba).
 */
import { z } from "zod";

export type Status =
  | "LOBBY"
  | "TURN_AUDIO_PLAYBACK"
  | "TURN_GUESSING_TIMER"
  | "TEAM_PLACEMENT"
  | "BONUS_DECISION"
  | "HOST_BONUS_GRADING"
  | "STEAL_WINDOW"
  | "HOST_STEAL_GRADING"
  | "TURN_SUMMARY"
  | "GAME_OVER";
export type Grade = "YES" | "PARTIAL" | "NO";

export const settingsObject = z.object({
  targetTimelineLength: z.int().min(2).max(50).default(10),
  turnTimerSeconds: z.int().min(10).max(300).default(30),
  initialCards: z.int().min(0).max(3).default(0),
  bonusOnPartial: z.boolean().default(false),
  pointsExact: z.int().min(0).max(1000).default(100),
  pointsPartial: z.int().min(0).max(1000).default(50),
  pointsSkipPenalty: z.int().min(-1000).max(0).default(-25),
  pointsBonusWin: z.int().min(0).max(1000).default(50),
  pointsBonusFail: z.int().min(-1000).max(0).default(-25),
  pointsStealWin: z.int().min(0).max(1000).default(50),
  pointsStealFail: z.int().min(-1000).max(0).default(-25),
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
  players: Player[];
  /** Siempre ordenada ascendentemente por releaseYear. */
  timeline: Card[];
}

export interface Turn {
  turnNumber: number;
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
}

export interface Match {
  roomCode: string;
  hostSocketId: string | null;
  hostToken: string;
  status: Status;
  settings: Settings;
  teams: Team[];
  deck: { remaining: TurnTrack[]; usedTrackIds: string[] };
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
const name = z.string().trim().min(1).max(40);

export const payloads = {
  "room:join_host": z.object({ roomCode, hostToken: token }),
  "room:join_team": z.object({ roomCode, teamName: name.optional(), reconnectToken: token.optional() }),
  "lobby:update_team": z.object({
    roomCode,
    teamId: z.string().optional(),
    players: z
      .array(z.object({ name, playlistIds: z.array(z.string().regex(/^[a-zA-Z0-9]{1,64}$/)).max(10) }))
      .max(10),
  }),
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
  "host:kick_team": z.object({ roomCode, teamId: z.uuid() }),
  "host:update_settings": z.object({ roomCode, turnTimerSeconds: z.int().min(10).max(300) }),
  "host:cancel_room": z.object({ roomCode }),
} as const;
export type ClientEvent = keyof typeof payloads;

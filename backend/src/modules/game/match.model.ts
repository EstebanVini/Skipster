import { randomInt, randomUUID } from "node:crypto";
import { MongoServerError } from "mongodb";
import { mongo } from "../../config/db.js";
import { settingsObject, type Match, type Settings } from "./contract.js";

/** Respaldo: el barrido de socket.ts cancela a los 15 min; el índice TTL borra lo que quede (p. ej. servidor apagado). */
const ABANDONED_AFTER_S = 24 * 3600;

export const matches = () => mongo.db().collection<Match>("matches");

export async function ensureMatchIndexes() {
  await matches().createIndexes([
    { key: { roomCode: 1 }, unique: true },
    { key: { updatedAt: 1 }, expireAfterSeconds: ABANDONED_AFTER_S },
    // Re-armado de timers al arrancar el servidor.
    { key: { status: 1 } },
  ]);
}

export async function findMatch(roomCode: string): Promise<Match | null> {
  const m = await matches().findOne({ roomCode }, { projection: { _id: 0 } });
  // Partidas guardadas antes de agregar un ajuste nuevo: se completan con sus defaults.
  if (m) {
    m.settings = settingsObject.parse(m.settings);
    for (const t of m.teams) t.skipsUsed ??= 0;
  }
  return m;
}

export async function deleteMatch(roomCode: string) {
  await matches().deleteOne({ roomCode });
}

export async function saveMatch(m: Match) {
  await matches().replaceOne({ roomCode: m.roomCode }, m);
}

export async function createMatch(settings: Settings): Promise<Match> {
  const now = new Date();
  for (let attempt = 0; attempt < 10; attempt++) {
    const match: Match = {
      roomCode: `SKP-${randomInt(1000, 10000)}`,
      hostSocketId: null,
      hostToken: randomUUID(),
      status: "LOBBY",
      settings,
      teams: [],
      deck: { remaining: [], usedTrackIds: [] },
      currentTurn: null,
      winnerTeamIds: [],
      createdAt: now,
      updatedAt: now,
    };
    try {
      // insertOne agrega _id al objeto; se devuelve una copia sin él.
      await matches().insertOne({ ...match });
      return match;
    } catch (err) {
      if (err instanceof MongoServerError && err.code === 11000) continue; // roomCode repetido
      throw err;
    }
  }
  // ponytail: 9000 códigos posibles; ampliar a 5-6 dígitos si hay muchas salas simultáneas.
  throw new Error("No se pudo generar un código de sala único");
}

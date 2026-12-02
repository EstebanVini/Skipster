import { setTimeout as sleep } from "node:timers/promises";
import { prisma, redis } from "../../config/db.js";
import { hitLimit } from "../../middlewares/rateLimit.js";
import { lookupMetadata, mapLimit, type Provider } from "./enrich.js";

const INTERVAL_MS = 60_000;
const BATCH = 10;
const MAX_ATTEMPTS = 5;
const CONCURRENCY = 2;
const PLAYLIST_CONCURRENCY = 5;
const PLAYLIST_ROUNDS = 60;
const ROUND_PAUSE_MS = 5_000;

/**
 * Cupo global (todas las búsquedas juntas) por debajo de los límites públicos:
 * iTunes ~20 req/min por IP; Deezer 50 req/5 s (cada búsqueda en Deezer son 2 requests).
 */
const PROVIDER_QUOTA: Record<Provider, [max: number, windowSec: number]> = { itunes: [18, 60], deezer: [20, 5] };
const allowProvider = async (p: Provider) => !(await hitLimit(redis, `ratelimit:provider:${p}`, ...PROVIDER_QUOTA[p]));

interface PendingTrack {
  spotifyId: string;
  title: string;
  artist: string;
}
const PENDING_SELECT = { spotifyId: true, title: true, artist: true } as const;

/** Busca metadatos y guarda cada resultado. Devuelve las que fallaron por cupo/proveedor caído (para reintentar). */
async function enrichTracks(
  tracks: PendingTrack[],
  concurrency: number,
  fetchFn: typeof fetch,
  bumpTransient: boolean,
): Promise<PendingTrack[]> {
  const retry = await mapLimit(tracks, concurrency, async (t) => {
    try {
      const { meta, transient } = await lookupMetadata(t.title, t.artist, fetchFn, allowProvider);
      const found = meta.releaseYear !== null;
      // La tarea por playlist reintenta en memoria: no escribe nada por cada rechazo de cupo.
      if (transient && !found && !bumpTransient) return t;
      await prisma.track.update({
        where: { spotifyId: t.spotifyId },
        data: {
          // Un fallo transitorio (cupo/proveedor caído) no gasta intentos, solo manda la canción al final de la cola.
          // ponytail: con un proveedor caído para siempre reintenta sin tope a ritmo de 10/min.
          ...(transient && !found ? { updatedAt: new Date() } : { enrichmentAttempts: { increment: 1 } }),
          ...(found
            ? {
                album: meta.album?.slice(0, 255) ?? null,
                releaseYear: meta.releaseYear,
                coverUrl: meta.coverUrl,
                enrichmentSource: meta.source,
                isPlayable: true,
              }
            : {}),
        },
      });
      return transient && !found ? t : null;
    } catch (err) {
      console.error(`[enrich] falló ${t.spotifyId}`, err);
      // Cuenta como intento: si no, una canción "veneno" se queda al frente de la cola y bloquea el resto.
      await prisma.track
        .update({ where: { spotifyId: t.spotifyId }, data: { enrichmentAttempts: { increment: 1 } } })
        .catch((e: unknown) => console.error("[enrich] no se pudo contar el intento", e));
      return null;
    }
  });
  return retry.filter((t): t is PendingTrack => t !== null);
}

/** Un barrido global: reintenta metadatos de canciones no jugables (las que dejó a medias una importación o un reinicio). */
export async function runEnrichmentSweep(fetchFn: typeof fetch = fetch): Promise<void> {
  const tracks = await prisma.track.findMany({
    where: { isPlayable: false, enrichmentAttempts: { lt: MAX_ATTEMPTS } },
    orderBy: { updatedAt: "asc" },
    take: BATCH,
    select: PENDING_SELECT,
  });
  await enrichTracks(tracks, CONCURRENCY, fetchFn, true);
}

const enriching = new Set<string>();

/**
 * Enriquece las canciones pendientes de una playlist sin bloquear la importación. Una sola tarea por playlist;
 * lo que el cupo de proveedores deja fuera se reintenta cada 5 s (hasta 60 rondas, ~5 min) y el resto lo recoge el barrido.
 * ponytail: tarea en memoria; si el proceso se reinicia a media tarea, el barrido global la termina (más lento).
 */
export async function enrichPlaylistInBackground(playlistId: string, fetchFn: typeof fetch = fetch): Promise<void> {
  if (enriching.has(playlistId)) return;
  enriching.add(playlistId);
  try {
    let pending: PendingTrack[] = await prisma.track.findMany({
      where: { isPlayable: false, enrichmentAttempts: { lt: MAX_ATTEMPTS }, playlists: { some: { playlistId } } },
      select: PENDING_SELECT,
    });
    for (let round = 0; pending.length > 0 && round < PLAYLIST_ROUNDS; round++) {
      if (round > 0) await sleep(ROUND_PAUSE_MS);
      pending = await enrichTracks(pending, PLAYLIST_CONCURRENCY, fetchFn, false);
    }
    if (pending.length > 0) {
      console.warn(`[enrich] playlist ${playlistId}: ${pending.length} pendientes tras ${PLAYLIST_ROUNDS} rondas; las termina el barrido`);
    }
  } catch (err) {
    console.error(`[enrich] tarea de la playlist ${playlistId} falló`, err);
  } finally {
    enriching.delete(playlistId);
  }
}

/** Arranca el barrido periódico; `stop()` espera al barrido en curso. Sin solapamiento. */
export function startEnrichmentSweep(intervalMs = INTERVAL_MS) {
  let running: Promise<unknown> | null = null;
  const timer = setInterval(() => {
    if (running) return;
    running = runEnrichmentSweep()
      .catch((err: unknown) => console.error("[enrich-sweep] barrido fallido", err))
      .finally(() => (running = null));
  }, intervalMs);
  timer.unref();
  return {
    async stop() {
      clearInterval(timer);
      await running;
    },
  };
}

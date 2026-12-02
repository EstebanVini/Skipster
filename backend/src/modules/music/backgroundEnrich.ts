import { prisma, redis } from "../../config/db.js";
import { lookupMetadata, mapLimit } from "./enrich.js";
import { allowProvider } from "./playlistService.js";

const INTERVAL_MS = 60_000;
const BATCH = 10;
const MAX_ATTEMPTS = 5;
const CONCURRENCY = 2;

/** Un barrido: reintenta metadatos de canciones no jugables. Devuelve cuántas quedaron jugables. */
export async function runEnrichmentSweep(fetchFn: typeof fetch = fetch): Promise<number> {
  const tracks = await prisma.track.findMany({
    where: { isPlayable: false, enrichmentAttempts: { lt: MAX_ATTEMPTS } },
    orderBy: { updatedAt: "asc" },
    take: BATCH,
    select: { spotifyId: true, title: true, artist: true },
  });
  const results = await mapLimit(tracks, CONCURRENCY, async (t) => {
    try {
      const { meta, transient } = await lookupMetadata(t.title, t.artist, fetchFn, allowProvider);
      const found = meta.releaseYear !== null;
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
      return found ? t.spotifyId : null;
    } catch (err) {
      console.error(`[enrich-sweep] falló ${t.spotifyId}`, err);
      // Cuenta como intento: si no, una canción "veneno" se queda al frente de la cola y bloquea el resto.
      await prisma.track
        .update({ where: { spotifyId: t.spotifyId }, data: { enrichmentAttempts: { increment: 1 } } })
        .catch((e: unknown) => console.error("[enrich-sweep] no se pudo contar el intento", e));
      return null;
    }
  });
  const fixed = results.filter((id): id is string => id !== null);
  if (fixed.length === 0) return 0;

  // Las playlists afectadas pierden su caché (cambia playableTracks); si quedaron completas, se marcan sincronizadas.
  const links = await prisma.playlistTrack.findMany({ where: { trackSpotifyId: { in: fixed } }, select: { playlistId: true }, distinct: ["playlistId"] });
  for (const { playlistId } of links) {
    const pending = await prisma.playlistTrack.count({ where: { playlistId, track: { isPlayable: false } } });
    if (pending === 0) await prisma.playlist.update({ where: { id: playlistId }, data: { lastSyncedAt: new Date() } });
    await redis.del(`playlist:${playlistId}`);
  }
  return fixed.length;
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

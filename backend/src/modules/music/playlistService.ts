import { prisma, redis } from "../../config/db.js";
import { env } from "../../config/env.js";
import { assertRateLimit, hitLimit } from "../../middlewares/rateLimit.js";
import { lookupMetadata, mapLimit, type Metadata, type Provider } from "./enrich.js";
import { registerPlayers } from "../players/service.js";
import { fetchPlaylist } from "./workerClient.js";

export interface PlaylistSummary {
  id: string;
  name: string;
  owner: string | null;
  totalTracks: number;
  playableTracks: number;
}

const DAY_S = 86_400;
const ENRICH_TTL_S = 7 * DAY_S;
const ENRICH_CONCURRENCY = 5;

async function summarize(id: string): Promise<PlaylistSummary | null> {
  const pl = await prisma.playlist.findUnique({ where: { id } });
  if (!pl) return null;
  const playableTracks = await prisma.playlistTrack.count({ where: { playlistId: id, track: { isPlayable: true } } });
  return { id, name: pl.name, owner: pl.owner, totalTracks: pl.trackCount, playableTracks };
}

/**
 * Cupo global (todas las importaciones juntas) por debajo de los límites públicos:
 * iTunes ~20 req/min por IP; Deezer 50 req/5 s (cada búsqueda en Deezer son 2 requests).
 */
const PROVIDER_QUOTA: Record<Provider, [max: number, windowSec: number]> = { itunes: [18, 60], deezer: [20, 5] };
export const allowProvider = async (p: Provider) => !(await hitLimit(redis, `ratelimit:provider:${p}`, ...PROVIDER_QUOTA[p]));

async function enrichCached(spotifyId: string, title: string, artist: string): Promise<{ meta: Metadata; transient: boolean }> {
  const key = `track:enrich:${spotifyId}`;
  const cached = await redis.get(key);
  if (cached) return { meta: JSON.parse(cached) as Metadata, transient: false };
  const result = await lookupMetadata(title, artist, fetch, allowProvider);
  // Un "none" por límite de proveedor no se cachea: se reintenta en la próxima sincronización.
  if (!result.transient) await redis.set(key, JSON.stringify(result.meta), "EX", ENRICH_TTL_S);
  return result;
}

/** Caché por niveles: Redis → PostgreSQL (<24 h) → Worker + enriquecimiento. */
export async function importPlaylist(id: string, clientIp: string): Promise<PlaylistSummary> {
  const summary = await importPlaylistCached(id, clientIp);
  // Registrar al dueño también si vino de caché: la playlist pudo importarse antes de existir el jugador.
  if (summary.owner) {
    await registerPlayers([{ name: summary.owner, playlistIds: [id] }]).catch((err: unknown) =>
      console.error(`[players] no se pudo registrar al dueño de ${id}`, err),
    );
  }
  return summary;
}

async function importPlaylistCached(id: string, clientIp: string): Promise<PlaylistSummary> {
  const cacheKey = `playlist:${id}`;
  const cached = await redis.get(cacheKey);
  if (cached) return JSON.parse(cached) as PlaylistSummary;

  const existing = await prisma.playlist.findUnique({ where: { id }, select: { lastSyncedAt: true } });
  if (existing && Date.now() - existing.lastSyncedAt.getTime() < DAY_S * 1000) {
    const summary = await summarize(id);
    if (summary) {
      await redis.set(cacheKey, JSON.stringify(summary), "EX", DAY_S);
      return summary;
    }
  }

  // Solo las importaciones que llegan al Worker cuentan. 20/min por IP: un grupo entero en el mismo Wi-Fi comparte IP.
  await assertRateLimit(redis, `ratelimit:import:${clientIp}`, 20, 60);
  const playlist = await fetchPlaylist(id, { url: env.SPOTIFY_WORKER_URL, secret: env.SPOTIFY_WORKER_SECRET });

  const known = await prisma.track.findMany({
    where: { spotifyId: { in: playlist.tracks.map((t) => t.spotifyId) }, isPlayable: true },
    select: { spotifyId: true },
  });
  const knownIds = new Set(known.map((t) => t.spotifyId));
  const pending = playlist.tracks.filter((t) => !knownIds.has(t.spotifyId));
  const enriched = await mapLimit(pending, ENRICH_CONCURRENCY, async (t) => ({
    t,
    ...(await enrichCached(t.spotifyId, t.title, t.artist)),
  }));
  // Si algún proveedor estaba saturado, la sincronización queda "vieja" para reintentar en la próxima importación.
  const incomplete = enriched.some((e) => e.transient);
  const syncedAt = incomplete ? new Date(0) : new Date();

  await prisma.$transaction([
    prisma.playlist.upsert({
      where: { id },
      create: { id, name: playlist.name, owner: playlist.owner, trackCount: playlist.tracks.length, lastSyncedAt: syncedAt },
      update: { name: playlist.name, owner: playlist.owner, trackCount: playlist.tracks.length, lastSyncedAt: syncedAt },
    }),
    ...enriched.map(({ t, meta }) => {
      const data = {
        title: t.title.slice(0, 255),
        artist: t.artist.slice(0, 255),
        album: meta.album?.slice(0, 255) ?? null,
        releaseYear: meta.releaseYear,
        durationMs: t.durationMs,
        spotifyUrl: `https://open.spotify.com/track/${t.spotifyId}`,
        coverUrl: meta.coverUrl,
        enrichmentSource: meta.source,
        isPlayable: meta.releaseYear !== null,
      };
      return prisma.track.upsert({ where: { spotifyId: t.spotifyId }, create: { spotifyId: t.spotifyId, ...data }, update: data });
    }),
    prisma.playlistTrack.deleteMany({ where: { playlistId: id } }),
    prisma.playlistTrack.createMany({
      data: playlist.tracks.map((t) => ({ playlistId: id, trackSpotifyId: t.spotifyId })),
      skipDuplicates: true,
    }),
  ]);

  const summary = (await summarize(id))!;
  if (!incomplete) await redis.set(cacheKey, JSON.stringify(summary), "EX", DAY_S);
  return summary;
}

export interface DeckTrack {
  spotifyId: string;
  title: string;
  artist: string;
  album: string | null;
  releaseYear: number;
  coverUrl: string | null;
  playlistIds: string[];
}

/** Canciones jugables (sin duplicados) de un conjunto de playlists. */
export async function getPlayableTracks(playlistIds: string[]): Promise<DeckTrack[]> {
  if (playlistIds.length === 0) return [];
  const rows = await prisma.track.findMany({
    where: { isPlayable: true, releaseYear: { not: null }, playlists: { some: { playlistId: { in: playlistIds } } } },
    include: { playlists: { where: { playlistId: { in: playlistIds } }, select: { playlistId: true } } },
  });
  return rows.map((r) => ({
    spotifyId: r.spotifyId,
    title: r.title,
    artist: r.artist,
    album: r.album,
    releaseYear: r.releaseYear!,
    coverUrl: r.coverUrl,
    playlistIds: r.playlists.map((p) => p.playlistId),
  }));
}

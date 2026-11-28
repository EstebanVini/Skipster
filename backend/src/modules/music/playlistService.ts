import { prisma, redis } from "../../config/db.js";
import { env } from "../../config/env.js";
import { assertRateLimit } from "../../middlewares/rateLimit.js";
import { lookupMetadata, mapLimit, type Metadata } from "./enrich.js";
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

async function enrichCached(spotifyId: string, title: string, artist: string): Promise<Metadata> {
  const key = `track:enrich:${spotifyId}`;
  const cached = await redis.get(key);
  if (cached) return JSON.parse(cached) as Metadata;
  const { meta, transient } = await lookupMetadata(title, artist);
  // Un "none" por límite de proveedor no se cachea: se reintenta en la próxima sincronización.
  if (!transient) await redis.set(key, JSON.stringify(meta), "EX", ENRICH_TTL_S);
  return meta;
}

/** Caché por niveles: Redis → PostgreSQL (<24 h) → Worker + enriquecimiento. */
export async function importPlaylist(id: string, clientIp: string): Promise<PlaylistSummary> {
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

  // Solo las importaciones que llegan al Worker cuentan para el límite.
  await assertRateLimit(redis, `ratelimit:import:${clientIp}`, 5, 60);
  const playlist = await fetchPlaylist(id, { url: env.SPOTIFY_WORKER_URL, secret: env.SPOTIFY_WORKER_SECRET });

  const known = await prisma.track.findMany({
    where: { spotifyId: { in: playlist.tracks.map((t) => t.spotifyId) }, isPlayable: true },
    select: { spotifyId: true },
  });
  const knownIds = new Set(known.map((t) => t.spotifyId));
  const pending = playlist.tracks.filter((t) => !knownIds.has(t.spotifyId));
  const enriched = await mapLimit(pending, ENRICH_CONCURRENCY, async (t) => ({
    t,
    meta: await enrichCached(t.spotifyId, t.title, t.artist),
  }));

  await prisma.$transaction([
    prisma.playlist.upsert({
      where: { id },
      create: { id, name: playlist.name, owner: playlist.owner, trackCount: playlist.tracks.length },
      update: { name: playlist.name, owner: playlist.owner, trackCount: playlist.tracks.length, lastSyncedAt: new Date() },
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
  await redis.set(cacheKey, JSON.stringify(summary), "EX", DAY_S);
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

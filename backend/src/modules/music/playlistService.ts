import { prisma, redis } from "../../config/db.js";
import { env } from "../../config/env.js";
import { assertRateLimit } from "../../middlewares/rateLimit.js";
import { registerPlayers } from "../players/service.js";
import { enrichPlaylistInBackground } from "./backgroundEnrich.js";
import { fetchPlaylist } from "./workerClient.js";

export interface PlaylistSummary {
  id: string;
  name: string;
  owner: string | null;
  totalTracks: number;
  playableTracks: number;
}

const DAY_S = 86_400;

async function summarize(id: string): Promise<PlaylistSummary | null> {
  const pl = await prisma.playlist.findUnique({ where: { id } });
  if (!pl) return null;
  const playableTracks = await prisma.playlistTrack.count({ where: { playlistId: id, track: { isPlayable: true } } });
  return { id, name: pl.name, owner: pl.owner, totalTracks: pl.trackCount, playableTracks };
}

/**
 * Responde en cuanto se guardan las canciones (≈1 s): los metadatos (año, portada) se buscan en segundo plano,
 * así la petición nunca espera a iTunes/Deezer. `playableTracks` crece conforme avanza el enriquecimiento.
 */
export async function importPlaylist(id: string, clientIp: string): Promise<PlaylistSummary> {
  const summary = await syncPlaylist(id, clientIp);
  // Sin await: también retoma pendientes de una importación anterior (cupo agotado, reinicio).
  void enrichPlaylistInBackground(id);
  // Registrar al dueño también si vino de caché: la playlist pudo importarse antes de existir el jugador.
  if (summary.owner) {
    await registerPlayers([{ name: summary.owner, playlistIds: [id] }]).catch((err: unknown) =>
      console.error(`[players] no se pudo registrar al dueño de ${id}`, err),
    );
  }
  return summary;
}

/** PostgreSQL (<24 h) → Worker. */
async function syncPlaylist(id: string, clientIp: string): Promise<PlaylistSummary> {
  const existing = await prisma.playlist.findUnique({ where: { id }, select: { lastSyncedAt: true } });
  if (existing && Date.now() - existing.lastSyncedAt.getTime() < DAY_S * 1000) {
    const summary = await summarize(id);
    if (summary) return summary;
  }

  // Solo las importaciones que llegan al Worker cuentan. 20/min por IP: un grupo entero en el mismo Wi-Fi comparte IP.
  await assertRateLimit(redis, `ratelimit:import:${clientIp}`, 20, 60);
  const playlist = await fetchPlaylist(id, { url: env.SPOTIFY_WORKER_URL, secret: env.SPOTIFY_WORKER_SECRET });
  const meta = { name: playlist.name, owner: playlist.owner, trackCount: playlist.tracks.length, lastSyncedAt: new Date() };

  await prisma.$transaction([
    prisma.playlist.upsert({ where: { id }, create: { id, ...meta }, update: meta }),
    // Las canciones ya conocidas no se tocan (conservan sus metadatos); las nuevas entran pendientes de enriquecer.
    prisma.track.createMany({
      data: playlist.tracks.map((t) => ({
        spotifyId: t.spotifyId,
        title: t.title.slice(0, 255),
        artist: t.artist.slice(0, 255),
        durationMs: t.durationMs,
        spotifyUrl: `https://open.spotify.com/track/${t.spotifyId}`,
      })),
      skipDuplicates: true,
    }),
    prisma.playlistTrack.deleteMany({ where: { playlistId: id } }),
    prisma.playlistTrack.createMany({
      data: playlist.tracks.map((t) => ({ playlistId: id, trackSpotifyId: t.spotifyId })),
      skipDuplicates: true,
    }),
  ]);

  return (await summarize(id))!;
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

/**
 * Canciones jugables (sin duplicados) de un conjunto de playlists. `played` = spotifyIds ya jugados en la partida:
 * se quitan junto con sus otras versiones (al rearmar el mazo a media partida).
 */
export async function getPlayableTracks(playlistIds: string[], played: ReadonlySet<string> = new Set()): Promise<DeckTrack[]> {
  if (playlistIds.length === 0) return [];
  const rows = await prisma.track.findMany({
    where: { isPlayable: true, releaseYear: { not: null }, playlists: { some: { playlistId: { in: playlistIds } } } },
    include: { playlists: { where: { playlistId: { in: playlistIds } }, select: { playlistId: true } } },
    // Al deduplicar gana la versión más antigua (la original, no el remaster/recopilatorio).
    orderBy: [{ releaseYear: "asc" }, { spotifyId: "asc" }],
  });
  // La misma canción puede venir con otro spotifyId (single/álbum/remaster/otro orden de artistas) en otra playlist:
  // una sola carta por partida. Misma canción = mismo título normalizado y al menos un artista en común.
  const byTitle = new Map<string, { artists: Set<string>; track: DeckTrack; played: boolean }[]>();
  const deck: { track: DeckTrack; played: boolean }[] = [];
  for (const r of rows) {
    const playlistIds = r.playlists.map((p) => p.playlistId);
    const { title, artists } = songParts(r.title, r.artist);
    const same = byTitle.get(title) ?? [];
    // Título vacío tras normalizar (solo paréntesis/emojis): no se deduplica para no fusionar canciones distintas.
    const seen = title ? same.find((x) => artists.some((a) => x.artists.has(a))) : undefined;
    if (seen) {
      seen.track.playlistIds = [...new Set([...seen.track.playlistIds, ...playlistIds])];
      seen.played ||= played.has(r.spotifyId);
      continue;
    }
    const track = {
      spotifyId: r.spotifyId,
      title: r.title,
      artist: r.artist,
      album: r.album,
      releaseYear: r.releaseYear!,
      coverUrl: r.coverUrl,
      playlistIds,
    };
    const entry = { artists: new Set(artists), track, played: played.has(r.spotifyId) };
    same.push(entry);
    byTitle.set(title, same);
    deck.push(entry);
  }
  return deck.filter((e) => !e.played).map((e) => e.track);
}

/** Título sin "(…)", "[…]", " - Remastered…" ni "feat. …" y la lista de artistas; todo sin acentos ni signos. */
export function songParts(title: string, artist: string): { title: string; artists: string[] } {
  const norm = (x: string) =>
    x.normalize("NFD").replace(/\p{Diacritic}/gu, "").toLowerCase().replace(/[^\p{L}\p{N}]+/gu, "");
  const t = title.replace(/\s*[([].*?[)\]]/g, "").split(/\s[-–—]\s/)[0]!.split(/\s(?:feat|ft)\.?\s/i)[0]!;
  const artists = artist.split(/,|&|;|\/|\s(?:feat|ft)\.?\s|\sx\s|\swith\s/i).map(norm).filter(Boolean);
  return { title: norm(t), artists };
}

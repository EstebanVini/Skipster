import { z } from "zod";
import { AppError } from "../../middlewares/errors.js";

export const PLAYLIST_ID_RE = /^[a-zA-Z0-9]{1,64}$/;

const workerTrack = z.object({
  title: z.string().nullish(),
  artist: z.string().nullish(),
  duration_ms: z.number().nullish(),
  uri: z.string().nullish(),
});

const workerResponse = z.object({
  id: z.string(),
  name: z.string().nullish(),
  owner: z.string().nullish(),
  tracks: z.array(workerTrack),
});

export interface WorkerTrack {
  spotifyId: string;
  title: string;
  artist: string;
  durationMs: number | null;
}

export interface WorkerPlaylist {
  id: string;
  name: string;
  owner: string | null;
  tracks: WorkerTrack[];
}

const TRACK_URI_RE = /^spotify:track:([a-zA-Z0-9]{1,64})$/;

export async function fetchPlaylist(
  id: string,
  cfg: { url: string; secret: string },
  fetchFn: typeof fetch = fetch,
): Promise<WorkerPlaylist> {
  // Validar antes de construir la URL: evita inyección de parámetros hacia el Worker.
  if (!PLAYLIST_ID_RE.test(id)) throw new AppError("INVALID_PLAYLIST", "ID de playlist inválido");

  const url = new URL(cfg.url);
  url.searchParams.set("id", id);

  let res: Response;
  try {
    res = await fetchFn(url, {
      headers: { "X-Worker-Key": cfg.secret },
      signal: AbortSignal.timeout(10_000),
    });
  } catch (err) {
    const timeout = err instanceof Error && err.name === "TimeoutError";
    throw new AppError(
      timeout ? "WORKER_TIMEOUT" : "WORKER_UPSTREAM",
      "No se pudo contactar al servicio de playlists",
      502,
      { cause: err },
    );
  }

  if (res.status === 401) {
    // Error de configuración nuestra; el detalle va al log, no al usuario.
    throw new AppError("WORKER_UNAUTHORIZED", "Servicio de playlists mal configurado", 500);
  }
  // El ID ya se validó: un 400 sería un error nuestro, no del usuario.
  if (res.status === 400) throw new AppError("WORKER_BAD_REQUEST", "Error al consultar la playlist", 502);
  if (res.status === 404) {
    throw new AppError("PLAYLIST_NOT_FOUND", "La playlist no existe o no es pública", 404);
  }
  if (!res.ok) throw new AppError("WORKER_UPSTREAM", "Spotify no respondió correctamente", 502, { cause: `HTTP ${res.status}` });

  const parsed = workerResponse.safeParse(await res.json().catch(() => null));
  if (!parsed.success) {
    throw new AppError("WORKER_UPSTREAM", "Respuesta inesperada del servicio de playlists", 502, { cause: parsed.error.issues });
  }

  const seen = new Set<string>();
  const tracks: WorkerTrack[] = [];
  for (const t of parsed.data.tracks) {
    const spotifyId = t.uri?.match(TRACK_URI_RE)?.[1];
    // Se descartan episodios, archivos locales y duplicados.
    if (!spotifyId || !t.title || !t.artist || seen.has(spotifyId)) continue;
    seen.add(spotifyId);
    tracks.push({ spotifyId, title: t.title, artist: t.artist, durationMs: t.duration_ms ?? null });
  }

  return { id, name: parsed.data.name ?? "Playlist sin nombre", owner: parsed.data.owner ?? null, tracks };
}

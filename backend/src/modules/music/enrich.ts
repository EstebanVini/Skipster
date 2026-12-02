import { z } from "zod";

export interface Metadata {
  album: string | null;
  releaseYear: number | null;
  coverUrl: string | null;
  source: "itunes" | "deezer" | "none";
}

/** `transient` = algún proveedor falló/limitó: no cachear el "none". */
export interface LookupResult {
  meta: Metadata;
  transient: boolean;
}

const NONE: Metadata = { album: null, releaseYear: null, coverUrl: null, source: "none" };

const normalize = (s: string) =>
  s
    .normalize("NFD")
    .replace(/\p{Diacritic}/gu, "")
    .toLowerCase()
    .replace(/[^a-z0-9]+/g, " ")
    .trim();

/** "Song - Remastered 2011" / "Song (feat. X)" → "Song": mejora la tasa de coincidencia. */
export const cleanTitle = (t: string) =>
  t.replace(/\s+-\s+.*$/, "").replace(/\s*[([](feat|ft|with)\.?\s[^)\]]*[)\]]/gi, "").trim();

/** Spotify concatena artistas con ", ": usamos el principal. */
const mainArtist = (a: string) => a.split(",")[0]!.trim();

const artistMatches = (candidate: string, wanted: string) => {
  const c = normalize(candidate);
  const w = normalize(wanted);
  return c.length > 0 && w.length > 0 && (c.includes(w) || w.includes(c));
};

export function parseYear(date: string | null | undefined): number | null {
  const year = Number(date?.slice(0, 4));
  return Number.isInteger(year) && year >= 1900 && year <= new Date().getFullYear() ? year : null;
}

class TransientError extends Error {}

/** Formato inesperado del proveedor: se registra y se trata como transitorio para no cachear un falso "none". */
function parsed<T>(schema: z.ZodType<T>, body: unknown, provider: string): T {
  const r = schema.safeParse(body);
  if (r.success) return r.data;
  console.warn(`[enrich] respuesta inesperada de ${provider}`, r.error.issues.slice(0, 3));
  throw new TransientError(`${provider} schema`);
}

async function getJson(url: string, fetchFn: typeof fetch): Promise<unknown> {
  let res: Response;
  try {
    res = await fetchFn(url, { signal: AbortSignal.timeout(8_000) });
  } catch {
    throw new TransientError("network");
  }
  // iTunes responde 403 cuando limita (~20 req/min por IP); Deezer usa 429 o error.code 4 en el cuerpo.
  if (res.status === 403 || res.status === 429 || res.status >= 500) throw new TransientError(String(res.status));
  if (!res.ok) return null;
  // Cuerpo ilegible (timeout a media descarga, HTML, truncado): fallo transitorio, nunca un "no encontrado".
  const body: unknown = await res.json().catch(() => {
    throw new TransientError("unreadable body");
  });
  if (body && typeof body === "object" && "error" in body) throw new TransientError("provider error");
  return body;
}

const itunesSchema = z.object({
  results: z.array(
    z.object({
      artistName: z.string(),
      collectionName: z.string().optional(),
      releaseDate: z.string().optional(),
      artworkUrl100: z.string().optional(),
    }),
  ),
});

async function fromItunes(title: string, artist: string, fetchFn: typeof fetch): Promise<Metadata | null> {
  const term = encodeURIComponent(`${artist} ${title}`);
  const body = parsed(itunesSchema, await getJson(`https://itunes.apple.com/search?term=${term}&entity=song&limit=3`, fetchFn), "itunes");
  const hit = body.results.find((r) => artistMatches(r.artistName, artist));
  const releaseYear = parseYear(hit?.releaseDate);
  if (!hit || !releaseYear) return null;
  return {
    album: hit.collectionName ?? null,
    releaseYear,
    coverUrl: hit.artworkUrl100?.replace("100x100", "600x600") ?? null,
    source: "itunes",
  };
}

const deezerSearchSchema = z.object({
  data: z.array(
    z.object({
      artist: z.object({ name: z.string() }),
      album: z.object({ id: z.number(), title: z.string(), cover_xl: z.string().nullish() }),
    }),
  ),
});
const deezerAlbumSchema = z.object({ release_date: z.string().optional() });

async function fromDeezer(title: string, artist: string, fetchFn: typeof fetch): Promise<Metadata | null> {
  const q = encodeURIComponent(`artist:"${artist.replaceAll('"', "")}" track:"${title.replaceAll('"', "")}"`);
  const search = parsed(deezerSearchSchema, await getJson(`https://api.deezer.com/search?q=${q}&limit=3`, fetchFn), "deezer");
  const hit = search.data.find((r) => artistMatches(r.artist.name, artist));
  if (!hit) return null;
  const album = parsed(deezerAlbumSchema, await getJson(`https://api.deezer.com/album/${hit.album.id}`, fetchFn), "deezer");
  const releaseYear = parseYear(album.release_date);
  if (!releaseYear) return null;
  return { album: hit.album.title, releaseYear, coverUrl: hit.album.cover_xl ?? null, source: "deezer" };
}

export type Provider = "itunes" | "deezer";

/**
 * iTunes primero; Deezer si no hay coincidencia, falta el año o iTunes limita.
 * `allow` es un cupo global por proveedor: si dice que no, se salta ese proveedor (cuenta como transitorio).
 */
export async function lookupMetadata(
  rawTitle: string,
  rawArtist: string,
  fetchFn: typeof fetch = fetch,
  allow: (p: Provider) => Promise<boolean> = async () => true,
): Promise<LookupResult> {
  const title = cleanTitle(rawTitle);
  const artist = mainArtist(rawArtist);
  let transient = false;
  for (const [name, provider] of [["itunes", fromItunes], ["deezer", fromDeezer]] as const) {
    // Si el cupo (Redis) no responde, se salta el proveedor como transitorio: un fallo nuestro no gasta intentos de la canción.
    const allowed = await allow(name).catch((err: unknown) => (console.error(`[enrich] cupo de ${name} no disponible`, err), false));
    if (!allowed) {
      transient = true;
      continue;
    }
    try {
      const meta = await provider(title, artist, fetchFn);
      if (meta) return { meta, transient: false };
    } catch (err) {
      if (!(err instanceof TransientError)) throw err;
      transient = true;
    }
  }
  return { meta: NONE, transient };
}

/** Ejecuta `fn` sobre `items` con a lo más `limit` en paralelo, preservando el orden. */
export async function mapLimit<T, R>(items: T[], limit: number, fn: (item: T) => Promise<R>): Promise<R[]> {
  const out = new Array<R>(items.length);
  let next = 0;
  const worker = async () => {
    while (next < items.length) {
      const i = next++;
      out[i] = await fn(items[i]!);
    }
  };
  await Promise.all(Array.from({ length: Math.min(limit, items.length) }, worker));
  return out;
}

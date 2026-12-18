import assert from "node:assert/strict";
import { test } from "node:test";
import { cleanTitle, lookupMetadata, mapLimit, parseYear } from "../src/modules/music/enrich.js";
import { fetchPlaylist } from "../src/modules/music/workerClient.js";

/** fetch simulado: responde según el primer prefijo de URL que coincida. */
function fakeFetch(routes: Record<string, () => Response | Promise<Response>>) {
  const calls: string[] = [];
  const fn = (async (input: string | URL) => {
    const url = String(input);
    calls.push(url);
    const key = Object.keys(routes).find((k) => url.startsWith(k));
    if (!key) throw new Error(`URL inesperada ${url}`);
    return routes[key]!();
  }) as typeof fetch;
  return { fn, calls };
}
const json = (body: unknown, status = 200) => Response.json(body, { status });

test("cleanTitle y parseYear", () => {
  assert.equal(cleanTitle("Let It Be - Remastered 2009"), "Let It Be");
  assert.equal(cleanTitle("Song (feat. Someone)"), "Song");
  assert.equal(parseYear("1999-05-01T07:00:00Z"), 1999);
  assert.equal(parseYear("0000-00-00"), null);
  assert.equal(parseYear(undefined), null);
});

test("iTunes con coincidencia de artista → metadatos 600x600", async () => {
  const { fn } = fakeFetch({
    "https://itunes.apple.com/": () =>
      json({
        results: [
          { artistName: "Otro", collectionName: "X", releaseDate: "2001-01-01" },
          { artistName: "The Beatles", collectionName: "Let It Be", releaseDate: "1970-05-08T07:00:00Z", artworkUrl100: "https://a/100x100bb.jpg" },
        ],
      }),
  });
  const r = await lookupMetadata("Let It Be - Remastered 2009", "The Beatles, Billy Preston", fn);
  assert.deepEqual(r, {
    meta: { album: "Let It Be", releaseYear: 1970, coverUrl: "https://a/600x600bb.jpg", source: "itunes" },
    transient: false,
  });
});

test("iTunes limitado (403) → Deezer; transient no marca si Deezer acierta", async () => {
  const { fn, calls } = fakeFetch({
    "https://itunes.apple.com/": () => new Response("", { status: 403 }),
    "https://api.deezer.com/search": () =>
      json({ data: [{ artist: { name: "Shakira" }, album: { id: 7, title: "Laundry Service", cover_xl: "https://d/xl" } }] }),
    "https://api.deezer.com/album/7": () => json({ release_date: "2001-11-13" }),
  });
  const r = await lookupMetadata("Whenever, Wherever", "Shakira", fn);
  assert.equal(r.meta.source, "deezer");
  assert.equal(r.meta.releaseYear, 2001);
  assert.equal(r.transient, false);
  assert.equal(calls.length, 3);
});

test("sin coincidencias → none; con error de proveedor → transient", async () => {
  const empty = fakeFetch({
    "https://itunes.apple.com/": () => json({ results: [] }),
    "https://api.deezer.com/search": () => json({ data: [] }),
  });
  assert.deepEqual(await lookupMetadata("Nada", "Nadie", empty.fn), {
    meta: { album: null, releaseYear: null, coverUrl: null, source: "none" },
    transient: false,
  });
  const limited = fakeFetch({
    "https://itunes.apple.com/": () => json({ results: [] }),
    "https://api.deezer.com/search": () => json({ error: { code: 4, message: "Quota limit exceeded" } }),
  });
  const r = await lookupMetadata("Nada", "Nadie", limited.fn);
  assert.equal(r.meta.source, "none");
  assert.equal(r.transient, true);
});

test("cuerpo ilegible o formato inesperado → transient (no se cachea un falso none)", async () => {
  const html = fakeFetch({
    "https://itunes.apple.com/": () => new Response("<html>oops</html>", { status: 200 }),
    "https://api.deezer.com/search": () => json({ unexpected: true }),
  });
  const r = await lookupMetadata("Song", "Artist", html.fn);
  assert.equal(r.meta.source, "none");
  assert.equal(r.transient, true);
});

test("cupo global agotado: se salta el proveedor sin llamarlo y el resultado es transitorio", async () => {
  const { fn, calls } = fakeFetch({
    "https://api.deezer.com/search": () => json({ data: [{ artist: { name: "X" }, album: { id: 1, title: "Al" } }] }),
    "https://api.deezer.com/album/1": () => json({ release_date: "1999-01-01" }),
  });
  const r = await lookupMetadata("Song", "X", fn, async (p) => p !== "itunes");
  assert.equal(r.meta.source, "deezer");
  assert.ok(calls.every((c) => !c.includes("itunes")));
  const none = await lookupMetadata("Song", "X", fn, async () => false);
  assert.deepEqual([none.meta.source, none.transient], ["none", true]);
});

test("mapLimit respeta el límite de concurrencia y el orden", async () => {
  let active = 0;
  let peak = 0;
  const out = await mapLimit([1, 2, 3, 4, 5, 6, 7], 3, async (n) => {
    peak = Math.max(peak, ++active);
    await new Promise((r) => setTimeout(r, 5));
    active--;
    return n * 2;
  });
  assert.deepEqual(out, [2, 4, 6, 8, 10, 12, 14]);
  assert.equal(peak, 3);
});

const cfg = { url: "https://worker.test/", secret: "s".repeat(32) };

test("fetchPlaylist: envía la llave, filtra no-canciones y duplicados", async () => {
  let sentKey: string | null = null;
  const fn = (async (_url: string | URL, init?: RequestInit) => {
    sentKey = new Headers(init?.headers).get("X-Worker-Key");
    return json({
      id: "abc",
      name: "Mix",
      owner: "Ana",
      tracks: [
        { title: "A", artist: "X", duration_ms: 1, uri: "spotify:track:111" },
        { title: "A", artist: "X", duration_ms: 1, uri: "spotify:track:111" },
        { title: "Ep", artist: "Pod", duration_ms: 1, uri: "spotify:episode:222" },
        { title: "Local", artist: "Me", duration_ms: 1, uri: null },
      ],
    });
  }) as typeof fetch;
  const p = await fetchPlaylist("abc", cfg, fn);
  assert.equal(sentKey, cfg.secret);
  assert.deepEqual(p.tracks, [{ spotifyId: "111", title: "A", artist: "X", durationMs: 1 }]);
});

test("fetchPlaylist: mapea errores del Worker y rechaza IDs inválidos sin llamar", async () => {
  const cases: [number, string][] = [
    [401, "WORKER_UNAUTHORIZED"],
    [404, "PLAYLIST_NOT_FOUND"],
    [400, "WORKER_BAD_REQUEST"],
    [502, "WORKER_UPSTREAM"],
  ];
  for (const [status, code] of cases) {
    const fn = (async () => json({ error: "x" }, status)) as typeof fetch;
    await assert.rejects(fetchPlaylist("abc", cfg, fn), { code });
  }
  const timeout = (async () => {
    throw new DOMException("t", "TimeoutError");
  }) as typeof fetch;
  await assert.rejects(fetchPlaylist("abc", cfg, timeout), { code: "WORKER_TIMEOUT" });
  const never = (async () => assert.fail("no debe llamar")) as typeof fetch;
  await assert.rejects(fetchPlaylist("abc&id=evil", cfg, never), { code: "INVALID_PLAYLIST" });
});

test("cupo (Redis) caído → se saltan los proveedores como transient, sin lanzar", async () => {
  const empty = fakeFetch({});
  const r = await lookupMetadata("Song", "Artist", empty.fn, async () => {
    throw new Error("Connection is closed");
  });
  assert.equal(r.transient, true);
  assert.equal(empty.calls.length, 0);
});

test("songParts: misma canción en versiones distintas comparte título y artista; canciones distintas no", async () => {
  const { songParts } = await import("../src/modules/music/playlistService.js");
  const same = (x: [string, string], y: [string, string]) => {
    const [a, b] = [songParts(...x), songParts(...y)];
    return a.title === b.title && a.artists.some((n) => b.artists.includes(n));
  };
  const k: [string, string] = ["Mr. Brightside", "The Killers"];
  assert.ok(same(["Mr. Brightside - Remastered 2019", "The Killers"], k));
  assert.ok(same(["Mr Brightside (Live)", "Someone, The Killers"], k)); // otro orden de artistas
  assert.ok(same(["Mr. Brightside – 2019 Remaster", "The Killers"], k)); // guion largo
  assert.ok(same(["Mr. Brightside feat. X", "The Killers"], k));
  assert.ok(same(["Canción", "Ánimo feat. X"], ["cancion", "animo"]));
  assert.ok(!same(["Smile Like You Mean It", "The Killers"], k));
  assert.ok(!same(["Mr. Brightside", "Otro Artista"], k));
  assert.deepEqual(songParts("X", "John Feathers feat. Ana").artists, ["johnfeathers", "ana"]);
});

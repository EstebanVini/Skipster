/** Jugadores (registro/búsqueda) y barrido de metadatos en segundo plano, contra PG/Redis reales. */
import assert from "node:assert/strict";
import type { AddressInfo } from "node:net";
import { after, before, test } from "node:test";

const { buildApp } = await import("../../src/app.js");
const { connectAll, disconnectAll, prisma, redis } = await import("../../src/config/db.js");
const { registerPlayers, searchPlayers } = await import("../../src/modules/players/service.js");
const { enrichPlaylistInBackground, runEnrichmentSweep } = await import("../../src/modules/music/backgroundEnrich.js");

const tag = `t${Date.now()}`;
const PL1 = `${tag}a`;
const PL2 = `${tag}b`;
const NAME = `Zed${tag}`;
let built: Awaited<ReturnType<typeof buildApp>>;
let base = "";

before(async () => {
  await connectAll();
  built = await buildApp();
  await built.app.listen({ port: 0, host: "127.0.0.1" });
  base = `http://127.0.0.1:${(built.app.server.address() as AddressInfo).port}`;
  await prisma.playlist.createMany({
    data: [
      { id: PL1, name: "Beta", trackCount: 3 },
      { id: PL2, name: "Alfa", trackCount: 5 },
    ],
  });
});
after(async () => {
  await prisma.player.deleteMany({ where: { name: { contains: tag } } });
  await prisma.playlist.deleteMany({ where: { id: { in: [PL1, PL2] } } });
  await prisma.track.deleteMany({ where: { spotifyId: { startsWith: tag } } });
  await built?.app.close();
  await disconnectAll();
});

test("registerPlayers: ignora playlists desconocidas, conserva previas, idempotente, nombre exacto", async () => {
  await registerPlayers([{ name: NAME, playlistIds: [PL1, "no-existe"] }]);
  await registerPlayers([{ name: NAME, playlistIds: [PL2] }]);
  await registerPlayers([{ name: NAME, playlistIds: [PL2] }]);
  await registerPlayers([{ name: NAME.toLowerCase(), playlistIds: [] }]); // distinto por mayúsculas
  assert.equal(await prisma.player.count({ where: { name: { contains: tag, mode: "insensitive" } } }), 2);
  const [p] = await searchPlayers(NAME);
  assert.deepEqual(p!.playlists, [
    { id: PL2, name: "Alfa", trackCount: 5 },
    { id: PL1, name: "Beta", trackCount: 3 },
  ]);
});

test("GET /api/players: contiene, case-insensitive, mínimo 2 caracteres", async () => {
  const res = await fetch(`${base}/api/players?q=${encodeURIComponent(` ${tag.toUpperCase()} `)}`);
  assert.equal(res.status, 200);
  const body = (await res.json()) as { id: string; name: string; playlists: unknown[] }[];
  assert.deepEqual(body.map((p) => p.name).sort(), [NAME.toLowerCase(), NAME].sort());
  const short = await fetch(`${base}/api/players?q=%20a%20`);
  assert.equal(short.status, 400);
  assert.equal(((await short.json()) as { error: { code: string } }).error.code, "INVALID_INPUT");
  assert.equal((await fetch(`${base}/api/players`)).status, 400);
});

// Proveedor simulado: solo "Song 1" tiene año. iTunes responde sin red; Deezer, vacío.
const fakeFetch = (async (url: string | URL) => {
  const u = String(url);
  if (!u.startsWith("https://itunes.apple.com/")) return Response.json({ data: [] });
  return Response.json({
    results: u.includes("Song%201") ? [{ artistName: "Band", collectionName: "LP", releaseDate: "1985-01-01" }] : [],
  });
}) as typeof fetch;
const resetQuota = () => redis.del("ratelimit:provider:itunes", "ratelimit:provider:deezer");

test("barrido: marca jugable e incrementa intentos", async () => {
  const mk = (n: string) => ({ spotifyId: `${tag}${n}`, title: `Song ${n}`, artist: "Band" });
  await prisma.track.createMany({ data: [mk("1"), mk("2")] });
  await prisma.playlistTrack.createMany({ data: [PL1, PL1].map((playlistId, i) => ({ playlistId, trackSpotifyId: `${tag}${i + 1}` })) });
  // Aísla el barrido a nuestras pistas: las demás pistas de la BD también entran al lote, así que se repite hasta verlas.
  for (let i = 0; i < 20; i++) {
    await resetQuota();
    await runEnrichmentSweep(fakeFetch);
    const t = await prisma.track.findUnique({ where: { spotifyId: `${tag}1` } });
    if (t?.isPlayable) break;
  }
  const t1 = await prisma.track.findUniqueOrThrow({ where: { spotifyId: `${tag}1` } });
  const t2 = await prisma.track.findUniqueOrThrow({ where: { spotifyId: `${tag}2` } });
  assert.equal(t1.isPlayable, true);
  assert.equal(t1.releaseYear, 1985);
  assert.ok(t1.enrichmentAttempts >= 1);
  assert.equal(t2.isPlayable, false);
});

test("enrichPlaylistInBackground: enriquece solo su playlist, una tarea a la vez, y reintenta lo que el cupo dejó fuera", async () => {
  const ids = [`${tag}p1`, `${tag}p2`, `${tag}p3`];
  await prisma.track.createMany({ data: ids.map((spotifyId, i) => ({ spotifyId, title: i < 2 ? "Song 1" : "Song 9", artist: "Band" })) });
  await prisma.playlistTrack.createMany({ data: ids.map((trackSpotifyId) => ({ playlistId: PL2, trackSpotifyId })) });
  await resetQuota();
  // Cupo de iTunes casi agotado: la 1.ª búsqueda pasa, el resto cae por cupo y se reintenta en la siguiente ronda (5 s).
  await redis.set("ratelimit:provider:itunes", "17", "EX", 6);
  let calls = 0;
  const counting = (async (u: string | URL) => (calls++, fakeFetch(u))) as typeof fetch;
  const job = enrichPlaylistInBackground(PL2, counting);
  await enrichPlaylistInBackground(PL2, counting); // duplicada: vuelve al instante sin buscar nada
  await job;
  const rows = await prisma.track.findMany({ where: { spotifyId: { in: ids } }, orderBy: { spotifyId: "asc" } });
  assert.deepEqual(rows.map((r) => r.isPlayable), [true, true, false]);
  assert.equal(rows[2]!.enrichmentAttempts, 1); // "Song 9" no existe: un solo intento, no se repite dentro de la tarea
  assert.ok(calls >= 3);
});

test("getPlayableTracks: la misma canción en dos playlists con otro spotifyId sale una vez, con el año más antiguo", async () => {
  const { getPlayableTracks } = await import("../../src/modules/music/playlistService.js");
  const ids = [`${tag}r`, `${tag}o`, `${tag}x`];
  await prisma.track.createMany({
    data: [
      { spotifyId: ids[0]!, title: "Here Comes - 2009 Remaster", artist: "Beat", releaseYear: 2009, isPlayable: true },
      { spotifyId: ids[1]!, title: "Here Comes", artist: "Beat", releaseYear: 1969, isPlayable: true },
      { spotifyId: ids[2]!, title: "Otra", artist: "Beat", releaseYear: 1970, isPlayable: true },
    ],
  });
  await prisma.playlistTrack.createMany({
    data: [
      { playlistId: PL1, trackSpotifyId: ids[0]! },
      { playlistId: PL2, trackSpotifyId: ids[1]! },
      { playlistId: PL2, trackSpotifyId: ids[2]! },
    ],
  });
  const deck = (await getPlayableTracks([PL1, PL2])).filter((t) => t.artist === "Beat");
  assert.equal(deck.length, 2);
  const song = deck.find((t) => t.title.startsWith("Here Comes"))!;
  assert.equal(song.releaseYear, 1969);
  assert.deepEqual([...song.playlistIds].sort(), [PL1, PL2].sort());
  // Rearmado a media partida: si ya se jugó el remaster, tampoco vuelve la versión de 1969.
  const after = (await getPlayableTracks([PL1, PL2], new Set([ids[0]!]))).filter((t) => t.artist === "Beat");
  assert.deepEqual(after.map((t) => t.title), ["Otra"]);
});

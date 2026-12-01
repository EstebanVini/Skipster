/** Jugadores (registro/búsqueda) y barrido de metadatos en segundo plano, contra PG/Redis reales. */
import assert from "node:assert/strict";
import type { AddressInfo } from "node:net";
import { after, before, test } from "node:test";

const { buildApp } = await import("../../src/app.js");
const { connectAll, disconnectAll, prisma, redis } = await import("../../src/config/db.js");
const { registerPlayers, searchPlayers } = await import("../../src/modules/players/service.js");
const { runEnrichmentSweep } = await import("../../src/modules/music/backgroundEnrich.js");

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
  await redis.del(`playlist:${PL1}`);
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

test("barrido: marca jugable, incrementa intentos, completa playlist e invalida caché", async () => {
  const mk = (n: string) => ({ spotifyId: `${tag}${n}`, title: `Song ${n}`, artist: "Band" });
  await prisma.track.createMany({ data: [mk("1"), mk("2")] });
  await prisma.playlistTrack.createMany({ data: [PL1, PL1].map((playlistId, i) => ({ playlistId, trackSpotifyId: `${tag}${i + 1}` })) });
  await prisma.playlist.update({ where: { id: PL1 }, data: { lastSyncedAt: new Date(0) } });
  await redis.set(`playlist:${PL1}`, "{}");
  // Proveedor simulado: solo "Song 1" tiene año. Usa el cupo global real (redis); iTunes responde sin red.
  const fakeFetch = (async (url: string | URL) => {
    const u = String(url);
    if (!u.startsWith("https://itunes.apple.com/")) return Response.json({ data: [] });
    return Response.json({
      results: u.includes("Song%201") ? [{ artistName: "Band", collectionName: "LP", releaseDate: "1985-01-01" }] : [],
    });
  }) as typeof fetch;
  // Aísla el barrido a nuestras pistas: las demás pistas de la BD también entran al lote, así que se repite hasta verlas.
  for (let i = 0; i < 20; i++) {
    await redis.del("ratelimit:provider:itunes", "ratelimit:provider:deezer");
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
  // Una sigue sin año: playlist incompleta, su lastSyncedAt no se toca.
  assert.equal((await prisma.playlist.findUniqueOrThrow({ where: { id: PL1 } })).lastSyncedAt.getTime(), 0);
  await prisma.track.update({ where: { spotifyId: `${tag}2` }, data: { isPlayable: true, releaseYear: 1990 } });
  await prisma.track.update({ where: { spotifyId: `${tag}1` }, data: { isPlayable: false, releaseYear: null, enrichmentAttempts: 0 } });
  for (let i = 0; i < 20; i++) {
    await redis.del("ratelimit:provider:itunes", "ratelimit:provider:deezer");
    await runEnrichmentSweep(fakeFetch);
    if ((await prisma.track.findUniqueOrThrow({ where: { spotifyId: `${tag}1` } })).isPlayable) break;
  }
  assert.ok((await prisma.playlist.findUniqueOrThrow({ where: { id: PL1 } })).lastSyncedAt.getTime() > 0);
  assert.equal(await redis.get(`playlist:${PL1}`), null);
});

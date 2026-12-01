import { prisma } from "../../config/db.js";

export interface PlayerResult {
  id: string;
  name: string;
  playlists: { id: string; name: string; trackCount: number }[];
}

/**
 * Upsert por nombre EXACTO y asociación a las playlists que existan (las desconocidas se ignoran).
 * Conserva las asociaciones previas; idempotente.
 */
export async function registerPlayers(players: { name: string; playlistIds: string[] }[]): Promise<void> {
  const byName = new Map<string, Set<string>>();
  for (const p of players) {
    if (p.name.length === 0 || p.name.length > 255) continue;
    const ids = byName.get(p.name) ?? new Set<string>();
    p.playlistIds.forEach((id) => ids.add(id));
    byName.set(p.name, ids);
  }
  if (byName.size === 0) return;
  const all = [...new Set([...byName.values()].flatMap((s) => [...s]))];
  const existing = await prisma.playlist.findMany({ where: { id: { in: all } }, select: { id: true } });
  const valid = new Set(existing.map((p) => p.id));
  for (const [name, ids] of byName) {
    const player = await prisma.player.upsert({ where: { name }, create: { name }, update: {}, select: { id: true } });
    const data = [...ids].filter((id) => valid.has(id)).map((playlistId) => ({ playerId: player.id, playlistId }));
    if (data.length > 0) await prisma.playerPlaylist.createMany({ data, skipDuplicates: true });
  }
}

/** Búsqueda case-insensitive por "contiene", máx. 10, por nombre. */
export async function searchPlayers(q: string): Promise<PlayerResult[]> {
  // La ruta rechaza `%`, `_` y `\` en q (comodines del LIKE).
  const rows = await prisma.player.findMany({
    where: { name: { contains: q, mode: "insensitive" } },
    orderBy: { name: "asc" },
    take: 10,
    include: { playlists: { include: { playlist: { select: { id: true, name: true, trackCount: true } } } } },
  });
  return rows.map((r) => ({
    id: r.id,
    name: r.name,
    playlists: r.playlists.map((pp) => pp.playlist).sort((a, b) => a.name.localeCompare(b.name)),
  }));
}

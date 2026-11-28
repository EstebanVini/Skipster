import type { FastifyInstance } from "fastify";
import { z } from "zod";
import { AppError } from "../../middlewares/errors.js";
import { importPlaylist } from "./playlistService.js";

const PLAYLIST_URL_RE = /^https:\/\/open\.spotify\.com\/(?:intl-[a-z]{2}(?:-[a-zA-Z]{2})?\/)?playlist\/([a-zA-Z0-9]{1,64})(?:[/?#]|$)/;

const body = z.object({ url: z.string().trim().max(500) });

export async function musicRoutes(app: FastifyInstance) {
  app.post("/api/playlists/import", async (req) => {
    const { url } = body.parse(req.body);
    const id = url.match(PLAYLIST_URL_RE)?.[1];
    if (!id) throw new AppError("INVALID_PLAYLIST_URL", "Pega un enlace de playlist pública de Spotify (open.spotify.com/playlist/...)");
    return importPlaylist(id, req.ip);
  });
}

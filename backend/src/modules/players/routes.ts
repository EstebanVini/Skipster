import type { FastifyInstance } from "fastify";
import { z } from "zod";
import { redis } from "../../config/db.js";
import { AppError } from "../../middlewares/errors.js";
import { assertRateLimit } from "../../middlewares/rateLimit.js";
import { searchPlayers } from "./service.js";

const query = z.object({ q: z.string().trim().min(3).max(100).regex(/^[^%_\\]+$/) });

export async function playerRoutes(app: FastifyInstance) {
  app.get("/api/players", async (req, reply) => {
    void reply.header("Cache-Control", "no-store");
    await assertRateLimit(redis, `ratelimit:players:${req.ip}`, 30, 60);
    const parsed = query.safeParse(req.query);
    if (!parsed.success) throw new AppError("INVALID_INPUT", "Escribe al menos 3 caracteres (sin % ni _) para buscar");
    return searchPlayers(parsed.data.q);
  });
}

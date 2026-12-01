import type { FastifyInstance } from "fastify";
import { z } from "zod";
import { redis } from "../../config/db.js";
import { env } from "../../config/env.js";
import { AppError } from "../../middlewares/errors.js";
import { assertRateLimit } from "../../middlewares/rateLimit.js";
import { ROOM_CODE_RE, settingsObject, settingsSchema } from "../game/contract.js";
import { nextTeamName } from "../game/engine.js";
import { createMatch, findMatch } from "../game/match.model.js";

const createBody = z.object({ settings: settingsObject.partial().optional() }).optional();

export async function roomRoutes(app: FastifyInstance) {
  app.post("/api/rooms", async (req, reply) => {
    await assertRateLimit(redis, `ratelimit:rooms:${req.ip}`, 10, 60);
    const settings = settingsSchema.parse(createBody.parse(req.body)?.settings ?? {});
    const match = await createMatch(settings);
    return reply.status(201).send({
      roomCode: match.roomCode,
      hostToken: match.hostToken,
      inviteUrl: `${env.CORS_ORIGIN}/join/${match.roomCode}`,
    });
  });

  app.get<{ Params: { roomCode: string } }>("/api/rooms/:roomCode", async (req) => {
    await assertRateLimit(redis, `ratelimit:roomget:${req.ip}`, 30, 60);
    const { roomCode } = req.params;
    const match = ROOM_CODE_RE.test(roomCode) ? await findMatch(roomCode) : null;
    if (!match) throw new AppError("ROOM_NOT_FOUND", "La sala no existe", 404);
    return { roomCode, status: match.status, joinable: match.status === "LOBBY", nextTeamName: nextTeamName(match.teams) };
  });
}

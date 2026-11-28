import cors from "@fastify/cors";
import Fastify from "fastify";
import { Server } from "socket.io";
import { healthCheck } from "./config/db.js";
import { env } from "./config/env.js";
import { registerErrorHandler } from "./middlewares/errors.js";
import { createGameServer } from "./modules/game/socket.js";
import { musicRoutes } from "./modules/music/routes.js";
import { roomRoutes } from "./modules/rooms/routes.js";

export async function buildApp() {
  // Detrás de nginx/Cloudflare, TRUST_PROXY hace que req.ip sea la del cliente (si no, el rate limit ve una sola IP).
  const app = Fastify({ logger: env.NODE_ENV !== "test", bodyLimit: 16 * 1024, trustProxy: env.TRUST_PROXY || false });
  await app.register(cors, { origin: env.CORS_ORIGIN });
  registerErrorHandler(app);

  app.get("/health", async (_req, reply) => {
    const status = await healthCheck();
    const ok = Object.values(status).every((s) => s === "ok");
    return reply.status(ok ? 200 : 503).send(status);
  });
  await app.register(musicRoutes);
  await app.register(roomRoutes);

  const io = new Server(app.server, { cors: { origin: env.CORS_ORIGIN }, maxHttpBufferSize: 16 * 1024 });
  const game = createGameServer(io);
  // preClose: los websockets abiertos impedirían que el servidor HTTP cierre y onClose nunca correría.
  app.addHook("preClose", async () => {
    await game.close();
    io.disconnectSockets(true);
  });
  return { app, io, game };
}

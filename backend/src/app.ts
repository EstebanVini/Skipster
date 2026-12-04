import { existsSync } from "node:fs";
import { resolve } from "node:path";
import cors from "@fastify/cors";
import fastifyStatic from "@fastify/static";
import Fastify from "fastify";
import { Server } from "socket.io";
import { healthCheck, redis } from "./config/db.js";
import { env } from "./config/env.js";
import { registerErrorHandler } from "./middlewares/errors.js";
import { createGameServer } from "./modules/game/socket.js";
import { musicRoutes } from "./modules/music/routes.js";
import { playerRoutes } from "./modules/players/routes.js";
import { roomRoutes } from "./modules/rooms/routes.js";

// CSP del build de Flutter Web (CanvasKit local): 'wasm-unsafe-eval' para el WASM, fonts.gstatic.com para la
// fuente de respaldo de Roboto, y open.spotify.com solo como iframe del reproductor.
const CSP = [
  "default-src 'self'",
  "script-src 'self' 'wasm-unsafe-eval'",
  "style-src 'self' 'unsafe-inline'",
  "img-src 'self' https: data: blob:",
  "font-src 'self' https://fonts.gstatic.com data:",
  "connect-src 'self' ws: wss: https://fonts.gstatic.com https://*.dzcdn.net https://*.mzstatic.com",
  "worker-src 'self' blob:",
  "frame-src https://open.spotify.com",
  "object-src 'none'",
  "base-uri 'self'",
  "frame-ancestors 'none'",
].join("; ");

export async function buildApp() {
  // Detrás de nginx/Cloudflare, TRUST_PROXY hace que req.ip sea la del cliente (si no, el rate limit ve una sola IP).
  const app = Fastify({ logger: env.NODE_ENV !== "test", bodyLimit: 16 * 1024, trustProxy: env.TRUST_PROXY || false });
  await app.register(cors, { origin: env.CORS_ORIGIN });
  registerErrorHandler(app, () => redis.status !== "ready");

  app.get("/health", async (_req, reply) => {
    const status = await healthCheck();
    const ok = Object.values(status).every((s) => s === "ok");
    return reply.status(ok ? 200 : 503).send(status);
  });
  await app.register(musicRoutes);
  await app.register(roomRoutes);
  await app.register(playerRoutes);

  if (env.STATIC_DIR) {
    const root = resolve(env.STATIC_DIR);
    if (!existsSync(resolve(root, "index.html"))) throw new Error(`STATIC_DIR sin index.html: ${root}`);
    await app.register(fastifyStatic, { root, wildcard: false });
    app.addHook("onSend", async (_req, reply) => {
      reply.header("Content-Security-Policy", CSP);
      reply.header("X-Content-Type-Options", "nosniff");
      reply.header("Referrer-Policy", "strict-origin-when-cross-origin");
      // main.dart.js no lleva hash en el nombre: sin esto el navegador/Cloudflare guardan la versión
      // anterior hasta 4 h tras un despliegue y el cliente viejo no entiende al servidor nuevo.
      // Revalidar con ETag cuesta un 304.
      reply.header("Cache-Control", "no-cache");
    });
    // SPA: rutas de go_router (/host/..., /join/...) devuelven index.html; /api y /socket.io siguen dando 404 JSON.
    app.setNotFoundHandler((req, reply) => {
      const path = req.url.split("?")[0] ?? "";
      if (req.method === "GET" && !path.startsWith("/api/") && !path.startsWith("/socket.io") && !/\.[a-z0-9]+$/i.test(path)) {
        return reply.code(200).sendFile("index.html");
      }
      return reply.status(404).send({ error: { code: "NOT_FOUND", message: "Ruta no encontrada" } });
    });
  }

  const io = new Server(app.server, { cors: { origin: env.CORS_ORIGIN }, maxHttpBufferSize: 16 * 1024 });
  const game = createGameServer(io);
  // preClose: los websockets abiertos impedirían que el servidor HTTP cierre y onClose nunca correría.
  app.addHook("preClose", async () => {
    await game.close();
    io.disconnectSockets(true);
  });
  return { app, io, game };
}

import { PrismaClient } from "@prisma/client";
import { Redis } from "ioredis";
import { MongoClient } from "mongodb";
import { env } from "./env.js";

export const prisma = new PrismaClient();

// Un solo cliente por proceso; el driver maneja el pool.
export const mongo = new MongoClient(env.MONGODB_URI, {
  maxPoolSize: 20,
  serverSelectionTimeoutMS: 5_000,
  connectTimeoutMS: 5_000,
});

// Falla rápido si Redis no está: preferimos un error claro a peticiones colgadas.
export const redis = new Redis(env.REDIS_URL, {
  lazyConnect: true,
  maxRetriesPerRequest: 1,
  enableOfflineQueue: false,
  connectTimeout: 5_000,
});
redis.on("error", (err) => console.error(`[redis] ${err.message}`));

export async function connectAll() {
  await Promise.all([prisma.$connect(), mongo.connect(), redis.connect()]);
}

export async function disconnectAll() {
  await Promise.allSettled([prisma.$disconnect(), mongo.close(), redis.quit()]);
}

export async function healthCheck() {
  const check = async (fn: () => Promise<unknown>) =>
    fn().then(
      () => "ok" as const,
      (err: unknown) => {
        console.warn("[health]", err instanceof Error ? err.message : err);
        return "down" as const;
      },
    );
  const [pg, mongoStatus, redisStatus] = await Promise.all([
    check(() => prisma.$queryRaw`SELECT 1`),
    check(() => mongo.db().command({ ping: 1 })),
    check(() => redis.ping()),
  ]);
  return { pg, mongo: mongoStatus, redis: redisStatus };
}

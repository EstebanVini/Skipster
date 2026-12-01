import type { Redis } from "ioredis";
import { AppError } from "./errors.js";

/**
 * Ventana fija en Redis: `max` operaciones por `windowSec` por clave.
 * ponytail: ventana fija (permite ráfaga de 2×max en el borde); sorted set si hace falta ventana deslizante.
 */
export async function hitLimit(redis: Redis, key: string, max: number, windowSec: number): Promise<boolean> {
  const [[, count]] = (await redis.multi().incr(key).expire(key, windowSec, "NX").exec()) as [[null, number]];
  return count > max;
}

export async function assertRateLimit(redis: Redis, key: string, max: number, windowSec: number) {
  if (await hitLimit(redis, key, max, windowSec)) {
    throw new AppError("RATE_LIMITED", "Demasiadas solicitudes, intenta en un minuto", 429);
  }
}

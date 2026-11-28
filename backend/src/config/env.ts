import { z } from "zod";

const schema = z.object({
  PORT: z.coerce.number().int().positive().default(3001),
  NODE_ENV: z.enum(["development", "test", "production"]).default("development"),
  CORS_ORIGIN: z.url(),
  DATABASE_URL: z.string().startsWith("postgresql://"),
  MONGODB_URI: z.string().startsWith("mongodb"),
  REDIS_URL: z.string().startsWith("redis"),
  SPOTIFY_WORKER_URL: z.url(),
  SPOTIFY_WORKER_SECRET: z.string().min(16),
  /** IP/CIDR del proxy de confianza (p. ej. "127.0.0.1" o "10.0.0.0/8"). Vacío = sin proxy. Nunca "true". */
  TRUST_PROXY: z.string().optional(),
  /** Carpeta con el build de Flutter Web (`flutter build web`). Si no se define, solo se sirve la API. */
  STATIC_DIR: z.string().optional(),
});

function load() {
  const parsed = schema.safeParse(process.env);
  if (!parsed.success) {
    // Solo nombres de variables, nunca valores.
    const keys = parsed.error.issues.map((i) => i.path.join(".")).join(", ");
    console.error(`Variables de entorno inválidas o ausentes: ${keys}`);
    process.exit(1);
  }
  return parsed.data;
}

export const env = load();

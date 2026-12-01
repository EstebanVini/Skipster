import type { FastifyError, FastifyInstance } from "fastify";
import { ZodError } from "zod";

/** Error esperado con mensaje apto para mostrar al usuario. */
export class AppError extends Error {
  constructor(
    readonly code: string,
    message: string,
    readonly status = 400,
    options?: { cause?: unknown },
  ) {
    super(message, options);
  }
}

/** `degraded()` = alguna dependencia caída (p. ej. Redis): los errores inesperados se reportan como 503 legible. */
export function registerErrorHandler(app: FastifyInstance, degraded: () => boolean = () => false) {
  app.setErrorHandler((err: FastifyError | Error, req, reply) => {
    if (err instanceof AppError) {
      if (err.status >= 500) req.log.error({ code: err.code, cause: err.cause }, err.message);
      return reply.status(err.status).send({ error: { code: err.code, message: err.message } });
    }
    if (err instanceof ZodError) {
      return reply.status(400).send({ error: { code: "INVALID_INPUT", message: "Datos inválidos" } });
    }
    const status = "statusCode" in err && err.statusCode ? err.statusCode : 500;
    if (status < 500) {
      // Mensaje fijo: no se reenvía el texto interno de Fastify (detalles del parser, etc.).
      return reply.status(status).send({ error: { code: "BAD_REQUEST", message: "Solicitud inválida" } });
    }
    req.log.error(err);
    if (degraded()) {
      return reply
        .status(503)
        .send({ error: { code: "SERVICE_UNAVAILABLE", message: "Servicio temporalmente no disponible, intenta en unos segundos" } });
    }
    return reply.status(500).send({ error: { code: "INTERNAL", message: "Error interno" } });
  });
}

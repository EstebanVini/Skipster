# Skipster — Plan de Desarrollo del Backend

> Stack: Node ≥20.12 + TypeScript (`strict`) + Fastify + Socket.IO + Prisma (PostgreSQL 16) + driver `mongodb` (MongoDB 7) + ioredis (Redis 7) + Zod.
>
> **Estado:** Fases 0, 1, 2 y 5 (parte backend) implementadas y probadas: 26 tests unitarios + 6 de integración, imagen de producción verificada (`docker-compose.prod.yml`), pentest local sin hallazgos críticos/altos. Pendiente: servir el build real de Flutter (montar `frontend/build/web` y definir `STATIC_DIR`).
> Desviaciones respecto a este plan, a propósito: driver `mongodb` en lugar de Mongoose (el motor ya valida; Mongoose no aportaba nada); rate limit propio en Redis (`middlewares/rateLimit.ts`) en lugar de `@fastify/rate-limit`, para contar solo importaciones que llegan al Worker; timers dentro de `socket.ts`; evento extra `host:kick_team`; `winnerTeamIds[]` para empates; todos los eventos responden por ack; cupo global por proveedor (iTunes 18/min, Deezer 20/5 s). Ver `src/modules/game/contract.ts`.
> Referencias: [maestro](../prompt_maestro_de_contexto_skipster.md) · [plan general](../plan_general.md).
> Cada tarea indica **agente que construye**, **agentes que revisan**, **skills**, **archivos** y **cuándo está hecha**. Al cerrar cada fase aplica el gate de §5 del plan general.

---

## Estructura objetivo

```text
backend/
├── prisma/schema.prisma
├── src/
│   ├── config/        env.ts, db.ts (prisma, mongoose, redis)
│   ├── modules/
│   │   ├── music/     workerClient.ts, enrich.ts, playlistService.ts, routes.ts
│   │   ├── rooms/     routes.ts
│   │   └── game/      engine.ts, sanitize.ts, match.model.ts, socket.ts, timers.ts
│   ├── middlewares/   errors.ts
│   └── server.ts
├── test/              *.test.ts (node:test)
├── package.json
└── tsconfig.json
```

Sin carpetas vacías "para después": cada archivo aparece cuando una tarea lo necesita.

---

## Fase 0 — Infraestructura y esqueleto

### B0.1 Docker Compose de desarrollo
- **Agente:** `docker-expert` · **Revisión:** `security-auditor`
- **Skills:** `redis-security`, `ponytail`
- **Archivos:** `docker-compose.yml`, `.env.example`, `.gitignore`
- **Detalle:** PG 16, Mongo 7, Redis 7 con volúmenes nombrados y `healthcheck`. Redis con `requirepass`. Puertos solo en `127.0.0.1`. `.env.example` con las claves de §9 del maestro y valores ficticios. `.gitignore` cubre `.env`, `node_modules`, `build/`, `.dart_tool/`.
- **Hecho cuando:** `docker compose up -d && docker compose ps` muestra los tres `healthy`.

### B0.2 Proyecto Node + TypeScript
- **Agente:** `typescript-pro` · **Revisión:** `code-reviewer`
- **Skills:** `ponytail`
- **Archivos:** `backend/package.json`, `backend/tsconfig.json`
- **Detalle:** `"type": "module"`, `strict: true`, `noUncheckedIndexedAccess`. Scripts: `dev` (`tsx watch src/server.ts`), `build` (`tsc`), `test` (`tsx --test test/**/*.test.ts`). Dependencias: `fastify`, `@fastify/cors`, `socket.io`, `@prisma/client`, `mongodb`, `ioredis`, `zod`. Dev: `typescript`, `tsx`, `prisma`, `@types/node`, `socket.io-client` (para tests de integración).

### B0.3 Variables de entorno validadas
- **Agente:** `typescript-pro` · **Revisión:** `security-auditor`
- **Archivos:** `src/config/env.ts`
- **Detalle:** esquema Zod con `PORT`, `NODE_ENV`, `CORS_ORIGIN`, `DATABASE_URL`, `MONGODB_URI`, `REDIS_URL`, `SPOTIFY_WORKER_URL`, `SPOTIFY_WORKER_SECRET`. Si falla, el proceso termina con un mensaje que nombra la clave **sin imprimir su valor**.
- **Hecho cuando:** quitar una variable impide arrancar con mensaje claro.

### B0.4 Conexiones y health
- **Agente:** `node-specialist` · **Revisión:** `silent-failure-hunter`
- **Skills:** `mongodb-connection`, `redis-connections`
- **Archivos:** `src/config/db.ts`, `src/server.ts`
- **Detalle:** un cliente de cada tipo (singleton de módulo). `GET /health` hace `SELECT 1`, `ping` de Mongo y `PING` de Redis; responde `503` si alguno falla. Cierre ordenado en `SIGTERM`.
- **Hecho cuando:** `curl localhost:3001/health` → `{ pg: "ok", mongo: "ok", redis: "ok" }`; detener Redis → `503`.

---

## Fase 1 — Pipeline musical

### B1.1 Esquema PostgreSQL
- **Agente:** `postgres-pro` · **Revisión:** `database-optimizer`
- **Archivos:** `prisma/schema.prisma`, `prisma/migrations/*`
- **Detalle:** modelos `Playlist`, `Track`, `PlaylistTrack` idénticos a §6.1 (`@@map` a nombres snake_case). Índice parcial o compuesto que sirva a "tracks jugables de estas playlists" (`playlist_tracks(playlist_id)` + `tracks.is_playable`).
- **Hecho cuando:** `npx prisma migrate dev` crea las tablas; `\d tracks` coincide con el maestro.

### B1.2 Cliente del Cloudflare Worker
- **Agente:** `node-specialist` · **Revisión:** `security-auditor`, `silent-failure-hunter`
- **Archivos:** `src/modules/music/workerClient.ts`, `test/workerClient.test.ts`
- **Detalle:** `fetchPlaylist(id)` con `fetch` nativo, header `X-Worker-Key`, `AbortSignal.timeout(10_000)`. Valida la respuesta con Zod (§5.1). Errores con código: `WORKER_UNAUTHORIZED`, `PLAYLIST_NOT_FOUND`, `WORKER_UPSTREAM`, `WORKER_TIMEOUT`. El ID se valida con `/^[a-zA-Z0-9]+$/` **antes** de construir la URL.
- **Hecho cuando:** test con `fetch` simulado cubre éxito, 401, 502 y timeout.

### B1.3 Enriquecimiento iTunes → Deezer
- **Agente:** `node-specialist` · **Revisión:** `silent-failure-hunter`
- **Skills:** `redis-core`
- **Archivos:** `src/modules/music/enrich.ts`, `test/enrich.test.ts`
- **Detalle:**
  1. Si el track ya está en PG con `is_playable`, no se consulta nada.
  2. Si existe `track:enrich:{spotifyId}` en Redis, se usa.
  3. iTunes (`term`, `entity=song`, `limit=3`): elegir la coincidencia con artista más parecido; `artworkUrl100` → `600x600`.
  4. Si no hay match, falta el año o iTunes responde `403/429` → Deezer (`search` + `album/{id}`).
  5. `is_playable = releaseYear` válido (1900 ≤ año ≤ año actual).
  - Concurrencia 5 con un helper de ~10 líneas (sin dependencia). `// ponytail: límite fijo de 5, cola por proveedor si iTunes sigue limitando`.
- **Hecho cuando:** tests cubren match iTunes, fallback a Deezer, ambos fallan (`enrichment_source='none'`, no jugable) y un `429`.

### B1.4 Servicio de playlists y caché por niveles
- **Agente:** `node-specialist` · **Revisión:** `code-reviewer`, `database-optimizer`
- **Skills:** `redis-core`, `redis-connections`
- **Archivos:** `src/modules/music/playlistService.ts`
- **Detalle:** Redis `playlist:{id}` (TTL 86400) → PG con `last_synced_at` < 24 h → Worker + enriquecimiento. Upserts en transacción. Devuelve `{ id, name, owner, totalTracks, playableTracks }`. Exporta además `getPlayableTracks(playlistIds)` para armar el mazo en la Fase 2.

### B1.5 Endpoint `POST /api/playlists/import`
- **Agente:** `api-designer` (contrato) → `node-specialist` (implementación) · **Revisión:** `security-auditor`
- **Archivos:** `src/modules/music/routes.ts`, `src/middlewares/errors.ts`
- **Detalle:** body Zod `{ url: string }`; se acepta solo `open.spotify.com/playlist/{id}` (regex de §5.2). Rate limit `@fastify/rate-limit` con store Redis: 5/min/IP solo en esta ruta (`ratelimit:import:{ip}`). Forma de error única: `{ error: { code, message } }`.
- **Hecho cuando:** importar una playlist real funciona; la segunda llamada no toca el Worker (log); la sexta en un minuto devuelve `429`.

### B1.6 Endurecer el Worker
- **Agente:** `security-auditor` (hallazgo) → `node-specialist` (cambio)
- **Archivos:** `cloudflare/worker/index.js`
- **Detalle:** reemplazar `authKey !== env.WORKER_SECRET` por comparación de tiempo constante (`crypto.subtle.timingSafeEqual` en Workers, comparando longitudes primero).

**Gate Fase 1:** estándar. `security-auditor` revisa: el secreto no aparece en logs ni respuestas, la URL de entrada no permite SSRF, respuestas de terceros validadas con Zod.

---

## Fase 2 — Motor de juego y Socket.IO

### B2.0 Congelar el contrato
- **Agente:** `api-designer` · **Revisión:** `type-design-analyzer`
- **Archivos:** `src/modules/game/contract.ts`
- **Detalle:** esquemas Zod de cada payload de §7.2 (cliente → servidor) y tipos de `room:state_host` / `room:state_team`. Una vez revisado, se considera congelado y el frontend implementa contra él.

### B2.1 Modelo `Match` en MongoDB
- **Agente:** `typescript-pro` · **Revisión:** `database-optimizer`
- **Skills:** `mongodb-schema-design`, `mongodb-query-optimizer`
- **Archivos:** `src/modules/game/match.model.ts`
- **Detalle:** esquema de §6.2. Índice único `roomCode`; índice TTL sobre `updatedAt` (p. ej. 24 h) para partidas abandonadas. `timeline` y `deck` embebidos (acotados por `targetTimelineLength` y tamaño de playlists).

### B2.2 Motor puro
- **Agente:** `typescript-pro` · **Revisión:** `type-design-analyzer`, `code-reviewer`
- **Skills:** `ponytail`
- **Archivos:** `src/modules/game/engine.ts`, `test/engine.test.ts`
- **Detalle:** `apply(match, action, now) → { match } | { error }`, **sin I/O**. Acciones = unión discriminada de los eventos de §7.2. Implementa:
  - Transiciones exactas de §2.4; cualquier acción fuera de estado → error.
  - `isSlotCorrect(timeline, slot, year)` según §2.2 (iguales a la carta adyacente cuentan como correcto; extremos ±∞).
  - Puntuación de §2.3 desde `settings`.
  - Skip máximo 1 por turno; si el mazo se agota, error legible.
  - El bono nunca quita la carta.
  - Victoria cuando `timeline.length >= targetTimelineLength` al pasar por `TURN_SUMMARY`.
  - Mazo barajado (Fisher–Yates) sin duplicados entre playlists; carta inicial por equipo.
- **Hecho cuando:** tests (`test-automator`) cubren cada transición válida e inválida, bordes de año, skip doble, bono aprobado/rechazado, `PARTIAL` sin bono, mazo vacío y victoria.

### B2.3 Sanitización por rol
- **Agente:** `typescript-pro` · **Revisión:** `security-auditor`, `type-design-analyzer`
- **Archivos:** `src/modules/game/sanitize.ts`, `test/sanitize.test.ts`
- **Detalle:** `toHostView(match)` y `toTeamView(match, teamId)`. Nunca salen `hostToken`, `reconnectToken` de otros equipos ni `deck`. En la vista de equipo `currentTurn.track` es `null` salvo en `TURN_SUMMARY`/`GAME_OVER`. Construir el objeto por lista blanca, no copiando y borrando campos.
- **Hecho cuando:** test recorre todos los estados y falla si la vista de equipo contiene `title`, `artist`, `album`, `releaseYear` o `spotifyId` de la canción activa.

### B2.4 Endpoints de salas
- **Agente:** `api-designer` → `node-specialist` · **Revisión:** `code-reviewer`
- **Archivos:** `src/modules/rooms/routes.ts`
- **Detalle:** `POST /api/rooms` → `{ roomCode, hostToken, inviteUrl }` (`roomCode` `SKP-####` con reintento por índice único; tokens con `crypto.randomUUID()`). `GET /api/rooms/:roomCode` → existe y está en `LOBBY`.

### B2.5 Handlers de Socket.IO
- **Agente:** `websocket-engineer` · **Revisión:** `security-auditor`, `silent-failure-hunter`
- **Archivos:** `src/modules/game/socket.ts`
- **Detalle:**
  - Cada evento: validar payload con Zod → cargar match → verificar rol (socket ↔ `hostSocketId` / `teams[].socketId`, y que el equipo sea el activo cuando aplica) → `engine.apply` → guardar → emitir `room:state_host` al host y `room:state_team` a cada equipo.
  - Mutaciones serializadas por sala con una cola de promesas en memoria. `// ponytail: lock en memoria por sala, válido con 1 instancia; usar Redis lock + redis-adapter al escalar`.
  - `room:join_host` / `room:join_team` con token reconectan y actualizan `socketId`.
  - `game:start` arma el mazo con `getPlayableTracks` de las playlists de los equipos.
  - Errores → `room:error { code, message }` solo al emisor.
- **Hecho cuando:** test de integración con `socket.io-client` (1 host + 2 equipos) juega hasta `GAME_OVER` y verifica que ningún socket de equipo recibió la canción activa.

### B2.6 Temporizador autoritativo
- **Agente:** `websocket-engineer` · **Revisión:** `silent-failure-hunter`
- **Archivos:** `src/modules/game/timers.ts`
- **Detalle:** al entrar a `TURN_GUESSING_TIMER` se guarda `timerEndsAt` y se programa `setTimeout`; al vencer, se aplica la acción de expiración por la misma cola de la sala y se emite `timer:expired`. `timer:tick` cada segundo es opcional: los clientes calculan la cuenta regresiva con `timerEndsAt`. Al arrancar el servidor se re-arman los timers de partidas en ese estado.
- **Hecho cuando:** test con timer corto expira y transiciona; reiniciar el servidor a mitad del timer lo respeta.

**Gate Fase 2:** estándar + `architect-reviewer` (límites engine/socket/persistencia) + `pr-test-analyzer` + `code-simplifier`. `security-auditor`: suplantación de host/equipo, eventos fuera de turno, payloads malformados, fugas por sanitización.

---

## Fase 5 — Resiliencia y despliegue (parte backend)

### B5.1 Imagen de producción
- **Agente:** `docker-expert` · **Revisión:** `security-auditor`
- **Archivos:** `backend/Dockerfile`, `docker-compose.prod.yml`
- **Detalle:** multi-stage (`npm ci` → `tsc` → runtime `node:22-slim` sin dev deps, usuario no root). El backend sirve el build estático de Flutter Web con `@fastify/static`. Bases sin puertos expuestos al host.

### B5.2 Pentest local
- **Agente:** `penetration-tester` (solo contra `localhost`) · Seguimiento: `debugger`
- **Detalle:** rate limit del import, adivinanza/reutilización de tokens, eventos de otro equipo, payloads gigantes o malformados por socket, CORS, inyección en la URL de playlist.
- **Hecho cuando:** sin hallazgos críticos/altos abiertos.

### B5.3 Resiliencia
- **Agente:** `test-automator` + `debugger`
- **Detalle:** desconexión y reconexión del host y de un equipo a mitad de turno; reinicio del backend con partida en curso; caída de Redis durante un import (error claro, no se cae el proceso).

### B5.4 Auditoría final
- **Agentes/skills:** `/ponytail-audit`, `/ponytail-debt`, `database-optimizer` (consultas reales con `EXPLAIN`), `architect-reviewer`.

---

## Verificación del backend

```bash
docker compose up -d
cd backend && npm ci && npx prisma migrate dev
npm test                                  # engine, sanitize, enrich, workerClient, integración socket
npm run dev
curl localhost:3001/health
curl -X POST localhost:3001/api/playlists/import -H 'content-type: application/json' \
  -d '{"url":"https://open.spotify.com/playlist/<id-publico>"}'
```

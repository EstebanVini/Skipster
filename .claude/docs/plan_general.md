# Skipster — Plan General de Desarrollo

> Fuente de verdad funcional y técnica: [`prompt_maestro_de_contexto_skipster.md`](prompt_maestro_de_contexto_skipster.md).
> Planes detallados: [`backend/plan_backend.md`](backend/plan_backend.md) · [`frontend/plan_frontend.md`](frontend/plan_frontend.md).
> Agentes en `.claude/agents/`, skills en `.claude/skills/`, procedencia en `.claude/SOURCES.md`.

---

## 1. Principios no negociables

1. **Autoridad del servidor.** Estado, temporizador, validación de años y puntaje viven en Node. Flutter renderiza y emite intenciones.
2. **El secreto no sale del backend.** `SPOTIFY_WORKER_SECRET` y la URL del Worker solo existen en `backend/.env`.
3. **Anti-cheat por rol.** Todo estado que sale por Socket.IO pasa por una única función de sanitización (`toHostView` / `toTeamView`).
4. **Mobile-first.** Flutter Web primero, pero sin APIs que impidan compilar a Android/iOS (imports condicionales).
5. **Ponytail.** La solución más simple que funcione. Atajos deliberados se marcan con `// ponytail: <límite>, <cómo escalar>` y se cosechan con `/ponytail-debt`.

## 2. Decisiones fijadas (el maestro dejaba opciones abiertas)

| Tema | Decisión | Por qué |
| :--- | :--- | :--- |
| Framework HTTP | **Fastify** | `@fastify/cors` y `@fastify/rate-limit` (store ioredis) oficiales; buen rendimiento. |
| ORM PostgreSQL | **Prisma** | El esquema de §6.1 mapea 1:1; migraciones incluidas. |
| Tests backend | **`node:test` + `tsx`** | Stdlib de Node 22, cero dependencias de framework. |
| Tests frontend | **`flutter_test`** (+ `mockito` solo si hace falta) | Estándar de Flutter. |
| Serialización Dart | **`fromJson`/`toJson` manual** | Pocos modelos; sin `build_runner`. |
| Escalado | **Una sola instancia de Node** | Timers en memoria re-armados desde `timerEndsAt`. `@socket.io/redis-adapter` se agrega al escalar. |

Cualquiera de estas se puede revertir; si se cambia, actualizar este archivo.

## 3. Mapa de orquestación de agentes

| Agente | Rol en Skipster | Fases |
| :--- | :--- | :--- |
| `docker-expert` | `docker-compose.yml` de desarrollo, `Dockerfile` de producción | 0, 5 |
| `node-specialist` | Arranque de Fastify, conexiones, cliente del Worker, enriquecimiento | 0, 1 |
| `typescript-pro` | Config `strict`, env con Zod, motor de juego puro y tipos del contrato | 0, 2 |
| `api-designer` | Contratos REST (`/api/rooms`, `/api/playlists/import`) y forma de errores | 1, 2 |
| `postgres-pro` | `schema.prisma`, migraciones, upserts del catálogo | 1 |
| `database-optimizer` | Índices de PG y Mongo, revisión de consultas calientes | 1, 2, 5 |
| `websocket-engineer` | Handlers Socket.IO, salas por rol, reconexión, timer | 2 |
| `flutter-expert` | Todo el frontend | 0, 3, 4 |
| `test-automator` | Tests de máquina de estados, sanitización, widget e integración E2E | 2, 3, 4, 5 |
| `debugger` | Diagnóstico de fallos (desconexiones, timers, reconexión) | cuando haga falta, 5 |
| `code-reviewer` | Revisión de cada diff contra `CLAUDE.md` y el maestro | gate de todas |
| `silent-failure-hunter` | Errores tragados: fallbacks iTunes/Deezer, sockets, `catch` vacíos | gate de 1, 2, 3, 4 |
| `type-design-analyzer` | `MatchDocument`, acciones del motor, modelos Dart | gate de 2, 3 |
| `pr-test-analyzer` | Cobertura útil de los tests de cada fase | gate de 2, 4, 5 |
| `code-simplifier` | Pulido de claridad tras cada fase grande | gate de 2, 4 |
| `architect-reviewer` | Revisión macro: límites de módulos, flujo de estado, escalado | fin de 2, inicio de 5 |
| `security-auditor` | Auditoría de solo lectura: secretos, validación, suplantación de rol, fugas | gate de 1, 2, 3, 5 |
| `penetration-tester` | Pruebas activas **solo contra el entorno local** | 5 |

## 4. Mapa de skills

| Tecnología | Skills |
| :--- | :--- |
| Calidad general | `ponytail` (siempre activa), `ponytail-review` (gate), `ponytail-audit` (fase 5), `ponytail-debt` (cierre de fase) |
| Redis | `redis-core` (claves y estructuras), `redis-connections` (cliente ioredis), `redis-security` (contraseña, bind, comandos peligrosos) |
| MongoDB | `mongodb-schema-design` (`matches`), `mongodb-query-optimizer` (índices), `mongodb-connection` (pool de Mongoose) |
| Flutter | `flutter-apply-architecture-best-practices`, `flutter-setup-declarative-routing`, `flutter-build-responsive-layout`, `flutter-fix-layout-issues`, `flutter-implement-json-serialization`, `flutter-add-widget-test`, `flutter-add-integration-test` |
| Dart | `dart-run-static-analysis`, `dart-add-unit-test`, `dart-generate-test-mocks`, `dart-use-pattern-matching`, `dart-fix-runtime-errors`, `dart-resolve-package-conflicts` |

## 5. Gate de calidad estándar (al cerrar cada fase)

En este orden; no se avanza de fase con hallazgos críticos abiertos:

1. Tests y análisis estático en verde (`npm test` / `flutter analyze && flutter test`).
2. `code-reviewer` y `silent-failure-hunter` **en paralelo** sobre el diff de la fase.
3. `type-design-analyzer` si la fase introdujo tipos nuevos.
4. `/ponytail-review` sobre el diff: borrar lo que sobre.
5. `security-auditor` si la fase toca secretos, sockets o entrada externa.
6. `/ponytail-debt` para dejar registrados los atajos deliberados.
7. Commit de cierre de fase.

## 6. Roadmap

```text
Fase 0 ──► Fase 1 ──► Fase 2 ──────────────► Fase 5
  │                     │ (contrato congelado)  ▲
  └──► Fase 0 FE ───────┴──► Fase 3 ──► Fase 4 ─┘
```

Cuando el contrato de Socket.IO (§7.2 del maestro) queda congelado al inicio de la Fase 2, el frontend (Fases 3–4) puede avanzar en paralelo con el motor de juego.

### Fase 0 — Infraestructura y monorepo
- **Líder:** `docker-expert` (infra), `node-specialist` + `typescript-pro` (backend), `flutter-expert` (frontend).
- **Entregables:** `docker-compose.yml` (PG 16, Mongo 7, Redis 7 con healthchecks), `.env.example`, `CLAUDE.md`, esqueleto `backend/` con `GET /health`, esqueleto `frontend/` que compila a web.
- **Hecho cuando:** `docker compose up -d` levanta todo sano, `GET /health` responde `ok` para las tres bases, `flutter build web` termina sin errores.
- **Gate:** pasos 1, 2, 4 y `security-auditor` revisando `.gitignore`/`.env.example` (que no se versione ningún secreto).

### Fase 1 — Pipeline musical (backend)
- **Líder:** `node-specialist`, con `postgres-pro` y `api-designer`.
- **Entregables:** esquema Prisma + migración, cliente del Worker, enriquecedor iTunes → Deezer, caché Redis → PG → Worker, `POST /api/playlists/import` con rate limit.
- **Hecho cuando:** importar una playlist pública real devuelve `{ id, name, owner, totalTracks, playableTracks }`; la segunda llamada sale de Redis sin tocar el Worker.
- **Gate:** completo, con `security-auditor` enfocado en el secreto, SSRF y validación de la URL.

### Fase 2 — Motor de juego y sockets (backend)
- **Líder:** `typescript-pro` (motor puro), `websocket-engineer` (sockets), `test-automator` (tests).
- **Entregables:** modelo `Match`, `POST/GET /api/rooms`, motor de estados (§2.4), puntuación (§2.3), validación de slot (§2.2), sanitización por rol, timer autoritativo, handlers de §7.2.
- **Hecho cuando:** los tests cubren cada transición y bordes; un script con 1 host + 2 equipos (`socket.io-client`) juega una partida completa hasta `GAME_OVER`.
- **Gate:** completo + `architect-reviewer` + `pr-test-analyzer` + `code-simplifier`.

### Fase 3 — Frontend: Home y Lobby
- **Líder:** `flutter-expert`.
- **Entregables:** router, servicio de socket con reconexión por token, Home, Lobby del Host y Lobby del Equipo con import de playlists.
- **Hecho cuando:** host y 2 equipos en navegadores distintos llegan a "todos listos"; recargar la página recupera la sesión.
- **Gate:** completo; `security-auditor` confirma que no hay secreto ni URL del Worker en `frontend/`.

### Fase 4 — Frontend: Gameplay
- **Líder:** `flutter-expert`, con `test-automator`.
- **Entregables:** `SpotifyEmbedPlayer` (web/móvil), consola del Host, timeline del Equipo, Skip, Puntos Extra y podio.
- **Hecho cuando:** partida completa jugable de punta a punta en Flutter Web; widget tests de timeline y botones por estado.
- **Gate:** completo + `pr-test-analyzer` + `code-simplifier`.

### Fase 5 — Pulido, resiliencia y despliegue
- **Líder:** `docker-expert` (despliegue), `test-automator` (E2E), `penetration-tester` (local), `debugger` (fallos encontrados).
- **Entregables:** E2E 1 host + 2 equipos con desconexiones y recargas, `Dockerfile` de producción que sirve backend + Flutter Web, endurecimiento de Redis/Mongo/PG, informe de pentest.
- **Hecho cuando:** E2E verde, sin hallazgos críticos/altos abiertos, imagen de producción arranca con `docker compose -f docker-compose.prod.yml up`.
- **Gate:** completo + `architect-reviewer` + `/ponytail-audit` del repo entero + `database-optimizer` sobre consultas reales.

## 7. Riesgos y mitigaciones

| Riesgo | Mitigación |
| :--- | :--- |
| iTunes Search limita ~20 req/min por IP | Caché por track en PG (permanente) y Redis (7 días); concurrencia baja; ante `403/429`, backoff y Deezer como fallback. Informar `playableTracks` honestamente. |
| Spotify cambia el embed y el Worker deja de parsear | El Worker ya devuelve `502` claro; el backend lo traduce a `room:error`/HTTP 502 legible. Mantener copia del Worker en `cloudflare/worker/`. |
| Fuga de la canción activa a los equipos | Un solo punto de salida (`sanitize.ts`) + test que falla si `toTeamView` incluye `title/artist/album/releaseYear/spotifyTrackId` fuera de `TURN_SUMMARY`/`GAME_OVER`. |
| Suplantación de Host o de equipo | Cada evento valida `hostToken`/`reconnectToken` ligado al socket y que el emisor sea el equipo activo. |
| Colisión de `roomCode` (`SKP-####`) | Índice único en Mongo y reintento al crear. |
| Timer perdido si el servidor se reinicia | `timerEndsAt` persistido; al arrancar se re-arman timers de partidas en `TURN_GUESSING_TIMER`. |
| Worker compara el secreto con `!==` | Cambiar a comparación de tiempo constante (Fase 1, tarea menor en `cloudflare/worker/index.js`). |

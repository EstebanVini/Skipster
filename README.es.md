# Skipster

**Español** · [English](README.en.md)

**Skipster** es un juego multijugador de trivia musical en tiempo real. Se juega con las playlists públicas de Spotify de los propios jugadores: un **Host** (el DJ) pone las canciones y los **equipos** tienen que adivinar título y artista, y luego colocar cada canción en su **línea del tiempo** según su año de lanzamiento. Gana el equipo que primero llega al objetivo de puntos, de cartas o de ambos.

La app está hecha en Flutter: se juega desde el navegador (Flutter Web) y también compila a Android e iOS. El backend es Node.js + TypeScript y se apoya en PostgreSQL, MongoDB y Redis.

<p align="center"><img src="docs/readme/skipster.gif" width="300" alt="Partida de Skipster: inicio animado, colocación en la línea del tiempo con rayo neón y resultado con confeti"></p>

---

## Índice

1. [Capturas](#capturas)
1. [Cómo se juega](#cómo-se-juega)
2. [Arquitectura](#arquitectura)
3. [Backend](#backend)
4. [Frontend](#frontend)
5. [Pipeline musical](#pipeline-musical)
6. [Seguridad y anti-trampas](#seguridad-y-anti-trampas)
7. [Puesta en marcha](#puesta-en-marcha)
8. [Pruebas](#pruebas)
9. [Despliegue en producción](#despliegue-en-producción)
10. [Cómo está desarrollado](#cómo-está-desarrollado)

---

## Capturas

| Lobby del Host | Recorrido guiado (Host) | Recorrido guiado (equipo) |
| :--: | :--: | :--: |
| <img src="play_store/captura_1_lobby_host.png" width="220"> | <img src="play_store/captura_2_recorrido_host.png" width="220"> | <img src="play_store/captura_3_recorrido_equipo.png" width="220"> |
| **Calificar la respuesta** | **Línea del tiempo** | **Resumen del turno** |
| <img src="play_store/captura_4_calificar.png" width="220"> | <img src="play_store/captura_5_linea_del_tiempo.png" width="220"> | <img src="play_store/captura_6_resumen.png" width="220"> |

**Animaciones:** al elegir el hueco en la línea del tiempo, la flecha destella un **rayo neón** y la carta cae en su lugar. Un acierto suma los puntos con un contador animado y lanza confeti; un fallo sacude la pantalla. En el inicio el fondo se mueve, el tocadiscos gira con su ecualizador y el logo entra de golpe. Todas respetan la opción "reducir movimiento" del sistema.

| Rayo al colocar | Acierto: puntos y confeti | Inicio |
| :--: | :--: | :--: |
| <img src="docs/readme/rayo_flecha.png" width="220"> | <img src="docs/readme/acierto.png" width="220"> | <img src="docs/readme/inicio.png" width="220"> |

---

## Cómo se juega

### Roles

| Rol | Qué ve y qué hace |
| :-- | :-- |
| **Host** | Crea la sala (código `SKP-####`), comparte el enlace `/join/:roomCode` y ajusta las reglas en el lobby. Durante la partida ve la canción completa (título, artista, álbum, año y quién aportó la playlist), la reproduce con el **reproductor oficial de Spotify incrustado** y califica las respuestas orales de los equipos. |
| **Equipos** | Se unen con el enlace, eligen nombre (por defecto `Equipo N`), agregan jugadores y sus playlists públicas (o buscan jugadores ya registrados). En la partida ven **solo** su línea del tiempo y los controles de su turno, nunca los datos de la canción en juego. |

### Flujo de un turno (modo Clásico)

1. El Host abre el reproductor y suena la canción.
2. Al cerrarlo arranca un **temporizador autoritativo** (30 s por defecto) para el equipo en turno.
3. El Host califica: **Sí** (título y artista), **Parcial** (solo uno) o **No**.
4. Si acertó, el equipo **elige el hueco** de su línea del tiempo donde cree que va la canción. La colocación es correcta si `año_izquierda ≤ año ≤ año_derecha` (las cartas del mismo año cuentan como un solo tramo).
5. Con **Sí** y colocación correcta, el equipo puede intentar **Puntos Extra** adivinando el álbum (el Host aprueba o rechaza). Si falla pierde puntos, pero conserva la carta.
6. Si el equipo falla (No, se acaba el tiempo o coloca mal), se abre una **ventana de robo de 5 s**: el primer equipo que pulse **Robar** paga un costo, responde y, si el Host lo aprueba, coloca la canción en **su** línea del tiempo.

Además:

- **Skip**: descarta la canción del turno (máx. 1 por turno). Gratis con una ficha de skip (se gana con cada **Sí** o robo aprobado); si no hay ficha, resta puntos.
- **Modo Trivia**: no hay turnos asignados. Todos los equipos tienen un botón rojo **¡RESPONDER!** y el primero en pulsarlo se queda con el turno. Si falla pierde puntos y los demás pueden robar.
- **Modos de mazo**: `MIXED` (todas las playlists mezcladas), `OWN` (cada equipo recibe canciones de sus propias playlists) e `INVERTED` (solo de las playlists de los otros equipos).
- **Condición de victoria**: `BOTH` (puntos **y** cartas), `POINTS` o `CARDS`. En empate ganan varios equipos.

Todos los puntajes y objetivos se configuran en el lobby. Los valores por defecto están en `backend/src/modules/game/contract.ts` (`settingsObject`).

### Máquina de estados

```text
LOBBY ──(game:start)──► TURN_AUDIO_PLAYBACK ◄──(skip)
                            │  host:embed_closed        (Trivia: TRIVIA_BUZZ / team:buzz)
                            ▼
                     TURN_GUESSING_TIMER ──(timer vence / NO)──────────────┐
                            │ host:grade_turn YES|PARTIAL                  │
                            ▼                                              ▼
                      TEAM_PLACEMENT ──(colocación incorrecta)──► STEAL_WINDOW (5 s)
                            │ correcta                                     │ team:steal
                            ▼                                              ▼
                  BONUS_DECISION (solo con YES)                  HOST_STEAL_GRADING
                            │ intenta                                      │ aprobado
                            ▼                                              ▼
                   HOST_BONUS_GRADING                              STEAL_PLACEMENT
                            │                                              │
                            └──────────────► TURN_SUMMARY ◄────────────────┘
                                                  │ host:next_turn
                                    ┌─────────────┴─────────────┐
                                    ▼                           ▼
                           siguiente turno                  GAME_OVER
```

---

## Arquitectura

```text
┌──────────────────────────────────────────────────────────────────────┐
│                 FRONTEND · Flutter (Web / Android / iOS)              │
│     Vista del Host + Spotify Embed      Vista de Equipos + Timeline   │
└───────────────┬───────────────────────────────────┬──────────────────┘
                │ HTTPS (REST)                      │ WSS (Socket.IO)
                ▼                                   ▼
┌──────────────────────────────────────────────────────────────────────┐
│                  BACKEND · Node.js + TypeScript (Fastify)             │
│  • API REST: salas, importación de playlists, búsqueda de jugadores   │
│  • Motor de juego puro + Socket.IO (timers autoritativos)             │
│  • Enriquecimiento de metadatos (iTunes → Deezer) + barrido de fondo  │
│  • Sirve también el build de Flutter Web en producción                │
└────┬───────────────┬────────────────┬────────────────┬───────────────┘
     ▼               ▼                ▼                ▼
┌─────────┐   ┌────────────┐   ┌─────────────┐   ┌────────────────────┐
│  Redis  │   │ PostgreSQL │   │   MongoDB   │   │ Cloudflare Worker  │
│ cupos y │   │ catálogo:  │   │ partidas en │   │ lee playlists del  │
│  rate   │   │ playlists, │   │ curso; se   │   │ embed público de   │
│  limit  │   │ canciones, │   │ borran tras │   │ Spotify (con llave │
│         │   │ jugadores  │   │ 15 min idle │   │ secreta)           │
└─────────┘   └────────────┘   └─────────────┘   └────────────────────┘
```

### Principios

1. **El servidor manda.** El estado, el temporizador, la validación de años y los puntajes se calculan en Node. Flutter solo dibuja el estado que recibe y envía intenciones (`team:select_slot`, `host:grade_turn`…).
2. **Información asimétrica.** El Host y los equipos reciben vistas distintas del mismo estado. Todo sale por un único punto: `backend/src/modules/game/sanitize.ts`.
3. **El secreto no sale del backend.** `SPOTIFY_WORKER_SECRET` y la URL del Worker solo existen en las variables de entorno del backend.
4. **Sin OAuth ni audio propio.** Las playlists se leen con el Worker y el audio lo reproduce el embed oficial de Spotify (`open.spotify.com/embed/track/{id}`).
5. **Lo más simple que funcione.** Los atajos deliberados quedan marcados con `// ponytail: <límite>, <cómo escalar>` para poder rastrearlos.

### Por qué tres bases de datos

| Almacén | Qué guarda | Por qué |
| :-- | :-- | :-- |
| **PostgreSQL 16** (Prisma) | `playlists`, `tracks`, `playlist_tracks`, `players`, `player_playlists` | Catálogo relacional que se reutiliza entre partidas; las migraciones están versionadas. |
| **MongoDB 7** (driver oficial) | Colección `matches`: un documento por sala con equipos, líneas del tiempo, mazo y turno actual | El estado de la partida es un documento anidado que se lee y reemplaza entero en cada acción. Índice único en `roomCode`. Un barrido cada 60 s cancela las salas sin actividad en 15 min (avisa a los conectados) y un índice TTL de 24 h queda de respaldo. |
| **Redis 7** (ioredis) | Solo contadores `ratelimit:*` (tráfico y cupos de iTunes/Deezer) | Límites de tráfico; **no guarda datos de canciones ni playlists** (se leen siempre de PostgreSQL). Sin persistencia y con comandos peligrosos deshabilitados. |

---

## Backend

`backend/` · Node.js ≥ 20.12 (imagen Docker con Node 22) · TypeScript `strict` · ESM.

| Pieza | Tecnología |
| :-- | :-- |
| HTTP | Fastify 5 + `@fastify/cors` + `@fastify/static` |
| Tiempo real | Socket.IO 4 |
| Validación | Zod 4 (variables de entorno, cuerpos REST y payloads de sockets) |
| PostgreSQL | Prisma 6 |
| MongoDB | `mongodb` (driver nativo) |
| Redis | ioredis |
| Tests | `node:test` + `tsx` (sin framework adicional) |

### Estructura

```text
backend/
├── prisma/                  # schema.prisma + migraciones
├── src/
│   ├── server.ts            # Arranque: conexiones, índices, recuperación de timers, barrido de fondo
│   ├── app.ts               # Fastify, CORS, CSP, rutas, SPA estática y Socket.IO
│   ├── config/              # env.ts (Zod) y db.ts (Prisma, Mongo, Redis, health)
│   ├── middlewares/         # errors.ts (AppError → JSON) y rateLimit.ts (ventana fija en Redis)
│   └── modules/
│       ├── game/
│       │   ├── contract.ts  # Contrato congelado: tipos, ajustes y payloads de cada evento
│       │   ├── engine.ts    # Motor PURO: apply(match, action, now) → nuevo match | error
│       │   ├── socket.ts    # Handlers: validar → verificar rol → cola por sala → engine → guardar → emitir
│       │   ├── sanitize.ts  # toHostView / toTeamView (lista blanca)
│       │   └── match.model.ts
│       ├── music/           # workerClient, enrich (iTunes/Deezer), playlistService, backgroundEnrich
│       ├── rooms/           # POST /api/rooms, GET /api/rooms/:roomCode
│       └── players/         # GET /api/players?q=
└── test/                    # unitarios, integración y E2E con navegadores
```

### Diseño del motor de juego

- **`engine.ts` es una función pura.** Recibe el `Match`, una `Action` (`START`, `GRADE_TURN`, `SELECT_SLOT`, `STEAL`…) y la hora, y devuelve un `Match` nuevo o `{ ok: false, code, message }`. No toca red ni base de datos, así que cada transición se prueba de forma aislada.
- **`socket.ts` orquesta.** Cada evento se valida con Zod, se comprueba que el socket tenga el rol correcto (Host o equipo activo, con comparación de tokens en tiempo constante) y se encola **por sala**, para que dos acciones simultáneas no se pisen. Después se guarda en Mongo y se emite `room:state_host` / `room:state_team`.
- **Respuestas por ack.** Todos los eventos responden `{ ok: true, … }` o `{ ok: false, code, message }`. `room:error` queda para avisos que nadie pidió (`KICKED`, `SESSION_REPLACED`, `ROOM_CANCELLED`).
- **Timers autoritativos.** `timerEndsAt` se guarda en el documento y los estados incluyen `serverNow` para que el cliente corrija el desfase de reloj. Al reiniciar el servidor, `game.recover()` vuelve a armar los timers de las partidas en curso.
- **Escala:** una sola instancia de Node (cola y timers en memoria). Para escalar habría que añadir `@socket.io/redis-adapter` y un lock en Redis.

### API REST

| Método | Ruta | Descripción |
| :-- | :-- | :-- |
| `GET` | `/health` | Estado de PostgreSQL, MongoDB y Redis (`503` si alguno falla). |
| `POST` | `/api/rooms` | Crea una sala → `{ roomCode, hostToken, inviteUrl }`. |
| `GET` | `/api/rooms/:roomCode` | `{ roomCode, status, joinable, nextTeamName }`. |
| `POST` | `/api/playlists/import` | `{ url }` → `{ id, name, owner, totalTracks, playableTracks }`. |
| `GET` | `/api/players?q=` | Busca jugadores registrados con sus playlists (mín. 3 caracteres). |

### Eventos Socket.IO

**Cliente → servidor:** `room:join_host`, `room:join_team`, `lobby:update_team`, `lobby:toggle_ready`, `host:update_settings`, `host:kick_team`, `host:cancel_room`, `game:start`, `host:embed_closed`, `team:buzz`, `team:use_skip`, `team:select_slot`, `host:grade_turn`, `team:bonus_decision`, `host:grade_bonus`, `team:steal`, `host:grade_steal`, `host:next_turn`.

**Servidor → cliente:** `room:state_host` (solo al Host), `room:state_team` (a cada equipo, sanitizado) y `room:error`.

El detalle de cada payload y las diferencias con el documento original están en la cabecera de `backend/src/modules/game/contract.ts`.

---

## Frontend

`frontend/skipster_app/` · Flutter (Dart ≥ 3.14) · null-safety con `strict-casts`, `strict-inference` y `strict-raw-types`.

| Pieza | Paquete |
| :-- | :-- |
| Estado | `flutter_riverpod` |
| Navegación y deep links | `go_router` |
| Tiempo real | `socket_io_client` |
| HTTP | `dio` |
| Sesión persistente | `shared_preferences` |
| Reproductor en móvil | `webview_flutter` |
| Reproductor en web | `package:web` (iframe con `HtmlElementView`) |

### Estructura

```text
lib/
├── main.dart / app.dart
├── core/          # config (API_URL), router, theme/brand, api_client, socket_service, session_store, providers
├── models/        # RoomState, TurnState, TeamInfo, RoomSettings, cartas… (fromJson manual, sin build_runner)
├── features/
│   ├── home/      # Crear partida / unirse por código
│   ├── lobby/     # Lobby del Host (editor de ajustes) y del equipo (jugadores, playlists, buscador)
│   ├── host/      # Consola del Host: reproductor, temporizador, calificación, robo, bono
│   └── team/      # Línea del tiempo interactiva, skip, robo, botón de Trivia, podio final
└── shared/widgets/
    └── spotify_embed/   # Import condicional: iframe en web, WebView en Android/iOS
```

### Rutas

| Ruta | Pantalla |
| :-- | :-- |
| `/` | Inicio |
| `/host/:roomCode` | Lobby y consola del Host |
| `/join/:roomCode` | Unirse como equipo (el enlace que comparte el Host) |
| `/play/:roomCode` | Lobby y partida del equipo |

Las rutas tienen guardas: normalizan el código de sala y redirigen según la sesión guardada.

### Decisiones clave

- **Reconexión automática.** `roomCode` + `hostToken`/`reconnectToken` se guardan en `shared_preferences` (`localStorage` en web). Si se recarga la página o se bloquea el celular, la sesión se recupera sola.
- **Configuración sin secretos.** El cliente solo conoce `API_URL` (`--dart-define`). En web *release* sin define usa el mismo origen, porque el backend sirve la SPA.
- **Identidad visual.** Estética neón con tipografías Montserrat e Inter empaquetadas (OFL, funcionan sin conexión), animaciones que respetan "reducir movimiento" y splash e íconos propios.
- **Mobile-first.** Layouts responsivos. La línea del tiempo muestra flechas a los lados de cada tarjeta para elegir el hueco.

---

## Pipeline musical

Así funciona `POST /api/playlists/import`:

```text
URL de Spotify ──regex──► playlistId
      │
      ├─ 1. PostgreSQL (sincronizada < 24 h) → responde
      └─ 2. Cloudflare Worker (X-Worker-Key) → lista de canciones
                │
                ▼
      Inserta las canciones nuevas (is_playable = false) y responde (~1 s)
      Registra al dueño de la playlist como jugador
                │
                ▼
      En segundo plano: iTunes Search API → Deezer (fallback)
        → álbum, año de lanzamiento y portada · is_playable = tiene año válido
```

- **Cuotas de proveedores.** Hay un límite global en Redis para no rebasar los límites públicos de iTunes (~20 req/min) ni de Deezer. Un fallo por límite **no** se cachea como "sin datos".
- **Barrido de fondo.** Cada 60 s, `backgroundEnrich.ts` reintenta los metadatos de las canciones que quedaron sin año (lotes de 10, máx. 5 intentos por canción).
- Solo las canciones con año válido entran al mazo.
- El código del Worker está respaldado en `cloudflare/worker/index.js`. Compara la llave en tiempo constante y valida el id de la playlist.

---

## Seguridad y anti-trampas

- **Sanitización por rol.** `toTeamView` se arma con una lista blanca: los equipos nunca reciben tokens, `socketId`, el mazo ni la canción en juego hasta `TURN_SUMMARY`/`GAME_OVER`. Durante el bono también se ocultan el álbum, la portada y el id. Un test falla si alguno se filtra.
- **Suplantación.** Cada evento comprueba que el emisor sea el Host o el equipo activo, con tokens UUID comparados en tiempo constante.
- **Validación de entrada.** Zod valida las variables de entorno, los cuerpos REST y cada payload de socket. Hay límites de tamaño de cuerpo y de mensaje (16 KB).
- **Rate limiting en Redis.** Aplica a la creación y consulta de salas, la importación de playlists, la búsqueda de jugadores y los eventos de socket. En sockets falla "abierto" para no tumbar una partida si Redis cae.
- **Cabeceras.** CSP estricta para la SPA (solo permite `open.spotify.com` como iframe), `nosniff` y `Referrer-Policy`.
- **Infraestructura.** Las bases solo escuchan en `127.0.0.1` en desarrollo y no se exponen al host en producción. Mongo usa un usuario de app con `readWrite` (no root) y Redis va con contraseña, sin persistencia y sin `FLUSHALL`/`CONFIG`/`DEBUG`. Para el proxy de confianza se usa `TRUST_PROXY` con una IP/CIDR, nunca `true`.
- **Secretos.** `.env` está en `.gitignore`. Solo se versionan los `.env.example`.

---

## Puesta en marcha

### Requisitos

- Docker y Docker Compose
- Node.js ≥ 20.12 (recomendado 22)
- Flutter con Dart ≥ 3.14

### 1. Variables de entorno

Copia las plantillas y rellena las contraseñas:

```bash
cp .env.example .env
```

```bash
cp backend/.env.example backend/.env
```

En `backend/.env` usa las mismas contraseñas que en `.env` dentro de `DATABASE_URL`, `MONGODB_URI` y `REDIS_URL`, y define `SPOTIFY_WORKER_SECRET` (mín. 16 caracteres).

### 2. Bases de datos

```bash
docker compose up -d
```

Levanta PostgreSQL, MongoDB y Redis con healthchecks.

### 3. Backend

```bash
cd backend && npm install && npx prisma migrate dev && npm run dev
```

El backend queda en `http://localhost:3001`. Comprueba que `GET /health` devuelva `ok` para las tres bases.

### 4. Frontend

```bash
cd frontend/skipster_app && flutter pub get && flutter run -d chrome --web-port 8080
```

`CORS_ORIGIN` del backend debe coincidir con el origen del frontend (por defecto `http://localhost:8080`). Para apuntar a otro backend usa `--dart-define=API_URL=https://...`.

---

## Pruebas

| Comando | Qué cubre |
| :-- | :-- |
| `npm test` (en `backend/`) | Unitarios: motor de juego (cada transición y caso borde), sanitización anti-trampas y pipeline musical. |
| `npm run test:integration` | Integración contra las bases reales: partida completa por sockets, jugadores y servido estático. |
| `npm run typecheck` | Chequeo de tipos de TypeScript. |
| `flutter analyze && flutter test` | Análisis estático y tests de modelos, cliente HTTP, socket (con transporte falso), lobbies, pantallas de juego y línea del tiempo. |
| `node backend/test/e2e-browser/three-browsers.mjs [A\|B\|C\|D\|all]` | E2E con **3 navegadores** (Host + 2 equipos) contra el build web: lobby y ajustes (A), partida Clásica completa (B), partida Trivia completa (C) y sala inactiva 15 min que se cancela sola (D, requiere `MONGODB_URI`). Con `GIF=1` guarda ráfagas de capturas de las animaciones (de ahí sale el GIF de este README). |

---

## Despliegue en producción

Una sola imagen sirve el backend **y** el build de Flutter Web:

```bash
docker compose -f docker-compose.yml -f docker-compose.prod.yml up -d --build
```

- El `Dockerfile` (multi-stage) compila Flutter Web sin CDN (CanvasKit desde el propio origen), compila TypeScript, instala solo dependencias de producción y corre como usuario `node`, con healthcheck.
- Un servicio `migrate` aplica `prisma migrate deploy` antes de arrancar el backend.
- Las bases no publican puertos. El backend escucha en `127.0.0.1:3001` y se publica con un reverse proxy (nginx, Caddy o Cloudflare Tunnel).
- `.env` debe definir además `SPOTIFY_WORKER_URL`, `SPOTIFY_WORKER_SECRET` y `PUBLIC_URL` (origen público, que se usa para CORS y los enlaces de invitación).

---

## Cómo está desarrollado

Skipster se construyó **fase por fase** con Claude Code, a partir de un documento maestro de contexto y planes por área:

- **Fuente de verdad:** `.claude/docs/prompt_maestro_de_contexto_skipster.md`
- **Planes:** `.claude/docs/plan_general.md`, `.claude/docs/backend/plan_backend.md`, `.claude/docs/frontend/plan_frontend.md`
- **Registro de cambios posteriores:** `.claude/docs/cambios/` (decisiones de diseño, tareas y resultados de cada ronda)

### Fases

| Fase | Contenido |
| :-- | :-- |
| 0 | Infraestructura: Docker Compose, esqueletos de backend y Flutter, `/health` |
| 1 | Pipeline musical: Worker, enriquecimiento iTunes/Deezer en segundo plano |
| 2 | Motor de juego, sockets, sanitización y timers (el contrato queda congelado aquí) |
| 3 | Frontend: router, socket con reconexión, Home y lobbies |
| 4 | Frontend: reproductor de Spotify, consola del Host, línea del tiempo, skip, bono y podio |
| 5 | Resiliencia, E2E, endurecimiento, imagen de producción e identidad de marca |
| Cambios 1–3 | Robo de puntos, modo Trivia, modos de mazo, objetivos, fichas de skip, jugadores registrados y rediseño visual |

Al congelar el contrato de Socket.IO al inicio de la Fase 2, el frontend pudo avanzar en paralelo con el motor.

### Agentes y gate de calidad

Cada tarea la construye un agente especializado (`.claude/agents/`): `typescript-pro`, `node-specialist`, `websocket-engineer`, `flutter-expert`, `docker-expert`, `postgres-pro`, etc. Antes de cerrar cada fase pasa por el mismo **gate**:

1. Tests y análisis estático en verde.
2. `code-reviewer` + `silent-failure-hunter` (en paralelo).
3. `type-design-analyzer` si hay tipos nuevos.
4. `/ponytail-review`: borrar lo que sobra.
5. `security-auditor` si se tocan secretos, sockets o entrada externa.
6. `/ponytail-debt`: inventario de los atajos deliberados.

Las skills del proyecto (`.claude/skills/`) cubren Flutter, Dart, MongoDB, Redis y la filosofía *ponytail* (lo más simple que funcione).

### Convenciones

- Documentación y comentarios en **español**; código, variables, endpoints y eventos en **inglés**.
- TypeScript con `strict: true`; Dart con null-safety y análisis estricto.
- Todo estado que sale por Socket.IO pasa por `sanitize.ts`.
- `SPOTIFY_WORKER_SECRET` y la URL del Worker nunca aparecen en Flutter.

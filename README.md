# Skipster

**English** · [Español](README.es.md)

**Skipster** is a real-time multiplayer music trivia game. It is played with the players' own public Spotify playlists: a **Host** (the DJ) plays the songs and the **teams** have to guess the title and artist, then place each song on their **timeline** by release year. The first team to reach the points goal, the cards goal or both wins.

The app is built with Flutter: it runs in the browser (Flutter Web) and also compiles to Android and iOS. The backend is Node.js + TypeScript on top of PostgreSQL, MongoDB and Redis.

<p align="center"><img src="docs/readme/skipster.gif" width="300" alt="A Skipster game: animated home screen, timeline placement with a neon lightning bolt and a result with confetti"></p>

---

## Contents

1. [Screenshots](#screenshots)
1. [How to play](#how-to-play)
1. [Architecture](#architecture)
1. [Backend](#backend)
1. [Frontend](#frontend)
1. [Music pipeline](#music-pipeline)
1. [Security and anti-cheating](#security-and-anti-cheating)
1. [Getting started](#getting-started)
1. [Tests](#tests)
1. [Production deployment](#production-deployment)
1. [How it was built](#how-it-was-built)

---

## Screenshots

The app's UI is in Spanish.

| Host lobby | Guided tour (Host) | Guided tour (team) |
| :--: | :--: | :--: |
| <img src="play_store/captura_1_lobby_host.png" width="220"> | <img src="play_store/captura_2_recorrido_host.png" width="220"> | <img src="play_store/captura_3_recorrido_equipo.png" width="220"> |
| **Grading the answer** | **Timeline** | **Turn summary** |
| <img src="play_store/captura_4_calificar.png" width="220"> | <img src="play_store/captura_5_linea_del_tiempo.png" width="220"> | <img src="play_store/captura_6_resumen.png" width="220"> |

**Animations:** when a team picks a slot on the timeline, the arrow flashes a **neon lightning bolt** and the card drops into place. A correct answer counts the points up and fires confetti; a miss shakes the screen. On the home screen the background moves, the turntable spins with its equalizer and the logo slams in. All of them honor the system's "reduce motion" setting.

| Lightning on placement | Correct: points and confetti | Home |
| :--: | :--: | :--: |
| <img src="docs/readme/rayo_flecha.png" width="220"> | <img src="docs/readme/acierto.png" width="220"> | <img src="docs/readme/inicio.png" width="220"> |

---

## How to play

### Roles

| Role | What they see and do |
| :-- | :-- |
| **Host** | Creates the room (code `SKP-####`), shares the `/join/:roomCode` link and sets the rules in the lobby. During the game they see the full song (title, artist, album, year and who contributed the playlist), play it with the **official embedded Spotify player** and grade the teams' spoken answers. |
| **Teams** | Join with the link, pick a name (default `Equipo N`), add players and their public playlists (or search for already registered players). In the game they **only** see their timeline and their turn controls, never the data of the song in play. |

### Turn flow (Classic mode)

1. The Host opens the player and the song plays.
2. Closing it starts an **authoritative timer** (30 s by default) for the team whose turn it is.
3. The Host grades: **Yes** (title and artist), **Partial** (only one) or **No**.
4. If they got it right, the team **picks the slot** on their timeline where they think the song goes. The placement is correct if `left_year ≤ year ≤ right_year` (cards from the same year count as a single span).
5. With **Yes** and a correct placement, the team can try for **Bonus Points** by guessing the album (the Host approves or rejects). If they miss they lose points but keep the card.
6. If the team fails (No, time runs out or wrong placement), a **5 s steal window** opens: the first team to press **Steal** pays a cost, answers and, if the Host approves, places the song on **its own** timeline.

Also:

- **Skip**: discards the turn's song (max. 1 per turn). Free with a skip token (earned with each **Yes** or approved steal); without a token it costs points.
- **Trivia mode**: no assigned turns. Every team has a red **¡RESPONDER!** (answer) button and the first to press it takes the turn. If they miss they lose points and the others can steal.
- **Deck modes**: `MIXED` (all playlists shuffled together), `OWN` (each team gets songs from its own playlists) and `INVERTED` (only from the other teams' playlists).
- **Win condition**: `BOTH` (points **and** cards), `POINTS` or `CARDS`. Ties produce several winners.

All scores and goals are configured in the lobby. Defaults live in `backend/src/modules/game/contract.ts` (`settingsObject`).

### State machine

```text
LOBBY ──(game:start)──► TURN_AUDIO_PLAYBACK ◄──(skip)
                            │  host:embed_closed        (Trivia: TRIVIA_BUZZ / team:buzz)
                            ▼
                     TURN_GUESSING_TIMER ──(timer expires / NO)────────────┐
                            │ host:grade_turn YES|PARTIAL                  │
                            ▼                                              ▼
                      TEAM_PLACEMENT ──(wrong placement)───────► STEAL_WINDOW (5 s)
                            │ correct                                      │ team:steal
                            ▼                                              ▼
                  BONUS_DECISION (YES only)                      HOST_STEAL_GRADING
                            │ tries                                        │ approved
                            ▼                                              ▼
                   HOST_BONUS_GRADING                              STEAL_PLACEMENT
                            │                                              │
                            └──────────────► TURN_SUMMARY ◄────────────────┘
                                                  │ host:next_turn
                                    ┌─────────────┴─────────────┐
                                    ▼                           ▼
                                next turn                   GAME_OVER
```

---

## Architecture

```text
┌──────────────────────────────────────────────────────────────────────┐
│                 FRONTEND · Flutter (Web / Android / iOS)              │
│     Host view + Spotify Embed           Team view + Timeline          │
└───────────────┬───────────────────────────────────┬──────────────────┘
                │ HTTPS (REST)                      │ WSS (Socket.IO)
                ▼                                   ▼
┌──────────────────────────────────────────────────────────────────────┐
│                  BACKEND · Node.js + TypeScript (Fastify)             │
│  • REST API: rooms, playlist import, player search                    │
│  • Pure game engine + Socket.IO (authoritative timers)                │
│  • Metadata enrichment (iTunes → Deezer) + background sweep           │
│  • Also serves the Flutter Web build in production                    │
└────┬───────────────┬────────────────┬────────────────┬───────────────┘
     ▼               ▼                ▼                ▼
┌─────────┐   ┌────────────┐   ┌─────────────┐   ┌────────────────────┐
│  Redis  │   │ PostgreSQL │   │   MongoDB   │   │ Cloudflare Worker  │
│ quotas, │   │ catalog:   │   │ live games; │   │ reads playlists    │
│  rate   │   │ playlists, │   │ deleted     │   │ from Spotify's     │
│  limit  │   │ tracks,    │   │ after 15    │   │ public embed (with │
│         │   │ players    │   │ min idle    │   │ a secret key)      │
└─────────┘   └────────────┘   └─────────────┘   └────────────────────┘
```

### Principles

1. **The server is in charge.** State, timer, year validation and scores are computed in Node. Flutter only renders the state it receives and sends intents (`team:select_slot`, `host:grade_turn`…).
2. **Asymmetric information.** The Host and the teams receive different views of the same state. Everything goes out through a single point: `backend/src/modules/game/sanitize.ts`.
3. **The secret never leaves the backend.** `SPOTIFY_WORKER_SECRET` and the Worker URL only exist in the backend's environment variables.
4. **No OAuth, no own audio.** Playlists are read through the Worker and audio is played by Spotify's official embed (`open.spotify.com/embed/track/{id}`).
5. **The simplest thing that works.** Deliberate shortcuts are marked with `// ponytail: <limit>, <how to scale>` so they can be tracked.

### Why three databases

| Store | What it holds | Why |
| :-- | :-- | :-- |
| **PostgreSQL 16** (Prisma) | `playlists`, `tracks`, `playlist_tracks`, `players`, `player_playlists` | Relational catalog reused across games; migrations are versioned. |
| **MongoDB 7** (official driver) | `matches` collection: one document per room with teams, timelines, deck and current turn | Game state is a nested document read and replaced whole on every action. Unique index on `roomCode`. A sweep every 60 s cancels rooms idle for 15 min (notifying connected clients) and a 24 h TTL index stays as a fallback. |
| **Redis 7** (ioredis) | Only `ratelimit:*` counters (traffic and iTunes/Deezer quotas) | Traffic limits; **stores no song or playlist data** (always read from PostgreSQL). No persistence and dangerous commands disabled. |

---

## Backend

`backend/` · Node.js ≥ 20.12 (Docker image with Node 22) · TypeScript `strict` · ESM.

| Piece | Technology |
| :-- | :-- |
| HTTP | Fastify 5 + `@fastify/cors` + `@fastify/static` |
| Real time | Socket.IO 4 |
| Validation | Zod 4 (environment variables, REST bodies and socket payloads) |
| PostgreSQL | Prisma 6 |
| MongoDB | `mongodb` (native driver) |
| Redis | ioredis |
| Tests | `node:test` + `tsx` (no extra framework) |

### Structure

```text
backend/
├── prisma/                  # schema.prisma + migrations
├── src/
│   ├── server.ts            # Boot: connections, indexes, timer recovery, background sweep
│   ├── app.ts               # Fastify, CORS, CSP, routes, static SPA and Socket.IO
│   ├── config/              # env.ts (Zod) and db.ts (Prisma, Mongo, Redis, health)
│   ├── middlewares/         # errors.ts (AppError → JSON) and rateLimit.ts (fixed window in Redis)
│   └── modules/
│       ├── game/
│       │   ├── contract.ts  # Frozen contract: types, settings and every event's payload
│       │   ├── engine.ts    # PURE engine: apply(match, action, now) → new match | error
│       │   ├── socket.ts    # Handlers: validate → check role → per-room queue → engine → save → emit
│       │   ├── sanitize.ts  # toHostView / toTeamView (allowlist)
│       │   └── match.model.ts
│       ├── music/           # workerClient, enrich (iTunes/Deezer), playlistService, backgroundEnrich
│       ├── rooms/           # POST /api/rooms, GET /api/rooms/:roomCode
│       └── players/         # GET /api/players?q=
└── test/                    # unit, integration and browser E2E
```

### Game engine design

- **`engine.ts` is a pure function.** It takes the `Match`, an `Action` (`START`, `GRADE_TURN`, `SELECT_SLOT`, `STEAL`…) and the time, and returns a new `Match` or `{ ok: false, code, message }`. It touches no network or database, so every transition is tested in isolation.
- **`socket.ts` orchestrates.** Each event is validated with Zod, the socket's role is checked (Host or active team, with constant-time token comparison) and it is queued **per room** so two simultaneous actions don't clobber each other. Then it is saved to Mongo and `room:state_host` / `room:state_team` are emitted.
- **Ack responses.** Every event answers `{ ok: true, … }` or `{ ok: false, code, message }`. `room:error` is reserved for unsolicited notices (`KICKED`, `SESSION_REPLACED`, `ROOM_CANCELLED`).
- **Authoritative timers.** `timerEndsAt` is stored in the document and states include `serverNow` so the client corrects clock skew. On restart, `game.recover()` re-arms the timers of games in progress.
- **Scale:** a single Node instance (queue and timers in memory). Scaling out would need `@socket.io/redis-adapter` and a Redis lock.

### REST API

| Method | Route | Description |
| :-- | :-- | :-- |
| `GET` | `/health` | PostgreSQL, MongoDB and Redis status (`503` if any fails). |
| `POST` | `/api/rooms` | Creates a room → `{ roomCode, hostToken, inviteUrl }`. |
| `GET` | `/api/rooms/:roomCode` | `{ roomCode, status, joinable, nextTeamName }`. |
| `POST` | `/api/playlists/import` | `{ url }` → `{ id, name, owner, totalTracks, playableTracks }`. |
| `GET` | `/api/players?q=` | Searches registered players with their playlists (min. 3 characters). |

### Socket.IO events

**Client → server:** `room:join_host`, `room:join_team`, `lobby:update_team`, `lobby:toggle_ready`, `host:update_settings`, `host:kick_team`, `host:cancel_room`, `game:start`, `host:embed_closed`, `team:buzz`, `team:use_skip`, `team:select_slot`, `host:grade_turn`, `team:bonus_decision`, `host:grade_bonus`, `team:steal`, `host:grade_steal`, `host:next_turn`.

**Server → client:** `room:state_host` (Host only), `room:state_team` (to each team, sanitized) and `room:error`.

Each payload's details and the differences from the original spec are in the header of `backend/src/modules/game/contract.ts`.

---

## Frontend

`frontend/skipster_app/` · Flutter (Dart ≥ 3.14) · null-safety with `strict-casts`, `strict-inference` and `strict-raw-types`.

| Piece | Package |
| :-- | :-- |
| State | `flutter_riverpod` |
| Navigation and deep links | `go_router` |
| Real time | `socket_io_client` |
| HTTP | `dio` |
| Persistent session | `shared_preferences` |
| Player on mobile | `webview_flutter` |
| Player on web | `package:web` (iframe with `HtmlElementView`) |

### Structure

```text
lib/
├── main.dart / app.dart
├── core/          # config (API_URL), router, theme/brand, api_client, socket_service, session_store, providers
├── models/        # RoomState, TurnState, TeamInfo, RoomSettings, cards… (manual fromJson, no build_runner)
├── features/
│   ├── home/      # Create a game / join by code
│   ├── lobby/     # Host lobby (settings editor) and team lobby (players, playlists, search)
│   ├── host/      # Host console: player, timer, grading, steal, bonus
│   └── team/      # Interactive timeline, skip, steal, Trivia button, final podium
└── shared/widgets/
    └── spotify_embed/   # Conditional import: iframe on web, WebView on Android/iOS
```

### Routes

| Route | Screen |
| :-- | :-- |
| `/` | Home |
| `/host/:roomCode` | Host lobby and console |
| `/join/:roomCode` | Join as a team (the link the Host shares) |
| `/play/:roomCode` | Team lobby and game |

Routes have guards: they normalize the room code and redirect based on the saved session.

### Key decisions

- **Automatic reconnection.** `roomCode` + `hostToken`/`reconnectToken` are stored in `shared_preferences` (`localStorage` on web). If the page reloads or the phone locks, the session recovers by itself.
- **Secret-free config.** The client only knows `API_URL` (`--dart-define`). In web *release* without the define it uses the same origin, because the backend serves the SPA.
- **Visual identity.** Neon look with bundled Montserrat and Inter fonts (OFL, work offline), animations that honor "reduce motion" and custom splash and icons.
- **Mobile-first.** Responsive layouts. The timeline shows arrows on each side of every card to pick the slot.

---

## Music pipeline

This is how `POST /api/playlists/import` works:

```text
Spotify URL ──regex──► playlistId
      │
      ├─ 1. PostgreSQL (synced < 24 h) → respond
      └─ 2. Cloudflare Worker (X-Worker-Key) → track list
                │
                ▼
      Insert new tracks (is_playable = false) and respond (~1 s)
      Register the playlist owner as a player
                │
                ▼
      In the background: iTunes Search API → Deezer (fallback)
        → album, release year and cover · is_playable = has a valid year
```

- **Provider quotas.** A global limit in Redis keeps requests under iTunes' (~20 req/min) and Deezer's public limits. A rate-limit failure is **not** cached as "no data".
- **Background sweep.** Every 60 s, `backgroundEnrich.ts` retries metadata for tracks still missing a year (batches of 10, max. 5 attempts per track).
- Only tracks with a valid year enter the deck.
- The Worker code is backed up in `cloudflare/worker/index.js`. It compares the key in constant time and validates the playlist id.

---

## Security and anti-cheating

- **Per-role sanitization.** `toTeamView` is built from an allowlist: teams never receive tokens, `socketId`, the deck or the song in play until `TURN_SUMMARY`/`GAME_OVER`. During the bonus the album, cover and id are hidden too. A test fails if any of them leaks.
- **Impersonation.** Every event checks that the sender is the Host or the active team, with UUID tokens compared in constant time.
- **Input validation.** Zod validates environment variables, REST bodies and every socket payload. Body and message sizes are capped (16 KB).
- **Rate limiting in Redis.** Applies to room creation and lookup, playlist import, player search and socket events. On sockets it fails "open" so a Redis outage doesn't kill a game.
- **Headers.** Strict CSP for the SPA (only `open.spotify.com` allowed as an iframe), `nosniff` and `Referrer-Policy`.
- **Infrastructure.** Databases only listen on `127.0.0.1` in development and are not exposed to the host in production. Mongo uses an app user with `readWrite` (not root) and Redis has a password, no persistence and no `FLUSHALL`/`CONFIG`/`DEBUG`. The trusted proxy is set with `TRUST_PROXY` to an IP/CIDR, never `true`.
- **Secrets.** `.env` is in `.gitignore`. Only `.env.example` files are versioned.

---

## Getting started

### Requirements

- Docker and Docker Compose
- Node.js ≥ 20.12 (22 recommended)
- Flutter with Dart ≥ 3.14

### 1. Environment variables

Copy the templates and fill in the passwords:

```bash
cp .env.example .env
```

```bash
cp backend/.env.example backend/.env
```

In `backend/.env`, use the same passwords as in `.env` inside `DATABASE_URL`, `MONGODB_URI` and `REDIS_URL`, and set `SPOTIFY_WORKER_SECRET` (min. 16 characters).

### 2. Databases

```bash
docker compose up -d
```

Starts PostgreSQL, MongoDB and Redis with healthchecks.

### 3. Backend

```bash
cd backend && npm install && npx prisma migrate dev && npm run dev
```

The backend runs at `http://localhost:3001`. Check that `GET /health` returns `ok` for all three databases.

### 4. Frontend

```bash
cd frontend/skipster_app && flutter pub get && flutter run -d chrome --web-port 8080
```

The backend's `CORS_ORIGIN` must match the frontend origin (default `http://localhost:8080`). To point to another backend use `--dart-define=API_URL=https://...`.

---

## Tests

| Command | What it covers |
| :-- | :-- |
| `npm test` (in `backend/`) | Unit: game engine (every transition and edge case), anti-cheat sanitization and music pipeline. |
| `npm run test:integration` | Integration against the real databases: full game over sockets, players and static serving. |
| `npm run typecheck` | TypeScript type check. |
| `flutter analyze && flutter test` | Static analysis and tests for models, HTTP client, socket (with a fake transport), lobbies, game screens and timeline. |
| `node backend/test/e2e-browser/three-browsers.mjs [A\|B\|C\|D\|all]` | E2E with **3 browsers** (Host + 2 teams) against the web build: lobby and settings (A), full Classic game (B), full Trivia game (C) and a room idle for 15 min that cancels itself (D, needs `MONGODB_URI`). With `GIF=1` it saves frame bursts of the animations (used for this README's GIF). |

---

## Production deployment

A single image serves the backend **and** the Flutter Web build:

```bash
docker compose -f docker-compose.yml -f docker-compose.prod.yml up -d --build
```

- The multi-stage `Dockerfile` builds Flutter Web without a CDN (CanvasKit from the same origin), compiles TypeScript, installs only production dependencies and runs as the `node` user, with a healthcheck.
- A `migrate` service runs `prisma migrate deploy` before the backend starts.
- Databases publish no ports. The backend listens on `127.0.0.1:3001` and is exposed through a reverse proxy (nginx, Caddy or Cloudflare Tunnel).
- `.env` must also define `SPOTIFY_WORKER_URL`, `SPOTIFY_WORKER_SECRET` and `PUBLIC_URL` (public origin, used for CORS and invite links).

---

## How it was built

Skipster was built **phase by phase** with Claude Code, from a master context document and per-area plans (in Spanish):

- **Source of truth:** `.claude/docs/prompt_maestro_de_contexto_skipster.md`
- **Plans:** `.claude/docs/plan_general.md`, `.claude/docs/backend/plan_backend.md`, `.claude/docs/frontend/plan_frontend.md`
- **Later change log:** `.claude/docs/cambios/` (design decisions, tasks and results of each round)

### Phases

| Phase | Content |
| :-- | :-- |
| 0 | Infrastructure: Docker Compose, backend and Flutter skeletons, `/health` |
| 1 | Music pipeline: Worker, background iTunes/Deezer enrichment |
| 2 | Game engine, sockets, sanitization and timers (the contract is frozen here) |
| 3 | Frontend: router, socket with reconnection, Home and lobbies |
| 4 | Frontend: Spotify player, Host console, timeline, skip, bonus and podium |
| 5 | Resilience, E2E, hardening, production image and brand identity |
| Changes 1–3 | Point steals, Trivia mode, deck modes, goals, skip tokens, registered players and visual redesign |

Freezing the Socket.IO contract at the start of Phase 2 let the frontend move forward in parallel with the engine.

### Agents and quality gate

Each task is built by a specialized agent (`.claude/agents/`): `typescript-pro`, `node-specialist`, `websocket-engineer`, `flutter-expert`, `docker-expert`, `postgres-pro`, etc. Before closing each phase it goes through the same **gate**:

1. Tests and static analysis green.
2. `code-reviewer` + `silent-failure-hunter` (in parallel).
3. `type-design-analyzer` if there are new types.
4. `/ponytail-review`: delete what's not needed.
5. `security-auditor` if secrets, sockets or external input are touched.
6. `/ponytail-debt`: inventory of deliberate shortcuts.

The project's skills (`.claude/skills/`) cover Flutter, Dart, MongoDB, Redis and the *ponytail* philosophy (the simplest thing that works).

### Conventions

- Documentation and comments in **Spanish**; code, variables, endpoints and events in **English**.
- TypeScript with `strict: true`; Dart with null-safety and strict analysis.
- All state sent over Socket.IO goes through `sanitize.ts`.
- `SPOTIFY_WORKER_SECRET` and the Worker URL never appear in Flutter.

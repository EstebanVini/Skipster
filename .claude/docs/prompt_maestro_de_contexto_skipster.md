# SKIPSTER — Prompt Maestro de Contexto y Arquitectura

> **Instrucción para Claude Code:** Este documento es la fuente de verdad técnica y funcional de **Skipster**. Úsalo como contexto base para diseñar, estructurar, programar y probar cada módulo del proyecto. Antes de escribir código para una fase, verifica el esquema de datos, la seguridad (especialmente no filtrar metadatos de la canción activa a los equipos) y los contratos de Socket.IO definidos aquí.

---

## 1. Visión General del Proyecto

**Skipster** es un juego web multijugador en tiempo real (compilable a Android e iOS mediante Flutter) basado en trivia musical y líneas del tiempo, inspirado en mecánicas tipo *Hitster* pero alimentado con las playlists públicas de Spotify de los propios jugadores.

* **Modelo de partida:** Un **Host** crea una sala y comparte un enlace de invitación con al menos **2 equipos** ($N \ge 2$ dispositivos conectados como equipos + 1 Host).
* **Preparación colaborativa:** Cada equipo puede registrar $X$ jugadores locales y cada jugador agrega $X$ enlaces de playlists públicas de Spotify.
* **Sin OAuth de Spotify:** Las playlists se leen a través de un **Cloudflare Worker** ya existente (protegido con llave secreta en el backend), y los metadatos faltantes (año de lanzamiento, álbum y portada) se enriquecen con **iTunes Search API** y **Deezer Public API**.
* **Reproducción delegada:** La app no aloja ni transmite audio propio; el Host reproduce la canción mediante un reproductor incrustado oficial de Spotify (`open.spotify.com/embed/track/{id}`).

---

## 2. Reglas del Juego y Máquina de Estados (Gameplay)

### 2.1 Roles y Vistas (Asimetría de Información)
En una partida conectada existen dos roles con pantallas completamente distintas:

1. **Vista del Host (Moderador / DJ):**
   * Crea la sala, configura reglas (puntos, objetivo de cartas para ganar, tiempo de respuesta) y comparte el link `/join/:roomCode`.
   * Ve el estado del Lobby y cuándo cada equipo está listo (`ready`).
   * Durante la partida, ve la información completa de la canción en turno: **Título, Artista, Álbum, Año de lanzamiento** y quién aportó la playlist.
   * Abre una ventana emergente (modal) con el **Spotify Embed** para reproducir la canción.
   * Al cerrar la ventana emergente, se dispara automáticamente un **temporizador autoritativo de 30 segundos** para el equipo en turno.
   * Califica la respuesta oral del equipo con 3 botones:
     * **Sí** (adivinó Nombre de la canción **y** Artista).
     * **Parcial** (adivinó solo Nombre de la canción **o** solo Artista).
     * **No** (no adivinó ninguno).
   * Cuando un equipo activa **Puntos Extra**, el Host ve el nombre del **Álbum** y decide si el equipo acertó (**Aprobar** / **Rechazar**).

2. **Vista de los Equipos (Jugadores):**
   * Se unen mediante el enlace del Host, nombran a su equipo, agregan a sus integrantes y pegan los enlaces de playlists públicas de Spotify de cada integrante.
   * Ven su **Línea del Tiempo** cronológica (tarjetas ordenadas por año de lanzamiento).
   * **Carta inicial:** Al iniciar la partida, cada equipo recibe **1 canción inicial aleatoria** ya revelada y colocada en su línea del tiempo como punto de referencia (configurable en ajustes de sala).
   * En su turno:
     * **Seleccionar rango de años:** Eligen en qué hueco de su línea del tiempo colocar la canción misteriosa (antes de la primera carta, entre dos cartas existentes, o después de la última).
     * **Botón "Hacer Skip":** Permite descartar la canción actual y pedir una nueva. **Resta puntos** y solo se puede usar **1 vez por turno**.
     * **Botón "Puntos Extra" (Adivinar Álbum):** Solo aparece **después** de haber adivinado correctamente la canción **y** haberla colocado correctamente en la línea del tiempo.
       * Si el equipo elige intentarlo y acierta (validado por el Host) → **gana puntos extra**.
       * Si falla → **pierde puntos**, pero **NO pierde la canción** ni su posición en la línea del tiempo.
       * El equipo también puede declinar el intento y pasar el turno sin riesgo.

### 2.2 Regla de Validación de la Línea del Tiempo
Si el equipo coloca la canción misteriosa (año $Y$) en un hueco entre la carta izquierda (año $Y_{\text{izq}}$, o $-\infty$ si es el inicio) y la carta derecha (año $Y_{\text{der}}$, o $+\infty$ si es el final), la colocación es válida si y solo si:

$$Y_{\text{izq}} \le Y \le Y_{\text{der}}$$

*(Nota: si el año coincide exactamente con una carta adyacente, colocarla a cualquiera de sus dos lados cuenta como correcto).*

### 2.3 Sistema de Puntuación Base (Configurable en Sala)
| Evento | Puntos (Default) | ¿Se añade la carta a la línea del tiempo? |
| :--- | :--- | :--- |
| Colocación correcta + Host marca **Sí** | `+100` | Sí (habilita botón **Puntos Extra**) |
| Colocación correcta + Host marca **Parcial** | `+50` | Sí (configurable si habilita Puntos Extra; default: solo en **Sí**) |
| Colocación correcta + Host marca **No** | `+25` | Sí (no habilita Puntos Extra) |
| Colocación incorrecta (sin importar respuesta) | `0` | No (la canción se descarta) |
| **Skip** de canción (máx. 1 por turno) | `-25` | N/A (se sortea otra canción) |
| **Puntos Extra (Álbum)** acertado | `+50` | Mantiene la carta |
| **Puntos Extra (Álbum)** fallado | `-25` | Mantiene la carta |

### 2.4 Máquina de Estados de la Partida
```text
LOBBY
  │ (Todos los equipos Ready + Host presiona "Iniciar")
  ▼
TURN_AUDIO_PLAYBACK  ◄──(Si el equipo usa "Skip" [máx 1/turno]: resta puntos y saca nueva canción)
  │ (Host cierra el modal del Spotify Embed)
  ▼
TURN_GUESSING_TIMER  (Contador autoritativo de 30s; el equipo elige slot en timeline y responde)
  │ (Se acaba el tiempo O el equipo bloquea su slot y el Host califica)
  ▼
HOST_GRADING         (Host presiona: "Sí" | "Parcial" | "No")
  │
  ├──(Si timeline correcto Y Host = "Sí")──► BONUS_DECISION (Equipo decide: "Adivinar Álbum" o "Pasar")
  │                                             │
  │                                             ├──(Si intenta)──► HOST_BONUS_GRADING ("Aprobar" | "Rechazar")
  │                                             └──(Si pasa)─────► TURN_SUMMARY
  │
  └──(En cualquier otro caso)──────────────► TURN_SUMMARY
                                                │
                                                ├──(Alguien cumple condición de victoria)──► GAME_OVER
                                                └──(Si no)──► Siguiente equipo -> TURN_AUDIO_PLAYBACK
```

---

## 3. Arquitectura General del Sistema

```text
┌─────────────────────────────────────────────────────────────────────────┐
│                       FRONTEND (Flutter Web / Mobile)                   │
│   [Host View + Spotify Embed]         [Team Views + Timeline UI]        │
└───────────────────┬─────────────────────────────────┬───────────────────┘
                    │ HTTPS (REST)                    │ WSS (Socket.IO)
                    ▼                                 ▼
┌─────────────────────────────────────────────────────────────────────────┐
│                   BACKEND (Node.js + TypeScript)                        │
│  • API REST (Ingesta playlists, crear/validar salas, health)            │
│  • Motor de Juego + Socket.IO (Salas concurrentes, timers autoritativos)│
│  • Servicio de Enriquecimiento (iTunes Search API + Deezer fallback)    │
│  • Seguridad: CORS, Rate Limiting, manejo de .env                       │
└───┬─────────────────┬────────────────────┬────────────────────┬─────────┘
    │                 │                    │                    │
    ▼                 ▼                    ▼                    ▼
┌────────┐      ┌──────────┐        ┌─────────────┐     ┌─────────────────┐
│ Redis  │      │PostgreSQL│        │   MongoDB   │     │Cloudflare Worker│
│ (Caché │      │(Catálogo │        │(Partidas en │     │(Scraper público │
│ & Rate │      │ playlists│        │ tiempo real │     │ Spotify Embed)  │
│ Limit) │      │ y tracks)│        │ & historial)│     └─────────────────┘
└────────┘      └──────────┘        └─────────────┘
```

### Principios Arquitectónicos Clave
1. **Autoridad del Servidor:** Todo el estado del juego, el temporizador de 30 segundos, la validación de años y el cálculo de puntajes corren en Node.js. El cliente Flutter solo renderiza el estado recibido y emite intenciones.
2. **Aislamiento de Secretos:** `SPOTIFY_WORKER_SECRET` existe **únicamente** en las variables de entorno del backend. Nunca se expone al frontend.
3. **Ocultamiento de Información (Anti-Cheat):** Al emitir el estado del turno por Socket.IO, el servidor envía payloads distintos según el rol:
   * Al **Host** le envía el objeto completo (`title`, `artist`, `album`, `releaseYear`, `spotifyTrackId`, `coverUrl`).
   * A los **Equipos** les envía **solo** el `turnId`, `state`, `timerEndsAt`, `skipUsed` y sus líneas del tiempo (nunca los datos de la canción activa hasta que termine el turno).

---

## 4. Stack Tecnológico y Estructura del Monorepo

### Stack Confirmado
* **Frontend:** Flutter (Dart) — Web primero, con arquitectura lista para compilar a Android e iOS.
  * Estado: `flutter_riverpod`
  * Navegación / Deep links: `go_router`
  * Tiempo real: `socket_io_client`
  * HTTP: `dio`
* **Backend:** Node.js (v22+) + TypeScript + Fastify (o Express) + Socket.IO.
  * ORM PostgreSQL: **Prisma** (o Drizzle ORM).
  * ODM MongoDB: **Mongoose**.
  * Cliente Redis: **ioredis**.
  * Validación: **Zod**.
* **Bases de Datos y Caché:** PostgreSQL 16, MongoDB 7, Redis 7 (levantados con Docker Compose para desarrollo y servidor personal).
* **Serverless existente:** Cloudflare Worker (`spotify-playlist-worker`).

### Estructura de Directorios Propuesta
```text
Skipster/
├── CLAUDE.md                        # Este archivo de contexto maestro
├── docker-compose.yml               # PostgreSQL, MongoDB, Redis (+ backend en prod)
├── .env.example                     # Plantilla de variables de entorno
├── cloudflare/
│   └── spotify-playlist-worker/     # Código de respaldo del Worker ya desplegado
├── backend/
│   ├── src/
│   │   ├── config/                  # Env vars (Zod), DB connections (PG, Mongo, Redis)
│   │   ├── modules/
│   │   │   ├── music/               # Worker client, iTunes/Deezer enrichment, PG repo
│   │   │   ├── rooms/               # REST endpoints para crear/consultar salas
│   │   │   └── game/                # Motor de juego, máquina de estados, Socket.IO handlers
│   │   ├── middlewares/             # Rate limiter (Redis), CORS, error handler
│   │   └── server.ts
│   ├── prisma/schema.prisma         # Esquema de PostgreSQL
│   └── package.json
└── frontend/                        # Proyecto Flutter
    ├── lib/
    │   ├── core/                    # Config, router, theme, socket service
    │   ├── features/
    │   │   ├── home/                # Crear sala / Unirse por código
    │   │   ├── lobby/               # Gestión de equipos, jugadores y playlists
    │   │   ├── host/                # Pantalla del Host, modal Spotify Embed, controles
    │   │   └── team/                # Línea del tiempo interactiva, Skip, Puntos Extra
    │   └── shared/widgets/
    │       └── spotify_embed/       # Abstracción condicional Web (iframe) vs Mobile (WebView)
    └── pubspec.yaml
```

---

## 5. Pipeline de Datos Musicales y Enriquecimiento

### 5.1 Consumo del Cloudflare Worker Existente
* **Endpoint:** `${SPOTIFY_WORKER_URL}/?id={playlistId}`
* **Header obligatorio:** `X-Worker-Key: ${SPOTIFY_WORKER_SECRET}`
* **Respuesta esperada del Worker:**
  ```json
  {
    "id": "2DGRjcP9vMJMxFyAlinMqZ",
    "name": "Nombre de la Playlist",
    "owner": "Nombre del Dueño",
    "total_returned": 50,
    "tracks": [
      {
        "title": "Nombre Canción",
        "artist": "Artista",
        "duration_ms": 210000,
        "uri": "spotify:track:4cOdK2wGLETKBW3PvgPWqT",
        "spotify_url": "https://open.spotify.com/track/4cOdK2wGLETKBW3PvgPWqT"
      }
    ]
  }
  ```

### 5.2 Flujo de Ingesta y Caché (`POST /api/playlists/import`)
1. Extraer `playlistId` de la URL con regex `/playlist\/([a-zA-Z0-9]+)/`.
2. **Sin caché en Redis** (cambios 4 y 6): los datos de playlists y canciones se leen siempre de PostgreSQL, porque las canciones se enriquecen en segundo plano y una caché quedaría desactualizada. Redis solo guarda contadores de rate limiting y cupos de proveedores.
3. **Nivel 1 (PostgreSQL):** Buscar en tabla `playlists` si fue sincronizada hace menos de 24 horas. Si sí, retornar.
4. **Nivel 2 (Cloudflare Worker):** Llamar al Worker (protegido por Rate Limiter en Redis para evitar abuso).
5. **Enriquecimiento de Tracks (concurrencia controlada, ej. 5 a la vez):**
   * Por cada canción, verificar primero si `spotify_track_id` ya existe enriquecido en PostgreSQL.
   * Si no existe, consultar **iTunes Search API**:
     `GET https://itunes.apple.com/search?term={artist}+{title}&entity=song&limit=3`
   * Extraer: `album` (`collectionName`), `release_year` (año de `releaseDate`), `cover_url` (`artworkUrl100` escalable a `600x600`).
   * **Fallback (Deezer Public API):** Si iTunes no devuelve coincidencia o falta el año, consultar `GET https://api.deezer.com/search?q=artist:"{artist}" track:"{title}"` y luego `GET https://api.deezer.com/album/{albumId}` para obtener `release_date`.
   * **Calidad de datos:** Marcar con `is_playable = true` solo las canciones que tengan `release_year` válido. Las canciones sin año no entran al mazo del juego (se reporta al usuario cuántas canciones válidas se importaron).
6. Guardar/actualizar en PostgreSQL (el enriquecimiento corre en segundo plano; ver `backgroundEnrich.ts`).

---

## 6. Diseño de Bases de Datos y Caché

### 6.1 PostgreSQL (Catálogo Musical Persistente)
Almacena datos relacionales reutilizables entre todas las partidas:

```sql
-- Playlists importadas
CREATE TABLE playlists (
  id VARCHAR(64) PRIMARY KEY,            -- Spotify Playlist ID
  name VARCHAR(255) NOT NULL,
  owner VARCHAR(255),
  track_count INT DEFAULT 0,
  last_synced_at TIMESTAMP NOT NULL DEFAULT NOW(),
  created_at TIMESTAMP NOT NULL DEFAULT NOW()
);

-- Catálogo normalizado y enriquecido de canciones
CREATE TABLE tracks (
  spotify_id VARCHAR(64) PRIMARY KEY,    -- ID extraído de spotify:track:{id}
  title VARCHAR(255) NOT NULL,
  artist VARCHAR(255) NOT NULL,
  album VARCHAR(255),
  release_year INT,
  duration_ms INT,
  spotify_url TEXT,
  cover_url TEXT,
  enrichment_source VARCHAR(32),         -- 'itunes' | 'deezer' | 'manual' | 'none'
  is_playable BOOLEAN NOT NULL DEFAULT FALSE,
  updated_at TIMESTAMP NOT NULL DEFAULT NOW()
);

-- Relación N:M
CREATE TABLE playlist_tracks (
  playlist_id VARCHAR(64) REFERENCES playlists(id) ON DELETE CASCADE,
  track_spotify_id VARCHAR(64) REFERENCES tracks(spotify_id) ON DELETE CASCADE,
  PRIMARY KEY (playlist_id, track_spotify_id)
);
```

### 6.2 MongoDB (Estado de Partidas en Tiempo Real)
Colección `matches` (con índice único en `roomCode` e índice TTL opcional para partidas abandonadas):

```typescript
interface MatchDocument {
  roomCode: string;                 // Ej: "SKP-4821"
  hostSocketId: string;
  hostToken: string;                // Para reconexión del Host
  status:
    | "LOBBY"
    | "TURN_AUDIO_PLAYBACK"
    | "TURN_GUESSING_TIMER"
    | "HOST_GRADING"
    | "BONUS_DECISION"
    | "HOST_BONUS_GRADING"
    | "TURN_SUMMARY"
    | "GAME_OVER";
  settings: {
    targetTimelineLength: number;   // Default: 10 canciones para ganar
    turnTimerSeconds: number;       // Default: 30
    pointsExact: number;            // Default: 100
    pointsPartial: number;          // Default: 50
    pointsTimelineOnly: number;     // Default: 25
    pointsSkipPenalty: number;      // Default: -25
    pointsBonusWin: number;         // Default: 50
    pointsBonusFail: number;        // Default: -25
  };
  teams: Array<{
    teamId: string;
    name: string;
    socketId: string | null;
    reconnectToken: string;
    isReady: boolean;
    score: number;
    players: Array<{
      playerId: string;
      name: string;
      playlistIds: string[];        // Referencias a PostgreSQL playlists.id
    }>;
    timeline: Array<{
      spotifyId: string;
      title: string;
      artist: string;
      album: string | null;
      releaseYear: number;
      coverUrl: string | null;
    }>;                             // Siempre ordenado ascendentemente por releaseYear
  }>;
  deck: {
    remainingTrackIds: string[];    // Barajado al iniciar la partida (sin duplicados)
    usedTrackIds: string[];
  };
  currentTurn: {
    turnNumber: number;
    activeTeamIndex: number;
    track: {
      spotifyId: string;
      title: string;
      artist: string;
      album: string | null;
      releaseYear: number;
      coverUrl: string | null;
      sourcePlaylistOwner: string | null;
    } | null;
    skipUsed: boolean;
    selectedSlotIndex: number | null;
    timerEndsAt: Date | null;
    hostGrade: "YES" | "PARTIAL" | "NO" | null;
    timelineCorrect: boolean | null;
    bonusAttempted: boolean;
  } | null;
  winnerTeamId: string | null;
  createdAt: Date;
  updatedAt: Date;
}
```

### 6.3 Redis (Caché y Control de Tráfico)
* `playlist:{playlistId}` → JSON de playlist y tracks enriquecidos (`TTL: 86400s`).
* `track:enrich:{spotifyId}` → Metadatos de iTunes/Deezer (`TTL: 7 días`).
* `ratelimit:import:{ip}` → Contador sliding-window (máx. 5 importaciones nuevas por minuto por IP).
* *(Opcional al escalar)* `@socket.io/redis-adapter` para múltiples instancias de Node.js.

---

## 7. Contrato de API REST y Socket.IO

### 7.1 Endpoints REST
* `POST /api/rooms` → Crea una sala nueva. Devuelve `{ roomCode, hostToken, inviteUrl }`.
* `GET /api/rooms/:roomCode` → Verifica si la sala existe y está en `LOBBY`.
* `POST /api/playlists/import` → Body `{ url: string }`. Valida, importa/enriquece y devuelve resumen (`{ id, name, owner, totalTracks, playableTracks }`).

### 7.2 Eventos Socket.IO

#### Cliente → Servidor
| Evento | Emisor | Payload | Acción |
| :--- | :--- | :--- | :--- |
| `room:join_host` | Host | `{ roomCode, hostToken }` | Conecta o reconecta al Host. |
| `room:join_team` | Equipo | `{ roomCode, teamName, reconnectToken? }` | Une o reconecta a un equipo. |
| `lobby:update_team` | Equipo | `{ teamId, players: [{ name, playlistIds }] }` | Actualiza jugadores y playlists del equipo. |
| `lobby:toggle_ready` | Equipo | `{ teamId, isReady }` | Marca al equipo como listo. |
| `game:start` | Host | `{ roomCode }` | Valida $\ge 2$ equipos listos, arma el mazo, reparte carta inicial y arranca turno 1. |
| `host:embed_closed` | Host | `{ roomCode }` | Cambia estado a `TURN_GUESSING_TIMER` e inicia timer de 30s. |
| `team:use_skip` | Equipo activo | `{ roomCode }` | Si `!skipUsed`, resta puntos y sortea nueva canción (vuelve a `TURN_AUDIO_PLAYBACK`). |
| `team:select_slot` | Equipo activo | `{ roomCode, slotIndex }` | Selecciona/bloquea posición en su línea del tiempo. |
| `host:grade_turn` | Host | `{ roomCode, grade: "YES" \| "PARTIAL" \| "NO" }` | Evalúa timeline + calificación. Si aplica, pasa a `BONUS_DECISION`. |
| `team:bonus_decision` | Equipo activo | `{ roomCode, attemptBonus: boolean }` | Decide si intenta adivinar el álbum o pasa el turno. |
| `host:grade_bonus` | Host | `{ roomCode, approved: boolean }` | Suma o resta puntos de bono (sin quitar la carta) y pasa a `TURN_SUMMARY`. |
| `host:next_turn` | Host | `{ roomCode }` | Avanza al siguiente equipo o declara `GAME_OVER`. |

#### Servidor → Clientes
* `room:state_host` → Estado completo de la partida (incluyendo `currentTurn.track`). Enviado **solo** al socket del Host.
* `room:state_team` → Estado sanitizado (`currentTurn.track` es `null` mientras no esté en `TURN_SUMMARY` o `GAME_OVER`). Enviado a los equipos.
* `timer:tick` / `timer:expired` → Sincronización del contador de 30 segundos.
* `room:error` → Mensajes de error legibles para mostrar en UI (Snackbars).

---

## 8. Arquitectura Frontend (Flutter Web + Mobile Ready)

### 8.1 Navegación y Deep Links (`go_router`)
* `/` → Pantalla de inicio (Botón "Crear Partida como Host" o ingresar código).
* `/host/:roomCode` → Lobby y Consola del Host.
* `/join/:roomCode` → Pantalla para unirse como Equipo (es la URL que comparte el Host).
* `/play/:roomCode` → Vista de partida del Equipo (Línea del Tiempo).

### 8.2 Abstracción del Reproductor de Spotify (`SpotifyEmbedPlayer`)
Para mantener compatibilidad entre **Flutter Web** y futuras compilaciones en **Android/iOS**, crear un widget con imports condicionales:
* `spotify_embed_web.dart`: Usa `HtmlElementView` + `package:web` renderizando un `<iframe>` con `src="https://open.spotify.com/embed/track/${trackId}?utm_source=generator"` y `allow="autoplay; clipboard-write; encrypted-media; fullscreen; picture-in-picture"`.
* `spotify_embed_mobile.dart`: Usa `webview_flutter` cargando la misma URL del embed.
* Al cerrar el modal que contiene este widget en la pantalla del Host, emitir `host:embed_closed`.

### 8.3 UX Clave para Celular (Mobile-First)
* **Línea del Tiempo:** Lista horizontal (o vertical scrolleable en pantallas angostas) donde entre cada par de tarjetas aparece un botón interactivo **`+ Colocar aquí`** (ej. *"Antes de 1998"*, *"Entre 1998 y 2012"*, *"Después de 2012"*).
* **Reconexión automática:** Guardar `roomCode` + `reconnectToken` (o `hostToken`) en `shared_preferences` / `localStorage` para que si un jugador recarga la página o se bloquea su celular, recupere su sesión al instante.

---

## 9. Seguridad y Variables de Entorno

Crear `.env` en `backend/` (nunca subir a Git):
```env
PORT=3001
NODE_ENV=development
CORS_ORIGIN=http://localhost:8080

# Bases de datos y Caché
DATABASE_URL=postgresql://skipster:skipster_pass@localhost:5432/skipster
MONGODB_URI=mongodb://localhost:27017/skipster
REDIS_URL=redis://localhost:6379

# Cloudflare Worker (SOLO BACKEND)
SPOTIFY_WORKER_URL=https://spotify-playlist-worker.esteban-viniegra.workers.dev
SPOTIFY_WORKER_SECRET=REEMPLAZAR_CON_SECRETO_REAL
```

---

## 10. Plan de Desarrollo por Fases (Roadmap)

Ejecuta el desarrollo de forma incremental. Al terminar cada fase, verifica que compile y pase pruebas antes de avanzar a la siguiente:

* **Fase 0 — Infraestructura y Monorepo:**
  * Configurar `docker-compose.yml` con PostgreSQL, MongoDB y Redis.
  * Inicializar proyecto `backend/` (Node.js + TypeScript + Prisma + Mongoose + ioredis + Socket.IO) y `frontend/` (Flutter Web).
* **Fase 1 — Pipeline Musical (Backend):**
  * Implementar cliente del Cloudflare Worker con manejo de errores y rate limiting en Redis.
  * Implementar enriquecedor de metadatos (iTunes Search API + Deezer fallback) y persistencia en PostgreSQL.
  * Exponer y probar `POST /api/playlists/import` con playlists reales.
* **Fase 2 — Motor de Juego y Sockets (Backend):**
  * Implementar modelo `Match` en MongoDB, creación de salas y toda la máquina de estados en Socket.IO.
  * Implementar el temporizador autoritativo de 30s, lógica de Skip, validación de línea del tiempo y flujo de Puntos Extra.
  * Escribir tests unitarios para la máquina de estados y la sanitización de payloads (anti-cheat).
* **Fase 3 — Frontend Flutter: Home y Lobby:**
  * Configurar `go_router`, `flutter_riverpod` y cliente `socket_io_client` con reconexión por token.
  * Construir pantalla de inicio, Lobby del Host (con botón de copiar link de invitación) y Lobby de Equipos (agregar jugadores y pegar URLs de playlists con feedback de canciones válidas).
* **Fase 4 — Frontend Flutter: Gameplay (Host y Equipos):**
  * Construir la vista del Host con `SpotifyEmbedPlayer` en modal, temporizador visual y botones de calificación (`Sí` / `Parcial` / `No` y bono de álbum).
  * Construir la vista de Equipos con la Línea del Tiempo interactiva, botón `Skip` (con contador de uso), alerta de `Puntos Extra` y pantalla de `GAME_OVER` con podio.
* **Fase 5 — Pulido, Resiliencia y Despliegue:**
  * Pruebas end-to-end con 1 Host + 2 Equipos simulando desconexiones y recargas.
  * Preparar `Dockerfile` de producción para desplegar el backend y el build estático de Flutter Web en el servidor personal.

---

## 11. Instrucciones de Trabajo para Claude Code

1. **Idioma:** Responde y comenta en español claro; mantén nombres de variables, endpoints, eventos y código en inglés.
2. **Paso a paso:** Empieza proponiendo y ejecutando la **Fase 0**. No generes todo el proyecto de golpe sin confirmar que la base levanta correctamente.
3. **Respeto a los límites:** Nunca pidas credenciales de Spotify API oficial ni expongas `SPOTIFY_WORKER_SECRET` en el código de Flutter.
4. **Calidad:** Usa TypeScript estricto (`strict: true`) en backend y tipado fuerte / null-safety en Dart/Flutter.
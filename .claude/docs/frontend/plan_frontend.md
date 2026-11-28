# Skipster — Plan de Desarrollo del Frontend

> Stack: Flutter (Dart 3, null-safety) — Web primero, listo para Android/iOS. `flutter_riverpod`, `go_router`, `socket_io_client`, `dio`, `shared_preferences`, `webview_flutter`, `web`.
> Referencias: [maestro](../prompt_maestro_de_contexto_skipster.md) · [plan general](../plan_general.md) · contrato: `backend/src/modules/game/contract.ts` (tarea B2.0).
> Cada tarea indica **agente que construye**, **agentes que revisan**, **skills**, **archivos** y **cuándo está hecha**. Al cerrar cada fase aplica el gate de §5 del plan general.

**Regla de oro:** el frontend nunca conoce `SPOTIFY_WORKER_SECRET` ni la URL del Worker. Solo habla con el backend (REST + Socket.IO). La UI está en español; el código en inglés.

---

## Estructura objetivo

```text
frontend/lib/
├── main.dart
├── core/
│   ├── config.dart            # API_URL vía --dart-define
│   ├── router.dart            # go_router
│   ├── theme.dart
│   ├── api_client.dart        # dio
│   ├── socket_service.dart    # socket_io_client + reconexión
│   └── session_store.dart     # shared_preferences (roomCode + token)
├── models/                    # HostState, TeamState, Team, TimelineCard, TrackInfo, MatchStatus
├── features/
│   ├── home/
│   ├── lobby/                 # host_lobby_screen, team_lobby_screen
│   ├── host/                  # host_game_screen, grading_panel
│   └── team/                  # team_game_screen, timeline_view, game_over_screen
└── shared/widgets/spotify_embed/
    ├── spotify_embed_player.dart   # export condicional
    ├── spotify_embed_web.dart
    └── spotify_embed_mobile.dart
```

---

## Fase 0 — Esqueleto

### F0.1 Crear el proyecto
- **Agente:** `flutter-expert` · **Revisión:** `code-reviewer`
- **Skills:** `flutter-apply-architecture-best-practices`, `dart-resolve-package-conflicts`
- **Detalle:** `flutter create --platforms=web,android,ios --org dev.skipster frontend`. Agregar dependencias del stack. Borrar el contador de ejemplo. `API_URL` por `--dart-define` con default `http://localhost:3001`.
- **Hecho cuando:** `flutter build web` compila.

### F0.2 Análisis estático estricto
- **Agente:** `flutter-expert`
- **Skills:** `dart-run-static-analysis`
- **Archivos:** `analysis_options.yaml`
- **Detalle:** `flutter_lints` + `strict-casts`, `strict-inference`, `strict-raw-types`.
- **Hecho cuando:** `flutter analyze` sin issues.

---

## Fase 3 — Home y Lobby

### F3.1 Modelos y parseo del estado
- **Agente:** `flutter-expert` · **Revisión:** `type-design-analyzer`
- **Skills:** `flutter-implement-json-serialization`, `dart-use-pattern-matching`, `dart-add-unit-test`
- **Archivos:** `lib/models/*.dart`, `test/models_test.dart`
- **Detalle:** `fromJson` manual con `dart:convert`. `MatchStatus` como `enum` con parseo exhaustivo (`switch` expression). `HostState` y `TeamState` son tipos **distintos**: `TeamState.currentTurn.track` es `TrackInfo?` y la UI de equipo no tiene forma de pedir más. Parsear con patrones (`case {'roomCode': String code, ...}`) y lanzar `FormatException` si falta algo.
- **Hecho cuando:** tests con JSON de ejemplo de cada estado (copiados de los tests del backend) parsean bien y rechazan payloads inválidos.

### F3.2 Router y deep links
- **Agente:** `flutter-expert` · **Revisión:** `code-reviewer`
- **Skills:** `flutter-setup-declarative-routing`
- **Archivos:** `lib/core/router.dart`, `lib/main.dart`
- **Detalle:** rutas `/`, `/host/:roomCode`, `/join/:roomCode`, `/play/:roomCode` (§8.1). URLs limpias en web (`usePathUrlStrategy`). Redirect: si no hay sesión guardada para ese `roomCode` en `/host` o `/play`, mandar a `/` o `/join`.
- **Hecho cuando:** abrir `/join/SKP-1234` directamente en el navegador carga la pantalla correcta.

### F3.3 Sesión, API y socket
- **Agente:** `flutter-expert` · **Revisión:** `silent-failure-hunter`
- **Skills:** `dart-generate-test-mocks`, `dart-add-unit-test`
- **Archivos:** `lib/core/api_client.dart`, `lib/core/socket_service.dart`, `lib/core/session_store.dart`
- **Detalle:**
  - `ApiClient` (dio): `createRoom`, `getRoom`, `importPlaylist`. Traduce `{ error: { code, message } }` a una excepción con mensaje legible.
  - `SessionStore`: guarda `roomCode`, rol y `hostToken`/`reconnectToken`.
  - `SocketService`: conecta, al (re)conectar emite `room:join_host`/`room:join_team` con el token guardado, expone `Stream` de `room:state_*` y `room:error`. Provider Riverpod (`StreamProvider`/`Notifier`) que la UI observa.
  - Mocks con `mockito` solo para `ApiClient` si los tests lo necesitan.
- **Hecho cuando:** test unitario confirma que tras una reconexión se re-emite el join con el token.

### F3.4 Pantalla Home
- **Agente:** `flutter-expert`
- **Skills:** `flutter-build-responsive-layout`
- **Detalle:** botón "Crear partida como Host" (→ `POST /api/rooms` → guardar sesión → `/host/:code`) y campo "Código de sala" (→ `GET /api/rooms/:code` → `/join/:code`).

### F3.5 Lobby del Host
- **Agente:** `flutter-expert` · **Revisión:** `code-reviewer`
- **Skills:** `flutter-build-responsive-layout`, `flutter-add-widget-test`
- **Detalle:** link de invitación con botón copiar (`Clipboard`), lista de equipos con estado `ready`, ajustes de sala (§6.2 `settings`), botón "Iniciar" habilitado solo con ≥ 2 equipos listos (el servidor valida igual).

### F3.6 Lobby del Equipo
- **Agente:** `flutter-expert` · **Revisión:** `code-reviewer`
- **Skills:** `flutter-build-responsive-layout`, `flutter-fix-layout-issues`
- **Detalle:** nombre del equipo (`room:join_team`), agregar/quitar jugadores, pegar URL de playlist por jugador → `importPlaylist` → mostrar "*N de M canciones válidas*"; `lobby:update_team` con los `playlistIds`; toggle "Listo" (`lobby:toggle_ready`). Errores como `SnackBar`.
- **Hecho cuando:** host + 2 equipos en navegadores distintos llegan a "todos listos"; recargar cualquier pestaña recupera la sesión.

**Gate Fase 3:** estándar. `security-auditor` busca en `frontend/` cualquier rastro de `WORKER`, `workers.dev` o secretos.

---

## Fase 4 — Gameplay

### F4.1 `SpotifyEmbedPlayer`
- **Agente:** `flutter-expert` · **Revisión:** `code-reviewer`
- **Skills:** `dart-fix-runtime-errors`
- **Archivos:** `lib/shared/widgets/spotify_embed/*`
- **Detalle:** `spotify_embed_player.dart` hace `export 'spotify_embed_mobile.dart' if (dart.library.js_interop) 'spotify_embed_web.dart';`. Web: `HtmlElementView` + `package:web` con `<iframe>` y los atributos `allow` de §8.2. Móvil: `webview_flutter` con la misma URL. El ID viene de `spotify:track:{id}`.
- **Hecho cuando:** el embed reproduce en Chrome; en Android compila (`flutter build apk --debug`).

### F4.2 Consola del Host
- **Agente:** `flutter-expert` · **Revisión:** `code-reviewer`, `silent-failure-hunter`
- **Skills:** `flutter-build-responsive-layout`, `flutter-add-widget-test`
- **Archivos:** `lib/features/host/*`
- **Detalle:** por estado (`switch` exhaustivo sobre `MatchStatus`):
  - `TURN_AUDIO_PLAYBACK`: título, artista, álbum, año, dueño de la playlist, portada; botón que abre el modal con el embed; al cerrarlo → `host:embed_closed`.
  - `TURN_GUESSING_TIMER` / `HOST_GRADING`: cuenta regresiva calculada desde `timerEndsAt` (un `Ticker`/`Timer.periodic` local, sin depender de `timer:tick`); botones **Sí / Parcial / No** → `host:grade_turn`.
  - `HOST_BONUS_GRADING`: álbum visible y **Aprobar / Rechazar** → `host:grade_bonus`.
  - `TURN_SUMMARY`: resultado y "Siguiente turno" → `host:next_turn`.
  - Marcador de todos los equipos siempre visible.

### F4.3 Línea del tiempo del Equipo
- **Agente:** `flutter-expert` · **Revisión:** `code-reviewer`
- **Skills:** `flutter-build-responsive-layout`, `flutter-fix-layout-issues`, `flutter-add-widget-test`
- **Archivos:** `lib/features/team/timeline_view.dart`, `test/timeline_view_test.dart`
- **Detalle:** horizontal en pantallas anchas, vertical con scroll en angostas (`LayoutBuilder`). Entre cada par de cartas un botón "+ Colocar aquí" con etiqueta "*Antes de 1998*" / "*Entre 1998 y 2012*" / "*Después de 2012*"; tocarlo emite `team:select_slot { slotIndex }`. Solo interactivo si es el equipo activo y el estado lo permite.
- **Hecho cuando:** widget test verifica etiquetas e índice emitido para timelines de 1, 2 y 5 cartas.

### F4.4 Controles del turno y fin de partida
- **Agente:** `flutter-expert` · **Revisión:** `code-reviewer`
- **Skills:** `flutter-add-widget-test`
- **Archivos:** `lib/features/team/team_game_screen.dart`, `game_over_screen.dart`
- **Detalle:** botón **Hacer Skip** (deshabilitado si `skipUsed`, muestra la penalización) → `team:use_skip`. En `BONUS_DECISION`: "Adivinar Álbum" / "Pasar" → `team:bonus_decision`. Pantalla `GAME_OVER` con podio por puntaje. Equipos no activos ven de quién es el turno y el contador.
- **Hecho cuando:** widget tests verifican qué botones aparecen en cada estado y para equipo activo vs inactivo.

**Gate Fase 4:** estándar + `pr-test-analyzer` + `code-simplifier`.

---

## Fase 5 — E2E y build (parte frontend)

### F5.1 Integración de punta a punta
- **Agente:** `test-automator` · Seguimiento: `debugger`
- **Skills:** `flutter-add-integration-test`
- **Detalle:** contra backend local: el test maneja un host en la app y simula 2 equipos con un script `socket.io-client` del backend (o 3 instancias de la app). Cubre partida completa, recarga de página de un equipo a mitad de turno y reconexión del host.

### F5.2 Build de producción
- **Agente:** `flutter-expert` → `docker-expert` (integración con B5.1)
- **Detalle:** `flutter build web --release --dart-define=API_URL=<url-prod>`; el resultado se copia a la imagen del backend.

### F5.3 Auditoría final
- **Agentes/skills:** `/ponytail-audit` sobre `frontend/`, `dart-run-static-analysis`, `security-auditor`.

---

## Verificación del frontend

```bash
cd frontend
flutter pub get
flutter analyze
flutter test
flutter run -d chrome --dart-define=API_URL=http://localhost:3001
# Abrir /host/<code> en una pestaña y /join/<code> en dos ventanas de incógnito
```

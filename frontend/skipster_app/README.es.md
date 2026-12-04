# Skipster · App de Flutter

[English](README.md) · **Español**

El cliente de **Skipster**, un juego multijugador de trivia musical en tiempo real. Un solo código corre en web (Flutter Web), Android e iOS. Solo dibuja el estado que manda el servidor y envía las intenciones de los jugadores; todas las reglas, timers y puntajes viven en el backend (ver el [README principal](../../README.es.md)).

<p align="center"><img src="../../docs/readme/skipster.gif" width="300" alt="Skipster: inicio animado, rayo neón al colocar en la línea del tiempo y confeti"></p>

---

## Qué hace la app

| Pantalla | Ruta | Quién | Qué pasa ahí |
| :-- | :-- | :-- | :-- |
| Inicio | `/` | Todos | Crear partida (se vuelve Host) o unirse con el código de sala (`SKP-1234`, `skp-1234` o solo `1234`). Lista las partidas guardadas en el dispositivo para volver a ellas y quita las que el servidor ya borró (canceladas por el Host o 15 min sin actividad). |
| Unirse | `/join/:roomCode` | Equipo | Elegir nombre (precargado con `Equipo N`) y entrar a la sala. Es el enlace que comparte el Host. |
| Lobby del Host | `/host/:roomCode` | Host | Código y enlace de invitación, equipos y su estado, expulsar equipos, cancelar la sala y editar las reglas en secciones plegables: modo de juego (Clásico / Trivia), modo de mazo, condición de victoria, objetivos, segundos por turno, recorrido guiado y "pasar el host". |
| Lobby del equipo | `/play/:roomCode` | Equipo | Agregar jugadores y sus playlists públicas de Spotify (o elegir un jugador ya registrado con todas sus playlists) y marcar el equipo como listo. |
| Consola del Host | `/host/:roomCode` | Host | Al empezar: reproduce la canción con el embed oficial de Spotify, ve la ficha completa, corre el timer y califica respuestas (Sí / Parcial / No), bono y robos. |
| Partida del equipo | `/play/:roomCode` | Equipo | Su línea del tiempo (elige el hueco con las flechas Antes/Después), skip con ficha, robo en la ventana de 5 s, el botón rojo **¡RESPONDER!** en Trivia y el podio final. Nunca recibe la canción en juego. |

Las rutas tienen guardas: normalizan el código y redirigen según la sesión guardada en el dispositivo (un equipo que ya se unió va directo a `/play`).

### Estilo y animaciones

- Modo oscuro nativo con identidad neón (magenta, cian y amarillo) y tipografías Montserrat + Inter empaquetadas, así que funciona sin conexión.
- Animaciones: squash & stretch en los botones, transiciones elásticas entre páginas, tocadiscos girando y fondo ambiental en el inicio, **rayo neón** al colocar una carta, contador que sube los puntos, confeti al acertar y sacudida al fallar.
- Todas se detienen si el sistema pide reducir movimiento (`MediaQuery.disableAnimations`).
- Recorrido guiado en la primera ronda: pasos con una flecha que apunta al control; el timer del turno espera a que el Host lo lea.

| Lobby del Host | Rayo al colocar | Resumen del turno |
| :--: | :--: | :--: |
| <img src="../../play_store/captura_1_lobby_host.png" width="220"> | <img src="../../docs/readme/rayo_flecha.png" width="220"> | <img src="../../play_store/captura_6_resumen.png" width="220"> |

---

## Estructura del proyecto

```text
frontend/skipster_app/
├── lib/
│   ├── main.dart                    # Carga SharedPreferences y arranca el ProviderScope
│   ├── app.dart                     # MaterialApp.router con el tema y el grano global
│   ├── core/
│   │   ├── config.dart              # API_URL / PUBLIC_URL por --dart-define (sin secretos)
│   │   ├── router.dart              # go_router: 4 rutas, guardas por sesión y transición elástica
│   │   ├── api_client.dart          # REST (dio): salas, importar playlists, buscar jugadores
│   │   ├── socket_service.dart      # Socket.IO: unirse/reunirse con backoff, acks, avisos del servidor
│   │   ├── socket_transport.dart    # Costura mínima sobre socket_io_client (falsa en tests)
│   │   ├── session_store.dart       # Sesión guardada por (rol, sala) para reconectar tras recargar
│   │   ├── providers.dart           # Providers de Riverpod (API, sesiones, socket por sala, estado)
│   │   ├── app_exception.dart       # Error esperado con mensaje legible
│   │   ├── brand.dart / theme.dart  # Tokens de marca y tema Material 3 oscuro
│   ├── models/                      # Estado del servidor con fromJson a mano (sin build_runner)
│   │   ├── room_state.dart          # HostState / TeamState: tipos distintos a propósito
│   │   ├── room_settings.dart       # Ajustes de sala; los que falten toman su default
│   │   ├── match_status.dart        # Enum exhaustivo: un estado desconocido es error
│   │   ├── turn_state.dart, team_info.dart, cards.dart, api_models.dart
│   │   └── models.dart              # Barrel de exportación
│   ├── features/
│   │   ├── home/home_screen.dart
│   │   ├── lobby/                   # join_screen, host_lobby_screen, team_lobby_screen, settings_editor
│   │   ├── host/host_game_screen.dart   # Consola del Host: un cuerpo por MatchStatus
│   │   └── team/                    # team_game_screen, timeline_view, game_over_screen (podio)
│   └── shared/
│       ├── snack.dart               # Ejecuta una acción y muestra errores como SnackBar
│       └── widgets/
│           ├── room_scaffold.dart   # Marco común de sala: reconexión, avisos del servidor, salir de la sala
│           ├── motion.dart          # Squash & stretch, SlamIn, LightningFlash, ConfettiBurst, reduceMotion()
│           ├── fx_ambient.dart, fx_turntable.dart, fx_waveform.dart, vinyl_disc.dart, waveform_bars.dart
│           ├── game_header.dart     # Marcador neón con avance hacia la meta
│           ├── game_turn_result.dart, turn_result.dart, track_details.dart
│           ├── guide_overlay.dart   # Pasos del recorrido guiado
│           ├── countdown.dart       # Cuenta regresiva corregida por el desfase de reloj del servidor
│           ├── neon_button.dart, neon_plate.dart, async_button.dart, skip_coins.dart, …
│           └── spotify_embed/       # Import condicional: <iframe> en web, WebView en Android/iOS
├── test/                            # Tests de widgets y unitarios (transporte de socket falso, fixtures)
├── assets/
│   ├── fonts/                       # Montserrat e Inter (OFL)
│   └── images/                      # Logo, ícono y ficha de skip
├── web/                             # index.html, manifest, íconos y privacy.html (Play Store)
├── android/  ios/                   # Proyectos nativos; el release de Android se firma con android/key.properties
├── analysis_options.yaml            # flutter_lints + strict-casts, strict-inference, strict-raw-types
└── pubspec.yaml
```

### Decisiones clave

- **El servidor manda.** La app solo dibuja `room:state_host` / `room:state_team` y envía intenciones con ack. El tipo de estado del equipo no tiene campos del Host, así que su interfaz no puede pedirlos.
- **Reconexión.** `roomCode` + token se guardan en `shared_preferences` (`localStorage` en web). Recargar la página o bloquear el celular vuelve a unir a la sala solo; una sesión reemplazada desde otro dispositivo se detiene en vez de entrar en bucle.
- **Parseo estricto.** Los modelos rechazan tipos incorrectos y estados desconocidos con `FormatException` en lugar de caer en silencio a un valor por defecto.
- **Sin secretos.** El cliente solo conoce la URL pública del backend. `SPOTIFY_WORKER_SECRET` nunca aparece aquí.

---

## Cómo correrla

Requisitos: Flutter con Dart ≥ 3.14 y el backend corriendo (ver el [README principal](../../README.es.md#puesta-en-marcha)).

```bash
flutter pub get
flutter run -d chrome --web-port 8080          # backend en http://localhost:3001
```

| Define | Por defecto | Uso |
| :-- | :-- | :-- |
| `API_URL` | Web release: el mismo origen (el backend sirve la SPA). Si no, `http://localhost:3001` | URL del backend |
| `PUBLIC_URL` | Origen actual en web; `API_URL` en móvil | Origen del enlace de invitación |

### Builds de release

```bash
flutter build web --release --no-web-resources-cdn
flutter build apk --release \
  --dart-define=API_URL=https://skipster.eviniegra.qzz.io \
  --dart-define=PUBLIC_URL=https://skipster.eviniegra.qzz.io
flutter build appbundle --release   # mismos defines; firmado con android/key.properties
```

Los pasos para Play Store están en `.claude/docs/publicar_play_store.md`.

### Pruebas

```bash
flutter analyze && flutter test
```

Cubren modelos, cliente HTTP, servicio de socket (con un transporte falso en memoria), lobbies, pantallas de juego, línea del tiempo, cuenta regresiva y animaciones. El E2E con 3 navegadores contra el build web está en `backend/test/e2e-browser/`.

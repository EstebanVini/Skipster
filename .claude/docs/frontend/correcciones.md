# Skipster — Registro de correcciones del frontend

Bitácora de bugs encontrados al probar contra el backend real (Docker local) y por las revisiones del gate. Cada entrada: síntoma → causa → arreglo.

## Pruebas en Android (emulador `skipster_pixel`, API 35)
Ejecución: `flutter run -d emulator-5554 --dart-define=API_URL=http://10.0.2.2:3001`. El emulador llega al backend del host por `10.0.2.2`.

| # | Síntoma | Causa | Arreglo |
| :- | :- | :- | :- |
| A1 | La app no podía llamar al backend en HTTP | Android bloquea tráfico en claro y faltaba `INTERNET` en el manifest `main` | `INTERNET` en `main`; `usesCleartextTraffic` solo en el manifest `debug` |
| A2 | Sala creada por REST pero "Conectando con la sala…" para siempre | El handshake por long-polling de `socket_io_client` agotaba el tiempo en Android (`connect_error: timeout`) | `setTransports(['websocket'])` en `socket_transport.dart` |
| A3 | Fallos de transporte sin rastro | `connect_error`/`error` no se registraban | `debugPrint` en `IoTransport` |

## Revisión de código Fase 3 (`code-reviewer`)
1. **Crítico:** tras `KICKED`/`INVALID_TOKEN` no se podía volver a unir sin recargar → se invalida `socketServiceProvider` al terminar la sesión.
2. `joinNewTeam` sin conexión dejaba el emit en buffer y creaba equipos huérfanos → no se emite sin transporte conectado (`isConnected`).
3. Un import lento revivía jugadores/playlists borrados → la lista se reconstruye al enviar desde el último estado.
4. Avisos `const` repetidos no se mostraban → instancias no `const`.
5. `SESSION_REPLACED` dejaba "Conectando…" → estado fijo con "Retomar aquí" / "Salir".
6. `INVALID_INPUT` reintentaba sin fin → fatal; token validado como UUID; backoff con tope.
7. `_join` solo atrapaba dos excepciones → captura final con log y reintento.
8. Resumen de playlist fallido quedaba en caché → `autoDispose` y botón "Reintentar".

## Fase 4 (pruebas con host en navegador y bots de equipo)
- El timeline marcaba "Elegido: Entre 2026 y 2026" en el bono → el hueco solo se marca en guessing/grading.
- Marcador "Elegido" cortado en layout horizontal; botones outlined más bajos que los filled.

## Auditoría de seguridad (`security-auditor`, sin críticos/altos)
- WebView del embed sin restricción de navegación → `NavigationDelegate` limitado a `*.spotify.com`.
- `allowBackup` activo con tokens en SharedPreferences → `android:allowBackup="false"`.

## Pendientes conocidos (no bloqueantes)
- `sandbox`/`referrerPolicy` en el iframe web; CSP en el hosting; firma de release con keystore real.
- `TeamState` debería descartar `track` fuera de `TURN_SUMMARY`/`GAME_OVER` (defensa en profundidad).

## Entorno
- Docker Desktop se cuelga con poca RAM (emulador + Gradle + contenedores). Si `docker ps` no responde: `./gradlew --stop`, `systemctl --user restart docker-desktop` y `docker compose up -d`.

## Fase 5 frontend: marca, animaciones y E2E (3 navegadores)
E2E: host + 2 equipos en 3 contextos de Chrome (Playwright, headless) contra el backend real con las 2 playlists de prueba; partida completa con skip, colocación errónea, Parcial, bono aprobado/rechazado y podio. Sin errores de consola.

| # | Síntoma | Causa | Arreglo |
| :- | :- | :- | :- |
| F1 | Loader eterno en producción | CSP bloqueaba el `<script>` inline de `index.html` | Movido a `web/loader.js` |
| F2 | La app no cargaba con CSP | CanvasKit se descargaba de gstatic | Build con `--no-web-resources-cdn` (ya en el Dockerfile) |
| F3 | Portadas bloqueadas | `connect-src` sin CDNs de Deezer/iTunes | Añadidos `*.dzcdn.net` y `*.mzstatic.com` |
| F4 | Rutas SPA con 404 y archivos inexistentes con 200 | Fallback SPA heredaba 404 / respondía a todo | `200` explícito y solo rutas sin extensión |
| F5 | Todas las cartas hacían "stamp" al cambiar de turno | `TimelineView` sin `key` | `ValueKey(teamId)` |
| F6 | URL del Worker como default en compose | Valor versionado | Ahora `SPOTIFY_WORKER_URL` es obligatorio en `.env` |

Pendiente: `GrainOverlay` sobre el iframe de Spotify (probar fps y clic en play con audio real); HSTS/Permissions-Policy en el proxy; fijar Flutter del Dockerfile por commit.

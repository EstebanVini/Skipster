# Cambios 10 — Botón tras el preview, skip cierra el modal, playlists en partida y skip solo con fichas

Origen: `.claude/docs/cambios10.md` (4 cambios). Directivas: `ponytail`.
Gate (CLAUDE.md): tests → `code-reviewer` + `silent-failure-hunter` → `/ponytail-review` → `security-auditor` (evento de socket nuevo, WebView) → `/ponytail-debt`. E2E con 3 navegadores (escenario **G**).

## Plan aplicado

| # | Cambio | Dónde |
| :-- | :-- | :-- |
| 1 | «Iniciar cuenta regresiva» (antes «Cerrar y empezar») solo aparece al terminar la canción | `SpotifyEmbedPlayer.onEnded` + `_EmbedDialog` (`host_game_screen.dart`) |
| 2 | Si el equipo usa Skip con el modal abierto, el modal se cierra y vuelve «Reproducir canción» | `autoClose` cuando cambia el `spotifyId`; `host:embed_closed` solo si el host tocó el botón |
| 3 | El host agrega/quita playlists en plena partida y la cola se rehace | evento `host:update_team` → acción `UPDATE_PLAYLISTS`; diálogo «Playlists» en la consola del host |
| 4 | Skip solo con fichas (ya no se paga con puntos) | `USE_SKIP` → `NO_SKIPS`; botón deshabilitado; fuera el ajuste «Penalización por Skip» |

## 1. Botón al terminar el preview

- El embed de Spotify manda `postMessage` a su página padre: `{type: "playback_update", payload: {position, duration, …}}`. `isPlaybackEnd()` (`spotify_embed_url.dart`) da por terminada la canción cuando `position >= duration − 500 ms` (preview de 30 s o canción completa si hay sesión de Spotify).
- **Web:** listener `message` en `spotify_embed_web.dart`, filtrado por origen `https://open.spotify.com` y por `e.source === iframe.contentWindow`.
- **Móvil:** en la WebView el embed era la página principal y no tenía a quién avisar. Ahora se carga una página contenedora (`loadHtmlString`) con el iframe; un script reenvía los mensajes al `JavaScriptChannel` `Skipster`. La página principal solo puede ser la contenedora o `about:blank`; el iframe solo `https://*.spotify.com`.
- **Respaldo (`ponytail:`):** si el embed nunca avisa (sin red, cambio de Spotify), el botón sale a los 60 s con el texto «No detectamos el final…» (y un `debugPrint`). Si el host tarda más de 30 s en darle play, el botón puede aparecer antes del final.
- El botón y el cierre automático pasan por un solo `_close()`: si coinciden en el mismo frame no se hace doble `pop`.
- `isPlaybackEnd` acepta el mensaje como mapa o como JSON en texto.
- Con un id no reproducible no hay final que esperar: el botón sale de inmediato.

## 2. Skip con el modal abierto

`_EmbedDialog` se cierra solo cuando cambia la canción del turno (además del buzz de Trivia). `showDialog<bool>`: solo el botón devuelve `true`, y solo entonces se envía `host:embed_closed`; el cierre automático no arranca el timer. El host vuelve a ver «Reproducir canción» con la canción nueva.

## 3. Playlists en plena partida

- **Backend:** `host:update_team { roomCode, teamId, players }` (solo host, fuera de LOBBY/GAME_OVER). `socket.ts` rearma el mazo con `buildDeck(teams)` (barajado + espaciado) usando los jugadores nuevos; el motor (`UPDATE_PLAYLISTS`) cambia los jugadores del equipo y reemplaza `deck.remaining` **sin** las canciones ya jugadas (`usedTrackIds`: la del turno, las anteriores y las cartas iniciales). La canción en curso no cambia.
- Las ya jugadas se excluyen **dentro** de `getPlayableTracks(ids, played)` junto con sus otras versiones (single/remaster) y antes del tope `MAX_DECK`; el motor vuelve a filtrar por `usedTrackIds`.
- `NOT_ENOUGH_TRACKS` si la cola quedaría vacía o, con OWN/INVERTED, si algún equipo se queda sin canciones propias (igual que `START`).
- Tope propio `ratelimit:rebuild:<sala>` (10/min) y chequeo de estado/equipo **antes** de leer playlists (cuesta y bloquea la cola de la sala).
- `buildDeck` ahora recibe los equipos (no el `Match`). La conversión de jugadores se comparte con `lobby:update_team` (`playersOf`), igual que el esquema Zod `players`.
- **Flutter:** el editor de jugadores del lobby se extrajo a `TeamPlayersEditor` (`team_lobby_screen.dart`) y lo usan el lobby del equipo y el diálogo «Playlists» del host (botón al pie de la consola). El diálogo sigue el estado vivo, muestra «Canciones en la cola: N» y tiene su propio `ScaffoldMessenger` (los errores se ven sobre el diálogo).

## 4. Skip solo con fichas

`USE_SKIP` sin fichas → `NO_SKIPS` (antes cobraba `pointsSkipPenalty`). El botón muestra «Skip (sin fichas)» deshabilitado. Se quitó «Penalización por Skip» del editor de ajustes; `pointsSkipPenalty` sigue en el esquema y en el modelo porque la APK 1.0.3 lo lee al parsear los ajustes.

## Verificación

| Prueba | Resultado |
| :-- | :-- |
| `typecheck` / `flutter analyze` | limpios |
| Backend | 77 unitarios + 18 integración (incl. `getPlayableTracks` con jugadas: no vuelve otra versión). Nuevos/cambiados: skip sin fichas (`NO_SKIPS`, sin cobrar), `UPDATE_PLAYLISTS` (quita usadas, no en LOBBY, no vacío, OWN sin canciones propias), integración `host:update_team` (FORBIDDEN para equipos, cola igual si otro equipo aporta la playlist, `NOT_ENOUGH_TRACKS`, restaurar). |
| Flutter | 143 tests (`spotify_embed_test.dart`: `isPlaybackEnd` con mapa/JSON/inválido). Nuevos: botón oculto hasta `onEnded`; respaldo a los 60 s; skip con el modal abierto lo cierra sin `embed_closed`; Skip deshabilitado sin fichas y activo con ficha; diálogo «Playlists» emite `host:update_team`. |
| E2E 3 navegadores — **G** (nuevo) 14/14 | Partida completa a 3 cartas y 150 pts con el jugador registrado **skipss43** en ambos equipos (buscador). G1: botón oculto al abrir y aparece al terminar el preview (preview de 29,7 s → botón a los 31,6 s, no por el respaldo). G2: skip con ficha y el modal abierto → se cierra, vuelve «Reproducir canción», canción nueva, ficha 1→0. G3: el host quita la playlist chica de un equipo (cola 105→105), de ambos (→95) y la vuelve a agregar por link (→105). G4: sin fichas, «Skip (sin fichas)» deshabilitado. G5: termina con ganador en 5 turnos. |
| Consola | Corrida final sin errores. En corridas previas apareció a veces un 404 de `assets/fonts/fallback/Roboto-Regular.ttf` (lo pide el engine de Flutter 3.50 con `--no-web-resources-cdn`); no viene de estos cambios. |
| Revisión | `security-auditor`: aplicado tope de rearmado + chequeo de equipo antes de `buildDeck`, filtro de navegación estricto (página principal solo contenedora; iframe solo https `*.spotify.com`), cortar audio en web con id no reproducible. `code-reviewer`: aplicado chequeo por equipo con OWN/INVERTED. `silent-failure-hunter`: aplicado excluir jugadas (y sus versiones) antes del tope, texto/log del respaldo, JSON en texto, doble `pop`, errores visibles en el diálogo de playlists; descartado avisar de playlists sin canciones (lo muestra el contador de la cola). `/ponytail-review`: sin recortes. |

**Arnés (`three-browsers.mjs`):** `startCountdown()` reproduce el preview con un clic real del mouse sobre el play del iframe. La capa de semántica, que solo activa el arnés, tapa el iframe, así que se le quita `pointer-events` durante el clic. Los escenarios B, C y E usan ahora `startCountdown`: cada turno tarda ~30 s más. En G, al colocar se consideran también años iguales al de la canción.

## Aceptado (`ponytail`)

- Respaldo fijo de 60 s para el botón del modal (ver §1).
- Una canción jugada cuya playlist ya se quitó no sirve para excluir otras versiones de ella que traiga una playlist nueva (solo se compara contra filas de las playlists actuales).

## APK / AAB

- Versión **1.0.4 (código 5)**, firmada con la llave de subida (`android/key.properties`).
- Servidor: hay que redesplegar el backend (evento nuevo y regla de skip). Una APK 1.0.3 sigue funcionando contra el backend nuevo: el skip sin fichas responde `NO_SKIPS` y se muestra como aviso.

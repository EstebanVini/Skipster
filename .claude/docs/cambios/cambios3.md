# Cambios 3 — Plan y registro

Origen: `.claude/docs/cambios3.md` (13 cambios). Directivas: `ponytail` (lo más simple que funcione; atajos marcados con `// ponytail:`).
Orquestación (CLAUDE.md): construyen `typescript-pro` (backend, 2 agentes en paralelo) y `flutter-expert` (frontend, 2 rondas); revisan `code-reviewer` + `silent-failure-hunter`, `security-auditor` (búsqueda pública de jugadores, evento `team:buzz`), `/ponytail-review`; prueba E2E con 3 navegadores.

## Decisiones de diseño (ambigüedades del pedido)

| # | Tema | Decisión |
| :-- | :-- | :-- |
| 1 | Modos de mazo | Ajuste `deckMode`: `MIXED` (default, todas las playlists al azar = comportamiento actual), `OWN` (el equipo activo solo recibe canciones de sus propias playlists), `INVERTED` (solo canciones de playlists de *otros* equipos; una canción cuyo dueño incluye al equipo activo se excluye). Cada canción del mazo lleva `ownerTeamIds`. Si al equipo activo no le quedan canciones válidas → fin de partida por puntaje. En `TRIVIA` el mazo siempre es `MIXED`. |
| 1 | Modo Trivia | Ajuste `gameMode`: `CLASSIC` (default) o `TRIVIA`. En Trivia no hay turno asignado: `activeTeamIndex = -1` hasta que alguien pulsa el botón rojo (`team:buzz`), durante `TURN_AUDIO_PLAYBACK` o `TRIVIA_BUZZ` (audio ya cerrado). El primero (cola de la sala) toma el turno: arranca su temporizador (`TURN_GUESSING_TIMER`, interrumpe el audio) y sigue igual que Clásico (host califica → colocación → bono). Si falla (NO, timer vencido o colocación incorrecta) pierde `pointsTriviaFail` (−25) y se abre el robo a los demás. Si nadie pulsa, el host usa "Siguiente turno" (`host:next_turn` válido en `TRIVIA_BUZZ`). El Skip en Trivia solo lo usa quien ya tiene el turno y conserva el turno. Tras cada ronda `activeTeamIndex` vuelve a −1. |
| 2 | Objetivos | `targetPoints` (default 1000, 50..100000) y `targetTimelineLength` (cartas, ya existe). `winCondition`: `BOTH` (default, hay que cumplir ambos), `POINTS`, `CARDS`. Se evalúa en `NEXT_TURN`: gana el que cumple; si varios, el de más puntos (empate = varios ids). Todos los ajustes se editan **en el lobby** (`host:update_settings` con cualquier ajuste); la pantalla de inicio solo tiene "CREAR PARTIDA" con valores por defecto. |
| 3 | Nombre de equipo | `room:join_team` sin `teamName` → el servidor asigna `Equipo N` (N = nº de equipos + 1, sube si está tomado). `GET /api/rooms/:code` devuelve `nextTeamName`; el formulario de unión lo precarga y es editable. |
| 4 | Playlists inválidas | La UI no muestra "N canciones válidas/inválidas". El backend reintenta en segundo plano las canciones sin metadatos (barrido cada 60 s, lotes pequeños, máx. 5 intentos por canción, respeta las cuotas de proveedores). |
| 5 | Jugadores registrados | Tablas `players` (nombre único exacto) y `player_playlists`. Se registran: (a) al importar una playlist con `owner` (se upserta el jugador y se asocia la playlist, conservando las anteriores); (b) al guardar `lobby:update_team` con jugadores (nombre + playlists). `GET /api/players?q=` (mín. 2 caracteres, máx. 10 resultados, con rate limit) busca por nombre; el equipo elige uno y se une con **todas** sus playlists. |
| 6–7 | Home | Se quita el texto "Ordena las canciones en tu línea del tiempo"; el botón CREAR PARTIDA conserva el diseño sin animación de rebote/pulso. |
| 8 | Robo con colocación | `host:grade_steal` aprobado → `STEAL_PLACEMENT`: el ladrón elige su hueco (`team:select_slot`). Correcto: la carta entra en su línea y gana `pointsStealWin`. Incorrecto: pierde la carta y gana `pointsStealFail` (negativo). Rechazado por el host: `pointsStealFail`. Salida de emergencia: `host:next_turn` en `STEAL_PLACEMENT` si el ladrón está desconectado. |
| 9–10 | Skip | `pointsSkipPenalty` default −75. `team.skips` (fichas): se gana 1 al calificar **Sí** (título y artista) o con robo aprobado. `team:use_skip` consume una ficha (sin penalización); sin fichas paga `pointsSkipPenalty`. |
| 11 | Costo del robo | `pointsStealCost` (0..1000, default 25) se descuenta al robar; si `score < pointsStealCost` → `CANNOT_AFFORD`. Robo rechazado además aplica `pointsStealFail`. |
| 12 | Ventana de robo | Al abrirse `STEAL_WINDOW` se fija `timerEndsAt = now + 5 s` (constante `STEAL_WINDOW_MS`, `// ponytail`). Al vencer, el servidor pasa solo al siguiente turno (`STEAL_EXPIRED`). El botón del host "Nadie roba" sigue valiendo. |
| 13 | Años repetidos | Un hueco entre dos tarjetas del mismo año equivale a todo el tramo de ese año: es válido si lo es el hueco antes del tramo o después. La carta se inserta **ordenada** (después de las del mismo año si es posterior), no en el índice tocado. Aplica a colocación y robo. |

## Contrato (cambios sobre `contract.ts`)

- `Status`: añade `TRIVIA_BUZZ`, `STEAL_PLACEMENT`.
- Ajustes nuevos: `gameMode`, `deckMode`, `winCondition`, `targetPoints`, `pointsStealCost` (25), `pointsTriviaFail` (−25); `pointsSkipPenalty` default −75.
- `Team.skips: number` (público). `Turn.stealSlotIndex: number|null`, `Turn.stealTimelineCorrect: boolean|null`; `activeTeamIndex` puede ser −1 (sanitize: `activeTeamId: null`).
- Eventos: `team:buzz { roomCode }`; `host:update_settings { roomCode, settings: <parcial de ajustes> }` (solo LOBBY, valida el resultado con `settingsSchema`, `INVALID_INPUT` si no cumple); `team:select_slot` también vale en `STEAL_PLACEMENT` (solo el ladrón); `room:join_team.teamName` opcional.
- HTTP: `GET /api/rooms/:code` añade `nextTeamName`; `GET /api/players?q=` → `[{ id, name, playlists: [{ id, name, trackCount }] }]`.
- Timers del servidor: `TURN_GUESSING_TIMER` → `TIMER_EXPIRED`; `STEAL_WINDOW` → `STEAL_EXPIRED` (siguiente turno). `recover()` re-arma ambos.
- Anti-cheat: en `STEAL_PLACEMENT` los equipos no ven la canción; `ownerTeamIds` nunca sale del servidor.

## Tareas

| # | Ronda | Tarea | Agente | Archivos |
| :-- | :-- | :-- | :-- | :-- |
| B3a | 1 | Contrato + motor + sockets + sanitize + tests (cambios 1, 2, 3, 8–13) | `typescript-pro` | `backend/src/modules/game/*`, `backend/src/modules/rooms/*`, `backend/test/*` |
| B3b | 1 | Reintento en segundo plano, registro/búsqueda de jugadores, migración Prisma (cambios 4 y 5) | `typescript-pro` | `backend/prisma/*`, `backend/src/modules/music/*`, `backend/src/modules/players/*`, `backend/src/server.ts`/`app.ts` |
| M3 | 1 | Modelos, socket, API client (ajustes nuevos, estados, `buzz()`, `updateSettings`, `searchPlayers`, `nextTeamName`) | `flutter-expert` | `lib/models`, `lib/core`, `test/fixtures.dart`, `models_test`, `socket_service_test` |
| L3 | 2 | Home (sin ajustes, sin texto, botón sin rebote), lobby del host con todos los ajustes, lobby del equipo (sin inválidas, búsqueda de jugadores), unión con nombre precargado | `flutter-expert` | `lib/features/home`, `lib/features/lobby`, `lib/shared/widgets/*` (solo lo necesario) |
| G3 | 2 | Partida: botón rojo de Trivia, ventana de robo con cuenta atrás de 5 s y costo, colocación del robo, fichas de skip, resumen | `flutter-expert` | `lib/features/team`, `lib/features/host`, `lib/shared/widgets/game_*` |
| T3 | 3 | E2E con 3 navegadores | — | `backend/test/e2e-browser/three-browsers.mjs` |
| G | 3 | Gate: `code-reviewer` + `silent-failure-hunter`, `security-auditor`, `/ponytail-review` | — | diff |

## Registro de ejecución
| Tarea | Resultado |
| :-- | :-- |
| B3a | Contrato, motor, sockets y sanitize: modos de mazo (`ownerTeamIds` solo en el servidor), Trivia (`team:buzz`, `TRIVIA_BUZZ`), objetivos (`targetPoints`, `winCondition`), `host:update_settings` con parcial, robo con costo + `STEAL_PLACEMENT`, ventana de robo de 5 s (`STEAL_EXPIRED`), fichas de skip, años repetidos con inserción ordenada, nombre `Equipo N` + `nextTeamName`. |
| B3b | Barrido en segundo plano (60 s, lotes de 10, máx. 5 intentos, columna `enrichment_attempts`), tablas `players`/`player_playlists`, `GET /api/players?q=`, registro del `owner` al importar. |
| M3 / L3 / G3 | Modelos y socket; Home sin ajustes ni texto y botón sin animación; lobby del host con editor completo de ajustes; lobby del equipo sin conteo de inválidas y con buscador de jugadores; botón rojo de Trivia, cuenta atrás del robo, colocación del ladrón, fichas de skip. |
| Integración | `typecheck` limpio; 63 tests unitarios y 15 de integración; `flutter analyze` limpio y 125 tests de Flutter; `flutter build web --release --no-web-resources-cdn` compila. |
| T3 (E2E, 3 navegadores) | `backend/test/e2e-browser/three-browsers.mjs` (`node three-browsers.mjs [A|B|C]`). **A**: Home sin texto ni ajustes; lobby con ajustes (Solo puntos/Solo cartas ocultan el objetivo que no aplica, Trivia); equipos con "Equipo N" precargado y editable; sin "válidas/inválidas"; buscador de jugador registrado agrega todas sus playlists; cancelar sala. **B (Clásico)**: 37 verificaciones: cuenta atrás de 5 s del robo, expira sola, robo sin puntos deshabilitado, robo cobra 25, robo aprobado → colocación del ladrón (flechas izq./der.), rechazado −50, skip con ficha tras "Sí", iframe destruido, fin de partida. **C (Trivia)**: 23 verificaciones: botón ¡RESPONDER!, el primero toma el turno, el modal del host se cierra solo, robo y fin de partida. Cero errores de consola. |

**C ampliado (28 verificaciones)**: además de lo anterior, pulsar *después* de cerrar el audio (`TRIVIA_BUZZ`), ronda donde nadie responde (el host pasa y la ronda nueva queda sin turno asignado), quien falla pierde 25 puntos (0 → −25) y el skip en Trivia conserva el turno de quien lo usa (con ficha, gratis).

Notas de la prueba: la ventana de robo dura 5 s, así que el script hace pocas lecturas dentro de ella (con muchas lecturas expiraba antes de pulsar). La tarjeta de jugador se detecta como `group` "N canciones" (no es texto); `importPlaylist` reintenta porque en Flutter web `fill` sin foco previo a veces no llega al campo. Headless: no se oye audio real. Android no repitió el E2E (solo se recompila la APK).

## Gate de revisión (code-reviewer, silent-failure-hunter, security-auditor)
Sin críticos. Corregido:
- Robo tardío aceptado tras vencer la ventana (`STEAL` compara con `timerEndsAt`) + test.
- `CANNOT_AFFORD` bloqueaba el robo gratis (costo 0) con puntaje negativo (servidor y cliente) + test.
- `START` en OWN/INVERTED podía terminar en `GAME_OVER` en el turno 1 por las cartas iniciales: ahora falla con `NOT_ENOUGH_TRACKS`.
- Barrido: una canción "veneno" bloqueaba la cola; ahora el fallo cuenta como intento.
- Unión: con el nombre sugerido sin editar se manda `null` (el servidor asigna `Equipo N`), evita `NAME_TAKEN` cuando varios equipos entran a la vez.
- Jugador registrado con más de 10 playlists: el cliente envía máx. 10.
- Seguridad: la búsqueda pide mín. 3 caracteres y rechaza `%`, `_`, `\`; `Cache-Control: no-store`; el registro de jugadores ya NO se hace desde `lobby:update_team` (cualquiera podía envenenar la tabla): solo desde el `owner` que devuelve el Worker al importar.

Pendiente / decisiones abiertas (no bloqueantes):
- La búsqueda de jugadores es pública (sin sala): expone nombres de usuario de Spotify; considerar exigir token de sala, índice `pg_trgm` y tope de playlists devueltas, y no registrar dueños editoriales (p. ej. "Spotify").
- El barrido comparte cuota de iTunes/Deezer con las importaciones en vivo (puede quitarles cupo).
- El editor de ajustes del lobby muestra el valor local aunque el servidor lo rechace (p. ej. rate limit por muchos toques seguidos); falta revertir/debounce.
- Cambiar ajustes no reinicia el "Listo" de los equipos.
- Partidas guardadas antes de este cambio no tienen `skips`/`stealSlotIndex`: descartar salas en juego al desplegar.
- Puntaje sin tope inferior; `HOST_STEAL_GRADING` sin timer.
- En Trivia con `host:embed_closed` tardío el servidor responde `INVALID_STATE` (inofensivo).

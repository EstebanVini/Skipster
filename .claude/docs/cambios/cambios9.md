# Cambios 9 — Nombre de equipo editable, fin inmediato, Trivia 500, cancelar partida, mazo espaciado y 1.ª carta automática

Origen: `.claude/docs/cambios9.md` (6 cambios). Directivas: `ponytail`.
Gate (CLAUDE.md): tests → `code-reviewer` + `silent-failure-hunter` → `/ponytail-review` → `security-auditor` (evento de socket nuevo y entrada externa) → `/ponytail-debt` (sin comentarios `ponytail:` nuevos). E2E con 3 navegadores.

## Plan aplicado

| # | Cambio | Dónde |
| :-- | :-- | :-- |
| 1 | Nombre del equipo editable en el lobby | evento nuevo `lobby:rename_team` + campo en el lobby del equipo |
| 2 | Fin automático al llegar al objetivo | `engine.apply()` revisa la victoria tras **cada** acción |
| 3 | Trivia → objetivo 500 pts | `UPDATE_SETTINGS` en el motor |
| 4 | Cancelar partida iniciada (host, con confirmación) | `host:cancel_room` en cualquier estado + botón en la consola del host |
| 5 | Mazo mezclado sin rachas ni repetidas | `spreadDeck` + deduplicación `songParts` |
| 6 | 1.ª carta sin «Colocar aquí» + guía de colocar en el 2.º turno | motor coloca sola con línea vacía; guía en la 2.ª ronda |

## 1. Renombrar el equipo

- **Backend:** `lobby:rename_team { roomCode, teamName }` → acción `RENAME_TEAM` (solo `LOBBY`; `NAME_TAKEN` si choca con otro equipo, sin distinguir mayúsculas; el propio nombre no choca). El `teamId` sale del socket: un equipo no puede renombrar a otro (`FORBIDDEN`).
- **Nombres (equipo y jugador, también al unirse):** el esquema `name` normaliza NFKC, quita caracteres de control/invisibles (U+200B, bidi…) y colapsa espacios antes de validar 1–40. Así `"Equipo 1\u200B"` no se cuela como un segundo "Equipo 1".
- **Flutter (`team_lobby_screen.dart`):** el título del lobby es un campo «Nombre del equipo» (Enter o perder el foco confirma; si falla vuelve al nombre anterior). Se reutiliza el campo del nombre de jugador (`_PlayerNameField` → `_NameField` con `label`). Un flag `_pending` evita el doble envío Enter + pérdida de foco.

## 2. La partida termina en cuanto alguien llega al objetivo

`apply()` envuelve al motor (`step()`): tras cualquier acción en juego, si `winners()` no está vacío pasa a `GAME_OVER` (y limpia `timerEndsAt`, así no queda timer de bono/robo). Aplica a `winCondition` POINTS, CARDS y BOTH; también si el que llega es un ladrón. Se quitó el chequeo duplicado de `advance()`.

## 3. Trivia = 500 puntos

En `UPDATE_SETTINGS`, si cambia `gameMode` y el parcial no trae `targetPoints`, el objetivo pasa a 500 (Trivia) o 1000 (Clásico). Se hizo en el servidor: funciona igual con APKs viejos. El host puede ajustarlo después.

## 4. Cancelar la partida ya iniciada

- `host:cancel_room` ya no exige `LOBBY`. Avisa con `ROOM_CANCELLED` a todos menos al socket que canceló (también a otras pestañas del host).
- Flutter: `CancelRoomButton` (extraído del lobby del host) se muestra al pie de la consola como «Cancelar partida»; pide confirmación («¿Cancelar la partida?» / Volver) y vuelve al inicio.

## 5. Mazo mezclado

- **a. Sin 3 seguidas de la misma playlist o persona:** `spreadDeck(deck, groupsOf)` (motor, puro) reordena el mazo barajado eligiendo la primera canción cuyo grupo (`pl:<playlist>` o `who:<equipo>:<jugador>`) no comparta con las dos anteriores. Si no queda otra (p. ej. lo que resta es de una sola playlist), se repite. `buildDeck` lo invierte porque `draw` saca del final. Tope `MAX_DECK = 1000` (acota el O(n²)) y `game:start` valida estado/equipos/listos **antes** de leer playlists.
- **b. Sin repetidas aunque sea otra versión:** `songParts(title, artist)` reemplaza `songKey`: misma canción = mismo título normalizado (sin "(…)", "[…]", " - / – / — Remaster…", "feat. …", acentos ni signos) **y al menos un artista en común** (antes solo el primer artista: fallaba con otro orden de artistas). Títulos vacíos tras normalizar no se deduplican. Gana la versión más antigua.

## 6. Primera carta automática y guía de colocar

- **Motor:** con la línea del equipo vacía, `GRADE_TURN` Sí/Parcial coloca sola en el hueco 0 (siempre correcta) y pasa directo a `BONUS_DECISION`/`TURN_SUMMARY`. Igual para un robo aprobado con la línea del ladrón vacía. Se extrajeron `place()` y `stealPlace()`, que también usa `SELECT_SLOT`.
- **Recorrido guiado:** la guía de colocar («Toca una carta… «Antes» o «Después»») sale en `TEAM_PLACEMENT` hasta la 2.ª ronda (`turnNumber <= 2 × equipos`). Con `initialCards 0`, eso es el 2.º turno de cada equipo. Igual para el host. Los demás pasos siguen solo en la 1.ª ronda.

## Verificación

| Prueba | Resultado |
| :-- | :-- |
| `typecheck` / `flutter analyze` | limpios |
| Backend | 76 unitarios + 18 integración. Nuevos: colocación automática (turno y robo), victoria a mitad de turno (colocar y robo), Trivia 500/Clásico 1000, `RENAME_TEAM`, `spreadDeck`, `songParts`, normalización de nombres; integración de renombrar + cancelar partida iniciada, fin inmediato al calificar el bono. |
| Flutter | 138 tests. Nuevos: guía de colocar en la 2.ª ronda (equipo y host) y no en la 3.ª; «Cancelar partida» con confirmación en partida; renombrar equipo emite `lobby:rename_team`. |
| E2E 3 navegadores | **E** (nuevo) 12/12: Trivia → 500, Clásico → 1000; renombrar equipo (lo ven host y otro equipo); mazo sin 3 seguidas de la misma playlist en las primeras 40; t1 y t2 la carta queda sin «Colocar aquí»; guía de colocar en el turno 3 y no en la 1.ª ronda; al llegar a 150 pts termina al colocar (sin bono). **F** (nuevo) 6/6: cancelar partida iniciada, «Volver» no cancela, host y equipos al inicio. Regresión: **B** Clásica y **C** Trivia completas sin fallos (78/78), **A** 20/21. Cero errores de consola. |
| Revisión | `code-reviewer`: sin hallazgos ≥80; aplicado separador `feat` con límites de palabra ("John Feathers"). `silent-failure-hunter`: aplicado doble envío del renombrado, comentario de `cancelRoom`, fusión en cadena y título vacío en la deduplicación. `security-auditor`: aplicado pre-chequeo de `game:start` + `MAX_DECK` + `Set` en `spreadDeck`, normalización de nombres, aviso a otras pestañas del host. `/ponytail-review`: un recorte (`teamsOf` en el mismo bucle). |

**A3 (falso negativo del arnés):** en Flutter 3.50 con Chrome headless, el valor precargado «Equipo 1» de la pantalla de unión del **primer** equipo no se lee desde la capa de semántica (`inputValue` = ""), aunque la captura lo muestra y el equipo queda como «Equipo 1». `join_screen.dart` no cambió; el equipo 2 sí pasa.

**Entorno de prueba:** Postgres/Mongo/Redis locales y un Worker de Spotify falso con las dos playlists del script (100 y 15 canciones de `skipss43`, sembradas como jugables). Uso: `CHROME=… MONGODB_URI=… node three-browsers.mjs E|F`.

## Aceptado (`ponytail`)

- Con deckMode OWN/INVERTED `draw` salta cartas ajenas y el espaciado pierde efecto. No rompe nada; la regla pedida es para el modo mezclado.
- La guía del robo (`steal-place`) sigue solo en la 1.ª ronda. Si el primer robo se coloca solo, ese paso no aparece.
- Un renombrado a medio escribir cuando el host inicia la partida se descarta: el servidor responde `INVALID_STATE` y el campo ya no existe.

## APK / AAB

- Versión **1.0.3 (código 4)**.
- APK release: `frontend/skipster_app/build/app/outputs/flutter-apk/app-release.apk` (`API_URL`/`PUBLIC_URL` = dominio público). Se compiló en la nube **sin** `android/key.properties`, así que va firmado con la llave debug. Si el teléfono tiene instalada una versión firmada con la llave de subida, hay que desinstalarla antes, o compilar en tu equipo.
- **AAB para Play Store:** necesita la llave de subida, que solo está en tu equipo. Ahí:

```bash
cd frontend/skipster_app
flutter build appbundle --release \
  --dart-define=API_URL=https://skipster.eviniegra.qzz.io \
  --dart-define=PUBLIC_URL=https://skipster.eviniegra.qzz.io
cp build/app/outputs/bundle/release/app-release.aab ../../play_store/skipster.aab
# y el APK firmado con la misma llave:
flutter build apk --release --dart-define=API_URL=https://skipster.eviniegra.qzz.io --dart-define=PUBLIC_URL=https://skipster.eviniegra.qzz.io
```

- **Servidor:** hay que redesplegar el backend (eventos y reglas nuevas). Una APK 1.0.2 sigue funcionando contra el backend nuevo, pero sin renombrar ni cancelar partidas iniciadas.

# Cambios 6 — Recorrido guiado, pasar el host, sin caché Redis y mazo sin repetidas

Origen: `.claude/docs/cambios6.md` (5 cambios). Directivas: `ponytail`.
Orquestación (CLAUDE.md): construido directamente; gate: tests → `code-reviewer` + `silent-failure-hunter` → `security-auditor` (evento de socket nuevo); prueba E2E con 3 navegadores.

## 1. Recorrido guiado (ajuste `guidedTour`, activo por defecto)

- **Lobby:** switch "Recorrido guiado" siempre visible (fuera de las secciones plegadas).
- **Primera ronda** (`turnNumber <= nº de equipos`): en cada paso la pantalla se oscurece, el control relevante queda en un hueco con marco neón (sigue siendo tocable) y una flecha que rebota apunta al texto del paso. Lo ven el host y los equipos, cada uno con sus pasos (reproducir, calificar, colocar, bono, robo con ficha, resumen, Trivia…). "Entendido" o tocar fuera lo cierra; cada paso sale una vez por sala y rol.
- **Timer pausado:** con el recorrido activo, en la primera ronda `TURN_GUESSING_TIMER` arranca con `timerEndsAt = null`. El host ve el paso de calificar y el tiempo empieza al tocar "Entendido" (nuevo evento solo-host `host:start_timer`, idempotente). Respaldo: botón visible "Iniciar tiempo (N s)" mientras siga pausado; calificar también funciona con el timer pausado.
- Widget: `shared/widgets/guide_overlay.dart` (`GuideOverlay` + `GuideStep`); los objetivos se marcan con `GlobalObjectKey`.

## 2. Pasar el host (ajuste `passHost`)

- **Lobby:** switch "Pasar el host".
- Al iniciar cada turno el host ve "Pasa el celular del host — dáselo a alguien que NO sea de <equipo en turno>" (Trivia: "a alguien que no vaya a responder"). La canción, la portada y "Reproducir canción" quedan ocultos hasta "Ya tengo el celular". Solo cambia la UI del host (el servidor no necesita saber quién lo tiene).
- Incluido en el recorrido guiado (paso que explica el modo) y en el resumen del turno.

## 3. Caché en Redis

Ya no existía en el código desde cambios 4 (playlists y canciones se leen siempre de PostgreSQL). Redis solo guarda contadores de rate limiting y cupos de iTunes/Deezer, que no son caché de datos. Se corrigió la documentación que la seguía describiendo (`README.md`, maestro §5.2, comentario de `docker-compose.yml`) y se verificó que en el servidor no quedan llaves `playlist:*` ni `track:enrich:*`.

## 4. Sin canciones repetidas por partida

El mazo ya era único por `spotifyId` y la partida registra lo que sale (`deck.usedTrackIds`). Faltaba la misma canción con **otro** `spotifyId` (single/álbum/remaster) en playlists distintas: `getPlayableTracks` ahora deduplica por `songKey(título, artista)` (sin "(…)", "[…]", " - Remastered…", acentos ni signos; primer artista) y une sus playlists (dueños para OWN/INVERTED). Gana la versión más antigua (`orderBy releaseYear asc`) para que el año de la carta sea el original.

## 5. Ajustes del lobby plegados

El código ya los dejaba plegados desde el commit `cd40fe7`; lo más probable es que se viera una versión anterior (APK viejo o despliegue previo). Quedó cubierto por test de widget y por el E2E (A2: secciones cerradas al entrar). Se recompiló el APK release.

## Verificación

| Prueba | Resultado |
| :-- | :-- |
| `typecheck` / `flutter analyze` | limpios |
| Backend | 69 unitarios + 17 integración. Nuevos: timer pausado en la 1.ª ronda y solo ahí, `START_TIMER` idempotente y solo-host (`FORBIDDEN` para equipos), `songKey`, dedupe con año más antiguo. |
| Flutter | 133 tests. Nuevos: paso del host con timer pausado → `host:start_timer`; el paso reaparece en el 2.º turno pausado + botón de respaldo; hueco tocable (Skip a través de la capa); sin pasos fuera de la 1.ª ronda; pantalla de pasar el host; switches del lobby. |
| E2E 3 navegadores | **A** 19/19 (secciones plegadas + switches), **B** Clásica con pasar el host 45/45 (timer pausado en los 2 turnos de la 1.ª ronda, "Entendido" lo arranca, sin pasos desde la ronda 2, pantalla de pasar el host en los 8 turnos), **C** Trivia 34/34. Cero errores de consola. |
| APK | `flutter build apk --release` con `API_URL`/`PUBLIC_URL` = dominio público → `frontend/skipster_app/build/app/outputs/flutter-apk/app-release.apk`. |

## Gate de revisión

Corregido:
- **code-reviewer + silent-failure-hunter (alto):** el paso de calificar usaba el mismo id en todos los turnos; desde el 2.º turno de la 1.ª ronda no reaparecía y el timer quedaba pausado sin aviso. Ahora el id es por turno, hay botón "Iniciar tiempo" de respaldo y el error de `host:start_timer` se muestra (`guarded`).
- **Ambos (medio):** la deduplicación se quedaba con un año arbitrario → gana la versión más antigua.
- JSDoc de `openSteal` desplazado.

`security-auditor`: sin hallazgos (`host:start_timer` exige rol host y sala; ajustes booleanos validados por zod; regex de `songKey` sin riesgo exponencial y con entrada de Spotify acotada).

Aceptado (`ponytail`): los pasos vistos se guardan en memoria (si se cierra la app, se repiten); en "pasar el host" quien sostiene el celular ve la canción (por eso debe ser de otro equipo); la ventana de robo (5 s) y la decisión del bono no se pausan con el recorrido.

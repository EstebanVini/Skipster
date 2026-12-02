# Cambios 1 — Plan y registro

Origen: `.claude/docs/cambios1.md` (8 cambios). Directivas: `ponytail` (lo más simple que funcione; atajos marcados con `// ponytail:`).
Orquestación (CLAUDE.md): construyen `typescript-pro`/`websocket-engineer` (backend) y `flutter-expert` (frontend); revisan `code-reviewer` + `silent-failure-hunter`; `security-auditor` (eventos de socket nuevos); `/ponytail-review`; prueba E2E con 3 navegadores (`test-automator`).

## Decisiones de diseño (ambigüedades del pedido)

| Tema | Decisión | Por qué |
| :-- | :-- | :-- |
| Carta inicial | `initialCards` por defecto **0**. La opción sigue en ajustes (0–3). | "No debe aparecer nada al inicio". |
| Primera canción | Con línea vacía el único hueco es el 0, así que la primera canción del equipo entra siempre; la calificación solo define puntos. | Regla §2.3 intacta (Sí/Parcial/No suman distinto). |
| Flujo de calificación | El host califica **durante** el temporizador (Sí/Parcial/No). Al calificar, el temporizador se detiene y pasa a `TEAM_PLACEMENT`. | Cambio 4 y 5. |
| Tiempo agotado | Sin calificación del host, al vencer se califica **NO** automáticamente y pasa a `TEAM_PLACEMENT` (el equipo aún puede colocar y gana el punto de "solo línea"). El host ya no puede calificar. | Mantiene el juego fluyendo; el equipo no pierde la colocación. |
| Colocación | Después de calificar. El equipo toca un año de su línea → flechas *Antes / Después* → `team:select_slot`. Si el año coincide con el de la carta tocada, ambos lados valen (regla §2.2). `SELECT_SLOT` ya resuelve: valida, inserta la carta, suma puntos y pasa a `BONUS_DECISION` o `TURN_SUMMARY`. | Cambio 5. |
| Estado `HOST_GRADING` | Se elimina; lo reemplaza `TEAM_PLACEMENT`. | La acción del host ya no es un estado aparte. |
| Línea del tiempo | Cada equipo ve **solo la suya** (activo o no). El host ve la del equipo activo. La línea ya persistía en el servidor; parecía reiniciarse porque se mostraba la del equipo activo. | Cambio 3 y 6. |
| Layout | `Wrap` de tarjetas compactas que fluyen en filas y se ajustan al ancho; sin separación grande. | Cambio 7. |
| Cancelar lobby | `host:cancel_room` solo en LOBBY: borra la sala y avisa a los equipos (`room:error` `ROOM_CANCELLED`). | Cambio 1. |
| Tiempo por turno en lobby | `host:update_settings { roomCode, turnTimerSeconds }` solo en LOBBY (10–300). | Cambio 1. |
| Jugador desde playlist | El nombre del jugador se precarga con `owner` de la playlist importada y es editable. | Cambio 2. |
| Audio al cerrar | El iframe se destruye con `src='about:blank'` al hacer `dispose`; en móvil el WebView carga `about:blank`. | Cambio 8. |

## Contrato (cambios sobre `contract.ts`)

- `Status`: quita `HOST_GRADING`, añade `TEAM_PLACEMENT`.
- Máquina: `TURN_AUDIO_PLAYBACK → (embed_closed) TURN_GUESSING_TIMER → (host:grade_turn | timer expira ⇒ NO) TEAM_PLACEMENT → (team:select_slot) BONUS_DECISION | TURN_SUMMARY`.
- `host:grade_turn` válido solo en `TURN_GUESSING_TIMER`; guarda `hostGrade`, detiene el timer.
- `team:select_slot` válido solo en `TEAM_PLACEMENT`; calcula `timelineCorrect`, inserta carta, puntúa.
- Nuevos: `host:update_settings { roomCode, turnTimerSeconds }`, `host:cancel_room { roomCode }`.
- `initialCards` default 0.

## Tareas

| # | Tarea | Agente | Archivos |
| :-- | :-- | :-- | :-- |
| B1 | Contrato + motor + sockets + tests (unit e integración) | `typescript-pro` / `websocket-engineer` | `backend/src/modules/game/*`, `backend/test/*` |
| F1 | Modelos, socket, lobby del host (tiempo + cancelar), lobby del equipo (jugador desde playlist), manejo de `ROOM_CANCELLED` | `flutter-expert` | `lib/models`, `lib/core`, `lib/features/lobby`, `lib/features/home/settings_editor.dart` |
| F2 | Pantallas de juego: línea propia, colocación con flechas, layout `Wrap`, host califica en el timer, parar el embed | `flutter-expert` | `lib/features/team`, `lib/features/host`, `lib/shared/widgets/spotify_embed` |
| T1 | E2E con 3 navegadores | `test-automator` | script Playwright |
| G | Gate: `code-reviewer` + `silent-failure-hunter`, `security-auditor`, `/ponytail-review` | — | diff |

## Registro de ejecución
| Tarea | Resultado |
| :-- | :-- |
| B1 | Contrato, motor y sockets hechos. `npm run typecheck` limpio; 31 tests unitarios y 9 de integración en verde. Nuevo `deleteMatch`; `host:cancel_room` desconecta también al host. |
| F1 | Modelos (`initialCards`=0), `updateTurnTimer`/`cancelRoom`, `ROOM_CANCELLED` termina la sesión, lobby del host (stepper 10–300 s, cancelar con confirmación) y del equipo (jugador desde playlist con nombre del owner editable). |
| F2 | `TimelineView` con `Wrap`, flechas Antes/Después, línea propia por equipo, host califica durante el timer (deshabilitado al vencer), iframe destruido al cerrar (`about:blank`). |
| Integración | `flutter analyze` sin issues; 93 tests de Flutter en verde; `flutter build web --release --no-web-resources-cdn` compila. |
| T1 (E2E, 3 navegadores) | `backend/test/e2e-browser/three-browsers.mjs`. Verificado: cancelar sala (host y equipo vuelven a inicio), tiempo por turno editable en lobby, jugador creado con el nombre del owner, línea vacía al inicio, la línea de cada equipo se acumula entre turnos (`[2010]` → `[2008,2010]`), el equipo inactivo ve solo su línea, el host califica durante el timer, tras vencer el timer el host ya no puede calificar y el equipo coloca con NO automático, colocación con Antes/Después (acierto y fallo), bono aprobado y rechazado, skip, podio. Iframe del embed destruido tras cerrar el modal en los 5 turnos. Cero errores de consola. |

Límites de la prueba: el navegador es headless, así que no se oye audio real del embed; lo que se comprobó es que el `<iframe>` ya no existe en el DOM tras cerrar el modal. En Android no se repitió este E2E (solo se instaló la APK).


## Gate de revisión (code-reviewer, silent-failure-hunter, security-auditor)
Sin críticos ni altos. Corregido:
- **Atasco en `TEAM_PLACEMENT`** si el equipo activo se desconecta: el host ve "Saltar turno (equipo desconectado)" y el servidor solo acepta `host:next_turn` en ese estado cuando `socketId === null` (descarta la carta, 0 puntos).
- **Calificar tras vencer el tiempo**: el servidor lo trata como NO aunque el cliente falle (`GRADE_TURN` compara con `timerEndsAt`).
- **Skip con el modal abierto en móvil**: `didUpdateWidget` carga la canción nueva.
- **Nombre del jugador con sufijo** (`Marta 2`) podía pasar de 40 caracteres.
- **`_endSession`**: `try/finally` para avisar a la UI y cerrar el socket aunque falle el borrado de la sesión.
Tests nuevos en `engine.test.ts` (33 unitarios, 9 de integración, 93 de Flutter) y E2E de 3 navegadores repetido tras los arreglos.

Pendiente (bajo/medio, no bloqueante):
- Carrera `room:join_*` vs `host:cancel_room`: el socket puede quedar unido a una sala borrada (re-comprobar `findMatch` tras `bind`).
- Límite de joins con token válido (expulsión en bucle de otra pestaña).
- `deleteMatch` no revisa `deletedCount`; `Cancelar sala` del host no captura fallo de `store.clear`.
- `didUpdateWidget` web: si el id nuevo no es reproducible, el iframe sigue con la canción anterior.
- `TEAM_PLACEMENT` y `BONUS_DECISION` no tienen timer propio.

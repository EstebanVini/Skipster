# Cambios 2 — Plan y registro

Origen: `.claude/docs/cambios2.md` (4 cambios). Directivas: `ponytail` (lo más simple que funcione; atajos marcados con `// ponytail:`).
Orquestación (CLAUDE.md): construyen `typescript-pro` (backend) y `flutter-expert` (frontend, en 2 rondas); revisan `code-reviewer` + `silent-failure-hunter`, `security-auditor` (evento nuevo de socket), `/ponytail-review`; prueba E2E con 3 navegadores.

## Decisiones de diseño (ambigüedades del pedido)

| Tema | Decisión | Por qué |
| :-- | :-- | :-- |
| Sin adivinar → sin carta | Si el host marca **No** (o vence el tiempo), no hay colocación: la canción se descarta, 0 puntos, y se abre el robo. `Sí`/`Parcial` siguen pasando por colocación. | Cambio 1. |
| `pointsTimelineOnly` | Se **elimina** (contrato, ajustes, UI, tests): ya no existe "solo línea". | ponytail: no dejar ajustes muertos. |
| Cuándo hay robo | Cuando el equipo activo **falla**: calificación No/tiempo agotado, o colocación incorrecta (con Sí/Parcial). | Cambio 2. |
| Quién puede robar | Todos los demás equipos; **gana el primer clic** (el servidor arbitra con la cola de la sala). Un solo intento por turno. | Cambio 2. |
| Qué es "acertar" el robo | El ladrón dice de palabra título y artista al host; el host **Aprueba/Rechaza** (como el bono). Aprobado: `+pointsStealWin` (default 50); rechazado: `+pointsStealFail` (default −25). Solo puntos, la carta no pasa a su línea. | El pedido habla de puntos; no hay colocación posible sin cambiar la regla. |
| Si nadie roba | El host pulsa "Nadie roba · siguiente turno" (`host:next_turn` válido en `STEAL_WINDOW`). Sin temporizador. | ponytail: el host ya conduce el ritmo. |
| Ocultar canción | En `STEAL_WINDOW` y `HOST_STEAL_GRADING` los equipos **no** ven la canción (deben adivinarla); se revela en `TURN_SUMMARY`. | Anti-cheat (§3). |
| Flechas de la línea | Las flechas *Antes* y *Después* aparecen **a la izquierda y derecha de la tarjeta tocada**, dentro del mismo `Wrap`, con animación elástica. | Cambio 3. |
| Rediseño | Hero con tornamesa y ondas de audio en Home, botones neón grandes con chevrones `»`, cabecera de partida con barra de progreso, cartas tipo casete/vinilo, marcador neón, transiciones y micro-animaciones. Se respeta la regla 75–80 % oscuro y `reduceMotion`. | Cambio 4; referencia: `assets/Gemini_*.png` y manual. |

## Contrato (cambios sobre `contract.ts`)

- `Status`: añade `STEAL_WINDOW`, `HOST_STEAL_GRADING`.
- Flujo: `GUESSING_TIMER → host:grade_turn` {`YES`,`PARTIAL`} → `TEAM_PLACEMENT`; {`NO`} o `TIMER_EXPIRED` → `STEAL_WINDOW` (sin carta).
  `TEAM_PLACEMENT → team:select_slot`: correcto → `BONUS_DECISION`/`TURN_SUMMARY`; incorrecto → `STEAL_WINDOW`.
  `STEAL_WINDOW → team:steal` (equipo **no activo**, primero gana) → `HOST_STEAL_GRADING → host:grade_steal {approved}` → `TURN_SUMMARY`. `STEAL_WINDOW → host:next_turn` → siguiente turno.
- Turno: `stealerTeamId: string|null`, `stealApproved: boolean|null`.
- Ajustes: quita `pointsTimelineOnly`; añade `pointsStealWin` (0..1000, 50) y `pointsStealFail` (−1000..0, −25).
- Eventos nuevos: `team:steal { roomCode }`, `host:grade_steal { roomCode, approved }`.
- Vista de equipo: `STEAL_WINDOW`/`HOST_STEAL_GRADING` no revelan la canción.

## Tareas

| # | Ronda | Tarea | Agente | Archivos |
| :-- | :-- | :-- | :-- | :-- |
| B2 | 1 | Contrato + motor + sockets + tests | `typescript-pro` | `backend/src/modules/game/*`, `backend/test/*` |
| M | 1 | Modelos, socket y ajustes: nuevos estados/campos/ajustes, `steal()` y `gradeSteal` ; quitar `pointsTimelineOnly`; fixtures | `flutter-expert` | `lib/models`, `lib/core`, `settings_editor.dart`, `host_lobby_screen.dart` (solo chips de ajustes), `test/fixtures.dart`, `models_test`, `socket_service_test` |
| G1 | 2 | `TimelineView`: flechas a izquierda/derecha de la tarjeta, animaciones dinámicas | `flutter-expert` | `lib/features/team/timeline_view.dart`, `test/timeline_view_test.dart` |
| G2 | 2 | Pantallas de partida (equipo, host, podio) rediseñadas + UI de robo | `flutter-expert` | `lib/features/team/*` (excepto timeline), `lib/features/host/*`, `test/game_screens_test.dart` |
| H1 | 2 | Rediseño Home, Join, lobbies, scaffold y widgets compartidos nuevos | `flutter-expert` | `lib/features/home`, `lib/features/lobby`, `lib/shared/widgets/*` (archivos nuevos), `test/lobby_screens_test.dart` |
| T1 | 3 | E2E con 3 navegadores | — | `backend/test/e2e-browser/three-browsers.mjs` |
| G | 3 | Gate: `code-reviewer` + `silent-failure-hunter`, `security-auditor` | — | diff |

## Registro de ejecución
| Tarea | Resultado |
| :-- | :-- |
| B2 | Contrato, motor y sockets: `STEAL_WINDOW`/`HOST_STEAL_GRADING`, `team:steal`, `host:grade_steal`, No/timer sin colocación, `pointsTimelineOnly` eliminado, `pointsStealWin/Fail`. `typecheck` limpio; 40 tests unitarios y 10 de integración. La salida de emergencia (equipo activo desconectado en colocación) va directo al siguiente turno. |
| M | Modelos (estados, `stealerTeamId`, `stealApproved`), ajustes de robo, `steal()` y `gradeSteal()`. |
| G1 | `TimelineView`: flechas Antes/Después a izquierda/derecha de la tarjeta con animación elástica escalonada, tarjetas tipo casete, línea con puntos, destello al elegir, chispas al entrar una carta. |
| G2 | UI del robo por rol y estado, resumen con robo, cabecera con marcador neón y barra de progreso, temporizador en barra (magenta con latido en los últimos 5 s), tornamesa y ondas, tarjeta de canción tipo casete, podio animado con confeti. |
| H1 | Home con tornamesa y ondas, botones neón con chevrones, placa de código de sala, tarjetas de equipo/jugador, badges animados, fondo con destellos. |
| Integración | `flutter analyze` limpio; 107 tests de Flutter; `flutter build web --release --no-web-resources-cdn` compila. |
| T1 (E2E, 3 navegadores) | `backend/test/e2e-browser/three-browsers.mjs`. Verificado: cancelar sala; turno con **No** sin colocación (sin carta); robo **aprobado** (+50) y **rechazado** (−25) por el equipo no activo; **nadie roba**; el equipo activo no ve el botón de robo; el equipo que roba no ve el año de la canción; timer vencido deshabilita al host y abre el robo; colocación incorrecta abre el robo; Skip; flechas con "Antes" a la izquierda y "Después" a la derecha de la tarjeta (por coordenadas); iframe destruido tras cerrar el modal en los 7 turnos; fin de partida con puntajes que cuadran (475 vs 125). Cero errores de consola. |

Notas de la prueba:
- El rediseño dejó animaciones en bucle (pulsos, ondas): Playwright no considera "estable" el botón ¡ROBAR PUNTOS!, por eso el script hace `click({force:true})` ahí; y los tests de widgets usan `pump(Duration)` en vez de `pumpAndSettle` donde hay `FxAmbient`.
- La app tarda más en arrancar con el nuevo Home; el script espera `flt-semantics-placeholder` en lugar de un tiempo fijo.
- Headless: no se oye audio real del embed. Android no se repitió el E2E (solo se recompila la APK).


## Gate de revisión (code-reviewer, security-auditor)
Seguridad: sin críticos, altos ni medios (roles, arbitraje del primer clic por la cola de la sala, canción oculta en el robo, sin secretos en `frontend/`).
Corregido tras la revisión de código:
- Doble `FxAmbient` en los lobbies (ya lo pone `RoomScaffold`): dos controladores infinitos y brillo duplicado.
- El resumen decía "Colocación incorrecta" cuando no hubo colocación (No/tiempo vencido): ahora decide con `selectedSlotIndex == null` → "Sin colocación". Test nuevo.
- `NeonButton` animaba en bucle sin nada que animar: solo corre con chevrones o latido y no ocupado.
Prueba E2E repetida tras los arreglos: 28 verificaciones en PASS, partida completa, cero errores de consola.

Pendiente / decisiones abiertas:
- Si el host califica Sí/Parcial y la colocación sale mal, se abre el robo aunque el equipo activo ya dijo título y artista en voz alta (regla del pedido; en la misma habitación el robo es fácil).
- `HOST_STEAL_GRADING` y `TEAM_PLACEMENT` no tienen timer ni salida distinta de calificar; si el host se desconecta, la sala espera.
- El puntaje puede quedar negativo (robo fallado, skip); no hay tope inferior.
- `selectedSlotIndex`/`timelineCorrect` salen a los equipos en el robo (pista menor del año).
- Carrera `room:join_*` vs `host:cancel_room` y límite de joins con token válido (de cambios1).

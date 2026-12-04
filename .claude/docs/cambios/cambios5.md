# Cambios 5 — Moneda de Skip visible y robo con ficha

Origen: `.claude/docs/cambios5.md` (1 cambio). Directivas: `ponytail` (lo más simple que funcione).
Orquestación (CLAUDE.md): cambio acotado (motor del juego + 3 widgets de Flutter), construido directamente; revisan `code-reviewer` + `silent-failure-hunter`; prueba E2E con 3 navegadores.

## Qué pidió el usuario

1. Que se entienda que existen las fichas de Skip, usando el diseño de la moneda (`.claude/docs/assets/skip_token_sin_fondo.png`).
2. Ver durante el juego cuándo se ganan, cuántas se tienen y cuántas se han usado.
3. Que robar una canción cueste una ficha (sin sistema de puntos para eso).

## Solución

| Antes | Ahora |
| :-- | :-- |
| "Fichas skip: N" en texto pequeño, solo si N > 0. | Moneda (`assets/images/skip_token.png`, 256 px) + `×N` en el marcador de **todos** los equipos (host incluido), siempre visible. |
| Sin registro de fichas gastadas. | `Team.skipsUsed` (backend, sale por `sanitize.ts`): fichas gastadas en skip o robo. La pantalla del equipo muestra su moneda grande con "usadas: M". |
| Ganar/gastar ficha no se notaba. | `SkipCoins` anima la moneda (giro + salto) y muestra un "+1" (amarillo) o "−1" (magenta) flotante al cambiar la cantidad. Respeta "reducir movimiento". |
| Robar costaba `pointsStealCost` (25 pts, configurable); sin puntos → `CANNOT_AFFORD`. | Robar gasta **1 ficha**; sin fichas → `NO_SKIPS` y el botón "¡ROBAR! (−1 ficha)" sale deshabilitado con "Necesitas una ficha de skip para robar". Ajuste `pointsStealCost` eliminado (backend, Flutter y editor de ajustes). |
| — | El resumen del turno dice "X gastó 1 ficha de skip para robar (y ganó 1 de vuelta)" si el robo se aprueba. |

Reglas que no cambian: se gana 1 ficha con "Sí" del host o con un robo aprobado; el skip con ficha es gratis y sin ficha cuesta `pointsSkipPenalty`; un robo rechazado sigue restando `pointsStealFail`. Un robo aprobado deja al ladrón igual en fichas (gasta 1, gana 1).

Compatibilidad: las partidas guardadas en Mongo antes del cambio se completan con `skipsUsed = 0` en `findMatch`; un `pointsStealCost` viejo en sus ajustes se descarta al parsear.

Archivos: `backend/src/modules/game/{contract,engine,sanitize,match.model}.ts`; Flutter: `shared/widgets/skip_coins.dart` (nuevo), `game_header.dart`, `game_turn_result.dart`, `features/team/team_game_screen.dart`, `models/{team_info,room_settings}.dart`, `features/lobby/settings_editor.dart`, `pubspec.yaml`. Se borró `shared/widgets/scoreboard.dart` (no se usaba).

## Verificación

| Prueba | Resultado |
| :-- | :-- |
| `typecheck` / `flutter analyze` | limpios |
| Backend | 66 unitarios + 16 integración pasan. Nuevos: robar gasta 1 ficha (no puntos) y `NO_SKIPS` sin fichas; skip con ficha cuenta en `skipsUsed`. |
| Flutter | 128 tests pasan. Nuevo `skip_coins_test.dart` (+1 al ganar, −1 al gastar, "usadas"). |
| E2E 3 navegadores (`backend/test/e2e-browser/three-browsers.mjs`) | **A** 18/18, **B** (Clásica) 38/38, **C** (Trivia) 29/29, cero errores de consola. Verifica: botón de robo deshabilitado sin fichas, moneda visible en el marcador de host y equipos, robo `[1,0] → [0,1]` fichas con puntos intactos, skip con ficha `[1,1] → [0,2]`, robo rechazado solo resta la penalización. |

Ajustes al script E2E: abre las secciones plegadas de ajustes (cambio del commit anterior que lo había roto) y vuelve rápido al bucle tras calificar "No" para alcanzar la ventana de robo de 5 s.

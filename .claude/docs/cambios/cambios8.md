# Cambios 8 — Salas inactivas 15 min se cancelan solas

Origen: `.claude/docs/cambios8.md`. Directivas: `ponytail`.
Gate: tests → `code-reviewer` + `silent-failure-hunter` → `/ponytail-review` → `security-auditor`; E2E con 3 navegadores. `/ponytail-debt`: sin comentarios `ponytail:` nuevos.

## Problema

Lobbys y partidas vivían hasta 24 h (índice TTL de Mongo sobre `updatedAt`) aunque nadie hiciera nada, y la tarjeta "Partida en curso" seguía en el inicio de todos los dispositivos que se habían unido.

## Arreglo

**Backend (`backend/src/modules/game/socket.ts`)**
- `IDLE_ROOM_MS = 15 min`. Cada 60 s, `sweepIdle()` busca salas (cualquier estado) con `updatedAt` más viejo y las borra **dentro de la cola de la sala**, re-chequeando `updatedAt`: si llega una acción justo en ese momento, gana la acción y la sala sigue.
- "Actividad" = cualquier mutación (`apply()` actualiza `updatedAt`): unirse, reconectar, desconectarse, ajustes, jugadas, timers.
- Al borrar, `closeRoom()` limpia el timer, manda `room:error` `ROOM_CANCELLED` "La sala se canceló por inactividad" a host y equipos conectados y los desconecta. `host:cancel_room` reutiliza `closeRoom()` (sigue avisando solo a los equipos).
- Un error en una sala se registra (`[idle sweep] <código>`) y no frena a las demás; el barrido se detiene al apagar.
- `recover()` (arranque) reinicia `updatedAt`: un apagado/deploy largo no cuenta como inactividad de los jugadores.
- El índice TTL de 24 h queda como respaldo.

**Flutter**
- `socket_service.dart`: `ROOM_CANCELLED` muestra el mensaje del servidor (host o inactividad).
- `home_screen.dart`: al abrir el inicio, `_pruneGone()` consulta `GET /api/rooms/:code` por cada sala guardada (las 5 más recientes, para no gastar el tope de 30/min por IP que comparte con "Unirme") y borra las que dan `ROOM_NOT_FOUND`. Sin red o con rate limit, la tarjeta se conserva. Así desaparece también en dispositivos que no estaban conectados cuando se canceló.

## Verificación

| Prueba | Resultado |
| :-- | :-- |
| `typecheck` / `flutter analyze` | limpios |
| Backend | 69 unitarios + 18 integración (nuevo: sala con `updatedAt` de hace 16 min → el barrido la borra, avisa a host y equipo con `ROOM_CANCELLED` y los desconecta; una sala reciente no se toca). |
| Flutter | 135 tests (nuevo: el inicio quita la tarjeta si la sala ya no existe y la conserva sin red). |
| E2E 3 navegadores | **D** (nuevo) 7/7: host + 2 equipos; el equipo 2 sale a inicio (ve su tarjeta) y cierra la pestaña; se envejece `updatedAt` en Mongo y el barrido real (≤60 s) manda a host y equipo 1 a inicio con "La sala se canceló por inactividad", sin tarjeta; al reabrir el inicio del equipo 2 la tarjeta ya no aparece. **A** 21/21 (regresión de cancelar sala). Cero errores de consola. Uso: `node three-browsers.mjs D` con `MONGODB_URI` del `.env`. |
| Revisión | `code-reviewer` + `silent-failure-hunter`: aplicados try/catch por sala, corte al apagar, `catch` general en `_pruneGone`, reinicio de `updatedAt` al arrancar. Aceptado (`ponytail`): una partida en `GAME_OVER` también se borra a los 15 min con el mismo aviso; `_pruneGone` hace un GET por sala guardada (máx. 5) cada vez que se abre el inicio. |
| Seguridad | `security-auditor`: sin fugas (el aviso solo lleva `{code, message}`), nadie puede cancelar salas ajenas. **Deuda previa, no introducida aquí:** un atacante puede mantener salas vivas reconectándose como host cada <15 min y agotar los 9000 códigos; arreglo futuro: vida máxima sobre `createdAt` (6–12 h) en el barrido y/o tope de salas por IP. |
| APK / AAB | versión 1.0.2 (código 3). APK: `frontend/skipster_app/build/app/outputs/flutter-apk/app-release.apk`; `play_store/skipster.aab` firmado con la llave de subida. |

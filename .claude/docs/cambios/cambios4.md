# Cambios 4 — Importación de playlists rápida

Origen: `.claude/docs/cambios4.md` (1 cambio). Directivas: `ponytail` (lo más simple que funcione; atajos marcados con `// ponytail:`).
Orquestación (CLAUDE.md): cambio acotado a 2 archivos del backend (`music/*`), construido directamente; revisan `code-reviewer` + `silent-failure-hunter`; prueba E2E con 3 navegadores.

## Diagnóstico

Evidencia en el servidor (192.168.100.28) y en el código:

- `POST /api/playlists/import` enriquecía **de forma síncrona** (iTunes → Deezer, concurrencia 5, timeout de 8 s por petición) todas las canciones nuevas antes de responder. Con ~100 canciones y proveedores lentos o limitados la petición superaba los 60 s del cliente (`receiveTimeout`); el usuario reintentaba y se acumulaban importaciones en paralelo de la misma playlist, cada una con su transacción de ~100 `upsert`.
- Las 3 playlists de producción tenían `last_synced_at = 1970-01-01`: si una sola canción fallaba por cupo, la playlist se marcaba "incompleta" y **cada reimportación repetía el trabajo síncrono** (Worker + enriquecimiento).
- El Worker de Cloudflare responde en 0.3–0.8 s (máx. 100 canciones, límite del embed de Spotify): no era el cuello de botella.
- Los reinicios de la VM del 2-dic fueron apagados limpios (`systemd-poweroff`/`reboot`), sin OOM ni kernel panic.

## Solución

| Antes | Ahora |
| :-- | :-- |
| La petición espera a iTunes/Deezer por cada canción nueva. | La petición solo trae la playlist del Worker, inserta las canciones nuevas (`createMany skipDuplicates`, `isPlayable=false`) y responde (~1 s). |
| Canciones sin año por cupo → playlist "incompleta" → la próxima importación repite todo. | `enrichPlaylistInBackground(id)`: una tarea en memoria por playlist; reintenta cada 5 s (hasta 30 rondas) solo las que fallaron por cupo; las sobras las termina el barrido global de 60 s. |
| Caché Redis `playlist:*` (1 día) y `track:enrich:*` (7 días). | Eliminadas: la tabla `tracks` (`is_playable`, `enrichment_attempts`) ya cumple ese papel y la caché dejaba `playableTracks` desactualizado. Niveles: PostgreSQL (<24 h) → Worker. |
| `lastSyncedAt = 0` si quedaba algo pendiente. | `lastSyncedAt` = frescura de los datos del Worker; el estado de enriquecimiento vive por canción. |

Cada importación (también desde la caché de PostgreSQL) relanza la tarea de su playlist, así que retoma pendientes tras un reinicio. El cupo global por proveedor (`PROVIDER_QUOTA`) se movió a `backgroundEnrich.ts`, su único usuario. Sin cambios en Flutter (solo usa `totalTracks`) ni en el contrato HTTP.

Archivos: `backend/src/modules/music/playlistService.ts`, `backend/src/modules/music/backgroundEnrich.ts`, `backend/test/integration/players.test.ts`.

## Verificación

| Prueba | Resultado |
| :-- | :-- |
| `typecheck` | limpio |
| Unitarios / integración | 64 / 16 pasan. Nuevo: `enrichPlaylistInBackground` enriquece solo su playlist, ignora la tarea duplicada, reintenta lo que dejó fuera el cupo y no repite las no encontradas. |
| Unitario nuevo | Cupo (Redis) caído → proveedores saltados como transitorios, sin lanzar ni gastar intentos. |
| Importación real (Worker real, BD local) | Playlists nuevas: **0.4–1.3 s** por importación (reimportación: 0.04 s). Versión final: 150/150 canciones (2 playlists) jugables en < 60 s; `/health` < 15 ms durante todo el enriquecimiento. |
| E2E 3 navegadores (`test/e2e-browser/three-browsers.mjs`) | **A** (lobby, importar, buscador de jugadores): 18/18 PASS. **B** (partida Clásica completa): 37/37 PASS (3 corridas). Cero errores de consola. |

Nota de la prueba: el escenario A5 requiere que la playlist `52usssg0jAup1UqEPdYc8J` se haya importado antes (en una BD vacía la importa el escenario B); en la primera corrida sobre la BD local falló solo por eso.

## Gate de revisión

Corregido:
- **silent-failure-hunter (crítico):** si Redis fallaba al consultar el cupo, el error contaba como intento de la canción y tras 5 quedaba no jugable para siempre (también en cada apagado). Ahora un cupo caído salta el proveedor como transitorio (`enrich.ts`).
- **silent-failure-hunter:** log `console.warn` si una playlist agota sus rondas con pendientes.
- **code-reviewer:** la tarea por playlist ya no escribe en la BD por cada rechazo de cupo (reintenta en memoria; solo el barrido mueve `updatedAt`). Rondas 30 → 60 (~5 min). `NOT_ENOUGH_TRACKS` avisa que las canciones recién importadas se siguen procesando (si el host inicia antes de que terminen, el mazo usa las ya jugables).

Aceptado sin cambio (`ponytail`): barrido y tarea pueden buscar la misma canción a la vez (gasta cupo doble, un "no encontrada" puede contar dos veces); una canción con 5 intentos agotados no se reintenta; si la playlist se resincroniza mientras su tarea vive, las nuevas las toma el barrido. `/ponytail-review`: sin recortes. No aplica `type-design-analyzer` (sin tipos públicos nuevos) ni `security-auditor` (no cambia entrada externa, secretos ni sockets).

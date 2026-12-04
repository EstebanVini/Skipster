# Cambios 7 — "Invalid settings" al crear/unirse y tarjeta de inicio en vertical

Origen: `.claude/docs/cambios7.md` (2 bugs). Directivas: `ponytail`.
Gate: tests → `code-reviewer` (+ revisión de fallos silenciosos); prueba E2E con 3 navegadores; diagnóstico contra el servidor productivo.

## 1. "Bad room state: FormatException: Invalid settings"

**Diagnóstico en producción:** logs del backend sin errores; un cliente de socket y un Chrome limpio contra `https://skipster.eviniegra.qzz.io` crean sala y llegan al lobby sin problema, y el servidor manda todos los ajustes (incluidos `guidedTour` y `passHost`). El fallo era del **cliente**:

- En cambios 5 el servidor dejó de mandar `pointsStealCost` (el robo pasó a costar una ficha).
- Los clientes anteriores a cambios 5 exigen ese campo. `RoomSettings.fromJson` usaba un patrón estricto, así que un solo campo faltante rechazaba **todo** el estado de la sala → "Invalid settings" y el lobby nunca aparecía.
- ¿Por qué había clientes viejos? (a) un APK instalado antes de cambios 5; (b) en web, `main.dart.js` no lleva hash en el nombre y Cloudflare/el navegador lo guardaban **4 horas** (`max-age=14400`), mientras `index.html` sí se pedía de nuevo. Tras cada despliegue, un navegador podía seguir corriendo el JS anterior.

**Arreglo:**
- `RoomSettings.fromJson` completa los campos que falten con sus defaults (`const RoomSettings().toJson()`); los tipos incorrectos y enums desconocidos siguen rechazándose. Un servidor que agrega o quita un ajuste ya no tumba la sala.
- `backend/src/app.ts`: los archivos estáticos salen con `Cache-Control: no-cache` (sirve si se accede sin Cloudflare).
- En producción Cloudflare **reemplaza** ese encabezado por `max-age=14400` (ajuste *Browser Cache TTL* de la zona). Como `index.html` sí llega siempre fresco, `backend/Dockerfile` versiona tras el build: `flutter_bootstrap.js?v=<hash>` en `index.html` y `main.dart.js?v=<hash>` en el bootstrap (hash = sha256 de `main.dart.js`). Cada despliegue cambia la URL y ningún navegador vuelve a correr el JS anterior. Opcional en Cloudflare: *Caching → Browser Cache TTL → Respect Existing Headers*.

**Acción del usuario:** instalar el APK nuevo en los teléfonos (un APK viejo no se puede arreglar desde el servidor).

## 2. Tarjeta "Partidas en curso" con una columna de letras

El tema define los botones con `minimumSize: Size.fromHeight(52)` (ancho mínimo infinito, pensado para botones a lo ancho en columnas). En la fila de la tarjeta, el botón "Volver" se quedaba con todo el ancho y el texto (`Expanded`) quedaba en 0 px, así que cada letra iba en su propia línea. Arreglo: ese botón usa `minimumSize: Size(0, 44)`.

El test de widget no lo detectaba porque no usaba el tema real; ahora lo usa, con ancho de teléfono, y comprueba el ancho del texto (falla sin el arreglo).

## Verificación

| Prueba | Resultado |
| :-- | :-- |
| `typecheck` / `flutter analyze` | limpios |
| Backend | 69 unitarios + 17 integración (nuevo: `main.dart.js` sale con `Cache-Control: no-cache`). |
| Flutter | 134 tests (nuevos: ajustes con campos faltantes/sobrantes; tarjeta de inicio con el tema real). |
| E2E 3 navegadores | **A** 21/21 (nuevo A6: el host sale a inicio con la partida guardada → tarjeta compacta y "Volver" regresa al lobby), **B** Clásica 45/45, **C** Trivia 34/34. Cero errores de consola. (Una corrida de A falló en A3 mientras compilaba el APK en paralelo; repetida sin carga, 21/21.) |
| Revisión | `code-reviewer` + fallos silenciosos: sin bugs. Aceptado (`ponytail`): un ajuste faltante toma su default sin aviso; es el comportamiento buscado para tolerar versiones distintas. |
| APK / AAB | versión 1.0.1 (código 2). APK: `frontend/skipster_app/build/app/outputs/flutter-apk/app-release.apk`; `play_store/skipster.aab` firmado con la llave de subida. |
| Producción | Chrome limpio contra el dominio público: host crea sala, 2 equipos se unen (`Equipos (2)`), tarjeta de inicio compacta (82 px) y "Volver" regresa al lobby; cero errores de consola. Tras el despliegue final, el navegador pide `main.dart.js?v=<hash>`. |

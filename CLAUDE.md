# Skipster

Juego multijugador de trivia musical (Flutter Web/Mobile + Node.js/TypeScript + PostgreSQL + MongoDB + Redis).

- **Fuente de verdad:** `.claude/docs/prompt_maestro_de_contexto_skipster.md`
- **Planes:** `.claude/docs/plan_general.md`, `.claude/docs/backend/plan_backend.md`, `.claude/docs/frontend/plan_frontend.md`

## Reglas
1. Responde y comenta en español; código, variables, endpoints y eventos en inglés.
2. Avanza fase por fase (plan general §6); no generes todo de golpe.
3. `SPOTIFY_WORKER_SECRET` y la URL del Worker solo existen en el backend. Nunca en Flutter.
4. TypeScript `strict: true`; Dart con null-safety y análisis estricto.
5. Todo estado que sale por Socket.IO pasa por `backend/src/modules/game/sanitize.ts`.

## Orquestación
Cada tarea de los planes nombra el agente que construye y los que revisan. Al cerrar cada fase aplica el gate del plan general §5: tests → `code-reviewer` + `silent-failure-hunter` → `type-design-analyzer` (tipos nuevos) → `/ponytail-review` → `security-auditor` (secretos/sockets/entrada externa) → `/ponytail-debt`.

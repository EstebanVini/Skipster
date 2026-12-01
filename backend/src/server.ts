import { buildApp } from "./app.js";
import { connectAll, disconnectAll } from "./config/db.js";
import { env } from "./config/env.js";
import { startEnrichmentSweep } from "./modules/music/backgroundEnrich.js";
import { ensureMatchIndexes } from "./modules/game/match.model.js";

await connectAll();
await ensureMatchIndexes();
const { app, game } = await buildApp();
await game.recover();
await app.listen({ port: env.PORT, host: "0.0.0.0" });
const sweep = startEnrichmentSweep();

for (const signal of ["SIGINT", "SIGTERM"] as const) {
  process.once(signal, async () => {
    await sweep.stop();
    await app.close();
    await disconnectAll();
    process.exit(0);
  });
}

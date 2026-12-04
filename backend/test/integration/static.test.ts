/** STATIC_DIR: el backend sirve el build de Flutter Web con fallback SPA, sin tapar /api ni /socket.io. */
import assert from "node:assert/strict";
import { mkdtempSync, writeFileSync } from "node:fs";
import type { AddressInfo } from "node:net";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { after, before, test } from "node:test";

const dir = mkdtempSync(join(tmpdir(), "skipster-web-"));
writeFileSync(join(dir, "index.html"), "<!doctype html><title>Skipster</title>");
writeFileSync(join(dir, "main.dart.js"), "console.log(1)");
process.env.STATIC_DIR = dir; // antes de importar: env.ts se evalúa al cargar

const { buildApp } = await import("../../src/app.js");
const { connectAll, disconnectAll } = await import("../../src/config/db.js");
let built: Awaited<ReturnType<typeof buildApp>>;
let base = "";

before(async () => {
  await connectAll();
  built = await buildApp();
  await built.app.listen({ port: 0, host: "127.0.0.1" });
  base = `http://127.0.0.1:${(built.app.server.address() as AddressInfo).port}`;
});
after(async () => {
  await built?.app.close();
  await disconnectAll();
});

test("sirve archivos, rutas de go_router devuelven index.html y /api sigue en JSON", async () => {
  const js = await fetch(`${base}/main.dart.js`);
  assert.equal(await js.text(), "console.log(1)");
  // Sin hash en el nombre: tras un despliegue el navegador debe revalidar, no usar el JS viejo.
  assert.equal(js.headers.get("cache-control"), "no-cache");
  for (const route of ["/", "/join/SKP-1234", "/host/SKP-1234"]) {
    const res = await fetch(`${base}${route}`);
    assert.equal(res.status, 200, route);
    assert.match(await res.text(), /<title>Skipster<\/title>/);
  }
  const api = await fetch(`${base}/api/nope`);
  assert.equal(api.status, 404);
  assert.equal(((await api.json()) as { error: { code: string } }).error.code, "NOT_FOUND");
  // Path traversal fuera de STATIC_DIR no sirve archivos del sistema.
  assert.doesNotMatch(await (await fetch(`${base}/..%2f..%2f..%2fetc%2fpasswd`)).text(), /root:/);
});

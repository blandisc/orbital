import assert from "node:assert/strict";
import { spawn } from "node:child_process";
import { readdirSync, readFileSync } from "node:fs";
import { availableParallelism } from "node:os";
import { join } from "node:path";
import test from "node:test";

/** Todos los .js de la interfaz (también los que ninguna prueba importa, como main.js o los componentes de pantalla). */
function files(dir) {
  return readdirSync(dir, { withFileTypes: true }).flatMap((e) => (e.isDirectory() ? files(join(dir, e.name)) : e.name.endsWith(".js") ? [join(dir, e.name)] : []));
}

/** `node --check` de un archivo como módulo: el texto del error si no compila, o null. */
function check(file) {
  return new Promise((resolve) => {
    const run = spawn(process.execPath, ["--input-type=module", "--check"], { stdio: ["pipe", "ignore", "pipe"] });
    let err = "";
    run.stderr.setEncoding("utf8").on("data", (d) => (err += d));
    run.on("close", (status) => resolve(status === 0 ? null : `${file}: ${err.split("\n").slice(0, 3).join(" ")}`));
    run.stdin.end(readFileSync(file));
  });
}

// Los archivos se revisan varios a la vez (15 dic 2026: uno por uno tardaba ~10 s de los ~12 de todas las pruebas de la TV).
test("ningún JS de la interfaz tiene errores de sintaxis (uno solo deja la tele en blanco)", async () => {
  const queue = files("orbital/web/js");
  const broken = [];
  const worker = async () => {
    for (let file = queue.shift(); file; file = queue.shift()) {
      const problem = await check(file);
      if (problem) broken.push(problem);
    }
  };
  await Promise.all(Array.from({ length: Math.max(2, availableParallelism()) }, worker));
  assert.deepEqual(broken.sort(), []);
});

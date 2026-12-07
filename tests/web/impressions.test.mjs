import assert from "node:assert/strict";
import test from "node:test";

// F0 del motor fresco (Fernando, 6 dic 2026): lo mostrado se junta y se manda de vez en cuando, nunca en cada tecla.
const load = async () => {
  const { api } = await import("../../orbital/web/js/core/api.js");
  const mod = await import("../../orbital/web/js/core/impressions.js");
  const sent = [];
  api.impressions = (body) => { sent.push(body); return Promise.resolve({ noted: 0 }); };
  mod._test.reset();
  return { ...mod, sent };
};

test("lo mostrado se junta: muchas llamadas, una sola petición al mandar", async () => {
  const { shown, opened, flush, sent } = await load();
  for (let i = 0; i < 50; i += 1) shown("mosaic", ["video:tt1", "tt2", "game:hades", `tt${i % 3}`]);
  shown("band", ["tt9", "tt8"]);
  opened("tt2");
  assert.equal(sent.length, 0); // nada sale mientras se junta
  flush();
  assert.equal(sent.length, 1);
  // Sin repetir y con una sola llave por título (titleId): «video:tt1» es tt1; sin IMDb, la clave («game:hades»).
  assert.deepEqual(sent[0].shown.mosaic.sort(), ["game:hades", "tt0", "tt1", "tt2"]);
  assert.deepEqual(sent[0].shown.band, ["tt9", "tt8"]);
  assert.deepEqual(sent[0].opened, ["tt2"]);
  flush();
  assert.equal(sent.length, 1); // sin nada nuevo, nada se manda
});

test("con lo que abre cada entrada va una vez (la primera de la página y del día)", async () => {
  const { shown, flush, sent } = await load();
  shown("saga", ["tt1", "tt2"]);
  flush();
  shown("saga", ["tt3"]);
  flush();
  assert.deepEqual(sent[0].opens, { saga: ["tt1", "tt2"] });
  assert.deepEqual(sent[1].opens, {});
  shown("nada", ["tt5"]); // una entrada que no existe no cuenta
  assert.equal(flush(), null);
});

test("una sola llave por título, como motor.title_id de la TV", async () => {
  const { titleId } = await load();
  assert.equal(titleId("tt7"), "tt7");
  assert.equal(titleId("video:tt7"), "tt7");
  assert.equal(titleId("movie:tt7"), "tt7");
  assert.equal(titleId("game:hades"), "game:hades"); // el respaldo sin IMDb
  assert.equal(titleId("<basura>"), null);
  assert.equal(titleId(undefined), null);
});

test("el mosaico guardado no cambia bajo el dedo: al acabar su turno se renueva al salir o al volver, no en vivo", async () => {
  const { readFileSync } = await import("node:fs");
  const foryou = readFileSync(new URL("../../orbital/web/js/components/foryou.js", import.meta.url), "utf8");
  assert.match(foryou, /const turnOver = \(\) => Number\(data\?\.motor\?\.turn\?\.ends\) > 0 && Date\.now\(\) \/ 1000 >= Number\(data\.motor\.turn\.ends\);/);
  assert.match(foryou, /show: \(\) => \{[^\n]*if \(!data \|\| \(turnOver\(\) && !loading\)\) load\(\{ force: !!data \}\)/);
  assert.match(foryou, /hide: \(\) => \{ mosaic\.stop\(\); el\.classList\.add\("is-parked"\); if \(turnOver\(\) && !loading\) load\(\{ force: true \}\)/);
  assert.doesNotMatch(foryou, /setInterval|turnOver\(\)[^\n]*setPool/); // nada lo reacomoda con un reloj mientras se ve
});

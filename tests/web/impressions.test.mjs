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
  assert.deepEqual(sent[0].shown.mosaic.sort(), ["tt0", "tt1", "tt2"]); // sin repetir y sin lo que no es un título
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

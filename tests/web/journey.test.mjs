import assert from "node:assert/strict";
import test from "node:test";
import { forYouMenu } from "../../orbital/web/js/core/menus-setup.js";

test("Explorar conserva ficha y acciones, y cada pista abre la obra anunciada", () => {
  const item = { kind: "movie", title: "La llegada", meta_id: "tt2543164" };
  const ref = { kind: "series", title: "Dark", meta_id: "tt5753856" };
  const original = forYouMenu(item).options;
  const menu = forYouMenu({ ...item, paths: [{ why: "Tiempo", ref }] });
  assert.equal(menu.options.length, original.length + 1);
  assert.equal(menu.options[0].command.ref.meta_id, item.meta_id);
  assert.deepEqual(menu.options[1].command, { type: "title-ref", ref });
  assert.equal(menu.options[1].hint, "Tiempo");
  assert.equal(menu.options[1].label, ref.title);
});

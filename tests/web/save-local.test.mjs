// «Guardar en…» sin Trakt (Fernando, 3 dic 2026: «que la tele también lo guarde. También Trakt»): Mi lista vive en la TV
// y «Conectar Trakt» va aparte, no en su lugar. Con Trakt, Mi lista es la de siempre (que también queda en la TV).
import test from "node:test";
import assert from "node:assert/strict";
import { createListEditing } from "../../orbital/web/js/app/list-editing.js";

function harness(savedIn) {
  const calls = [];
  const opened = [];
  const sheet = { isOpen: true, menu: null, index: 0, stack: [], open(menu) { this.menu = menu; opened.push(menu); } };
  const ui = { sheet, title: { saved: () => {} }, toast: { show: () => {} }, listScreen: { isOpen: false } };
  const api = {
    savedIn: () => Promise.resolve(savedIn),
    setInLibrary: (kind, id, add) => { calls.push(["library", id, add]); return Promise.resolve({ ok: true }); },
    saveTo: (kind, id, where, add) => { calls.push([where, id, add]); return Promise.resolve({ ok: true }); },
  };
  const editing = createListEditing({ api, ui, sound: { play: () => {} }, openMenu: (m) => sheet.open(m), renderHints: () => {},
    offerToastAction: () => {}, UNDO_MS: 8000, mediaItems: {}, unkeyOf: () => ({}), buildCuration: () => {}, curatedItem: (i) => i,
    titleRef: () => null });
  return { editing, calls, sheet };
}

const settle = () => new Promise((r) => setTimeout(r, 0));

test("sin Trakt, «Guardar en…» ofrece Mi lista de la TV y, aparte, «Conectar Trakt»", async () => {
  const { editing, calls, sheet } = harness({ trakt: false, watchlist: false, favorite: false, lists: [] });
  editing.openSave({ kind: "movie", id: "tt1", title: "Uno", library: false });
  await settle();
  const labels = sheet.menu.options.map((o) => o.label);
  assert.deepEqual(labels, ["Mi lista", "Conectar Trakt"]);
  const mine = sheet.menu.options[0];
  assert.equal(mine.hint, "En esta TV");
  assert.deepEqual(mine.command, { type: "save-toggle", where: "library" });
  assert.equal(sheet.menu.options[1].command.type, "trakt-link");
  editing.toggleSave("library");
  assert.deepEqual(calls, [["library", "tt1", true]]);
  assert.equal(sheet.menu.options[0].ok, true, "la casilla cambia al instante");
  editing.toggleSave("library");
  assert.deepEqual(calls.at(-1), ["library", "tt1", false]);
});

test("con Trakt, Mi lista sigue siendo la de Trakt (y no sale «Conectar Trakt»)", async () => {
  const { editing, calls, sheet } = harness({ trakt: true, watchlist: true, favorite: false, lists: [] });
  editing.openSave({ kind: "movie", id: "tt1", title: "Uno", library: true });
  await settle();
  assert.ok(!sheet.menu.options.some((o) => o.label === "Conectar Trakt"));
  assert.equal(sheet.menu.options[0].label, "Mi lista");
  editing.toggleSave("watchlist");
  assert.deepEqual(calls, [["watchlist", "tt1", false]]);
});

// BT-B (Fernando, 10 dic 2026): la Biblioteca de la TV en renglones, como el iPhone (BI-A).
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { test } from "node:test";
import { fileURLToPath } from "node:url";

globalThis.localStorage ??= { getItem: () => null, setItem: () => {}, removeItem: () => {} };
const { libraryRows, LIBRARY_ROW } = await import("../../orbital/web/js/app/saved-commands.js");
const read = (path) => readFileSync(fileURLToPath(new URL(`../../${path}`, import.meta.url)), "utf8");
const posters = (n, p = "t") => Array.from({ length: n }, (_, i) => ({ meta_id: `${p}${i}`, title: `T${i}` }));

test("BT-B: cada lista es un renglón con su cifra, sus primeros pósters y «Ver todas» si hay más", async () => {
  const { sections, items } = await libraryRows([
    { id: "downloads", sections: [["device", "Para ver sin internet", "tv"], ["cloud", "Lo que pediste", "cloud"]],
      load: async () => [{ meta_id: "d1", section: "device" }] },
    { id: "in_list", label: "Mi lista", count: 42, load: async () => posters(42, "m") },
    { id: "watching", label: "Viendo", count: 2, load: async () => posters(2, "w") },
    { id: "watched", label: "Vistas", count: 0, load: async () => [] },
  ]);
  assert.deepEqual(sections.map((s) => s[1]), ["Para ver sin internet", "Mi lista · 42", "Viendo · 2"], "un renglón vacío no sale");
  const mine = items.filter((i) => i.section === "in_list");
  assert.equal(mine.length, LIBRARY_ROW + 1);
  assert.deepEqual(mine.at(-1).command, { type: "saved", tab: "in_list" }, "«Ver todas» abre la lista completa");
  assert.equal(mine.at(-1).subtitle, "42 títulos");
  assert.ok(!items.some((i) => i.section === "watching" && i.command), "sin más que mostrar, no hay «Ver todas»");
});

test("BT-B: sin pestañas de texto en la Biblioteca y B en «Ver todas» regresa a los renglones", () => {
  const src = read("orbital/web/js/app/saved-commands.js");
  assert.doesNotMatch(src, /tab: at,/, "la Biblioteca ya no abre en una pestaña");
  assert.match(read("orbital/web/js/main.js"), /savedTable\(\)\.backFromLibrary\(list\)/);
});

// Paridad con el iPhone (3 dic 2026): el botón de la búsqueda avanzada, sus colores, los filtros del mazo y el pulido de
// «Elige entre tres» (DE1).
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { test } from "node:test";
import { fileURLToPath } from "node:url";
import { FILTERS, countIsUpTo, resultsLabel } from "../../orbital/web/js/components/filter-panel.js";

const read = (path) => readFileSync(fileURLToPath(new URL(`../../${path}`, import.meta.url)), "utf8");

test("El número en el botón de la búsqueda avanzada, con las palabras del iPhone", () => {
  assert.equal(resultsLabel(1240), "Ver 1,240 resultados");
  assert.equal(resultsLabel(1), "Ver 1 resultado");
  assert.equal(resultsLabel(860, true), "Ver hasta 860 resultados");
  assert.equal(resultsLabel(1, true), "Ver hasta 1 resultado");
  assert.equal(resultsLabel(0), "Nada con estos filtros");
  assert.equal(resultsLabel(0, true), "Nada con estos filtros");
  assert.equal(resultsLabel(25000), "Ver más de 20,000 resultados"); // BA-G: el tope de TMDB, como el iPhone
  assert.equal(resultsLabel(15000), "Ver 15,000 resultados");
  // «hasta»: series con «Tiempo» (el capítulo se revisa después) o «Ocultar lo que ya vi».
  assert.equal(countIsUpTo({ kind: "series", length: "short" }), true);
  assert.equal(countIsUpTo({ kind: "movie", length: "short" }), false);
  assert.equal(countIsUpTo({ kind: "movie", unseen: "hide" }), true);
  assert.equal(countIsUpTo({ kind: "movie" }), false);
});

test("Época en rosa y Tiempo en cielo, como el iPhone (DS.Filter.rose · sky)", () => {
  assert.equal(FILTERS.find((f) => f.id === "decade").hue, "rosa");
  assert.equal(FILTERS.find((f) => f.id === "length").hue, "cielo");
  const css = read("orbital/web/styles/components/filter-panel.css");
  for (const f of FILTERS.filter((x) => x.hue !== "orbital")) {
    assert.ok(css.includes(`.filter__row[data-hue="${f.hue}"] { --hue: var(--rainbow-${f.hue}); }`), f.hue);
  }
});

test("Filtros del mazo: tipo y género, como MatchDeckModel.filter del iPhone", async () => {
  const { deckFilter, deckGenres, DECK_KINDS } = await import("../../orbital/web/js/components/match-deck.js");
  const cards = [
    { meta_id: "tt1", kind: "movie", genres: ["Horror", "Drama"] },
    { meta_id: "tt2", kind: "series", genres: ["Drama"] },
    { meta_id: "tt3", kind: "movie", genres: ["Comedy"] },
  ];
  assert.deepEqual(DECK_KINDS.map(([, l]) => l), ["Todo", "Películas", "Series"]);
  assert.deepEqual(deckFilter(cards).map((c) => c.meta_id), ["tt1", "tt2", "tt3"]);
  assert.deepEqual(deckFilter(cards, "movie").map((c) => c.meta_id), ["tt1", "tt3"]);
  assert.deepEqual(deckFilter(cards, "series").map((c) => c.meta_id), ["tt2"]);
  assert.deepEqual(deckGenres(cards), ["Drama", "Comedia", "Terror"]); // de los que más hay a los que menos, en español
  assert.deepEqual(deckGenres(cards, "series"), ["Drama"]);
  assert.deepEqual(deckFilter(cards, "", "Drama").map((c) => c.meta_id), ["tt1", "tt2"]);
  assert.deepEqual(deckFilter(cards, "series", "Terror"), []);
  const src = read("orbital/web/js/components/match-deck.js");
  for (const words of ["Ninguna con estos filtros", "Prueba quitando un filtro.", "Quitar filtros", "Si quieres ver más, cambia tus filtros", "⌃⌄"]) {
    assert.ok(src.includes(words), words);
  }
});

test("DE1: «Cualquier duración», sin prometer que cabe; con una o dos, sin «Otras tres»; «Deshacer» en «Hoy no» y «No me interesa»", async () => {
  const { endsLine } = await import("../../orbital/web/js/components/decide.js");
  const now = new Date(2026, 11, 3, 20, 0);
  assert.match(endsLine({ kind: "movie", minutes: 100 }, now), /^Cabe en tu noche · termina a las /);
  assert.match(endsLine({ kind: "movie", minutes: 100 }, now, { anyTime: true }), /^Termina a las /);
  assert.match(endsLine({ kind: "series", minutes: 40 }, now, { anyTime: true }), /^El episodio termina a las /);
  const src = read("orbital/web/js/components/decide.js");
  assert.ok(src.includes('["any", "Cualquier duración"]'));
  assert.match(src, /const canReroll = \(\) => picks\.length >= 3;/);
  assert.match(src, /decide__strip--few/);
  assert.match(read("orbital/web/styles/components/decide.css"), /\.decide__strip--few \{ justify-content: center; \}/);
  const main = read("orbital/web/js/main.js");
  assert.match(main, /undoable\("Hoy no", done\.title, done\.undo\)/);
  assert.match(main, /undoable\("Ya no te la sugiero", done\.title, done\.undo\)/);
  const api = read("orbital/web/js/core/api.js");
  assert.ok(api.includes('"/api/foryou/dismiss/undo"') && api.includes('"/api/foryou/decide/skip/undo"'));
});

// DF (Fernando, 7 dic 2026, como el iPhone): sin nada que quepa, «Nada con …», «Prueba quitando un filtro.» y los dos filtros
// que más abren con cuántas («Con 1 h · 3», «Cualquier duración · 12», «Cualquier ánimo · 5»).
test("DF: «Nada con 30 min + Ligero» y cada filtro que se puede quitar con cuántas abre", async () => {
  const { nothingWith, relaxLabel } = await import("../../orbital/web/js/components/decide.js");
  assert.equal(nothingWith({ time: "short", mood: "light", kind: "", rating: "", sources: "imdb,trakt", letterboxd: "", fame: "", awards: "" }), "Nada con 30 min + Ligero");
  assert.equal(relaxLabel({ what: "time", value: "hour", count: 3 }), "Con 1 h · 3");
  assert.equal(relaxLabel({ what: "time", value: "any", count: 12 }), "Cualquier duración · 12");
  assert.equal(relaxLabel({ what: "mood", value: "", count: 5 }), "Cualquier ánimo · 5");
  const src = read("orbital/web/js/components/decide.js");
  assert.match(src, /"Prueba quitando un filtro\."/);
});

// TD-A (Fernando, 7 dic 2026): las teclas de «Decide por mí» como en el resto de Orbital: X la ficha, Y Opciones, ☰ el menú.
test("TD-A: en Decide X es la ficha, Y Opciones y ☰ el menú; «Otras tres» sin tecla", () => {
  const src = read("orbital/web/js/components/decide.js");
  assert.match(src, /if \(action === "menu"\) return false;/);
  assert.match(src, /if \(action === "alt"\) \{ const p = current\(\); if \(p\) onPick\?\.\(p\);/);
  assert.match(src, /if \(action === "options"\) \{ const p = current\(\); if \(p && onOptions\) onOptions\(p\);/);
  assert.match(src, /Button\(\{ label: "Ficha", glyph: g\.alt/);
  assert.doesNotMatch(src, /glyph: g\.alt, label: "Otras tres"/);
});

test("QV-A: de «Desliza y guarda» a «Elige entre tres», la carta que veías queda elegida (como el iPhone)", () => {
  const deck = read("orbital/web/js/components/match-deck.js");
  assert.match(deck, /onDecide\(cards\[0\]/, "el mazo pasa la carta de arriba al volver");
  const screens = read("orbital/web/js/app/decide-screens.js");
  assert.match(screens, /onDecide: \(card\) => \{ if \(card\) decide\.bringIn\(card\)/, "Decide la recibe");
  const decide = read("orbital/web/js/components/decide.js");
  assert.match(decide, /function bringIn\(card\)/);
  assert.match(decide, /notInterested, bringIn,/);
});

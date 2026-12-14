// PA3-A (Fernando, 23 nov 2026: «También PA3»): la búsqueda avanzada se llama igual que en el iPhone («Búsqueda avanzada»,
// antes «Filtro avanzado»), se abre también desde Buscar y suma «Tiempo» y «Ocultar lo que ya vi», con los nombres del iPhone.
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { test } from "node:test";
import { fileURLToPath } from "node:url";
import { FILTERS, GENRE_MODES, countText, filterLabel, genresText, normalizeFilter, rescueTries, resultsLabel } from "../../orbital/web/js/components/filter-panel.js";

const read = (path) => readFileSync(fileURLToPath(new URL(`../../${path}`, import.meta.url)), "utf8");

test("PA3-A: «Búsqueda avanzada» con Tiempo y «Ocultar lo que ya vi», como el iPhone", () => {
  assert.deepEqual(FILTERS.map((f) => f.label), ["Qué tipo", "Género", "Tiempo", "Época", "Calificación", "Fama", "Dónde verla", "País", "Ocultar lo que ya vi"]);
  assert.deepEqual(FILTERS.find((f) => f.id === "length").options.map(([, label]) => label), ["Cualquiera", "Cortita", "Normal", "Para echarse"]);
  assert.equal(filterLabel({ kind: "series", length: "short", unseen: "hide" }), "Series · Cortita · Sin lo que ya viste");
  // Nadie le dice «Filtro avanzado» a lo que se ve (comentarios aparte), y Buscar tiene su puerta.
  for (const file of ["orbital/web/js/main.js", "orbital/web/js/components/filter-panel.js", "orbital/web/js/components/search.js"]) {
    const visible = read(file).split("\n").filter((l) => !/^\s*(\/\/|\*|\/\*)/.test(l)).join("\n");
    assert.ok(!/"Filtro avanzado"/.test(visible), file);
  }
  assert.match(read("orbital/web/js/components/search.js"), /Pill\("Búsqueda avanzada"/);
  assert.match(read("orbital/web/js/main.js"), /onAdvanced: \(\) => openFilter\(\)/);
});

// BA-G (Fernando, 14 dic 2026: «que pueda escoger que sea terror y comedia o terror o comedia… y que sea como el iPhone»).
test("BA-G: varios géneros, «Todos · Cualquiera», y el tope de 20,000 del iPhone", () => {
  const genres = FILTERS.find((f) => f.label === "Género");
  assert.equal(genres.multi, true);
  assert.ok(!genres.options.some(([v]) => v === ""), "sin «Todos» entre las píldoras: sin ninguna marcada es cualquiera");
  assert.deepEqual(GENRE_MODES.map((m) => [m.id, m.label]), [["all", "Todos"], ["any", "Cualquiera"]]);
  // En palabras: «y» con Todos, «o» con Cualquiera.
  assert.equal(genresText({ genres: ["terror", "comedia"], genres_mode: "all" }), "Terror y Comedia");
  assert.equal(genresText({ genres: ["terror", "comedia", "drama"], genres_mode: "any" }), "Terror, Comedia o Drama");
  assert.equal(genresText({ genres: ["terror"], genres_mode: "any" }), "Terror");
  assert.equal(genresText({ genres: [] }), null);
  assert.equal(filterLabel({ kind: "movie", genres: ["terror", "comedia"], genres_mode: "any", decade: "1990" }), "Películas · Terror o Comedia · Los 90");
  // Lo guardado de antes (un solo género) pasa a la lista; lo inventado y lo repetido, fuera; sin modo, «Todos».
  assert.deepEqual(normalizeFilter({ genre: "terror" }).genres, ["terror"]);
  assert.equal("genre" in normalizeFilter({ genre: "terror" }), false, "no viaja el `genre` viejo");
  assert.deepEqual(normalizeFilter({ genres: ["drama", "drama", "nada"], genres_mode: "raro" }), { ...normalizeFilter({}), genres: ["drama"] });
  assert.equal(normalizeFilter({}).genres_mode, "all");
  // Lo que viaja a /api/foryou/filter: `genres=terror,comedia&genres_mode=any`.
  const query = new URLSearchParams({ ...normalizeFilter({ genres: ["terror", "comedia"], genres_mode: "any" }) });
  assert.equal(query.get("genres"), "terror,comedia");
  assert.equal(query.get("genres_mode"), "any");
  // El número: TMDB no cuenta más de 20 001 por tipo (FilterCount.cap del iPhone).
  assert.equal(countText(20000), "20,000");
  assert.equal(countText(20001), "Más de 20,000");
  assert.equal(countText(12500), "12,500", "antes decía «Más de 10,000»");
  assert.equal(resultsLabel(30000, true), "Ver hasta más de 20,000 resultados");
});

test("BA-G · C7 con cero y varios géneros: primero «Cualquiera», luego quitar un género, luego los demás filtros", () => {
  const tries = rescueTries({ kind: "series", genres: ["terror", "comedia"], genres_mode: "all", decade: "1990", rating: "8" });
  assert.deepEqual(tries.map((t) => t.button), ["Cambiar a «Cualquiera»", "Quitar «Terror»", "Quitar «Comedia»", "Quitar «Los 90»", "Quitar «8 o más»"]);
  assert.deepEqual(tries.map((t) => t.patch), [{ genres_mode: "any" }, { genres: ["comedia"] }, { genres: ["terror"] }, { decade: "" }, { rating: "" }]);
  assert.equal(tries[0].say("1,240"), "Con «Cualquiera» ves 1,240.");
  assert.equal(tries[1].say("12"), "Quita «Terror» y ves 12.");
  // Con «Cualquiera» o un solo género no se ofrece cambiar el modo.
  // Con «Cualquiera» y varios, quitar un género nunca da más: no se ofrece y quedan lugares para los demás filtros (14 dic 2026).
  assert.deepEqual(rescueTries({ genres: ["terror", "comedia"], genres_mode: "any", decade: "1990", rating: "8" }).map((t) => t.button),
    ["Quitar «Los 90»", "Quitar «8 o más»"]);
  assert.deepEqual(rescueTries({ genres: ["terror"], genres_mode: "all" }).map((t) => t.button), ["Quitar «Terror»"]);
});

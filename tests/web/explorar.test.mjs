import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";
import { repeatedPicks, SECTION_TITLES, SECTIONS, sectionGroups, visibleCollections } from "../../orbital/web/js/components/showcase.js";
import { entryCount } from "../../orbital/web/js/components/list-entry.js";

// OE-A y NS-A (Fernando, 8 dic 2026): Explorar en el mismo orden en la TV y en el iPhone, y nunca la misma película dos
// veces en la pantalla. La batería común del motor (`explorar-sin-repetir.json`) la corren pytest, swift test y node.
const read = (path) => readFileSync(new URL(`../../${path}`, import.meta.url), "utf8");
const fixture = JSON.parse(read("tests/fixtures/motor/explorar-sin-repetir.json"));

test("la batería común: ninguna entrada repite una película de otra, ni lo visto, y cada una trae a lo más 6", () => {
  const picks = fixture.cases.filter((c) => c.input.fn === "explore_picks");
  assert.ok(picks.length >= 3);
  for (const c of picks) {
    const flat = c.expected.flat();
    assert.equal(flat.length, new Set(flat).size, c.name);
    assert.ok(!flat.some((id) => c.input.watched.includes(id)), c.name);
    assert.ok(c.expected.every((row) => row.length <= 6), c.name);
    c.expected.forEach((row, n) => assert.ok(row.every((id) => c.input.entries[n][1].includes(id)), c.name));
  }
});

test("NS-A: las de temporada rotan por turno; nunca la del turno anterior", () => {
  const dec = fixture.cases.filter((c) => c.input.fn === "pick_season" && c.name.startsWith("diciembre, turno"));
  assert.ok(dec.length >= 3);
  dec.slice(1).forEach((c, n) => assert.notDeepEqual(c.expected, dec[n].expected, c.name));
  assert.equal(new Set(dec.map((c) => c.expected[0])).size, 3, "las tres de diciembre salen");
});

test("OE-A y SG-E: Temporada, la saga, Para hoy, Descubre, el momento y Colecciones; igual en el iPhone", () => {
  assert.deepEqual(SECTIONS, ["season", "saga", "today", "discover", "moment", "collections"]);
  const items = [
    { id: "award:oscar", section: "collections" }, { id: "moment:x", section: "moment", picks: [] },
    { id: "canon:afi", section: "discover", picks: [] }, { id: "canon:hoy-animo-reir", section: "today", picks: [] },
    { id: "canon:navidad-100", section: "season", picks: [] },
  ];
  assert.deepEqual(visibleCollections(items).map((c) => c.id),
    ["canon:navidad-100", "canon:hoy-animo-reir", "canon:afi", "moment:x", "award:oscar"]);
  const swift = read("ios/App/Sources/Screens/ListsView.swift");
  const order = ["ExploreWeekly(section: .season)", "ExploreWeekly(section: .today)", "ExploreWeekly(section: .discover)", "HomeMoment(", "CollectionsCardLoader()"]
    .map((s) => swift.indexOf(s));
  assert.ok(order.every((n) => n >= 0), `faltan partes de OE-A en el iPhone: ${order}`);
  assert.deepEqual(order, [...order].sort((a, b) => a - b), "el iPhone no va en el orden de OE-A");
  // Fer, 14 y 15 dic 2026 («Quítalo también»): ni el iPhone ni la TV tienen «Ver todas las listas»; cada lista se abre desde su
  // encabezado. El servidor tampoco las manda.
  assert.ok(!swift.includes("AllListsLink"), "«Ver todas las listas» volvió a Explorar del iPhone");
  for (const f of ["orbital/web/js/components/showcase.js", "orbital/web/js/components/list-entry.js", "orbital/foryou/__init__.py"]) {
    assert.ok(!/Ver todas las listas"|"more": True|all-lists/.test(read(f)), `«Ver todas las listas» volvió a la TV (${f})`);
  }
});

test("una entrada da opciones, no conteo: se abre desde su encabezado con flecha y dice cuántas tiene, sin «Te faltan»", () => {
  assert.equal(entryCount({ total: 299 }), "299 películas");
  assert.equal(entryCount({ total: 14, unit: "capítulos" }), "14 capítulos");
  const web = read("orbital/web/js/components/list-entry.js");
  assert.ok(!/Te faltan/.test(web));
  // EX-5 (Fer, 15 dic 2026): en las dos el encabezado abre la lista (el nombre con su flecha y la cuenta en el dato gris), sin
  // el renglón «Ver la lista completa ›».
  const entry = read("ios/App/Sources/Design/ListEntry.swift");
  assert.ok(!entry.includes("Ver la lista completa") && entry.includes("withTitleChevron("), "el iPhone volvió al renglón «Ver la lista completa ›»");
  assert.ok(!web.includes("Ver la lista completa") && web.includes("list-entry__chevron") && web.includes("entryCount(c)"),
    "la TV volvió al renglón «Ver la lista completa ›» o perdió la flecha del encabezado");
  assert.match(read("orbital/web/js/components/showcase.js"), /closest\?\.\("\.list-entry__text"\)/, "con el mouse o el dedo, el encabezado abre la lista");
  assert.ok(!/Te faltan/.test(read("orbital/foryou/entries.py")), "el momento de Sight & Sound ya no cuenta");
});

// EX-1…EX-5 (Fer, 15 dic 2026: «vamos con tus sugerencias»), igual en la TV y en el iPhone.
test("EX-5: «Ver todo» es la flecha del título; nunca un renglón «Ver la lista completa ›» al pie (TV y iPhone)", () => {
  const tv = read("orbital/web/js/components/list-entry.js");
  assert.ok(!tv.includes("Ver la lista completa") && !tv.includes("list-entry__more"), "la TV volvió al renglón «Ver la lista completa ›»");
  assert.match(tv, /list-entry__chevron[\s\S]*ICONS\.chevron/, "la TV: la flecha de «Ver todo» junto al título");
  assert.match(tv, /\[c\.meta, [^\]]*entryCount\(c\)[^\]]*\]/, "la TV: la cuenta va en el dato gris, junto a la fuente");
  assert.match(tv, /opens && Number\(c\.total\) \? entryCount\(c\)/, "la TV: sin total conocido no hay cuenta, y el momento no lleva cuenta");
  assert.match(tv, /opens && h\("span", \{ class: "list-entry__chevron"/, "la TV: el momento no abre una lista, no lleva flecha");
  assert.ok(!read("orbital/web/styles/components/list-entry.css").includes("list-entry__more"), "CSS muerto del renglón viejo");
  const entry = read("ios/App/Sources/Design/ListEntry.swift");
  assert.ok(!entry.includes("Ver la lista completa") && entry.includes("ListOpenLink"), "el iPhone volvió al renglón «Ver la lista completa ›»");
});

test("EX-1 y EX-2: «Esta temporada» y «Según tu ánimo» (no «Para hoy»), con los mismos rótulos que el iPhone", () => {
  assert.equal(SECTION_TITLES.season, "Esta temporada");
  assert.equal(SECTION_TITLES.today, "Según tu ánimo");
  const strings = read("ios/App/Resources/Localizable.xcstrings");
  for (const label of [SECTION_TITLES.season, SECTION_TITLES.today]) assert.ok(strings.includes(`"${label}"`), `el iPhone no dice «${label}»`);
});

test("EX · el aire de Colecciones: una jerarquía fija de tokens (DS.Layout) y una parte vacía no deja su hueco", () => {
  const css = read("orbital/web/styles/components/showcase.css");
  assert.match(css, /\.showcase__grid \{[^}]*gap: var\(--layout-between-sections\)/, "entre partes: --layout-between-sections");
  assert.match(css, /\.showcase__group \{[^}]*gap: var\(--layout-title-to-content\)/, "del rótulo a lo suyo: --layout-title-to-content");
  assert.doesNotMatch(css, /\.showcase__section \{[^}]*margin: var/, "el rótulo no suma su margen al aire de la parte");
  const groups = sectionGroups([{ id: "a", section: "season" }, { id: "b", section: "today" }, { id: "c", section: "today" }, { id: "d", section: "collections" }]);
  assert.deepEqual(groups.map((g) => [g.section, g.title, g.items.length]),
    [["season", "Esta temporada", 1], ["today", "Según tu ánimo", 2], ["collections", "Colecciones", 1]]);
  assert.deepEqual(sectionGroups([]), [], "sin tarjetas, ninguna parte");
});

test("regla 16: una película repetida en la pantalla se detecta", () => {
  assert.deepEqual(repeatedPicks([{ picks: [{ meta_id: "tt1" }] }, { picks: [{ meta_id: "tt2" }] }]), []);
  assert.deepEqual(repeatedPicks([{ picks: [{ meta_id: "tt1" }] }, { picks: [{ meta_id: "tt1" }] }]), ["tt1"]);
});

test("regla 16: una parte de Explorar nunca queda vacía mientras alguna candidata traiga algo", () => {
  // Fer, 8 dic 2026: en diciembre no salía ninguna de Navidad. Temporada, Para hoy y Descubre eligen en el orden del motor
  // entre las que traen algo sin ver (`filled`): la que llegó vacía cede su lugar a la siguiente.
  const cases = fixture.cases.filter((c) => c.input.filled);
  assert.ok(cases.some((c) => c.input.fn === "pick_season") && cases.some((c) => c.input.fn === "pick_lists"));
  for (const c of cases) {
    const want = c.input.fn === "pick_season" ? 1 : c.input.count;
    assert.ok(c.expected.every((id) => c.input.filled.includes(id)), c.name);
    assert.equal(c.expected.length, Math.min(want, c.input.filled.length), c.name);
  }
  const swift = read("ios/OrbitalCore/Sources/OrbitalModels/RepisaModel.swift");
  assert.ok(swift.split("filled: filled").length - 1 >= 3, "el iPhone no usa `filled` en Temporada, Para hoy y Descubre");
  assert.ok(read("orbital/foryou/__init__.py").split("filled").length - 1 >= 4, "la TV no usa `filled`");
  assert.ok(!/prefix\(Self\.shown\)\)\)\n/.test(read("ios/App/Sources/Screens/HomeMoment.swift").split("func choose")[0]),
    "el momento recorta antes de quitar lo que ya enseña Explorar");
});


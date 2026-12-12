import assert from "node:assert/strict";
import test from "node:test";
import { comingCountdown, comingItem, comingWhen, keyOf, mediaRows } from "../../orbital/web/js/core/media-plan.js";
import { isGame, primaryLabel, remindAction } from "../../orbital/web/js/core/library.js";
import { footerHints } from "../../orbital/web/js/core/hints.js";
import { sagaName, sagaPartName, sagaParts, sagaPhrase } from "../../orbital/web/js/components/entradas.js";

// Las entradas de recomendación en la TV (EN2, EN3, EN5, EN6; plan del motor, 3 dic 2026).

test("DT-A quitado (Fernando, 3 dic 2026): ninguna entrada dice «termina a las…»", () => {
  for (const f of ["js/components/tiles.js", "js/components/entradas.js", "js/components/foryou-mosaic.js"]) assert.doesNotMatch(web(f), /endsAt|__ends/);
});

test("EN5 (3 dic 2026, como el iPhone): un estreno dice «12 dic · en 9 días»; con su IMDb, A abre su ficha y Y es la campana", () => {
  const item = comingItem({ tmdb_id: 7, title: "Odisea", image: "p", hero: "b", release: "2026-12-12", days: 9, reminded: false, meta_id: "tt1" });
  assert.equal(item.coming.when, "12 dic · en 9 días");
  assert.equal(comingWhen(5, "dic", 1), "5 dic · mañana");
  assert.equal(comingWhen(5, "dic", 0), "5 dic · hoy");
  assert.equal(item.coming.date, "sábado 12 de diciembre"); // sin la coma de toLocaleDateString
  assert.equal(comingCountdown(2), "En 2 días");
  assert.equal(comingCountdown(1), "Mañana");
  assert.equal(primaryLabel(item), "Ficha");
  assert.equal(remindAction(item), "Avísame");
  assert.equal(remindAction({ ...item, coming: { ...item.coming, reminded: true } }), "Quitar el aviso");
  assert.equal(isGame(item), false); // no dice «Sin jugar todavía»
  // Sin IMDb (TMDB no siempre lo tiene), A pide el aviso, como antes.
  const bare = comingItem({ tmdb_id: 8, title: "X", release: "2026-12-12", days: 9, reminded: false });
  assert.equal(primaryLabel(bare), "Avísame");
  // El pie dice la campana con Y (el único camino del mando a ella) y main.js la manda con Y, el clic o el dedo.
  const hints = footerHints({ select: "A", options: "Y", menu: "☰" }, { primary: "Ficha", remind: "Avísame", heroButtons: true });
  assert.ok(hints.some((x) => x.glyph === "Y" && x.label === "Avísame" && !x.offscreen));
  const main = web("js/main.js");
  assert.match(main, /if \(item\?\.source === "coming"\) return toggleComing\(item\); \/\/ EN5 \(3 dic 2026\): Y/);
  assert.match(main, /return item\.coming\.imdb \? openTitle\(item\) : toggleComing\(item\)/);
  // Póster (no paisaje) con la campana en su esquina.
  assert.doesNotMatch(web("js/components/shelf.js"), /ComingCard\(item, \{[^}]*wide: true/);
  assert.match(web("styles/components/entradas.css"), /\.coming__bell \{\s+position: absolute; right: var\(--inset-poster\); top: var\(--inset-poster\)/);
});

test("SG-B: la saga dice una frase tuya, limpia el «Colección» y enseña siempre la que sigue (con 2 o con 12)", () => {
  // La frase cuadra con las miniaturas: «Te quedaste en la primera» solo si la vista es la primera (con Saga.pick del
  // iPhone, la que sigue es la primera que falta: con la segunda vista y la primera pendiente, falta una).
  assert.equal(sagaPhrase({ total: 2, seen: 1, parts: [{ seen: true }, { seen: false }] }), "Te quedaste en la primera");
  assert.equal(sagaPhrase({ total: 2, seen: 1, parts: [{ seen: false }, { seen: true }] }), "Solo te falta una");
  assert.equal(sagaPhrase({ total: 3, seen: 1, parts: [{ seen: false }, { seen: true }, { seen: false }] }), "Te faltan 2");
  assert.equal(sagaPhrase({ total: 4, seen: 3, parts: [{ seen: true }] }), "Solo te falta una");
  assert.equal(sagaPhrase({ total: 12, seen: 5, parts: [{ seen: true }] }), "Te faltan 7");
  assert.equal(sagaName("Beetlejuice - Colección"), "Beetlejuice");
  assert.equal(sagaName("Dune: colección"), "Dune");
  // SG-B (4 dic 2026, f10d1fd1): todas las partes lado a lado, la que sigue marcada; sin botón, sin fondo y sin «1 de 2 vistas».
  const parts = Array.from({ length: 12 }, (_, i) => ({ imdb: `tt${i}`, title: `P${i}`, seen: i < 5 }));
  const shown = sagaParts({ name: "S", total: 12, seen: 5, next: parts[5], parts });
  assert.equal(shown.length, 12);
  assert.deepEqual(shown.map((p) => p.saga.next).indexOf(true), 5);
  const entradas = web("js/components/entradas.js");
  assert.doesNotMatch(entradas, /Ver la que sigue|vistas`|saga-cover/);
  // Bajo cada póster, solo el nombre propio de la parte (sin el de la saga, que va arriba).
  assert.equal(sagaPartName("Harry Potter y la piedra filosofal", "Harry Potter"), "La piedra filosofal");
  assert.equal(sagaPartName("El señor de los anillos: las dos torres", "El Señor de los Anillos"), "Las dos torres");
  assert.equal(sagaPartName("Beetlejuice, el Superfantasma", "Beetlejuice"), "El Superfantasma");
  assert.equal(sagaPartName("Dune: Parte dos", "Dune"), "Parte dos");
  assert.equal(sagaPartName("Dune", "Dune"), "Dune");
  assert.equal(sagaPartName("Beetlejuice Beetlejuice", "Beetlejuice"), "Beetlejuice Beetlejuice");
  assert.equal(sagaPartName("Alien: el octavo pasajero", "Depredador"), "Alien: el octavo pasajero");
  assert.deepEqual(shown.map((p) => p.saga.last), [...Array(11).fill(false), true]); // la línea termina en la última
});

test("las entradas ya no van en el Inicio (Fernando, 11 dic 2026): la saga y el momento viven en Colecciones", () => {
  const home = web("js/components/home.js");
  assert.doesNotMatch(home, /key: "(saga|moment)"/);
  assert.doesNotMatch(web("js/app/home-screen.js"), /api\.(moment|saga)\(/);
  assert.deepEqual(["saga", "moment"].map((s) => web("js/components/showcase.js").includes(`"${s}"`)), [true, true]);
});

test("MO-A: el marco de recuerdo lleva las líneas de tele vieja quietas", () => {
  const css = web("styles/components/art-frame.css");
  assert.match(css, /\.art-frame--keepsake \{[^}]*repeating-linear-gradient/);
  assert.doesNotMatch(css, /animation/); // Orbital tiene que ser ligero: el marco no se mueve
});

test("EN5: «Llega pronto» sale con los estrenos de la lista `coming` (sin IMDb) y no en «Series»", () => {
  const lists = [{ id: "coming", title: "Llega pronto" }];
  const items = { [keyOf("coming", null)]: [{ tmdb_id: 1, title: "A", release: "2026-12-10", days: 7, reminded: true }] };
  const row = mediaRows(lists, items).find((r) => r.id === "curated:coming");
  assert.equal(row.group, "coming");
  assert.equal(row.coming, true);
  assert.equal(row.items[0].coming.reminded, true);
  assert.equal(mediaRows(lists, items, { filter: "series" }).find((r) => r.id === "curated:coming"), undefined);
});

// Una sola manera de armar una fila (Fernando, 3 dic 2026), igual que el iPhone (docs/ios-interfaz.md).
import { readdirSync, readFileSync } from "node:fs";
const web = (path) => readFileSync(new URL(`../../orbital/web/${path}`, import.meta.url), "utf8");

test("EC-A: un solo estilo de encabezado: el capítulo se escribe como una fila, sin línea hasta la orilla", () => {
  assert.doesNotMatch(web("js/components/ui.js"), /section-head__rule/);
  assert.match(web("styles/components/ui.css"), /\.section-head__label \{[^}]*font-size: var\(--type-section\)/);
});

test("EN4 (Fernando, 3 dic 2026): todas las cifras del Top 10 iguales, en contorno con su neón; ninguna se rellena ni crece al enfocar", () => {
  const css = web("styles/components/card.css");
  assert.match(css, /text-shadow: 0 0 var\(--neon-near-blur\) color-mix\(in oklab, var\(--rank-color\) calc\(var\(--neon-near\) \* var\(--neon-idle\)\)/);
  assert.match(css, /color: transparent; -webkit-text-stroke: var\(--rank-outline\) var\(--rank-color\);/);
  assert.doesNotMatch(css, /:has\(\.is-focused\) \.card-ranked__number/); // ni relleno, ni más brillo, ni más grande
});

test("«Por lo que viste» vuelve a pósters (Fernando, 3 dic 2026: deshace el paisaje de EN2 en la TV)", () => {
  const shelf = web("js/components/shelf.js");
  // MT-B (11 dic 2026): en la tele las filas son panorámicas, pero «Porque viste» (row.stage) sigue en póster.
  // Y se decide por fila (todas con su fondo ancho), nunca por tarjeta (ronda 1: la fila mezclaba pósters y panorámicas).
  assert.match(shelf, /wide: !!row\.spotlight \|\| wideRow,/);
  assert.match(shelf, /const wideRow = tvLayout\(\) && [^;]*!row\.stage[^;]*row\.items\.every\(/);
  assert.doesNotMatch(shelf, /row\.stage && c >= row\.stage\.seeds/);
});

test("las filas no suben ni se mueven al aparecer por primera vez (Fernando, 3 dic 2026)", () => {
  assert.doesNotMatch(web("styles/components/shelf.css"), /shelf--intro|card-enter/);
  assert.doesNotMatch(web("js/components/shelf.js"), /shelf--intro/);
  assert.doesNotMatch(web("styles/components/home.css"), /\.home--intro \.(home__row-head|home__track|tile--console)/);
});

test("NM-A: una tarjeta ancha con su logo sobre el arte no repite el nombre debajo", () => {
  // `caption` (el nombre bajo la portada) nunca va en una ancha: el logo o el nombre ya van sobre el arte.
  assert.doesNotMatch(web("js/components/home.js"), /wide: true, [^}]*caption/);
  assert.doesNotMatch(web("js/components/shelf.js"), /wide: [^,}]*, [^}]*caption/);
});

test("TM-A: las tarjetas de contenido vienen en tres tamaños (póster, paisaje, destacado)", () => {
  const tokens = web("styles/tokens.css");
  for (const name of ["--card-poster", "--card-landscape", "--card-featured"]) assert.match(tokens, new RegExp(`${name}: [0-9.]+rem;`));
  assert.match(tokens, /--card-height: var\(--card-featured\);/);
  // Toda fila que cambia su alto usa uno de los tres. Las de esta lista todavía no: esperan qué tamaño les toca (registro de
  // paridad, TM-A). Solo puede encogerse.
  const PENDING = new Set([]);
  const dir = new URL("../../orbital/web/styles/components/", import.meta.url);
  for (const file of readdirSync(dir)) {
    for (const [, value] of web(`styles/components/${file}`).matchAll(/--card-height: ([^;]+);/g)) {
      if (PENDING.has(file) || file === "decide.css") continue; // Decide: excepción contada
      assert.match(value, /^var\(--card-(poster|landscape|featured|game)\)$/, `${file}: --card-height: ${value}`); // los juegos, aparte
    }
  }
});

// EX-M (Fernando, 11 dic 2026: «quiero que las nuevas entradas estén dentro de películas y series. Que explorar pase a ser
// mosaico y que solamente sea mosaico»).
test("EX-M: Explorar es solo el mosaico (sin la banda «Para esta noche» ni «Decide por mí»)", () => {
  const foryou = web("js/components/foryou.js");
  assert.doesNotMatch(foryou, /TonightBand|enterBand|leaveBand|bandBox|api\.tonight|"alt"|onDecide|label: "Decide por mí"|foryou__decide/);
  assert.doesNotMatch(web("styles/components/foryou.css"), /band|foryou__decide/);
  assert.doesNotMatch(web("js/components/foryou-mosaic.js"), /away/); // el foco ya no baja a otro lado
  assert.doesNotMatch(web("js/components/entradas.js"), /TonightBand|band__/);
  assert.doesNotMatch(web("styles/components/entradas.css"), /\.band/);
  assert.doesNotMatch(web("styles/tokens.css"), /--band-/);
  // Las palabras del ánimo siguen (ahora son el porqué de la fila).
  assert.match(web("js/components/entradas.js"), /tonight\?\.mood\?\.label \|\| "Lo que todos están viendo"/);
  // «Decide por mí» sigue a la mano desde Películas y series: su fila con la puerta y R3/D en cualquier sección.
  const main = web("js/main.js");
  assert.match(main, /id: "curated:decide", title: "¿No sabes qué ver\?"/);
  assert.match(main, /if \(action === "decide"\) \{/);
});

test("EX-M: Películas y series arma las filas de las entradas debajo de «¿No sabes qué ver?», con su grupo y sus impresiones", async () => {
  const main = web("js/main.js");
  assert.match(main, /\.\.\.decideRow\(\), \.\.\.entryRows\(\), \.\.\.mediaRows\(/);
  assert.match(main, /id: "curated:tonight", title: "Para esta noche", reason: tonightEyebrow\(tonight\), group: "tonight"/);
  assert.match(main, /id: "curated:saga", title: `Para terminar · \$\{sagaName\(saga\.name \|\| ""\)\}`, reason: sagaPhrase\(saga\), group: "saga"/);
  assert.match(main, /items: sagaParts\(saga\)/);
  assert.match(main, /id: "curated:moment", title: moment\.title, reason: moment\.eyebrow \|\| undefined, group: "moment"/);
  assert.match(main, /\(tonight\?\.items\?\.length \?\? 0\) >= 2/); // con menos de dos no sale, como la banda
  assert.match(main, /function entryRows\(\) \{\r?\n  if \(state\.online === false\) return \[\];/); // sin internet, no
  for (const entry of ["band", "saga", "moment"]) assert.match(main, new RegExp(`\\["curated:\\w+", "${entry}"\\]`)); // F0
  const { GROUPS, groupJump } = await import("../../orbital/web/js/core/media-plan.js");
  const ids = GROUPS.map((g) => g.id);
  assert.deepEqual(ids.slice(ids.indexOf("decide"), ids.indexOf("decide") + 4), ["decide", "tonight", "saga", "moment"]);
  assert.ok(GROUPS.find((g) => g.id === "moment").titled); // «Ir a…» dice el título de la semana
  const rows = [{ id: "a", group: "decide" }, { id: "curated:tonight", group: "tonight" }, { id: "curated:saga", group: "saga" }];
  assert.equal(groupJump(rows, 0, 1), 1); // RT: de «¿No sabes qué ver?» a «Para esta noche»
  assert.equal(groupJump(rows, 2, -1), 1);
});

test("ArtFrame: el marco toma los colores del arte, con un solo filo de dos tonos y brillo (4 dic 2026); quieto", () => {
  const css = web("styles/components/art-frame.css");
  assert.match(css, /conic-gradient\(var\(--frame-accent\), var\(--frame-tint\)/);
  assert.doesNotMatch(css, /::after|art-frame__corner/); // sin línea de galería ni marcas de esquina
  assert.match(css, /box-shadow: 0 0 var\(--art-frame-glow\)/);
  assert.doesNotMatch(css, /animation|@keyframes/); // Orbital ligera: nada se mueve solo
  assert.match(web("js/components/art-frame.js"), /artPalette\(art, tone\)/);
});

// QA 7 dic 2026: en «Lo nuevo de lo tuyo» el día nunca pasa del ancho de su póster; si uno de la fila no cabe, toda la fila va en
// la forma corta (shelf.js · shortDays), así nunca salen «9:00 p. m.» y «9 p. m.» o «Viernes 11» y «Mié 9» juntos.
test("la forma corta de un día: «Mié 9», «9 p. m.»; «Hoy» y «Mañana» igual", async () => {
  const { shortWhen } = await import("../../orbital/web/js/components/shelf.js");
  assert.equal(shortWhen("Miércoles 9"), "Mié 9");
  assert.equal(shortWhen("Viernes 11"), "Vie 11");
  assert.equal(shortWhen("Sábado 15"), "Sáb 15");
  assert.equal(shortWhen("9:00 p. m."), "9 p. m.");
  assert.equal(shortWhen("9:30 p. m."), "9:30 p. m.");
  assert.equal(shortWhen("Mañana"), "Mañana");
  assert.equal(shortWhen("Hoy"), "Hoy");
  const src = web("js/components/shelf.js");
  assert.match(src, /if \(!days\.some\(\(d\) => d\.clientWidth && d\.scrollWidth > d\.clientWidth \+ 1\)\) return;\s+for \(const d of days\)/); // toda la fila
});

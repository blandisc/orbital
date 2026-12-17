import assert from "node:assert/strict";
import test from "node:test";

const plan = () => import("../../orbital/web/js/core/media-plan.js");
const v = (id, kind, extra = {}) => ({ meta_id: id, kind, title: id, image: `p/${id}`, hero: `h/${id}`, ...extra });

const LISTS = [
  { id: "continue", title: "Seguir viendo" }, { id: "mylist", title: "Mi lista" },
  { id: "recs", title: "Recomendadas", split: true }, { id: "mine", title: "Tus series" }, { id: "watchlist", title: "Mi lista" },
  { id: "estrenos", title: "Próximos estrenos" }, { id: "list:7", title: "Animadas" },
  { id: "trend", title: "En tendencia", split: true }, { id: "popular", title: "Lo más popular", split: true },
  { id: "addon:x", title: "Anime de Kitsu" },
  { id: "chart:netflix", title: "Top 10 en Netflix", brand: "netflix", logo: "n.png", split: true },
  { id: "jw:hbo", title: "Tendencias en HBO Max", brand: "hbo", logo: "h.png", split: true },
  { id: "hbo", title: "HBO Max", brand: "hbo", source: "TMDB", split: true },
  { id: "disney", title: "Disney+", brand: "disney", source: "TMDB", logo: "d.png", split: true },
  { id: "because", title: "Porque viste Severance", seed: { meta_id: "tt1", kind: "series", title: "Severance", image: "p/tt1" } },
  { id: "fresh", title: "Nuevo en tus plataformas", split: true },
  { id: "award:oscar", title: "Óscar", meta: "Mejor película", collection: "award", kinds: ["movie"], statue: "/img/awards/oscar.png", tint: "gold", count: 26 },
  { id: "studio:41077", title: "A24", collection: "studio", kinds: ["movie"] },
  { id: "year:2025", title: "2025", collection: "year", split: true }, { id: "year:2024", title: "2024", collection: "year", split: true },
];

function items(keyOf) {
  const all = {};
  const put = (id, kind, list) => { all[keyOf(id, kind)] = list; };
  put("recs", "series", [v("a", "series")]); put("recs", "movie", [v("b", "movie")]);
  put("trend", "series", [v("c", "series")]); put("popular", "movie", [v("d", "movie")]);
  put("chart:netflix", "series", [v("n1", "series", { rank: 1 }), v("n2", "series", { rank: 2 }), v("n3", "series", { rank: 3 })]);
  put("jw:hbo", "series", [v("h1", "series", { rank: 1 })]);
  put("disney", "movie", [v("d1", "movie")]);
  put("because", null, [v("r1", "series")]);
  put("fresh", "series", [v("f1", "series")]);
  put("award:oscar", "movie", [v("o1", "movie", { award_year: 2025 })]);
  put("studio:41077", "movie", [v("s1", "movie")]);
  put("estrenos", null, [v("e1", "series", { day_label: "Hoy" })]);
  put("watchlist", null, [v("w1", "movie"), v("w2", "series")]);
  put("mylist", null, [v("m1", "series")]);
  put("addon:x", null, [v("k1", "series")]);
  return all;
}

test("Películas y series: arriba lo tuyo como el Inicio del iPhone (Porque viste, Top 10, Mi lista) y abajo las listas", async () => {
  const { mediaRows, keyOf } = await plan();
  const rows = mediaRows(LISTS, items(keyOf), { years: { "year:2025": [v("y1", "movie")] } });
  assert.deepEqual(rows.map((r) => r.id), ["curated:because", "curated:top10", "curated:mi-lista", "curated:recs", "curated:trend", "curated:popular", "curated:fresh",
    "curated:platforms", "curated:awards", "curated:studios", "curated:years", "curated:estrenos", "curated:lists-trakt", "curated:lists-addons"]);
  const byId = Object.fromEntries(rows.map((r) => [r.id, r]));
  // Sin «Seguir viendo» (main.js la pone arriba). Mi lista es tu watchlist de Trakt (3 dic 2026: sin Stremio, como el iPhone).
  assert.ok(!rows.some((r) => r.id === "curated:continue" || r.id === "curated:mylist"));
  assert.equal(byId["curated:mi-lista"].title, "Mi lista");
  // El Top 10 de Netflix: series por omisión, con la cifra grande (ranked).
  assert.equal(byId["curated:top10"].title, "Top 10 en Netflix · Series");
  assert.equal(byId["curated:top10"].ranked, true);
  assert.equal(byId["curated:lists-trakt"].title, "Listas de Trakt");
  assert.equal(byId["curated:lists-addons"].title, "De tus complementos"); // corte S4: sin decir Stremio
  assert.equal(byId["curated:popular"].seal, "trakt");
  // El sello de origen, como el iPhone: Trakt rojo, Orbital azul.
  assert.equal(byId["curated:recs"].seal, "trakt");
  assert.equal(byId["curated:fresh"].seal, "orbital");
  // Lo partido (Series · Películas) se intercala.
  assert.deepEqual(byId["curated:recs"].items.map((i) => i.meta_id), ["a", "b"]);
  // «Porque viste X» en escenario: primero lo que viste (aquí, una sola semilla) y luego lo relacionado.
  assert.deepEqual(byId["curated:because"].items.map((i) => i.meta_id), ["tt1", "r1"]);
  assert.equal(byId["curated:because"].stage.seeds, 1);
  assert.equal(byId["curated:because-seeds"], undefined);
  // Filas de tarjetas centradas, como el carrusel del iPhone.
  assert.deepEqual(rows.filter((r) => r.centered).map((r) => r.group), ["platforms", "awards", "studios", "years"]);
});

test("Tus plataformas: una tarjeta por marca con su top 3 en abanico; el ranking manda y TMDB solo si no hay", async () => {
  const { mediaRows, platformHubs, keyOf } = await plan();
  const hubs = platformHubs(LISTS);
  assert.deepEqual(hubs.map((h) => h.brand), ["netflix", "hbo", "disney"]);
  assert.deepEqual(hubs[1].rankings.map((r) => r.listId), ["jw:hbo", "jw:hbo"]); // HBO tiene tendencias: su TMDB sobra
  assert.deepEqual(hubs[2].rankings.map((r) => [r.listId, r.ranked]), [["disney", false], ["disney", false]]);
  assert.equal(hubs[0].rankings[0].label, "Top 10 · Series");
  // FR-5 A: las que marcaste en Ajustes › Cuentas › Tus plataformas van primero; las demás siguen en su orden (no se esconden).
  assert.deepEqual(platformHubs(LISTS, ["disney"]).map((h) => [h.brand, h.mine]), [["disney", true], ["netflix", false], ["hbo", false]]);
  assert.deepEqual(mediaRows(LISTS, items(keyOf), { platforms: ["hbo"] }).find((r) => r.id === "curated:platforms").items
    .map((c) => c.collection.brand).slice(0, 2), ["hbo", "netflix"]);
  const cards = mediaRows(LISTS, items(keyOf)).find((r) => r.id === "curated:platforms").items;
  const netflix = cards.find((c) => c.collection.brand === "netflix");
  assert.deepEqual(netflix.collection.posters, ["p/n1", "p/n2", "p/n3"]);
  assert.equal(netflix.title, "Netflix");
  assert.equal(netflix.hero, "h/n1"); // el héroe de arriba enseña su N.º 1
  // Sin fondo ancho, el héroe no finge uno con el póster: el fondo de la pantalla lo pone como póster (no recortado).
  const all = items(keyOf);
  all[keyOf("chart:netflix", "series")] = [v("n1", "series", { rank: 1, hero: undefined })];
  const bare = mediaRows(LISTS, all).find((r) => r.id === "curated:platforms").items.find((c) => c.collection.brand === "netflix");
  assert.equal(bare.hero, null);
  assert.equal(bare.image, "p/n1");
});

test("premios, estudios, años y listas son tarjetas con lo que dice el iPhone", async () => {
  const { mediaRows, keyOf } = await plan();
  const rows = Object.fromEntries(mediaRows(LISTS, items(keyOf), { years: { "year:2025": [v("y1", "movie"), v("y2", "movie")] } }).map((r) => [r.id, r]));
  const oscar = rows["curated:awards"].items[0].collection;
  assert.equal(oscar.type, "award");
  assert.equal(oscar.statue, "/img/awards/oscar.png");
  assert.equal(oscar.tint, "gold");
  assert.equal(oscar.detail, "Mejor película");
  assert.equal(rows["curated:studios"].items[0].collection.type, "studio");
  // Un año sin pedir todavía también sale (se piden al acercarte), con sus pósters cuando llegan.
  assert.deepEqual(rows["curated:years"].items.map((c) => [c.title, c.collection.posters.length]), [["2025", 2], ["2024", 0]]);
  assert.equal(rows["curated:lists-trakt"].items[0].title, "Mi lista"); // primero, como el iPhone (aunque llegue después)
  const watchlist = rows["curated:lists-trakt"].items[0].collection;
  assert.deepEqual([watchlist.type, watchlist.source, watchlist.count, watchlist.posters.length], ["list", "trakt", 2, 2]);
  // Lo de tus complementos (sin Mi lista de Stremio desde el 3 dic 2026): con su sello de complemento.
  assert.deepEqual(rows["curated:lists-addons"].items.map((c) => [c.collection.name, c.collection.source]), [["Anime de Kitsu", "addon"]]);
});

test("☰ › Mostrar: con Series o Películas cada fila trae solo eso", async () => {
  const { mediaRows, keyOf } = await plan();
  const rows = Object.fromEntries(mediaRows(LISTS, items(keyOf), { filter: "movie" }).map((r) => [r.id, r]));
  assert.deepEqual(rows["curated:recs"].items.map((i) => i.meta_id), ["b"]);
  assert.equal(rows["curated:trend"], undefined); // solo traía series
  assert.equal(rows["curated:because"], undefined);
  // Una plataforma enseña su ranking de películas.
  assert.equal(rows["curated:platforms"].items.find((c) => c.collection.brand === "disney").collection.detail, "Lo más popular · Películas");
});

test("qué se pide: lo partido de los dos tipos, sin juegos ni Seguir viendo, y los años después", async () => {
  const { fetchPlan } = await plan();
  const wanted = fetchPlan([...LISTS, { id: "mygames", group: "games" }]);
  assert.ok(wanted.some((w) => w.id === "recs" && w.kind === "series") && wanted.some((w) => w.id === "recs" && w.kind === "movie"));
  assert.ok(wanted.some((w) => w.id === "award:oscar" && w.kind === "movie"));
  assert.ok(!wanted.some((w) => w.id === "continue" || w.id === "mygames" || w.id.startsWith("year:")));
});

test("LT/RT pasan de grupo en grupo", async () => {
  const { groupJump } = await plan();
  const rows = [{ group: "spotlight" }, { group: "general" }, { group: "general" }, { group: "platforms" }, { id: "media" }];
  assert.equal(groupJump(rows, 0, 1), 1);
  assert.equal(groupJump(rows, 1, 1), 3);
  assert.equal(groupJump(rows, 2, -1), 0); // al principio del grupo anterior
  assert.equal(groupJump(rows, 3, -1), 1);
  assert.equal(groupJump(rows, 4, 1), null);
  assert.equal(groupJump(rows, 0, -1), null);
});

test("filas centradas: la enfocada al centro, sin hueco a la izquierda ni pasarse del final", async () => {
  const { centeredOffset } = await import("../../orbital/web/js/core/library.js");
  const widths = Array(8).fill(100);
  assert.equal(centeredOffset(widths, 0, { gap: 10, visible: 400 }), 0); // la primera, pegada a la izquierda
  // En medio: el arranque de tarjeta más cerca del centro ideal (290): la de 330; nunca una tarjeta cortada a la izquierda.
  assert.equal(centeredOffset(widths, 4, { gap: 10, visible: 400 }), 330);
  assert.equal(centeredOffset(widths, 7, { gap: 10, visible: 400 }), 550); // la última: entera y con la fila arrancando en una tarjeta
  for (let c = 0; c < 8; c++) {
    const x = centeredOffset(widths, c, { gap: 10, visible: 400 });
    assert.equal(x % 110, 0, `la fila arranca en una tarjeta (enfocada ${c})`);
    assert.ok(c * 110 >= x && c * 110 + 100 <= x + 400, `la enfocada ${c} se ve entera`);
  }
  assert.equal(centeredOffset([100, 100], 1, { gap: 10, visible: 400 }), 0); // si caben todas, no se mueve
});

test("una fila no repite su nombre en cada título: en «En tendencia», sin «En tendencia» encima", async () => {
  const { curatedItem } = await import("../../orbital/web/js/core/curation.js");
  const it = { kind: "series", meta_id: "tt1", title: "Dark", why: "En tendencia" };
  assert.equal(curatedItem(it, { rowTitle: "En tendencia" }).extra.eyebrow, undefined);
  assert.equal(curatedItem(it, { rowTitle: "Recomendadas" }).extra.eyebrow, "En tendencia");
  assert.equal(curatedItem(it).extra.eyebrow, "En tendencia");
});

test("«Porque viste» en escenario: una fila con tus títulos al principio y lo relacionado con el elegido después", async () => {
  const { becauseSeed, mediaRows } = await import("../../orbital/web/js/core/media-plan.js");
  const s = (id, title) => ({ meta_id: id, kind: "series", title, image: `p/${id}` });
  const because = { id: "because", title: "Porque viste Severance", seed: s("tt1", "Severance"), seeds: [s("tt1", "Severance"), s("tt2", "The Bear"), s("tt3", "Dark")] };
  assert.equal(becauseSeed(because).listId, "because");
  assert.equal(becauseSeed(because, "tt2").listId, "because:tt2");
  assert.equal(becauseSeed(because, "tt9").listId, "because"); // ya no está entre tus títulos: el de hoy
  const items = { "because:": [{ meta_id: "r1", kind: "series", title: "Hoy" }], "because:tt2:": [{ meta_id: "r2", kind: "series", title: "Hacks" }] };
  const [row] = mediaRows([because], items, { becauseChoice: "tt2" });
  assert.equal(row.title, "Porque viste The Bear");
  assert.deepEqual([row.stage.title, row.stage.seeds], ["The Bear", 3]);
  assert.deepEqual(row.items.slice(0, 3).map((x) => [x.seed, x.chosen]), [["tt1", false], ["tt2", true], ["tt3", false]]);
  assert.ok(row.items[0].hero.includes("/background/")); // el fondo de la serie, no su póster flotando en el destacado
  assert.deepEqual(row.items.slice(3).map((x) => x.meta_id), ["r2"]);
  assert.equal(mediaRows([because], items)[0].items[3].meta_id, "r1");
});

test("«Porque viste»: tus títulos llevan su logo (el héroe no los pone en texto plano) y LT/RT saltan entre tus títulos y lo sugerido", async () => {
  const { mediaRows, stageJump, stageSide } = await import("../../orbital/web/js/core/media-plan.js");
  const s = (id, title) => ({ meta_id: id, kind: "series", title, image: `p/${id}` });
  const because = { id: "because", title: "Porque viste Severance", seed: s("tt1", "Severance"), seeds: [s("tt1", "Severance"), s("tt2", "The Bear"), s("tt3", "Dark")] };
  const items = { "because:tt2:": [{ meta_id: "r1", kind: "series", title: "Hoy" }, { meta_id: "r2", kind: "movie", title: "Otra" }] };
  const [row] = mediaRows([because], items, { becauseChoice: "tt2" });
  assert.ok(row.items.slice(0, 3).every((x) => x.extra.logo.includes("/logo/") && x.extra.logo.includes(x.meta_id)));
  assert.equal(row.stage.meta_id, "tt2"); // el escenario también enseña el logo del elegido
  // Dónde estás: tus títulos (columnas 0–2) o lo sugerido (3 en adelante).
  assert.deepEqual([0, 2, 3, 4].map((c) => stageSide(row, c)), ["seeds", "seeds", "related", "related"]);
  // RT: de tus títulos, a la primera sugerida; ya del lado de las sugeridas, null (toca pasar de grupo).
  assert.equal(stageJump(row, 0, 1), 3);
  assert.equal(stageJump(row, 2, 1), 3);
  assert.equal(stageJump(row, 3, 1), null);
  // LT: de lo sugerido, de vuelta al título elegido (tt2, columna 1); ya en tus títulos, null.
  assert.equal(stageJump(row, 4, -1), 1);
  assert.equal(stageJump(row, 1, -1), null);
  // Sin sugeridas, o en otra fila, no hay a dónde saltar.
  assert.equal(stageSide({ stage: { seeds: 1 }, items: [{}] }, 0), null);
  assert.equal(stageJump({ id: "curated:trend", items: [{}, {}] }, 0, 1), null);
});

test("Mejor calificadas por género y Temporadas van junto a Estudios y Tus plataformas", async () => {
  const { mediaRows, fetchPlan, keyOf, GROUPS } = await plan();
  const lists = [...LISTS,
    { id: "genre:accion", title: "Acción", headline: "Lo mejor de Acción en 2026", meta: "Las mejor calificadas del año", collection: "genre", kinds: ["movie", "series"] },
    { id: "genre:terror", title: "Terror", collection: "genre", kinds: ["movie", "series"] },
    { id: "season:halloween", title: "Halloween", meta: "Sustos, brujas y calabazas", collection: "season", kinds: ["movie", "series"] },
    { id: "season:navidad", title: "Navidad", meta: "Para ver en familia", collection: "season", kinds: ["movie", "series"] },
  ];
  const got = items(keyOf);
  got[keyOf("genre:accion", "movie")] = [v("g1", "movie"), v("g2", "series"), v("g3", "movie"), v("g4", "movie")];
  got[keyOf("genre:terror", "movie")] = [v("t1", "movie")];
  got[keyOf("season:halloween", "movie")] = [v("h1", "series"), v("h2", "movie"), v("h3", "movie")];
  got[keyOf("season:navidad", "movie")] = [v("n1", "movie")];
  const rows = mediaRows(lists, got, { years: { "year:2025": [v("y1", "movie")] } });
  const ids = rows.map((r) => r.id);
  assert.deepEqual(ids.filter((id) => ["curated:platforms", "curated:awards", "curated:studios", "curated:genre-top", "curated:seasons", "curated:years"].includes(id)),
    ["curated:platforms", "curated:awards", "curated:studios", "curated:genre-top", "curated:seasons", "curated:years"]);
  const genre = rows.find((r) => r.id === "curated:genre-top");
  assert.equal(genre.title, "Mejor calificadas por género");
  assert.equal(genre.centered, true);
  assert.deepEqual(genre.items.map((c) => c.title), ["Acción", "Terror"]);
  const accion = genre.items[0];
  assert.equal(accion.collection.type, "genre");
  assert.deepEqual(accion.collection.posters, ["p/g1", "p/g2", "p/g3"]);
  assert.equal(accion.extra.eyebrow, "Género");
  assert.equal(accion.hero, "h/g1");
  assert.equal(accion.collection.list.headline, "Lo mejor de Acción en 2026");
  const seasons = rows.find((r) => r.id === "curated:seasons");
  assert.equal(seasons.title, "Temporadas");
  assert.equal(seasons.centered, true);
  assert.deepEqual(seasons.items.map((c) => [c.title, c.extra.eyebrow, c.collection.type]), [
    ["Halloween", "Temporada", "season"], ["Navidad", "Temporada", "season"]]);
  // Sin pósters el estante no sale (sin clave de TMDB esas listas ni siquiera llegan).
  assert.equal(mediaRows([{ id: "genre:accion", title: "Acción", collection: "genre" }], {}).find((r) => r.group === "genre-top"), undefined);
  const wanted = fetchPlan(lists);
  assert.deepEqual(wanted.filter((w) => w.id === "genre:accion"), [{ id: "genre:accion", kind: "movie" }]);
  assert.ok(wanted.some((w) => w.id === "season:halloween" && w.kind === "movie"));
  const groups = GROUPS.map((g) => g.id);
  assert.deepEqual(groups.slice(groups.indexOf("studios"), groups.indexOf("years") + 1), ["studios", "genre-top", "seasons", "years"]);
});

test("Lo nuevo de lo tuyo: una línea de tiempo como el iPhone (lo que salió, hoy y lo que viene), abre en hoy", async () => {
  const { mediaRows, keyOf, latestItem } = await plan();
  const all = {};
  const ep = (id, day, extra) => ({ meta_id: id, kind: "series", title: id, day, day_label: extra.label, episode_label: "T1 E2", ...extra });
  all[keyOf("nuevo", null)] = [ep("luego", "2026-10-18", { label: "Domingo 18" }), ep("pasado-lejos", "2026-10-09", { label: "Viernes 9", released: true }),
    ep("hoy", "2026-10-15", { label: "Hoy", today: true }), ep("ayer", "2026-10-14", { label: "Ayer", released: true })];
  const row = mediaRows([{ id: "nuevo", title: "Lo nuevo de lo tuyo" }], all).find((r) => r.id === "curated:nuevo");
  assert.deepEqual(row.items.map((i) => i.meta_id), ["pasado-lejos", "ayer", "hoy", "luego"]);
  assert.equal(row.startAt, 2); // abre en lo de hoy; lo de antes queda a la izquierda
  assert.equal(row.timeline, true);
  assert.equal(row.seal, undefined); // Trakt va en el porqué, no como logo junto al título
  assert.match(row.reason, /de tus series en Trakt/);
  assert.deepEqual(row.items.map((i) => [i.when_label, !!i.airsToday, !!i.soon]), [["Viernes 9", false, false], ["Ayer", false, false],
    ["Hoy", true, false], ["Domingo 18", false, true]]);
  // 6 dic 2026: lo de hoy no lleva el listón «Nuevo» (la marca «Hoy» de la línea ya lo dice) ni «en 3 días» encima del arte.
  assert.ok(row.items.every((i) => !i.fresh && !("left" in i)));
  // Una vez cada serie: su último episodio ya disponible; si no tiene, el próximo.
  all[keyOf("nuevo", null)].push(ep("hoy", "2026-10-22", { label: "Jueves 22" }), ep("luego", "2026-10-25", { label: "Domingo 25" }),
    ep("ayer", "2026-10-11", { label: "Domingo 11", released: true }));
  const once = mediaRows([{ id: "nuevo", title: "Lo nuevo de lo tuyo" }], all).find((r) => r.id === "curated:nuevo");
  assert.deepEqual(once.items.map((i) => [i.meta_id, i.when_label]), [["pasado-lejos", "Viernes 9"], ["ayer", "Ayer"], ["hoy", "Hoy"], ["luego", "Domingo 18"]]);
  // NU-7: el destacado dice el episodio y cuándo.
  assert.equal(latestItem(ep("x", "2026-10-18", { label: "Domingo 18", time: "9:00 p. m." }), "2026-10-15").extra.eyebrow, "Sale el domingo 18 a las 9:00 p. m.");
  assert.equal(latestItem(ep("x", "2026-10-14", { label: "Ayer", released: true }), "2026-10-15").extra.eyebrow, "Salió ayer");
  assert.equal(latestItem(ep("x", "2026-10-15", { label: "Hoy", today: true, time: "Desde la madrugada" }), "2026-10-15").extra.eyebrow, "Sale hoy");
  assert.equal(row.group, "nuevo");
  // I13 (como el iPhone): lo de hoy dice su hora, no «Hoy» otra vez (ya lo dice la marca); de madrugada, «Hoy».
  assert.equal(latestItem(ep("x", "2026-10-15", { label: "Hoy", today: true, time: "9:00 p. m." }), "2026-10-15").when_label, "9:00 p. m.");
  assert.equal(latestItem(ep("x", "2026-10-15", { label: "Hoy", today: true, time: "Desde la madrugada" }), "2026-10-15").when_label, "Hoy");
});

test("cada fila abre con algo nuevo: lo que ya abrió una fila de arriba baja al final; el Top 10 no se toca (iPhone 849ee548)", async () => {
  const { freshRows, FRESH_LEAD } = await plan();
  const it = (id) => ({ meta_id: id });
  const ids = (r) => r.items.map((i) => i.meta_id);
  const lead = Array.from({ length: FRESH_LEAD }, (_, n) => `a${n}`);
  const rows = freshRows([
    { id: "trend", items: [...lead, "x"].map(it) },
    { id: "top10", ranked: true, items: ["a0", "y"].map(it) },
    { id: "popular", items: ["a0", "b", "a1", "c"].map(it) },
    { id: "critics", items: ["b", "d"].map(it) },
  ]);
  assert.deepEqual(ids(rows[0]), [...lead, "x"]);
  assert.deepEqual(ids(rows[1]), ["a0", "y"]);
  assert.deepEqual(ids(rows[2]), ["b", "c", "a0", "a1"]);
  assert.deepEqual(ids(rows[3]), ["d", "b"]);
});

test("T10-1 B: el Top 10 nunca se renumera; un puesto sin póster lleva su nombre y A lo busca", async () => {
  const { mediaRows, keyOf } = await plan();
  const all = items(keyOf);
  all[keyOf("chart:netflix", "series")] = [v("n1", "series", { rank: 1 }), v("n2", "series", { rank: 2 }), v("n3", "series", { rank: 3 }),
    v("n5", "series", { rank: 5 })];
  const gaps = { [keyOf("chart:netflix", "series")]: [{ rank: 4, title: "Monstruo: La historia de Ed Gein" }, { rank: 2, title: "Repetido" }] };
  const row = mediaRows(LISTS, all, { gaps }).find((r) => r.id === "curated:top10");
  assert.deepEqual(row.items.map((i) => i.rank), [1, 2, 3, 4, 5]); // el 2 ya tiene póster: su hueco no entra
  const hole = row.items[3];
  assert.equal(hole.title, "Monstruo: La historia de Ed Gein");
  assert.equal(hole.source, "search"); // A, el clic o el dedo: lo busca (launching.js · gameMenu)
  assert.equal(hole.query, "Monstruo: La historia de Ed Gein");
  assert.equal(hole.image, undefined); // sin póster: la tarjeta con su nombre
  const art = "https://dnm.nflximg.net/monstruo.jpg";
  gaps[keyOf("chart:netflix", "series")][0].poster = art;
  const backed = mediaRows(LISTS, all, { gaps }).find((r) => r.id === "curated:top10").items[3];
  assert.equal(backed.image, art);
  assert.equal(backed.query, hole.query);
  // Sin huecos, la fila es la de siempre.
  assert.deepEqual(mediaRows(LISTS, items(keyOf)).find((r) => r.id === "curated:top10").items.map((i) => i.rank), [1, 2, 3]);
});

test("T10-1 B: en Opciones, un puesto sin póster también busca su nombre", async () => {
  const { gameMenu } = await import("../../orbital/web/js/core/menus.js");
  const { rankGapItem } = await import("../../orbital/web/js/core/curation.js");
  const { primaryLabel, isGame } = await import("../../orbital/web/js/core/library.js");
  const hole = rankGapItem({ rank: 7, title: "Salish's 12 Games of Christmas" });
  assert.deepEqual(gameMenu(hole).options.map((o) => o.command), [{ type: "search", query: "Salish's 12 Games of Christmas" }]);
  assert.equal(primaryLabel(hole), "Buscar");
  assert.equal(isGame(hole), false); // el destacado no dice «Sin jugar todavía»
});

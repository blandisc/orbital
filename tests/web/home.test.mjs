import assert from "node:assert/strict";
import test from "node:test";
import { buildHome, kicker, stageKind, systemColor, thumbOf } from "../../orbital/web/js/core/home.js";

const game = (id, system, last = 0, extra = {}) => ({ id, title: id, source: system, system, category: "emulators", last_played: last, ...extra });
const show = { id: "stremio:tt1", title: "The Simpsons", source: "stremio", category: "continue", progress: .5, extra: { kind: "series" } };

const rows = [
  { id: "jump", items: [show, game("mario", "switch", 50), game("pikmin", "gc", 40), game("a", "gba", 30), game("b", "psp", 20), game("c", "wii", 10)] },
  { id: "favorites", items: [game("zelda", "switch")] },
  { id: "emulators:switch", title: "Nintendo Switch", items: [game("mario", "switch", 50), game("zelda", "switch", 0, { new: true })] },
  { id: "emulators:gamecube", title: "Nintendo GameCube", items: [game("pikmin", "gc", 40)] },
  { id: "steam", title: "Steam", items: [{ id: "steam:1", title: "Hades", source: "steam", image: "/a.jpg", last_played: 60 }] },
  { id: "movies", items: [] },
];

test("destacado, cuatro tarjetas y lo que queda a medias", () => {
  const home = buildHome(rows);
  assert.equal(home.feature.id, "stremio:tt1");
  assert.deepEqual(home.cards.map((c) => c.id), ["mario", "pikmin", "a", "b"]);
  assert.equal(home.pending, 6);
});

test("el episodio a medias le gana el destacado al juego que abriste después", () => {
  const now = 1_000_000_000_000;
  const watched = { ...show, last_played: now / 1000 - 3600 };
  const jump = [{ id: "jump", items: [game("halo", "steam", now / 1000), watched] }];
  assert.equal(buildHome(jump, { now }).feature.id, "stremio:tt1");
  assert.deepEqual(buildHome(jump, { now }).cards.map((c) => c.id), ["halo"]);
  const old = [{ id: "jump", items: [game("halo", "steam", now / 1000), { ...show, last_played: now / 1000 - 5 * 86400 }] }];
  assert.equal(buildHome(old, { now }).feature.id, "halo"); // dejado hace días: ya no
});

test("pero no le gana a lo que viste después: lo último que viste va a la izquierda (Fernando, 11 dic 2026)", () => {
  const now = 1_000_000_000_000;
  const ted = { id: "stremio:tt2", title: "Ted", source: "stremio", category: "continue", progress: null, subtitle: "Sigue: T1 E2",
    last_played: now / 1000 - 1800, extra: { kind: "series" } };
  const simpsons = { ...show, last_played: now / 1000 - 18 * 3600 };
  const jump = [{ id: "jump", items: [game("halo", "steam", now / 1000), ted, simpsons] }];
  assert.equal(buildHome(jump, { now }).feature.id, "halo");
  assert.deepEqual(buildHome(jump, { now }).cards.map((c) => c.id).slice(0, 2), ["stremio:tt2", "stremio:tt1"]);
});

test("lo abierto ahora va al destacado", () => {
  assert.equal(buildHome(rows, { runningId: "pikmin" }).feature.id, "pikmin");
});

test("consolas: la última usada primero, con su foto, cuántos juegos y los nuevos", () => {
  const { consoles, games } = buildHome(rows);
  assert.deepEqual(consoles.map((c) => c.name), ["Steam", "Switch", "GameCube"]);
  const sw = consoles[1];
  assert.equal(sw.photo, "img/consoles/switch.webp");
  assert.equal(consoles[0].photo, "img/consoles/steam.svg"); // Steam: su logotipo
  assert.equal(consoles[0].logo, true);
  assert.equal(sw.count, 2);
  assert.equal(sw.fresh, 1);
  assert.equal(sw.last.id, "mario");
  assert.equal(consoles[0].cover, "/a.jpg");
  assert.equal(games, 4);
});

test("sin nada a medias, tus favoritos ocupan el destacado", () => {
  const home = buildHome([{ id: "jump", items: [] }, { id: "favorites", items: [game("zelda", "switch")] }]);
  assert.equal(home.feature.id, "zelda");
  assert.equal(home.pending, 0);
});

test("textos: tipo de cada tile y color de su consola", () => {
  assert.equal(kicker(show), "Serie");
  assert.equal(kicker(game("x", "gba")), "GBA");
  assert.equal(systemColor("switch"), "var(--system-switch, var(--system-default))");
  assert.equal(systemColor("x;}"), "var(--system-default, var(--system-default))");
});

test("Inicio: la miniatura de cada renglón y el estuche del destacado", () => {
  const steam = { id: "steam:1313140", title: "Cult of the Lamb", hero: "/h.jpg", image: "/c.jpg" };
  assert.deepEqual(thumbOf(steam), { kind: "art", src: "https://cdn.cloudflare.steamstatic.com/steam/apps/1313140/capsule_616x353.jpg", fallback: "/h.jpg" });
  const gba = { id: "emu:gba:1", title: "Pokémon", hero: "/t.png", image: "/box.png", extra: { hero_lowres: true } };
  assert.equal(thumbOf(gba).kind, "crop");
  assert.equal(stageKind(gba), "case"); // solo hay caja: estuche
  const fanart = { ...gba, extra: {} };
  assert.equal(stageKind(fanart), "art");
  assert.equal(thumbOf(fanart).src, "/t.png");
  const bare = { id: "emu:gba:2", title: "Sin arte", hero: "/p.jpg", image: "/p2.jpg", extra: { placeholder_hero: true, placeholder_cover: true } };
  assert.equal(thumbOf(bare).kind, "console");
  assert.equal(stageKind(bare), "art");
});

test("GeForce NOW con arte de Steam también usa la cápsula de la tienda", () => {
  const halo = { id: "gfn:18114511", title: "Halo", hero: "https://cdn.cloudflare.steamstatic.com/steam/apps/976730/library_hero.jpg",
    image: "https://cdn.cloudflare.steamstatic.com/steam/apps/976730/library_600x900.jpg" };
  assert.equal(thumbOf(halo).src, "https://cdn.cloudflare.steamstatic.com/steam/apps/976730/capsule_616x353.jpg");
  assert.equal(thumbOf({ id: "gfn:1", title: "Sin Steam", hero: "/h.jpg" }).src, "/h.jpg");
});

test("el destacado lleva rótulo como el iPhone: «Seguir viendo», «Seguir jugando» o el porqué de su lista", async () => {
  const { eyebrowOf } = await import("../../orbital/web/js/components/tiles.js");
  const series = { id: "cinemeta:series:tt1", source: "cinemeta" };
  assert.equal(eyebrowOf({ ...series, progress: .4 }), "Seguir viendo");
  // R2: el episodio que toca de lo que sigues en Trakt (Seguir viendo, sin avance) también es «Seguir viendo».
  assert.equal(eyebrowOf({ id: "stremio:tt9", source: "stremio", category: "continue", subtitle: "Sigue: T1 E3",
    extra: { kind: "series", eyebrow: "Serie · T1 E3" } }), "Seguir viendo");
  assert.equal(eyebrowOf({ id: "cinemeta:movie:tt2", source: "cinemeta", progress: 0 }), null);
  const game = { id: "g", system: "steam", category: "games", last_played: Date.now() / 1000 };
  assert.equal(eyebrowOf(game), "Seguir jugando");
  assert.equal(eyebrowOf(game, "g"), null); // abierto: su botón ya dice «Volver al juego»
  assert.equal(eyebrowOf({ id: "a", category: "apps", last_played: 1 }), null);
});

test("R2: una serie de Mi lista que nunca empezaste dice «En Mi lista» y «Serie · 2008», sin «Sigue» ni el tipo dos veces", async () => {
  const { eyebrowOf, detailOf } = await import("../../orbital/web/js/components/tiles.js");
  const { curatedItem } = await import("../../orbital/web/js/core/curation.js");
  const { kicker } = await import("../../orbital/web/js/core/home.js");
  const bb = curatedItem({ meta_id: "tt0903747", kind: "series", title: "Breaking Bad", year: 2008, why: "En Mi lista" }, { rowTitle: "Mi lista" });
  assert.equal(eyebrowOf(bb), "En Mi lista");
  assert.equal([kicker(bb), detailOf(bb)].filter(Boolean).join(" · "), "Serie · 2008");
  // Sin año: solo el tipo, una vez.
  const noYear = curatedItem({ meta_id: "tt1", kind: "series", title: "X", why: "En Mi lista" }, { rowTitle: "Mi lista" });
  assert.equal([kicker(noYear), detailOf(noYear)].filter(Boolean).join(" · "), "Serie");
  // Un dato nunca llega a la etiqueta de arriba, aunque venga en `eyebrow`.
  assert.equal(eyebrowOf({ ...bb, extra: { ...bb.extra, eyebrow: "Serie · T1 E3" } }), null);
  // El episodio que toca: arriba el porqué, abajo solo «T1 E3».
  const next = { id: "stremio:tt9", source: "stremio", category: "continue", subtitle: "Sigue: T1 E3", extra: { kind: "series" } };
  assert.equal([kicker(next), detailOf(next)].join(" · "), "Serie · T1 E3");
});

test("R2: la etiqueta de arriba solo deja pasar porqués (reasonOnly)", async () => {
  const { withoutRank } = await import("../../orbital/web/js/core/format.js");
  assert.equal(withoutRank("N.º 3 en Netflix"), null);
  assert.equal(withoutRank("En tendencia"), "En tendencia");
  const { reasonOnly } = await import("../../orbital/web/js/core/format.js");
  for (const why of ["Seguir viendo", "En Mi lista", "En tendencia", "Lo que pediste", "Sale hoy · 19:00", "Lo jugaste hace 3 h · 48 h en total"]) {
    assert.equal(reasonOnly(why), why);
  }
  // TV más ligera (30 nov 2026): el puesto en una plataforma ya no es un porqué en ningún lado.
  for (const data of ["N.º 1 en Netflix", "N.º 3 · en Disney+", "Serie · T1 E3 · Episodio 3", "Película", "2008", "2005–2013", "T2 E7", "quedan 20 min", "Sigue: T1 E3", "", null]) {
    assert.equal(reasonOnly(data), null, data);
  }
});

test("la columna de la derecha dice qué es y no repite el destacado", async () => {
  const { buildHome, queueTitle } = await import("../../orbital/web/js/core/home.js");
  const video = (id, title) => ({ id, title, source: "cinemeta", progress: .5, last_played: Date.now() / 1000 });
  const game = (id, title) => ({ id, title, system: "steam", category: "games", last_played: Date.now() / 1000 });
  assert.equal(queueTitle([video("a", "A"), game("g", "G")]), "Continuar"); // con juegos: «Seguir viendo» no se lee bien
  assert.equal(queueTitle([video("a", "A")]), "Seguir viendo"); // solo video: como el iPhone
  // La serie a medias y su siguiente episodio son la misma: no sale dos veces (ni junto al destacado).
  const home = buildHome([{ id: "jump", items: [video("s1", "Futurama"), video("s2", "Futurama"), game("g", "Hades"), game("g2", "Hades")] }]);
  assert.equal(home.feature.title, "Futurama");
  assert.deepEqual(home.cards.map((c) => c.title), ["Hades"]);
});

test("el ícono de cada plataforma lleva su color: consolas, Steam y streaming", async () => {
  const { platformColor } = await import("../../orbital/web/js/core/home.js");
  assert.equal(platformColor({ system: "switch" }), "var(--system-switch, var(--system-default))");
  assert.equal(platformColor({ source: "steam" }), "var(--system-steam, var(--system-default))");
  assert.equal(platformColor({ source: "stremio", category: "media", kind: "movie" })?.includes("--system-media"), true);
  assert.equal(platformColor({ source: "apps" }), null);
});

test("un emulador instalado sin juegos también sale en Tus consolas, con dónde ponerlos", async () => {
  const { consoleList } = await import("../../orbital/web/js/core/home.js");
  const [ps3] = consoleList([{ id: "emulators:ps3", title: "PlayStation 3", items: [], empty: true, system: "ps3", folder: "C:\ROMs\ps3" }]);
  assert.equal(ps3.name, "PS3");
  assert.equal(ps3.count, 0);
  assert.equal(ps3.folder, "C:\ROMs\ps3");
  assert.equal(consoleList([{ id: "emulators:x", title: "X", items: [] }]).length, 0);
});

test("«+N nuevos» se apaga en cuanto entras a esa consola (no espera los 7 días)", () => {
  const row = { id: "steam", opened: 0, items: [{ id: "a", title: "A", new: true, added: 500 }, { id: "b", title: "B", new: true, added: 900 }] };
  assert.equal(buildHome([row]).consoles[0].fresh, 2);
  assert.equal(buildHome([{ ...row, opened: 600 }]).consoles[0].fresh, 1); // solo lo que llegó después de entrar
  assert.equal(buildHome([{ ...row, opened: 1000 }]).consoles[0].fresh, 0);
});

test("P4: una sola fila «A continuación»: lo que tienes a medias que no cupo va después, una vez; Mi lista aparte", () => {
  const dune = { id: "stremio:tt2", title: "Dune", source: "stremio", category: "continue", progress: .3, extra: { kind: "movie" } };
  const mine = [{ id: "cinemeta:movie:tt3", title: "Oppenheimer", source: "cinemeta", meta_id: "tt3", extra: { meta_id: "tt3" } }, { title: "sin id" }];
  const home = buildHome([...rows, { id: "continue", items: [show, dune, game("mario", "switch")] }], { mylist: mine });
  assert.equal(home.feature.id, "stremio:tt1");
  // los cuatro de siempre y Dune al final; The Simpsons ya está arriba y un juego no es «a medias»
  assert.deepEqual(home.cards.map((c) => c.id), ["mario", "pikmin", "a", "b", "stremio:tt2"]);
  assert.equal(home.watching, undefined); // ya no hay fila «Seguir viendo» en el Inicio
  assert.deepEqual(home.mylist.map((i) => i.title), ["Oppenheimer"]); // sin id de la ficha no se puede abrir: fuera
  const offline = buildHome([...rows, { id: "continue", items: [show, dune] }], { mylist: mine, offline: true });
  assert.ok(!offline.cards.some((c) => c.id === "stremio:tt2"));
  assert.equal(offline.mylist.length, 0);
});

test("R2: la serie que sigues en Trakt sale en «A continuación» aunque haya muchos juegos más recientes, una sola vez", () => {
  const office = { id: "stremio:tt0386676", title: "The Office", source: "stremio", category: "continue", subtitle: "Sigue: T1 E3",
    extra: { kind: "series", meta_id: "tt0386676" } };
  const games = ["hades", "mario", "pikmin", "hollow", "emerald"].map((id, i) => game(id, "steam", 100 - i));
  const home = buildHome([{ id: "jump", items: [...games, office] }, { id: "continue", items: [office] }]);
  const queue = [home.feature, ...home.cards].map((i) => i.id);
  assert.ok(queue.includes("stremio:tt0386676"), queue.join());
  assert.equal(queue.filter((id) => id === "stremio:tt0386676").length, 1);
  // los juegos de siempre siguen primero, por lo último que usaste
  assert.deepEqual(queue.slice(0, 5), ["hades", "mario", "pikmin", "hollow", "emerald"]);
});

test("un título sin póster toma uno de los tintes de la app, siempre el mismo, con la cuenta del iPhone (23 nov)", async () => {
  const { titleTint, TITLE_TINTS } = await import("../../orbital/web/js/core/home.js");
  // Los mismos que da `DS.Poster.missingHue` del iPhone para esos títulos.
  assert.equal(titleTint("Matrix"), "library");
  assert.equal(titleTint("Los Simpson"), "series");
  assert.equal(titleTint("Ñandú 🎬"), "bookmark");
  assert.equal(titleTint("Matrix"), titleTint("Matrix")); // siempre el mismo
  assert.equal(new Set(["Dune", "Matrix", "Coco", "Alien", "Heat", "Up", "Her", "Big"].map(titleTint)).size > 2, true); // no todos iguales
  assert.deepEqual(TITLE_TINTS, ["spark", "series", "calendar", "trend", "bookmark", "library"]);
  // Cada tinte tiene su color en card.css (con su token del tema).
  const { readFileSync } = await import("node:fs");
  const css = readFileSync(new URL("../../orbital/web/styles/components/card.css", import.meta.url), "utf8");
  for (const name of TITLE_TINTS) assert.ok(css.includes(`.card[data-tint="${name}"] { --fill: var(--tint-${name}); }`), name);
});

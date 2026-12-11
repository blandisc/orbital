import assert from "node:assert/strict";
import test from "node:test";

test("un título de Para ti con la forma del catálogo lleva lo que la lista abierta ordena y filtra", async () => {
  const { curatedItem } = await import("../../orbital/web/js/core/curation.js");
  const item = curatedItem({ meta_id: "tt28607951", kind: "movie", title: "Anora", year: 2024, rating: 7.6, genres: ["Drama"], award_year: 2025 });
  assert.equal(item.id, "cinemeta:movie:tt28607951");
  assert.deepEqual([item.year, item.rating, item.genres, item.award_year], [2024, 7.6, ["Drama"], 2025]);
});

test("el destacado no pone el nombre de una lista de Trakt o de un complemento; la tendencia sí; el N.º 1 en Netflix ya no (P-A, 30 nov 2026)", async () => {
  const { curatedItem } = await import("../../orbital/web/js/core/curation.js");
  const fromList = curatedItem({ meta_id: "tt1", kind: "movie", title: "X", why: "En RT: Certified Fresh", in_list: true });
  assert.equal(fromList.extra.eyebrow, undefined);
  const ranked = curatedItem({ meta_id: "tt2", kind: "movie", title: "Y", why: "N.º 1 · En Netflix" });
  assert.equal(ranked.extra.eyebrow, undefined);
  assert.equal(curatedItem({ meta_id: "tt4", kind: "movie", title: "W", why: "N.º 3 en Prime Video" }).extra.eyebrow, undefined);
  assert.equal(curatedItem({ meta_id: "tt3", kind: "movie", title: "Z", why: "En tendencia" }).extra.eyebrow, "En tendencia");
});

test("el arte que elegiste llega a los estantes ya cargados (Recomendadas…), y «El de siempre» los vuelve a pedir", async () => {
  const { pickArt } = await import("../../orbital/web/js/core/curation.js");
  const { keyOf, unkeyOf } = await import("../../orbital/web/js/core/media-plan.js");
  const lists = { [keyOf("recs", "movie")]: [{ meta_id: "tt1", image: "viejo" }, { meta_id: "tt2", image: "otro" }], [keyOf("trend", "movie")]: [{ meta_id: "tt3" }] };
  assert.deepEqual(pickArt(lists, "tt1", "poster", "nuevo"), ["recs:movie"]);
  assert.equal(lists["recs:movie"][0].image, "nuevo");
  assert.equal(lists["recs:movie"][1].image, "otro");
  pickArt(lists, "tt1", "background", "ancho");
  assert.equal(lists["recs:movie"][0].hero, "ancho");
  assert.deepEqual(pickArt(lists, "tt1", "poster", null), ["recs:movie"]); // sin url: no se toca, se vuelve a pedir
  assert.equal(lists["recs:movie"][0].image, "nuevo");
  assert.deepEqual(unkeyOf(keyOf("chart:netflix", "movie")), { id: "chart:netflix", kind: "movie" });
  assert.deepEqual(unkeyOf(keyOf("recs", null)), { id: "recs", kind: null });
});

test("el héroe de Películas y series dice solo el año: sin Trakt, géneros ni duración (Fernando, 11 nov 2026)", async () => {
  const { curatedItem } = await import("../../orbital/web/js/core/curation.js");
  const item = curatedItem({ meta_id: "tt1", kind: "movie", title: "X", year: 2024, rating: 8.1, genres: ["Drama"], runtime: 120, overview: "Una frase." });
  assert.equal(item.extra.year, 2024);
  // Lo que pone el héroe: deshecho T10 (el renglón de datos y la oración de la sinopsis).
  assert.deepEqual([item.extra.trakt, item.extra.genres, item.extra.minutes], [undefined, undefined, undefined]);
  const { readFileSync } = await import("node:fs");
  const hero = readFileSync(new URL("../../orbital/web/js/components/hero.js", import.meta.url), "utf8");
  assert.doesNotMatch(hero, /traktScore|firstSentence/);
  // BC-A (11 dic 2026): siempre qué es y su año (o su episodio), en todas las filas; nunca un porqué en unas sí y en otras no.
  const { titleFacts } = await import("../../orbital/web/js/components/hero.js");
  assert.deepEqual(titleFacts(item), ["Película", "2024"]);
  assert.deepEqual(titleFacts(curatedItem({ meta_id: "tt2", kind: "series", title: "S", year: 2016 })), ["Serie", "2016"]);
  assert.deepEqual(titleFacts({ kind: "series", extra: { episode: "T2 E7", year: 2020 } }), ["Serie", "T2 E7"]);
  assert.deepEqual(titleFacts({ extra: {} }), ["Película"]);
});

test("un capítulo de una lista («Navidad Simpson») dice su nombre y «T7 E11», y su ficha abre en ese capítulo", async () => {
  const { curatedItem } = await import("../../orbital/web/js/core/curation.js");
  const ep = curatedItem({ meta_id: "tt0096697", kind: "series", title: "El bebé de mamá", year: 1995, video_id: "tt0096697:7:11", detail: "T7 E11" });
  assert.deepEqual([ep.title, ep.subtitle, ep.extra.video_id], ["El bebé de mamá", "T7 E11", "tt0096697:7:11"]);
  const show = curatedItem({ meta_id: "tt0096697", kind: "series", title: "Los Simpson", year: 1989 });
  assert.equal(show.subtitle, "Serie · 1989");
  assert.equal(show.extra.video_id, undefined);
});

test("una serie de una fila (con el video_id que video_item le pone a toda serie) no es un capítulo: toma el nombre de la ficha", async () => {
  // 7 dic 2026: «Stranger Things» seguía en Destacados después de que la ficha trajo «Stranger Things en español», porque toda
  // serie trae `video_id` («tt…:1:1») y se tomaba por capítulo (sin nombre aprendido, «T1 E1» y la ficha en ese episodio).
  const { curatedItem } = await import("../../orbital/web/js/core/curation.js");
  const { learnName } = await import("../../orbital/web/js/core/title-names.js");
  learnName("tt4574334", "Stranger Things en español", "Stranger Things");
  const show = curatedItem({ key: "video:tt4574334", meta_id: "tt4574334", kind: "series", title: "Stranger Things", year: 2016,
    video_id: "tt4574334:1:1" });
  assert.deepEqual([show.title, show.subtitle, show.extra.video_id], ["Stranger Things en español", "Serie · 2016", undefined]);
  const ep = curatedItem({ key: "video:tt0096697:7:11", meta_id: "tt0096697", kind: "series", title: "El bebé de mamá", year: 1995,
    video_id: "tt0096697:7:11", detail: "T7 E11" });
  assert.deepEqual([ep.title, ep.subtitle, ep.extra.video_id], ["El bebé de mamá", "T7 E11", "tt0096697:7:11"]);
});

test("ninguna lista de «Esta semana» va en gris en la TV: cada una tiene su ícono y su color", async () => {
  const { readFileSync, existsSync } = await import("node:fs");
  const { artEmblem, artHalo } = await import("../../orbital/web/js/components/collection-card.js");
  const table = JSON.parse(readFileSync(new URL("../../listas/explorar.json", import.meta.url), "utf8"));
  for (const list of table.lists) {
    assert.ok(artEmblem(list.art), `${list.id}: sin ícono («${list.art}»)`);
    assert.ok(existsSync(new URL(`../../orbital/web/${artEmblem(list.art)}`, import.meta.url)), `${list.id}: falta ${artEmblem(list.art)}`);
    assert.match(artHalo(list.art) || "", /^var\(--color-(genre|season)-/, `${list.id}: sin color`);
  }
});

import assert from "node:assert/strict";
import test from "node:test";
import { episodeStates, episodesLed, titleActions } from "../../orbital/web/js/core/watch.js";

const seasons = [
  { season: 1, episodes: [{ id: "s:1:1", episode: 1, title: "Piloto" }, { id: "s:1:2", episode: 2, title: "Dos" }] },
  { season: 2, episodes: [{ id: "s:2:1", episode: 1, title: "Vuelta" }, { id: "s:2:2", episode: 2, title: "Futuro", released: "2099-01-05T18:00:00Z" }] },
  { season: 0, episodes: [{ id: "s:0:1", episode: 1, title: "Especial" }] },
];

test("película: Ver, o Continuar con lo que queda y Desde el principio", () => {
  assert.deepEqual(titleActions({ kind: "movie", resume: null }).map((a) => a.label), ["Ver", "Mi lista", "Versión"]);
  const half = titleActions({ kind: "movie", resume: { position: 3600, duration: 7200 } });
  assert.deepEqual(half.map((a) => a.id), ["play", "status", "sources", "restart"]); // el orden del iPhone
  assert.equal(half[0].label, "Continuar la película"); // V1 (TB-44): con su objeto
  assert.equal(titleActions({ kind: "series", seasons: [], resume: { video_id: "s:2:1", label: "", position: 600 } })[0].label, "Continuar el episodio");
  assert.equal(half[0].hint, undefined); // lo que queda va en la línea de avance, no en el botón
  assert.ok(half[0].primary);
});

test("serie con episodios: se ve desde la lista; a la izquierda solo lo de la serie", () => {
  const going = { kind: "series", seasons, trailer: "x", resume: { video_id: "s:2:1", label: "T2 E1", position: 600, duration: 1800 } };
  assert.ok(episodesLed(going));
  // R2-8: el principal blanco «Continuar T2 E1» (como el iPhone); «Versión»/«Descargar» de otro episodio son de la lista (A, Y, X).
  const led = titleActions(going, { download: null });
  assert.deepEqual(led.map((a) => a.id), ["play", "status", "trailer"]);
  assert.deepEqual([led[0].label, led[0].video_id, led[0].primary], ["Continuar T2 E1", "s:2:1", true]);
  assert.equal(titleActions({ ...going, resume: { ...going.resume, position: 0 } })[0].label, "Ver T2 E1");
  // Un solo botón para el iPhone (antes dos casi iguales).
  assert.deepEqual(titleActions(going, { phone: true }).map((a) => a.id), ["play", "status", "trailer", "phone"]);
  // Sin episodios en la lista (Cinemeta no los trae): el botón de siempre, con el que ibas.
  const bare = titleActions({ kind: "series", seasons: [], resume: { video_id: "s:2:1", label: "T2 E1", position: 600 } });
  assert.ok(!episodesLed({ kind: "series", seasons: [] }));
  assert.deepEqual([bare[0].label, bare[0].video_id], ["Continuar T2 E1", "s:2:1"]);
});

test("sin conexión: un solo botón, Reintentar", () => {
  assert.deepEqual(titleActions({ error: true }).map((a) => a.id), ["retry"]);
  assert.deepEqual(titleActions(null), []);
});

test("episodios: vistos, a medias y por estrenar", () => {
  const states = episodeStates({ seasons, resume: { video_id: "s:2:1", position: 900, duration: 1800 } }, Date.parse("2026-10-10"));
  assert.deepEqual(states.get("s:1:1"), { watched: true });
  assert.deepEqual(states.get("s:1:2"), { watched: true });
  assert.deepEqual(states.get("s:2:1"), { progress: .5, left: 15 }); // «quedan 15 min»
  assert.match(states.get("s:2:2").upcoming, /^Se estrena el 5/);
  assert.equal(states.get("s:0:1"), undefined); // los especiales no cuentan como vistos
});

test("avance fuera de los botones: con barra y lo que queda", async () => {
  const { titleProgress } = await import("../../orbital/web/js/core/watch.js");
  const now = new Date(2026, 9, 17, 22, 0).getTime();
  assert.deepEqual(titleProgress({ kind: "series", resume: { label: "T8 E23", episode_title: "Homer's Enemy", position: 732, duration: 1368 } }, now),
    { label: "T8 E23 · quedan 11 min · Homer's Enemy", fraction: 732 / 1368 });
  assert.deepEqual(titleProgress({ kind: "series", resume: { label: "T8 E24", episode_title: "Las Supermamás", position: 0 } }),
    { label: "Sigue: T8 E24 · Las Supermamás", fraction: null });
  assert.equal(titleProgress({ kind: "movie", resume: { position: 600, duration: 6600 } }, now).label, "Quedan 1 h 40 min"); // sin «termina a las…» en la ficha
  assert.equal(titleProgress({ kind: "movie", resume: null }), null);
});

test("qué hay disponible, antes de elegir", async () => {
  const { availability } = await import("../../orbital/web/js/core/watch.js");
  const sources = [
    { resolution: "1080p", hdr: [], audio: "5.1", languages: ["Inglés"], cached: true },
    { resolution: "4K", hdr: ["DV"], audio: "Atmos", languages: ["Inglés", "Español"], cached: false },
  ];
  assert.deepEqual(availability(sources), ["4K", "Dolby Vision", "Dolby Atmos", "Inglés, Español", "Al instante"]);
  assert.deepEqual(availability([]), []);
  assert.deepEqual(availability([{ resolution: "720p", hdr: [], languages: [] }]), ["720p"]);
});

test("tráiler y el estado en la ficha (G1-A: «En Mi lista»)", async () => {
  const { titleActions } = await import("../../orbital/web/js/core/watch.js");
  const labels = titleActions({ kind: "movie", resume: null, trailer: "abc", in_library: true }).map((a) => a.label);
  assert.deepEqual(labels, ["Ver", "En Mi lista", "Tráiler", "Versión"]);
});

test("serie sin episodios: sin «Elegir versión» (no había nada que elegir)", () => {
  assert.deepEqual(titleActions({ kind: "series", seasons: [], resume: null }).map((a) => a.id), ["status"]);
});

test("ficha: «Enviar al iPhone» y «Descargar en el iPhone» solo con un iPhone conectado", () => {
  const movie = { kind: "movie", resume: null };
  assert.ok(!titleActions(movie).some((a) => a.id === "phone"));
  // R2-8: un solo botón «Al iPhone» (abre «Enviar» y «Descargar»); sin cápsula de versión en «Ver», el botón «Versión».
  assert.deepEqual(titleActions(movie, { phone: true }).map((a) => a.label), ["Ver", "Mi lista", "Versión", "Al iPhone"]);
  // Con la cápsula al lado de «Ver» («🇲🇽 · 1080p · CC»), «Versión» no se repite en un botón.
  assert.ok(!titleActions(movie, { plays: { line: "Latino · 1080p" } }).some((a) => a.id === "sources"));
  // Una serie sin episodios no tiene qué mandar; con error, solo Reintentar.
  assert.ok(!titleActions({ kind: "series", seasons: [], resume: null }, { phone: true }).some((a) => a.id === "phone"));
  assert.deepEqual(titleActions({ error: true }, { phone: true }).map((a) => a.id), ["retry"]);
});

test("un estreno de otro año dice el año (si no, parecía de este año)", async () => {
  const { episodeStates } = await import("../../orbital/web/js/core/watch.js");
  const now = Date.UTC(2026, 9, 16, 12);
  const details = { seasons: [{ season: 1, episodes: [
    { id: "s:1:1", released: "2026-11-20T12:00:00Z" }, { id: "s:1:2", released: "2027-02-03T12:00:00Z" }] }] };
  const states = episodeStates(details, now);
  assert.doesNotMatch(states.get("s:1:1").upcoming, /2026/);
  assert.match(states.get("s:1:2").upcoming, /2027/);
});

test("en el Inicio, un video dice solo lo que falta (sin «termina a las…»)", async () => {
  const { detailOf } = await import("../../orbital/web/js/components/tiles.js");
  const now = new Date(2026, 9, 17, 23, 30).getTime();
  const movie = { source: "stremio", subtitle: "Película · quedan 1 h 43 min", progress: .2, extra: { kind: "movie", left: 6180 } };
  assert.equal(detailOf(movie, now), "Quedan 1 h 43 min");
});

test("Versión: una fila por idioma con solo las calidades que hay; tu idioma, luego el original", async () => {
  const { versionRows, versionStart, versionStep } = await import("../../orbital/web/js/core/watch.js");
  const lang = (code, name, proof) => ({ code, name, proof });
  const s = (id, resolution, langs, extra = {}) => ({ id, resolution, audio_langs: langs, tags: [], ...extra });
  const en = lang("en", "Inglés", "original");
  const lat = lang("es-419", "Latino", "name");
  const sources = [
    s("a", "4K", [en]), s("b", "1080p", [lat, lang("en", "Inglés", "name")]), s("c", "1080p", [en]),
    s("d", "4K", [lang("es-ES", "Castellano", "site")]), s("e", "480p", [en]), s("f", "1080p", [en], { tags: ["CAM"] }),
    s("g", "720p", [lang("es", "Español", "maybe")]),
  ];
  const rows = versionRows(sources, { audio: "es", spanish: "es-419" });
  assert.deepEqual(rows.map((r) => [r.code, r.role, r.options.map((o) => `${o.res}:${o.source.id}`).join(" ")]), [
    // Fernando, 4 nov: latino, el que no dice cuál, el original (aquí inglés) y al final castellano.
    ["es-419", "Tu idioma", "1080p:b"], ["es", "No dice si latino o castellano", "720p:g"], ["en", "Original", "4K:a 1080p:b"], ["es-ES", "", "4K:d"], // SD, solo si no hay nada mejor (como el iPhone)
  ]); // la grabada en el cine (f) no sale; la dual (b) sale en latino y en inglés
  assert.deepEqual(rows[2].options[1].all.map((x) => x.id), ["b", "c"]); // X: todas las de esa fila y calidad (la del inglés)
  const english = versionRows(sources, { audio: "en" });
  assert.deepEqual(english.map((r) => r.code), ["en", "es-419", "es-ES", "es"]); // el español antes que los demás
  assert.deepEqual(versionStart(english, sources[0]), { row: 0, col: 0 });
  // La recomendada se queda en su casilla aunque otra diga el idioma con más palabras (antes el panel abría sin ella).
  const two = [s("r", "4K", [en]), s("y", "4K", [lang("en", "Inglés", "name"), lang("es", "Español", "name")])];
  assert.equal(versionRows(two, { audio: "en" })[0].options[0].source.id, "r");
  // ↓ se queda en la misma calidad si la hay; si no, en la más cercana.
  assert.deepEqual(versionStep(rows, { row: 3, col: 0 }, "up"), { row: 2, col: 0 }); // 4K → 4K
  assert.deepEqual(versionStep(rows, { row: 0, col: 0 }, "right"), { row: 0, col: 0 });
  assert.deepEqual(versionStep(rows, { row: 2, col: 1 }, "down"), { row: 3, col: 0 }); // 1080p → la más cercana (4K)
  assert.deepEqual(versionRows([]), []);
  // Solo grabadas en el cine: salen (mejor algo que nada).
  assert.equal(versionRows([s("x", "1080p", [en], { tags: ["CAM"] })], { audio: "en" }).length, 1);
});

test("la ficha: los botones en un renglón; ← → los recorre y ↑ ↓ salen de él", async () => {
  const { actionStep } = await import("../../orbital/web/js/core/watch.js");
  assert.equal(actionStep(5, 2, "right"), 3);
  assert.equal(actionStep(5, 4, "right"), null); // el último: rebota
  assert.equal(actionStep(5, 0, "left"), null);
  assert.equal(actionStep(5, 3, "left"), 2);
  assert.equal(actionStep(5, 2, "down"), "down"); // a los episodios o a «Más como esto»
  assert.equal(actionStep(5, 0, "up"), "up");
});

test("Descargar en la ficha dice cómo va (para ver sin internet), como el iPhone", async () => {
  const { downloadAction, titleActions } = await import("../../orbital/web/js/core/watch.js");
  assert.equal(downloadAction(null).label, "Descargar");
  assert.equal(downloadAction({ status: "downloading", progress: 0.426 }).short, "42 %");
  assert.equal(downloadAction({ status: "queued", progress: null }).label, "En espera");
  assert.deepEqual([downloadAction({ status: "done" }).label, downloadAction({ status: "done" }).active], ["Descargada", true]);
  assert.equal(downloadAction({ status: "failed" }).short, "Reintentar");
  const movie = { kind: "movie", in_library: false };
  assert.ok(!titleActions(movie).some((b) => b.id === "download")); // sin descargas (el demo viejo, pruebas): no aparece
  assert.deepEqual(titleActions(movie, { download: null }).map((b) => b.id), ["play", "status", "download", "sources"]);
});

test("Versión: con «Cualquiera», latino y castellano son tu idioma; la casilla enseña la primera del servidor", async () => {
  const { versionRows, versionStep } = await import("../../orbital/web/js/core/watch.js");
  const lang = (code, name, proof) => ({ code, name, proof });
  const s = (id, resolution, langs) => ({ id, resolution, audio_langs: langs, tags: [] });
  const sources = [
    s("a", "1080p", [lang("en", "Inglés", "maybe")]), s("b", "1080p", [lang("es-419", "Latino", "name"), lang("en", "Inglés", "name")]),
    s("c", "4K", [lang("es-ES", "Castellano", "site")]), s("d", "720p", [lang("es", "Español", "name")]),
  ];
  const rows = versionRows(sources, { audio: "es", spanish: "" });
  assert.deepEqual(rows.map((r) => [r.code, r.role]), [
    ["es-419", "Tu idioma"], ["es-ES", "Tu idioma"], ["es", "No dice si latino o castellano"], ["en", ""]]);
  const english = rows.find((r) => r.code === "en").options[0];
  // Como el iPhone (escenarios comunes, 4 nov): la primera del servidor, que ya viene ordenada por lo que te conviene.
  assert.equal(english.source.id, "a");
  assert.deepEqual(english.all.map((x) => x.id), ["a", "b"]);
  // Sin filas, o con una fila vacía, moverse no truena.
  assert.deepEqual(versionStep([], { row: 0, col: 0 }, "right"), { row: 0, col: 0 });
  assert.deepEqual(versionStep([{ options: [] }], { row: 0, col: 0 }, "down"), { row: 0, col: 0 });
});

test("Versión: los «tal vez» se resumen y nunca gana una de otro título si hay una que sí es", async () => {
  const { languageLine, versionRows } = await import("../../orbital/web/js/core/watch.js");
  const l = (code, name, proof) => ({ code, name, proof });
  const crunchy = { audio_langs: [l("en", "Inglés", "name"), l("ja", "Japonés", "name"), l("ru", "Ruso", "maybe"),
    l("es-419", "Latino", "maybe"), l("fr", "Francés", "maybe")] };
  assert.equal(languageLine(crunchy, "es-419"), "Inglés (lo dice el nombre) + Japonés (lo dice el nombre) · Latino tal vez, entre 2 más");
  assert.equal(languageLine(crunchy, "en"), "Inglés (lo dice el nombre) + Japonés (lo dice el nombre) · 3 más tal vez");
  const s = (id, other) => ({ id, resolution: "720p", tags: [], other_title: other, audio_langs: [l("es-ES", "Castellano", "site")] });
  assert.equal(versionRows([s("pradera", true), s("papel", false)], { audio: "es", spanish: "es-ES" })[0].options[0].source.id, "papel");
});

test("«Ver» dice cómo va a sonar, y la lista dice latino o castellano", async () => {
  const { sourceLanguages, availability, versionRows, versionStart } = await import("../../orbital/web/js/core/watch.js");
  const plays = { video_id: "tt1", line: "Latino · 1080p · Sin subtítulos" };
  assert.equal(titleActions({ kind: "movie", resume: null }, { plays })[0].hint, plays.line);
  const seasons = [{ season: 1, episodes: [{ id: "s:1:1", episode: 1 }, { id: "s:1:2", episode: 2 }] }];
  const going = { kind: "series", seasons, resume: { video_id: "s:1:2", label: "T1 E2", position: 0 } };
  // R2-8: una serie con episodios trae «Ver T1 E2» con su cápsula, si la versión es de ese episodio (no de otro).
  assert.equal(titleActions(going, { plays: { video_id: "s:1:2", line: "Latino · 720p · Sin subtítulos" } })[0].hint, "Latino · 720p · Sin subtítulos");
  assert.ok(!titleActions(going, { plays: { video_id: "s:1:1", line: "Latino · 720p" } }).some((a) => a.hint));
  const lat = { id: 7, resolution: "1080p", languages: ["Español", "Inglés"], dub: "latino" };
  const spa = { id: 8, resolution: "1080p", languages: ["Español"], dub: "" };
  assert.deepEqual(sourceLanguages(lat), ["Latino", "Inglés"]);
  assert.deepEqual(sourceLanguages(spa), ["Español"]);
  assert.deepEqual(availability([lat, spa]).filter((c) => c.includes("Latino")), ["Latino, Inglés, Español"]);
  // La recomendada es la que pone «Ver» (con «Continuar», la de antes), aunque no sea la primera: ahí empieza el foco.
  const l = (code, name) => ({ code, name, proof: "name" });
  const rows = versionRows([{ ...spa, audio_langs: [l("es", "Español")] }, { ...lat, audio_langs: [l("es-419", "Latino")] }], { audio: "es", spanish: "es-419" });
  assert.deepEqual(versionStart(rows, rows[0].options[0].source), { row: 0, col: 0 });
  assert.equal(rows[0].options[0].source.id, 7);
});

test("FQ1-A (Fernando, 3 nov): ya arranca en otro idioma y, al lado de «Ver», «Pedir a la nube en latino»", () => {
  const ids = titleActions({ title: "Dune" }, { kind: "movie", request: { label: "Pedir a la nube en latino", hash: "a".repeat(40) } });
  assert.equal(ids[0].label, "Ver");
  assert.deepEqual([ids[1].id, ids[1].label], ["rd-request", "Pedir a la nube en latino"]);
});

test("nada al instante: «Pedir a la nube» toma el lugar de «Ver» (vocabulario.json, como el iPhone)", () => {
  const ids = titleActions({ title: "Interstellar" }, { kind: "movie", request: "ask" });
  assert.deepEqual([ids[0].id, ids[0].label, ids[0].primary], ["rd-request", "Pedir a la nube", true]);
  assert.ok(!ids.some((b) => b.id === "play")); // «Ver» solo pondría el aviso de Real-Debrid
  const pending = titleActions({ title: "Interstellar" }, { kind: "movie", request: 42 });
  assert.deepEqual([pending[0].id, pending[1].label], ["play", "Bajando en la nube · 42 %"]); // con algo al instante, al lado
});

test("PT-V (Fernando, 4 nov): las filas que no son de tus idiomas van a «Más idiomas», como el iPhone", async () => {
  const { versionRows } = await import("../../orbital/web/js/core/watch.js");
  const src = (id, code, proof = "name") => ({ id, resolution: "1080p", audio_langs: [{ code, name: code, proof }], tags: [] });
  const rows = versionRows([src(1, "es-419"), src(2, "en", "original"), src(3, "it"), src(4, "de")],
    { audio: "es", spanish: "es-419", plan: ["original", "en", "es-ES"] });
  assert.deepEqual(rows.map((r) => [r.code, r.more]), [["es-419", false], ["en", false], ["it", true], ["de", true]]);
});

test("FI-2 (Fernando, 25 nov 2026: se queda así): prendido, el pie dice lo que hace A y no el estado", async () => {
  const { STATUS_WORDS, downloadAction, debridAction } = await import("../../orbital/web/js/core/watch.js");
  // En Mi lista, A la quita al instante (con «Deshacer»); X sigue abriendo «¿Cómo vas?».
  assert.equal(STATUS_WORDS.in_list.verb, "Quitar de Mi lista");
  for (const status of ["watching", "watched", "dropped"]) assert.equal(STATUS_WORDS[status].verb, "¿Cómo vas?");
  // Descargada: A abre la hoja que confirma borrar (no se recupera con un toque). Un pedido en camino: «Ver tu pedido».
  assert.equal(downloadAction({ status: "done" }).verb, "Borrar la descarga");
  assert.equal(debridAction(42).verb, "Ver tu pedido");
});

test("R3 y nube = Real-Debrid: «Versión» en palabras de todos los días y «la nube», como el iPhone", async () => {
  const { plainFacts, cloudLine } = await import("../../orbital/web/js/core/watch.js");
  assert.deepEqual(plainFacts({ hdr: ["DV", "HDR10+"], audio: "Atmos" }), ["Dolby Vision", "Dolby Atmos"]);
  assert.deepEqual(plainFacts({ hdr: ["HDR10+"], audio: "5.1" }), ["HDR", "sonido envolvente"]);
  assert.deepEqual(plainFacts({ hdr: [], audio: "" }), []);
  assert.equal(cloudLine({ debrid: true, cached: true }), "Ya está en la nube");
  assert.equal(cloudLine({ debrid: true, cached: false }), "Todavía no está en la nube: puede tardar en abrir");
  assert.equal(cloudLine({ debrid: false, cached: true }), null);
  for (const text of [cloudLine({ debrid: true, cached: true }), cloudLine({ debrid: true })]) assert.ok(!text.includes("Real-Debrid"));
});

test("LN1: «Hay latino, pero hay que pedirlo a la nube» solo si tu doblaje no arranca ya y sí está para pedir", async () => {
  const { yoursAside } = await import("../../orbital/web/js/core/watch.js");
  const prefs = { audio: "es", spanish: "es-419" };
  const latino = { code: "es-419", name: "Latino", options: [{ proof: "name" }] };
  const english = { code: "en", name: "Inglés", options: [{ proof: "original" }] };
  assert.equal(yoursAside({ now: [english], ask: [latino] }, prefs), "Hay latino, pero hay que pedirlo a la nube");
  assert.equal(yoursAside({ now: [latino, english], ask: [latino] }, prefs), null);
  assert.equal(yoursAside({ now: [english], ask: [{ ...latino, options: [{ proof: "maybe" }] }] }, prefs), null);
  assert.equal(yoursAside({ now: [english], ask: [latino] }, { audio: "en" }), null);
});

test("N2-A: lo que pediste y viene en camino va con las de arriba, nunca en «Hay que pedirlas» (escenarios 24 y 30)", async () => {
  const { versionGroups } = await import("../../orbital/web/js/core/watch.js");
  const pack = { id: 1, hash: "a", debrid: true, cached: false };
  const other = { id: 2, hash: "b", debrid: true, cached: false };
  const ready = { id: 3, hash: "c", debrid: true, cached: true };
  const book = { a: { hash: "a", state: "downloading", percent: 40 } };
  const split = versionGroups([pack, other, ready], (s) => book[s.hash] || null);
  assert.deepEqual(split.now.map((s) => s.id), [1, 3]);
  assert.deepEqual(split.ask.map((s) => s.id), [2]);
  assert.deepEqual(versionGroups([pack], () => ({ state: "refused" })).ask.map((s) => s.id), [1]);
});

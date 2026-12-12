/**
 * Películas y series = Para ti › Listas del iPhone (ShelfPlanner y ListsView): el mismo orden, los mismos nombres y las
 * mismas tarjetas. Lógica pura (pruebas en tests/web/media-plan.test.mjs); main.js pide las listas y monta las filas.
 *
 *   Arriba, lo tuyo en el orden del Inicio del iPhone (Fernando, 31 oct 2026): Destacados → (¿No sabes qué ver?, Para esta
 *   noche, la saga y el momento, de main.js; EX-M) → (Seguir viendo, de main.js) →
 *   Lo nuevo de lo tuyo → Porque viste X → Top 10 en Netflix → Mi lista. Abajo, las listas (en la TV se quedan aquí):
 *   lo general con su sello (Recomendadas, En tendencia, Lo más popular) →
 *   Nuevo en tus plataformas → Tus plataformas → Premios → Estudios → Mejor calificadas por género → Temporadas →
 *   Por año → Próximos estrenos →
 *   Listas de Trakt → De tus complementos → (Por género y los lanzadores, al final: la tele no tiene la pestaña Buscar).
 */
import { curatedItem, withRankGaps } from "./curation.js";
import { PLATFORM_NAMES } from "./format.js";
import { tonightPick } from "./tonight.js";

/** Las filas de tarjetas que se centran (como el carrusel centrado del iPhone). */
const CENTERED = new Set(["platforms", "awards", "studios", "genre-top", "seasons", "years"]);

/** Los grupos de «Ir a…» (☰), en orden; LT/RT pasan de uno a otro. Las entradas (EX-M, 11 dic 2026: ya no en Explorar) van
 * después de «¿No sabes qué ver?»; el momento cambia de nombre cada semana (`titled`: «Ir a…» dice el título de su fila). */
export const GROUPS = [
  { id: "spotlight", label: "Destacados" }, { id: "decide", label: "¿No sabes qué ver?" },
  { id: "tonight", label: "Para esta noche" }, { id: "saga", label: "Para terminar" }, { id: "moment", label: "Un momento", titled: true }, { id: "nuevo", label: "Lo nuevo de lo tuyo" }, { id: "because", label: "Porque viste" },
  { id: "top10", label: "Top 10" }, { id: "milista", label: "Mi lista" }, { id: "general", label: "Recomendadas y populares" },
  { id: "fresh", label: "Nuevo en tus plataformas" }, { id: "platforms", label: "Tus plataformas" }, { id: "awards", label: "Premios" },
  { id: "studios", label: "Estudios" }, { id: "genre-top", label: "Mejor calificadas por género" }, { id: "seasons", label: "Temporadas" },
  { id: "years", label: "Por año" }, { id: "estrenos", label: "Próximos estrenos" }, { id: "coming", label: "Llega pronto" },
  { id: "lists", label: "Tus listas" }, { id: "genres", label: "Por género" },
];

const SPLIT = (l) => !!l?.split;
/** Qué pedir de cada lista: las que se parten (Series · Películas) se piden de los dos tipos. */
export function fetchPlan(lists = []) {
  const wanted = [];
  for (const l of lists) {
    if (!l?.id || l.heading || l.info || l.group === "games" || l.id === "continue") continue;
    if (l.collection === "year") continue; // los años se piden al verlos (son 40 y pico)
    for (const kind of SPLIT(l) ? ["series", "movie"] : [l.kinds?.[0] ?? null]) wanted.push({ id: l.id, kind });
  }
  return wanted;
}
export const keyOf = (id, kind) => `${id}:${kind ?? ""}`;
/** Al revés: «chart:netflix:movie» → { id: "chart:netflix", kind: "movie" } (el tipo va después del último «:»). */
export const unkeyOf = (key) => { const at = key.lastIndexOf(":"); return { id: key.slice(0, at), kind: key.slice(at + 1) || null }; };

/** Las plataformas con sus rankings (como PlatformPlanner del iPhone): el Top 10 o la tendencia; TMDB solo si no hay.
 * `mine`: las que marcaste (Ajustes › Cuentas › Tus plataformas, FR-5 A) van primero; las demás siguen, en su orden. */
export function platformHubs(lists = [], mine = []) {
  const order = [];
  const ranked = {};
  const popular = {};
  const logos = {};
  const names = {};
  for (const l of lists) {
    if (!l?.brand || !(l.id === "chart:netflix" || l.id.startsWith("jw:") || l.source === "TMDB")) continue;
    if (!order.includes(l.brand)) order.push(l.brand);
    if (l.logo && !logos[l.brand]) logos[l.brand] = l.logo;
    const isRanked = l.id === "chart:netflix" || l.id.startsWith("jw:");
    if (l.source === "TMDB" && !names[l.brand]) names[l.brand] = l.title;
    const label = l.id === "chart:netflix" ? "Top 10" : isRanked ? "Tendencias" : "Lo más popular";
    const rows = ["series", "movie"].map((kind) => ({ listId: l.id, kind, ranked: isRanked, label: `${label} · ${kind === "series" ? "Series" : "Películas"}` }));
    (isRanked ? ranked : popular)[l.brand] = [...((isRanked ? ranked : popular)[l.brand] || []), ...rows];
  }
  const first = [...order.filter((b) => mine.includes(b)), ...order.filter((b) => !mine.includes(b))];
  return first.map((brand) => ({ brand, name: PLATFORM_NAMES[brand] || names[brand] || brand, logo: logos[brand] || null,
    rankings: ranked[brand] || popular[brand] || [], mine: mine.includes(brand) }))
    .filter((p) => p.rankings.length);
}

const isKind = (filter) => (item) => filter === "all" || !item?.kind || item.kind === filter;
/** Lo de una lista ya pedida (las partidas, intercaladas: serie, película, serie…), filtrado por tipo. */
export function itemsOf(itemsById, list, filter = "all") {
  if (!list) return [];
  const kinds = SPLIT(list) ? ["series", "movie"] : [list.kinds?.[0] ?? null];
  const batches = kinds.map((k) => (itemsById[keyOf(list.id, k)] || []).filter((i) => i && i.meta_id && i.kind !== "game"));
  const out = [];
  for (let n = 0; n < Math.max(0, ...batches.map((b) => b.length)); n++) batches.forEach((b) => b[n] && out.push(b[n]));
  return out.filter(isKind(filter));
}

const posterOf = (i) => i?.image || null;

/** «En 4 días», «Mañana»: la cuenta atrás del sello de «Llega pronto», como `ComingSoonEntry` del iPhone. */
export function comingCountdown(days) {
  return days <= 0 ? "Hoy" : days === 1 ? "Mañana" : `En ${days} días`;
}

/** «12 dic · en 9 días» («mañana», «hoy»): la fecha y cuánto falta en un renglón, como `ComingSoonEntry.when` del iPhone. */
export function comingWhen(day, month, days) {
  return `${day} ${month} · ${comingLeft(days)}`;
}

/** «en 9 días», «mañana», «hoy»: cuánto falta (la segunda mitad de `comingWhen`). */
export const comingLeft = (days) => (days <= 0 ? "hoy" : days === 1 ? "mañana" : `en ${days} días`);

/** Un estreno de «Llega pronto» (`/api/foryou/list?id=coming`) como tarjeta: su día, cuánto falta y si ya pediste aviso. */
export function comingItem(i) {
  const day = new Date(`${i.release}T12:00:00`);
  // «sábado 5 de diciembre», como Orbital escribe una fecha («el miércoles 4»), sin la coma de `toLocaleDateString`.
  const month = day.toLocaleDateString("es-MX", { month: "short" }).replace(".", "");
  const date = `${day.toLocaleDateString("es-MX", { weekday: "long" })} ${day.getDate()} de ${day.toLocaleDateString("es-MX", { month: "long" })}`;
  return {
    id: `coming:${i.tmdb_id}`, title: i.title, source: "coming", kind: "movie", image: i.image, hero: i.hero || null,
    subtitle: `Película · ${date}`, ...(i.meta_id ? { meta_id: i.meta_id } : {}),
    coming: { tmdb_id: i.tmdb_id, release: i.release, days: i.days, reminded: !!i.reminded, imdb: i.meta_id || null,
      day: String(day.getDate()), month, date, when: comingWhen(day.getDate(), month, i.days), left: comingLeft(i.days) },
    // Con su IMDb, A abre su ficha (Fernando, 3 dic 2026: «que cuando le piques al contenido te mande a su página»).
    extra: { kind: "movie", eyebrow: "Llega pronto", description: "", ...(i.meta_id ? { meta_id: i.meta_id } : {}) },
  };
}
/** El rótulo del héroe con una tarjeta enfocada: qué es (su dato ya va debajo del nombre). */
const EYEBROW = { award: "Premio", studio: "Estudio", year: "Por año", genre: "Género", season: "Temporada" };
const card = (id, title, collection, extra = {}) => ({ id, title, source: "collection", collection, subtitle: collection.detail || "", ...extra });

/** El héroe de arriba con una tarjeta enfocada: el fondo de su primer título y lo que la tarjeta es. */
// Sin fondo ancho, `hero` va vacío: así el fondo de la pantalla sabe que es un póster (backdrop · poster) y no lo recorta.
const heroOf = (first, eyebrow) => ({ image: first?.hero || first?.image, hero: first?.hero || null, extra: { eyebrow, description: "" } });

/**
 * Las filas de la sección, en el orden del iPhone. `filter`: "all" | "series" | "movie" (☰ › Mostrar).
 * Cada fila lleva `group` (Ir a…, LT/RT) y, si es de tarjetas, `cards`; las generales, su `seal`.
 */
/** «Porque viste»: el título de hoy, o el que elegiste con X (si es de tus últimos cinco), y la lista de sus parecidos. */
export function becauseSeed(because, chosen = null, unseeded = []) {
  // «No recomendar por esta» (como el iPhone): esas ya no son semilla; si era la del día, toma su lugar la siguiente.
  const all = because?.seeds?.length ? because.seeds : because?.seed ? [because.seed] : [];
  const seeds = all.filter((s) => !unseeded.includes(s.meta_id));
  const base = because?.seed && !unseeded.includes(because.seed.meta_id) ? because.seed : null;
  const picked = (chosen && chosen !== base?.meta_id ? seeds.find((s) => s.meta_id === chosen) : null) ?? (!base ? seeds[0] ?? null : null);
  return picked ? { seed: picked, listId: `because:${picked.meta_id}`, seeds } : { seed: base, listId: "because", seeds };
}

/** Hoy en este equipo (AAAA-MM-DD; toISOString daría el de Greenwich, que de noche ya es mañana). */
const localDay = (d = new Date()) => `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, "0")}-${String(d.getDate()).padStart(2, "0")}`;

/** NU-7: lo que dice el destacado con el foco en un estreno: el episodio y cuándo («T1 E3 · sale el jueves 5 a las 9:00 p. m.»,
 *  «T3 E5 · salió ayer», «T4 E2 · sale hoy»), en vez de solo «Episodio nuevo el jueves 5». */
export function whenLine(i, days) {
  const day = String(i.day_label || "");
  const low = day.charAt(0).toLowerCase() + day.slice(1);
  const at = i.time && /\d/.test(i.time) ? ` a las ${i.time}` : "";
  const when = i.today ? `sale hoy${at}` : i.released ? (days === -1 ? "salió ayer" : `salió el ${low}`)
    : days === 1 ? `sale mañana${at}` : day ? `sale el ${low}${at}` : "";
  return [i.episode_label, when].filter(Boolean).join(" · ");
}

/** Un estreno de «Lo nuevo de lo tuyo» en la línea de tiempo (como el iPhone, Fernando, 2 nov 2026): arriba su día («Ayer»,
 *  «Hoy», «Mañana», «Domingo 18»), debajo la serie y su episodio; lo de hoy con el listón «Nuevo»; lo que viene, apagado y
 *  con cuánto falta. `now`: la fecha de hoy (AAAA-MM-DD). */
export function latestItem(i, now = localDay()) {
  const soon = !i.released && !i.today;
  const days = i.day ? Math.round((Date.parse(i.day) - Date.parse(now)) / 864e5) : null;
  // El día arriba, corto («Jueves 5»), y el episodio debajo del póster (6 dic 2026: sin «en 3 días» encima del arte; el día ya
  // dice cuándo).
  const base = curatedItem(i, { rowTitle: "Lo nuevo de lo tuyo" });
  // R2 (11 nov 2026): arriba, solo el porqué («Sale el jueves 5 a las 9:00 p. m.», «Salió ayer»); el episodio («T1 E3») va en la
  // línea de datos (`extra.episode`), no en la etiqueta turquesa.
  const when = whenLine({ ...i, episode_label: "" }, days);
  return { ...base, extra: { ...base.extra, eyebrow: when ? when[0].toUpperCase() + when.slice(1) : base.extra.eyebrow, episode: i.episode_label || undefined },
    subtitle: i.episode_label || "",
    when_label: todayClock(i) || i.day_label || "", soon,
    // Sale hoy (la fila abre aquí). No es `fresh`: el listón «Nuevo» es de lo que entró a un Top 10 o a tu OneDrive; aquí lo
    // de hoy lo dice la marca «Hoy» de la línea, una sola vez (6 dic 2026: la misma tarjeta llevaba cuatro marcas).
    airsToday: !!i.today, today: false, day_label: undefined };
}

/** I13 (como el iPhone, `HomeTimeline.when`): lo de hoy dice su hora («9:00 p. m.»): «Hoy» ya lo dice la marca de la línea y
 *  repetido en cada tarjeta sobraba. Sin hora conocida (de madrugada), «Hoy». */
export function todayClock(i) {
  return i.today && i.time && i.time !== "Desde la madrugada" ? i.time : "";
}

/** Cuánto tiempo algo de tu OneDrive cuenta como «Nuevo» (como el iPhone). */
export const NEW_FOR = 14 * 86400;

/** Una película o serie de Mi media como portada (su ficha pone tu copia primero). */
export function miMediaItem(t, now = Date.now() / 1000) {
  const fresh = t.added && now - t.added < NEW_FOR;
  const kind = t.kind === "series" ? "series" : "movie";
  return { ...curatedItem({ meta_id: t.imdb, kind, title: t.title, year: t.year, why: fresh ? "Nuevo" : "En tu OneDrive",
    image: `https://images.metahub.space/poster/medium/${t.imdb}/img`, hero: `https://images.metahub.space/background/medium/${t.imdb}/img` }),
  day_label: fresh ? "Nuevo" : undefined, added: t.added || null, own: true, // su ficha: «Versiones en tu carpeta», lo que falta…
  subtitle: kind === "series" ? `${t.episodes} ${t.episodes === 1 ? "episodio" : "episodios"} tuyos` : String(t.year || "Película") };
}

/**
 * «Lo nuevo de lo tuyo», una vez cada serie (6 dic 2026: Los Simpson salían tres veces). De cada serie queda su episodio más
 * reciente ya disponible (lo que puedes ver ya) y, si no tiene, el próximo que viene. `dated`: [{ i, key }] en orden.
 */
export function oncePerSeries(dated) {
  const pick = new Map();
  for (const entry of dated) {
    const id = entry.i.meta_id || entry.i.id || entry.i.title;
    const had = pick.get(id);
    const out = entry.i.released || entry.i.today;
    if (!had || (out && (had.i.released || had.i.today))) pick.set(id, entry); // el último que ya salió gana
  }
  const keep = new Set(pick.values());
  return dated.filter((entry) => keep.has(entry));
}

export function mediaRows(lists = [], itemsById = {}, { filter = "all", years = {}, becauseChoice = null, unseeded = [], gaps = {}, platforms = [] } = {}) {
  const byId = Object.fromEntries(lists.filter((l) => l?.id).map((l) => [l.id, l]));
  const rows = [];
  // El rótulo de cada título no repite el nombre de su fila (en «En tendencia», cada tarjeta decía «En tendencia»).
  const inRow = (title) => (item) => curatedItem(item, { rowTitle: title });
  const plain = (id, title, items, extra) => { if (items.length) rows.push({ id: `curated:${id}`, title, items: items.slice(0, 20).map(inRow(title)), ...extra }); };

  // Lo nuevo de lo tuyo (como el Inicio del iPhone): una línea de tiempo. A la izquierda lo que ya salió, la marca «Hoy» y
  // a la derecha lo que viene; la fila abre en lo de hoy (`startAt`). De dónde viene, en su porqué (no el logo de Trakt
  // junto al título: regla del 2 nov 2026).
  const dated = oncePerSeries(itemsOf(itemsById, byId.nuevo, filter)
    .map((i) => ({ i, key: `${i.day || ""} ${i.time || ""}` }))
    .sort((a, b) => a.key.localeCompare(b.key)));
  const past = dated.filter(({ i }) => i.released);
  const latest = [...past.slice(-8), ...dated.filter(({ i }) => !i.released)].slice(0, 20).map(({ i }) => latestItem(i));
  if (latest.length) {
    const startAt = Math.max(0, latest.findIndex((i) => i.airsToday || i.soon));
    rows.push({ id: "curated:nuevo", title: "Lo nuevo de lo tuyo", reason: "Disponible y lo que viene · de tus series en Trakt",
      group: "nuevo", timeline: true, startAt: latest.some((i) => i.airsToday || i.soon) ? startAt : latest.length - 1, items: latest });
  }
  const because = byId.because;
  if (because?.seed && becauseSeed(because, becauseChoice, unseeded).seed) {
    // «Escenario» (la tele, no el mazo del iPhone): una sola fila. A la izquierda, fijo, lo que viste en grande y tus
    // últimos títulos en miniatura (moverte por ellos cambia la sugerencia; cada día otro de los primeros cinco); a la
    // derecha, lo que Trakt relaciona con el elegido, en su orden.
    const { seed: s, listId, seeds } = becauseSeed(because, becauseChoice, unseeded);
    const related = itemsOf(itemsById, { ...because, id: listId }, filter).filter((i) => i.meta_id !== s.meta_id);
    const thumbs = (seeds.length ? seeds : [s]).map((x) => ({
      ...curatedItem({ meta_id: x.meta_id, kind: x.kind, title: x.title, image: x.image, why: "Viste hace poco",
        hero: `https://images.metahub.space/background/medium/${x.meta_id}/img`,
        logo: `https://images.metahub.space/logo/medium/${x.meta_id}/img` }), // con su logo, como las demás: sin él el héroe ponía el título en texto plano
      id: `seed:${x.meta_id}`, seed: x.meta_id, chosen: x.meta_id === s.meta_id }));
    if (related.length || thumbs.length > 1) {
      rows.push({ id: "curated:because", title: `Porque viste ${s.title}`, seal: "trakt", group: "because",
        stage: { title: s.title, kind: s.kind, meta_id: s.meta_id, image: `https://images.metahub.space/background/medium/${s.meta_id}/img`, seeds: thumbs.length },
        items: [...thumbs, ...related.slice(0, 15).map(curatedItem)] });
    }
  }
  // El Top 10 de Netflix (como el Inicio del iPhone: series por omisión, películas con ese filtro), con la cifra grande.
  const topKind = filter === "movie" ? "movie" : "series";
  // T10-1 B: los puestos sin póster van con su número y su nombre (`gaps`); nunca se renumera.
  const top10 = (itemsById[keyOf("chart:netflix", topKind)] || []).filter((i) => i?.meta_id).slice(0, 10);
  if (byId["chart:netflix"] && top10.length) {
    rows.push({ id: "curated:top10", title: `Top 10 en Netflix · ${topKind === "movie" ? "Películas" : "Series"}`, group: "top10", ranked: true, brand: "netflix",
      items: withRankGaps(top10.map((i) => curatedItem(i, { rowTitle: "Top 10" })), gaps[keyOf("chart:netflix", topKind)], { kind: topKind }) });
  }
  // Mi lista: tu watchlist de Trakt, como el iPhone (decisión del 31 oct 2026).
  const pending = byId.watchlist ? ["watchlist", "trakt"] : null;
  // «Para hoy» (el mazo): la que elegiste hoy va primera en Mi lista hasta que cambie el día.
  const tonight = tonightPick();
  const firstTonight = (items) => (tonight ? [...items].sort((a, b) => (b.meta_id === tonight) - (a.meta_id === tonight)) : items);
  if (pending) plain(`mi-lista`, "Mi lista", firstTonight(itemsOf(itemsById, byId[pending[0]], filter)), { seal: pending[1], group: "milista" });
  // Sin «Mi media» (tu carpeta de OneDrive): Fernando, 31 oct 2026, no va en Películas y series.
  for (const [id, seal] of [["recs", "trakt"], ["trend", "trakt"], ["popular", "trakt"], ["cinemeta", "addon"]]) {
    if (byId[id]) plain(id, byId[id].title, itemsOf(itemsById, byId[id], filter), { seal, group: "general" });
  }
  if (byId.fresh) plain("fresh", byId.fresh.title, itemsOf(itemsById, byId.fresh, filter), { seal: "orbital", group: "fresh" });

  const hubs = platformHubs(lists, platforms).map((p) => {
    const pick = p.rankings.find((r) => filter === "all" || r.kind === filter) || p.rankings[0];
    const top = (itemsById[keyOf(pick.listId, pick.kind)] || []).filter((i) => i?.meta_id);
    return card(`collection:platform:${p.brand}`, p.name, { type: "platform", brand: p.brand, logo: p.logo, name: p.name,
      posters: top.slice(0, 3).map(posterOf), detail: pick.label, hub: p }, heroOf(top[0], "Tu plataforma"));
  }).filter((c) => c.collection.posters.length);
  if (hubs.length) rows.push({ id: "curated:platforms", title: "Tus plataformas", group: "platforms", cards: true, items: hubs });

  const collections = (type, title, group) => {
    const items = lists.filter((l) => l.collection === type && (filter === "all" || (l.kinds || ["series", "movie"]).includes(filter) || SPLIT(l)))
      .map((l) => {
        const got = type === "year" ? (years[l.id] || []) : itemsOf(itemsById, l);
        const hero = heroOf(got[0], EYEBROW[type]);
        // Un estudio: su logo (TMDB) en la tarjeta, arriba en el héroe y en su lista, en blanco (mono).
        if (type === "studio" && l.logo) hero.extra = { ...hero.extra, logo: l.logo, logoMono: true };
        // Una temporada dice cuánto falta («En 24 días», como la línea de tiempo del iPhone) antes de su frase.
        const detail = l.when ? `${l.when} · ${l.meta}` : l.meta;
        return card(`collection:${l.id}`, l.title, { type: type === "award" ? "award" : type, name: l.title, detail, statue: l.statue,
          tint: l.tint, count: l.count, logo: l.logo || null, posters: got.slice(0, type === "year" ? 4 : 3).map(posterOf), list: l }, hero);
      }).filter((c) => type === "year" || c.collection.posters.length);
    if (items.length) rows.push({ id: `curated:${group}`, title, group, cards: true, items });
  };
  collections("award", "Premios", "awards");
  collections("studio", "Estudios", "studios");
  collections("genre", "Mejor calificadas por género", "genre-top"); // V2 (TB-50): antes «Lo mejor del género»
  collections("season", "Temporadas", "seasons");
  collections("year", "Por año", "years");

  if (byId.estrenos) plain("estrenos", byId.estrenos.title, itemsOf(itemsById, byId.estrenos), { seal: "trakt", group: "estrenos" });
  // EN5 «Llega pronto» (3 dic 2026): los estrenos de cine con su día y «Avísame». Sin IMDb todavía: no pasan por `itemsOf`.
  const coming = filter === "series" ? [] : (itemsById[keyOf("coming", null)] || []).filter((i) => i?.tmdb_id).map(comingItem);
  if (byId.coming && coming.length) rows.push({ id: "curated:coming", title: "Llega pronto", group: "coming", coming: true, items: coming });

  const listCard = (l, source) => {
    const got = itemsOf(itemsById, l);
    return got.length ? card(`collection:${l.id}`, l.title, { type: "list", name: l.title, source, count: got.length, posters: got.slice(0, 2).map(posterOf), list: l },
      heroOf(got[0], { trakt: "Lista de Trakt", letterboxd: "Lista de Letterboxd" }[source] || "De tus complementos")) : null;
  };
  // Como el iPhone: Tu watchlist, tus favoritos (el corazón), Tus series y luego tus listas personales.
  const traktOrder = (l) => ({ watchlist: 0, "trakt-favorites": 1, mine: 2 })[l.id] ?? 3;
  const trakt = lists.filter((l) => ["watchlist", "trakt-favorites", "mine"].includes(l.id) || l.id?.startsWith("list:"))
    .sort((a, b) => traktOrder(a) - traktOrder(b)).map((l) => listCard(l, "trakt")).filter(Boolean);
  // Próximos estrenos también como tarjeta (como el iPhone, en Listas › Trakt): se abre con un día por pestaña («Semana»).
  const upcoming = byId.estrenos && listCard(byId.estrenos, "trakt");
  if (upcoming) trakt.splice(Math.min(2, trakt.length), 0, upcoming);
  // NU-6: al final de «Lo nuevo de lo tuyo», el mes completo (la cápsula «Noviembre» del iPhone): abre el calendario.
  const nuevoRow = rows.find((r) => r.id === "curated:nuevo");
  if (nuevoRow && upcoming) {
    const month = new Date().toLocaleString("es-MX", { month: "long" });
    const name = `${month.charAt(0).toUpperCase()}${month.slice(1)}`;
    nuevoRow.items = [...nuevoRow.items, { ...upcoming, title: name, collection: { ...upcoming.collection, name } }];
  }
  if (trakt.length) rows.push({ id: "curated:lists-trakt", title: "Listas de Trakt", group: "lists", cards: true, items: trakt });
  // Tus listas de Letterboxd (como el iPhone, en Tus listas): solo leer.
  const letterboxd = lists.filter((l) => l.id?.startsWith("letterboxd:")).map((l) => listCard(l, "letterboxd")).filter(Boolean);
  if (letterboxd.length) rows.push({ id: "curated:lists-letterboxd", title: "Listas de Letterboxd", group: "lists", cards: true, items: letterboxd });
  const fromAddons = lists.filter((l) => l.id?.startsWith("addon:")).map((l) => listCard(l, "addon")).filter(Boolean);
  if (fromAddons.length) rows.push({ id: "curated:lists-addons", title: "De tus complementos", group: "lists", cards: true, items: fromAddons });

  return freshRows(rows).map((row) => ({ ...row, centered: CENTERED.has(row.group) }));
}

/** Cuántos títulos de una fila cuentan como «lo que abre»: los que se ven en la tele sin moverte. */
export const FRESH_LEAD = 5;

/**
 * Cada fila abre con algo nuevo (como el iPhone, 849ee548): un título que ya abrió una fila de arriba baja al final de la
 * siguiente (no se pierde). Solo las filas de títulos sueltos; los rankings (Top 10), la línea de tiempo, el escenario de
 * «Porque viste», «Llega pronto» y las de tarjetas no se tocan: su orden dice algo.
 */
export function freshRows(rows) {
  const shown = new Set();
  return rows.map((row) => {
    const plainRow = !row.ranked && !row.timeline && !row.stage && !row.coming && !row.cards && Array.isArray(row.items);
    if (!plainRow) return row;
    const fresh = row.items.filter((i) => !shown.has(i.meta_id));
    const items = shown.size ? [...fresh, ...row.items.filter((i) => shown.has(i.meta_id))] : row.items;
    items.slice(0, FRESH_LEAD).forEach((i) => i.meta_id && shown.add(i.meta_id));
    return items === row.items ? row : { ...row, items };
  });
}

/** El primer renglón del grupo anterior / siguiente (LT/RT); null si no hay. */
/**
 * «Porque viste» en escenario (una fila: tus últimos títulos a la izquierda y lo sugerido a la derecha). Dónde estás: «seeds»
 * (en tus títulos), «related» (en lo sugerido) o null (otra fila).
 */
export function stageSide(row, c) {
  const seeds = row?.stage?.seeds ?? 0;
  if (!seeds || row.items.length <= seeds) return null;
  return c < seeds ? "seeds" : "related";
}

/**
 * LT/RT dentro de «Porque viste»: RT salta de tus títulos a lo sugerido y LT regresa al título elegido. Devuelve la columna a la
 * que se salta, o null si ya estás del lado al que apunta el botón (entonces toca pasar de grupo, como en las demás filas).
 */
export function stageJump(row, c, step) {
  const side = stageSide(row, c);
  if (!side) return null;
  if (step > 0) return side === "seeds" ? row.stage.seeds : null;
  if (side === "seeds") return null;
  const chosen = row.items.findIndex((item, n) => n < row.stage.seeds && item.chosen);
  return chosen >= 0 ? chosen : 0;
}

export function groupJump(rows, r, step) {
  const groupAt = (i) => rows[i]?.group ?? rows[i]?.id;
  const here = groupAt(r);
  let i = r;
  if (step > 0) { while (i < rows.length && groupAt(i) === here) i++; return i < rows.length ? i : null; }
  while (i >= 0 && groupAt(i) === here) i--;
  if (i < 0) return null;
  const target = groupAt(i);
  while (i > 0 && groupAt(i - 1) === target) i--;
  return i;
}

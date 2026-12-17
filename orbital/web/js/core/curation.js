/**
 * Películas y series · piezas de la curaduría: un título de Para ti con la forma del catálogo (curatedItem), Destacados,
 * Por género y el próximo estreno. El orden y las filas de la sección viven en media-plan.js (el del iPhone).
 */
import { RANK_REASON } from "./format.js";
import { knownName } from "./title-names.js";

/** Las tendencias de una plataforma (JustWatch) mandan; lo popular en esa plataforma (TMDB) solo si no las hay. */
const BRAND_FALLBACK = new Set(["netflix", "disney", "hbo", "prime", "appletv", "paramount"]);

const KIND_LABEL = { movie: "Película", series: "Serie" };

/** Una sugerencia de Para ti con la forma de un título del catálogo: la tarjeta, la ficha (X) y el héroe la entienden.
 * `rowTitle`: el nombre de la fila donde va; su porqué («En tendencia») no se repite si es el mismo. */
export function curatedItem(item, { rowTitle = null } = {}) {
  const kind = item.kind === "series" ? "series" : "movie";
  const fold = (text) => String(text || "").toLowerCase().split(" · ")[0].trim();
  const why = item.why && !(rowTitle && fold(rowTitle).startsWith(fold(item.why))) ? item.why : undefined;
  // Un capítulo (los especiales de Los Simpson de «Esta semana»): su nombre y «T7 E11», no el de la serie ni «Serie · 1995»,
  // y su ficha abre en ese capítulo (`extra.video_id`), como el iPhone.
  // Solo un capítulo de verdad: toda serie trae `video_id` («tt…:1:1» o el que sigues, `video_item`), pero su `key` es la de
  // la serie («video:tt…»); la de un capítulo de una lista es la del capítulo («video:tt0096697:7:11», `_canon_item`).
  const episode = item.video_id && item.video_id !== item.meta_id && (!item.key || item.key === `video:${item.video_id}`) ? item.video_id : null;
  return {
    // R3-8: el nombre que trajo la ficha, si ya se sabe (core/title-names.js): el mismo en la fila y en la ficha.
    id: `cinemeta:${kind}:${item.meta_id}`, title: (!episode && knownName(item.meta_id)) || item.title, source: "cinemeta", kind, meta_id: item.meta_id,
    image: item.image, hero: item.hero, rank: item.rank ?? undefined, trend: item.trend ?? undefined,
    // Para ordenar y filtrar una lista abierta (list-screen), y la placa del año del premio o el día del estreno.
    year: item.year ?? undefined, rating: item.rating ?? undefined, genres: item.genres ?? undefined,
    award_year: item.award_year ?? undefined, day_label: item.day_label ?? undefined,
    subtitle: episode ? item.episode || item.detail || "" : [KIND_LABEL[kind], item.year].filter(Boolean).join(" · "),
    // El destacado no pone el nombre de una lista de Trakt o de un complemento («En «RT: Certified Fresh»»), como el iPhone;
    // «Recomendada» y «En tendencia» sí se quedan. «N.º 1 en Netflix» ya no (P-A, Fernando, 30 nov 2026: el puesto lo dice la fila).
    // El héroe dice solo el año (Fernando, 11 nov 2026: deshace T10, que ponía Trakt, géneros y duración).
    extra: { kind, meta_id: item.meta_id, ...(episode ? { video_id: episode } : {}), year: item.year, description: item.overview || "", logo: item.logo,
      eyebrow: item.in_list || RANK_REASON.test(why || "") ? undefined : why },
  };
}

/**
 * T10-1 B (Fernando, 6 dic 2026): un puesto del Top 10 sin póster (Orbital no lo identificó, es otra temporada de una serie que
 * ya está o lo quitaste con «No me interesa») conserva su número oficial y lleva una tarjeta con su nombre; A (el clic o el
 * dedo) lo busca. Nunca se renumera: 1, 2, 3, 4 (el nombre), 5…
 */
export function rankGapItem(gap, { kind = "series", list = "top10" } = {}) {
  return {
    id: `search:${list}:${kind}:${gap.rank}`, source: "search", query: gap.title, title: gap.title, rank: gap.rank, kind,
    subtitle: "Buscar", gap: true, ...(gap.poster ? { image: gap.poster } : {}),
    extra: { kind, eyebrow: `N.º ${gap.rank}`, description: "No lo encontré en el catálogo: búscalo por su nombre." },
  };
}

/** Un ranking con sus huecos (T10-1 B): los títulos y las tarjetas con nombre, en el orden de sus puestos (hasta `limit`). */
export function withRankGaps(items, gaps = [], { kind, list, limit = 10 } = {}) {
  const taken = new Set(items.map((i) => i.rank).filter(Number.isInteger));
  const holes = (gaps || []).filter((g) => Number.isInteger(g?.rank) && g.title && !taken.has(g.rank)).map((g) => rankGapItem(g, { kind, list }));
  return [...items, ...holes].sort((a, b) => (a.rank ?? Infinity) - (b.rank ?? Infinity)).slice(0, limit);
}

/**
 * Estantes por género (lo más visto de cada uno en el catálogo de Stremio), al final de la curaduría. Los mismos 19 del
 * iPhone en su orden (31 oct 2026: antes 10); «Musical» solo va en el iPhone, porque el catálogo de Stremio no lo tiene.
 */
export const GENRE_SHELVES = [
  { genre: "Action", kind: "movie", title: "Acción" },
  { genre: "Adventure", kind: "movie", title: "Aventura" },
  { genre: "Comedy", kind: "movie", title: "Comedia" },
  { genre: "Drama", kind: "movie", title: "Drama" },
  { genre: "Sci-Fi", kind: "movie", title: "Ciencia ficción" },
  { genre: "Fantasy", kind: "movie", title: "Fantasía" },
  { genre: "Horror", kind: "movie", title: "Terror" },
  { genre: "Thriller", kind: "movie", title: "Suspenso" },
  { genre: "Mystery", kind: "movie", title: "Misterio" },
  { genre: "Crime", kind: "movie", title: "Crimen" },
  { genre: "Romance", kind: "movie", title: "Romance" },
  { genre: "Animation", kind: "movie", title: "Animación" },
  { genre: "Family", kind: "movie", title: "Familia" },
  { genre: "Documentary", kind: "movie", title: "Documental" },
  { genre: "Biography", kind: "movie", title: "Biografía" },
  { genre: "History", kind: "movie", title: "Historia" },
  { genre: "War", kind: "movie", title: "Bélica" },
  { genre: "Western", kind: "movie", title: "Western" },
  { genre: "Sport", kind: "movie", title: "Deportes" },
];

/** El arte de cada género: el mismo del iPhone (Grok Imagine, dirección cinematográfica; orbital/web/img/genres). */
export const genreArt = (genre) => `img/genres/genre-${genre.toLowerCase().replace(/[^a-z0-9]/g, "")}.jpg`;

/**
 * «Por género» (como Explora del iPhone): una tarjeta con arte por género, con su nombre encima; elegirla lleva a su
 * estante (abajo). Y los estantes de cada género (los títulos ya vienen con la forma del catálogo).
 */
export function genreRows(itemsByGenre, limit = 15) {
  const shelves = GENRE_SHELVES.map((g) => ({ id: `curated:genre:${g.genre}`, title: g.title, items: (itemsByGenre[g.genre] || []).slice(0, limit) }))
    .filter((row) => row.items.length);
  if (shelves.length < 2) return shelves;
  const tiles = GENRE_SHELVES.filter((g) => shelves.some((row) => row.id === `curated:genre:${g.genre}`)).map((g) => ({
    id: `genre:${g.genre}`, title: g.title, label: g.title, source: "genre", genre: g.genre, subtitle: "Lo más visto en el catálogo",
    image: genreArt(g.genre), hero: genreArt(g.genre),
  }));
  return [{ id: "curated:genres", title: "Por género", items: tiles }, ...shelves];
}

/** Las listas cuyo N.º 1 entra al carrusel de destacados: el Top 10 de Netflix y lo más visto de cada plataforma. */
const SPOTLIGHT = (id) => id === "chart:netflix" || id.startsWith("jw:") || BRAND_FALLBACK.has(id);

/**
 * «Destacados» (como el carrusel del destacado en el iPhone): el N.º 1 de cada plataforma, con su arte ancho; arriba de la
 * sección, y avanza solo si te quedas en esa fila (main.js). Sin «N.º 1 en Netflix» arriba (P-A, 30 nov 2026).
 */
export function spotlightRow(picked, itemsById, limit = 6) {
  const items = [];
  for (const l of picked.filter((x) => SPOTLIGHT(x.id))) {
    const first = (itemsById[l.id] || []).find((i) => i && i.meta_id && i.kind !== "game");
    if (!first || items.some((i) => i.meta_id === first.meta_id)) continue;
    const item = curatedItem(first);
    items.push({ ...item, image: first.hero || first.image, rank: undefined, trend: undefined });
    if (items.length >= limit) break;
  }
  return items.length >= 2 ? { id: "curated:spotlight", title: "Destacados", items, spotlight: true } : null;
}

/** Elegiste otro póster o fondo para un título: los estantes ya cargados (`lists`: lista → títulos) lo toman en su lugar.
 * `url` null = «El de siempre»: no se sabe cuál era, así que esos estantes se vuelven a pedir. Devuelve qué listas lo traían. */
export function pickArt(lists, metaId, which, url) {
  const field = which === "background" ? "hero" : "image";
  const touched = [];
  for (const [key, items] of Object.entries(lists)) {
    if (!items.some((i) => i.meta_id === metaId)) continue;
    touched.push(key);
    if (url) lists[key] = items.map((i) => (i.meta_id === metaId ? { ...i, [field]: url } : i));
  }
  return touched;
}

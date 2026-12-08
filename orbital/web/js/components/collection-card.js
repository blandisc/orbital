import { wordmark } from "../core/format.js";
import { h, svg } from "../core/dom.js";
import { ICONS } from "../core/icons.js";
import { sized } from "../core/images.js";
import { fitLines } from "./ui.js";

/**
 * Tarjetas de colección de Películas y series (las mismas del iPhone: FanCard, AwardCard, YearCard, ListCard, BecauseCard).
 * Cada una es una lista: A la abre completa (list-screen). Van en filas como las portadas (shelf), con su propia proporción.
 *
 * item.collection = {
 *   type: "platform" | "studio" | "award" | "year" | "genre" | "season" | "list" | "seed",
 *   posters: [url…],            // el top 3 en abanico, los 4 del año o los 2 de la pila
 *   logo?, brand?,              // plataforma: su logo y su color (el halo)
 *   statue?, tint?,             // premio: la estatuilla real y su halo (gold | silver | bronze)
 *   name, detail?, count?,      // lo que dice
 *   source?,                    // lista: su sello (trakt | addon | orbital)
 * }
 */

/** Ancho / alto de cada tarjeta (la fila mide con esto, como con la proporción de un póster). */
export const COLLECTION_RATIO = { platform: 1.45, studio: 1.45, award: 1.45, year: 1, genre: 1.45, season: 1.45, list: 1.7, seed: 1.3 };

/** El halo de cada una, de los tokens (los mismos colores que el iPhone). */
const HALO = {
  netflix: "var(--platform-netflix)", prime: "var(--platform-prime)", disney: "var(--platform-disney)", hbo: "var(--platform-hbo)",
  paramount: "var(--platform-paramount)", appletv: "var(--platform-other)",
  gold: "var(--color-award-gold)", silver: "var(--color-award-silver)", bronze: "var(--color-award-bronze)",
  studio: "var(--color-studio-halo)",
  // Cada temporada con su color (Halloween naranja, Día de Muertos rosa mexicano, Navidad verde…); los géneros, neutros.
  "season-halloween": "var(--color-season-halloween)", "season-muertos": "var(--color-season-muertos)",
  "season-navidad": "var(--color-season-navidad)", "season-sanvalentin": "var(--color-season-sanvalentin)",
  "season-verano": "var(--color-season-verano)",
};

/** El color de cada género y cada temporada por su slug (como DS.Collections.artTint del iPhone): las tarjetas de género y
 *  las listas de «Esta semana», que llevan uno de estos íconos (Fernando, 23 nov 2026: «se ven todos grises»). */
const ART_HALO = {
  accion: "var(--color-genre-accion)", aventura: "var(--color-genre-aventura)", animacion: "var(--color-genre-animacion)",
  comedia: "var(--color-genre-comedia)", crimen: "var(--color-genre-crimen)", documental: "var(--color-genre-documental)",
  drama: "var(--color-genre-drama)", familia: "var(--color-genre-familia)", fantasia: "var(--color-genre-fantasia)",
  terror: "var(--color-genre-terror)", misterio: "var(--color-genre-misterio)", romance: "var(--color-genre-romance)",
  "ciencia-ficcion": "var(--color-genre-ciencia-ficcion)", suspenso: "var(--color-genre-suspenso)",
  halloween: HALO["season-halloween"], muertos: HALO["season-muertos"], navidad: HALO["season-navidad"],
  sanvalentin: HALO["season-sanvalentin"], verano: HALO["season-verano"],
};

/** «season:halloween» → «season-halloween»: su halo, si es temporada. */
const iconOf = (c) => String(c.list?.id || "").replace(":", "-");

/** Los 19 íconos a color de Temporadas y Géneros, los mismos del iPhone (Grok Imagine, estilo C; design/iconos-grok en la
 *  rama del iPhone): img/collections/<slug>.png, con los slugs de GENRES y SEASONS de orbital/library/tmdb.py. */
const EMBLEMS = new Set(["accion", "aventura", "animacion", "comedia", "crimen", "documental", "drama", "familia", "fantasia",
  "terror", "misterio", "romance", "ciencia-ficcion", "suspenso", "halloween", "muertos", "navidad", "sanvalentin", "verano"]);
const emblemOf = (c) => artEmblem(String(c.list?.id || "").split(":")[1] || "");

/** El ícono a color de un género o una temporada (su slug), o null si no hay. */
export const artEmblem = (slug) => (EMBLEMS.has(slug) ? `img/collections/${slug}.png` : null);
/** Su color (un token), o null. */
export const artHalo = (slug) => ART_HALO[slug] ?? null;

/** El nombre de un premio estilizado, como el logo de un título: con remate, en mayúsculas y con el degradado de su metal
 *  (oro, plata para el Emmy, bronce para el BAFTA y el Ariel). En la tarjeta, arriba en el héroe y en su lista. */
const METAL = { gold: "award-wordmark award-wordmark--gold", silver: "award-wordmark award-wordmark--silver",
  bronze: "award-wordmark award-wordmark--bronze" };
export function AwardWordmark(name, tint = "gold", extra = "") {
  return h("span", { class: [METAL[tint] || METAL.gold, extra], "aria-label": name }, wordmark(name));
}

/** El sello de origen junto a un título (Trakt, Letterboxd, tus complementos o tu Orbital), como SourceBadge del iPhone: su logo en sus
 * colores, sin placa (Fernando, 2 nov: dice de dónde viene sin gritar). Orbital, su planeta en el azul de Orbital. */
const SOURCE = {
  trakt: ["Trakt", "img/ratings/trakt.svg"], letterboxd: ["Letterboxd", "img/ratings/letterboxd.svg"],
  addon: ["Tus complementos", null, "addon"], orbital: ["Orbital", null],
  realdebrid: ["Real-Debrid", null, "cloudDownload"], // sin logo propio: su nube (la de «Tus pedidos»)
  torbox: ["TorBox", null, "cloudDownload"], alldebrid: ["AllDebrid", null, "cloudDownload"], // 18 nov: las otras dos nubes
};
export function SourceBadge(source) {
  const [name, logo, icon = "mark"] = SOURCE[source] ?? [];
  if (!name) return null;
  if (logo) return h("img", { class: `source-logo source-logo--${source}`, src: logo, alt: `De ${name}` });
  return h("span", { class: `source-logo source-logo--${source}`, role: "img", "aria-label": `De ${name}` }, svg(ICONS[icon]));
}

const POSTER_CLASS = ["collection__poster collection__poster--1", "collection__poster collection__poster--2",
  "collection__poster collection__poster--3", "collection__poster collection__poster--4"];

function poster(url, i) {
  const img = h("img", { class: POSTER_CLASS[i], src: sized(url, 200), alt: "", decoding: "async" });
  img.addEventListener("error", () => img.classList.add("collection__poster--missing"), { once: true });
  return img;
}

/** El abanico: el del medio al frente y los de los lados inclinados detrás (FanCard). */
const fan = (posters) => h("span", { class: "collection__fan", "aria-hidden": "true" },
  posters.slice(0, 3).map((url, i) => poster(url, [1, 0, 2][i] ?? i)));

function brandMark(c, { mono = false, fallback = "collection__name" } = {}) {
  if (!c.logo) return h("span", { class: fallback }, c.name);
  const img = h("img", { class: ["collection__logo", mono && "collection__logo--mono"], src: c.logo, alt: c.name, decoding: "async" });
  img.addEventListener("error", () => img.replaceWith(h("span", { class: fallback }, c.name)), { once: true });
  return img;
}

function body(c) {
  const posters = (c.posters || []).filter(Boolean);
  switch (c.type) {
    case "platform":
      return [h("span", { class: "collection__glow", "aria-hidden": "true" }), fan(posters), h("span", { class: "collection__foot" }, brandMark(c))];
    case "studio":
      // El logo del estudio (en blanco); sin logo, su nombre en cápsula.
      return [h("span", { class: "collection__glow", "aria-hidden": "true" }), fan(posters),
        h("span", { class: "collection__foot" }, brandMark(c, { mono: true, fallback: "collection__capsule" }))];
    case "genre":
    case "season": {
      // El mismo abanico que un estudio y, al frente, su ícono a color con el nombre debajo (como el logo de un estudio;
      // los mismos íconos que el iPhone, tal cual: sin filtro). Sin ícono, el nombre en la cápsula.
      const emblem = emblemOf(c);
      return [h("span", { class: "collection__glow", "aria-hidden": "true" }), fan(posters),
        h("span", { class: "collection__foot" }, emblem
          ? [h("img", { class: "collection__emblem", src: emblem, alt: "", decoding: "async" }), fitLines(h("span", { class: "collection__name" }, c.name))]
          : h("span", { class: "collection__capsule" }, c.name))];
    }
    case "award":
      return [h("span", { class: "collection__glow", "aria-hidden": "true" }), fan(posters),
        c.statue && h("img", { class: "collection__statue", src: c.statue, alt: "", decoding: "async" }),
        h("span", { class: "collection__foot collection__foot--start" },
          AwardWordmark(c.name, c.tint), c.detail && h("span", { class: "collection__detail" }, c.detail))];
    case "year":
      return [h("span", { class: "collection__grid", "aria-hidden": "true" }, posters.slice(0, 4).map(poster)),
        h("span", { class: "collection__year" }, c.name)];
    case "list":
      return [h("span", { class: "collection__stack", "aria-hidden": "true" }, posters.slice(0, 2).reverse().map((url, i) => poster(url, i))),
        h("span", { class: "collection__text" },
          fitLines(h("span", { class: "collection__name" }, c.name)),
          h("span", { class: "collection__meta" }, SourceBadge(c.source), c.count != null && h("span", { class: "collection__count" }, String(c.count))))];
    case "seed":
      return [posters[0] && poster(posters[0], 0),
        h("span", { class: "collection__text" }, h("span", { class: "collection__detail" }, "Porque viste"), fitLines(h("span", { class: "collection__name" }, c.name)),
          c.detail && h("span", { class: "collection__detail" }, c.detail))];
    default:
      return [];
  }
}

const TYPE_CLASS = {
  platform: "card--collection card--fan", studio: "card--collection card--fan card--studio", award: "card--collection card--fan card--award",
  year: "card--collection card--year", genre: "card--collection card--fan card--studio", season: "card--collection card--fan card--studio",
  list: "card--collection card--list", seed: "card--collection card--seed",
};

/** Una tarjeta de colección. Mismo contrato que Card: un botón con `dataset.ratio` (la fila lo usa para medir). */
export function CollectionCard(item, { onPress } = {}) {
  const c = item.collection;
  const halo = HALO[c.brand] || HALO[c.tint] || (c.type === "season" && HALO[iconOf(c)])
    || (c.type === "genre" && artHalo(String(c.list?.id || "").split(":")[1] || ""))
    || (c.type === "studio" || c.type === "genre" || c.type === "season" ? HALO.studio : null);
  const card = h("button", {
    class: ["card", "card--has-art", TYPE_CLASS[c.type]], type: "button", "aria-label": c.label || item.title, onClick: onPress,
    style: halo ? { "--halo": halo } : null,
  }, body(c));
  const ratio = COLLECTION_RATIO[c.type] ?? 1.45;
  card.dataset.ratio = String(ratio);
  card.style.setProperty("--ratio", String(ratio));
  return card;
}

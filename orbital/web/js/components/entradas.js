import { curatedItem } from "../core/curation.js";
import { h, svg } from "../core/dom.js";
import { trimmedLogo } from "../core/foryou.js";
import { sized } from "../core/images.js";
import { ICONS } from "../core/icons.js";
import { ArtFrame } from "./art-frame.js";
import { Card } from "./card.js";
import { Button } from "./button.js";
import { Eyebrow, fitLine, fitLines } from "./ui.js";

/**
 * Las entradas de recomendación que la TV no tenía (plan del motor, 2–3 dic 2026), como `Entradas*.swift` del iPhone. Cada
 * una se arma sobre las piezas de siempre (`Card`, `Eyebrow`, `Button`) y solo agrega lo suyo:
 *
 * - `ComingCard` (EN5 «Llega pronto»): el póster de un estreno con su campana en la esquina y «12 dic · en 9 días».
 * - `sagaEntry`, `sagaParts` (EN6 · SG-E «Para terminar»): la saga como entrada de Explorar y sus partes, en orden. El momento
 *   también vive en Explorar (11 dic 2026: ninguna entrada en el Inicio).
 * - `TonightBand` (EN8 «Para esta noche», la banda de Para ti, debajo del mosaico, en su `ArtFrame`).
 */

/** «Avísame» / «Te aviso ese día»: lo que dice la campana de un estreno (las palabras del iPhone). */
export const remindLabel = (on) => (on ? "Te aviso ese día" : "Avísame");

/**
 * EN5 «Llega pronto» (Fernando, 3 dic 2026, como `ComingSoonEntry` del iPhone): un póster como el de cualquier fila, no un
 * paisaje. La campana va en la esquina del póster, en vidrio que se lee sobre cualquier arte (pedido el aviso, se rellena y
 * se pone turquesa) y, arriba del póster, la fecha y cuánto falta: «12 dic  en 9 días» («mañana», «hoy»). A, el clic o el toque abren su ficha; la
 * campana se pide con Y (o tocándola, o con el clic). `onRemind`: lo que hace la campana con el clic o el dedo.
 */
export function ComingCard(item, options = {}) {
  const c = item.coming;
  const card = Card(item, options);
  card.classList.add("card--coming");
  card.setAttribute("aria-label", `${item.title}: ${c.when}. ${remindLabel(c.reminded)}`);
  const bell = h("span", { class: ["coming__bell", c.reminded && "coming__bell--on"], role: "button", "aria-label": remindLabel(c.reminded) },
    svg(ICONS.bell));
  // Una pieza de adentro que no abre la tarjeta: detiene su clic (card.js · delegate).
  bell.addEventListener("click", (event) => { event.stopPropagation(); options.onRemind?.(); });
  // Pasada del 6 dic 2026: la fecha va arriba del póster, como el día de «Lo nuevo de lo tuyo»: «8 dic» en blanco y «en 2 días»
  // tenue, en un renglón. Antes iba en una placa gris sobre el arte y tapaba el nombre impreso del póster. Enfocada, se va: lo
  // de arriba ya dice la fecha entera.
  // QA 7 dic 2026: del ancho de su póster, en un renglón que se achica antes de cortarse (regla 16); si «22 dic  en 16 días» ni
  // así cabe, «en 16 días» se va entero (entradas.css).
  const left = h("span", { class: "coming__left" }, c.left);
  const when = fitLine(h("span", { class: ["coming__when", c.reminded && "coming__when--on"] }, h("b", { class: "coming__day" }, `${c.day} ${c.month}`), left));
  card.append(bell, when);
  requestAnimationFrame(() => { left.hidden = !!when.clientWidth && when.scrollWidth > when.clientWidth + 1; }); // después de fitLine
  return card;
}

/**
 * Las películas de una saga como títulos (para A, el clic y lo de arriba), de `/api/foryou/saga`: primero la que sigue y
 * luego las que ya viste, en orden.
 */
export function sagaItems(saga) {
  const item = (p) => {
    const base = curatedItem({ meta_id: p.imdb, kind: "movie", title: p.title, image: p.poster, hero: p.backdrop, year: p.year,
      // `p.logo` ya es la dirección: el de metahub si dice su nombre en español, si no el de TMDB en tu idioma (7 dic 2026).
      logo: p.logo || null, why: "Para terminar" });
    return { ...base, extra: { ...base.extra, seen: p.seen } };
  };
  return [item(saga.next), ...saga.parts.filter((p) => p.seen).map(item)];
}

/** SG-E (Fernando, 9 dic 2026): la saga vive en Explorar, después de la temporada y antes de «Para hoy», como una entrada
 * más (su nombre, la frase tuya en turquesa y sus partes). Sin la que sigue, no hay entrada. */
export function sagaEntry(saga) {
  if (!saga?.next || !saga.parts?.length) return null;
  return { id: `saga:${saga.next.imdb}`, family: "saga", section: "saga", title: sagaName(saga.name || ""), eyebrow: sagaPhrase(saga),
    meta: "Para terminar", total: saga.parts.length, unit: "películas",
    picks: saga.parts.map((p) => ({ meta_id: p.imdb, kind: "movie", title: p.title, image: p.poster })), saga };
}

/** «Beetlejuice - Colección» → «Beetlejuice»: el «Colección» de TMDB sobra junto a «Para terminar» (`SagaMosaic.cleanName`). */
export function sagaName(name) {
  for (const tail of [" - Colección", " – Colección", " Collection", " (Colección)", ": colección", ": Colección"]) {
    if (name.endsWith(tail)) return name.slice(0, -tail.length);
  }
  return name.startsWith("Colección ") ? name.slice("Colección ".length) : name;
}

/** La frase tuya: lo que te falta dicho como lo diría alguien (`SagaMosaic.phrase`). «Te quedaste en la primera» solo si
 * la que viste es la primera de verdad: con la segunda vista y la primera pendiente (Dune), el iPhone también la decía, y
 * no cuadraba con la línea turquesa en la primera miniatura (avisado al iPhone, registro de paridad). */
export function sagaPhrase(saga) {
  const left = saga.total - saga.seen;
  if (saga.seen === 1 && saga.parts?.[0]?.seen) return "Te quedaste en la primera";
  if (left === 1) return "Solo te falta una";
  return `Te faltan ${left}`;
}

/** Las partes de la saga, todas en orden, como títulos (`saga.parts`): cada una sabe si ya la viste, si es la que sigue y si
 * es la última (la línea de la secuencia termina en ella). */
export function sagaParts(saga) {
  const name = sagaName(saga.name || "");
  return saga.parts.map((p, i) => ({ ...sagaItems({ next: p, parts: [] })[0], subtitle: p.year ? String(p.year) : "",
    saga: { seen: !!p.seen, next: p.imdb === saga.next.imdb, last: i === saga.parts.length - 1, short: sagaPartName(p.title, name) } }));
}

/**
 * El nombre de una parte sin el de su saga, que ya va arriba de la fila (6 dic 2026: bajo cinco pósters se leía cinco veces
 * «Harry Potter y la…» y el final, lo que las distingue, se cortaba): «Harry Potter y la piedra filosofal» → «La piedra
 * filosofal», «El señor de los anillos: las dos torres» → «Las dos torres», «Dune: Parte dos» → «Parte dos». Si no queda nada
 * propio («Dune», «Beetlejuice Beetlejuice»), el nombre entero.
 */
export function sagaPartName(title, name) {
  const fold = (t) => t.normalize("NFD").replace(/[\u0300-\u036f]/g, "").toLowerCase();
  if (!title || !name || !fold(title).startsWith(fold(name))) return title;
  const rest = title.slice(name.length).replace(/^[\s:,.\-–—]+/, "").replace(/^(y|and)\s+/i, "").trim();
  if (rest.length < 3 || fold(rest) === fold(name)) return title;
  return rest[0].toUpperCase() + rest.slice(1);
}

/** Lo que dice arriba de «Para esta noche»: el ánimo del día o, sin uno, lo de siempre (las palabras del iPhone). */
export const tonightEyebrow = (tonight) => tonight?.mood?.label || "Lo que todos están viendo";

export const BAND_COUNT = 5; // DS.Entrada.bandCount

/**
 * EN8 «Para esta noche» (PV-A, Fernando, 3 dic 2026; como `AtmosphereBand` + `ForYouBand` del iPhone, 0b4cdc36): una franja
 * fija debajo del mosaico de Para ti con cinco tendencias que no salen en otra fila, elegidas por el ánimo del día
 * (`/api/foryou/tonight`). De fondo, la enfocada borrosa y oscura que se desvanece arriba y abajo (FR-A); a la izquierda, solo
 * su arte grande en paisaje con su logo, grande y centrado abajo, sin año ni duración (Fernando, 7 dic 2026, como el iPhone en
 * fd83c9ae; sin logo, su nombre en el mismo lugar) (Fernando, 4 dic 2026: sin «Ver ahora» y sin marco doble; A, el clic o el toque abren
 * su ficha, donde está «Ver»); a la derecha el ánimo en turquesa, «Para esta noche» y las cinco en póster enteros, en 2:3 (la enfocada entera, las
 * demás apagadas). `focused`: el lugar enfocado, o -1 si el foco está en el mosaico (la banda se ve, sin foco).
 */
export function TonightBand(tonight, { focused = -1, onPick = null, onTitle = null } = {}) {
  const items = (tonight?.items || []).slice(0, BAND_COUNT);
  const at = Math.min(Math.max(0, focused), items.length - 1);
  const lit = items[at];
  const logo = lit?.logo ? trimmedLogo(lit.logo) : null;
  const name = () => fitLines(h("span", { class: "band__title" }, lit?.title)); // centrado abajo, sin cortarse (regla 16)
  const hero = h("button", { class: "band__hero", type: "button", tabindex: "-1", "aria-label": lit?.title, onClick: () => onTitle?.(lit) },
    lit?.hero && h("img", { class: "band__still", src: sized(lit.hero, innerWidth * 0.4), alt: "", decoding: "async" }),
    logo ? h("img", { class: "band__logo", src: logo, alt: lit.title, decoding: "async", onError: (e) => e.target.replaceWith(name()) }) : name());
  const posters = items.map((item, i) => h("button", {
    class: ["band__poster", i === at && "band__poster--lit", focused === i && "is-focused"], type: "button", tabindex: "-1",
    "aria-label": item.title, "aria-current": i === at ? "true" : null, onClick: () => onPick?.(i),
  }, h("img", { src: sized(item.image, innerWidth * 0.12), alt: "", decoding: "async" })));
  return h("section", { class: ["band", focused >= 0 && "band--active"], "aria-label": "Para esta noche" },
    lit?.hero && h("img", { class: "band__atmosphere", src: sized(lit.hero, 480), alt: "", decoding: "async" }),
    hero,
    h("div", { class: "band__side" },
      h("div", { class: "band__head" },
        Eyebrow(tonightEyebrow(tonight), { className: "band__reason" }),
        h("h2", { class: "band__name" }, "Para esta noche")),
      h("div", { class: "band__track", role: "group" }, posters)));
}

/** Cambia la campana de una tarjeta ya puesta (sin rearmar la fila). */
export function setReminded(card, item, on) {
  item.coming.reminded = on;
  const bell = card.querySelector(".coming__bell");
  if (!bell) return;
  bell.classList.toggle("coming__bell--on", on);
  bell.setAttribute("aria-label", remindLabel(on));
  card.querySelector(".coming__when")?.classList.toggle("coming__when--on", on);
  card.setAttribute("aria-label", `${item.title}: ${item.coming.when}. ${remindLabel(on)}`);
}

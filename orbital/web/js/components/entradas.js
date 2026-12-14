import { curatedItem } from "../core/curation.js";
import { h, svg } from "../core/dom.js";
import { ICONS } from "../core/icons.js";
import { Card } from "./card.js";
import { Button } from "./button.js";
import { fitLine } from "./ui.js";

/**
 * Las entradas de recomendación que la TV no tenía (plan del motor, 2–3 dic 2026), como `Entradas*.swift` del iPhone. Cada
 * una se arma sobre las piezas de siempre (`Card`, `Eyebrow`, `Button`) y solo agrega lo suyo:
 *
 * - `ComingCard` (EN5 «Llega pronto»): el póster de un estreno con su campana en la esquina y «12 dic · en 9 días».
 * - `sagaEntry`, `sagaParts`, `sagaStart` (EN6 · SG-E «Para terminar»): la saga como entrada de Colecciones y como fila de
 *   Películas y series, con sus partes en orden y el foco en la que sigue. El momento también (11 dic 2026: ninguna entrada en el Inicio; EX-M: Explorar es solo el
 *   mosaico y las entradas son filas de Películas y series, en main.js · entryRows).
 * - `tonightEyebrow` (EN8 «Para esta noche»): el porqué de su fila en Películas y series (ya no es una banda de Para ti).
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

/** SG-E (Fernando, 9 dic 2026): la saga vive en Colecciones, después de la temporada y antes de «Para hoy», como una entrada
 * más (su nombre, la frase tuya en turquesa y sus partes). Sin la que sigue, no hay entrada. */
export function sagaEntry(saga) {
  if (!saga?.next || !saga.parts?.length) return null;
  return { id: `saga:${saga.next.imdb}`, family: "saga", section: "saga", title: sagaName(saga.name || ""), eyebrow: sagaPhrase(saga),
    meta: "Para terminar", total: saga.parts.length, unit: "películas",
    picks: saga.parts.map((p) => ({ meta_id: p.imdb, kind: "movie", title: p.title, image: p.poster, seen: !!p.seen })), saga };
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
 * SF-A (ronda 3, 14 dic 2026: la saga abría con el foco en una parte que ya viste): dónde empieza el foco en las partes de una
 * saga (`sagaParts`): en la que sigue; sin ella, en la primera que no has visto; si las viste todas, en la primera.
 */
export function sagaStart(parts) {
  const at = (test) => (parts || []).findIndex(test);
  const next = at((p) => p.saga?.next);
  if (next >= 0) return next;
  return Math.max(0, at((p) => p.saga && !p.saga.seen));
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

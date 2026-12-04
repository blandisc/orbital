import { curatedItem } from "../core/curation.js";
import { h, svg } from "../core/dom.js";
import { momentSpan } from "../core/moments.js";
import { logoUrl } from "../core/foryou.js";
import { ICONS } from "../core/icons.js";
import { ArtFrame } from "./art-frame.js";
import { Card } from "./card.js";
import { Button } from "./button.js";
import { Eyebrow, SectionHead } from "./ui.js";

/**
 * Las entradas de recomendación que la TV no tenía (plan del motor, 2–3 dic 2026), como `Entradas*.swift` del iPhone. Cada
 * una se arma sobre las piezas de siempre (`Card`, `Eyebrow`, `Button`) y solo agrega lo suyo:
 *
 * - `ComingCard` (EN5 «Llega pronto»): el póster de un estreno con su campana en la esquina y «12 dic · en 9 días».
 * - `SagaCover` (EN6 · SG-B «Para terminar», en el Inicio): la saga como portada, dentro del marco artístico.
 * - `MomentHead`, `momentItems` (MO-A, en el Inicio): un «momento» («Tu infancia · Los clásicos de Disney») con marco de recuerdo.
 * - `sagaItems`, `SagaSeen`: las películas de una saga como títulos (también las usa la banda).
 * - `AtmosphereBand` (EN8, la banda de Para ti, debajo del mosaico).
 */

/** «Avísame» / «Te aviso ese día»: lo que dice la campana de un estreno (las palabras del iPhone). */
export const remindLabel = (on) => (on ? "Te aviso ese día" : "Avísame");

/**
 * EN5 «Llega pronto» (Fernando, 3 dic 2026, como `ComingSoonEntry` del iPhone): un póster como el de cualquier fila, no un
 * paisaje. La campana va en la esquina del póster (pedido el aviso, se rellena y se pone turquesa) y, abajo sobre su velo,
 * la fecha y cuánto falta en un renglón: «12 dic · en 9 días» («mañana», «hoy»). A, el clic o el toque abren su ficha; la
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
  card.append(bell, h("span", { class: "coming__foot" },
    // En un póster angosto, «en 9 días» baja entero al segundo renglón en vez de cortarse (nada se corta, § 6).
    h("span", { class: ["coming__when", c.reminded && "coming__when--on"] }, `${c.day} ${c.month} · `, h("span", { class: "coming__left" }, c.left))));
  return card;
}

const metahub = (kind, imdb) => `https://images.metahub.space/${kind}/medium/${imdb}/img`;

/**
 * Las películas de una saga como títulos (para A, el clic y lo de arriba), de `/api/foryou/saga`: primero la que sigue y
 * luego las que ya viste, en orden.
 */
export function sagaItems(saga) {
  const item = (p) => {
    const base = curatedItem({ meta_id: p.imdb, kind: "movie", title: p.title, image: p.poster, hero: p.backdrop, year: p.year,
      logo: logoUrl(p.imdb), why: "Para terminar" });
    return { ...base, extra: { ...base.extra, seen: p.seen } };
  };
  return [item(saga.next), ...saga.parts.filter((p) => p.seen).map(item)];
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

/** Cuántas partes caben en miniatura (`DS.Entrada.sagaThumbsMax`) y cuáles: las que rodean a la que sigue (con 12, la que
 * sigue siempre se ve; el iPhone enseña las primeras ocho). */
export const SAGA_THUMBS = 8;
export function sagaWindow(parts, next, max = SAGA_THUMBS) {
  if (parts.length <= max) return parts;
  const at = Math.max(0, parts.findIndex((p) => p.imdb === next.imdb));
  const from = Math.min(Math.max(0, at - Math.floor(max / 2)), parts.length - max);
  return parts.slice(from, from + max);
}

/** El título de la fila: el nombre de la saga y «1 de 2 vistas» al lado (`SagaMosaic`). «Para terminar» no se repite aquí:
 * en la TV ya lo dice lo de arriba al enfocarla (se leía dos veces, una encima de la otra). */
export function SagaHead(saga) {
  return SectionHead(sagaName(saga.name), { className: "saga__head",
    end: h("span", { class: "saga__count" }, `${saga.seen} de ${saga.total} vistas`) });
}

/**
 * EN6 · SG-B «Para terminar» (Fernando, 3 dic 2026: «no quiero renglones sin chiste, quiero algo personalizado»; `SagaMosaic`
 * del iPhone): la saga es una portada, no una fila. Dentro del marco artístico con los colores de la que sigue, su fondo
 * apagado; a la izquierda su póster grande y, a la derecha, una frase tuya («Te quedaste en la primera»), su nombre y su año,
 * en qué parte vas (toda la saga en miniatura: las vistas apagadas con su línea, la que sigue con una línea turquesa) y «Ver
 * la que sigue» a todo lo ancho, al pie, alineado con el póster. Sirve con 2 o con 12.
 *
 * Es una sola pieza enfocable (`focusId`): A (o el clic o el dedo en el póster o en el botón) pone la que sigue; tocar una
 * miniatura con el dedo o el mouse la abre (`onPart`).
 */
export function SagaCover(saga, { focusId = null, glyph = null, onPlay = null, onPart = null } = {}) {
  const next = saga.next;
  const backdrop = next.backdrop || metahub("background", next.imdb);
  const part = (p) => {
    const isNext = p.imdb === next.imdb;
    const thumb = h("span", { class: ["saga-cover__part", p.seen && "saga-cover__part--seen", isNext && "saga-cover__part--next"],
      role: "button", "aria-label": p.seen ? `${p.title}, vista` : p.title },
    h("img", { class: "saga-cover__thumb", src: p.poster || metahub("poster", p.imdb), alt: "", decoding: "async" }),
    h("span", { class: "saga-cover__line", "aria-hidden": "true" }));
    // Una pieza de adentro: no pone la que sigue (el clic de la portada), abre la suya.
    thumb.addEventListener("click", (event) => { event.stopPropagation(); onPart?.(p); });
    return thumb;
  };
  const poster = h("img", { class: "saga-cover__poster", src: next.poster || metahub("poster", next.imdb), alt: "", decoding: "async" });
  const cover = ArtFrame([
    h("img", { class: "saga-cover__art", src: backdrop, alt: "", decoding: "async", "aria-hidden": "true" }),
    h("div", { class: "saga-cover__body" },
      poster,
      h("div", { class: "saga-cover__info" },
        Eyebrow(sagaPhrase(saga), { tag: "p", className: "saga-cover__phrase" }),
        h("div", { class: "saga-cover__name" },
          h("strong", { class: "saga-cover__title" }, next.title),
          next.year && h("span", { class: "saga-cover__year" }, String(next.year))),
        h("div", { class: "saga-cover__parts", role: "group", "aria-label": `${saga.seen} de ${saga.total} vistas` },
          sagaWindow(saga.parts, next).map(part)),
        Button({ label: "Ver la que sigue", glyph, variant: "primary", onPress: (event) => { event?.stopPropagation(); onPlay?.(); } }))),
  ], { art: backdrop, className: "saga-cover",
    attrs: { "data-focus-id": focusId, role: "button", "aria-label": `${sagaPhrase(saga)}: ${next.title}. Ver la que sigue` } });
  cover.addEventListener("click", () => onPlay?.());
  return cover;
}

/** MO-A: el título del momento, dentro de su marco: «Tu infancia» arriba, el nombre y los años («1989–1999») al lado. */
export function MomentHead(moment) {
  return SectionHead(moment.heading, { reason: moment.eyebrow, className: "moment__head",
    end: h("span", { class: "moment__span" }, momentSpan(moment)) });
}

/** MO-A: las películas de un momento como títulos (el póster y el fondo de metahub, como el iPhone). */
export function momentItems(moment) {
  // Debajo de cada póster, su nombre y su año (no «Película · 1989»: aquí todas son películas).
  return moment.titles.map(([imdb, title, year]) => ({ ...curatedItem({ meta_id: imdb, kind: "movie", title, year,
    image: metahub("poster", imdb), hero: metahub("background", imdb), logo: logoUrl(imdb), why: moment.eyebrow }), subtitle: String(year) }));
}

/** MO-A: el arte del marco de un momento: el fondo de su primera película (sus colores pintan el marco). */
export const momentArt = (moment) => (moment.titles[0] ? metahub("background", moment.titles[0][0]) : null);

/** Una de la saga que ya viste: el póster en chico, apagado, con la palomita (la única señal de «ya la viste»). */
export function SagaSeen(item, options = {}) {
  const card = Card(item, options);
  card.classList.add("card--saga-seen");
  card.setAttribute("aria-label", `${item.title}: ya la viste`);
  card.append(h("span", { class: "saga__seen", "aria-hidden": "true" }, svg(ICONS.check)));
  return card;
}

/**
 * EN8 «Banda con atmósfera» (BA-T2, VS-A; 3 dic 2026, como `AtmosphereBand` del iPhone): una franja fija debajo del mosaico de
 * Para ti con una saga que llevas empezada. De fondo, la película enfocada, borrosa y oscura, que se desvanece arriba y abajo
 * (FR-A); a la izquierda, el porqué en turquesa, el nombre de la saga, una frase y «2 de 5 vistas»; a la derecha sus películas
 * en póster (las vistas, con su palomita) y la enfocada abierta en paisaje con su logo. Abajo de la cabeza, «Ver» y a qué hora
 * termina. `focused`: el lugar enfocado, o -1 si el foco está en el mosaico (la banda sigue a la vista, sin foco).
 */
export function AtmosphereBand(saga, { focused = -1, glyph = null, onPick = null, onWatch = null } = {}) {
  const items = saga.parts.map((p) => {
    const base = curatedItem({ meta_id: p.imdb, kind: "movie", title: p.title, image: p.poster, hero: p.backdrop, year: p.year,
      logo: logoUrl(p.imdb), why: "Tu saga" });
    return { ...base, extra: { ...base.extra, seen: p.seen } };
  });
  const at = focused >= 0 ? focused : Math.max(0, items.findIndex((i) => !i.extra.seen));
  const lit = items[at];
  const last = [...items].reverse().find((i) => i.extra.seen);
  const left = items.filter((i) => !i.extra.seen).length;
  const cards = items.map((item, i) => {
    const open = i === at;
    const card = open ? Card(item, { wide: true, onPress: () => onPick?.(i) }) : item.extra.seen ? SagaSeen(item, { onPress: () => onPick?.(i) })
      : Card(item, { onPress: () => onPick?.(i) });
    card.classList.add("band__card");
    if (focused === i) card.classList.add("is-focused");
    return card;
  });
  return h("section", { class: ["band", focused >= 0 && "band--active"], "aria-label": saga.name },
    lit?.hero && h("img", { class: "band__atmosphere", src: lit.hero, alt: "", decoding: "async" }),
    h("div", { class: "band__head" },
      Eyebrow(last ? `Porque viste ${last.title}` : "Tu saga", { className: "band__reason" }),
      h("h2", { class: "band__name" }, saga.name),
      h("p", { class: "band__line" }, left === 1 ? "Te falta una para terminarla" : `Te faltan ${left} para terminarla`),
      h("span", { class: "band__count" }, `${saga.seen} de ${saga.total} vistas`),
      lit && h("span", { class: "band__now" },
        Button({ label: "Ver", glyph: focused >= 0 ? glyph : null, variant: "primary", onPress: () => onWatch?.(lit) }))),
    h("div", { class: "band__track", role: "group" }, cards));
}

/** Las películas de la banda como títulos que se pueden abrir (para A y el clic). */
export const bandItem = (saga, i) => sagaItems({ next: saga.parts[i], parts: [] })[0];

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

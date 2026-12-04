import { curatedItem } from "../core/curation.js";
import { h, svg } from "../core/dom.js";
import { momentSpan } from "../core/moments.js";
import { logoUrl, trimmedLogo } from "../core/foryou.js";
import { sized } from "../core/images.js";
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
 * - `sagaItems`: las películas de una saga como títulos (para A, el clic y lo de arriba).
 * - `TonightBand` (EN8 «Para esta noche», la banda de Para ti, debajo del mosaico, en su `ArtFrame`).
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
  ], { art: backdrop, className: "saga-cover" });
  if (focusId) cover.dataset.focusId = focusId;
  cover.setAttribute("role", "button");
  cover.setAttribute("aria-label", `${sagaPhrase(saga)}: ${next.title}. Ver la que sigue`);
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

/** Lo que dice arriba de «Para esta noche»: el ánimo del día o, sin uno, lo de siempre (las palabras del iPhone). */
export const tonightEyebrow = (tonight) => tonight?.mood?.label || "Lo que todos están viendo";

export const BAND_COUNT = 5; // DS.Entrada.bandCount

/**
 * EN8 «Para esta noche» (PV-A, Fernando, 3 dic 2026; como `AtmosphereBand` + `ForYouBand` del iPhone, 0b4cdc36): una franja
 * fija debajo del mosaico de Para ti con cinco tendencias que no salen en otra fila, elegidas por el ánimo del día
 * (`/api/foryou/tonight`). De fondo, la enfocada borrosa y oscura que se desvanece arriba y abajo (FR-A); a la izquierda, en
 * su marco artístico (`ArtFrame`, con los colores de su arte), la enfocada en paisaje con su logo y «Ver ahora» a todo lo
 * ancho; a la derecha el ánimo en turquesa, «Para esta noche» y las cinco en póster llenando el ancho (la enfocada entera, las
 * demás apagadas). `focused`: el lugar enfocado, o -1 si el foco está en el mosaico (la banda se ve, sin foco).
 */
export function TonightBand(tonight, { focused = -1, glyph = null, onPick = null, onWatch = null, onTitle = null } = {}) {
  const items = (tonight?.items || []).slice(0, BAND_COUNT);
  const at = Math.min(Math.max(0, focused), items.length - 1);
  const lit = items[at];
  const logo = lit?.logo ? trimmedLogo(lit.logo) : null;
  const name = () => h("span", { class: "band__title" }, lit?.title);
  const hero = h("button", { class: "band__hero", type: "button", tabindex: "-1", "aria-label": lit?.title, onClick: () => onTitle?.(lit) },
    lit?.hero && h("img", { class: "band__still", src: sized(lit.hero, innerWidth * 0.4), alt: "", decoding: "async" }),
    logo ? h("img", { class: "band__logo", src: logo, alt: lit.title, decoding: "async", onError: (e) => e.target.replaceWith(name()) }) : name());
  const watch = Button({ label: "Ver ahora", glyph: focused >= 0 ? glyph : null, variant: "primary", onPress: () => onWatch?.(lit) });
  watch.classList.add("band__watch");
  const posters = items.map((item, i) => h("button", {
    class: ["band__poster", i === at && "band__poster--lit", focused === i && "is-focused"], type: "button", tabindex: "-1",
    "aria-label": item.title, "aria-current": i === at ? "true" : null, onClick: () => onPick?.(i),
  }, h("img", { src: sized(item.image, innerWidth * 0.12), alt: "", decoding: "async" })));
  return h("section", { class: ["band", focused >= 0 && "band--active"], "aria-label": "Para esta noche" },
    lit?.hero && h("img", { class: "band__atmosphere", src: sized(lit.hero, 480), alt: "", decoding: "async" }),
    ArtFrame([hero, watch], { art: lit?.hero, tone: lit?.art_tone, className: "band__frame" }),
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

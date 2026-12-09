import { curatedItem } from "../core/curation.js";
import { h, svg } from "../core/dom.js";
import { momentSpan } from "../core/moments.js";
import { logoUrl, trimmedLogo } from "../core/foryou.js";
import { sized } from "../core/images.js";
import { ICONS } from "../core/icons.js";
import { ArtFrame } from "./art-frame.js";
import { Card } from "./card.js";
import { Button } from "./button.js";
import { Eyebrow, fitLine, fitLines, SectionHead } from "./ui.js";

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

const metahub = (kind, imdb) => `https://images.metahub.space/${kind}/medium/${imdb}/img`;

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

/** El título de la saga, en un renglón como el de cualquier fila (6 dic 2026): su nombre y, al lado en turquesa, la frase tuya
 * («Harry Potter  Te faltan 2»): el porqué de la fila. Antes la frase iba en grande con el nombre encima y el renglón de más
 * empujaba los nombres de las partes fuera de la pantalla. Sin «1 de 2 vistas»: lo que llevas lo dice la línea. */
export function SagaHead(saga) {
  return SectionHead(sagaName(saga.name), { className: "saga__head", end: Eyebrow(sagaPhrase(saga)) });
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

/**
 * EN6 · SG-B «Para terminar» (Fernando, 4 dic 2026, `SagaMosaic` del iPhone desde f10d1fd1): toda la saga en pósters, lado
 * a lado y en orden. Pasada del 6 dic 2026 («eso de Dune está horrible… dale una super pulida»): sin caja (el marco a todo lo
 * ancho dejaba media pantalla vacía) y los pósters limpios, sin nada encima del arte; debajo, una línea los une como una
 * secuencia: en cada póster su paso (✓ la que viste, ▶ turquesa la que sigue, un círculo vacío la que falta) y la línea
 * turquesa hasta donde llevas. Las vistas se apagan con su color (no con transparencia, que las dejaba grises sobre el fondo);
 * la que sigue ya no lleva filo turquesa, que peleaba con el foco. Sirve con 2 o con 12.
 */
export function SagaPart(item, options = {}) {
  // Bajo el póster, solo su nombre propio (sin el de la saga ni el año: lo de arriba dice el año de la enfocada).
  const card = PosterWithName({ ...item, title: item.saga.short, subtitle: "" }, options);
  const { seen, next, last } = item.saga;
  card.classList.add("card--saga", ...[seen && "card--saga-seen", next && "card--saga-next"].filter(Boolean));
  card.setAttribute("aria-label", seen ? `${item.title}, vista` : next ? `${item.title}, la que sigue` : item.title);
  card.append(...[
    !last && h("span", { class: "saga__line", "aria-hidden": "true" }),
    h("span", { class: ["saga__step", seen && "saga__step--seen", next && "saga__step--next"], "aria-hidden": "true" },
      (seen || next) && svg(seen ? ICONS.check : ICONS.play)),
  ].filter(Boolean));
  return card;
}

/** El póster de una entrada (la saga, el momento) con su nombre y su año debajo: el nombre en dos renglones que se achica
 * antes de cortarse y, si aun así no cabe, se corta en palabra entera (regla 16, `fitLines`; `SagaMosaic` del iPhone:
 * `.lineLimit(2)`). */
export function PosterWithName(item, options = {}) {
  const card = Card(item, { ...options, caption: true });
  fitLines(card.querySelector(".card__caption strong"));
  return card;
}

/** MO-A: el título del momento, dentro de su marco: el nombre y los años al lado («Los clásicos de Disney  1989–1999»). «Tu
 * infancia» ya lo dice lo de arriba en turquesa con un póster enfocado (6 dic 2026: salía dos veces, arriba y en el marco). */
export function MomentHead(moment) {
  return SectionHead(moment.heading, { className: "moment__head",
    end: h("span", { class: "moment__span" }, moment.progress || momentSpan(moment)) }); // ME-A: «12 de 100» si trae avance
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

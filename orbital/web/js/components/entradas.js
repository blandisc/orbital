import { curatedItem } from "../core/curation.js";
import { h, svg } from "../core/dom.js";
import { logoUrl, trimmedLogo } from "../core/foryou.js";
import { sized } from "../core/images.js";
import { ICONS } from "../core/icons.js";
import { comingCountdown } from "../core/media-plan.js";
import { Card } from "./card.js";
import { ArtFrame } from "./art-frame.js";
import { Button } from "./button.js";
import { Eyebrow, SectionHead } from "./ui.js";

/**
 * Las entradas de recomendación que la TV no tenía (plan del motor, 2–3 dic 2026), como `Entradas*.swift` del iPhone. Cada
 * una se arma sobre las piezas de siempre (`Card`, `Eyebrow`, `Button`) y solo agrega lo suyo:
 *
 * - `ComingCard` (EN5 «Llega pronto»): el póster de un estreno, un poco apagado, con su sello de vidrio (el día y el mes) y,
 *   abajo, la cuenta atrás y la campana: «Avísame» o, ya pedido, «Te aviso ese día» en turquesa. A pide o quita el aviso.
 * - `sagaItems`, `SagaHead`, `SagaSeen` (EN6 «Para terminar la saga», en el Inicio): la que sigue en ancho con su logo y las
 *   vistas en chico con su palomita; el título de la fila con «2 de 3 vistas».
 * - `TonightBand` (EN8 «Para esta noche», la banda de Para ti, debajo del mosaico, en su `ArtFrame`).
 */

/** «Avísame» / «Te aviso ese día»: lo que dice la campana de un estreno (las palabras del iPhone). */
export const remindLabel = (on) => (on ? "Te aviso ese día" : "Avísame");

export function ComingCard(item, options = {}) {
  const c = item.coming;
  const card = Card(item, options);
  card.classList.add("card--coming");
  card.setAttribute("aria-label", `${item.title}: ${c.date}. ${remindLabel(c.reminded)}`);
  card.append(
    h("span", { class: "coming__stamp", "aria-hidden": "true" },
      h("strong", { class: "coming__day" }, c.day), h("span", { class: "coming__month" }, c.month)),
    h("span", { class: "coming__foot" },
      h("span", { class: "coming__when" }, comingCountdown(c.days)),
      h("span", { class: ["coming__remind", c.reminded && "coming__remind--on"] }, svg(ICONS.bell), remindLabel(c.reminded))));
  return card;
}

/**
 * EN6 «Para terminar la saga»: las películas de la saga como tarjetas del Inicio, de `/api/foryou/saga`. Primero la que
 * sigue (ancha, con su logo; enfocada, lo de arriba dice «Ver» y a qué hora termina) y luego las que ya viste, en orden.
 */
export function sagaItems(saga) {
  const item = (p) => {
    const base = curatedItem({ meta_id: p.imdb, kind: "movie", title: p.title, image: p.poster, hero: p.backdrop, year: p.year,
      logo: logoUrl(p.imdb), why: "Para terminar" });
    return { ...base, extra: { ...base.extra, seen: p.seen } };
  };
  return [item(saga.next), ...saga.parts.filter((p) => p.seen).map(item)];
}

/** El título de la fila: el nombre de la saga y, junto a él, cuántas llevas («2 de 3 vistas»). El porqué («Para terminar la
 * saga») lo dice una sola vez lo de arriba al enfocar una de sus películas. */
export function SagaHead(saga) {
  return SectionHead(saga.name, { className: "saga__head", end: h("span", { class: "saga__count" }, `${saga.seen} de ${saga.total} vistas`) });
}

/** Una de la saga que ya viste: el póster en chico, apagado, con la palomita (la única señal de «ya la viste»). */
export function SagaSeen(item, options = {}) {
  const card = Card(item, options);
  card.classList.add("card--saga-seen");
  card.setAttribute("aria-label", `${item.title}: ya la viste`);
  card.append(h("span", { class: "saga__seen", "aria-hidden": "true" }, svg(ICONS.check)));
  return card;
}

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
  const remind = card.querySelector(".coming__remind");
  if (!remind) return;
  remind.classList.toggle("coming__remind--on", on);
  remind.replaceChildren(svg(ICONS.bell), remindLabel(on));
  card.setAttribute("aria-label", `${item.title}: ${item.coming.date}. ${remindLabel(on)}`);
}

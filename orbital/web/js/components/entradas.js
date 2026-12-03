import { curatedItem } from "../core/curation.js";
import { h, svg } from "../core/dom.js";
import { logoUrl } from "../core/foryou.js";
import { ICONS } from "../core/icons.js";
import { comingCountdown } from "../core/media-plan.js";
import { Card } from "./card.js";
import { SectionHead } from "./ui.js";

/**
 * Las entradas de recomendación que la TV no tenía (plan del motor, 2–3 dic 2026), como `Entradas*.swift` del iPhone. Cada
 * una se arma sobre las piezas de siempre (`Card`, `Eyebrow`, `Button`) y solo agrega lo suyo:
 *
 * - `ComingCard` (EN5 «Llega pronto»): el póster de un estreno, un poco apagado, con su sello de vidrio (el día y el mes) y,
 *   abajo, la cuenta atrás y la campana: «Avísame» o, ya pedido, «Te aviso ese día» en turquesa. A pide o quita el aviso.
 * - `sagaItems`, `SagaHead`, `SagaSeen` (EN6 «Para terminar la saga», en el Inicio): la que sigue en ancho con su logo y las
 *   vistas en chico con su palomita; el título de la fila con «2 de 3 vistas».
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
      logo: logoUrl(p.imdb), why: "Para terminar la saga" });
    return { ...base, extra: { ...base.extra, seen: p.seen, ends: p.seen ? null : p.runtime } };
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

/** Cambia la campana de una tarjeta ya puesta (sin rearmar la fila). */
export function setReminded(card, item, on) {
  item.coming.reminded = on;
  const remind = card.querySelector(".coming__remind");
  if (!remind) return;
  remind.classList.toggle("coming__remind--on", on);
  remind.replaceChildren(svg(ICONS.bell), remindLabel(on));
  card.setAttribute("aria-label", `${item.title}: ${item.coming.date}. ${remindLabel(on)}`);
}

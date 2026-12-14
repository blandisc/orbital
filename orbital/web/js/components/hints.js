import { h, mount } from "../core/dom.js";
import { glyphAction } from "../core/input.js";
import { KeyHint } from "./ui.js";

/**
 * Pie con los controles disponibles. items: [{ glyph, label, end?, secondary? }]
 * Los `secondary` se ocultan en pantallas estrechas.
 *
 * Cada glifo también se toca (ratón, trackpad o dedo) y hace lo mismo que su tecla: un respaldo cuando una tecla no
 * llega (en algunos teclados Esc abre el dictado de Windows). Con un solo glifo, todo el letrero responde; en un par
 * («Q E Temporada») cada tecla hace lo suyo. `onAction(action)`: la misma acción que la tecla.
 */
export function createHints({ onAction } = {}) {
  const el = h("footer", { class: "hints" });
  const press = (node, action) => {
    node.classList.add("hints__press");
    node.setAttribute("role", "button");
    node.addEventListener("click", (event) => { event.stopPropagation(); if (action) onAction?.(action); });
  };
  const item = ({ glyph, label, end, secondary, status, collapsible }) => {
    // T9: un estado, sin tecla («Bajando en la nube · 42 %»): lo que tiene lo enfocado, dicho con palabras.
    if (status) return h("span", { class: "hints__item hints__status", role: "status" }, label);
    // IN3-A: `collapsible`, solo la tecla; su nombre se abre al señalarlo (hints.css).
    const node = KeyHint(glyph, label, { small: false, className: ["hints__item", end && "hints__item--end", secondary && "hints__item--secondary",
      collapsible && "hints__item--collapsible"] });
    const actions = String(glyph).split(" ").map(glyphAction);
    const glyphs = node.querySelectorAll(".glyph");
    if (actions.length === 1 && actions[0]) press(node, actions[0]);
    // Un par de la cruceta va en una sola cruz («◀ ▶»): el clic en su mitad izquierda (o de arriba) hace la primera.
    else if (glyphs.length === 1 && actions.length === 2 && actions.every(Boolean)) {
      press(glyphs[0], null);
      glyphs[0].addEventListener("click", (event) => {
        const r = glyphs[0].getBoundingClientRect();
        const first = actions[0] === "left" || actions[0] === "right" ? event.clientX < r.left + r.width / 2 : event.clientY < r.top + r.height / 2;
        onAction?.(first ? actions[0] : actions[1]);
      });
    } else glyphs.forEach((g, i) => actions[i] && press(g, actions[i]));
    return node;
  };
  // `offscreen`: no se dibuja (la barra de arriba ya lo enseña); sigue en la lista para el control del iPhone.
  const render = (items) => mount(el, items.filter((i) => !i.offscreen).map(item));
  return { el, render };
}

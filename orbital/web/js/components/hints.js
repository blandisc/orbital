import { h, mount } from "../core/dom.js";
import { glyphActions } from "../core/input.js";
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
  const press = (node, act) => {
    node.classList.add("hints__press");
    node.setAttribute("role", "button");
    node.addEventListener("click", (event) => { event.stopPropagation(); const action = act(event); if (action) onAction?.(action); });
  };
  const item = ({ glyph, label, end, secondary, status, collapsible }) => {
    // T9: un estado, sin tecla («Bajando en la nube · 42 %»): lo que tiene lo enfocado, dicho con palabras.
    if (status) return h("span", { class: "hints__item hints__status", role: "status" }, label);
    // IN3-A: `collapsible`, solo la tecla; su nombre se abre al señalarlo (hints.css).
    const node = KeyHint(glyph, label, { small: false, className: ["hints__item", end && "hints__item--end", secondary && "hints__item--secondary",
      collapsible && "hints__item--collapsible"] });
    const actions = glyphActions(glyph);
    const glyphs = node.querySelectorAll(".glyph");
    if (actions.length === 1 && actions[0]) press(node, () => actions[0]);
    // Un par de la cruceta va en una sola cruz («◀ ▶», «↕», «↑↓»): el clic en su mitad izquierda (o de arriba) hace la
    // primera. M9 (ronda 3): «↕» y «↑↓» son un solo glifo y no se podían tocar; C·B6: un solo oyente (antes dos, uno vacío).
    else if (glyphs.length === 1 && actions.length === 2 && actions.every(Boolean)) {
      press(glyphs[0], (event) => {
        const r = glyphs[0].getBoundingClientRect();
        const first = actions[0] === "left" || actions[0] === "right" ? event.clientX < r.left + r.width / 2 : event.clientY < r.top + r.height / 2;
        return first ? actions[0] : actions[1];
      });
    } else glyphs.forEach((g, i) => actions[i] && press(g, () => actions[i]));
    return node;
  };
  // `offscreen`: no se dibuja (la barra de arriba ya lo enseña); sigue en la lista para el control del iPhone.
  // V8 (ronda 3): B va siempre a la derecha, junto a Menú (antes caía donde tocara en cada pantalla: a media fila en TV en
  // vivo, a la izquierda en Juegos). Una regla para todos los pies, no una por pantalla.
  // La señal de «hay más abajo» va en este renglón, a la izquierda de lo de la derecha (scroll-cue.css): se le dice cuánto
  // mide ese grupo («Atrás» y Menú) para que nunca se encimen.
  let measuring = 0;
  const render = (items) => {
    mount(el, toRight(items.filter((i) => !i.offscreen)).map(item));
    cancelAnimationFrame(measuring);
    measuring = requestAnimationFrame(() => {
      const first = el.querySelector(".hints__item--end");
      const width = first && el.isConnected ? Math.round(el.getBoundingClientRect().right - first.getBoundingClientRect().left) : 0;
      if (width > 0) document.documentElement.style.setProperty("--hints-end", `${width}px`);
    });
  };
  return { el, render };
}

/** B (atrás) al final, antes de Menú, y del lado derecho; el orden de lo demás no cambia. */
export function toRight(items) {
  const back = (i) => !i.status && glyphActions(i.glyph).length === 1 && glyphActions(i.glyph)[0] === "back";
  const menu = (i) => i.collapsible;
  const rest = items.filter((i) => !back(i) && !menu(i));
  return [...rest, ...items.filter(back).map((i) => ({ ...i, end: true })), ...items.filter((i) => menu(i) && !back(i))];
}

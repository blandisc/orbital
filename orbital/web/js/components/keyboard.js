import { h, mount, svg } from "../core/dom.js";
import { ICONS } from "../core/icons.js";
import { Glyph } from "./glyph.js";
import { clampKey, moveKey, normalizeLayout } from "../core/keyboard.js";

/**
 * Teclado en pantalla del sistema de diseño (Buscar, las claves y formularios de login.js…). Pinta la distribución,
 * marca la tecla enfocada y se mueve con el mando; quien lo usa decide qué hace cada tecla.
 *
 * Teclas especiales (opcionales en cada tecla):
 *   icon: nombre de ICONS · tone: "action" (gris) | "go" (la acción principal) · on: activa (Mayúsculas)
 *   glyph: el botón del mando que hace lo mismo sin ir hasta la tecla (Dictar: ☰)
 *   iconOnly: solo el ícono (Atrás); el nombre queda para el lector de pantalla
 * Cuántas columnas tiene sale de la distribución (la fila más ancha): Buscar usa 7, los formularios (login.js) 10.
 */
export function createKeyboard({ onPress, label = "Teclado" }) {
  const el = h("div", { class: "keyboard", role: "group", "aria-label": label });
  let rows = [];
  let nodes = [];
  let pos = { row: 0, col: 0 };
  let active = true; // con el foco en otra zona (los resultados), ninguna tecla se ve enfocada

  function setLayout(layout) {
    rows = normalizeLayout(layout);
    pos = clampKey(rows, pos);
    el.style.setProperty("--keyboard-columns", String(Math.max(1, ...rows.map((cells) => cells.reduce((sum, k) => sum + k.span, 0)))));
    nodes = rows.map((cells, r) => cells.map((cell, c) => h("button", {
      class: ["keyboard__key", cell.span > 1 && "keyboard__key--wide", cell.tone && `keyboard__key--${cell.tone}`, cell.on && "keyboard__key--on"],
      type: "button", tabindex: "-1", style: { gridColumn: `span ${cell.span}` }, "aria-label": cell.iconOnly ? cell.label : null,
      onClick: () => { pos = { row: r, col: c }; paint(); onPress?.(cell.key); },
    }, cell.icon && svg(ICONS[cell.icon]), !cell.iconOnly && cell.label, cell.glyph && Glyph(cell.glyph, { small: true }))));
    mount(el, nodes.flat());
    paint();
    requestAnimationFrame(fitKeys);
  }

  /** Una tecla con su atajo («Buscar AvPág») que no cabe con letra grande suelta el atajo, entera: el pie ya lo dice (QA 7 dic
   *  2026: «AvPág» se salía de la tecla). Se vuelve a medir al cambiar de tamaño. */
  function fitKeys() {
    for (const node of nodes.flat()) {
      if (!node.querySelector(".glyph")) continue;
      node.classList.remove("keyboard__key--bare");
      if (node.clientWidth && node.scrollWidth > node.clientWidth + 1) node.classList.add("keyboard__key--bare");
    }
  }
  addEventListener("resize", () => requestAnimationFrame(fitKeys));

  function paint() {
    nodes.forEach((cells, r) => cells.forEach((node, c) => {
      const focused = active && r === pos.row && c === pos.col;
      node.classList.toggle("is-focused", focused);
      if (focused) node.setAttribute("aria-current", "true");
      else node.removeAttribute("aria-current");
    }));
  }

  /** Mueve el foco; devuelve "up"/"down" si se sale del teclado (no se mueve). */
  function move(dr, dc) {
    const next = moveKey(rows, pos, dr, dc);
    if (next.edge) return next.edge;
    pos = { row: next.row, col: next.col };
    paint();
    return null;
  }

  return {
    el, setLayout, move,
    press: () => onPress?.(rows[pos.row]?.[pos.col]?.key),
    /** ¿Moverse `dc` (−1 o 1) de lado le daría la vuelta a la fila? Buscar lo usa para pasar a los resultados (a la derecha). */
    wraps: (dc) => { const length = rows[pos.row]?.length ?? 0; return pos.col + dc < 0 || pos.col + dc >= length; },
    reset: (row = 0, col = 0) => { pos = clampKey(rows, { row, col }); paint(); },
    set active(on) { active = !!on; paint(); },
    get current() { return rows[pos.row]?.[pos.col] ?? null; },
  };
}

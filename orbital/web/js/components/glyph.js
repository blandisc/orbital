import { h, svg } from "../core/dom.js";

const FACE_BUTTONS = new Set(["A", "B", "X", "Y"]);

// Los botones sin letra se dibujan (antes eran caracteres ☰ ⧉ ↕ que dependían de la fuente).
const DRAWN = {
  // Menú: tres líneas.
  "☰": '<svg viewBox="0 0 16 16" aria-hidden="true"><path d="M3.5 5h9M3.5 8h9M3.5 11h9" stroke="currentColor" stroke-width="1.6" stroke-linecap="round" fill="none"/></svg>',
  // Vista: dos ventanas encimadas.
  "⧉": '<svg viewBox="0 0 16 16" aria-hidden="true"><rect x="3" y="5.5" width="7" height="6" rx="1.2" fill="none" stroke="currentColor" stroke-width="1.5"/><path d="M6 3.5h5.8c.7 0 1.2.5 1.2 1.2V9" fill="none" stroke="currentColor" stroke-width="1.5" stroke-linecap="round"/></svg>',
  // Home (botón Guía): una casita, redonda como los demás (antes la palabra «Home» en una píldora chiquita: no cabía y no
  // se alineaba con A y ☰).
  Home: '<svg viewBox="0 0 16 16" aria-hidden="true"><path d="M3.2 7.6 8 3.6l4.8 4M4.6 6.6v5.6h2.6V9.4h1.6v2.8h2.6V6.6" fill="none" stroke="currentColor" stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round"/></svg>',
};

/**
 * La cruceta (14 dic 2026, Fernando: «▲ Mostrar y Guardado» parecía el triángulo de PlayStation): la cruz entera, tenue, y en
 * cada brazo que cuenta su flecha llena. Una sola dirección («▲»), un par («◀ ▶», «↕» y «▲▼») o las que sean: nunca un
 * triángulo suelto. La misma figura que el reproductor (player_ui/draw.py · dpad).
 */
const DPAD = { "▲": "up", "▼": "down", "◀": "left", "▶": "right" };
const ARROWS = { up: "M8 1.9l2.6 3.3H5.4z", down: "M8 14.1l-2.6-3.3h5.2z", left: "M1.9 8l3.3-2.6v5.2z", right: "M14.1 8l-3.3 2.6V5.4z" };
const CROSS = "M5.7 1.6h4.6v4.1h4.1v4.6h-4.1v4.1H5.7v-4.1H1.6V5.7h4.1z";
/** Las direcciones de un glifo de cruceta («▲», «◀ ▶», «↕»), o null si no lo es. */
export const dpadDirections = (text) => {
  const chars = [...String(text).replace(/\s+/g, "")].flatMap((c) => (c === "↕" ? ["▲", "▼"] : [c]));
  return chars.length && chars.every((c) => DPAD[c]) ? chars.map((c) => DPAD[c]) : null;
};
// V13 (ronda 3): la cruz, en contorno (antes un gris lleno al 24 % sobre el disco gris: a 3 m no se leía, y la flecha blanca
// encima de un gris claro perdía contraste); sus flechas, llenas y en la tinta plena.
const dpadSvg = (dirs) => `<svg viewBox="0 0 16 16" aria-hidden="true"><path d="${CROSS}" fill="currentColor" fill-opacity=".14"`
  + ` stroke="currentColor" stroke-opacity=".62" stroke-width=".9" stroke-linejoin="round"/>`
  + `<path d="${dirs.map((d) => ARROWS[d]).join("")}" fill="currentColor"/></svg>`;

/** Botón del mando o tecla: "A", "Esc"... Los botones de cara llevan su color con mando. La letra va en su propia caja
 *  (`glyph__text`), recortada a la mayúscula: así queda centrada de verdad en la tecla (A1, 6 dic 2026). La cruceta, dibujada. */
export const Glyph = (text, { small = false } = {}) => {
  const dirs = dpadDirections(text);
  const drawn = DRAWN[text] || (dirs && dpadSvg(dirs));
  return h("span", {
    class: ["glyph", small && "glyph--sm", FACE_BUTTONS.has(text) && `glyph--${text.toLowerCase()}`, drawn && "glyph--drawn", dirs && "glyph--dpad"],
    "aria-hidden": "true",
  }, drawn ? svg(drawn) : h("span", { class: "glyph__text" }, text));
};

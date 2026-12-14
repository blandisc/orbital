/**
 * La barra de arriba (Buscar, Alexa, los controles) vive fuera de las secciones, pero se alcanza con ↑ desde lo de arriba de
 * una: el Inicio (desde el destacado) y TV en vivo en la tele (desde las pestañas de categorías; 14 dic 2026, Fernando:
 * «Arregla todo lo que tienes en modo tele»). Las dos usan estas piezas: qué se enfoca, cómo se mide, cómo se marca y qué
 * dice el pie. ← → van de una a otra; ↓ (y en TV en vivo también B) regresan a la sección. Con el mouse o el dedo, la barra
 * se toca como siempre (status-bar.js).
 */
export const BAR = ["search", "alexa", "pads"];

/** ¿Es una pieza de la barra? */
export const onBar = (id) => BAR.includes(id);

/** Las piezas de la barra que se ven, medidas para `nextFocus` (lo escondido, como los controles sin control, no cuenta). */
export const barPieces = (nodes) => nodes.filter((node) => node && !node.hidden).map((node) => {
  const r = node.getBoundingClientRect();
  return { id: node.dataset.focusId, x: r.left, y: r.top, w: r.width, h: r.height };
}).filter((p) => p.w > 0 && p.h > 0);

/** Marca la pieza enfocada de la barra (`id`, o ninguna con null) y quita la marca de las demás. */
export function markBar(nodes, id) {
  for (const node of nodes) {
    if (!node) continue;
    const on = node.dataset.focusId === id;
    node.classList.toggle("is-focused", on);
    if (on) node.setAttribute("aria-current", "true");
    else node.removeAttribute("aria-current");
  }
}

/** Lo que dice el pie con una pieza de la barra enfocada (A); null si no es de la barra. */
export const barHint = (glyphs, kind) => ({
  search: { glyph: glyphs.select, label: "Buscar" },
  alexa: { glyph: glyphs.select, label: "Qué pedirle a Alexa" },
  pads: { glyph: glyphs.select, label: "Jugadores" }, // IN2-A: los controles de la barra abren Jugadores
})[kind] ?? null;

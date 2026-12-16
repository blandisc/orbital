/**
 * La barra de arriba (Buscar, Alexa, los controles) vive fuera de las secciones, pero se alcanza con ↑ desde lo de arriba de
 * una: el Inicio (desde el destacado) y TV en vivo en la tele (desde las pestañas de categorías; 14 dic 2026, Fernando:
 * «Arregla todo lo que tienes en modo tele»). Las dos usan estas piezas: qué se enfoca, cómo se mide, cómo se marca y qué
 * dice el pie. ← → van de una a otra; ↓ (y en TV en vivo también B) regresan a la sección. Con el mouse o el dedo, la barra
 * se toca como siempre (status-bar.js).
 */
export const BAR = ["search", "running", "alexa", "pads"]; // PL-A (15 dic 2026): lo abierto, a la derecha, también es un botón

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
    // C·B5 (ronda 3): solo la clase; `aria-current` lo pone y lo quita focus-mark.js, como en toda pieza enfocada (antes se
    // ponía aquí a mano y focus-mark, al verlo puesto, no lo tomaba por suyo: dos dueños de la misma marca).
    node.classList.toggle("is-focused", on);
  }
}

/** Lo que dice el pie con una pieza de la barra enfocada (A); null si no es de la barra. `open`: el título de lo abierto. */
export const barHint = (glyphs, kind, { open = null } = {}) => ({
  search: { glyph: glyphs.select, label: "Buscar" },
  // PL-A: lo abierto vuelve a él, como «Volver a …» del menú (☰) y Home.
  running: { glyph: glyphs.select, label: `Volver a ${open || "lo abierto"}` },
  alexa: { glyph: glyphs.select, label: "Qué pedirle a Alexa" },
  pads: { glyph: glyphs.select, label: "Jugadores" }, // IN2-A: los controles de la barra abren Jugadores
})[kind] ?? null;

/** M11 (ronda 3): el pie completo con una pieza de la barra enfocada, igual en el Inicio y en TV en vivo: A lo abre, ↓ regresa
 *  a la sección (B también: se rotula en el control del iPhone, la tele no lo repite) y Menú. Antes el Inicio solo decía
 *  «Enter Buscar · M» y TV en vivo «B Atrás». null si no es de la barra. */
export const barHints = (glyphs, kind, opts) => (barHint(glyphs, kind, opts) ? [barHint(glyphs, kind, opts),
  { glyph: glyphs.down, label: "Volver" }, { glyph: glyphs.back, label: "Volver", offscreen: true }] : null);

import { h } from "../core/dom.js";
import { artPalette } from "./backdrop.js";

/**
 * El marco artístico de las entradas especiales (MO/PN, Fernando, 3 dic 2026: «un marco más bonito… algo artístico… que
 * puedas ir adaptando dependiendo de la paleta de colores de lo que está dentro»), como `ArtFrame` del iPhone (0b4cdc36).
 * Toma los dos colores del arte de adentro (`artPalette`, la misma cuenta que el fondo) y con ellos pinta un paspartú que se
 * hunde hacia abajo, un solo filo de luz que da la vuelta con los dos tonos y un brillo suave del color del arte (Fernando,
 * 4 dic 2026: sin la segunda línea ni las marcas de esquina). Cada película trae su marco. Quieto: el color cambia con una transición cuando cambia lo de adentro, nada se mueve solo.
 *
 * `ArtFrame(children, { art, tone, keepsake })` · `setFrameArt(frame, art, tone)` cambia los colores sin rearmarlo.
 * `keepsake` (MO-A, un recuerdo, `.keepsake` del iPhone): encima del paspartú, las líneas quietas de una tele vieja.
 */
export function ArtFrame(children, { art = null, tone = null, className = null, keepsake = false } = {}) {
  const frame = h("div", { class: ["art-frame", keepsake && "art-frame--keepsake", className] }, children);
  setFrameArt(frame, art, tone);
  return frame;
}

export function setFrameArt(frame, art, tone = null) {
  frame.dataset.art = art || "";
  if (!art) return;
  artPalette(art, tone).then(({ tint, accent }) => {
    if (frame.dataset.art !== art) return; // ya cambió a otra
    frame.style.setProperty("--frame-tint", tint);
    frame.style.setProperty("--frame-accent", accent);
  }, () => {});
}

import { h } from "../core/dom.js";
import { artPalette } from "./backdrop.js";

/**
 * El marco artístico de las entradas especiales (Fernando, 3 dic 2026: «un marco más bonito… algo artístico… que puedas ir
 * adaptando dependiendo de la paleta de colores de lo que está dentro»), la receta de `ArtFrame` del iPhone: toma los dos
 * colores del arte de adentro (los mismos que el fondo, backdrop.js · artPalette) y con ellos pinta un paspartú (el tono
 * oscuro que se hunde hacia abajo), un filo de dos tonos que da la vuelta, una segunda línea fina por dentro (un cuadro de
 * galería), marcas en las esquinas (como un negativo de cine) y un brillo suave del color del arte.
 *
 * `style`: "cinema" (una noche de cine) o "keepsake" (un recuerdo, MO-A: encima del paspartú, las líneas de una tele vieja).
 * Nada se mueve: los colores cambian una vez, cuando llegan (Orbital tiene que ser ligero).
 *
 * `ArtFrame(children, { art, style, className, attrs })` arma la pieza; `setFrameArt(el, art)` le cambia el arte.
 */
export function ArtFrame(children, { art = null, style = "cinema", className = null, attrs = {} } = {}) {
  const el = h("div", { class: ["art-frame", `art-frame--${style}`, className], ...attrs },
    h("span", { class: "art-frame__mat", "aria-hidden": "true" }),
    ...children,
    h("span", { class: "art-frame__rule", "aria-hidden": "true" }),
    h("span", { class: "art-frame__gallery", "aria-hidden": "true" }),
    ...["tl", "tr", "bl", "br"].map((corner) => h("span", { class: ["art-frame__mark", `art-frame__mark--${corner}`], "aria-hidden": "true" })));
  setFrameArt(el, art);
  return el;
}

/** Le pone al marco los colores de `art` (cuando llegan; si mientras tanto cambió de arte, no). */
export function setFrameArt(el, art) {
  if (el.dataset.frameArt === (art || "")) return;
  el.dataset.frameArt = art || "";
  artPalette(art).then((palette) => {
    if (el.dataset.frameArt !== (art || "") || !palette) return;
    el.style.setProperty("--frame-tint", palette.tint);
    el.style.setProperty("--frame-accent", palette.accent);
  });
}

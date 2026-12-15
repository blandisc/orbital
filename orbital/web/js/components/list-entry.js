import { h, svg } from "../core/dom.js";
import { ICONS } from "../core/icons.js";
import { sized } from "../core/images.js";
import { Eyebrow, fitLines } from "./ui.js";

/**
 * La entrada de una lista en Colecciones (OE-A, Fernando, 8 dic 2026; la misma pieza que `ListEntry` del iPhone): el porqué
 * en turquesa, qué es y su fuente en gris; unas 6 sin ver que eligió el motor (`picks`, nunca una que ya enseñó otra entrada
 * de arriba). EX-5 (Fer, 15 dic 2026, como el iPhone): sin el renglón para abrirla al pie; el título lleva la flecha
 * de «Ver todo» (A, el clic o el dedo abren la lista entera) y cuántas tiene va en el dato gris, junto a su fuente («Cahiers du
 * Cinéma · 12 películas»). Opciones, no conteo: sin contar lo que falta ni barra (el avance vive solo en Colecciones). `cover` (NS-A): la portada amarilla de Navidad en Springfield, con sus
 * capítulos como cápsulas.
 */
/** «299 películas», «14 capítulos». */
export function entryCount(c) {
  const n = Number(c.total) || 0;
  const unit = c.unit || "películas";
  return `${n} ${n === 1 ? unit.replace(/s$/, "") : unit}`;
}

export function ListEntry(c, attrs = {}) {
  const picks = (c.picks || []).slice(0, 6);
  // El momento no lleva cuenta (no es una lista que se recorre entera: «Las que nunca fallan»).
  const meta = [c.meta, c.family === "moment" || !Number(c.total) ? null : entryCount(c)].filter(Boolean).join(" · ");
  const head = h("span", { class: "list-entry__text" },
    c.eyebrow && (c.cover ? h("span", { class: "list-entry__kicker" }, c.eyebrow) : Eyebrow(c.eyebrow, { className: "list-entry__eyebrow" })),
    // La flecha va junto al título, fuera de lo que fitLines achica: nunca es lo que se pierde.
    h("span", { class: "list-entry__title" }, fitLines(h("strong", { class: "list-entry__name" }, c.title)),
      h("span", { class: "list-entry__chevron", "aria-hidden": "true" }, svg(ICONS.chevron))),
    meta && h("span", { class: "list-entry__meta" }, meta));
  const row = c.cover
    ? h("span", { class: "list-entry__chips" }, picks.map((p) => h("span", { class: "list-entry__chip" }, [p.detail, p.title].filter(Boolean).join(" · "))))
    : h("span", { class: "list-entry__row", "aria-hidden": "true" }, picks.map((p) => h("span", { class: ["list-entry__pick", p.seen && "list-entry__pick--seen"] },
      h("img", { class: "list-entry__poster", src: sized(p.image, 110, 1.5), alt: "", decoding: "async", loading: "lazy" }),
      // V14 (ronda 3): la que ya viste lo dice en su póster (una saga: «Solo te falta una» y no se sabía cuál faltaba).
      p.seen && h("span", { class: "list-entry__seen" }, "Vista"))));
  return h("div", { ...attrs, class: ["tile", "list-entry", c.cover && "list-entry--cover", attrs.class].filter(Boolean).join(" "),
    "aria-label": `${c.eyebrow ? `${c.eyebrow}: ` : ""}${c.title}. ${picks.map((p) => (p.seen ? `${p.title} (vista)` : p.title)).join(", ")}. Ver todo` }, head, row);
}

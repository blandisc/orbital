import { h } from "../core/dom.js";
import { sized } from "../core/images.js";
import { Eyebrow, fitLines } from "./ui.js";

/**
 * La entrada de una lista en Colecciones (OE-A, Fernando, 8 dic 2026; la misma pieza que `ListEntry` del iPhone): el porqué
 * en turquesa, qué es y su fuente en gris; unas 6 sin ver que eligió el motor (`picks`, nunca una que ya enseñó otra entrada
 * de arriba) y, abajo, el botón común «Ver la lista completa ›» con cuántas tiene. Opciones, no conteo: sin contar lo que falta ni
 * barra (el avance vive solo en Colecciones). `cover` (NS-A): la portada amarilla de Navidad en Springfield, con sus
 * capítulos como cápsulas.
 */
export const LIST_MORE = "Ver la lista completa";

/** «299 películas», «14 capítulos». */
export function entryCount(c) {
  const n = Number(c.total) || 0;
  const unit = c.unit || "películas";
  return `${n} ${n === 1 ? unit.replace(/s$/, "") : unit}`;
}

export function ListEntry(c, attrs = {}) {
  const picks = (c.picks || []).slice(0, 6);
  const head = h("span", { class: "list-entry__text" },
    c.eyebrow && (c.cover ? h("span", { class: "list-entry__kicker" }, c.eyebrow) : Eyebrow(c.eyebrow, { className: "list-entry__eyebrow" })),
    fitLines(h("strong", { class: "list-entry__name" }, c.title)),
    c.meta && h("span", { class: "list-entry__meta" }, c.meta));
  const row = c.cover
    ? h("span", { class: "list-entry__chips" }, picks.map((p) => h("span", { class: "list-entry__chip" }, [p.detail, p.title].filter(Boolean).join(" · "))))
    : h("span", { class: "list-entry__row", "aria-hidden": "true" }, picks.map((p) => h("span", { class: ["list-entry__pick", p.seen && "list-entry__pick--seen"] },
      h("img", { class: "list-entry__poster", src: sized(p.image, 110, 1.5), alt: "", decoding: "async", loading: "lazy" }),
      // V14 (ronda 3): la que ya viste lo dice en su póster (una saga: «Solo te falta una» y no se sabía cuál faltaba).
      p.seen && h("span", { class: "list-entry__seen" }, "Vista"))));
  const more = c.family === "moment" ? null : h("span", { class: "list-entry__more" },
    h("span", { class: "list-entry__more-label" }, `${LIST_MORE} ›`), h("span", { class: "list-entry__count" }, entryCount(c)));
  return h("div", { ...attrs, class: ["tile", "list-entry", c.cover && "list-entry--cover", attrs.class].filter(Boolean).join(" "),
    "aria-label": `${c.eyebrow ? `${c.eyebrow}: ` : ""}${c.title}. ${picks.map((p) => (p.seen ? `${p.title} (vista)` : p.title)).join(", ")}` }, head, row, more);
}

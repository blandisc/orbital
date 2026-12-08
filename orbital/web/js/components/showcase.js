import { h, hideAfterExit, mount, svg } from "../core/dom.js";
import { ICONS } from "../core/icons.js";
import { opened as noteOpened, shown as noteShown } from "../core/impressions.js";
import { measureFocusables, nextFocus } from "../core/spatial.js";
import { artEmblem, artHalo } from "./collection-card.js";
import { EmptyState, ErrorState, Eyebrow, fitLines, Progress, ScreenHead } from "./ui.js";

/**
 * Colecciones (☰; como la vitrina y la repisa del iPhone, ola 3 de «Una sola Orbital»): los premios y las listas famosas,
 * cada uno con cuánto llevas («12 de 96») y su barra. A (o tocar) abre su lista; B cierra.
 *
 * CO-3 (16 nov 2026): primero sale sin contar (load({ counts: false }), al instante) y la cuenta llega después.
 *
 * Una lista de «Esta semana» trae `art` (el slug de un género o una temporada): su ícono a color y su color, como en el
 * iPhone (Fernando, 23 nov 2026: «se ven todos grises»).
 *
 * LR-A y LN-A (7 dic 2026, como Descubre del iPhone): las listas que rotan llegan con su porqué (`eyebrow`, en turquesa), qué
 * son (`title`) y su fuente (`meta`, dato gris); las del turno primero y, al final, «Ver todas las listas» enseña las demás
 * (`more`). Lo que se ve de ellas y lo que abres va a las impresiones («lista:<id>»): la que no abres baja el turno siguiente.
 *
 * load({ counts }) → { collections: [{ id, title, eyebrow?, meta, family: "award" | "list", tint?, art?, total, seen, more? }], trakt } · onOpen(collection)
 */
export const MORE_LISTS = { id: "more:lists", family: "more", title: "Ver todas las listas" };

/** Lo que se pinta: sin «Ver todas», las del turno y la tarjeta «Ver todas las listas» al final de las listas. */
export function visibleCollections(items, showMore) {
  if (showMore || !items.some((c) => c.more)) return items.filter((c) => showMore || !c.more);
  return [...items.filter((c) => !c.more), MORE_LISTS];
}

/** «canon:sight-sound» → «lista:sight-sound» (la llave de la memoria de Descubre). */
export function listKey(c) {
  return c.family === "list" && c.eyebrow ? `lista:${String(c.id).replace(/^canon:/, "")}` : null;
}
/** C8: cuánto llevas de una colección con su veredicto: «3 de 12 · te faltan 9», «12 de 12 · completa», «0 de 12». */
export function collectionVerdict(seen, total) {
  const base = `${seen} de ${total}`;
  if (!total || !seen) return base;
  return seen >= total ? `${base} · completa` : `${base} · te faltan ${total - seen}`;
}

export function createShowcase({ load, onOpen, onMove, onClose, onChange, glyphs = () => ({}) }) {
  const head = h("div");
  const grid = h("div", { class: "showcase__grid", role: "group" });
  const status = h("div", { class: "showcase__status" });
  const el = h("section", { class: "showcase screen", hidden: true, "aria-label": "Colecciones" }, head, status, grid);

  let all = [];
  let items = [];
  let showMore = false;
  let focusId = "col:0";
  let token = 0;
  let cancelExit = () => {};
  let failed = false; // no llegaron: A (o el botón) reintenta

  async function open() {
    cancelExit();
    const mine = ++token;
    el.hidden = false;
    failed = false;
    mount(head, ScreenHead({ eyebrow: "Los premios y las listas famosas", title: "Colecciones" }));
    mount(grid);
    mount(status, EmptyState({ icon: "trophy", title: "Buscando las colecciones…" }));
    try {
      const res = await load({ counts: false });
      if (mine !== token) return;
      all = res.collections || [];
      showMore = false;
      items = visibleCollections(all, showMore);
      mount(status, res.trakt ? h("p", { class: "showcase__counting", role: "status" }, "Contando lo que viste…")
        : EmptyState({ icon: "info", title: "Con Trakt, cuánto llevas de cada una", text: "Conecta Trakt en Ajustes › Cuentas para ver qué ya viste." }));
      render();
      onMove?.();
      if (!res.trakt) return;
      const counted = await load({ counts: true });
      if (mine !== token) return;
      all = counted.collections || all;
      items = visibleCollections(all, showMore);
      mount(status);
      render({ keep: true });
    } catch (err) {
      if (mine !== token) return;
      if (items.length) mount(status); // ya se ven: sin la cuenta, igual se pueden abrir
      else {
        failed = true;
        mount(status, ErrorState({ title: "No pude traer Colecciones", text: "Lo que llevas de cada una sigue en Trakt. Revisa tu internet y vuelve a intentarlo.",
          glyph: glyphs().select, onRetry: () => open() }));
        onChange?.();
      }
    }
  }

  function render({ keep = false } = {}) {
    if (!keep) focusId = "col:0";
    mount(grid, items.map((c, i) => h("div", {
      class: ["tile", "showcase__item", `showcase__item--${c.family}`, artEmblem(c.art) && "showcase__item--art"], role: "button",
      tabindex: "-1", "data-focus-id": `col:${i}`, "data-tint": c.tint || null, style: artHalo(c.art) ? { "--halo": artHalo(c.art) } : null, "aria-label": c.family === "more" ? c.title : c.seen == null ? `${c.title}: ${c.total} títulos` : `${c.title}: ${c.seen} de ${c.total}`,
      onClick: () => (focusId === `col:${i}` ? choose(c) : (focusId = `col:${i}`, paint(), onMove?.())),
    },
    h("span", { class: "showcase__icon", "aria-hidden": "true" }, artEmblem(c.art)
      ? h("img", { class: "showcase__emblem", src: artEmblem(c.art), alt: "", decoding: "async" })
      : svg(ICONS[c.family === "award" ? "trophy" : "list"])),
    h("span", { class: "showcase__text" }, c.eyebrow && Eyebrow(c.eyebrow, { className: "showcase__eyebrow" }),
      fitLines(h("strong", { class: "showcase__name" }, c.title)) /* regla 16 (QA 7 dic 2026) */, c.meta && h("span", { class: "showcase__meta" }, c.meta)),
    c.family === "more" ? null :
    // Sin contar todavía: cuántos títulos tiene; la barra llega con la cuenta (y sin nada visto, vacía: BL-14).
    // BL-13 (25 nov 2026): la barra y la cifra en el mismo renglón, debajo del nombre (antes la cifra, a la derecha del
    // nombre, se lo comía: «Top 250 de IMDb» quedaba en «To…»).
    Progress(c.total && c.seen != null ? c.seen / c.total : null, { className: "showcase__progress", label: "Cuánto llevas", zero: true }),
    // C8: la cifra con su veredicto («3 de 12 · te faltan 9»; toda vista, «12 de 12 · completa»).
    c.family === "more" ? null : h("span", { class: "showcase__count" }, c.seen == null ? `${c.total} títulos` : collectionVerdict(c.seen, c.total)))));
    noteShown("lists", items.map(listKey).filter(Boolean));
    paint();
  }

  /** A, el clic o el dedo: «Ver todas las listas» enseña las demás; una lista se abre (y ya no se cansa). */
  function choose(c) {
    if (c.family === "more") {
      showMore = true;
      items = visibleCollections(all, showMore);
      render({ keep: true });
      onChange?.();
      return;
    }
    const key = listKey(c);
    if (key) noteOpened(key);
    onOpen?.(c);
  }

  function paint() {
    for (const node of grid.children) node.classList.toggle("is-focused", node.dataset.focusId === focusId);
    grid.querySelector(".tile.is-focused")?.scrollIntoView({ block: "nearest" });
  }

  function close() {
    if (el.hidden) return;
    token++;
    cancelExit = hideAfterExit(el, "screen--leaving", 300);
    onClose?.();
  }

  function handle(action) {
    if (el.hidden || el.classList.contains("screen--leaving")) return false;
    if (action === "back") { close(); return true; }
    if (action === "menu" || action === "search") return false;
    if (["up", "down", "left", "right"].includes(action)) {
      const next = nextFocus(measureFocusables(grid), focusId, action);
      if (!next) return "edge";
      focusId = next;
      paint();
      onMove?.();
      return true;
    }
    if (action === "select" && failed) { open(); return true; }
    if (action === "select") {
      const c = items[Number(focusId.split(":")[1])];
      if (c) choose(c);
      return true;
    }
    return true;
  }

  const hints = (g) => [failed && { glyph: g.select, label: "Reintentar", offscreen: true }, items.length && { glyph: g.select, label: "Ver la lista" }, { glyph: g.back, label: "Atrás", end: true }].filter(Boolean);

  return { el, open, close, handle, hints, get isOpen() { return !el.hidden && !el.classList.contains("screen--leaving"); } };
}

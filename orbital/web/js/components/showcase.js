import { h, hideAfterExit, mount, svg } from "../core/dom.js";
import { ICONS } from "../core/icons.js";
import { opened as noteOpened, shown as noteShown } from "../core/impressions.js";
import { measureFocusables, nextFocus } from "../core/spatial.js";
import { artEmblem, artHalo } from "./collection-card.js";
import { ListEntry } from "./list-entry.js";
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
 * son (`title`) y su fuente (`meta`, dato gris). Lo que se ve de ellas y lo que abres va a las impresiones («lista:<id>»): la que
 * no abres baja el turno siguiente. «Ver todas las listas» salió de las dos (iPhone 14 dic, la TV 15 dic 2026; Fer: «Quítalo
 * también»): cada lista se abre desde su encabezado con flecha.
 *
 * load({ counts }) → { collections: [{ id, title, eyebrow?, meta, family: "award" | "list", tint?, art?, total, seen }], trakt } · onOpen(collection)
 */

/** OE-A (Fernando, 8 dic 2026), el orden de Explorar, igual que el iPhone: Temporada, la saga (SG-E, 9 dic 2026), Para hoy, Descubre, el momento
 * y al final Colecciones, con su avance. */
export const SECTIONS = ["season", "saga", "today", "discover", "moment", "collections"];
/** El rótulo de cada parte (la saga y el momento traen su propio porqué). EX-1 y EX-2 (Fer, 15 dic 2026, como el iPhone):
 *  la Temporada lleva el suyo, «Esta temporada» (sin él, «Las 100 de Navidad» se leía como una lista más), y «Para hoy» se
 *  llama «Según tu ánimo» (repetía el «hoy» de «Lo que se ve hoy»; la salida «Para hoy» del mazo no cambia). */
export const SECTION_TITLES = { season: "Esta temporada", today: "Según tu ánimo", discover: "Descubre", collections: "Colecciones" };

/** Las partes en el orden en que se pintan, cada una con sus tarjetas: una parte sin tarjetas no existe (no deja su aire). */
export function sectionGroups(items) {
  const groups = [];
  items.forEach((c, i) => {
    const section = c.section || "discover";
    if (groups.at(-1)?.section !== section) groups.push({ section, title: SECTION_TITLES[section] || null, items: [] });
    groups.at(-1).items.push([c, i]);
  });
  return groups.filter((g) => g.items.length);
}

/** Lo que se pinta, en el orden de Explorar: las entradas y luego Colecciones. */
export function visibleCollections(items) {
  const rank = (c) => SECTIONS.indexOf(c.section || "discover");
  return items.map((c, n) => [c, n]).sort((a, b) => rank(a[0]) - rank(b[0]) || a[1] - b[1]).map(([c]) => c);
}

/** «Nunca la misma película dos veces en la pantalla» (OE-A): lo que enseña cada entrada no se repite en otra. */
export function repeatedPicks(items) {
  const seen = new Set();
  const repeated = [];
  for (const c of items) for (const p of c.picks || []) {
    const id = p.video_id || p.meta_id || p.key;
    if (seen.has(id)) repeated.push(id);
    seen.add(id);
  }
  return repeated;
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
      items = visibleCollections(all);
      // Sin Trakt, un renglón y no un aviso grande: con la letra muy grande en 1280×720 el aviso dejaba la cuadrícula más baja
      // que una entrada de lista (OE-A) y la enfocada quedaba en el fundido (G8, 8 dic 2026).
      mount(status, h("p", { class: "showcase__counting", role: "status" },
        res.trakt ? "Contando lo que viste…" : "Conecta Trakt en Ajustes › Cuentas para ver cuánto llevas de cada una."));
      render();
      onMove?.();
      if (!res.trakt) return;
      const counted = await load({ counts: true });
      if (mine !== token) return;
      all = counted.collections || all;
      items = visibleCollections(all);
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
    // EX (15 dic 2026, DS.Layout del iPhone): cada parte es un bloque; entre bloques --layout-between-sections, del rótulo a lo
    // suyo --layout-title-to-content y entre tarjetas --tile-gap (showcase.css). Sin sumas a mano ni márgenes por pieza.
    mount(grid, sectionGroups(items).map((g) => h("section", { class: "showcase__group", "aria-label": g.title || null },
      g.title && h("h2", { class: "showcase__section" }, g.title),
      h("div", { class: "showcase__tiles" }, g.items.map(([c, i]) => tile(c, i))))));
    noteShown("lists", items.map(listKey).filter(Boolean));
    noteShown("saga", items.filter((c) => c.family === "saga").flatMap((c) => c.picks.map((p) => p.meta_id)));
    paint();
  }

  // EX-5: con el mouse o el dedo, el encabezado (nombre con flecha) abre la lista al primer toque; el resto de la tarjeta, como
  // toda pieza, primero la enfoca. Con el mando y el teclado, A o Enter sobre la enfocada.
  function tile(c, i) {
    return c.picks ? ListEntry(c, {
      role: "button", tabindex: "-1", "data-focus-id": `col:${i}`,
      onClick: (e) => (focusId === `col:${i}` || e.target.closest?.(".list-entry__text") ? (focusId = `col:${i}`, paint(), choose(c)) : (focusId = `col:${i}`, paint(), onMove?.())),
    }) : h("div", {
      class: ["tile", "showcase__item", `showcase__item--${c.family}`, artEmblem(c.art) && "showcase__item--art"], role: "button",
      tabindex: "-1", "data-focus-id": `col:${i}`, "data-tint": c.tint || null, style: artHalo(c.art) ? { "--halo": artHalo(c.art) } : null, "aria-label": c.seen == null ? `${c.title}: ${c.total} títulos` : `${c.title}: ${c.seen} de ${c.total}`,
      onClick: () => (focusId === `col:${i}` ? choose(c) : (focusId = `col:${i}`, paint(), onMove?.())),
    },
    h("span", { class: "showcase__icon", "aria-hidden": "true" }, artEmblem(c.art)
      ? h("img", { class: "showcase__emblem", src: artEmblem(c.art), alt: "", decoding: "async" })
      : svg(ICONS[c.family === "award" ? "trophy" : "list"])),
    h("span", { class: "showcase__text" }, c.eyebrow && Eyebrow(c.eyebrow, { className: "showcase__eyebrow" }),
      fitLines(h("strong", { class: "showcase__name" }, c.title)) /* regla 16 (QA 7 dic 2026) */, c.meta && h("span", { class: "showcase__meta" }, c.meta)),
    // Sin contar todavía: cuántos títulos tiene; la barra llega con la cuenta (y sin nada visto, vacía: BL-14).
    // BL-13 (25 nov 2026): la barra y la cifra en el mismo renglón, debajo del nombre (antes la cifra, a la derecha del
    // nombre, se lo comía: «Top 250 de IMDb» quedaba en «To…»).
    Progress(c.total && c.seen != null ? c.seen / c.total : null, { className: "showcase__progress", label: "Cuánto llevas", zero: true }),
    // C8: la cifra con su veredicto («3 de 12 · te faltan 9»; toda vista, «12 de 12 · completa»).
    h("span", { class: "showcase__count" }, c.seen == null ? `${c.total} títulos` : collectionVerdict(c.seen, c.total)));
  }

  /** A, el clic o el dedo: una lista se abre (y ya no se cansa). */
  function choose(c) {
    const key = listKey(c);
    if (key) noteOpened(key);
    onOpen?.(c);
  }

  function paint() {
    for (const node of grid.querySelectorAll("[data-focus-id]")) node.classList.toggle("is-focused", node.dataset.focusId === focusId);
    grid.querySelector(".tile.is-focused")?.scrollIntoView({ block: "nearest" });
    requestAnimationFrame(wholeCards);
  }

  /** V14 (ronda 3): lo que queda cortado por la orilla de abajo («Para hoy» a media letra) no se ve: o entero o nada.
   *  IN-3 b (Fer, 15 dic 2026): arriba ya no se esconde (dejaba un hueco vacío al bajar): lo que sube se desvanece en el fundido
   *  de arriba (`showcase__grid--scrolled`, solo cuando ya bajaste: en reposo la primera fila se ve entera). Un fundido fijo
   *  (máscara) y una clase por cada vuelta del desplazamiento, en rAF: nada se anima solo. */
  function wholeCards() {
    const box = grid.getBoundingClientRect();
    grid.classList.toggle("showcase__grid--scrolled", grid.scrollTop > 0);
    for (const node of grid.querySelectorAll(".showcase__section, .showcase__tiles > *")) {
      const r = node.getBoundingClientRect();
      node.classList.toggle("showcase__cut", r.bottom > box.bottom + 1 && r.top >= box.top - 1);
    }
    // Un rótulo no se queda solo abajo: si su primera tarjeta no cabe, se va con ella (antes «Según tu ánimo» quedaba
    // huérfano al pie de 1920×1080, sobre un hueco).
    for (const group of grid.querySelectorAll(".showcase__group")) {
      const first = group.querySelector(".showcase__tiles > *");
      if (first?.classList.contains("showcase__cut") && first.getBoundingClientRect().bottom > box.bottom + 1) {
        group.querySelector(".showcase__section")?.classList.add("showcase__cut");
      }
    }
  }
  grid.addEventListener("scroll", () => requestAnimationFrame(wholeCards), { passive: true });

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

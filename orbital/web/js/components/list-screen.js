import { oneKind, withoutKind, wordmark } from "../core/format.js";
import { h, hideAfterExit, markGridEdge, mount, svg } from "../core/dom.js";
import { ICONS } from "../core/icons.js";
import { sized } from "../core/images.js";
import { rankOf } from "../core/foryou.js";
import { storage } from "../core/storage.js";
import { fillWindow, keepInView, windowCells } from "./browse.js";
import { Button } from "./button.js";
import { Card, RankedCard } from "./card.js";
import { SourceBadge } from "./collection-card.js";
import { PersonHead } from "./people.js";
import { Badge, Chip, CornerRibbon, EmptyState, ErrorState, FilterChip, Pill, PosterSkeletons, SectionHead, SelectMark } from "./ui.js";

/**
 * Una lista abierta de Películas y series (como SortableGrid del iPhone): arriba la lista en grande (estatuilla o logo,
 * nombre y dato), sus pestañas (Series · Películas, o los rankings de una plataforma) y la cuadrícula de pósters
 * con su nombre. ☰ abre «Ordenar y filtrar» (hoja); los filtros activos quedan como cápsulas arriba. Cada lista recuerda
 * cómo la ordenaste. Un ranking (Top 10) no se reordena.
 *
 * open({ id, title, meta, media: { statue?, logo? }, source?, person?, editable?, startAt?, tabs: [{ id, label, load, ranked?, brand?, noEdit?, empty?, menuLabel? }] })
 * `startAt(items) → índice`: dónde empieza el foco cuando llega lo de la pestaña con que abre (SF-A: una saga, en la que sigue).
 * `empty: { title, text }`: lo que dice una pestaña vacía (Biblioteca › Descargas) en lugar del texto de una lista;
 * `menuLabel`: lo que dice ☰ en el pie cuando esa pestaña no se ordena (Descargas: «Tus pedidos»).
 * `sections: [[id, nombre, ícono]]`: la pestaña va en renglones con su rótulo (Descargas: «Para ver sin internet» y «Lo que
 * pediste», como el iPhone); cada título dice el suyo en `section`. ↑ ↓ van al póster de arriba o de abajo más cercano.
 * `states: () => Promise<{ meta_id: "unwatched" | "watching" | "watched" }>` (en la pestaña o en la lista): se sabe cómo
 * vas con cada título y el filtro ofrece «Estado» (Por ver · Viendo · Vistas) en lugar de «Ocultar lo que ya vi», como
 * `ListFilterMenu` del iPhone (Mi lista, Favoritos y tus listas).
 * Una persona (`person`: foto, de dónde es y biografía, como PersonView del iPhone) va arriba de su filmografía; X
 * despliega la biografía.
 * Una lista tuya (`editable: { name, where }`: Mi lista, tus listas de Trakt y los montones de Guardado) se edita como el
 * iPhone (G3-A, 10 nov 2026): X (o ☰ › Elegir varios, o el botón «Editar» de arriba) pone la casilla en cada póster; A (o
 * un clic) elige o quita, Y («Con las elegidas…») abre lo que se puede hacer con ellas, «Todas» las elige todas y B o
 * «Listo» terminan; «Agregar» busca qué poner. Un ranking, un catálogo o Para ti no se editan.
 * Ordenar a mano (G4-A, ☰ de una lista tuya): A toma el póster enfocado, las flechas lo mueven, A lo suelta y B o «Listo»
 * guardan el orden (`onReorder`).
 * onPick(item) · onMore(item) · onSort(screen) · onMove() · onClose() · onBatch(screen) · onReorder(screen, ids) · onAdd() · onChange()
 */
// Sin «Como viene»: si no eliges orden, la lista va como llega (elegir otra vez el que está puesto lo quita).
// Los mismos órdenes que el iPhone (ListSort), con sus nombres.
export const SORTS = [
  { id: "best", label: "Mejor calificadas (IMDb y Trakt)" },
  { id: "imdb", label: "Mejor calificadas en IMDb" },
  { id: "trakt", label: "Mejor calificadas en Trakt" },
  { id: "year", label: "Año: más nuevas" }, // BL-11: la pareja de «Año: más viejas» (en el iPhone, pendiente)
  { id: "oldest", label: "Año: más viejas" },
  { id: "az", label: "A–Z" },
  // GD2 (Fernando, 13 nov 2026: «que en mis listas también pueda ordenar por agregadas»): solo donde hay fecha (Mi lista y
  // tus listas); una opción que no aplica no aparece (`sortsFor`). Lo que no trae fecha va al final, en su orden.
  { id: "added", label: "Agregadas: más recientes", needs: "added_at" },
  { id: "added_old", label: "Agregadas: más viejas", needs: "added_at" },
];
/** Los órdenes que aplican a lo cargado: uno que pide un dato que nadie trae no se ofrece. */
export const sortsFor = (items) => SORTS.filter((s) => !s.needs || (items || []).some((i) => i[s.needs] > 0));
/** La calificación mínima del filtro (como el iPhone: «De 7 para arriba») y el nombre de una década («90s», «2010s»). */
export const MIN_RATINGS = [6, 7, 8];
export const ratingName = (r) => `De ${r} para arriba`;
export const decadeName = (d) => (d >= 2000 ? `${d}s` : `${String(d % 100).padStart(2, "0")}s`);
const KIND_LABEL = { series: "Series", movie: "Películas" };
/** «Estado» (BI3-A del iPhone, `WatchStateName`): cómo vas con cada título. Las mismas palabras que el iPhone. */
export const WATCH_STATES = [["unwatched", "Por ver"], ["watching", "Viendo"], ["watched", "Vistas"]];
export const stateName = (id) => WATCH_STATES.find(([s]) => s === id)?.[1] || null;
/** Como `SavedModel.state(of:)`: vista (Trakt), a medias (Trakt o el avance de esta TV) o por ver. */
export function watchStates({ watched = [], watching = [] } = {}) {
  const out = {};
  for (const id of watching) out[id] = "watching";
  for (const id of watched) out[id] = "watched";
  return out;
}
const sortKey = (id) => `orbital.list.sort.${id}`;
const filterKey = (id) => `orbital.list.filters.${id}`;
/** Los filtros de una lista que sobreviven al reabrirla (P6), como su orden: tipo, género, calificación, década y «ocultar vistas». */
const KEPT_FILTERS = ["kind", "genre", "genreLabel", "minRating", "decade", "hideWatched", "state"];
export function keptFilters(listId) {
  const saved = storage.get(filterKey(listId), null);
  if (!saved || typeof saved !== "object") return {};
  return Object.fromEntries(KEPT_FILTERS.filter((k) => k in saved).map((k) => [k, saved[k]]));
}
const NO_FILTERS = { kind: "all", genre: null, genreLabel: null, minRating: null, decade: null, hideWatched: false, state: null };

/** Elegir un orden: el que ya estaba puesto se quita (vuelve a «default»). Se recuerda lo que QUEDA puesto: antes se
 * guardaba el que se pidió, y al quitarlo y reabrir la lista volvía el que quitaste. */
export function chooseSort(listId, current, id) {
  const next = current === id ? "default" : id;
  storage.set(sortKey(listId), next);
  return next;
}

const ART_WIDTH = 480; // LI-A: el ancho del arte del fondo (borroso: más no se nota)

export function createListScreen({ onPick, onMore, onSort, onMove, onClose, onBatch, onReorder, onAdd, onChange, onTool, ratings, watched, glyphs = () => ({}) }) {
  const media = h("span", { class: "list-screen__media", "aria-hidden": "true" });
  const title = h("h2", { class: "list-screen__title" });
  const meta = h("span", { class: "list-screen__meta" });
  const chips = h("div", { class: "list-screen__chips" });
  const tools = h("span", { class: "list-screen__tools", hidden: true }); // «Editar» · «Agregar» y «Listo»: el camino del mouse y el dedo
  const tabsEl = h("div", { class: "list-screen__tabs", role: "tablist" });
  const grid = h("div", { class: ["card-grid", "list-screen__grid"], role: "group" });
  const viewport = h("div", { class: "list-screen__viewport" }, grid);
  const status = h("div", { class: "list-screen__status" });
  const about = h("div", { hidden: true }); // una persona: su foto y su biografía (PersonHead)
  // LI-A «Lista por dentro» (Fernando, 11 dic 2026: «Navidad… el título y la fecha muy chico, no había un fondo, no había una
  // cuadrícula, no había una decoración»): detrás de todo, el arte de la lista (el de su primera película, si no trae uno),
  // borroso, oscuro y teñido con su color; adelante, la portada de la lista y la cuadrícula.
  const art = h("div", { class: "list-screen__art", "aria-hidden": "true" });
  const el = h("section", { class: "list-screen screen", hidden: true, "aria-label": "Lista" }, art,
    h("header", { class: "list-screen__head" }, media, h("span", { class: "list-screen__heading" }, title, meta), tools, chips),
    about, tabsEl, status, viewport);

  let list = null; // lo que se abrió
  let tab = 0;
  const loaded = new Map(); // pestaña → items
  const failedTabs = new Set(); // pestañas que no llegaron (su error con «Reintentar»)
  let shown = []; // lo que se ve (ordenado y filtrado)
  let zone = "grid"; // "tabs" | "grid"
  let index = 0;
  let startAt = null; // SF-A: dónde empieza el foco al llegar lo de la primera pestaña (una saga: en la que sigue)
  let attempt = 0;
  let editing = false; // una lista tuya, eligiendo varios (G3-A)
  let chosen = new Set(); // los elegidos (meta_id)
  let reordering = false; // ordenar a mano (G4-A)
  let grabbed = false; // con el póster tomado: las flechas lo mueven
  let settings = { sort: "default", kind: "all", genre: null, minRating: null, decade: null, hideWatched: false, state: null, pile: null };
  /** La calificación de un título juntando los servicios que la tengan (el promedio de IMDb y Trakt), como el iPhone. */
  const score = (i) => {
    const found = [imdb[i.meta_id], i.rating].filter((v) => v > 0);
    return found.length ? found.reduce((a, b) => a + b, 0) / found.length : null;
  };
  /** Las de IMDb (Cinemeta), cuando un orden o un filtro las necesita. */
  async function needImdb() {
    const ids = (loaded.get(tab) || []).filter((i) => imdb[i.meta_id] == null).map((i) => ({ kind: i.kind, meta_id: i.meta_id }));
    if (ids.length) Object.assign(imdb, await ratings?.(ids).catch(() => ({})) ?? {});
  }
  let imdb = {}; // IMDb → calificación (se pide al ordenar por IMDb)
  let seen = null; // lo que ya viste (Trakt), al pedir «Ocultar lo que ya vi»
  let states = null; // cómo vas con cada título (meta_id → estado), al pedir «Estado»
  const statesSource = () => current()?.states || list?.states || null;
  async function needStates() {
    if (!states && statesSource()) states = (await statesSource()().catch(() => ({}))) || {};
  }
  let cancelExit = () => {};

  const current = () => list?.tabs[tab];
  // Un ranking de verdad: la pestaña lo pide y sus títulos traen puesto (R2: Criterion pedía ranking sin puestos).
  const ranked = () => !!current()?.ranked && (loaded.get(tab) || []).some((item) => rankOf(item) != null);

  /** La biografía de una persona: tres líneas o desplegada (X, un clic o el dedo). FI-14: el pie cambia con ella. */
  function toggleBio() { about.firstChild?.classList.toggle("person-head--open"); onMove?.(); onChange?.(); }
  /** FI-14 (24 nov): ¿hay biografía que leer? Solo si se corta (o ya está abierta): antes «X Biografía» salía aunque cupiera
   *  entera y X no hiciera nada visible. */
  const bioOpen = () => !!about.firstChild?.classList.contains("person-head--open");
  const bioCut = () => { const bio = about.querySelector(".person-head__bio"); return !!bio && bio.scrollHeight > bio.clientHeight + 1; };
  const bioMore = () => !!list?.person?.biography && !about.hidden && (bioOpen() || bioCut());

  /** LI-A: el arte del fondo: el de su primera película con fondo ancho, una vez por lista (cambiar de pestaña no lo
   *  cambia). En tamaño chico: el desenfoque lo borra igual y uno de 4K pesaba sin razón (ronda 1). */
  function paintArt(items = []) {
    if (art.dataset.src) return;
    const hero = items.find((i) => i?.hero)?.hero;
    if (!hero) return;
    const src = sized(hero, ART_WIDTH);
    art.dataset.src = src;
    mount(art, h("img", { src, alt: "", decoding: "async" }));
  }

  function paintHead() {
    // Una lista de «Esta semana»: su ícono a color con el resplandor de su color, como el iPhone.
    mount(media, list.media?.emblem ? h("img", { class: "list-screen__emblem", src: list.media.emblem, alt: "", style: list.media.halo ? { "--halo": list.media.halo } : null })
      : list.media?.statue ? h("img", { class: "list-screen__statue", src: list.media.statue, alt: "" })
      : list.media?.logo ? h("img", { class: ["list-screen__logo", list.media.mono && "list-screen__logo--mono"], src: list.media.logo, alt: "" }) : null);
    media.hidden = !media.firstChild;
    title.textContent = list.title;
    // Un premio: su nombre con remate y su metal (award-wordmark, de collection-card).
    // Un nombre largo (una lista de Trakt: «The 25 Best Sci-Fi Movies of the 21st Century (So Far)») baja un paso: en la
    // Legion Go, en dos renglones de `display`, se salía por arriba (10 nov 2026).
    title.className = ["list-screen__title", String(list.title || "").length > 32 && "list-screen__title--long", list.metal && "award-wordmark",
      list.metal && `award-wordmark--${list.metal}`].filter(Boolean).join(" ");
    if (list.metal) title.textContent = wordmark(list.title);
    mount(meta, [list.source && SourceBadge(list.source), list.meta && h("span", {}, list.meta)].filter(Boolean));
    el.style.setProperty("--list-tint", list.media?.halo || "var(--color-orbital)"); // LI-A: el color de la lista tiñe el fondo
    mount(about, list.person ? PersonHead(list.person, { onToggle: toggleBio }) : null);
    about.hidden = !list.person;
    paintTools();
  }

  /** «Editar» (o, editando, «Agregar» y «Listo»): lo mismo que X, ☰ › Agregar a esta lista y B, a la vista para el mouse
   *  y el dedo. */
  function paintTools() {
    // SG1 (13 nov 2026): lo de la pestaña va en el renglón, a la vista para el mouse y el dedo (el reloj del Historial en
    // Vistas, ＋ en Listas); con el mando, lo mismo está en ☰. «Editar» solo donde hay títulos que elegir.
    const own = !editing && !reordering ? (current()?.tools || []).map((t) => Button({ label: t.label, icon: t.icon, onPress: () => onTool?.(t.command) })) : [];
    const editable = list.editable && !current()?.noEdit;
    tools.hidden = !editable && !own.length;
    const count = chosen.size;
    mount(tools, !editable ? own : reordering
      ? Button({ label: "Listo", variant: "primary", onPress: () => setReordering(false) })
      : editing
      ? [h("span", { class: "list-screen__count" }, count ? `${count} ${count === 1 ? "elegida" : "elegidas"} de ${shown.length}` : "Elige cuáles"),
        Button({ label: "Todas", onPress: () => chooseAll() }),
        count > 0 && Button({ label: "Con las elegidas…", onPress: () => onBatch?.(api) }),
        list.editable.add !== false && Button({ label: "Agregar", onPress: () => onAdd?.() }),
        Button({ label: "Listo", variant: "primary", onPress: () => setEditing(false) })].filter(Boolean)
      : [...own, Button({ label: "Editar", onPress: () => setEditing(true) })]);
  }

  function setEditing(on) {
    if (!list?.editable || editing === on) return;
    editing = on;
    reordering = false;
    chosen = new Set();
    zone = "grid";
    onMove?.();
    paintTools();
    paintGrid();
    onChange?.();
  }

  /** Elegir (o soltar) un póster; «Todas» elige lo que se ve (otra vez, ninguna). */
  function toggleChosen(item) {
    if (!item) return;
    if (chosen.has(item.meta_id)) chosen.delete(item.meta_id); else chosen.add(item.meta_id);
    paintTools();
    paintGrid();
    onChange?.();
  }
  function chooseAll() {
    chosen = chosen.size === shown.length ? new Set() : new Set(shown.map((i) => i.meta_id));
    paintTools();
    paintGrid();
    onChange?.();
  }

  /** Ordenar a mano: la lista va como viene (sin otro orden ni filtros) y, al terminar, se guarda tu orden. */
  function setReordering(on) {
    if (!list?.editable || reordering === on) return;
    if (!on) onReorder?.(api, (loaded.get(tab) || []).map((i) => i.meta_id));
    reordering = on;
    editing = false;
    grabbed = false;
    if (on) settings = { ...settings, sort: "default", ...NO_FILTERS };
    zone = "grid";
    onMove?.();
    refresh();
    paintTools();
    onChange?.();
  }

  /** Con el póster tomado, ← → ↑ ↓ lo cambian de lugar. */
  function moveGrabbed(to) {
    const items = [...(loaded.get(tab) || [])];
    if (to < 0 || to >= items.length) return;
    const [item] = items.splice(index, 1);
    items.splice(to, 0, item);
    loaded.set(tab, items);
    index = to;
    refresh();
  }

  /** Lo de la persona que llega después (TMDB): su foto, de dónde es y su biografía. */
  function setHeading(titleText, metaText) {
    if (!list) return;
    if (titleText) list.title = titleText;
    if (metaText != null) list.meta = metaText;
    paintHead();
  }

  function setPerson(person) {
    if (!list?.person) return;
    list.person = { ...list.person, ...person };
    paintHead();
    requestAnimationFrame(() => onChange?.()); // FI-14: ya se sabe si la biografía se corta
  }

  function paintTabs() {
    tabsEl.hidden = list.tabs.length < 2;
    mount(tabsEl, list.tabs.map((t, i) => Pill(t.label, {
      on: i === tab, tone: "tab", className: zone === "tabs" && i === tab && "is-focused",
      tabindex: "-1", role: "tab", "aria-selected": i === tab ? "true" : "false", onClick: () => switchTab(i),
    })));
  }

  /** Lo que se ve: el orden y los filtros que elegiste (un ranking se queda en su orden). */
  const piles = () => current()?.piles || null;
  const pileOf = (use) => (piles()?.some(([id]) => id === use.pile) ? use.pile : piles()?.[0]?.[0] ?? null);
  const pileNow = () => pileOf(settings);

  function arrange(items, use = settings) {
    const pile = pileOf(use);
    let out = items.filter((i) => (!pile || (i.pile || piles()[0][0]) === pile) && (use.kind === "all" || i.kind === use.kind)
      && (!use.genre || (i.genres || []).includes(use.genre))
      && (use.minRating == null || (score(i) ?? 0) >= use.minRating)
      && (use.decade == null || Math.floor((Number(i.year) || 0) / 10) * 10 === use.decade)
      && (!use.hideWatched || statesSource() || !seen?.has(i.meta_id))
      && (!use.state || !statesSource() || (states?.[i.meta_id] || "unwatched") === use.state));
    if (ranked()) return out;
    const sections = current()?.sections;
    if (sections) return sections.flatMap(([id]) => out.filter((i) => i.section === id)); // en renglones: cada uno con lo suyo
    const by = {
      best: (a, b) => (score(b) ?? 0) - (score(a) ?? 0),
      imdb: (a, b) => (imdb[b.meta_id] ?? 0) - (imdb[a.meta_id] ?? 0),
      oldest: (a, b) => (Number(a.year) || Infinity) - (Number(b.year) || Infinity),
      trakt: (a, b) => (b.rating ?? 0) - (a.rating ?? 0),
      year: (a, b) => (b.year ?? 0) - (a.year ?? 0),
      az: (a, b) => String(a.title).localeCompare(String(b.title), "es"),
      added: (a, b) => (b.added_at || -Infinity) - (a.added_at || -Infinity) || 0,
      added_old: (a, b) => (a.added_at || Infinity) - (b.added_at || Infinity) || 0,
    }[use.sort];
    if (by) out = [...out].sort(by);
    return out;
  }

  /** Lo que está filtrando, cada uno con cómo se quita (`without`): las fichas de arriba, su × y la sugerencia de cero. */
  const activeFilters = () => [
    piles() && pileNow() !== piles()[0][0] && { id: "pile", label: piles().find(([id]) => id === pileNow())?.[1], without: { pile: piles()[0][0] } },
    settings.sort !== "default" && !ranked() && { id: "sort", label: SORTS.find((s) => s.id === settings.sort)?.label, without: { sort: "default" } },
    settings.kind !== "all" && { id: "kind", label: KIND_LABEL[settings.kind], without: { kind: "all" } },
    settings.genre && { id: "genre", label: settings.genreLabel, without: { genre: null, genreLabel: null } },
    settings.minRating != null && { id: "minRating", label: ratingName(settings.minRating), without: { minRating: null } },
    settings.decade != null && { id: "decade", label: decadeName(settings.decade), without: { decade: null } },
    settings.hideWatched && !statesSource() && { id: "hideWatched", label: "Sin lo que ya viste", without: { hideWatched: false } },
    settings.state && statesSource() && { id: "state", label: stateName(settings.state), without: { state: null } },
  ].filter((f) => f && f.label);

  /** P6: los filtros se recuerdan por lista (el orden ya se recordaba, `chooseSort`). */
  function keepFilters() {
    if (list?.id) storage.set(filterKey(list.id), Object.fromEntries(KEPT_FILTERS.map((k) => [k, settings[k] ?? null])));
  }

  /** El × de una ficha (o «Quitar …» de la sugerencia): quita ese filtro y nada más. */
  function removeFilter(filter) {
    if (filter.id === "sort") settings.sort = chooseSort(list.id, settings.sort, settings.sort);
    else settings = { ...settings, ...filter.without };
    keepFilters();
    index = 0;
    onMove?.();
    refresh();
    if (filter.id === "pile") paintTools();
    onChange?.();
  }

  /** C7: con cero, el filtro que más devuelve al quitarlo (con lo que ya está cargado, sin preguntar al servidor). */
  function bestRemoval() {
    const items = loaded.get(tab) || [];
    let best = null;
    for (const filter of activeFilters()) {
      if (filter.id === "sort") continue; // ordenar no quita nada
      const count = arrange(items, { ...settings, ...filter.without }).length;
      if (count > 0 && (!best || count > best.count)) best = { filter, count };
    }
    return best;
  }

  function paintChips() {
    // C7: lo que filtra, como ficha con su × (tocarla lo quita); con el mando, lo mismo está en ☰ «Ordenar y filtrar».
    mount(chips, activeFilters().map((f) => FilterChip(f.label, { onRemove: () => removeFilter(f) })));
  }

  let statusAction = null; // el primer paso del vacío o del error: A (o su botón) lo hace

  /** Lo de arriba de la cuadrícula cuando no hay qué ver: cargando, el error, la lista vacía o nada con esos filtros. */
  function paintStatus(items) {
    const g = glyphs();
    statusAction = null;
    const step = (label, run) => { statusAction = run; return { label, glyph: g.select, onPress: run }; };
    if (failedTabs.has(tab)) {
      // C5: qué pasó, qué no se perdió y «Reintentar», que la vuelve a pedir (antes, el texto del servidor sin botón).
      const again = step("Reintentar", () => load(tab, { again: true }));
      return mount(status, ErrorState({ title: `No pude traer ${list.title}`, text: "La lista sigue igual. Revisa tu internet y vuelve a intentarlo.",
        glyph: again.glyph, onRetry: again.onPress }));
    }
    // C9: mientras llega, qué se prepara (con la forma de la cuadrícula debajo), no un gris mudo.
    if (!items) return mount(status, h("p", { class: "list-screen__waiting", role: "status" }, `Trayendo los títulos de ${list.title}…`));
    if (!items.length || !activeFilters().length) {
      // C4: qué vas a tener aquí y un primer paso, sin culpar.
      const canAdd = list.editable && list.editable.add !== false && !current()?.noEdit;
      const own = current()?.empty; // una pestaña que dice qué va ahí (Biblioteca › Descargas)
      if (own && !items.length) return mount(status, EmptyState({ icon: own.icon || "list", title: own.title, text: own.text }));
      return mount(status, canAdd
        ? EmptyState({ icon: "list", title: `Lo que agregues a ${list.editable.name || "esta lista"} sale aquí`,
          text: "Busca una película o una serie y agrégala.", action: step("Agregar", () => onAdd?.()) })
        : EmptyState({ icon: "list", title: "Aquí van los títulos de esta lista", text: "Todavía no trae ninguno; se pone al día sola.",
          action: step("Volver a cargar", () => load(tab, { again: true })) }));
    }
    // C7: con cero, qué quitar y cuántos vuelves a ver («Quita «Terror» y ves 12»).
    const fix = bestRemoval();
    return mount(status, EmptyState({ icon: "list", title: "Nada con esos filtros",
      text: fix ? `Quita «${fix.filter.label}» y ves ${fix.count}.` : "Quita alguno con su × o en ☰ «Ordenar y filtrar».",
      action: fix ? step(`Quitar «${fix.filter.label}»`, () => removeFilter(fix.filter)) : null }));
  }

  function paintGrid() {
    const items = loaded.get(tab);
    // Cargando: la forma de la cuadrícula (esqueleto) y qué se prepara; vacía, sin nada con esos filtros o con error: su estado
    // vacío (o su error) con el primer paso.
    status.hidden = !failedTabs.has(tab) && !!items?.length && !!shown.length;
    if (!status.hidden) paintStatus(items);
    else statusAction = null;
    if (!items && !failedTabs.has(tab)) mount(grid, PosterSkeletons(12));
    // V4: una lista de cientos (un género, tu historial) arma solo lo que está cerca de la vista (browse.js · windowCells). El
    // Top 10 no: son diez y cada uno va con su cifra.
    else if (ranked()) mount(grid, shown.map((item, i) => cell(item, i)));
    else if (current()?.sections) mount(grid, sectioned());
    else mount(grid, windowCells(grid, shown.length, (i) => cell(shown[i], i), { focusIdOf: (i) => `item:${i}` }));
    grid.dataset.shift = "0";
    grid.style.transform = "";
    paintFocus();
  }

  /** Una pestaña en renglones (Descargas): el rótulo de cada uno arriba de sus pósters; un renglón vacío no sale. */
  function sectioned() {
    const out = [];
    for (const [id, label, icon] of current().sections) {
      if (!shown.some((i) => i.section === id)) continue;
      out.push(SectionHead(label, { level: "section", icon, className: "list-screen__section" }));
      shown.forEach((item, i) => { if (item.section === id) out.push(cell(item, i)); });
    }
    return out;
  }

  /** ↑ ↓ en renglones: el póster de la fila de arriba (o de abajo) que queda más cerca, aunque cambie de renglón. */
  function verticalStep(dir) {
    const cards = [...grid.querySelectorAll(":scope > .card")];
    const from = cards[index];
    if (!from) return index;
    const rows = dir > 0 ? cards.filter((c) => c.offsetTop > from.offsetTop + 2) : cards.filter((c) => c.offsetTop < from.offsetTop - 2);
    if (!rows.length) return dir > 0 ? index : -1;
    const top = dir > 0 ? Math.min(...rows.map((c) => c.offsetTop)) : Math.max(...rows.map((c) => c.offsetTop));
    const row = rows.filter((c) => Math.abs(c.offsetTop - top) <= 2);
    const near = row.reduce((a, b) => (Math.abs(b.offsetLeft - from.offsetLeft) < Math.abs(a.offsetLeft - from.offsetLeft) ? b : a));
    return cards.indexOf(near);
  }

  /** ¿Lo que se ve es todo de un tipo? Se cuenta una vez por lista, no una por portada. */
  let kindOf = { list: null, one: false };
  const sameKind = () => (kindOf.list === shown ? kindOf.one : (kindOf = { list: shown, one: oneKind(shown) }).one);

  /** Una portada de la lista, con su foco, su nota y, editando, su marca. */
  function cell(item, i) {
    const focusHere = () => { zone = "grid"; index = i; paintFocus(); };
    // Editando, el póster ya no abre la ficha (para no tropezar, como el iPhone): se quita con su «−» (o A).
    const options = { caption: true, onPress: () => { focusHere(); if (editing) toggleChosen(item); else if (!reordering) onPick?.(item); },
      onMore: () => { focusHere(); onMore?.(item); } };
    // B3 (ronda 3): en una lista de puras películas (o puras series) el pie no repite «Película ·» en cada póster: solo el año.
    const shownItem = sameKind() ? { ...item, subtitle: withoutKind(item.subtitle) } : item;
    const built = ranked() ? RankedCard(shownItem, { ...options, brand: current()?.brand }) : { card: Card(shownItem, options) };
    built.card.dataset.focusId = `item:${i}`;
    if (item.day_label === "Nuevo") built.card.append(CornerRibbon()); // como en la fila: el listón, no una placa
    else if (item.award_year || item.day_label) built.card.append(Chip(String(item.award_year || item.day_label), { plate: true, className: "list-screen__note" }));
    if (editing) built.card.append(SelectMark(chosen.has(item.meta_id), { label: item.title, onPress: () => { focusHere(); toggleChosen(item); } }));
    // BL-6 (25 nov 2026): el tomado tiene su marca, distinta de la del foco (antes se veía idéntico al enfocado): sube más y
    // lleva el ícono de mover en su placa.
    if (reordering && grabbed && i === index) {
      built.card.classList.add("list-screen__grabbed");
      built.card.append(Badge(svg(ICONS.swap), { plate: true, className: "list-screen__grab" }));
    }
    return built.el ?? built.card;
  }

  function paintFocus() {
    grid.querySelectorAll(".card").forEach((card, i) => {
      const on = zone === "grid" && i === index;
      card.classList.toggle("is-focused", on);
      card.tabIndex = on ? 0 : -1;
      if (on) markGridEdge(card);
    });
    paintTabs();
    if (zone === "grid" && shown.length) keepInView(grid, viewport, `item:${index}`);
    else fillWindow(grid, viewport); // V4: con el foco en las pestañas, lo que se ve también va armado
  }

  function refresh() {
    shown = arrange(loaded.get(tab) || []);
    if (startAt && shown.length) { // una vez, con lo que se ve (ya ordenado y filtrado)
      index = Math.max(0, Number(startAt(shown)) || 0);
      startAt = null;
    }
    index = Math.min(index, Math.max(0, shown.length - 1));
    paintChips();
    paintGrid();
  }

  async function load(i, { again = false } = {}) {
    if (again) loaded.delete(i);
    if (loaded.has(i)) return refresh();
    const mine = ++attempt;
    failedTabs.delete(i);
    refresh();
    try {
      const items = await list.tabs[i].load();
      if (mine !== attempt || !list) return;
      loaded.set(i, Array.isArray(items) ? items : []);
      if (i === tab) paintArt(loaded.get(i));
      // P6: los filtros que volvieron al reabrir necesitan sus datos (las notas de IMDb, lo que ya viste).
      if (i === tab && (settings.minRating != null || settings.sort === "imdb" || settings.sort === "best")) await needImdb();
      if (i === tab && settings.hideWatched && !seen) seen = new Set(await watched?.().catch(() => []) ?? []);
      if (i === tab && settings.state) await needStates();
      if (mine !== attempt || !list) return;
    } catch {
      if (mine !== attempt) return;
      failedTabs.add(i); // C5: su error con «Reintentar» (paintStatus), no el texto del servidor
    }
    if (i === tab) { refresh(); onChange?.(); }
  }

  function switchTab(i) {
    if (i === tab || i < 0 || i >= list.tabs.length) return false;
    tab = i;
    startAt = null;
    index = 0;
    if (editing) setEditing(false);
    onMove?.();
    load(i);
    paintTools();
    onChange?.();
    return true;
  }

  function open(next) {
    cancelExit();
    list = { ...next, tabs: next.tabs?.length ? next.tabs : [] };
    tab = Math.min(next.tab || 0, Math.max(0, list.tabs.length - 1)); // al ponerse al día (Guardado), en la pestaña que tenías
    index = 0;
    startAt = typeof next.startAt === "function" ? next.startAt : null;
    zone = "grid";
    editing = false;
    reordering = false;
    grabbed = false;
    chosen = new Set();
    loaded.clear();
    failedTabs.clear();
    states = null;
    // P6: al reabrir, el orden y los filtros que dejaste en esta lista.
    settings = { sort: storage.get(sortKey(list.id), "default"), ...NO_FILTERS, ...keptFilters(list.id), pile: next.pile || null };
    if (art.dataset.list !== String(next.id)) { // LI-A: una lista nueva, su fondo nuevo; la misma (al ponerse al día), el mismo
      art.dataset.list = String(next.id);
      delete art.dataset.src;
      mount(art);
    }
    paintHead();
    el.hidden = false;
    load(tab);
  }

  function close() {
    if (el.hidden) return;
    attempt++;
    cancelExit = hideAfterExit(el, "screen--leaving", 300);
    onClose?.(list);
  }

  /** Columnas de la cuadrícula: las que caben en el primer renglón (se mide, no se adivina). */
  function columns() {
    const cards = [...grid.children].filter((c) => !c.classList.contains("list-screen__section"));
    if (!cards.length) return 1;
    const top = cards[0].offsetTop;
    const n = cards.findIndex((c) => c.offsetTop > top + 2);
    return n < 0 ? cards.length : n;
  }

  function handle(action) {
    if (el.hidden || el.classList.contains("screen--leaving")) return false;
    if (action === "back" && editing) { setEditing(false); return true; } // B: «Listo»
    if (action === "back" && reordering) { setReordering(false); return true; }
    // PS-4 (16 nov 2026): de la segunda fila para abajo, B primero sube al principio; arriba, cierra.
    if (action === "back" && zone === "grid" && index >= columns()) { index = 0; onMove?.(); paintFocus(); return true; }
    if (action === "back") { close(); return true; }
    if (action === "menu") { onSort?.(api); return true; }
    if (action === "prevsection" || action === "nextsection") { switchTab(tab + (action === "nextsection" ? 1 : -1)); return true; }
    if (zone === "tabs") {
      if (action === "left" || action === "right") { switchTab(tab + (action === "right" ? 1 : -1)); return true; }
      if (action === "down" || action === "select") { zone = "grid"; onMove?.(); paintFocus(); }
      return true;
    }
    const cols = columns();
    const moves = { left: -1, right: 1, up: -cols, down: cols, pageleft: -cols * 3, pageright: cols * 3 };
    if (current()?.sections && (action === "up" || action === "down") && !(reordering && grabbed)) moves[action] = verticalStep(action === "down" ? 1 : -1) - index;
    if (action in moves && reordering && grabbed) { moveGrabbed(index + moves[action]); onMove?.(); return true; }
    if (action in moves) {
      const to = index + moves[action];
      if (action === "up" && to < 0 && list.tabs.length > 1) { zone = "tabs"; onMove?.(); paintFocus(); return true; }
      if (to < 0 || to >= shown.length || (action === "left" && index % cols === 0)) return true; // a la izquierda no da la vuelta
      index = to;
      onMove?.();
      paintFocus();
      return true;
    }
    const item = shown[index];
    if (action === "select" && !item && statusAction) { statusAction(); return true; } // el primer paso del vacío o «Reintentar»
    if (reordering) {
      if (action === "select" || action === "alt") { grabbed = !grabbed; onMove?.(); paintGrid(); onChange?.(); }
      return true;
    }
    if (action === "alt" && list.editable && !current()?.noEdit) { setEditing(!editing); return true; } // X: Editar · Listo
    if (action === "select" && editing) { toggleChosen(item); return true; }
    if (action === "options" && editing && chosen.size) { onBatch?.(api); return true; }
    if (action === "alt" && list.person?.biography) { if (bioMore()) toggleBio(); return true; }
    if (action === "select" || action === "alt") { if (item) onPick?.(item); return true; }
    if (action === "options") { if (item) onMore?.(item); return true; }
    return true;
  }

  /** Para la hoja «Ordenar y filtrar» (main.js la arma con esto). */
  const api = {
    get id() { return list?.id; },
    get settings() { return { ...settings }; },
    get ranked() { return ranked(); },
    /** Los géneros que hay en lo cargado (para el filtro). */
    genres() {
      const all = new Set();
      for (const i of loaded.get(tab) || []) (i.genres || []).forEach((g) => all.add(g));
      return [...all].sort();
    },
    /** Las décadas que hay en lo cargado, de la más nueva a la más vieja (el filtro sale si hay más de una). */
    decades() {
      const all = new Set((loaded.get(tab) || []).map((i) => Number(i.year)).filter((y) => y > 0).map((y) => Math.floor(y / 10) * 10));
      return [...all].sort((a, b) => b - a);
    },
    /** Sus pestañas ya son Series · Películas (entonces el filtro de tipo sobra). */
    get kindTabs() { return !!list?.tabs.some((t) => t.id === "series" || t.id === "movie"); },
    /** Los órdenes que aplican aquí (sin fecha de cuando la agregaste, no hay «Agregadas»). */
    sorts() { return sortsFor(loaded.get(tab)); },
    // BL-7 (25 nov 2026): cada orden y cada filtro avisan al cambiar (onChange): el pie «Ordenar y filtrar · N» iba un
    // filtro atrasado.
    async setSort(id) {
      settings.sort = chooseSort(list.id, settings.sort, id);
      if (id === "imdb" || id === "best") await needImdb();
      index = 0;
      refresh();
      onChange?.();
    },
    setKind(kind) { settings.kind = kind; keepFilters(); index = 0; refresh(); onChange?.(); },
    setGenre(genre, label) { settings.genre = genre; settings.genreLabel = label; keepFilters(); index = 0; refresh(); onChange?.(); },
    async setMinRating(value) {
      settings.minRating = value;
      keepFilters();
      if (value != null) await needImdb();
      index = 0;
      refresh();
      onChange?.();
    },
    setDecade(decade) { settings.decade = decade; keepFilters(); index = 0; refresh(); onChange?.(); },
    /** Una lista tuya: `{ name, where }` («Mi lista» y «watchlist», «Terror de octubre» y «list:123»), o null. */
    get editable() { return list?.editable ?? null; },
    get editing() { return editing; },
    setEditing,
    /** La pestaña que ves (en Guardado, el montón: «in_list», «watching»…; en Vistas, el que eliges: «watched» o «dropped»). */
    get tabId() { return piles() ? pileNow() : current()?.id; },
    /** Los montones de esta pestaña, [[id, nombre]] (Vistas · Las dejé), o []. */
    piles() { return piles() || []; },
    get pile() { return pileNow(); },
    setPile(id) { settings.pile = id; index = 0; refresh(); paintTools(); onChange?.(); },
    /** Los elegidos, en el orden en que se ven. */
    get chosen() { return shown.filter((i) => chosen.has(i.meta_id)); },
    chooseAll,
    get reordering() { return reordering; },
    setReordering,
    /** Lo que hay en la pestaña (duplicar, «Sí, las dejé»). */
    get items() { return [...(loaded.get(tab) || [])]; },
    /** Saca un título de lo cargado (cambia al instante); devuelve dónde estaba, para `restore` («Deshacer»). */
    without(metaId) {
      const removed = [];
      for (const [t, items] of loaded) {
        const at = items.findIndex((i) => i.meta_id === metaId);
        if (at >= 0) { removed.push([t, at, items[at]]); loaded.set(t, items.filter((_, n) => n !== at)); }
      }
      refresh();
      return removed;
    },
    /** Lo regresa a su lugar (lo que dio `without`). */
    restore(removed) {
      for (const [t, at, item] of removed) {
        const items = [...(loaded.get(t) || [])];
        if (!items.some((i) => i.meta_id === item.meta_id)) items.splice(Math.min(at, items.length), 0, item);
        loaded.set(t, items);
      }
      refresh();
    },
    /** Uno nuevo («Agregar»): al principio de cada pestaña donde va (la única, o la de su tipo). */
    prepend(item) {
      list?.tabs.forEach((t, n) => {
        const items = loaded.get(n);
        if (!items || items.some((i) => i.meta_id === item.meta_id) || (t.id !== "all" && t.id !== item.kind)) return;
        loaded.set(n, [item, ...items]);
      });
      refresh();
    },
    /** ¿Se sabe cómo vas con cada título? Entonces el filtro ofrece «Estado» (y no «Ocultar lo que ya vi»). */
    get hasStates() { return !!statesSource(); },
    async setState(value) {
      settings.state = value;
      keepFilters();
      if (value) await needStates();
      index = 0;
      refresh();
      onChange?.();
    },
    async setHideWatched(on) {
      settings.hideWatched = on;
      keepFilters();
      if (on && !seen) seen = new Set(await watched?.().catch(() => []) ?? []);
      index = 0;
      refresh();
      onChange?.();
    },
  };

  const hints = (g) => (reordering ? [
    { glyph: g.select, label: grabbed ? "Soltar" : "Tomar" },
    { glyph: g.back, label: "Listo", end: true },
  ] : editing ? [
    { glyph: g.select, label: chosen.has(shown[index]?.meta_id) ? "Quitar la marca" : "Elegir" },
    chosen.size > 0 && { glyph: g.options, label: `Con las elegidas (${chosen.size})` },
    { glyph: g.alt, label: "Listo" },
    { glyph: g.back, label: "Atrás", end: true },
  ].filter(Boolean) : [
    shown.length ? { glyph: g.select, label: "Ver" } : statusAction && { glyph: g.select, label: "Primer paso", offscreen: true }, // el botón ya lo dice
    list?.editable && !current()?.noEdit && { glyph: g.alt, label: "Editar" },
    bioMore() && { glyph: g.alt, label: bioOpen() ? "Ver menos" : "Leer la biografía" },
    // Cuántos hay puestos, también en el pie (las fichas de arriba dicen cuáles).
    // BI3 (3 dic 2026): donde hay «Estado», el pie lo nombra: es su camino con el mando (☰ › Estado).
    { glyph: g.menu, label: current()?.menuLabel || `${ranked() ? "Filtrar" : statesSource() ? "Estado, ordenar y filtrar" : "Ordenar y filtrar"}${activeFilters().length ? ` · ${activeFilters().length}` : ""}` },
    list?.tabs.length > 1 && { glyph: g.section, label: "Cambiar" },
    { glyph: g.back, label: zone === "grid" && index >= columns() ? "Subir" : "Atrás", end: true },
  ]).filter(Boolean);

  return { el, open, close, handle, hints, sorter: api, setPerson, setHeading, get isOpen() { return !el.hidden && !el.classList.contains("screen--leaving"); } };
}

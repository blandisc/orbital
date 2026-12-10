/** Guardado y tus listas en la TV (el gestor tipo Trakt del iPhone, olas 1 y 2; docs/producto/live-activity-2026-11-08/):
 *  - G2-A: «Guardado» (☰) abre lo tuyo por estado en pestañas con su cifra: Mi lista · Viendo · Vistas · Las dejé (GD2, 13 nov:
 *    la pestaña se llama «Mi lista», como en el iPhone; en la ficha el estado sigue diciendo «En Mi lista»). Las
 *    series a medias que no ves hace seis meses van al final de Viendo, cada una con «¿La dejaste?» arriba, y ☰ de Viendo
 *    pregunta «¿Las dejaste?» (R2-9: como el iPhone; antes era una pestaña junto a «Las dejé», dos nombres para lo mismo).
 *    Y sobre un póster: «Mover a…».
 *  - G3-A: «Editar» elige varios; Y («Con las elegidas…») trae lo que se puede hacer ahí, con un solo «Deshacer».
 *  - G4-A: ☰ de una lista tuya: cambiar nombre, quién la ve, ordenar a mano, duplicar, compartir enlace y borrar; «Nueva
 *    lista» en ☰ de Guardado. Todo eso necesita internet (como el iPhone).
 *  Las palabras son las del iPhone (`SavedSelectionBar`, `SavedMoveMenu`, `SavedListMenu`). */
import { curatedItem } from "../core/curation.js";
import { CLOUD_ROW, cloudRow } from "../core/menus-cloud.js";
import { failure, openSettings, retry } from "../core/notices.js";
import { storage } from "../core/storage.js";
import { watchStates } from "../components/list-screen.js";

/** BI-TV (Fernando, 3 dic 2026: la Biblioteca del iPhone en la TV, BI1-A/BI2-A): el ícono «Biblioteca» de Películas y series
 *  abre Descargas y lo Guardado en una sola pantalla. Sin «Mi media» (Fernando, 31 oct: en la TV no hay OneDrive). La TV no
 *  anida pestañas: «Descargas» va primero y luego las de Guardado (Mi lista · Viendo · Vistas · Listas). Abre donde la
 *  dejaste; la primera vez, Guardado (Mi lista), como el iPhone. */
export const LIBRARY = "Biblioteca";
export const DOWNLOADS_TAB = ["downloads", "Descargas"];
const TAB_KEY = "orbital.library.tab";
export const lastLibraryTab = () => storage.get(TAB_KEY, null) || "in_list";
export const rememberLibraryTab = (tabId) => { if (tabId) storage.set(TAB_KEY, tabId === "dropped" ? "watched" : tabId === "stale" ? "watching" : tabId); };

/** BI4 (Fernando, 3 dic 2026, «como el iPhone»): Descargas en dos renglones, cada uno con su rótulo. Arriba «Para ver sin
 *  internet» (lo que bajaste a esta TV) y abajo «Lo que pediste» (la nube), como `DownloadsView` del iPhone (Fernando, 4 nov). */
export const DOWNLOADS_SECTIONS = [["device", "Para ver sin internet", "tv"], ["cloud", CLOUD_ROW, "cloud"]];

/** La pestaña Descargas: lo que bajaste a esta TV y lo que pediste a la nube (lo que baja antes que lo listo, `cloudRow`),
 *  cada uno con su renglón (`section`). Lo que aún baja en la nube abre su hoja («Tus pedidos»); lo listo, su ficha. */
export function libraryDownloads(requests = [], downloads = [], { now = Date.now() } = {}) {
  const cloud = (cloudRow(requests, { now })[0]?.items || []).map((item) => ({ ...(item.request.state === "ready" ? item
    : { ...item, command: { type: "rd-request-menu", hash: item.request.hash } }), section: "cloud" }));
  return [...downloads.map((item) => ({ ...item, section: "device" })), ...cloud];
}

/** «Estado» (Por ver · Viendo · Vistas) desde el tablero de Guardado, como `SavedModel.state(of:)`: vista si Trakt la da por
 *  vista (Vistas, o una película de Mi lista que ya viste), a medias si va en Viendo o la empezaste en esta TV. */
export function boardStates(board, { watchedIds = [], started = [] } = {}) {
  const ids = (piles) => piles.flatMap((p) => (board?.[p] || []).map((i) => i.meta_id || i.id));
  return watchStates({ watched: [...ids(["watched"]), ...watchedIds.filter((id) => !ids(["watching", "stale"]).includes(id))],
    watching: [...ids(["watching", "stale"]), ...started] });
}
export const DOWNLOADS_EMPTY = { title: `Aquí sale ${CLOUD_ROW.toLowerCase()} y lo que bajes`,
  text: "En una ficha, «Pedir a la nube» cuando todavía no está en la nube." };

/** BT-B: la pantalla de renglones de la Biblioteca (su única «pestaña»). */
export const LIBRARY_HOME = "home";
/** Cuántos pósters lleva cada renglón antes de «Ver todas». */
export const LIBRARY_ROW = 6;
const ROW_ICONS = { in_list: "bookmark", watching: "watching", watched: "checkCircle", lists: "list" };

/** BT-B (como el iPhone, BI-A): los renglones de la Biblioteca a partir de sus listas. Descargas conserva sus dos renglones
 *  («Para ver sin internet» y lo que pediste); cada lista lleva sus primeros pósters y, si hay más, «Ver todas», que la abre
 *  completa. Un renglón vacío no sale. `tabs`: [{ id, label, count?, sections?, load }]. */
export async function libraryRows(tabs, { row = LIBRARY_ROW } = {}) {
  const sections = [];
  const items = [];
  for (const t of tabs) {
    const all = await t.load();
    if (t.sections) {
      for (const sec of t.sections) {
        const mine = all.filter((i) => i.section === sec[0]);
        if (mine.length) { sections.push(sec); items.push(...mine); }
      }
      continue;
    }
    const count = t.count ?? all.length;
    if (!all.length) continue;
    sections.push([t.id, `${t.label} · ${count}`, ROW_ICONS[t.id] || "list"]);
    items.push(...all.slice(0, row).map((i) => ({ ...i, section: t.id })));
    if (all.length > row) items.push({ meta_id: `all:${t.id}`, kind: "list", title: "Ver todas", subtitle: many(count, "1 título", "títulos"),
      section: t.id, command: { type: "saved", tab: t.id } });
  }
  return { sections, items };
}

/** Los montones de Guardado, con su nombre. */
export const PILES = [["in_list", "Mi lista"], ["watching", "Viendo"], ["watched", "Vistas"], ["dropped", "Las dejé"]];

/** SG1 (Fernando, 13 nov 2026, como el iPhone): Guardado en cuatro partes, Mi lista · Viendo · Vistas · Listas. «Las dejé» va
 *  dentro de Vistas (se elige en ☰ › Mostrar, VS2), el Historial es el reloj del renglón de Vistas y Listas es un mosaico con
 *  Favoritos y tus listas, con ＋ para una nueva. En la TV, desde BT-B (10 dic 2026), son renglones de la Biblioteca. */
export const SAVED_TABS = [["in_list", "Mi lista"], ["watching", "Viendo"], ["watched", "Vistas"], ["lists", "Listas"]];

/** Los mosaicos de la pestaña Listas: Favoritos, tus listas y, si no tienes ninguna, «Nueva lista» (con listas, ＋ del renglón). */
export function listTiles(lists, { online = true, favorites = null } = {}) {
  // BL-8 (25 nov 2026): Favoritos dice su cuenta, como las demás («7 títulos»; antes «Trakt»). Sin la cifra (un Orbital
  // anterior o sin poder leerla), dónde vive.
  const tiles = [{ meta_id: "trakt-favorites", kind: "list", title: "Favoritos", subtitle: favorites != null ? many(favorites, "1 título", "títulos") : "Trakt",
    command: { type: "list-open", where: "trakt-favorites", name: "Favoritos" } }];
  for (const l of lists) {
    tiles.push({ meta_id: `list:${l.id}`, kind: "list", title: l.name,
      subtitle: l.count != null ? many(l.count, "1 título", "títulos") : privacyHint(l.privacy), // quién la ve, en su ☰
      command: { type: "list-open", where: `list:${l.id}`, name: l.name } });
  }
  if (!lists.length) tiles.push({ meta_id: "list-new", kind: "list", title: "Nueva lista", subtitle: online ? "Nace «Solo tú»" : "Necesita internet",
    command: { type: "list-new" } });
  return tiles;
}
/** «Quién la ve» (`Trakt.privacies`): Solo tú · Con el enlace · Todos en Trakt; «Solo amigos» solo si ya lo era. */
export const PRIVACY = [["private", "Solo tú", "Nadie más la ve"], ["link", "Con el enlace", "Quien tenga el enlace"],
  ["public", "Todos en Trakt", "Sale en tu perfil"], ["friends", "Solo amigos", "Tus amigos de Trakt"]];
export const privacyName = (p) => PRIVACY.find(([id]) => id === p)?.[1] || "Solo tú";

/** Quién la ve, junto a su cifra: una pública dice «Pública en Trakt» (BL-9); «Todos en Trakt» es la opción de la hoja. */
export const privacyHint = (p) => (p === "public" ? "Pública en Trakt" : privacyName(p));
/** «Pública en Trakt» → «pública en Trakt» (después de « · »): solo la primera letra. */
const lower = (text) => text.charAt(0).toLowerCase() + text.slice(1);
const ref = (item) => ({ kind: item.kind === "series" ? "series" : "movie", id: item.meta_id });
const many = (n, one, more) => (n === 1 ? one : `${n} ${more}`);

/** Dónde eliges: Mi lista («watchlist»), una lista tuya («list:123») o un montón de Guardado. */
export function placeOf(editable, tabId) {
  if (editable?.where !== "saved") return editable?.where || null;
  return tabId === "in_list" ? "watchlist" : tabId === "stale" ? "watching" : tabId;
}

/** Lo que ofrece «Con las elegidas…» en cada lugar (G3-A, la tabla de la propuesta y `SavedModel.batchActions`). */
export function batchActions(place) {
  if (place === "watchlist") return ["watched", "drop", "move", "remove"];
  if (/^list:\d+$/.test(place || "")) return ["watched", "drop", "move", "to_watchlist", "remove"];
  return { watching: ["to_watchlist", "drop", "move"], watched: ["to_watchlist", "move"], dropped: ["resume", "to_watchlist"] }[place] || [];
}

/** La hoja de «Con las elegidas…»: `name` es el nombre de donde estás («Mi lista», «Para ver con Ana»). */
export function batchMenu(place, items, name) {
  const n = items.length;
  const movies = items.filter((i) => i.kind !== "series").length;
  const words = {
    watched: { icon: "checkCircle", label: "Vistas", hint: movies ? "Solo las películas: se marcan vistas hoy. Las series, por capítulo en su ficha" : "Solo películas: las series se marcan por capítulo en su ficha" },
    drop: { icon: "hide", label: "Las dejé", hint: place === "watchlist" || place?.startsWith("list:") ? "Salen de Mi lista; las series dejan de avisarte" : "Las series dejan de avisarte" },
    move: { icon: "swap", label: "Mover a…", hint: "Mi lista u otra de tus listas" },
    to_watchlist: { icon: "bookmark", label: "A Mi lista" },
    resume: { icon: "watching", label: "Viendo", hint: "Regresan a Seguir viendo" },
    remove: { icon: "minus", label: "Quitar", hint: `De ${name}`, danger: true },
  };
  return { title: `${many(n, "1 título", "títulos")} · ¿qué hago?`, subtitle: name,
    options: batchActions(place).filter((a) => a !== "watched" || movies).map((a) => ({ ...words[a], command: { type: "batch", action: a, place, name } })) };
}

/** «Mover a…» de varios o de uno: Mi lista, tus otras listas y «Lista nueva…» (nace «Solo tú»). */
export function moveTargets(place, lists, base) {
  const options = [];
  if (place !== "watchlist") options.push({ icon: "bookmark", label: "Mi lista", command: { ...base, to: "watchlist", toName: "Mi lista" } });
  for (const l of lists) {
    if (`list:${l.id}` !== place) options.push({ icon: "list", label: l.name, command: { ...base, to: `list:${l.id}`, toName: l.name } });
  }
  options.push({ icon: "plus", label: "Lista nueva…", hint: "Nace «Solo tú» y entran ahí en el mismo paso", command: { ...base, type: "list-new", then: base } });
  return options;
}

/** «Mover a…» de un póster del tablero (`SavedModel.moves`): a dónde puede ir desde su montón. */
export function moves(kind, pile) {
  const series = kind === "series";
  const out = [];
  if (pile !== "in_list") out.push("in_list");
  if (series && pile === "dropped") out.push("watching");
  if (!series && pile !== "watched") out.push("watched");
  if (pile !== "dropped" && (series || pile === "in_list")) out.push("dropped");
  return out;
}

export function moveMenu(item) {
  const pile = item.pile === "stale" ? "watching" : item.pile;
  const label = { in_list: "Mi lista", watching: "Viendo", watched: "Vistas", dropped: "Las dejé" };
  const icon = { in_list: "bookmark", watching: "watching", watched: "checkCircle", dropped: "hide" };
  return { title: "Mover a…", subtitle: item.title,
    options: moves(item.kind, pile).map((to) => ({ icon: icon[to], label: label[to], command: { type: "saved-move", to, from: pile, item: { kind: item.kind, meta_id: item.meta_id, title: item.title } } })) };
}

/** Lo de una lista tuya en ☰ («···» del iPhone, G4-A). Sin internet, apagado y dice por qué. */
export function listManageOptions(editable, { online = true } = {}) {
  if (!/^list:\d+$/.test(editable?.where || "")) return [];
  const base = { where: editable.where, name: editable.name };
  const off = online ? {} : { info: true, hint: "Necesita internet" };
  return [
    { heading: true, label: "Esta lista" },
    { icon: "text", label: "Cambiar nombre", ...off, command: { type: "list-rename", ...base } },
    { icon: "account", label: "Quién la ve", ...off, command: { type: "list-privacy-menu", ...base } },
    { icon: "swap", label: "Ordenar a mano", hint: "A toma un póster, las flechas lo mueven", ...off, command: { type: "list-reorder", on: true } },
    { icon: "stack", label: "Duplicar", hint: "«Copia de…», Solo tú, con los mismos títulos", ...off, command: { type: "list-duplicate", ...base } },
    { icon: "phoneSend", label: "Compartir enlace", ...off, command: { type: "list-share", ...base } },
    { icon: "trash", label: "Borrar lista", danger: true, ...off, command: { type: "list-delete-confirm", ...base } },
  ];
}

export function savedCommands({ api, nested, openMenu, renderHints, sound, ui, undoable, openListForm, openCollectionList, traktLinked = () => false, savedInNewList = () => {}, downloads = () => [], started = () => [] }) {
  let board = null; // lo último que trajo el tablero
  let lists = []; // tus listas de Trakt: { id, name, privacy, count }

  /** No se pudo: qué pasó con palabras de Orbital y «Reintentar» (`again`: lo mismo otra vez, OT-3). */
  const failed = (err, title, again) => {
    sound.play("error");
    ui.toast.show(title, failure(retry(again), { err }));
  };
  const screen = () => ui.listScreen.sorter;
  const onBoard = () => ui.listScreen.isOpen && screen().id === "saved";

  /** Cómo vas con cada título (para «Estado»): el tablero (lo pide si aún no está), lo que ya viste y lo empezado aquí. */
  function stateLoader() {
    let found = null;
    return async () => {
      found ??= boardStates(board || await api.board().catch(() => null),
        { watchedIds: (await api.forYouWatched?.().catch(() => null))?.ids || [], started: started() });
      return found;
    };
  }

  async function loadLists() {
    lists = (await api.myLists().catch(() => ({ lists }))).lists || lists;
    return lists;
  }

  let full = false; // BT-B: una lista de la Biblioteca abierta completa («Ver todas»); B regresa a los renglones

  /** BT-B (Fernando, 10 dic 2026, como el iPhone, BI-A): la Biblioteca es una sola pantalla en renglones (Descargas, Mi lista,
   *  Viendo, Vistas, Tus listas), cada uno con su cifra; «Ver todas» (o `tab`) abre esa lista completa, con su ☰. */
  async function openSaved({ tab = null } = {}) {
    if (tab === LIBRARY_HOME) tab = null;
    const requests = api.debridRequests ? api.debridRequests().then((r) => r.requests || []).catch(() => []) : Promise.resolve([]);
    const downloadsTab = { id: DOWNLOADS_TAB[0], label: DOWNLOADS_TAB[1], noEdit: true, empty: DOWNLOADS_EMPTY, menuLabel: "Tus pedidos", sections: DOWNLOADS_SECTIONS,
      load: () => requests.then((reqs) => libraryDownloads(reqs, downloads())) };
    // Trakt puede tardar unos segundos: la pantalla se abre ya, con su esqueleto, y se llena al llegar (Fernando, 16 nov:
    // «Guardado no funciona», apretarlo no hacía nada mientras esperaba).
    const waiting = !ui.listScreen.isOpen && traktLinked();
    if (waiting) {
      sound.play("open");
      ui.listScreen.open({ id: "saved", title: LIBRARY, source: "trakt", media: {},
        tabs: [{ id: tab || LIBRARY_HOME, label: LIBRARY, noEdit: true, load: () => new Promise(() => {}) }] });
      renderHints();
    }
    let found;
    try {
      found = await api.board();
    } catch (err) {
      if (waiting && onBoard()) ui.listScreen.close();
      return failed(err, "No pude traer lo tuyo de Trakt", () => openSaved({ tab }));
    }
    if (waiting && !onBoard()) return; // la cerraste mientras cargaba
    if (!found.trakt) {
      // Sin Trakt, Descargas igual se ve si hay algo; Guardado dice dónde se conecta.
      const mine = await downloadsTab.load();
      if (mine.length) {
        if (!ui.listScreen.isOpen) sound.play("open");
        full = false;
        ui.listScreen.open({ id: "saved", title: LIBRARY, media: {}, tabs: [{ ...downloadsTab, load: () => Promise.resolve(mine) }] });
        renderHints();
        return ui.toast.show("Guardado vive en Trakt", { tone: "info", detail: "Conéctalo en Ajustes › Cuentas para ver aquí Mi lista, lo que ves y tus listas", // corto: con letra muy grande cabe (QA 7 dic 2026)
          fix: openSettings(() => { ui.settings.open("accounts"); renderHints(); }) });
      }
      if (waiting) ui.listScreen.close();
      sound.play("error");
      return ui.toast.show("Lo que guardas vive en Trakt", { tone: "warn", detail: "Conéctalo en Ajustes › Cuentas y aquí ves Mi lista, lo que estás viendo, lo que viste y tus listas",
        fix: openSettings(() => { ui.settings.open("accounts"); renderHints(); }) });
    }
    board = found;
    lists = found.lists || [];
    const items = (ids) => ids.flatMap((id) => found[id] || []).map((i) => ({ ...curatedItem(i), pile: i.pile }));
    const online = navigator.onLine !== false;
    const states = stateLoader();
    const tabs = [downloadsTab, ...SAVED_TABS.map(([id, label]) => {
      if (id === "lists") {
        const tiles = listTiles(lists, { online, favorites: found.favorites ?? null });
        return { id, label, count: lists.length + 1, noEdit: true, load: () => Promise.resolve(tiles),
          tools: lists.length ? [{ label: "Nueva lista", icon: "plus", command: { type: "list-new" } }] : [] };
      }
      const shown = items(id === "watching" ? ["watching", "stale"] : id === "watched" ? ["watched", "dropped"] : [id]);
      const count = shown.filter((i) => id !== "watched" || i.pile !== "dropped").length;
      return { id, label, count, load: () => Promise.resolve(shown),
        ...(id === "in_list" ? { states } : {}), // BI3: «Estado» en Mi lista, como el iPhone (los montones ya son un estado)
        ...(id === "watched" ? { piles: [["watched", "Vistas"], ["dropped", "Las dejé"]],
          tools: [{ label: "Historial", icon: "clock", command: { type: "history", page: 1 } }] } : {}) };
    })];
    if (!ui.listScreen.isOpen) sound.play("open");
    const pile = tab === "dropped" ? "dropped" : null; // «Las dejé» es Vistas con su montón
    const one = tab && tabs.find((t) => t.id === (pile ? "watched" : tab === "stale" ? "watching" : tab));
    if (one) {
      full = true;
      ui.listScreen.open({ id: "saved", title: one.label, source: "trakt", media: {}, pile,
        editable: { where: "saved", name: "Guardado", add: false }, tabs: [one] });
    } else {
      full = false;
      const rows = await libraryRows(tabs);
      if (!onBoard() && waiting) return;
      ui.listScreen.open({ id: "saved", title: LIBRARY, source: "trakt", media: {},
        tabs: [{ id: LIBRARY_HOME, label: LIBRARY, noEdit: true, menuLabel: "Opciones", sections: rows.sections, load: () => Promise.resolve(rows.items) }] });
    }
    renderHints();
    const changes = found.changes || [];
    if (changes.length === 1) ui.toast.show(`${changes[0].title} pasó a ${changes[0].to === "watched" ? "Vistas" : "Viendo"}`, { tone: "info" });
    else if (changes.length > 1) ui.toast.show(`${changes[0].title} y ${changes.length - 1} más cambiaron de estado`, { tone: "info", detail: "Lo viste en otro aparato o salió algo nuevo" });
  }

  /** B en una lista completa de la Biblioteca: de vuelta a los renglones. */
  function backFromLibrary(list) {
    if (list?.id !== "saved" || !full) return false;
    full = false;
    setTimeout(() => { if (!ui.listScreen.isOpen) openSaved(); }, 0);
    return true;
  }

  /** Después de un cambio: Guardado se vuelve a pedir; una lista abierta suelta lo que salió. */
  async function after(gone = []) {
    ui.title.statusChanged?.(gone[0]?.meta_id);
    if (onBoard()) return openSaved({ tab: screen().tabId });
    for (const item of gone) screen().without?.(item.meta_id);
    return renderHints();
  }

  /** Lo que hace cada botón de «Con las elegidas…»; devuelve su «Deshacer». */
  async function act(action, place, items, extra = {}) {
    const refs = items.map(ref);
    const series = refs.filter((r) => r.kind === "series");
    const listed = place === "watchlist" || /^list:\d+$/.test(place);
    if (action === "remove") {
      await api.setMany(place, refs, false);
      return { message: items.length === 1 ? "Quitada" : `${items.length} títulos quitados`, undo: () => api.setMany(place, refs, true), gone: items };
    }
    if (action === "to_watchlist") {
      if (place === "dropped") for (const r of series) await api.setDropped(r.kind, r.id, false, false);
      await api.setMany("watchlist", refs, true);
      return { message: items.length === 1 ? "Guardada en Mi lista" : `${items.length} guardadas en Mi lista`, undo: () => api.setMany("watchlist", refs, false), gone: place === "dropped" ? items : [] };
    }
    if (action === "drop") {
      await api.dropMany(refs);
      return { message: items.length === 1 ? "La dejaste" : `Dejaste ${items.length}`, gone: items,
        undo: async () => {
          for (const r of series) await api.setDropped(r.kind, r.id, false, false);
          if (place === "watchlist") await api.setMany("watchlist", refs, true);
        } };
    }
    if (action === "resume") {
      for (const r of series) await api.setDropped(r.kind, r.id, false, false);
      return { message: series.length === 1 ? "Otra vez en Seguir viendo" : `${series.length} otra vez en Seguir viendo`, gone: items,
        undo: () => api.dropMany(series) };
    }
    if (action === "watched") {
      const movies = refs.filter((r) => r.kind === "movie");
      await api.watchedMany(movies);
      if (place === "watchlist") await api.setMany("watchlist", movies, false);
      return { message: movies.length === 1 ? "Pasó a Vistas" : `${movies.length} pasaron a Vistas`, gone: items.filter((i) => i.kind !== "series"),
        undo: async () => {
          await api.watchedMany(movies, true);
          if (place === "watchlist") await api.setMany("watchlist", movies, true);
        } };
    }
    if (action === "move") {
      await api.setMany(extra.to, refs, true);
      if (listed) await api.setMany(place, refs, false);
      return { message: `${many(items.length, "1 título", "títulos")} en «${extra.toName}»`, gone: listed ? items : [],
        undo: async () => {
          await api.setMany(extra.to, refs, false);
          if (listed) await api.setMany(place, refs, true);
        } };
    }
    throw new Error("¿Qué hago?");
  }

  async function runBatch(action, place, items, extra = {}) {
    ui.sheet.close();
    if (!items.length) return renderHints();
    try {
      const done = await act(action, place, items, extra);
      if (onBoard() || screen().editing) screen().setEditing(false);
      sound.play("select");
      undoable(done.message, items.length === 1 ? items[0].title : "", async () => { await done.undo(); await after(); });
      return after(done.gone);
    } catch (err) {
      return failed(err, "No pude cambiarlo en Trakt", () => runBatch(action, place, items, extra));
    }
  }

  const commands = {
    "saved": async (command) => {
      ui.sheet.close();
      return openSaved({ tab: command.tab || null });
    },
    // G3-A: Y con elegidas (o «Con las elegidas…»).
    "batch-open": async () => {
      const s = screen();
      const place = placeOf(s.editable, s.tabId);
      if (!s.chosen.length) return;
      const pile = { in_list: "Mi lista", watching: "Viendo", stale: "Viendo", watched: "Vistas", dropped: "Las dejé" }[s.tabId];
      return openMenu(batchMenu(place, s.chosen, s.editable?.where === "saved" ? pile : s.editable?.name));
    },
    "batch": async (command, context) => {
      const items = screen().chosen;
      if (command.action === "move") {
        await loadLists();
        return openMenu({ title: `Mover ${many(items.length, "1 título", "títulos")} a…`, options: moveTargets(command.place, lists, { type: "batch-to", place: command.place }) }, nested(context));
      }
      return runBatch(command.action, command.place, items);
    },
    "batch-to": async (command) => runBatch("move", command.place, command.items || screen().chosen, { to: command.to, toName: command.toName }),
    // «Mover a…» de un póster del tablero.
    "saved-move-menu": async (command, context) => openMenu(moveMenu(command.item), nested(context)),
    "saved-move": async (command) => {
      ui.sheet.close();
      const { item, to, from } = command;
      const r = ref(item);
      try {
        let undo;
        if (to === "in_list") {
          if (from === "dropped" && r.kind === "series") await api.setDropped(r.kind, r.id, false, false);
          await api.saveTo(r.kind, r.id, "watchlist", true);
          undo = () => api.saveTo(r.kind, r.id, "watchlist", false);
        } else if (to === "watching") {
          await api.setDropped(r.kind, r.id, false, false);
          undo = () => api.setDropped(r.kind, r.id, true);
        } else if (to === "watched") {
          await api.watchedMany([r]);
          if (from === "in_list") await api.saveTo(r.kind, r.id, "watchlist", false);
          undo = async () => { await api.watchedMany([r], true); if (from === "in_list") await api.saveTo(r.kind, r.id, "watchlist", true); };
        } else {
          await api.setDropped(r.kind, r.id, true);
          undo = async () => { await api.setDropped(r.kind, r.id, false, false); if (from === "in_list") await api.saveTo(r.kind, r.id, "watchlist", true); };
        }
        sound.play("select");
        const where = { in_list: "Mi lista", watching: "Viendo", watched: "Vistas", dropped: "Las dejé" }[to];
        undoable(`${item.title} pasó a ${where}`, "", async () => { await undo(); await after(); });
        return after([item]);
      } catch (err) {
        return failed(err, "No pude cambiarlo en Trakt", () => commands["saved-move"](command));
      }
    },
    // «¿Las dejaste?» › «Sí, las dejé»: todas las de esa pestaña.
    "saved-stale-drop": async () => runBatch("drop", "watching", screen().items.filter((i) => i.pile === "stale")),
    // G4-A: tus listas (necesita internet).
    "list-open": async (command) => {
      ui.sheet.close();
      return openCollectionList({ id: command.where, title: command.name });
    },
    "list-new": async (command) => openListForm({ title: "Nueva lista", lead: "Nace «Solo tú». Puedes cambiar quién la ve en su ☰.", submitLabel: "Crear",
      submit: (v) => api.manageList("create", { name: v.name }),
      done: async (made) => {
        sound.play("success");
        ui.toast.show(`Hice «${made.name}»`, { tone: "success" });
        await loadLists();
        if (command.save) return savedInNewList(made); // desde «Guardar en…» (TB-37): el título entra en ella
        if (command.then) return runBatch("move", command.then.place, screen().chosen, { to: made.id, toName: made.name });
        return after();
      } }),
    "list-rename": async (command) => openListForm({ title: "Cambiar nombre", submitLabel: "Guardar", value: command.name,
      submit: (v) => api.manageList("rename", { where: command.where, name: v.name }),
      done: (_, values) => {
        const name = values.name.trim();
        sound.play("success");
        ui.toast.show(`Ahora se llama «${name}»`, { tone: "success" });
        return openCollectionList({ id: command.where, title: name });
      } }),
    "list-privacy-menu": async (command, context) => {
      await loadLists();
      const now = lists.find((l) => `list:${l.id}` === command.where)?.privacy || "private";
      const options = PRIVACY.filter(([id]) => id !== "friends" || now === "friends").map(([id, label, hint]) => ({ icon: "account", label, hint,
        value: id === now ? "✓" : undefined, ok: id === now, command: { type: "list-privacy", where: command.where, name: command.name, privacy: id } }));
      return openMenu({ title: "Quién la ve", subtitle: command.name, options }, nested(context));
    },
    "list-privacy": async (command) => {
      ui.sheet.close();
      try {
        await api.manageList("privacy", { where: command.where, privacy: command.privacy });
        lists = lists.map((l) => (`list:${l.id}` === command.where ? { ...l, privacy: command.privacy } : l));
        sound.play("select");
        ui.toast.show(`«${command.name}» · ${privacyHint(command.privacy)}`, { tone: "success" });
        if (command.share) return openMenu(shareMenu(command.where, command.name));
      } catch (err) { failed(err, "No pude cambiar quién la ve", () => commands["list-privacy"](command)); }
      return renderHints();
    },
    "list-reorder": async (command) => {
      ui.sheet.close();
      screen().setReordering(!!command.on);
      return renderHints();
    },
    "list-duplicate": async (command) => {
      ui.sheet.close();
      try {
        const made = await api.manageList("duplicate", { where: command.where, name: `Copia de ${command.name}` });
        sound.play("success");
        ui.toast.show(`Hice «${made.name}»`, { tone: "success", detail: "Solo tú, con los mismos títulos" });
      } catch (err) { failed(err, "No pude duplicarla", () => commands["list-duplicate"](command)); }
      return renderHints();
    },
    "list-share": async (command, context) => {
      await loadLists();
      const id = command.where.slice(5);
      const privacy = lists.find((l) => l.id === id)?.privacy || "private";
      if (privacy === "private") {
        return openMenu({ title: "¿La abro con el enlace?", subtitle: `«${command.name}» es «Solo tú»: con el enlace, quien lo tenga la ve`, options: [
          { icon: "check", label: "Sí, con el enlace", command: { type: "list-privacy", where: command.where, name: command.name, privacy: "link", share: true } },
          { icon: "close", label: "Dejarla solo para ti", command: { type: "close" } }] }, nested(context));
      }
      return openMenu(shareMenu(command.where, command.name), nested(context));
    },
    "list-delete-confirm": async (command, context) => openMenu({ title: `¿Borrar «${command.name}»?`,
      subtitle: "No se puede deshacer. Los títulos siguen en Mi lista y en tus otras listas", options: [
        { icon: "trash", label: "Borrar lista", danger: true, command: { type: "list-delete", where: command.where, name: command.name } },
        { icon: "close", label: "Conservar la lista", command: { type: "back" } }] }, nested(context)),
    "list-delete": async (command) => {
      ui.sheet.close();
      try {
        await api.manageList("delete", { where: command.where });
        sound.play("select");
        ui.toast.show(`Borré «${command.name}»`, { tone: "success" });
        ui.listScreen.close();
        lists = lists.filter((l) => `list:${l.id}` !== command.where);
      } catch (err) { failed(err, "No pude borrarla", () => commands["list-delete"](command)); }
      return renderHints();
    },
    /** Para ☰ de Guardado: tus listas y «Nueva lista». */
    get lists() { return lists; },
    get board() { return board; },
    /** «Estado» de una lista tuya abierta (Favoritos o una de «Listas»). */
    states: () => stateLoader(),
    /** BT-B: B en «Ver todas» regresa a los renglones de la Biblioteca. */
    backFromLibrary,
  };
  return commands;
}

/** «Compartir enlace» en la TV: el enlace de trakt.tv (por su id: no cambia al renombrarla), para abrirlo en el celular. */
export function shareMenu(where, name) {
  return { title: "Compartir enlace", subtitle: name, options: [
    { info: true, icon: "phoneSend", label: `trakt.tv/lists/${where.slice(5)}`, hint: "Ábrelo en tu celular o en la compu para mandarlo" },
    { icon: "close", label: "Cerrar", command: { type: "close" } }] };
}

/** ☰ de Guardado (G2-A y G4-A): «¿Las dejaste?», tus listas (cada una se abre) y «Nueva lista». */
export function savedMenuOptions(tabId, lists, { online = true, stale = 0, piles = [], pile = null } = {}) {
  const out = [];
  if (piles.length) {
    out.push({ heading: true, label: "Mostrar" }, ...piles.map(([id, label]) => ({ icon: id === "dropped" ? "hide" : "checkCircle", label,
      value: id === pile ? "✓" : "", command: { type: "list-pile", value: id } })));
  }
  if ((tabId === "watching" || tabId === "stale") && stale > 0) {
    out.push({ heading: true, label: "¿Las dejaste?" },
      { icon: "hide", label: "Sí, las dejé", hint: "No las ves hace seis meses: salen de Viendo y dejan de avisarte", command: { type: "saved-stale-drop" } });
  }
  if (tabId === "watched" || tabId === "dropped") {
    out.push({ heading: true, label: "Vistas" },
      { icon: "clock", label: "Historial", hint: "El reloj del renglón · cada vez que viste algo, con las repetidas marcadas", command: { type: "history", page: 1 } });
  }
  if (tabId === "lists") {
    return [...out, { heading: true, label: "Listas" },
      { icon: "plus", label: "Nueva lista", hint: online ? "El ＋ del renglón · nace «Solo tú»" : "Necesita internet", ...(online ? {} : { info: true }), command: { type: "list-new" } }];
  }
  out.push({ heading: true, label: "Tus listas" },
    // BL-9: «7 títulos · pública en Trakt» (con «todos en Trakt» se leía «todos están en Trakt»).
    ...lists.map((l) => ({ icon: "list", label: l.name, hint: [l.count != null && many(l.count, "1 título", "títulos"), lower(privacyHint(l.privacy))].filter(Boolean).join(" · "),
      command: { type: "list-open", where: `list:${l.id}`, name: l.name } })),
    { icon: "plus", label: "Nueva lista", ...(online ? {} : { info: true, hint: "Necesita internet" }), command: { type: "list-new" } });
  return out;
}

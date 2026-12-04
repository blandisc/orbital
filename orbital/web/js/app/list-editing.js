import { failure, retry } from "../core/notices.js";

/** «Guardar en…» y editar tus listas (Mi lista y tus listas de Trakt), fuera de main.js (revisión 2, 17e, 11 nov 2026).
 *  Como el iPhone: «Guardar en…» marca en qué listas va un título, varias a la vez; quitar y agregar cambia al instante, con
 *  «Deshacer» en el aviso, y si Trakt no acepta, regresa y lo dice. `ctx` trae lo de la app que esto necesita. */
export function createListEditing({ api, ui, sound, openMenu, renderHints, offerToastAction, UNDO_MS, mediaItems, unkeyOf, buildCuration, curatedItem, titleRef }) {
  // --- «Guardar en…» (como el iPhone): en qué listas va un título, varias a la vez ---------------------------------------
  let saving = null; // { kind, id, title, library, trakt: null (buscando) | { trakt, watchlist, favorite, lists }, error }

  function saveMenu(s) {
    const row = (label, hint, on, where) => ({ icon: on ? "check" : "plus", label, hint, value: on ? "✓" : "", ok: on,
      command: { type: "save-toggle", where } });
    // Como el iPhone: «Mi lista» es tu watchlist de Trakt y va primero; luego tus favoritos y tus listas de Trakt.
    const options = [];
    // C5: qué pasó y «Reintentar», que las vuelve a pedir (A sobre la opción, o tocarla).
    if (s.error) options.push({ icon: "refresh", label: "Reintentar", hint: s.error, command: { type: "save-toggle", where: "retry" } });
    else if (!s.trakt) options.push({ icon: "refresh", label: "Buscando tus listas de Trakt…", command: { type: "stay" } });
    else if (s.trakt.trakt) {
      // Tus favoritos de Trakt (el corazón del iPhone); Trakt guarda hasta 100.
      options.push(row("Mi lista", "Trakt", s.trakt.watchlist, "watchlist"), row("Favoritos", "Trakt", !!s.trakt.favorite, "favorites"),
        { heading: true, label: "Tus listas de Trakt" });
      // TB-37 (sin callejones): sin listas, lo que hace falta para tener una: «Nueva lista» (la de Guardado) y el título entra.
      if (!s.trakt.lists.length) {
        options.push({ icon: "info", label: "Tus listas de Trakt salen aquí", command: { type: "stay" } },
          { icon: "plus", label: "Nueva lista", hint: "Se crea en Trakt (privada) y este título entra en ella", command: { type: "list-new", save: true } });
      }
      for (const l of s.trakt.lists) options.push(row(l.name, "", l.contains, `list:${l.id}`));
    } else {
      // Sin Trakt (3 dic 2026, como el iPhone): Mi lista vive en la TV; conectar Trakt va aparte y sube lo de aquí.
      options.push(row("Mi lista", "En esta TV", !!s.trakt.watchlist, "library"),
        { icon: "link", label: "Conectar Trakt", hint: "Tus listas y favoritos; lo de esta TV se sube al conectarlo",
          command: { type: "trakt-link" } });
    }
    return { title: "Guardar en…", subtitle: s.title, options, save: true };
  }

  /** La hoja abierta, con lo nuevo y en la misma opción (si sigue abierta). */
  function refreshSave() {
    if (!saving) return;
    const elsewhere = !!saving.trakt && (saving.trakt.watchlist || saving.trakt.lists.some((l) => l.contains));
    ui.title.saved(saving.id, { library: saving.library, elsewhere });
    if (ui.sheet.isOpen && ui.sheet.menu?.save) ui.sheet.open(saveMenu(saving), { index: ui.sheet.index, stack: ui.sheet.stack });
  }

  function openSave({ kind, id, title, library }) {
    const mine = saving = { kind, id, title, library, trakt: null, error: null };
    openMenu(saveMenu(saving));
    fetchLists(mine);
  }

  /** En qué listas de Trakt va (al abrir «Guardar en…» y con «Reintentar»). */
  function fetchLists(mine) {
    api.savedIn(mine.kind, mine.id)
      .then((res) => { mine.trakt = res; })
      .catch(() => { mine.error = "No pude leer tus listas de Trakt"; })
      .finally(() => { if (saving === mine) refreshSave(); });
  }

  /** Una casilla de «Guardar en…»: cambia al instante (sin esperar a Trakt) y, si falla, regresa y lo dice. */
  function toggleSave(where) {
    const s = saving;
    if (!s) return;
    if (where === "retry") { // «Reintentar» tras no poder leer tus listas de Trakt
      s.error = null;
      s.trakt = null;
      refreshSave();
      return fetchLists(s);
    }
    const list = where.startsWith("list:") ? s.trakt?.lists.find((l) => `list:${l.id}` === where) : null;
    const get = () => (where === "library" ? (s.trakt && !s.trakt.trakt ? s.trakt.watchlist : s.library) : where === "watchlist" ? s.trakt?.watchlist
      : where === "favorites" ? s.trakt?.favorite : list?.contains);
    const set = (value) => {
      if (where === "library") { s.library = value; if (s.trakt && !s.trakt.trakt) s.trakt.watchlist = value; }
      else if (where === "watchlist" && s.trakt) s.trakt.watchlist = value;
      else if (where === "favorites" && s.trakt) s.trakt.favorite = value;
      else if (list) list.contains = value;
    };
    const add = !get();
    set(add);
    sound.play("select");
    refreshSave();
    const call = where === "library" ? api.setInLibrary(s.kind, s.id, add) : api.saveTo(s.kind, s.id, where, add);
    // (Mi lista: el servidor vuelve a leer tu biblioteca por detrás y avisa con «library-changed».)
    call.catch((err) => {
        set(!add);
        refreshSave();
        sound.play("error");
        // La casilla ya regresó; «Reintentar» la vuelve a marcar (si «Guardar en…» sigue siendo de ese título).
        ui.toast.show(add ? "No pude guardarlo" : "No pude quitarlo", failure(retry(() => { if (saving === s && get() !== add) toggleSave(where); }),
          { err, detail: s.title || "" }));
      });
  }

  // --- Editar tus listas (Fernando, 6 nov: «quitarle y ponerle elementos, y que sea evidente»; ListEditing del iPhone) -----
  // Solo Mi lista y tus listas de Trakt (isEditableList). Cambia al instante, con «Deshacer» en el aviso; si Trakt no acepta,
  // regresa y lo dice. Los textos son los del iPhone: «Quitada de «Mi lista»», «Agregada a «…»», «No pude cambiar «…»».
  const quoted = (list) => `«${list.name}»`;

  /** Lo ya cargado de una lista tuya (la fila de Películas y series y la lista que se abre de su tarjeta): sin el título
   *  (devuelve dónde estaba) o con él de vuelta (`removed`) o nuevo al principio (`entry`). */
  function listLocally(where, metaId, add, { entry = null, removed = null } = {}) {
    const out = [];
    for (const key of Object.keys(mediaItems)) {
      const { id, kind } = unkeyOf(key);
      if (id !== where) continue;
      const items = mediaItems[key] || [];
      if (!add) {
        const at = items.findIndex((i) => i?.meta_id === metaId);
        if (at >= 0) { out.push([key, at, items[at]]); mediaItems[key] = items.filter((_, n) => n !== at); }
      } else if (entry && (!kind || kind === entry.kind) && !items.some((i) => i?.meta_id === metaId)) mediaItems[key] = [entry, ...items];
    }
    for (const [key, at, raw] of removed || []) {
      const items = [...(mediaItems[key] || [])];
      if (!items.some((i) => i?.meta_id === raw.meta_id)) items.splice(Math.min(at, items.length), 0, raw);
      mediaItems[key] = items;
    }
    buildCuration();
    return out;
  }

  /** La lista abierta, si es esa misma lista tuya (para cambiarla también ahí). */
  const openListOf = (list) => (ui.listScreen.isOpen && ui.listScreen.sorter.editable?.where === list.where ? ui.listScreen.sorter : null);

  /** Quitar de una lista tuya (A editando, su «−», Opciones › Quitar de esta lista): sale ya; «Deshacer» la regresa a su lugar. */
  function removeFromList(list, item) {
    const metaId = item?.meta_id || item?.extra?.meta_id || item?.id;
    const kind = item?.kind === "series" || item?.extra?.kind === "series" ? "series" : "movie";
    if (!list || !/^tt\d+$/.test(metaId || "")) return sound.play("error");
    const shown = openListOf(list)?.without(metaId) || [];
    const rows = listLocally(list.where, metaId, false);
    const back = () => { listLocally(list.where, metaId, true, { removed: rows }); openListOf(list)?.restore(shown); };
    const undoRemove = () => {
      back();
      sound.play("select");
      api.saveTo(kind, metaId, list.where, true).catch((err) => listFailed(list, err, () => {
        listLocally(list.where, metaId, false);
        openListOf(list)?.without(metaId);
      }, undoRemove));
    };
    sound.play("select");
    ui.toast.show(`Quitada de ${quoted(list)}`, { detail: item.title || "", duration: UNDO_MS,
      ...offerToastAction({ label: "Deshacer", button: "options", duration: UNDO_MS, run: undoRemove }) });
    api.saveTo(kind, metaId, list.where, false).catch((err) => listFailed(list, err, back, () => removeFromList(list, item)));
  }

  /** Trakt no aceptó: regresa lo que se cambió, lo dice y ofrece intentarlo otra vez (`again`, OT-3). */
  function listFailed(list, err, undo, again) {
    undo();
    sound.play("error");
    ui.toast.show(`No pude cambiar ${quoted(list)}`, failure(retry(again), { err }));
  }

  /** «Agregar» (☰ › Agregar a esta lista…, el botón de arriba): Buscar para elegir qué poner, encima de la lista. */
  function addToList(list) {
    if (!list) return;
    sound.play("open");
    ui.listScreen.el.after(ui.search.el); // misma capa (--z-overlay): lo que va después queda encima
    ui.search.open("", { pick: { hint: `Busca qué agregar a ${quoted(list)}`, onPick: (result) => addPicked(list, result) } });
    renderHints();
  }

  /** Buscar de siempre va en su lugar (debajo de la lista abierta: una ficha que abres desde Buscar puede abrir una lista
   *  encima). Se acomoda al abrirse, no al irse: moverla a media salida cortaba su animación. */
  function restoreSearchLayer() {
    if (ui.search.el.previousElementSibling !== ui.settings.el) ui.settings.el.after(ui.search.el);
  }

  function addPicked(list, result) {
    const ref = titleRef(result);
    // No es un error de Orbital: el aviso dice qué elegir (Buscar sigue abierto para elegir otra).
    if (!/^tt\d+$/.test(ref?.meta_id || "")) { sound.play("error"); return ui.toast.show("Eso no es una película ni una serie", { tone: "warn", detail: "Elige una de la lista" }); }
    const kind = ref.kind === "series" ? "series" : "movie";
    const entry = { meta_id: ref.meta_id, kind, title: result.title, image: result.image || ref.image, year: Number(result.year || result.extra?.year) || undefined };
    openListOf(list)?.prepend(curatedItem(entry));
    listLocally(list.where, ref.meta_id, true, { entry });
    const out = () => { listLocally(list.where, ref.meta_id, false); openListOf(list)?.without(ref.meta_id); };
    const undoAdd = () => {
      out();
      sound.play("select");
      api.saveTo(kind, ref.meta_id, list.where, false).catch((err) => listFailed(list, err, () => {
        listLocally(list.where, ref.meta_id, true, { entry });
        openListOf(list)?.prepend(curatedItem(entry));
      }, undoAdd));
    };
    sound.play("select");
    ui.toast.show(`Agregada a ${quoted(list)}`, { tone: "success", detail: result.title || "", duration: UNDO_MS,
      ...offerToastAction({ label: "Deshacer", button: "options", duration: UNDO_MS, run: undoAdd }) });
    api.saveTo(kind, ref.meta_id, list.where, true).catch((err) => listFailed(list, err, out, () => addPicked(list, result)));
  }

  /** «Nueva lista» desde «Guardar en…» (TB-37, como el iPhone): la lista nueva sale ya en la hoja y el título entra. */
  function savedInNewList(made) {
    const s = saving;
    if (!s?.trakt?.trakt || !made?.id) return;
    const id = String(made.id).replace(/^list:/, "");
    if (!s.trakt.lists.some((l) => String(l.id) === id)) s.trakt.lists = [{ id, name: made.name, contains: false }, ...s.trakt.lists];
    openMenu(saveMenu(s));
    toggleSave(`list:${id}`);
  }

  return { openSave, toggleSave, removeFromList, addToList, restoreSearchLayer, savedInNewList };
}

/** Comandos de tu biblioteca: preferencias, arte, ordenar y filtrar una lista, Mi lista, descargas y tu carpeta.
 * Cada comando es una entrada de la tabla: `runCommand` (main.js) busca aquí antes de su propio switch. */
import { decadeName, MIN_RATINGS, ratingName, WATCH_STATES } from "../components/list-screen.js";
import { failure, retry } from "../core/notices.js";

export function libraryCommands({ addToList, removeFromList, api, artConfirmMenu, fixTitle, folderMenu, genreNames, launch, loadDownloads, loadLibrary, nested, offerUndoHide, openListItem, openMenu, openTitle, renderHints, sendToPhone, sound, state, toggleSave, ui, undoable, watch }) {
  const commands = {
    "prefs": async (command, context) => {
      if (command.prefs.hidden) ui.toast.show(`Ocultando ${command.title || ""}…`.replace(" …", "…")); // si tarda, se nota
      await api.setPrefs(command.id, command.prefs);
      if (command.prefs.favorite) state.popId = command.id;
      sound.play("select");
      if (!command.prefs.hidden) {
        if (command.message) ui.toast.show(command.message);
        return loadLibrary({ keepId: command.id });
      }
      await loadLibrary({ keepId: command.id });
      return offerUndoHide(command); // ya con la biblioteca nueva: se anota dónde quedó el foco
    },
    "refresh": async (command, context) => {
      return loadLibrary({ refresh: true });
    },
    "art-confirm": async (command, context) => {
      return openMenu(artConfirmMenu(command), nested(context));
    },
    "art": async (command, context) => {
      ui.toast.show(`Buscando otra imagen para ${command.title}…`);
      const res = await api.replaceArt(command.id, command.kind);
      sound.play("select");
      ui.toast.show(res.found ? "Imagen nueva" : "No encontré otra · Se queda la que tenías", { tone: res.found ? "success" : "warn",
        detail: res.found ? "" : "En «Elegir portada o fondo» puedes escoger entre todas" });
      return loadLibrary({ keepId: command.id });
    },
    // «Elegir portada o fondo» de un juego: el mismo selector que el de películas
    "game-art-picker": async (command, context) => {
      ui.sheet.close();
      return ui.artPicker.open({ kind: "game", id: command.id, title: command.title });
    },
    "phone-send": async (command, context) => {
      return sendToPhone(command);
    },
    "list-sort": async (command, context) => {
      return ui.listScreen.sorter.setSort(command.value);
    },
    "list-kind": async (command, context) => {
      return ui.listScreen.sorter.setKind(command.value);
    },
    "list-pile": async (command) => ui.listScreen.sorter.setPile(command.value), // Vistas · Las dejé (SG1, VS2)
    // BI3: «Estado» (Por ver · Viendo · Vistas), como el iPhone; «Todos» lo quita.
    "list-state-menu": async (command, context) => {
      const current = ui.listScreen.sorter.settings.state;
      return openMenu({ title: "Estado", options: [
        { icon: "watching", label: "Todos", value: current ? "" : "✓", command: { type: "list-state", value: null } },
        ...WATCH_STATES.map(([id, label]) => ({ icon: { unwatched: "bookmark", watching: "watching", watched: "checkCircle" }[id], label,
          value: current === id ? "✓" : "", command: { type: "list-state", value: id } }))] }, nested(context));
    },
    "list-state": async (command) => ui.listScreen.sorter.setState(command.value),
    "list-watched": async (command, context) => {
      return ui.listScreen.sorter.setHideWatched(!ui.listScreen.sorter.settings.hideWatched);
    },
    "list-genre-menu": async (command, context) => {
      const s = ui.listScreen.sorter;
      const current = s.settings.genre;
      return openMenu({ title: "Género", options: [
        { icon: "tag", label: "Todos", value: current ? "" : "✓", command: { type: "list-genre", value: null } },
        ...s.genres().map((g) => ({ icon: "tag", label: genreNames([g])[0], value: g === current ? "✓" : "",
          command: { type: "list-genre", value: g, label: genreNames([g])[0] } }))] }, nested(context));
    },
    "list-genre": async (command, context) => {
      return ui.listScreen.sorter.setGenre(command.value, command.label || null);
    },
    "list-rating-menu": async (command, context) => {
      const current = ui.listScreen.sorter.settings.minRating;
      return openMenu({ title: "Calificación", options: [
        { icon: "star", label: "Cualquiera", value: current == null ? "✓" : "", command: { type: "list-rating", value: null } },
        ...MIN_RATINGS.map((r) => ({ icon: "star", label: ratingName(r), hint: "IMDb y Trakt", value: current === r ? "✓" : "",
          command: { type: "list-rating", value: r } }))] }, nested(context));
    },
    "list-rating": async (command, context) => {
      return ui.listScreen.sorter.setMinRating(command.value);
    },
    "list-decade-menu": async (command, context) => {
      const s = ui.listScreen.sorter;
      const current = s.settings.decade;
      return openMenu({ title: "Década", options: [
        { icon: "calendar", label: "Todas", value: current == null ? "✓" : "", command: { type: "list-decade", value: null } },
        ...s.decades().map((d) => ({ icon: "calendar", label: decadeName(d), value: current === d ? "✓" : "", command: { type: "list-decade", value: d } }))] },
      nested(context));
    },
    // Editar una lista tuya (☰ › Editar esta lista · Agregar a esta lista…, Opciones › Quitar de esta lista).
    "list-edit": async (command) => {
      return ui.listScreen.sorter.setEditing(!!command.on);
    },
    "list-choose-all": async () => {
      ui.sheet.close();
      return ui.listScreen.sorter.chooseAll();
    },
    "list-add": async () => {
      return addToList(ui.listScreen.sorter.editable);
    },
    "list-remove": async (command) => {
      return removeFromList({ where: command.where, name: command.name }, { meta_id: command.id, kind: command.kind, title: command.title });
    },
    "list-decade": async (command, context) => {
      return ui.listScreen.sorter.setDecade(command.value);
    },
    // elegir otro póster o fondo de una película o serie
    "media-art": async (command, context) => {
      sound.play("open");
      ui.artPicker.open({ kind: command.kind === "series" ? "series" : "movie", metaId: command.metaId, title: command.title });
      return renderHints();
    },
    "mylist": async (command, context) => {
      await api.setInLibrary(command.kind, command.metaId, command.add);
      sound.play(command.add ? "success" : "select");
      ui.toast.show(command.add ? `Guardé ${command.title} en Mi lista` : `Quité ${command.title} de Mi lista`, { tone: "success" });
      return loadLibrary();
    },
    // Como el iPhone (16 nov 2026): sale ya de Seguir viendo y Trakt borra tu avance hasta que el aviso se fue.
    "dismiss": async (command, context) => {
      await api.dismiss(command.id, { later: true });
      sound.play("select");
      undoable("Quitada de Seguir viendo", command.title, async () => {
        await api.dismiss(command.id, { undo: true });
        await loadLibrary({ keepId: command.id });
      });
      return loadLibrary();
    },
    "own-play": async (command, context) => {
      ui.sheet.close();
      return watch(command.play);
    },
    "od-folder": async (command, context) => {
      return openMenu(await folderMenu(command.path), nested(context));
    },
    "od-play-file": async (command, context) => {
      ui.sheet.close();
      return openListItem({ file: { id: command.id, name: command.name }, title: command.name });
    },
    "od-fix-loose": async (command, context) => {
      ui.sheet.close();
      return fixTitle({ kind: command.kind, title: command.title, fileId: command.id });
    },
    "od-rescan": async (command, context) => {
      ui.sheet.close();
      await api.onedriveScan().catch(() => {});
      return ui.toast.show("Revisando tu carpeta de OneDrive · Mi media se actualiza sola");
    },
    "download-play": async (command, context) => {
      ui.sheet.close();
      return launch(command.item);
    },
    "download-retry": async (command, context) => {
      ui.sheet.close();
      await api.downloadRetry(command.id).catch((err) => ui.toast.show(`No pude descargar ${command.title || "esto"} otra vez`,
        failure(retry(() => commands["download-retry"](command, context)), { err })));
      return loadDownloads();
    },
    "download-title": async (command, context) => {
      ui.sheet.close();
      return openTitle(command.item);
    },
    "download-remove": async (command, context) => {
      ui.sheet.close();
      try {
        await api.downloadRemove(command.id);
        ui.toast.show(`Quité la descarga de ${command.title}`, { tone: "success" });
      } catch (err) { // antes decía «Quité…» aunque no se hubiera quitado
        sound.play("error");
        ui.toast.show(`No pude quitar la descarga de ${command.title}`, failure(retry(() => commands["download-remove"](command, context)), { err }));
      }
      return loadDownloads();
    },
    "foryou-dismiss": async (command, context) => {
      await ui.foryou.dismiss(command.item);
      sound.play("select");
      return ui.toast.show("No te lo vuelvo a sugerir", { tone: "success" });
    },
    // «Guardar en…»: se queda abierta, con la casilla ya cambiada
    "save-toggle": async (command, context) => {
      toggleSave(command.where);
      return renderHints();
    },
  };
  return commands;
}

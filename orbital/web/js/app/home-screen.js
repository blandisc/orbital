/**
 * Inicio (F6, R3: salió de main.js sin cambiar nada de lo que hace): el armado de «A continuación», «Mi lista» y «Tus consolas»
 * (`components/home.js` las pinta; aquí se le pasa lo que lleva), el destacado y la luz que siguen al foco, y qué hace cada
 * botón sobre lo enfocado. Las dependencias llegan de main.js; los `get*` son funciones porque cambian con el tiempo.
 */
import { api } from "../core/api.js";
import { curatedItem } from "../core/curation.js";
import { systemColor } from "../core/home.js";
import { alternativeRunner, isSeries, isWatchable } from "../core/library.js";
import { itemsOf } from "../core/media-plan.js";
import { gameMenu, mainMenu } from "../core/menus.js";
import { resolveMoment } from "../core/moments.js";
import { sound } from "../core/sound.js";

/** X en el Inicio: la ficha (videos) o el otro emulador (juegos). */
export function altLabel(item) {
  if (item?.source === "coming") return null; // EN5: A ya abre su ficha; Y, la campana
  if (isWatchable(item)) return isSeries(item) || item.extra?.kind === "series" ? "Episodios" : "Ficha";
  const alt = alternativeRunner(item);
  return alt ? `Con ${alt.name}` : null;
}

/** «Mi lista» del Inicio (D4-B): la misma de Películas y series —tu watchlist de Trakt; sin Trakt, Mi lista de Stremio—, sin
 * el filtro de esa sección (aquí va todo). Llega con las listas de Películas y series (`loadCuration`). */
export function homeMyList(lists, items, trakt) {
  const list = lists.find((l) => l.id === "watchlist") ?? lists.find((l) => l.id === "mylist");
  if (!list) return { items: [], edit: null };
  return { items: itemsOf(items, list).map((i) => curatedItem(i, { rowTitle: "Mi lista" })),
    edit: list.id === "watchlist" && trakt ? { where: "watchlist", name: "Mi lista" } : null };
}

export function createHomeScreen({ state, ui, glyphs, inHome, getLists, getItems, traktLinked, renderHints, runCommand, goToSection,
  stepSection, openSearch, openTitle, openMenu, launch, watch, loadLibrary, wantConsole }) {
  let door = null; // NQ-1: { picks } de la puerta de «Decide por mí»
  let doorAt = 0;
  function renderHome() {
    const mine = homeMyList(getLists(), getItems(), traktLinked());
    loadDoor();
    loadSaga();
    if (waiting && !onMomentRow()) { moment = waiting; waiting = null; }
    loadMoment();
    ui.home.render(state.allRows, { runningId: state.running?.id, glyphs: glyphs(), hidden: state.hidden, airing: state.airing,
      offline: state.online === false, mylist: mine.items, mylistEdit: mine.edit, decide: state.online === false ? null : door,
      saga: state.online === false ? null : saga, ...(moment ? { moment } : {}) });
  }

  /** ME-A (7 dic 2026): el momento del turno lo elige el servidor con el motor; se vuelve a pedir al acabar el turno (a las
   * 5, 12 y 19) o, como mucho, cada hora. Mientras llega (o sin red), Disney. */
  let moment = null;
  let momentUntil = 0;
  function loadMoment() {
    if (Date.now() < momentUntil) return;
    momentUntil = Date.now() + 60 * 60_000;
    api.moment().then((res) => {
      const ends = Number(res?.moment?.turn?.ends) * 1000;
      if (ends > Date.now()) momentUntil = Math.min(momentUntil, ends + 1000);
      const next = resolveMoment(res?.moment);
      if (!next || JSON.stringify(next) === JSON.stringify(moment)) return;
      // Nunca bajo el dedo (MO-A dinámico, 7 dic 2026): si estás en su fila, el nuevo espera a la siguiente vez que se
      // pinta el Inicio contigo en otro lado.
      if (onMomentRow()) { waiting = next; return; }
      moment = next;
      waiting = null;
      if (inHome()) renderHome();
    }, () => { momentUntil = 0; });
  }
  let waiting = null; // el momento nuevo que espera a que salgas de su fila
  const onMomentRow = () => inHome() && String(ui.home?.focusId || "").startsWith("moment:");

  /** EN6 «Para terminar la saga» (3 dic 2026): de tus últimas películas, una saga a la que le falten 1 o 2. Cada hora; sin
   * Trakt o sin TMDB, el servidor dice que no hay (la fila no sale). */
  let saga = null;
  let sagaAt = 0;
  function loadSaga() {
    if (Date.now() - sagaAt < 60 * 60_000) return;
    sagaAt = Date.now();
    api.saga().then((res) => {
      const next = res?.saga?.next ? res.saga : null;
      if (JSON.stringify(next) === JSON.stringify(saga)) return;
      saga = next;
      if (inHome()) renderHome();
    }, () => { sagaAt = 0; });
  }

  /** NQ-1: los tres de hoy para la puerta de «Decide por mí» (cada media hora). Sin propuestas (sin Stremio, sin red), no hay
   * puerta: una tarjeta que abre una pantalla vacía no ayuda a decidir. */
  function loadDoor() {
    if (Date.now() - doorAt < 30 * 60_000) return;
    doorAt = Date.now();
    api.decideToday().then((res) => {
      const picks = (res?.picks || []).filter((p) => p.image).slice(0, 3).map((p) => ({ title: p.title, image: p.image, hero: p.hero }));
      const next = picks.length ? { picks } : null;
      if (JSON.stringify(next) === JSON.stringify(door)) return;
      door = next;
      if (inHome()) renderHome();
    }, () => { doorAt = 0; });
  }

  /** Lo que sale hoy de tus series (Trakt): el Inicio lo marca «Sale hoy · 19:00». Cada media hora; sin Trakt, nada. */
  let airingAt = 0;
  function loadAiring() {
    if (Date.now() - airingAt < 30 * 60_000) return;
    airingAt = Date.now();
    api.forYouToday().then((res) => {
      const airing = res?.airing && typeof res.airing === "object" ? res.airing : {};
      if (JSON.stringify(airing) === JSON.stringify(state.airing || {})) return;
      state.airing = airing;
      if (inHome()) renderHome();
    }, () => { airingAt = 0; });
  }

  /** El fondo toma la luz de lo enfocado; una consola, solo su color (Fernando, 2 nov 2026: antes, el arte de su último juego). */
  function homeFocused(target) {
    if (!inHome()) return;
    if (target?.kind === "console") ui.backdrop.show(null, { color: systemColor(target.console?.system) });
    else if (target?.kind === "decide") ui.backdrop.show(target.door?.picks?.[0]?.hero || null); // la luz de la primera de hoy
    else ui.backdrop.show(target?.item?.hero || target?.item?.image || null, { tone: target?.item?.art_tone });
    // La luz del fondo se acerca a lo enfocado.
    const node = document.querySelector(`[data-focus-id="${ui.home.focusId}"]`);
    if (node) {
      const r = node.getBoundingClientRect();
      ui.backdrop.light((r.left + r.width / 2) / innerWidth, (r.top + r.height / 2) / innerHeight);
    }
    renderHints();
  }

  /** A (o un botón del destacado): abrir, entrar a la consola o ver la lista de lo que está a medias. */
  function homeActivate(target, action = "select") {
    if (!target) return;
    if (target.kind === "empty") {
      if (target.unhide) return runCommand({ type: "unhide-all" });
      return target.setup ? runCommand({ type: "setup" }) : goToSection("games", 1);
    }
    if (target.kind === "search") return action === "select" ? openSearch() : sound.play("error");
    if (target.kind === "alexa") return action === "select" ? runCommand({ type: "alexa-menu" }) : sound.play("error");
    if (target.kind === "pads") return action === "select" ? runCommand({ type: "players" }) : sound.play("error");
    if (target.kind === "decide") return action === "select" ? runCommand({ type: "decide" }) : sound.play("error");
    if (target.kind === "console") {
      if (action === "alt" && target.console.last) return launch(target.console.last);
      if (action !== "select") return sound.play("error");
      wantConsole(target.console.id);
      ui.games.openConsole(target.console.id);
      return goToSection("games", 1);
    }
    const item = target.item;
    // SG-B: A pone la que sigue, enfoques la que enfoques. Es una película del catálogo: `launch` la mandaba a su ficha (lo mismo
    // que X; QA 7 dic 2026). Ahora se reproduce; si no se puede, lo dice el aviso de siempre (no cae callado en la ficha).
    if (action === "select" && target.play) {
      const next = target.play;
      return watch({ kind: "movie", id: next.meta_id, video_id: next.meta_id, title: next.title, item: next });
    }
    if (action === "options") return openMenu(gameMenu(item, { running: state.running, phone: state.phone, trakt: traktLinked(), list: target.list ?? null }));
    if (action === "alt") {
      if (isWatchable(item)) return openTitle(item);
      const alt = alternativeRunner(item);
      if (alt) return launch(item, alt.id);
      return sound.play("error");
    }
    return launch(item);
  }

  function handleHome(action, { repeat = false } = {}) {
    const moved = ui.home.handle(action === "home" ? "back" : action);
    if (moved === true) { sound.play("move"); return renderHints(); }
    if (moved === "edge") { if (!repeat) ui.home.bump(action); return; }
    const target = ui.home.current;
    switch (action) {
      case "select": return homeActivate(target, "select");
      case "alt": return homeActivate(target, "alt");
      case "options":
        if (target?.kind === "item") return homeActivate(target, "options");
        return sound.play("error");
      case "prevsection": return stepSection(-1);
      case "nextsection": return stepSection(1);
      case "search": return openSearch();
      case "menu": return openMenu(mainMenu({ running: state.running, hiddenCount: state.hidden, canExit: state.canExit, alexa: state.alexa, glyphs: glyphs() }));
      case "refresh": return loadLibrary({ refresh: true });
    }
  }

  return { renderHome, loadAiring, homeFocused, homeActivate, handleHome };
}

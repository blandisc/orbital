import { h, markGridEdge, mount, svg } from "../core/dom.js";
import { genres } from "../core/format.js";
import { consoleGames, filtersFor, gameConsoles, gameReason, pickConsole, stepConsole } from "../core/games.js";
import { SYSTEMS } from "../core/home.js";
import { ICONS, platformMark, systemIconName } from "../core/icons.js";
import { alternativeRunner, primaryLabel, systemRatio } from "../core/library.js";
import { measureFocusables, nextFocus } from "../core/spatial.js";
import { dragScroll } from "../core/swipe.js";
import { fillFilters, fillWindow, fitBar, keepInView, markAbove, replay, showFilter, windowCells } from "./browse.js";
import { Button } from "./button.js";
import { Card } from "./card.js";
import { EmptyState, Eyebrow, fitLine, GlassSwitch, glassSwitchGlide, glassSwitchSelect, PlatformMark, refitLines } from "./ui.js";
import { rememberedMap } from "../core/storage.js";

/**
 * Juegos, como el Apple TV (Fernando, 31 oct 2026): dos pisos arriba —la barra de secciones y, debajo, tus consolas en el
 * selector de vidrio—; el juego enfocado llena la pantalla (su arte lo pone el fondo) con su porqué, su logo, sus datos y
 * «Jugar»; abajo, los juegos de esa consola con sus filtros (plegados en una píldora). Las portadas, sin nombre. Al bajar a la segunda fila, las
 * dos barras y el juego se suben y se van, y quedan los juegos; al volver a la primera, regresan.
 *
 * Callbacks: onFocus(target) · onPick(target, id) (dedo o ratón) · onAction(action, item) (botones del juego) ·
 * onChrome(away) (las barras se van o vuelven) · target = { kind: "game" | "filter" | "rail", … } («rail»: una consola).
 */
export function createGames({ onFocus, onPick, onAction, onChrome }) {
  const consoles = h("div", { class: "games__consoles" });
  const hero = h("div", { class: "games__hero" });
  const filters = h("div", { class: "browse__filters", role: "tablist" });
  const grid = h("div", { class: ["card-grid", "browse__grid", "games__grid"], role: "group" });
  const viewport = h("div", { class: "browse__viewport games__viewport" }, grid);
  // J-B (Fernando, 30 nov 2026): los filtros, plegados en una sola píldora con el activo («Recientes ▾»); al llegar a su
  // renglón (↑ con el mando o el teclado), al pasar el mouse o al tocarla, se abren todos (games.css · games__bar--folded).
  const bar = h("div", { class: ["browse__bar", "games__bar", "games__bar--folded"] }, filters);
  const shelf = h("div", { class: "games__shelf" }, bar, viewport);
  const main = h("div", { class: "games__main" }, consoles, hero, shelf);
  if (typeof ResizeObserver !== "undefined") new ResizeObserver(() => { fitBar(bar, filters); fitConsoles(); }).observe(main);
  // Con el dedo, como en el celular: las portadas se desplazan bajo el dedo; tocar enfoca y volver a tocar abre. Subirlas con
  // el dedo hace lo mismo que bajar con el mando: las barras y el juego se van y quedan los juegos; de regreso arriba del todo,
  // vuelven. Antes las portadas subían dentro de la franja de abajo y se iban enteras: solo quedaba el fondo (Fernando, 13 nov
  // 2026, «al deslizar hacia abajo en las consolas se cortan los íconos»).
  let dragging = false;
  let fingered = false; // el dedo dejó la cuadrícula donde está (hasta que el foco se mueva)
  dragScroll(viewport, grid, {
    extra: 48,
    onStart: () => { dragging = true; fingered = true; },
    onEnd: () => { dragging = false; },
    onScroll: (s, asked) => {
      // Lo que pidió el dedo, no lo que quedó: al irse las barras, la cuadrícula gana alto y puede que ya todo quepa (queda en
      // 0), y las barras no deben volver hasta que el dedo jale hacia abajo arriba del todo.
      if (dragging && asked > 0) setAway(true);
      else if (dragging && asked < 0) setAway(false);
      markAbove(grid, s, { whole: true });
      fillWindow(grid, viewport); // V4: lo que el dedo trae, se arma
    },
  });
  // Al bajar, lo de arriba se encoge y la cuadrícula gana alto: se vuelve a acomodar con lo justo de desplazamiento (si no, se
  // quedaba el de antes y la fila de arriba salía recortada en una franja, como aplastada). Si el dedo la movió, no: el dedo
  // manda dónde está hasta que el foco se mueva (si no, al irse las barras brincaba de regreso al enfocado).
  if (typeof ResizeObserver !== "undefined") {
    // Se acomoda cuando el alto ya se asentó: lo de arriba se recoge con transición y, medido a medias, la cuadrícula subía y
    // luego bajaba («rebota hacia arriba», 24 nov 2026).
    let settle;
    new ResizeObserver(() => {
      clearTimeout(settle);
      settle = setTimeout(() => {
        if (fingered || !focusId.startsWith("game:")) return;
        grid.dataset.shift = "0";
        keepInView(grid, viewport, focusId);
      }, 80);
    }).observe(viewport);
  }
  const el = h("section", { class: "games", hidden: true, "aria-label": "Juegos" }, main);

  let rows = [];
  let list = [];
  let consoleId = null;
  // P6: sobreviven al reiniciar (core/storage.js · rememberedMap): el filtro de cada consola y el juego enfocado en ella.
  const filterOf = rememberedMap("orbital.games.filter"); // consola -> filtro
  const memory = rememberedMap("orbital.games.focus"); // consola -> juego enfocado
  let focusId = "game:0";
  let games = [];
  let options = { glyphs: {}, runningId: null };
  let heroKey = null;
  let away = false;
  const targets = new Map();

  const current = () => list.find((c) => c.id === consoleId) ?? null;
  const filterNow = () => (filtersFor(consoleId).some((f) => f.id === filterOf[consoleId]) ? filterOf[consoleId] : "recent");
  const activeFilter = () => `filter:${Math.max(0, filtersFor(consoleId).findIndex((f) => f.id === filterNow()))}`;
  const index = () => Math.max(0, list.findIndex((c) => c.id === consoleId));
  const firstGame = () => (games.length ? `game:${Math.max(0, games.findIndex((g) => g.id === memory[consoleId]))}` : activeFilter());

  function render(nextRows, { glyphs = {}, runningId = null, consoleId: ask = null } = {}) {
    // Se sigue al juego, no a la casilla: al volver de jugar, la lista se reordena (Recientes) y en la
    // misma posición quedaría otro (A abriría el equivocado).
    const kept = targets.get(focusId);
    rows = nextRows;
    options = { glyphs, runningId };
    list = gameConsoles(rows);
    consoleId = pickConsole(list, ask, consoleId);
    if (kept?.kind === "game") { memory[consoleId] = kept.item.id; focusId = "game:keep"; }
    if (focusId.startsWith("rail:")) focusId = `rail:${index()}`; // se reordenaron: el foco sigue en la misma consola
    heroKey = null;
    paintAll();
  }

  function paintAll() {
    targets.clear();
    list.forEach((c, i) => targets.set(`rail:${i}`, { kind: "rail", console: c }));
    // Las mismas consolas: solo cambia la elegida y su cápsula viaja (repintarlo todo la hacía brincar).
    const key = list.map((c) => `${c.id}:${c.name}`).join("|");
    const nav = consoles.firstElementChild;
    if (nav && consoles.dataset.key === key) {
      glassSwitchSelect(nav, (i) => list[i].id === consoleId);
    } else {
      consoles.dataset.key = key;
      mount(consoles, list.length > 1 && GlassSwitch(list.map((c, i) => ({
        id: c.id, label: c.name, on: c.id === consoleId, focusId: `rail:${i}`,
        img: c.photo || (SYSTEMS[c.system]?.photo ? `img/consoles/${SYSTEMS[c.system].photo}` : null),
      })), { label: "Consolas", onPick: (item) => switchTo(item.id) }));
      fitConsoles();
    }
    renderConsole();
    if (!targets.has(focusId)) focusId = games.length ? "game:0" : activeFilter();
    paint();
  }

  /** Si las consolas no caben con su nombre (muchas, o la Legion Go), las que no están elegidas quedan en su foto. */
  function fitConsoles() {
    const nav = consoles.firstElementChild;
    if (!nav) return;
    // Se mide sin animar y se vuelve a fijar antes de soltar las transiciones: así nada se estira ni se pliega al medir.
    nav.classList.add("glass-switch--measuring");
    nav.classList.remove("glass-switch--compact");
    nav.classList.toggle("glass-switch--compact", nav.scrollWidth > consoles.clientWidth + 1);
    void nav.offsetWidth;
    nav.classList.remove("glass-switch--measuring");
    glassSwitchGlide(nav);
  }

  // --- la consola: filtros y portadas ----------------------------------------------------------
  function renderConsole() {
    const c = current();
    const filter = filterNow();
    games = c ? consoleGames(rows, consoleId, filter) : [];
    grid.style.setProperty("--grid-ratio", String(systemRatio(c?.system || c?.id)));
    // Con el dedo, un toque basta: la píldora se enfoca y se aplica a la vez.
    fillFilters(filters, filtersFor(consoleId), { current: filter, targets, onPick: (t, id) => { focusId = id; onPick?.(t, id); } });
    // Plegados, la píldora activa dice que hay más: «Recientes ▾» (games.css · games__fold).
    filters.querySelector(".pill--on")?.append(h("span", { class: "games__fold", "aria-hidden": "true" }, "▾"));
    fitBar(bar, filters);
    // Las portadas, puro arte, sin nombre debajo (J-B, 30 nov 2026): el del enfocado ya lo dice su logo arriba.
    // V4: con cientos de juegos, solo se arman las portadas cerca de la vista (browse.js · windowCells).
    games.forEach((item, i) => targets.set(`game:${i}`, { kind: "game", item, console: c }));
    mount(grid, games.length ? windowCells(grid, games.length, (i) => {
      const card = Card(games[i], { onPress: () => onPick?.(targets.get(`game:${i}`), `game:${i}`) });
      card.dataset.focusId = `game:${i}`;
      return card;
    }, { focusIdOf: (i) => `game:${i}` }) : EmptyState(emptyFilter(c, filter)));
    const remembered = games.findIndex((g) => g.id === memory[consoleId]);
    if (focusId.startsWith("game:") && remembered >= 0) {
      focusId = `game:${remembered}`; // el foco sigue al juego, no a la posición (la lista se reordena al jugar)
    } else if (!targets.has(focusId)) {
      focusId = games.length ? `game:${Math.max(0, remembered)}` : activeFilter(); // sin juegos: el filtro que estás viendo
    }
  }

  /**
   * Un filtro sin juegos (C4 · C7, JT-4): dice qué saldrá ahí, en positivo, y trae «Ver todos», que regresa a Recientes (con
   * el mando, X; con el dedo o el mouse, el botón). Una consola sin ningún juego dice dónde ponerlos.
   */
  function emptyFilter(c, filter) {
    const all = filter !== "recent" ? { label: "Ver todos", glyph: options.glyphs.alt, onPress: () => showAll() } : null;
    const name = c?.name || "esta consola";
    if (filter === "favorites") {
      return { icon: "heart", title: `Tus favoritos de ${name} salen aquí`, text: "Para marcar uno, enfoca un juego y elige Opciones › Añadir a favoritos.", action: all };
    }
    if (!all && c?.folder !== undefined) {
      return { icon: "folder", title: "Ya tienes el emulador", text: `Pon tus juegos en ${c.folder || "su carpeta de ROMs"} y elige ☰ → Buscar juegos nuevos.` };
    }
    const label = filtersFor(consoleId).find((f) => f.id === filter)?.label;
    return { icon: "gamepad", title: label ? `Ningún juego de ${name} en «${label}»` : `Aún no hay juegos de ${name}`,
      text: all ? "Los demás siguen en Recientes." : null, action: all };
  }

  /** «Ver todos»: de un filtro vacío a Recientes, con el foco en su pestaña. */
  function showAll() {
    filterOf[consoleId] = "recent";
    renderConsole();
    focusId = activeFilter();
    paint();
  }

  /** El juego a pantalla: su porqué en turquesa, su logo (o su nombre), una línea de datos y sus botones (Jugar en blanco;
   *  Con …; Opciones de vidrio). Sin sinopsis: aquí manda el arte, como el Apple TV. Los botones son la leyenda: A, X y Y
   *  hacen lo mismo. */
  function paintHero(item) {
    const key = item ? `${item.id}|${options.runningId}|${item.favorite}|${item.playtime}|${item.last_played}` : "";
    if (key === heroKey) return;
    heroKey = key;
    if (!item) return mount(hero);
    const extra = item.extra || {};
    const g = options.glyphs;
    const alt = alternativeRunner(item);
    const many = Number(extra.players) > 1;
    // Regla 16: al bajar, el nombre va en un renglón y se achica antes de cortarse (arriba, en dos, no se toca).
    const title = fitLine(h("h2", { class: ["games__title", String(item.title).length > 28 && "games__title--long"] }, item.title));
    // El logo entra cuando ya llegó (como el destacado del Inicio, hero.js); mientras, su nombre. Antes iba de una vez y, sin
    // estar en caché, su lugar quedaba vacío y todo lo de abajo subía y bajaba al pasar rápido (Fernando, 14 nov: de Overcooked
    // a Metroid «los elementos desaparecen»).
    const logo = extra.logo ? h("img", { class: "games__logo", src: extra.logo, alt: item.title, decoding: "async" }) : null;
    const ready = !!logo?.complete && logo.naturalWidth > 0;
    if (logo && !ready) logo.addEventListener("load", () => title.isConnected && title.replaceWith(logo), { once: true });
    logo?.addEventListener("error", () => logo.replaceWith(title), { once: true });
    mount(hero,
      // J-B (30 nov 2026): sin «Lo jugaste hace… · N h en total» sobre el logo (sigue en la página del juego); solo «Abierto ahora».
      h("div", { class: "games__head" }, item.live && Eyebrow(gameReason(item), { className: "games__reason" }), ready ? logo : title),
      // Los datos, como la línea del destacado del Inicio: la marca de su consola con su nombre corto («Switch», no «Nintendo
      // Switch»: el logo ya lo dice), el año, sus géneros y cuántos juegan con su ícono. Cada dato en su pieza, con su punto.
      fitLine(h("p", { class: "games__facts" },
        h("span", { class: "games__fact games__fact--platform" },
          PlatformMark(platformMark(item), svg(ICONS[systemIconName(item)] || ICONS.apps)), h("b", {}, current()?.name || item.subtitle || "")),
        extra.year && h("span", { class: "games__fact" }, String(extra.year)),
        (extra.genres || []).length > 0 && h("span", { class: "games__fact" }, genres(extra.genres).slice(0, 2).join(", ")),
        extra.players && h("span", { class: "games__fact", "aria-label": many ? `1 a ${extra.players} jugadores` : "1 jugador" },
          svg(ICONS.players), many ? `1 a ${extra.players}` : "1"))),
      h("div", { class: "button-row games__actions" },
        Button({ label: primaryLabel(item, options.runningId), glyph: g.select, variant: "primary", onPress: () => onAction?.("select", item) }),
        alt && item.id !== options.runningId && Button({ label: alt.name, ariaLabel: `Abrir con ${alt.name}`, glyph: g.alt, yields: true, onPress: () => onAction?.("alt", item) }),
        Button({ label: "Opciones", glyph: g.options, icon: "more", onPress: () => onAction?.("options", item) })));
    // El fundido corto de un juego nuevo, una vez: si aún va entrando (pasas rápido de uno a otro), sigue el que va. Antes
    // cada tecla lo volvía a empezar desde transparente y todo el juego parpadeaba.
    if (!hero.getAnimations?.().some((a) => a.playState === "running")) replay(hero);
  }

  /** Marca el foco y avisa; arriba, el juego enfocado. */
  function paint() {
    for (const node of el.querySelectorAll("[data-focus-id]")) {
      const focused = node.dataset.focusId === focusId;
      node.classList.toggle("is-focused", focused);
      if (focused) node.setAttribute("aria-current", "true");
      else node.removeAttribute("aria-current");
      if (focused && node.parentElement === grid) markGridEdge(node);
    }
    const target = targets.get(focusId);
    const folded = !focusId.startsWith("filter:");
    if (bar.classList.contains("games__bar--folded") !== folded) {
      bar.classList.toggle("games__bar--folded", folded);
      fitBar(bar, filters);
    }
    if (focusId.startsWith("filter:")) showFilter(filters, filters.querySelector(`[data-focus-id="${focusId}"]`));
    if (target?.kind === "game") memory[consoleId] = target.item.id;
    // Sin juego enfocado (filtros, consolas): el último que enfocaste en esta consola, o el primero; nunca vacío.
    const shown = target?.kind === "game" ? target.item : games.find((g) => g.id === memory[consoleId]) ?? games[0] ?? null;
    paintHero(shown);
    // Más abajo de la primera fila, las barras y el juego se van y quedan los juegos (como el Apple TV al bajar).
    const node = grid.querySelector(`[data-focus-id="${focusId}"]`);
    fingered = false;
    // Al irse lo de arriba, la cuadrícula gana alto: medirla ahora (aún chica) la recorría hacia arriba y, al crecer, la
    // regresaba: «rebota hacia arriba» (Fernando, 24 nov 2026). La acomoda el ResizeObserver con el alto ya ganado.
    const leaving = setAway(!!node && node.offsetTop > (grid.firstElementChild?.offsetTop ?? 0) + 1) && away;
    if (!leaving) keepInView(grid, viewport, focusId);
    onFocus?.(target ? { ...target, item: target.item ?? shown } : null);
  }

  /** true si cambió. */
  function setAway(next) {
    if (next === away) return false;
    away = next;
    el.classList.toggle("games--away", away);
    requestAnimationFrame(() => refitLines(hero)); // el nombre cambia de tamaño y de renglones al bajar o al volver
    onChrome?.(away);
    return true;
  }

  /** Cambia de consola: el contenido nuevo aparece con un fundido corto (nada cruza la pantalla). */
  function switchTo(id, { keepRail = false } = {}) {
    if (!id || id === consoleId) return false;
    consoleId = id;
    focusId = keepRail ? `rail:${list.findIndex((c) => c.id === id)}` : "game:0";
    grid.dataset.shift = "0";
    heroKey = null;
    replay(shelf);
    paintAll();
    return true;
  }

  function setFilter(id) {
    filterOf[consoleId] = id;
    renderConsole();
    paint();
  }

  const measure = () => measureFocusables(main).filter((r) => r.w > 0);

  /**
   * Botones. true = se movió · "edge" = nada hacia allá · "exit" = B sin a dónde volver aquí (al
   * Inicio) · false = no es suyo.
   */
  function handle(action, { repeat = false } = {}) {
    if (action === "pageleft" || action === "pageright") {
      // LT/RT sostenidos se detienen en la última consola; dar la vuelta, con una pulsación nueva.
      const at = list.findIndex((c) => c.id === consoleId);
      if (repeat && (action === "pageleft" ? at <= 0 : at >= list.length - 1)) return "edge";
      return switchTo(stepConsole(list, consoleId, action === "pageleft" ? -1 : 1), { keepRail: focusId.startsWith("rail:") }) || "edge";
    }
    if (["up", "down", "left", "right"].includes(action)) {
      const onConsoles = focusId.startsWith("rail:");
      // En las consolas, ↓ regresa al juego que tenías (no al que quede debajo).
      if (onConsoles && action === "down") { focusId = firstGame(); paint(); return true; }
      if (onConsoles && action === "up") return "edge";
      // Desde los filtros, ↑ sube a las consolas (la elegida).
      if (focusId.startsWith("filter:") && action === "up") {
        if (!list.length || list.length < 2) return "edge";
        focusId = `rail:${index()}`;
        paint();
        return true;
      }
      // En la cuadrícula, ◀ ▶ se quedan en su renglón: al final de uno, nada (Fernando, 8 nov: recorriendo Switch «hay un
      // brinco»). Por distancia, ▶ desde el último de abajo saltaba al de arriba a la derecha, y la barra y el juego volvían.
      if ((action === "left" || action === "right") && focusId.startsWith("game:")) {
        const cell = grid.querySelector(`[data-focus-id="${focusId}"]`);
        const side = action === "left" ? cell?.previousElementSibling : cell?.nextElementSibling;
        // El enfocado es más grande: mismo renglón = a menos de media tarjeta de altura.
        if (!side?.dataset.focusId || Math.abs(side.offsetTop - cell.offsetTop) > cell.offsetHeight / 2) return "edge";
        focusId = side.dataset.focusId;
        paint();
        return true;
      }
      const next = nextFocus(measure(), focusId, action);
      if (!next) return "edge";
      focusId = next;
      paint();
      return true;
    }
    if (action === "alt" && !games.length && filterNow() !== "recent") { showAll(); return true; } // el «Ver todos» del vacío
    if (action === "back") {
      if (focusId.startsWith("rail:") || focusId.startsWith("filter:")) { focusId = firstGame(); paint(); return true; }
      if (focusId !== "game:0" && games.length) { focusId = "game:0"; paint(); return true; }
      return "exit";
    }
    return false;
  }

  return {
    el, render, handle, setFilter, switchTo,
    focus: (id) => { if (targets.has(id)) { focusId = id; paint(); } },
    openConsole: (id) => { consoleId = id; focusId = "game:0"; },
    show: () => { el.hidden = false; },
    hide: () => { el.hidden = true; setAway(false); },
    get current() { return targets.get(focusId) ?? null; },
    get focusId() { return focusId; },
    get console() { return current(); },
    /** Un filtro sin juegos: X hace su «Ver todos» (el pie lo dice). */
    get showAll() { return !games.length && filterNow() !== "recent"; },
  };
}

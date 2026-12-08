import * as impressions from "../core/impressions.js";
import { h, mount } from "../core/dom.js";
import { dragArea, dragScroll } from "../core/swipe.js";
import { buildHome } from "../core/home.js";
import { settler } from "../core/motion.js";
import { measureFocusables, nextFocus } from "../core/spatial.js";
import { Card } from "./card.js";
import { DecideDoor, DecideDoorHero } from "./decide.js";
import { ArtFrame, setFrameArt } from "./art-frame.js";
import { MomentHead, PosterWithName, SagaHead, SagaPart, momentArt, momentItems, sagaParts } from "./entradas.js";
import { currentMoment } from "../core/moments.js";
import { ScrollCue } from "./scroll-cue.js";
import { ConsoleHero, ConsoleTile, FeatureHero } from "./tiles.js";
import { EmptyState, SectionHead } from "./ui.js";

/**
 * Inicio, como el Apple TV (Fernando, 31 oct 2026, dirección B «A continuación»; D4-B, 10 nov 2026): arriba, lo enfocado a
 * pantalla completa —su arte lo pone el fondo— con su porqué, su logo, su dato y sus botones; abajo, las filas de lo tuyo:
 * «A continuación» (tarjetas anchas con su avance: juegos, películas y series juntos, una vez cada cosa; P4, 10 nov 2026: ya
 * no hay «Seguir viendo» aparte, repetía lo mismo), «Mi lista» (portadas) y Tus consolas. Lo de arriba
 * sigue al foco en todas las filas (un episodio, una película de Mi lista, una consola con sus juegos y el último que
 * jugaste) y se queda quieto bajo la barra: al bajar, las filas suben y la enfocada queda justo debajo de lo de arriba, con
 * la siguiente asomando. El foco se mueve por filas (↑↓ recuerdan dónde ibas en cada una; ← → dentro de la fila); LT/RT
 * saltan de fila; B vuelve a la primera tarjeta.
 *
 * Callbacks: onFocus(target) al cambiar de pieza; onPick(target) al tocarla con el dedo o el ratón;
 * onAction(action, target) para los botones de arriba. target = { kind, item?, console?, list? }.
 */
/** Sin nada jugado todavía: el vacío del sistema (EmptyState, C4) con su primer paso. Con juegos, invita a Juegos; si los
 * ocultaste todos, a mostrarlos; sin ningún juego, a revisar qué falta (antes decía «Aún no encontré juegos» con 18 ocultos).
 * Dice qué vas a tener aquí, sin culpar. Con el mando, A (lo enfocado); con el dedo o el mouse, su botón. */
export function emptyFeature(hasGames, hidden = 0, { glyph = null, onPress = null } = {}) {
  const [title, detail, step] = hasGames ? ["Aquí sigues donde te quedaste", "Lo que abras aparece aquí, listo para seguir.", "Ir a Juegos"]
    : hidden > 0 ? [`Tienes ${hidden} juego${hidden === 1 ? "" : "s"} oculto${hidden === 1 ? "" : "s"}`, "Muéstralos y vuelven a tus consolas.", "Mostrarlos"]
      : ["Aquí van a estar tus juegos", "Te digo qué revisar: carpetas de juegos, Steam y emuladores.", "Qué revisar"];
  const node = EmptyState({ icon: hasGames || hidden > 0 ? "gamepad" : "folder", title, text: detail, className: "home__empty",
    action: { label: step, glyph, onPress } });
  node.dataset.focusId = "feature";
  return node;
}

/** Las filas del Inicio, de arriba abajo: la clave es el prefijo de su foco («card:3», «mine:0»…). */
const ROWS = [
  { key: "card", track: "home__track--upnext" },
  { key: "saga", track: "home__track--saga", row: "home__saga", icon: "movie" }, // EN6 · SG-B: la saga, si le faltan 1 o 2 (sin caja desde el 6 dic 2026)
  // Entre dos entradas especiales siempre va otra fila (Fernando, 4 dic 2026: «que no haya 2 entradas tuyas una tras otra»;
  // el iPhone pone el Top 10, que el Inicio de la TV no tiene: aquí va Mi lista).
  { key: "mine", track: "home__track--posters", icon: "list" },
  { key: "moment", track: "home__track--moment", row: "home__moment", icon: "movie", frame: true, keepsake: true, frameClass: "home__moment-frame" }, // MO-A: un momento
  { key: "console", track: "home__track--consoles", row: "home__consoles", icon: "gamepad" },
];

/** SG-B: lo que dice A en cualquier parte de la saga (pone la que sigue). */
export const SAGA_PLAY = "Ver la que sigue";

/** Lo que vive en la barra de arriba pero se alcanza desde el Inicio con ↑ (Buscar, Alexa, los controles). */
const BAR = ["search", "alexa", "pads"];

export function createHome({ onFocus, onPick, onAction, outside = () => [] }) {
  const hero = h("div", { class: "home__hero" });
  const rows = ROWS.map(({ key, track: trackClass, row: rowClass, frame: framed, keepsake, frameClass }) => {
    const head = h("div", { class: "home__row-head" });
    const track = h("div", { class: ["home__track", trackClass], role: "group" });
    const viewport = h("div", { class: ["home__viewport", `home__viewport--${key}`] }, track);
    // El momento (MO-A) va dentro de su marco (art-frame; el momento, de recuerdo), con su título adentro.
    const frame = framed ? ArtFrame([head, viewport], { keepsake, className: frameClass }) : null;
    const row = h("div", { class: ["home__row", rowClass], hidden: true, "data-row": key }, ...(frame ? [frame] : [head, viewport]));
    // Con el dedo, como en el celular: las filas se deslizan de lado bajo el dedo.
    dragScroll(viewport, track, { axis: "x", onScroll: (s) => edges(viewport, track, s) });
    return { key, head, track, viewport, row, frame };
  });
  const rowOf = Object.fromEntries(rows.map((r) => [r.key, r]));
  // F0 del motor fresco: la saga y el momento cuentan como mostrados cuando la mitad de su fila está en pantalla (sin sondear).
  const showing = { saga: [], moment: [] };
  const onScreen = typeof IntersectionObserver === "function" ? new IntersectionObserver((seen) => {
    for (const e of seen) if (e.isIntersecting && showing[e.target.dataset.row]?.length) impressions.shown(e.target.dataset.row, showing[e.target.dataset.row]);
  }, { threshold: .5 }) : null;
  ["saga", "moment"].forEach((key) => onScreen?.observe(rowOf[key].row));
  const scroller = h("div", { class: "home__scroll" }, ...rows.map((r) => r.row));
  const box = h("div", { class: "home__rows" }, scroller);
  // IN1-A (Fernando, 26 nov 2026): en «A continuación» lo de abajo no asoma; abajo al centro, la señal de que hay más (el
  // ícono y el nombre de cada fila de abajo: «Mi lista», «Tus consolas»). Un clic o un toque bajan a la fila siguiente.
  const cue = ScrollCue({ className: "home__cue", onPress: () => { const to = rowStep(1); if (to) focus(to); } });
  const el = h("section", { class: "home", hidden: true, "aria-label": "Inicio" }, box, hero, cue.el);
  // Lo de arriba llena la pantalla hasta la fila enfocada; de la siguiente asoma su título. El alto se mide aquí (cambia con
  // la ventana y con el tamaño del texto).
  // También lo de arriba: un logo o una letra que llegan tarde lo hacen más alto, y no debe quedar cortado bajo la barra.
  const watch = new ResizeObserver(() => fit());
  [el, ...rows.map((r) => r.row)].forEach((node) => watch.observe(node));
  let watchedStage = null;
  // Arrastrar hacia arriba con el dedo sube las filas (como el celular).
  let pageFrom = 0;
  dragArea(box, {
    onStart: () => { pageFrom = Number(scroller.dataset.shift || 0); scroller.style.transition = "none"; },
    onMove: (d) => setShift(pageFrom - d),
    onEnd: () => { scroller.style.transition = ""; },
  });

  let model = null;
  let targets = new Map(); // focus id -> target
  let focusId = "card:0";
  const memory = {}; // fila -> el último que enfocaste en ella (↑↓ vuelven ahí)
  let introduced = false;
  let options = { runningId: null, glyphs: {}, airing: {}, mylistEdit: null, decide: null };
  let staged; // qué enseña arriba ahora (su identidad)
  let hiddenCount = 0;
  // Al recorrer rápido una fila solo se mueve el foco; lo de arriba cambia cuando te detienes.
  const stageWait = settler({ quick: 0, held: 240 });
  let stageTimer;

  /** Qué es lo enfocado (no dónde está): un título, un juego o una consola. */
  const identity = (t) => (t?.item?.id ?? (t?.console ? `console:${t.console.id ?? t.console.system ?? t.console.name}` : t?.kind === "decide" ? "decide" : null));
  const topId = () => (targets.has("card:0") ? "card:0" : "feature");
  /** La fila de un foco: «feature» (la invitación) y la barra de arriba cuentan como la primera. */
  const rowKey = (id) => (ROWS.some((r) => id.startsWith(`${r.key}:`)) ? id.split(":")[0] : "card");
  const visibleRows = () => rows.filter((r) => !r.row.hidden);

  function render(libraryRows, { runningId = null, glyphs = {}, hidden = 0, airing = {}, offline = false, mylist = [], mylistEdit = null,
    decide = null, saga = null, moment = currentMoment() } = {}) {
    options = { runningId, glyphs, airing: airing || {}, mylistEdit, decide };
    hiddenCount = hidden;
    staged = undefined; // se vuelve a pintar con los datos nuevos
    // Al recargar (volver de un juego, deshacer), lo enfocado puede cambiar de lugar: el foco lo sigue
    // a él, no a la posición (antes quedaba sobre otro juego y Y abría el menú equivocado).
    const keep = identity(targets.get(focusId));
    const keepRow = rowKey(focusId);
    model = buildHome(libraryRows, { runningId, offline, mylist });
    targets = new Map();
    const pick = (id) => () => onPick?.(targets.get(id), id);

    // Fuera del Inicio pero alcanzable navegando: Buscar, arriba (↑ desde lo de arriba).
    targets.set("search", { kind: "search" });
    targets.set("alexa", { kind: "alexa" });
    targets.set("pads", { kind: "pads" }); // IN2-A: los controles, junto a la hora

    // «A continuación»: lo que te toca primero (lo abierto, lo que dejaste a medias) y luego lo demás.
    const queue = model.feature ? [model.feature, ...model.cards] : [];
    if (!queue.length) {
      targets.set("feature", { kind: "empty", setup: !model.consoles.length && !hidden, unhide: !model.consoles.length && hidden > 0 });
    }
    // Sin el próximo estreno a la derecha (Fernando, 2 nov: quitarlo; los estrenos viven en Para ti y en el calendario).
    // «Decide por mí» ya no va en «A continuación» (Fernando, 24 nov 2026: «no debería estar en la continuación»; al darle →
    // la fila bajaba un poco porque la puerta medía otro alto). Su puerta es la fila «¿No sabes qué ver?» de Películas y series.
    const entries = queue;
    fill(rowOf.card, queue.length > 0 && SectionHead("A continuación", { className: "home__upnext-head" }), entries.map((item, i) => {
      if (item.door) {
        targets.set(`card:${i}`, { kind: "decide", door: item.door });
        return DecideDoor(item.door, { focusId: `card:${i}`, onPress: pick(`card:${i}`) });
      }
      targets.set(`card:${i}`, { kind: "item", item });
      // Sin nombre debajo: lo enfocado ya lo dice arriba, en grande (como la fila de arriba del Apple TV). El logo va sobre su escena.
      const card = Card(item, { wide: true, onPress: pick(`card:${i}`) });
      card.dataset.focusId = `card:${i}`;
      return card;
    }));
    // Listo antes de abrir: el fondo de cada tarjeta (lo usan la pantalla de carga y la ficha) se pide de una vez.
    queue.forEach((item) => { const src = item.hero || item.image; if (src) new Image().src = src; });
    // Y los logos de «A continuación» y «Mi lista»: arriba se veía el nombre chiquito un buen rato hasta que llegaba (24 nov 2026).
    [...queue, ...model.mylist].forEach((item) => { if (item.extra?.logo) new Image().src = item.extra.logo; });
    // La saga y el momento también (4 dic 2026: lo de arriba de «Tu infancia» salía vacío mientras bajaban su fondo y su logo).
    const ahead = [...(saga ? sagaParts(saga) : []), ...(moment ? momentItems(moment) : [])];
    ahead.forEach((item) => { for (const src of [item.hero, item.extra?.logo]) if (src) new Image().src = src; });

    // EN6 · SG-B «Para terminar» (4 dic 2026, `SagaMosaic` del iPhone): todas las partes lado a lado, unidas por la línea de
    // lo que llevas (6 dic 2026: sin caja). A pone la que sigue, enfoques la parte que enfoques (`play`); X abre la ficha de la enfocada.
    const parts = saga ? sagaParts(saga) : [];
    showing.saga = parts.map((p) => p.meta_id);
    const following = parts.find((p) => p.saga.next);
    fill(rowOf.saga, parts.length > 0 && SagaHead(saga), parts.map((item, i) => {
      targets.set(`saga:${i}`, { kind: "item", item, play: following });
      const card = SagaPart(item, { onPress: pick(`saga:${i}`) });
      card.dataset.focusId = `saga:${i}`;
      return card;
    }));

    // MO-A (3 dic 2026, `HomeMoment` del iPhone): un momento a la vez, dentro de su marco de recuerdo con los colores de su
    // primera película. Sus películas en póster con su nombre y su año; A las pone, como cualquier película del Inicio.
    // Sin Mi lista entre los dos y con la saga a la vista, el momento baja después de Tus consolas (nunca dos entradas
    // especiales juntas).
    placeMoment(!parts.length || model.mylist.length > 0 || !model.consoles.length);
    const moments = moment ? momentItems(moment) : [];
    // Con sus títulos va el momento mismo («moment:<id>»): así el motor sabe cuál se vio y no lo repite en 14 días.
    showing.moment = moments.length ? [...moments.map((m) => m.meta_id), `moment:${moment.id}`] : [];
    if (moment) setFrameArt(rowOf.moment.frame, momentArt(moment));
    fill(rowOf.moment, moments.length > 0 && MomentHead(moment), moments.map((item, i) => {
      targets.set(`moment:${i}`, { kind: "item", item });
      const card = PosterWithName(item, { onPress: pick(`moment:${i}`) });
      card.dataset.focusId = `moment:${i}`;
      return card;
    }));

    // Lo tuyo de películas y series (D4-B): las mismas portadas de Películas y series; el nombre lo dice lo de arriba.
    for (const [key, title, items, extra] of [["mine", "Mi lista", model.mylist, { list: mylistEdit }]]) {
      fill(rowOf[key], items.length > 0 && SectionHead(title), items.map((item, i) => {
        targets.set(`${key}:${i}`, { kind: "item", item, ...extra });
        const card = Card(item, { onPress: pick(`${key}:${i}`) });
        card.dataset.focusId = `${key}:${i}`;
        return card;
      }));
    }

    // Una sección, como en el iPhone (Fernando, 1 nov 2026): el rótulo con su ícono y su línea marca que de aquí para abajo
    // son tus juegos y no lo que sigue viendo; a la derecha, cuántos juegos hay.
    model.consoles.forEach((c, i) => targets.set(`console:${i}`, { kind: "console", console: c }));
    fill(rowOf.console, model.consoles.length > 0 && SectionHead("Tus consolas", {
      level: "section", icon: "gamepad", meta: `${model.games} ${model.games === 1 ? "juego" : "juegos"}`,
    }), model.consoles.map((c, i) => ConsoleTile(c, { focusId: `console:${i}`, index: i, onPress: pick(`console:${i}`) })));

    if (keep && identity(targets.get(focusId)) !== keep) {
      const same = [...targets].find(([, t]) => identity(t) === keep);
      if (same) focusId = same[0];
    }
    if (!targets.has(focusId)) {
      // Su fila sigue ahí (se acortó): el último de ella; si no, arriba.
      const inRow = [...targets.keys()].filter((id) => id.startsWith(`${keepRow}:`));
      focusId = inRow.at(-1) ?? topId();
    }
    for (const key of Object.keys(memory)) if (!targets.has(memory[key])) delete memory[key];
    renderCue();
    if (!introduced) { // entrada: lo de arriba y las filas una tras otra
      introduced = true;
      el.classList.add("home--intro");
      setTimeout(() => el.classList.remove("home--intro"), 1400);
      cue.hop();
    }
    paint();
    fit();
  }

  /** El momento va antes de Tus consolas (`early`) o al final; las filas (y su orden para ↑↓) lo siguen. */
  function placeMoment(early) {
    const row = rowOf.moment;
    rows.splice(rows.indexOf(row), 1);
    const at = early ? rows.indexOf(rowOf.console) : rows.length;
    rows.splice(at, 0, row);
    scroller.insertBefore(row.row, early ? rowOf.console.row : null);
  }

  /** La señal de abajo: lo que hay debajo de la primera fila, con su ícono. */
  function renderCue() {
    cue.set(visibleRows().slice(1).filter((r) => titles[r.key]).map((r) => ({ label: titles[r.key], icon: ROWS.find((row) => row.key === r.key).icon })));
  }

  /** Una fila con su título y sus piezas; sin piezas, no se ve. */
  const titles = {};
  function fill(row, head, pieces) {
    titles[row.key] = head ? head.querySelector("h2, h3, .section-head__title")?.textContent ?? "" : "";
    mount(row.head, head);
    mount(row.track, pieces);
    row.row.hidden = !pieces.length;
  }

  function queueStage() {
    clearTimeout(stageTimer);
    const wait = stageWait();
    if (wait) stageTimer = setTimeout(renderStage, wait);
    else renderStage();
  }

  /** De qué habla lo de arriba: lo enfocado; en la barra (Buscar, Alexa), lo último que enfocaste en las filas. */
  function stageTarget() {
    if (BAR.includes(focusId)) return targets.get(memory.last && targets.has(memory.last) ? memory.last : topId());
    return targets.get(focusId);
  }

  /** Arriba: lo enfocado de cualquier fila (D4-B: también una consola). Sin nada, la invitación a empezar. */
  function renderStage() {
    const target = stageTarget();
    const key = target?.kind === "item" || target?.kind === "console" ? identity(target) : target?.kind === "decide" ? "decide" : "feature";
    if (staged === key && hero.firstChild) return;
    staged = key;
    const id = [...targets].find(([, t]) => t === target)?.[0] ?? focusId;
    const act = (action) => onAction?.(action, targets.get(id));
    let stage;
    if (target?.kind === "item") {
      const imdb = target.item.extra?.meta_id ?? target.item.meta_id;
      const airing = imdb && options.airing[imdb];
      stage = FeatureHero(target.item, { runningId: options.runningId, glyphs: options.glyphs, onAction: act,
        primary: target.play ? SAGA_PLAY : null,
        reason: airing ? (airing === "Desde la madrugada" ? "Nuevo hoy" : `Sale hoy · ${airing}`) : null });
    } else if (target?.kind === "console") {
      stage = ConsoleHero(target.console, { glyphs: options.glyphs, onAction: act });
    } else if (target?.kind === "decide") {
      stage = DecideDoorHero(target.door, { glyphs: options.glyphs, onAction: act });
    } else {
      stage = emptyFeature(model.consoles.length > 0, hiddenCount, { glyph: options.glyphs.select, onPress: () => act("select") });
    }
    mount(hero, stage);
    if (watchedStage) watch.unobserve(watchedStage);
    watchedStage = stage;
    watch.observe(stage);
    markFocused(); // la invitación nace sin foco: se lo ponemos (paint() ya pasó si lo de arriba esperó su turno)
    hero.classList.remove("home__hero--swap");
    void hero.offsetWidth;
    hero.classList.add("home__hero--swap"); // lo nuevo entra con un fundido
    fit();
  }

  const room = () => box.clientHeight; // lo que va de la barra al pie (home.css · .home__rows)
  /** Lo que ocupa la señal de abajo, con su aire (home.css · --home-cue-room). */
  const cueRoom = () => {
    const rem = parseFloat(getComputedStyle(document.documentElement).fontSize) || 16;
    return (parseFloat(getComputedStyle(el).getPropertyValue("--home-cue-room")) || 0) * rem;
  };

  /**
   * Alto de lo de arriba: la pantalla menos la fila enfocada y lo que asoma de la siguiente (su título y la orilla de arriba de
   * sus piezas, que se desvanece: así se ve que hay más abajo sin decirlo, como «Seguir viendo» en el iPhone). Nunca menos de
   * lo que mide su contenido: si no cabe, cede lo que asoma, no se corta arriba bajo la barra.
   */
  function fit() {
    if (el.hidden || !el.clientHeight) return;
    const shown = visibleRows();
    const at = Math.max(0, shown.findIndex((r) => r.key === rowKey(focusId)));
    const row = shown[at];
    const next = shown[at + 1];
    const gap = parseFloat(getComputedStyle(scroller).rowGap) || 0;
    const rem = parseFloat(getComputedStyle(document.documentElement).fontSize) || 16;
    const peek = (parseFloat(getComputedStyle(el).getPropertyValue("--home-peek")) || 0) * rem;
    const lead = next ? next.track.getBoundingClientRect().top - next.row.getBoundingClientRect().top : 0;
    // IN1-A: en la primera fila, lo de abajo no asoma: en su lugar, la señal (y su aire).
    const below = (row ? row.row.offsetHeight : 0) + (next ? (at === 0 ? cueRoom() : gap + lead + peek) : 0);
    const content = hero.firstElementChild ? hero.firstElementChild.offsetHeight + parseFloat(getComputedStyle(hero).paddingBottom || 0) : 0;
    const stage = Math.max(content, Math.min(room(), Math.max(12 * rem, room() - below)));
    el.style.setProperty("--home-stage", `${Math.round(stage)}px`);
    // Fracciones de píxel no mueven las filas: se medían a media animación de la pieza que crece al enfocarse y, al moverte en
    // «Seguir viendo», todo subía y bajaba 0.36 px con su transición, y la letra temblaba (Fernando, 2 dic 2026).
    const shift = (row ? row.row.offsetTop : 0) - stage;
    if (Math.abs(shift - Number(scroller.dataset.shift || 0)) < 2) return setShift(Number(scroller.dataset.shift || 0));
    setShift(shift);
  }

  /** Cuánto suben las filas: la enfocada queda justo debajo de lo de arriba (negativo: bajan para dejarle su lugar). */
  function setShift(shift) {
    const last = visibleRows().at(-1);
    const stage = parseFloat(el.style.getPropertyValue("--home-stage")) || 0;
    const max = last ? Math.max(-stage, last.row.offsetTop + last.row.offsetHeight - room()) : 0;
    const s = Math.round(Math.max(-stage, Math.min(max, shift)));
    scroller.dataset.shift = String(s);
    scroller.style.transform = `translateY(${-s}px)`;
    // Lo que se desvanece abajo lo dice lo que de verdad queda cortado, no la fila enfocada: con el dedo las filas suben sin
    // mover el foco, y las consolas se quedaban en su asomo desvanecido aunque ya estuvieran enteras a la vista (13 nov 2026).
    const cut = (r) => !!r && r.row.offsetTop + r.row.offsetHeight - s > room() + 1;
    // IN1-A: mientras la fila de abajo no llega a la vista (está donde va la señal), no se ve y la señal sí. Con el dedo, al
    // subir las filas, la de abajo aparece y la señal se va.
    const second = visibleRows()[1];
    const tucked = !!second && second.row.offsetTop - s > room() - cueRoom() - 1;
    el.classList.toggle("home--cue", tucked);
    cue.el.hidden = !tucked || !cue.el.firstChild;
    box.classList.toggle("home__rows--more", cut(last));
    el.classList.toggle("home--peek", cut(rowOf.console?.row.hidden ? null : rowOf.console));
    el.classList.toggle("home--scrolled", rowKey(focusId) !== "card");
  }

  /** Marca el foco. También cuando la invitación se monta después (renderStage): si no, quedaba sin foco. */
  function markFocused() {
    for (const node of [...el.querySelectorAll("[data-focus-id]"), ...outside()]) {
      const focused = node.dataset.focusId === focusId;
      node.classList.toggle("is-focused", focused);
      if (focused) node.setAttribute("aria-current", "true");
      else node.removeAttribute("aria-current");
    }
  }

  /** Marca el foco, mantiene lo enfocado a la vista en su fila y cambia lo de arriba. */
  function paint() {
    if (targets.has(focusId) && !BAR.includes(focusId)) {
      memory[rowKey(focusId)] = focusId;
      memory.last = focusId;
    }
    queueStage();
    markFocused();
    el.dataset.zone = rowKey(focusId);
    for (const r of rows) keepVisible(r.viewport, r.track);
    fit();
    onFocus?.(targets.get(focusId));
  }

  /** Lo enfocado de una fila siempre entero a la vista (crece al enfocarse: se cuenta lo que crece). */
  function keepVisible(viewport, track) {
    const node = track.querySelector(`[data-focus-id="${focusId}"]`);
    // Sin el foco en esta fila, igual se dice si hay más a la derecha (Fernando, 4 nov: las consolas no se desvanecían
    // porque el borde solo se calculaba en la fila enfocada).
    if (!node) return edges(viewport, track, Number(track.dataset.shift || 0));
    const room = track.clientWidth;
    const grow = node.offsetWidth * .1;
    const left = node.offsetLeft - grow;
    const right = node.offsetLeft + node.offsetWidth + grow;
    const shift = Number(track.dataset.shift || 0);
    let next = shift;
    if (right - shift > room) next = right - room;
    if (left - shift < 0) next = Math.max(0, left);
    track.dataset.shift = String(next);
    track.style.transform = `translateX(${-next}px)`;
    edges(viewport, track, next);
  }

  /** ¿Hay piezas fuera de la vista? El borde se desvanece y asoma la siguiente (si no, no se sabe). */
  function edges(viewport, track, shift) {
    const room = track.clientWidth;
    viewport.classList.toggle("home__viewport--more", track.scrollWidth - shift - room > 4);
    viewport.classList.toggle("home__viewport--before", shift > 4);
  }

  function focus(id) {
    if (!targets.has(id) || id === focusId) return false;
    focusId = id;
    paint();
    return true;
  }

  /** La fila de arriba o de abajo (con piezas), en la pieza que tenías en ella. */
  function rowStep(step) {
    const shown = visibleRows();
    const at = shown.findIndex((r) => r.key === rowKey(focusId));
    const to = shown[at + step];
    if (!to) return null;
    return memory[to.key] && targets.has(memory[to.key]) ? memory[to.key] : `${to.key}:0`;
  }

  /** Mueve el foco; devuelve true si se movió, "edge" si no hay nada hacia allá. */
  function handle(action) {
    const dirs = { up: "up", down: "down", left: "left", right: "right" };
    if (dirs[action]) {
      const bar = outside().filter((node) => !node.hidden).map((node) => {
        const r = node.getBoundingClientRect();
        return { id: node.dataset.focusId, x: r.left, y: r.top, w: r.width, h: r.height };
      });
      // La barra de arriba es su propia fila: ← → van de Buscar a Alexa (no a la tarjeta más cercana).
      const onBar = bar.some((p) => p.id === focusId);
      if (!onBar && (action === "up" || action === "down")) {
        // Entre filas, por fila (no por la pieza más cercana): ↑ desde una consola vuelve a Mi lista donde ibas.
        const to = rowStep(action === "down" ? 1 : -1);
        if (to) return focus(to);
        if (action === "down") return "edge";
      }
      if (!onBar && (action === "left" || action === "right")) {
        const [key, n] = focusId.split(":");
        if (n === undefined) return "edge";
        const to = `${key}:${Number(n) + (action === "right" ? 1 : -1)}`;
        return targets.has(to) ? focus(to) : "edge";
      }
      const pieces = onBar && (action === "left" || action === "right") ? bar : [...measureFocusables(rowOf.card.row), ...measureFocusables(hero), ...bar];
      if (onBar && action === "down") return focus(memory.card && targets.has(memory.card) ? memory.card : topId());
      const next = nextFocus(pieces, focusId, dirs[action]);
      return next ? focus(next) : "edge";
    }
    if (action === "pageleft" || action === "pageright") {
      const to = rowStep(action === "pageright" ? 1 : -1);
      return to ? focus(to) : "edge";
    }
    if (action === "back") return focusId === topId() ? "edge" : focus(topId());
    return false;
  }

  /** Ya no hay más hacia allá: lo enfocado se empuja un poco (con teclado no se notaba nada). */
  function bump(direction) {
    const node = el.querySelector(`[data-focus-id="${focusId}"]`);
    if (!node || !["left", "right", "up", "down"].includes(direction)) return;
    const prefix = node.classList.contains("card") ? "card" : "tile";
    const cls = `${prefix}--bump-${direction}`;
    node.classList.remove(`${prefix}--bump-left`, `${prefix}--bump-right`, "tile--bump-up", "tile--bump-down");
    void node.offsetWidth;
    node.classList.add(cls);
    node.addEventListener("animationend", () => node.classList.remove(cls), { once: true });
  }

  return {
    el, render, handle, focus, bump,
    show: () => {
      el.hidden = false;
      requestAnimationFrame(fit);
      cue.hop(); // la señal vuelve a brincar cada vez que entras al Inicio (no cada vez que el foco regresa a la fila)
      for (const node of outside()) node.classList.toggle("is-focused", node.dataset.focusId === focusId);
    },
    hide: () => { // Buscar y Alexa viven en la barra de arriba: fuera del Inicio no quedan marcados
      el.hidden = true;
      for (const node of outside()) { node.classList.remove("is-focused"); node.removeAttribute("aria-current"); }
    },
    get current() { return targets.get(focusId) ?? null; },
    get focusId() { return focusId; },
    get visible() { return !el.hidden; },
    get hasConsoles() { return (model?.consoles.length ?? 0) > 0; },
    /** IN1-A: la señal de abajo está a la vista (ya dice qué sigue: el pie no repite «LT RT»). */
    get cueShown() { return !cue.el.hidden; },
    /** El nombre de la fila a la que lleva RT desde aquí (el pie lo dice si la señal no está a la vista); null si no hay más abajo. */
    get nextRow() {
      const shown = visibleRows();
      const to = shown[shown.findIndex((r) => r.key === rowKey(focusId)) + 1];
      return to ? titles[to.key] || null : null;
    },
  };
}

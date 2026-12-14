import { api } from "../core/api.js";
import { h, hideAfterExit, markGridEdge, mount, svg } from "../core/dom.js";
import { ICONS } from "../core/icons.js";
import { motion } from "../core/motion.js";
import { ERASE_WORD, typingGlyphs } from "../core/input.js";
import { nextFocus } from "../core/spatial.js";
import { dictationBase, dictationProblem } from "../core/keyboard.js";
import { storage } from "../core/storage.js";
import { sized } from "../core/images.js";
import { isWatchable } from "../core/library.js";
import { withoutKind } from "../core/format.js";
import { SYSTEMS, systemOf } from "../core/home.js";
import { Card, isStandInArt } from "./card.js";
import { createKeyboard } from "./keyboard.js";
import { EmptyState, ErrorState, Pill, SectionHead } from "./ui.js";

/** El nombre de un grupo de resultados: un encabezado de subsección como el de cualquier fila (blanco, sin porqué). */
const groupHead = (name) => {
  const head = SectionHead(name, { className: "search__group" });
  head.setAttribute("aria-hidden", "true"); // cada portada ya dice qué es
  return head;
};

/**
 * Buscar juegos, películas y series con el mando, sin sufrir con títulos largos:
 *   · tus juegos y apps aparecen al instante (se buscan aquí, en tu biblioteca);
 *   · resultados vivos desde la 2ª letra (Cinemeta tolera errores: "ofice" -> The Office),
 *     agrupados: Tus juegos, Películas, Series;
 *   · T7 (revisión del 10 nov): a la izquierda el campo y un teclado compacto (P4: alfabético, de 7 columnas); a la
 *     derecha los resultados en vivo, en la misma cuadrícula de portadas que una lista (mismo tamaño y mismo foco).
 *     A escribe, X borra, Y espacio, B vuelve, → desde la orilla del teclado (o RT) a los resultados y ← de vuelta; con la
 *     caja vacía, la búsqueda avanzada, tus búsquedas recientes, lo que estás viendo y tus juegos;
 *   · con un teclado físico se escribe directo;
 *   · dictado: decirlo en voz alta (reconocimiento de voz de Edge, español de México).
 */
// P4 (10 nov): compacto y en orden alfabético, 7 columnas (antes un QWERTY de 10): con el mando se llega a cualquier letra
// en menos pasos (en promedio 3.5 contra 4.6) y sin buscarla, como el teclado del Apple TV y de Netflix. Los números van
// debajo de las letras; con un teclado físico o el del iPhone se escribe directo, y con el dedo las teclas son más grandes.
const layout = (cleared, dictateGlyph = "", listening = false, goGlyph = "") => [
  [..."ABCDEFG"],
  [..."HIJKLMN"],
  [..."ÑOPQRST"],
  [..."UVWXYZ'"],
  [..."1234567"],
  [..."890-.", { key: "delete", label: "Borrar", span: 2 }],
  [{ key: "space", label: "Espacio", span: 4 }, { key: "clear", label: cleared ? "Deshacer" : "Borrar todo", span: 3, tone: "action" }],
  // Acciones claras con dedo o con mando: salir (su ícono), dictar y ver los resultados.
  // Sin tecla «<» (revisión 2, 16): repetía Esc/B, que ya están en el pie (y con el dedo, «Atrás» del pie o el borde).
  // Escuchando: la tecla se ilumina y lo dice (antes no cambiaba y no se sabía si te oía).
  [{ key: "dictate", label: listening ? "Escuchando…" : "Dictar", span: 4, icon: "mic", glyph: listening ? "" : dictateGlyph, on: listening },
    // «Buscar» enseña su atajo (RT / AvPág), como Dictar: se pulsa desde cualquier tecla, sin ir hasta abajo.
    { key: "go", label: "Buscar", span: 3, tone: "go", glyph: goGlyph }],
];
const MIN_CHARS = 2;
const MAX_CHARS = 120; // lo mismo que corta el servidor
const DEBOUNCE_MS = 260;
const RECENT_KEY = "orbital.search.recent";
const RECENT_MAX = 8;

const GROUPS = { game: "En tu consola", movie: "Películas", series: "Series", list: "Listas" };
// Una lista (un estudio como Blumhouse, un premio…) no es algo «en tu consola»: va en su propio grupo, al final.
const groupOf = (item) => (item.source === "collection" ? "list" : item.kind === "movie" || item.kind === "series" ? item.kind : "game");

/** Juegos primero, luego películas, series y listas; cada grupo en el orden de relevancia que trae. */
export function groupResults(list) {
  const order = ["game", "movie", "series", "list"];
  return [...list].map((item, i) => ({ item, i })).sort((a, b) =>
    order.indexOf(groupOf(a.item)) - order.indexOf(groupOf(b.item)) || a.i - b.i).map(({ item }) => item);
}

/**
 * ← → ↑ ↓ en las filas de la tele (M3, ronda 3). `rows`: los índices de cada fila, de arriba abajo; `centers`: el centro a lo ancho
 * de cada pieza. ← → se quedan en su fila (antes → en la orilla brincaba en diagonal a otra fila): en la última, "edge" (el golpe
 * de la orilla, como las filas de Películas y series); en la primera, ← regresa al teclado ("keys"). ↑ ↓ van a la fila de arriba
 * o de abajo, a la pieza más cercana a lo ancho; sin fila, "edge".
 */
export function rowStep(rows, at, dir, centers = []) {
  const r = rows.findIndex((row) => row.includes(at));
  if (r < 0) return null;
  if (dir === "left" || dir === "right") {
    const to = rows[r][rows[r].indexOf(at) + (dir === "right" ? 1 : -1)];
    return to ?? (dir === "left" ? "keys" : "edge");
  }
  const next = rows[r + (dir === "down" ? 1 : -1)];
  if (!next?.length) return "edge";
  const x = centers[at] ?? 0;
  const far = (i) => Math.abs((centers[i] ?? 0) - x);
  return next.reduce((best, i) => (far(i) < far(best) ? i : best), next[0]);
}

/**
 * Hasta dónde corre una fila de la tele para que la pieza enfocada (`at`, `width`, medidas desde la fila) y lo que crece (`room`,
 * el relleno de la fila) queden dentro de lo que se ve (`view`). Sin moverla si ya se ve; nunca antes del principio. Se hace a
 * mano (M1/M2, ronda 3): scrollIntoView también corría la columna de resultados, que no corre de lado, y cortaba ~35 px la primera.
 */
export function rowScroll({ scroll, at, width, room, view }) {
  const start = at - room;
  const end = at + width + room - view;
  return Math.max(0, scroll > start ? start : scroll < end ? end : scroll);
}

export function rememberSearch(recent, query) {
  const q = query.trim().toLowerCase();
  if (q.length < MIN_CHARS) return recent;
  return [q, ...recent.filter((r) => r !== q)].slice(0, RECENT_MAX);
}

/** El dato bajo un juego: el nombre corto de su consola («GameCube», «GBA»), no «Nintendo GameCube» cortado (ronda 3, C3). */
const gameLine = (item) => SYSTEMS[systemOf(item)]?.name || item.subtitle || "";

export function createSearch({ onOpen, onMore = null, onMove, onClose, onAdvanced = null, onEdge = null, localSearch = () => [], played = () => [], watching = () => [] }) {
  let picking = null; // { kind, onPick }: «Corregir ficha»
  // C6: una etiqueta visible y fija arriba del campo (la ayuda de adentro se va al escribir; la etiqueta no).
  const label = h("span", { class: "search__label", id: "search-label" }, "Buscar");
  const field = h("div", { class: "search__field", role: "textbox", "aria-labelledby": "search-label" });
  let caret = h("span", { class: "search__caret", "aria-hidden": "true" });
  const query = h("span", { class: "search__query" });
  const placeholder = h("span", { class: "search__placeholder" }, "Juego, película o serie");
  mount(field, svg(ICONS.search), query, caret, placeholder);
  const hint = h("div", { class: "search__hint", role: "status" });
  const results = h("div", { class: "search__results", role: "group" });
  // Con el dedo o la rueda, una fila de la tele también corre de lado: su orilla se funde o no (markRows). Un solo repaso por
  // cuadro (C4, ronda 3: antes corría en cada evento de scroll, ~60 por segundo mientras se deslizaba, más varios rAF sueltos) y
  // el oyente solo en la tele (syncLayout).
  const tvLayout = () => document.documentElement.dataset.layout === "tv";
  let markFrame = 0;
  const markSoon = () => { if (tvLayout()) markFrame ||= requestAnimationFrame(() => { markFrame = 0; markRows(); }); };
  const keyboard = createKeyboard({ label: "Teclado de búsqueda", onPress: (key) => press(key) });
  const keys = keyboard.el;
  // En la tele (14 dic 2026, la B «Protagonista»): detrás de los resultados, el arte de lo enfocado (o del primero que lo
  // tenga), apagado y fundido hacia el teclado; una sola imagen que cambia cuando cambia lo que se ve. En la mano no se pide.
  const art = h("img", { class: "search__art", alt: "", "aria-hidden": "true", decoding: "async" });
  art.addEventListener("load", () => art.classList.add("search__art--on"));
  art.addEventListener("error", () => art.classList.remove("search__art--on"));
  const el = h("section", { class: ["screen", "search"], hidden: true, "aria-label": "Buscar" },
    art, h("div", { class: "search__top" }, label, field, hint), keys, results);

  let text = "";
  let shownText = "";
  let editedAt = 0; // cuándo cambió lo escrito por última vez (el dictado decide si sigue o empieza de nuevo)
  let items = []; // lo que se puede enfocar en la fila: resultados o búsquedas recientes
  let focusables = [];
  let zone = "keys"; // "keys" | "results"
  let resultIndex = 0;
  let timer;
  let token = 0;
  let pending = ""; // la búsqueda que ya va en camino (no se repite al pulsar Buscar otra vez)
  let typedPhysically = false; // con teclado físico, Enter busca en vez de pulsar la tecla en pantalla
  // Escrito desde el iPhone (Fernando, 24 nov 2026: «que no me mande a las letras… directo a las opciones»): quien escribe en
  // el teléfono no usa el teclado de la TV, así que las flechas van a los resultados; y «Buscar» los espera si aún no llegan.
  let fromPhone = false;
  let goWhenReady = false;
  let listening = null;
  let shownListening = false;
  let cancelExit = () => {};

  let shownCleared = false; // la tecla «Borrar todo» dice «Deshacer» justo después de usarla
  let dictateGlyph = ""; // el botón del mando que dicta (☰, o M con teclado): se ve en la tecla
  let goGlyph = ""; // el que busca ya (RT, o AvPág con teclado): se ve en la tecla «Buscar»
  keyboard.setLayout(layout(false));
  keyboard.reset(0, 0); // la primera vez, en la «A»; después recuerda la última tecla

  function render() {
    if (text !== shownText) { shownText = text; editedAt = Date.now(); blink(); }
    markSoon(); // el foco cambió de grupo o de lugar en su fila: las orillas que se funden pueden ser otras
    el.dataset.zone = zone; // C8 (ronda 3): con el foco en los resultados el cursor no parpadea (search.css)
    query.textContent = text;
    query.scrollLeft = query.scrollWidth; // larga: se ve lo último que escribiste
    placeholder.hidden = !!text;
    const undo = !text && !!cleared;
    if (undo !== shownCleared || !!listening !== shownListening) {
      shownCleared = undo;
      shownListening = !!listening;
      keyboard.setLayout(layout(undo, dictateGlyph, shownListening, goGlyph));
    }
    keyboard.active = zone === "keys";
    focusables.forEach((node, i) => {
      node.dataset.focusId = String(i); // para moverse en la cuadrícula (nextFocus)
      const on = zone === "results" && i === resultIndex;
      node.classList.toggle("is-focused", on);
      if (on && node.classList.contains("card")) markGridEdge(node); // en la primera o la última columna crece hacia adentro
    });
    field.classList.toggle("search__field--listening", !!listening);
    paintArt();
  }

  /** El cursor parpadea unas veces después de escribir y luego se queda quieto (Orbital ligera: nada se mueve para siempre;
   *  C8, ronda 3). Un cursor nuevo vuelve a empezar su parpadeo. */
  function blink() {
    const fresh = caret.cloneNode();
    caret.replaceWith(fresh);
    caret = fresh;
  }

  /** La escena de un resultado (su arte ancho), no un póster ni el cielo de respaldo de Orbital. */
  const sceneOf = (item) => [item?.hero, item?.extra?.hero].find((url) => typeof url === "string" && url && !isStandInArt(url)) || null;
  /** El primer grupo que se ve (el de arriba de la vista): sus resultados. */
  function firstVisibleGroup() {
    const set = [...results.querySelectorAll(".search__set")].find((node) => node.offsetTop + node.offsetHeight > results.scrollTop + 1);
    return set ? focusables.map((node, i) => (set.contains(node) ? items[i] : null)).filter(Boolean) : [];
  }
  /** El arte de atrás (en la tele): el de lo enfocado en los resultados; en el teclado, el del primero con escena del primer
   *  grupo que se ve, o el cielo (C9, ronda 3: antes la escena de una película detrás de «En tu consola»). */
  function paintArt() {
    if (!tvLayout()) return;
    const focused = zone === "results" ? items[resultIndex] : null;
    const url = focused ? sceneOf(focused) : sceneOf(firstVisibleGroup().find(sceneOf));
    const src = url ? sized(url, 1280) : "";
    if (src === (art.dataset.src || "")) return;
    art.dataset.src = src;
    art.classList.remove("search__art--on"); // la nueva entra fundida cuando llega
    if (src) art.src = src;
    else art.removeAttribute("src");
  }

  /** Lo enfocado a la vista. En la tele, a mano y sin scrollIntoView (M1/M2, ronda 3: scrollIntoView también movía la columna
   *  entera, que no corre de lado, y la primera portada quedaba cortada ~35 px): su fila corre de lado hasta que la portada y lo
   *  que crece quedan dentro, y los resultados suben hasta que su grupo queda arriba, entero: lo de arriba sale completo, nunca un
   *  póster cortado a media altura con su nombre debajo (V1). Abajo asoma la franja de arriba de la fila siguiente, fundida. */
  function keepInView(smooth = true) {
    const node = zone === "results" ? focusables[resultIndex] : null;
    if (!node) return;
    if (!tvLayout()) { node.scrollIntoView({ inline: "nearest", behavior: smooth ? motion() : "auto", block: "nearest" }); return; }
    const behavior = smooth ? motion() : "auto";
    const row = node.closest(".search__set-cards.card-grid");
    if (row) {
      const left = rowScroll({ scroll: row.scrollLeft, at: node.offsetLeft, width: node.offsetWidth,
        room: parseFloat(getComputedStyle(row).paddingLeft) || 0, view: row.clientWidth });
      if (Math.abs(left - row.scrollLeft) > 1) row.scrollTo({ left, behavior });
    }
    const set = node.closest(".search__set");
    const sets = [...results.querySelectorAll(".search__set")];
    if (set && sets.length) {
      // La última fila también puede subir hasta arriba: el aire que le falta va abajo (--tail-room).
      const first = sets[0];
      const last = sets.at(-1);
      const tail = results.clientHeight - (parseFloat(getComputedStyle(results).paddingTop) || 0) - last.offsetHeight;
      results.style.setProperty("--tail-room", `${Math.max(0, Math.round(tail))}px`);
      const top = set.offsetTop - first.offsetTop;
      if (Math.abs(top - results.scrollTop) > 1) results.scrollTo({ top, behavior });
    }
    markSoon();
  }

  /** En la tele cada grupo es una fila que corre de lado: sus orillas se funden si quedan más fuera de la vista; lo que subió se
   *  desvanece arriba. Se lee todo y luego se escribe. */
  function markRows() {
    if (!tvLayout()) return;
    const rows = [...results.querySelectorAll(".search__set-cards.card-grid")];
    const marks = rows.map((row) => [row.scrollLeft + row.clientWidth < row.scrollWidth - 2, row.scrollLeft > 2]);
    // La portada que asoma en una orilla dice que hay más, pero su nombre no se enseña a medias (ronda 3: «Th / 20» cortado en
    // el fundido): solo el pie de las que se ven enteras.
    const clipped = rows.map((row) => [...row.children].map((card) => {
      const x = card.offsetLeft - row.scrollLeft;
      return x < 0 || x + card.offsetWidth > row.clientWidth;
    }));
    results.classList.toggle("search__results--scrolled", results.scrollTop > 2);
    rows.forEach((row, i) => {
      row.classList.toggle("search__set-cards--more", marks[i][0]);
      row.classList.toggle("search__set-cards--less", marks[i][1]);
      [...row.children].forEach((card, j) => card.classList.toggle("search__clipped", clipped[i][j]));
    });
  }

  /** El modo de pantalla (la tele o la mano): el oyente del scroll solo en la tele; al cambiar, lo enfocado vuelve a la vista y
   *  el arte se vuelve a pintar (M4, ronda 3: antes el foco quedaba fuera de la vista con la forma del otro modo). */
  function syncLayout() {
    if (tvLayout()) results.addEventListener("scroll", markSoon, { capture: true, passive: true });
    else {
      results.removeEventListener("scroll", markSoon, { capture: true });
      results.classList.remove("search__results--scrolled");
      results.style.removeProperty("--tail-room");
    }
  }
  addEventListener("layoutchange", () => {
    syncLayout();
    if (el.hidden) return;
    delete art.dataset.src; // en la tele se vuelve a pedir; en la mano no se ve
    for (const row of results.querySelectorAll(".search__set-cards")) row.scrollLeft = 0;
    results.scrollTop = 0;
    render();
    requestAnimationFrame(() => keepInView(false));
  });
  // La ventana cambió de tamaño (el modo nuevo termina de acomodarse en el cuadro siguiente): lo enfocado, otra vez a la vista.
  addEventListener("resize", () => { if (!el.hidden && zone === "results") requestAnimationFrame(() => keepInView(false)); });

  function setHint(message) {
    hint.textContent = message;
  }

  /** Resultados con encabezado por grupo (los encabezados no se enfocan). Buscando: al final, el lugar de las películas y
   * series con portadas vacías que brillan, y la raya del campo barre: se ve que algo va en camino. */
  function showResults(list, { searching = false } = {}) {
    el.classList.toggle("search--searching", searching);
    items = groupResults(list);
    focusables = [];
    // Cada grupo con su nombre ENCIMA de sus portadas, derecho (antes girado 90° entre las portadas).
    const sets = [];
    items.forEach((item, i) => {
      if (!sets.length || sets.at(-1).group !== groupOf(item)) sets.push({ group: groupOf(item), cards: [] });
      // En «Películas» y «Series» el pie no repite lo que ya dice el grupo: solo el año (antes «Película …» recortado); un juego
      // dice su consola con su nombre corto («GameCube», no «Nintendo…», C3).
      const group = groupOf(item);
      const shown = group === "movie" || group === "series" ? { ...item, subtitle: withoutKind(item.subtitle) }
        : group === "game" ? { ...item, subtitle: gameLine(item) } : item;
      // Clic derecho o dedo sostenido: sus Opciones, lo mismo que Y (como en toda cuadrícula de portadas).
      const card = Card(shown, { caption: true, onPress: () => { zone = "results"; resultIndex = i; open(); },
        onMore: hasMore(item) ? () => { zone = "results"; resultIndex = i; render(); more(); } : null });
      focusables.push(card);
      sets.at(-1).cards.push(card);
    });
    mount(results, sets.map((s) => h("div", { class: "search__set" },
      groupHead(GROUPS[s.group]), h("div", { class: ["search__set-cards", "card-grid"] }, s.cards))),
    searching && h("div", { class: ["search__set", "search__set--ghost"], "aria-hidden": "true" },
      groupHead(picking?.kind === "series" ? "Series" : picking?.kind === "movie" ? "Películas" : "Películas y series"),
      h("div", { class: "search__set-cards" }, [0, 1, 2, 3].map(() => h("span", { class: "search__ghost" })))));
    results.classList.remove("search__results--recent");
    if (goWhenReady && items.length) { zone = "results"; resultIndex = 0; goWhenReady = false; }
    if (zone === "results") resultIndex = Math.min(resultIndex, Math.max(0, items.length - 1));
    if (!items.length && zone === "results") zone = "keys";
    render();
    afterMount();
  }

  /** Recién puesto lo de la derecha: arriba del todo (o lo enfocado a la vista) y las orillas, en el siguiente cuadro. */
  function afterMount() {
    if (!tvLayout()) return;
    if (zone !== "results") results.scrollTop = 0;
    requestAnimationFrame(() => keepInView(false));
    markSoon();
  }

  /** Caja vacía (P4): tus búsquedas recientes (para repetir una con dos botones), lo que estás viendo, tus juegos y los
   *  la búsqueda avanzada. Lo popular ya no (vive en Películas y series), como el iPhone (BX). GB1 (Fernando, 3 dic 2026): sin
   *  «Por género», como el iPhone; el género se busca en la búsqueda avanzada, que es la primera puerta de aquí. */
  function showRecent() {
    const recent = storage.get(RECENT_KEY, []);
    const seen = new Set();
    const fresh = (list, n) => list.filter((item) => item && !seen.has(item.id) && seen.add(item.id)).slice(0, n);
    const going = fresh(watching(), 6);
    const mine = fresh(played(), 6);
    el.classList.remove("search--searching");
    const groups = [["Seguir viendo", going], ["Tus juegos", mine]];
    // PA3-A (23 nov 2026): la puerta de la búsqueda avanzada va primero, como en Buscar del iPhone («comedias de los 90 en
    // Netflix» se busca donde buscas). También sigue en los botones de Películas y series.
    const doors = onAdvanced ? [{ door: "advanced" }] : [];
    items = [...doors, ...recent.map((q) => ({ recent: q })), ...groups.flatMap(([, list]) => list)];
    const door = doors.map((_, i) => Pill("Búsqueda avanzada", {
      tone: "fill", icon: svg(ICONS.sliders), onClick: () => { resultIndex = i; zone = "results"; open(); },
    }));
    const chips = recent.map((q, i) => Pill(q, {
      tone: "fill", icon: svg(ICONS.search), onClick: () => { resultIndex = doors.length + i; zone = "results"; open(); },
    }));
    // El pie de un póster: el año (con «Película · 2…» recortado no se leía nada).
    let at = doors.length + recent.length;
    const sets = groups.map(([name, list]) => [name, list.map((item) => {
      const i = at++;
      return Card({ ...item, subtitle: isWatchable(item) ? withoutKind(item.subtitle) : gameLine(item) }, {
        caption: !item.label, onPress: () => { zone = "results"; resultIndex = i; open(); },
        onMore: hasMore(item) ? () => { zone = "results"; resultIndex = i; render(); more(); } : null,
      });
    })]);
    focusables = [...door, ...chips, ...sets.flatMap(([, nodes]) => nodes)];
    // Como los resultados: cada grupo con su nombre encima y sus portadas en la cuadrícula de una lista.
    const set = (name, nodes, pills = false) => nodes.length > 0 && h("div", { class: ["search__set", pills && "search__set--pills"] },
      groupHead(name), h("div", { class: ["search__set-cards", !pills && "card-grid"] }, nodes));
    mount(results, [door.length > 0 && h("div", { class: ["search__set", "search__set--pills"] }, h("div", { class: "search__set-cards" }, door)),
      set("Recientes", chips, true), ...sets.map(([name, nodes]) => set(name, nodes))]);
    results.classList.toggle("search__results--recent", focusables.length === door.length + chips.length);
    if (!items.length && zone === "results") zone = "keys";
    render();
    afterMount();
  }

  // Con el dedo no hay «→»: se toca el resultado.
  const count = (n) => `${n} resultado${n === 1 ? "" : "s"} · ${document.body.dataset.input === "touch" ? "toca uno para abrirlo" : "→ para elegir"}`;

  /** El vacío o el error donde irían los resultados (BL-1, BL-2): su botón se enfoca como un resultado más (→ desde el
   *  teclado, A lo pulsa) y con el dedo o el mouse se toca. `keep`: debajo de lo que ya se ve (tus juegos). */
  function showStep(node, { step, keep = false }) {
    const button = node.querySelector(".button");
    if (!keep) { items = []; focusables = []; mount(results); }
    items.push({ step });
    if (button) focusables.push(button);
    results.append(node);
    render();
  }

  /** El botón del vacío o del error: «Borrar todo» (con su «Deshacer» en la tecla) o «Reintentar» (busca otra vez ya). */
  function runStep() {
    const item = items.find((i) => i.step);
    if (!item) return;
    zone = "keys";
    if (item.step === "clear") { press("clear"); return; }
    schedule(0);
  }

  function schedule(delay = DEBOUNCE_MS) {
    clearTimeout(timer);
    const q = text.trim();
    token++;
    pending = "";
    if (q.length < MIN_CHARS) {
      // BL-3 (25 nov 2026): con una letra sigue lo de la caja vacía (antes la derecha quedaba en blanco); los resultados
      // llegan desde la 2.ª.
      showRecent();
      setHint(q ? "Sigue escribiendo…" : picking?.hint || "Escribe el nombre y verás los resultados.");
      return;
    }
    // Tus juegos y apps al instante; las películas y series llegan después, detrás de ellos.
    // Eligiendo una ficha («Corregir ficha»): solo películas o series del tipo que corrige, nada de tus juegos.
    const local = picking ? [] : localSearch(q);
    showResults(local, { searching: true });
    setHint(local.length ? `${count(local.length)} · buscando películas y series…` : `Buscando «${q}»…`);
    timer = setTimeout(async () => {
      const mine = ++token;
      pending = q;
      try {
        const data = await api.stremioSearch(q);
        if (mine !== token) return;
        pending = "";
        showResults([...local, ...data.results.filter((r) => !picking || (r.kind || r.extra?.kind) === picking.kind || !picking.kind)]);
        setHint(items.length ? count(items.length) : "");
        // Sin nada: el vacío del sistema (EmptyState) donde irían los resultados, con su paso (BL-2: «Borrar todo», y la
        // caja vacía trae la búsqueda avanzada y lo tuyo).
        if (!items.length) {
          showStep(EmptyState({ icon: "search", title: `Nada con «${q}»`, text: "Prueba con otra palabra o menos letras.", className: "search__empty",
            action: { label: "Borrar todo", onPress: () => runStep() } }), { step: "clear" });
        }
      } catch {
        if (mine !== token) return;
        pending = "";
        showResults(local); // sin las portadas vacías: no va a llegar nada
        // BL-1 (25 nov 2026): sin internet, la pieza de error con «Reintentar» donde irían las películas y series (antes una
        // frase chica y la mitad derecha en blanco); tus juegos, si los hay, siguen arriba.
        setHint(local.length ? count(local.length) : "Sin conexión"); // el porqué y «Reintentar» ya van en la pieza
        showStep(ErrorState({ title: "No pude buscar películas y series", text: local.length ? "Tus juegos siguen aquí. Revisa tu internet y vuelve a intentarlo."
          : "Revisa tu internet y vuelve a intentarlo.", className: "search__empty", onRetry: () => runStep() }), { step: "retry", keep: local.length > 0 });
      }
    }, delay);
  }

  let cleared = ""; // lo que había antes de "Borrar todo" (para "Deshacer")

  function press(key) {
    if (key === "go") return goToResults();
    if (key === "dictate") return dictate();
    if (key === "clear") {
      // Borrar todo es fácil de pulsar sin querer: la misma tecla se vuelve "Deshacer".
      if (!text && cleared) [text, cleared] = [cleared, ""];
      else if (text) [cleared, text] = [text, ""];
    } else {
      cleared = "";
      // Por caracteres completos: un emoji a medias rompía la búsqueda («URI malformed»).
      if (key === "delete") text = Array.from(text).slice(0, -1).join("");
      else if (key === "delete-word") text = text.trimEnd().replace(/\S+$/u, ""); // mantener borrar: palabra por palabra
      else if (key === "space") text = text && !text.endsWith(" ") ? `${text} ` : text;
      else if (Array.from(text).length < MAX_CHARS) text += key.toLowerCase();
    }
    render();
    schedule();
  }

  /** "Buscar": salta a los resultados (si aún no llegan, busca ya sin esperar). */
  function goToResults() {
    if (items.length) {
      zone = "results";
      resultIndex = Math.min(resultIndex, items.length - 1);
      render();
      return;
    }
    // Si ya va en camino, se espera (antes cada pulsación la tiraba y volvía a empezar); si no, ya.
    const q = text.trim();
    if (q.length < MIN_CHARS) setHint("Escribe al menos 2 letras.");
    else {
      goWhenReady = true; // en cuanto lleguen, el foco pasa a ellos
      if (pending !== q) schedule(0);
    }
  }

  /** Teclado físico: una letra, "\b" para borrar, "\n" (Enter) para ver los resultados. */
  function type(char) {
    if (el.hidden || el.classList.contains("screen--leaving")) return;
    if (char === "\t") return;
    if (char === "\n") {
      if (zone === "results") open();
      else if (typedPhysically) goToResults();
      else keyboard.press(); // navegando el teclado en pantalla con las flechas: Enter pulsa la tecla
      return;
    }
    typedPhysically = true;
    if (char === "\b") press("delete");
    else if (char === ERASE_WORD) press("delete-word");
    else if (char === "\n") { // Enter: a los resultados; ya en ellos, abre el enfocado
      if (zone === "results") open();
      else { goToResults(); onMove?.(); }
    }
    else if (char === " ") press("space");
    else press(char);
  }

  /** El iPhone manda el campo entero: lo reemplaza (en vez de agregarlo letra por letra). */
  function setText(value) {
    if (el.hidden || el.classList.contains("screen--leaving")) return;
    typedPhysically = true;
    fromPhone = true;
    cleared = "";
    text = Array.from(String(value).toLowerCase()).slice(0, MAX_CHARS).join("");
    render();
    schedule();
  }

  function dictate() {
    const Recognition = window.SpeechRecognition || window.webkitSpeechRecognition;
    if (!Recognition) return setHint("El dictado no está disponible aquí. Usa el teclado o el micrófono del control, en la app del iPhone.");
    if (listening) return listening.stop();
    const rec = new Recognition();
    rec.lang = "es-MX";
    rec.interimResults = true;
    rec.maxAlternatives = 1;
    // Dictar otra vez sigue escribiendo después de lo que acabas de escribir; si ya pasaron 2 min, es otra búsqueda: lo
    // reemplaza (antes siempre añadía, y «Severance» de hace una hora quedaba pegado a lo nuevo).
    const before = dictationBase(text, editedAt, Date.now());
    if (!before && text) cleared = text; // «Borrar todo» dice «Deshacer» si lo que dijiste no era
    rec.onresult = (event) => {
      // Sin el punto que Edge le pone al final («Severance.»): se busca lo que dijiste, no una frase.
      const said = [...event.results].map((r) => r[0].transcript).join("").trim().replace(/[.。]+$/u, "");
      text = [before, said].filter(Boolean).join(" ").slice(0, MAX_CHARS);
      render();
      schedule();
    };
    rec.onerror = (event) => setHint(dictationProblem(event.error));
    rec.onend = () => { listening = null; render(); };
    try {
      rec.start();
    } catch {
      return setHint("No te escuché. Intenta de nuevo."); // el micrófono no arrancó: sin «Te escucho…» para siempre
    }
    listening = rec;
    setHint("Habla ahora: termina solo cuando te callas (o toca Dictar)");
    render();
  }

  function open() {
    const item = items[resultIndex];
    if (!item || el.hidden || el.classList.contains("screen--leaving")) return; // un segundo toque mientras se va no abre otra cosa
    if (item.step) { runStep(); return; } // «Borrar todo» o «Reintentar» (BL-1, BL-2)
    if (item.door === "advanced") { // PA3-A: la búsqueda avanzada, encima de Buscar; B regresa aquí (M10, ronda 3: antes la
      onAdvanced?.();                 // cerraba y B llevaba al Inicio)
      return;
    }
    if (item.recent) { // repetir una búsqueda reciente
      text = item.recent;
      zone = "keys";
      render();
      schedule();
      return;
    }
    if (picking) { // «Corregir ficha»: este es el título correcto
      const done = picking.onPick;
      picking = null;
      close();
      done(item);
      return;
    }
    storage.set(RECENT_KEY, rememberSearch(storage.get(RECENT_KEY, []), text));
    onOpen(item);
  }

  /** Lo que tiene Opciones (Y): un juego, una película o una serie; no una búsqueda reciente, un género, una lista ni un botón. */
  const hasMore = (item) => !!onMore && !!item && !item.recent && !item.door && !item.step && item.source !== "genre" && item.source !== "collection";

  function more() {
    const item = items[resultIndex];
    if (hasMore(item) && !picking) onMore(item);
  }

  function moveKeys(dr, dc) {
    typedPhysically = false;
    if (fromPhone && items.length) { // escrito en el iPhone: la flecha va a los resultados, no a las letras
      fromPhone = false;
      zone = "results";
      resultIndex = Math.min(resultIndex, items.length - 1);
      render();
      return;
    }
    // A la derecha del teclado están los resultados: desde su orilla, → pasa a ellos (antes daba la vuelta a la fila).
    if (dc > 0 && items.length && keyboard.wraps(dc)) { zone = "results"; resultIndex = Math.min(resultIndex, items.length - 1); }
    else keyboard.move(dr, dc);
    render();
  }

  /** En la tele cada grupo es una fila (M3, ronda 3): ← → se quedan en ella y ↑ ↓ van a la fila de arriba o de abajo, a lo más
   *  cercano (rowStep). */
  function moveRow(dir) {
    const sets = [...results.querySelectorAll(".search__set")];
    const rows = sets.map((set) => focusables.map((n, i) => (set.contains(n) ? i : -1)).filter((i) => i >= 0)).filter((r) => r.length);
    const centers = focusables.map((n) => { const r = n.getBoundingClientRect(); return r.left + r.width / 2; });
    const to = rowStep(rows, resultIndex, dir, centers);
    if (to === "keys") { zone = "keys"; return true; }
    if (to === "edge" || to == null) return to ?? false;
    resultIndex = to;
    return true;
  }

  /** En la cuadrícula de resultados: a la pieza más cercana en esa dirección; ← desde la primera columna, al teclado. */
  function moveResults(dir) {
    if (tvLayout()) return moveRow(dir);
    const rects = focusables.map((node, i) => { const r = node.getBoundingClientRect(); return { id: String(i), x: r.left, y: r.top, w: r.width, h: r.height }; })
      .filter((r) => r.w > 0 && r.h > 0);
    const to = nextFocus(rects, String(resultIndex), dir);
    if (to != null) { resultIndex = Number(to); return true; }
    if (dir === "left") { zone = "keys"; return true; }
    return false;
  }

  function handle(action, { repeat = false } = {}) {
    if (el.hidden || el.classList.contains("screen--leaving")) return false;
    if (action === "search") { close(); return true; } // el mismo atajo la cierra
    if (action === "back") { // B vuelve: de los resultados al teclado; del teclado, cierra (X borra)
      if (zone === "results") zone = "keys";
      else close();
      render();
      return true;
    }
    // BL-4 (25 nov 2026): en los resultados, Y abre las Opciones de la portada enfocada (como en toda cuadrícula) y X no hace
    // nada (antes Y escribía un espacio y volvía a buscar, y X borraba letras desde los resultados).
    if (zone === "results" && action === "options") { more(); return true; }
    if (zone === "results" && action === "alt") return true;
    // X borra una letra; mantenido, palabra por palabra (y cada vez más rápido).
    if (action === "alt") { press(repeat ? "delete-word" : "delete"); return true; }
    if (action === "options") { press("space"); return true; }
    if (action === "menu") { dictate(); return true; }
    // Atajo para buscar: RT (AvPág) busca ya desde cualquier tecla y salta a los resultados; LT
    // (RePág) regresa al teclado. Antes había que llegar con la cruceta hasta la tecla «Buscar».
    if (action === "pageright") { onMove?.(); goToResults(); return true; }
    if (action === "pageleft") {
      zone = "keys";
      onMove?.();
      render();
      return true;
    }
    if (zone === "results") {
      if (["left", "right", "up", "down"].includes(action)) {
        const moved = moveResults(action);
        if (moved === "edge") { if (!repeat) bump(action); return true; } // la orilla de una fila de la tele: su golpe
        if (!moved) return true; // en la orilla: nada (ni sonido)
      } else if (action === "select") {
        open();
        return true;
      } else return true; // LB/RB: nada que hacer aquí (ni sonido)
      render();
      keepInView(); // C(B7), ronda 3: un solo desplazamiento (antes dos scrollIntoView suaves seguidos)
    } else if (action === "up") moveKeys(-1, 0);
    else if (action === "down") moveKeys(1, 0);
    else if (action === "left") moveKeys(0, -1);
    else if (action === "right") moveKeys(0, 1);
    else if (action === "select") { fromPhone = false; keyboard.press(); }
    else return true;
    onMove?.();
    render();
    return true;
  }

  /** `pick`: { kind, hint, onPick(result) } — elegir una ficha («Corregir ficha» de Mi media, «Agregar» a una lista tuya) en
   *  vez de abrirla. */
  /** La orilla de una fila de la tele: la portada se empuja un poco y suena el golpe de la orilla (como las filas). */
  function bump(dir) {
    onEdge?.();
    const node = focusables[resultIndex];
    if (!node?.classList.contains("card") || (dir !== "left" && dir !== "right")) return;
    const name = dir === "left" ? "card--bump-left" : "card--bump-right";
    node.classList.remove(name);
    requestAnimationFrame(() => {
      node.classList.add(name);
      node.addEventListener("animationend", () => node.classList.remove(name), { once: true });
    });
  }

  function show(initial = "", { pick = null } = {}) {
    cancelExit();
    syncLayout();
    picking = pick;
    if (pick) setHint(pick.hint || (pick.kind === "series" ? "Busca la serie correcta y elígela" : "Busca la película correcta y elígela"));
    if (initial) text = initial.toLowerCase();
    zone = "keys";
    fromPhone = false;
    goWhenReady = false;
    el.hidden = false;
    schedule();
    render();
  }

  function close() {
    picking = null;
    clearTimeout(timer);
    token++; // una respuesta que llegue tarde ya no pinta nada
    el.classList.remove("search--searching");
    listening?.stop();
    cancelExit = hideAfterExit(el, "screen--leaving", 300);
    onClose?.();
  }

  /** Pistas del pie mientras la búsqueda está abierta. */
  // Lo que hace falta saber: escribir, dictar (con un botón, sin ir hasta la tecla) y volver. X y Y
  // (borrar, espacio) siguen como atajos sin llenar el pie.
  const stepLabel = () => ({ clear: "Borrar todo", retry: "Reintentar" })[items[resultIndex]?.step] || "";
  const hints = (pad) => {
    const g = typingGlyphs(pad);
    const page = String(pad?.page || "").split(" "); // LT RT con mando, RePág AvPág con teclado
    const go = page[1];
    if (g.menu !== dictateGlyph || (go || "") !== goGlyph) { // el mando cambió (Legion, Xbox, teclado): las teclas enseñan su botón
      dictateGlyph = g.menu || "";
      goGlyph = go || "";
      keyboard.setLayout(layout(shownCleared, dictateGlyph, !!listening, goGlyph));
    }
    return [
      { glyph: g.select, label: zone === "results" ? stepLabel() || "Abrir" : "Escribir" },
      zone === "results" && !picking && hasMore(items[resultIndex]) && { glyph: g.options, label: "Opciones" },
      // Buscar, Dictar y Espacio ya están en el teclado con su botón: no se repiten en el pie (como mucho cinco pistas).
      // Siempre a la vista: el atajo para buscar desde cualquier tecla (antes solo salía sin resultados y escondido).
      zone === "keys" && go && { glyph: go, label: "Buscar" },
      g.menu && { glyph: g.menu, label: "Dictar", offscreen: true }, // otra vez: deja de escuchar
      // RT busca y salta a los resultados (antes había que subir seis filas del teclado sin saberlo) y LT regresa al teclado.
      zone === "results" && page[0] && { glyph: page[0], label: "Teclado" },
      zone === "keys" && { glyph: g.alt, label: "Borrar", secondary: true },
      zone === "keys" && { glyph: g.options, label: "Espacio", offscreen: true },
      { glyph: g.back, label: "Atrás", end: true },
    ].filter(Boolean);
  };

  /** La biblioteca cambió (o terminó de cargar después de abrir la búsqueda): rehace los resultados. */
  function refresh() {
    if (!el.hidden && text.trim().length >= MIN_CHARS) schedule();
  }

  /** «Buscar» del teclado del iPhone: a los resultados y nada más. Antes era un Enter y, ya en los resultados, abría el
   *  enfocado (Fernando, 26 nov 2026: se le abrió War Thunder desde el control del iPhone). */
  function submit() {
    if (el.hidden || el.classList.contains("screen--leaving") || zone === "results") return;
    goToResults();
    onMove?.();
  }

  return { el, open: show, close, handle, hints, refresh, type, setText, submit,
    /** Eligiendo una ficha para algo que está abierto debajo (una lista): Buscar va primero, aunque esa vista también esté abierta. */
    get isPicking() { return !!picking && !el.hidden && !el.classList.contains("screen--leaving"); },
    get isOpen() { return !el.hidden && !el.classList.contains("screen--leaving"); },
    get typing() { return !el.hidden && !el.classList.contains("screen--leaving"); } };
}

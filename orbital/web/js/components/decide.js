import { curatedItem } from "../core/curation.js";
import * as impressions from "../core/impressions.js";
import { h, hideAfterExit, mount, svg } from "../core/dom.js";
import { clock, duration, genres as genreNames, withoutRank } from "../core/format.js";
import { ICONS } from "../core/icons.js";
import { sized } from "../core/images.js";
import { settler } from "../core/motion.js";
import { storage } from "../core/storage.js";
import { tokenMs } from "../core/tokens.js";
import { Button } from "./button.js";
import { Card } from "./card.js";
import { Eyebrow, fitLines, Pill } from "./ui.js";
import { serverDetail } from "../core/notices.js";

/**
 * «Decide por mí» · «Elige entre tres» (AD-1…AD-12, Fernando, 16 nov 2026: «pulir muchísimo más las pantallas de adentro:
 * fondo, forma, todo»). Se ve y se maneja como el Inicio: el arte de la enfocada a pantalla completa con el velo de Orbital
 * (AD-1), arriba el encabezado compacto con sus pestañas y el reloj (AD-2), a la izquierda por qué cabe, su logo, sus datos y
 * su sinopsis (AD-3) con «Ver ya» (A) y «Ficha» (X) (AD-4), y abajo las tres como tarjetas anchas (AD-7) con «Otras tres»
 * (BL-16: una sola vez, su tarjeta al final de la fila) y «Filtros» al final (AD-8), que abre su panel (AD-9). «Hoy no» y «No me
 * interesa» van en Opciones (Y).
 * TD-A (Fernando, 7 dic 2026): las teclas como en el resto de Orbital: X la ficha, Y Opciones y ☰ el menú (antes Y era la ficha, ☰
 * las opciones y X «Otras tres», que ya no tiene tecla propia).
 *   ◀ ▶ propuesta (y «Otras tres», «Filtros») · ↑ pestañas · A ver ya · X ficha · Y opciones · ☰ menú · LB/RB «Desliza y guarda» (AD-11) · B cerrar
 *
 * load({ time, mood, kind }) → { time, mood, kind, picks } · skip(imdb) · dismiss(key) · onPick(item) · onPlay(item) ·
 * onOptions(item) · onMove() · onClose() · onDeck() · glyphs()
 */
export const DECIDE_MODES = ["Elige entre tres", "Desliza y guarda"];
const MODE_HINTS = ["tres a la vista, tú eliges", "sí o no, rápido"]; // NQ-9 / AD-2: cada pestaña dice qué hace (V15, ronda 2: no repite su nombre)
const MODE_ICONS = ["decideTrio", "decideDeck"]; // los del selector del iPhone (Fernando, 16 nov 2026)

/**
 * NQ-1 (Fernando, 16 nov 2026): la puerta de «Decide por mí» en el Inicio, segunda de «A continuación» (como la del Inicio
 * del iPhone). La tarjeta lleva el abanico de los tres pósters de hoy; arriba, al enfocarla, la pregunta y sus nombres.
 * `door` = { picks: [{ title, image, hero }] }.
 */
export function DecideDoor(door, { focusId, onPress, ratio }) {
  // PD-B (Fernando, 27 nov 2026): el dado de «Decide por mí» en su cuadrito turquesa, en vez del abanico de pósters (eran los
  // mismos tres que van justo a su lado en la fila). `door` sigue llegando: lo de arriba (DecideDoorHero) nombra los tres.
  return Door({ title: "Decide por mí", line: doorLine(), icon: "dice", focusId, onPress, ratio });
}

/**
 * DS-B (ronda 3): lo que mide una puerta de la fila «¿No sabes qué ver?» (ancho ÷ alto). Dos puertas en 16:9 y los tres pósters
 * no cabían (el tercero se cortaba en la orilla, en la tele y en la mano): un poco más angostas, caben las cinco piezas.
 */
export const DOOR_RATIO = 1.4;

/** Una puerta: el ícono en su cuadrito del color de la puerta, su nombre (hasta dos renglones, regla 16) y su línea. */
function Door({ title, line, icon, focusId, onPress, ratio = 16 / 9, className = null }) {
  // `--ratio` y `data-ratio`: lo que mide (la fila calcula su desplazamiento con `data-ratio`, como el de una tarjeta).
  return h("button", { class: ["card", "card--wide", "decide-door", className], type: "button", tabindex: "-1", "data-focus-id": focusId,
    "data-ratio": String(ratio), style: { "--ratio": ratio }, "aria-label": title, onClick: onPress },
  h("span", { class: "decide-door__dice", "aria-hidden": "true" }, svg(ICONS[icon])),
  h("span", { class: "decide-door__text" },
    fitLines(h("strong", { class: "decide-door__title" }, title)),
    h("small", { class: "decide-door__line" }, line)));
}

/**
 * DS-B (ronda 3, 14 dic 2026: la fila «¿No sabes qué ver?» dejaba ~500 px vacíos a la derecha): la segunda puerta de la fila,
 * al mazo «Desliza y guarda» (D5-A, la segunda pestaña de Decide). La misma pieza que la del dado, con el ícono del mazo en el
 * verde de «Guardar» (`--color-match-keep`) y su línea corta. Solo va si el mazo tiene cartas (main.js · decideRow).
 */
// `line`: lo que dice la tarjeta debajo de su nombre (lo mismo que su pestaña en Decide, MODE_HINTS); `hero`: arriba, el título
// (qué es, en un renglón, como «Tres para hoy» de la otra, B7); `detail`, el dato
// de abajo en la mano (en la tele el héroe de Películas y series no lleva datos, MT-B).
export const DECK_DOOR = { title: DECIDE_MODES[1], line: "Sí o no, rápido", hero: "Sí o no, una a la vez", detail: "A la derecha la guardas; a la izquierda, pasa" };
export function DeckDoor({ focusId, onPress, ratio }) {
  return Door({ title: DECK_DOOR.title, line: DECK_DOOR.line, icon: MODE_ICONS[1], focusId, onPress, ratio, className: "decide-door--deck" });
}

/**
 * La fila «¿No sabes qué ver?» de Películas y series: «Decide por mí · Desliza y guarda · 3 de hoy» (DS-B, ronda 3: antes la
 * fila dejaba ~500 px vacíos a la derecha). `picks`: los tres de hoy; `deck`: las cartas que quedan en el mazo (deckLeft).
 * Sin propuestas, nada; sin cartas, sin la puerta del mazo. Arriba, la puerta del dado dice la promesa («Tres para hoy», B7) y
 * la del mazo qué es, en un renglón (DECK_DOOR.hero; en la mano, abajo, cómo se usa: DECK_DOOR.detail); su luz, la de una carta
 * que no sea de los tres de al lado.
 */
export function decideRowItems(picks, deck, { line = doorLine() } = {}) {
  if (!picks?.length) return [];
  const door = { id: "decide:door", source: "collection", title: line, hero: picks[0].hero, image: picks[0].image,
    collection: { type: "decide", picks }, extra: {} };
  const shown = new Set(picks.map((p) => p.meta_id));
  const art = deck?.find((c) => !shown.has(c.meta_id) && c.hero) || deck?.[0];
  const deckDoor = deck?.length ? { id: "decide:deck", source: "collection", title: DECK_DOOR.hero, hero: art?.hero || null,
    image: art?.image || null, collection: { type: "deck", detail: DECK_DOOR.detail }, extra: {} } : null;
  return [door, deckDoor, ...picks.map((p) => ({ ...curatedItem(p), rank: undefined, trend: undefined }))].filter(Boolean); // sin la cifra de su Top
}

/** Lo de arriba con la puerta enfocada: la pregunta, los tres de hoy por su nombre y el botón. */
export function DecideDoorHero(door, { glyphs = {}, onAction }) {
  const names = (door?.picks || []).slice(0, 3).map((p) => p.title);
  const list = names.length > 1 ? `${names.slice(0, -1).join(", ")} y ${names.at(-1)}` : names[0] || "";
  return h("div", { class: "feature-hero" },
    Eyebrow("¿No sabes qué ver?", { className: "feature-hero__eyebrow" }),
    h("h2", { class: "feature-hero__title" }, "Decide por mí"),
    h("span", { class: "feature-hero__detail" }, list ? `${doorLine()}: ${list}` : doorLine()),
    h("span", { class: "button-row feature-hero__actions" },
      Button({ label: "Decide por mí", glyph: glyphs.select, variant: "primary", icon: "dice", onPress: () => onAction?.("select") })));
}

/** La línea de la puerta sigue la hora: de noche, algo corto antes de dormir. */
export function doorLine(now = new Date()) {
  const hour = now.getHours();
  return hour >= 23 || hour < 5 ? "Algo corto antes de dormir" : hour >= 18 ? "Tres para esta noche" : "Tres para hoy";
}

/** AD-2: el encabezado de las dos pestañas: «✦ Decide por mí», las pestañas con lo que hace cada una y el reloj (la pantalla
 * dice a qué hora termina cada cosa). `tick()` pone la hora al día. FA-1: el Filtro avanzado lo usa con su nombre y su ícono. */
export function DecideHead(modes, { title = "Decide por mí", icon = "dice" } = {}) {
  const time = h("span", { class: "decide-head__clock" }, clock());
  const el = h("header", { class: "decide-head" },
    h("span", { class: "decide-head__title" }, svg(ICONS[icon]), title), modes, time);
  return { el, tick: () => { time.textContent = clock(); } };
}

/** Las dos pestañas, cada una con lo que hace debajo; `on` la que ves y `onPick(i)` al tocarla o hacer clic. Con el mando,
 * LB/RB (AD-11); en «Elige entre tres» también ↑ (24 nov 2026: el control del teléfono no tiene LB/RB). En el mazo ▲ es «Para hoy». */
export const DecideModes = (el, { on, onPick, focused = false }) => mount(el, DECIDE_MODES.map((label, i) => h("button", {
  class: ["decide-mode", i === on && "decide-mode--on", focused && i === on && "is-focused"], type: "button", tabindex: "-1", role: "tab", "aria-selected": String(i === on),
  onClick: () => onPick(i) }, h("span", { class: "decide-mode__name" }, svg(ICONS[MODE_ICONS[i]]), label),
  h("small", { class: "decide-mode__hint" }, MODE_HINTS[i]))));

/** AD-1: el fondo de las dos pestañas, el arte de lo enfocado a pantalla completa con el velo de Orbital. Al pasar rápido
 * espera a que te detengas (como el Inicio) y entra con un fundido. `soft`: difuminado y más oscuro (el mazo). */
export function DecideBackdrop({ soft = false } = {}) {
  const el = h("div", { class: ["decide-backdrop", soft && "decide-backdrop--soft"], "aria-hidden": "true" });
  const wait = settler({ quick: 0, held: 300 });
  let timer;
  let current;
  function show(src) {
    clearTimeout(timer);
    if (src === current) return;
    const put = () => {
      current = src;
      const old = [...el.querySelectorAll(".decide-backdrop__art")];
      if (!src) { old.forEach((n) => n.remove()); return; }
      const img = h("img", { class: "decide-backdrop__art", src: sized(src, soft ? 960 : 1600), alt: "", decoding: "async" });
      img.addEventListener("load", () => {
        img.classList.add("decide-backdrop__art--in");
        setTimeout(() => old.forEach((n) => n.remove()), tokenMs("--duration-slow", el));
      }, { once: true });
      img.addEventListener("error", () => img.remove(), { once: true });
      el.append(img);
    };
    const ms = wait();
    if (ms) timer = setTimeout(put, ms); else put();
  }
  return { el, show };
}

/** AD-3: a qué hora termina, con la hora real y las palabras del iPhone («termina a las 9:40 p. m.», «termina a la 1:05»).
 * Una serie, su episodio. Sin duración, nada. */
export function endsAt(p, now = new Date()) {
  const minutes = Number(p?.minutes || p?.runtime) || 0;
  if (!minutes) return "";
  const at = new Date(now.getTime() + minutes * 60_000);
  const end = `${at.getHours() % 12 === 1 ? "termina a la" : "termina a las"} ${clock(at)}`;
  return p.kind === "series" ? `el episodio ${end}` : end;
}

/** Lo de arriba del bloque: si cabe en tu noche (o no) y a qué hora termina. Con «Cualquier duración» (`anyTime`, DE1) no
 * promete que cabe: solo a qué hora termina. */
export function endsLine(p, now = new Date(), { anyTime = false } = {}) {
  const end = endsAt(p, now);
  if (!end) return "";
  if (anyTime) return end[0].toUpperCase() + end.slice(1);
  const hour = now.getHours();
  const fits = p.fits === false ? "Más largo de lo que pediste" : hour >= 18 || hour < 5 ? "Cabe en tu noche" : "Cabe hoy";
  return `${fits} · ${end}`;
}

/** AD-3: el bloque de la izquierda, el mismo en las dos pestañas: por qué cabe, su logo (o su nombre), sus datos y dos
 * renglones de sinopsis. `eyebrow` lo pone quien lo usa (el mazo le suma «4 de 20»). */
export function DecideInfo(p, { eyebrow, facts }) {
  const name = h("h2", { class: "decide-info__name" }, p.title);
  let title = name;
  if (p.logo) {
    title = h("img", { class: "decide-info__logo", src: sized(p.logo, 560), alt: p.title, decoding: "async" });
    title.addEventListener("error", () => title.replaceWith(name), { once: true });
  }
  return [Eyebrow(eyebrow || p.why || "", { className: "decide-info__eyebrow" }), title,
    facts && h("p", { class: "decide-info__facts" }, facts),
    p.overview && h("p", { class: "decide-info__overview" }, p.overview)];
}

/* Las preguntas del panel «Filtros», en el orden y con las palabras del iPhone (DE2): el tipo, de «Esta noche» Duración y
   Ánimo y (Fernando, 3 dic 2026: «como en el iPhone») de «Qué tan buena» la Calificación (6+ 7+ 8+) según IMDb, Trakt o TMDB
   («Con que cumpla una basta»; de entrada IMDb y Trakt, al menos una), Letterboxd, la Fama y los Premios (varios a la vez,
   cualquiera de ellos), con los rangos de DecideModel.ratingSteps · letterboxdSteps · RatingSource, AdvancedFilter.Fame y
   AwardNames. Las de una respuesta empiezan en «cualquiera» y ◀ ▶ eligen; en las de varias (`multi`) ◀ ▶ recorren y A marca o
   desmarca. «De dónde», solo del iPhone. */
const QUESTIONS = [
  { id: "kind", label: "Qué tipo", options: [["", "Todo"], ["movie", "Películas"], ["series", "Series"]] },
  { id: "time", label: "Duración", options: [["any", "Cualquier duración"], ["short", "30 min"], ["hour", "1 h"], ["long", "Sin prisa"]] },
  { id: "mood", label: "Ánimo", options: [["", "Cualquiera"], ["light", "Ligero"], ["intense", "Intenso"], ["think", "Para pensar"], ["together", "En pareja"]] },
  { id: "rating", label: "Calificación", options: [["", "Cualquiera"], ["6", "6+"], ["7", "7+"], ["8", "8+"]] },
  { id: "sources", label: "Con que cumpla una basta", multi: true, atLeastOne: true, summary: false,
    options: [["imdb", "IMDb"], ["trakt", "Trakt"], ["tmdb", "TMDB"]] },
  { id: "letterboxd", label: "Letterboxd · solo películas", options: [["", "Cualquiera"], ["3", "★★★+"], ["3.5", "★★★½+"], ["4", "★★★★+"]] },
  { id: "fame", label: "Fama", options: [["", "Cualquiera"], ["gems", "Joyas ocultas"], ["classics", "Las de siempre"], ["niche", "Para pocos"], ["blockbusters", "Taquilleras"]] },
  { id: "awards", label: "Premios", multi: true,
    options: [["oscar", "Óscar"], ["emmy", "Emmy"], ["globe", "Globos de Oro"], ["palm", "Cannes"], ["bafta", "BAFTA"], ["ariel", "Ariel"]] },
];
const DEFAULT = { time: "any", mood: "", kind: "", rating: "", sources: "imdb,trakt", letterboxd: "", fame: "", awards: "" };
/** RT-B (Fernando, 7 dic 2026, como el iPhone): el tiempo que elegiste se queda el resto del día; al día siguiente, el de
 * siempre. «Cualquier duración» elegida también cuenta. Se guarda solo en esta TV (es estado de cada app). */
const TIME_KEY = "orbital.decide.time";
const today = (d = new Date()) => `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, "0")}-${String(d.getDate()).padStart(2, "0")}`;
export function rememberedTime(saved, now = new Date()) {
  return saved && saved.day === today(now) && QUESTIONS.find((q) => q.id === "time").options.some(([v]) => v === saved.time) ? saved.time : DEFAULT.time;
}
const rememberTime = (time) => storage.set(TIME_KEY, { time, day: today() });
/** Las respuestas marcadas de una pregunta de varias («imdb,trakt» → ["imdb", "trakt"]), en el orden de sus opciones. */
const picked = (q, choice) => q.options.map(([v]) => v).filter((v) => (choice[q.id] || "").split(",").includes(v));
/** Marca o desmarca una de varias; con `atLeastOne`, la última no se quita (como el iPhone con «según»). */
export function toggle(q, choice, value) {
  const now = picked(q, choice);
  const next = now.includes(value) ? (q.atLeastOne && now.length === 1 ? now : now.filter((v) => v !== value)) : [...now, value];
  return q.options.map(([v]) => v).filter((v) => next.includes(v)).join(",");
}
const changed = (q, choice) => (choice[q.id] ?? DEFAULT[q.id] ?? "") !== (DEFAULT[q.id] || "");
/** ¿Algo elegido en «Filtros»? Sin nada, el trío del día (el mismo de las puertas). «Según» sola no filtra. */
export const hasFilters = (choice) => QUESTIONS.some((q) => q.summary !== false && changed(q, choice));
/** Lo elegido, en corto y con las palabras del iPhone (`DecideWords.activeSummary`): «1 h · Ligero · 7+ · 3,5★ Letterboxd ·
 * Premios»; sin nada, «Sin filtros». */
const summaryWords = (choice) => QUESTIONS.filter((q) => q.summary !== false && changed(q, choice)).map((q) => {
  if (q.id === "letterboxd") return `${String(choice.letterboxd).replace(".", ",")}★ Letterboxd`;
  if (q.id === "awards") return "Premios";
  return q.options.find(([v]) => v === choice[q.id])?.[1];
}).filter(Boolean);
export function filtersSummary(choice) {
  const words = summaryWords(choice);
  return { count: words.length, text: words.length ? words.join(" · ") : "Sin filtros" };
}
/** DF (Fernando, 7 dic 2026, las palabras del iPhone: `DecideWords.activeSummary` y `relaxName`): «Nada con 30 min + Ligero»
 * y, para cada filtro que se puede quitar, «Con 1 h · 3», «Cualquier duración · 12», «Cualquier ánimo · 5». */
export function nothingWith(choice) {
  const words = summaryWords(choice);
  return words.length ? `Nada con ${words.join(" + ")}` : "Nada por ahora";
}
export function relaxLabel(r) {
  const name = r.what === "mood" ? "Cualquier ánimo" : r.value === "any" ? "Cualquier duración"
    : `Con ${QUESTIONS.find((q) => q.id === "time").options.find(([v]) => v === r.value)?.[1] || r.value}`;
  return `${name} · ${r.count}`;
}

/** Qué conviene empezar a pedir al elegir (como el iPhone: `fetchLetterboxdInBackground`, `fetchFameInBackground`). */
export function warmFor(choice) {
  const tmdb = !!choice.fame || (!!choice.rating && (choice.sources || "").includes("tmdb"));
  return { letterboxd: !!choice.letterboxd, tmdb, imdb: !!choice.rating && (choice.sources ?? DEFAULT.sources).includes("imdb") };
}

/** Lo que dice arriba: si no caben todas en el tiempo que tienes, lo dice (antes «caben en media hora» con películas de casi
 * dos horas). `fits` llega del servidor; sin él (un Orbital anterior), se da por bueno. */
export function decideLead(picks, time) {
  if (!time) return picks.length ? `${picks.length === 3 ? "Tres" : picks.length === 2 ? "Dos" : "Una"} de tus sugerencias para hoy.` : "Tres de tus sugerencias para hoy.";
  if (!picks.length) return `Nada de lo tuyo cabe en ${time}.`; // DT-A: elegiste el tiempo y no se propone lo que no cabe
  const fit = picks.filter((p) => p.fits !== false).length;
  if (fit === picks.length) return `${picks.length === 3 ? "Tres" : picks.length === 2 ? "Dos" : "Una"} de tus sugerencias que caben en ${time}.`;
  if (!fit) return `Nada de lo tuyo cabe en ${time}: estas son las más cortas.`;
  return `${fit === 1 ? "Una cabe" : "Dos caben"} en ${time}; ${picks.length - fit === 1 ? "la otra es la más corta" : "las otras, las más cortas"}.`;
}

/** La línea de datos de una propuesta: cuánto dura · IMDb · géneros. Una serie se propone completa, sin el episodio en que
 * vas (Fernando, 2 nov 2026; antes decía «Sigue T2 E5»). Sin el porqué (BL-15, 25 nov 2026): ya va arriba, en la etiqueta
 * («En tendencia» salía dos veces). */
export function pickFacts(p) {
  const minutes = p.minutes ? duration(p.minutes * 60) : ""; // «42 min» (runtime() espera el texto «42 min»: daba «2520»)
  return [p.kind === "series" ? (minutes ? `${minutes} por episodio` : "Serie") : minutes,
    p.imdb_rating ? `IMDb ${p.imdb_rating}` : "", genreNames(p.genres || []).slice(0, 2).join(", ")].filter(Boolean).join(" · ");
}

export function createDecide({ load, skip, warm = null, dismiss = null, unskip = null, undismiss = null, onPick, onPlay = null, onOptions = null, onMove, onClose, onDeck = null,
  onChange = () => {}, glyphs = () => ({}) }) {
  const backdrop = DecideBackdrop();
  const modes = h("div", { class: "decide__modes", role: "tablist", "aria-label": "Cómo decidir" });
  const head = DecideHead(modes);
  const info = h("div", { class: "decide__info" });
  const strip = h("div", { class: "decide__strip", role: "group", "aria-label": "Elige entre tres" });
  const panel = h("aside", { class: "decide__panel", hidden: true, "aria-label": "Filtros" });
  const el = h("section", { class: "decide screen", hidden: true, "aria-label": "Decide por mí" },
    backdrop.el, head.el, info, strip, panel);

  let choice = { ...DEFAULT };
  let picks = [];
  // DE2 (13 nov 2026): cambiar de tipo no vuelve a barajar. Lo que ya viste con cada tipo (en el mismo tiempo y ánimo) se
  // guarda; regresar a ese tipo te devuelve esos tres. «Otras tres» y «Hoy no» sí traen otros.
  let seen = new Map();
  const seenKey = (c) => QUESTIONS.map((q) => c[q.id] || "").join("|");
  // La tarjeta enfocada: las propuestas, luego «Otras tres» (`picks.length`) y «Filtros» (`picks.length + 1`). «Otras tres»
  // es tarjeta (24 nov 2026): con el control del teléfono no hay X y no se veía cómo pedirlas.
  let index = 0;
  let onTabs = false; // ↑: el foco en las pestañas (◀ ▶ cambian; con el teléfono no hay LB/RB)
  let row = 0; // en el panel: la pregunta
  let option = 0; // en el panel: la respuesta enfocada
  let panelFrom = null; // lo elegido al abrir el panel (al cerrarlo, si cambió, se vuelve a elegir)
  let state = "loading"; // "loading" | "ready" | "error"
  let problem = "";
  let relax = []; // DF: sin nada que quepa, qué filtro quitar y cuántas abre ({ what, value, count }; el servidor, sin red nueva)
  let token = 0;
  let ticking = 0;
  let cancelExit = () => {};

  // DE1 (como el iPhone): con una o dos opciones no hay a qué barajar: sin «Otras tres», y las que hay van centradas.
  const canReroll = () => picks.length >= 3;
  const REROLL = () => (canReroll() ? picks.length : -1); // sin propuestas no hay «Otras tres»: solo «Filtros»
  const FILTERS = () => (canReroll() ? picks.length + 1 : picks.length);
  const onReroll = () => index === REROLL();
  const onFilters = () => index === FILTERS();
  const current = () => (onFilters() || onReroll() ? null : picks[index] || null);
  const reroll = () => { onMove?.(); shuffle({ fresh: true }); };

  function paintStrip() {
    const summary = filtersSummary(choice);
    strip.classList.toggle("decide__strip--few", picks.length > 0 && !canReroll());
    impressions.shown("decide", picks.map((p) => p.meta_id)); // F0 del motor fresco: los tres que se ven
    mount(strip, ...picks.map((p, i) => {
      return Card({ ...curatedItem(p), rank: undefined, trend: undefined }, { wide: true, onPress: () => press(i), onMore: onOptions && (() => onOptions(p)) }); // clic derecho o dedo sostenido: lo de ☰
    }), canReroll() && h("button", { class: ["card", "decide__filters", "decide__reroll"], type: "button", tabindex: "-1",
      "aria-label": "Otras tres", style: { "--ratio": .9 }, onClick: () => press(REROLL()) },
      h("span", { class: "decide__filters-icon", "aria-hidden": "true" }, svg(ICONS.refresh)),
      h("span", { class: "decide__filters-name" }, h("span", { class: "decide__filters-word" }, "Otras tres")),
      h("small", { class: "decide__filters-text" }, "Tres nuevas")),
    h("button", { class: ["card", "decide__filters"], type: "button", tabindex: "-1", "aria-label": "Filtros", style: { "--ratio": .9 },
      onClick: () => press(FILTERS()) },
      h("span", { class: "decide__filters-icon", "aria-hidden": "true" }, svg(ICONS.sliders)),
      h("span", { class: "decide__filters-name" }, h("span", { class: "decide__filters-word" }, "Filtros"), summary.count > 0 && h("span", { class: "decide__filters-count" }, String(summary.count))),
      h("small", { class: "decide__filters-text" }, summary.text)));
  }

  /** DF: quita ese filtro (o da otro tiempo) y vuelve a elegir. */
  function relaxBy(r) {
    if (r.what === "time") { choice = { ...choice, time: r.value }; rememberTime(r.value); }
    else if (r.what === "mood") choice = { ...choice, mood: "" };
    onMove?.();
    shuffle();
  }

  /** Un toque o un clic: el primero enfoca, el segundo hace lo de A. */
  function press(i) {
    if (index === i) return select();
    index = i;
    onMove?.();
    paint();
  }

  function paintInfo() {
    const g = glyphs();
    if (state === "loading" && !picks.length) return mount(info, h("p", { class: "decide-info__status", role: "status" }, "Buscando tres para ti…"));
    if (onReroll()) {
      return mount(info, h("h2", { class: "decide-info__name" }, "Otras tres"),
        h("p", { class: "decide-info__facts" }, "Te propongo tres distintas con los mismos filtros"),
        h("div", { class: "button-row decide__actions" },
          Button({ label: "Otras tres", glyph: g.select, variant: "primary", icon: "refresh", onPress: reroll })));
    }
    if (!picks.length && state === "ready" && relax.length) {
      // DF (como el iPhone): qué filtros dejaron todo fuera y los dos que más abren, con cuántas quedarías.
      return mount(info, h("h2", { class: "decide-info__name" }, nothingWith(choice)),
        h("p", { class: "decide-info__facts" }, "Prueba quitando un filtro."),
        h("div", { class: "button-row decide__actions" },
          ...relax.map((r, i) => Button({ label: relaxLabel(r), glyph: i ? g.alt : g.select, variant: i ? "ghost" : "primary", onPress: () => relaxBy(r) })),
          Button({ label: "Elegir filtros", glyph: g.options, icon: "sliders", onPress: () => openPanel() })));
    }
    if (onFilters() || !picks.length) {
      // AD-8: con el foco en «Filtros», la izquierda dice qué hace A; sin propuestas, por qué y qué hacer.
      const empty = !picks.length;
      return mount(info, empty && Eyebrow(state === "error" ? "No pude decidir ahora" : "No encontré nada con eso", { className: "decide-info__eyebrow" }),
        h("h2", { class: "decide-info__name" }, empty ? (state === "error" ? "Inténtalo de nuevo" : "Prueba con otros filtros") : "¿Qué se te antoja?"),
        h("p", { class: "decide-info__facts" }, empty && state === "error" ? problem : "Qué tipo, cuánto dura, de qué ánimo y qué tan buena"),
        h("div", { class: "button-row decide__actions" },
          Button({ label: empty && state === "error" ? "Reintentar" : "Elegir filtros", glyph: g.select, variant: "primary", onPress: () => select() })));
    }
    const p = current();
    // El porqué, una sola vez: en la etiqueta; si ahí va «Cabe en tu noche · termina a las…», abre la línea de datos (BL-15).
    // Sin «N.º 3 en Netflix» (TV más ligera, 30 nov 2026): el puesto no es un porqué.
    const ends = endsLine(p, new Date(), { anyTime: (choice.time || "any") === "any" });
    const why = withoutRank(p.why);
    return mount(info, ...DecideInfo(p, { eyebrow: ends || why, facts: [ends && why, pickFacts(p)].filter(Boolean).join(" · ") }),
      // BL-16 (25 nov 2026): «Otras tres» una sola vez, su tarjeta en la fila (la que alcanza el control del teléfono); antes
      // también era un botón redondo aquí. X sigue pidiéndolas (el pie lo dice).
      h("div", { class: "button-row decide__actions" },
        Button({ label: "Ver ya", glyph: g.select, variant: "primary", onPress: () => onPlay?.(p) }),
        Button({ label: "Ficha", glyph: g.alt, icon: "info", onPress: () => onPick?.(p) })));
  }

  function paintPanel() {
    panel.hidden = panelFrom == null;
    el.classList.toggle("decide--panel", panelFrom != null);
    if (panelFrom == null) return mount(panel);
    const summary = filtersSummary(choice);
    mount(panel,
      h("h2", { class: "decide__panel-title" }, "Filtros"),
      h("p", { class: "decide__panel-lead" }, "Al cerrar, te propongo otras tres con esto."),
      h("div", { class: "decide__panel-body" }, ...QUESTIONS.map((q, qi) => h("div", { class: ["decide__question", row === qi && "is-current"] },
        h("span", { class: "decide__label" }, q.label),
        h("div", { class: "browse__filters", role: q.multi ? "group" : "tablist" }, q.options.map(([value, label], oi) => {
          const on = q.multi ? picked(q, choice).includes(value) : (choice[q.id] || "") === value;
          // En las de una respuesta, el foco va en la elegida; en las de varias, en la que recorres con ◀ ▶.
          const focused = row === qi && (q.multi ? option === oi : on);
          return Pill(on ? `✓ ${label}` : label, { on, tone: "outline", className: focused && "is-focused", tabindex: "-1",
            role: q.multi ? "checkbox" : "tab", "aria-checked": q.multi ? String(on) : null,
            onClick: () => { row = qi; option = oi; answer(); } });
        })))),
      summary.count > 0 && h("div", { class: "decide__question" }, h("span", { class: "decide__label" }),
        h("div", { class: "browse__filters" }, Pill("Quitar filtros", { tone: "outline", className: row === QUESTIONS.length && "is-focused",
          tabindex: "-1", onClick: () => { row = QUESTIONS.length; answer(); } })))));
    // Con «Qué tan buena» (3 dic 2026) son siete preguntas: la lista se desliza y la enfocada siempre queda entera a la vista.
    panel.querySelector(".decide__question.is-current, .decide__question:last-child:has(.is-focused)")?.scrollIntoView({ block: "nearest" });
  }

  function paint() {
    DecideModes(modes, { on: 0, focused: onTabs, onPick: (i) => (i === 1 ? onDeck?.() : null) });
    [...strip.children].forEach((node, i) => node.classList.toggle("is-focused", panelFrom == null && !onTabs && i === index));
    const p = current();
    if (p) backdrop.show(p.hero || p.image || null); // AD-8: en «Filtros», el fondo se queda con la última
    paintInfo();
    paintPanel();
    head.tick();
    onChange();
  }

  async function shuffle({ fresh = false } = {}) {
    const mine = ++token;
    state = "loading";
    paint();
    try {
      const res = await load(choice, { fresh });
      if (mine !== token || el.hidden) return;
      picks = (res.picks || []).slice(0, 3);
      relax = picks.length ? [] : (res.relax || []).slice(0, 2);
      state = "ready";
      if (picks.length) seen.set(seenKey(choice), picks);
    } catch (err) {
      if (mine !== token) return;
      picks = [];
      relax = [];
      state = "error";
      problem = serverDetail(err) || "Revisa tu conexión."; // C5: el detalle; qué pasó y «Reintentar» ya van arriba
    }
    index = 0;
    paintStrip();
    paint();
  }

  /** En el panel, A: elige esa respuesta (o «Quitar filtros»); la propuesta cambia al cerrarlo. */
  function answer() {
    if (row === QUESTIONS.length) { choice = { ...DEFAULT }; rememberTime(choice.time); row = 0; option = 0; }
    else {
      const q = QUESTIONS[row];
      choice = { ...choice, [q.id]: q.multi ? toggle(q, choice, q.options[option][0]) : q.options[option][0] };
      if (q.id === "time") rememberTime(choice.time);
      const want = warmFor(choice);
      if (warm && (want.letterboxd || want.tmdb || want.imdb)) warm(want); // al cerrar el panel ya estarán (o casi)
    }
    onMove?.();
    paintStrip();
    paint();
  }

  function openPanel() {
    panelFrom = { ...choice };
    row = 0;
    option = Math.max(0, QUESTIONS[0].options.findIndex(([v]) => v === (choice.kind || "")));
    onMove?.();
    paint();
  }

  /** AD-9: B cierra el panel; si cambió algo, se vuelve a elegir (el tipo que ya viste regresa sus tres). */
  function closePanel() {
    const before = panelFrom;
    panelFrom = null;
    if (seenKey(before) === seenKey(choice)) return paint();
    const again = seen.get(seenKey(choice));
    if (!again) return shuffle();
    token++;
    picks = again;
    index = 0;
    state = "ready";
    paintStrip();
    paint();
  }

  /** QV-A (como el iPhone, `bringIn`): de «Desliza y guarda» a «Elige entre tres» con la carta que veías. Entra en el lugar de
   * la enfocada y queda enfocada, aunque falten sus datos o no quepa esta noche; solo se queda fuera si no es del tipo elegido. */
  function bringIn(card) {
    if (!card?.meta_id) return false;
    const same = picks.findIndex((p) => p.meta_id === card.meta_id);
    if (same >= 0) { index = same; paint(); return true; }
    if (choice.kind && (choice.kind === "series") !== (card.kind === "series")) return false;
    const pick = { ...card, minutes: card.minutes || (Number(card.runtime) > 0 ? Number(card.runtime) : undefined) };
    const at = picks.length < 3 ? picks.length : Math.min(index, picks.length - 1);
    picks = [...picks.slice(0, at), pick, ...picks.slice(at + 1)];
    token++; // lo que estuviera cargando ya no pisa la carta que traes
    state = "ready";
    index = at;
    paintStrip();
    paint();
    return true;
  }

  function select() {
    if (!picks.length) return state === "error" ? shuffle() : openPanel();
    if (onFilters()) return openPanel();
    if (onReroll()) return reroll();
    return onPlay?.(current());
  }

  /** «Hoy no» (☰): esa se va 24 horas y en su lugar llegan otras. Devuelve { title, undo } para su «Deshacer» (DE1). */
  async function notToday() {
    const p = current();
    if (!p) return null;
    const before = snapshot();
    await skip?.(p.meta_id).catch(() => {});
    forget(p);
    shuffle({ fresh: true });
    return { title: p.title, undo: async () => { await unskip?.(p.meta_id); restore(before); } };
  }

  /** «No me interesa» (☰): no vuelve nunca (lo mismo que en Explorar), salvo con «Deshacer» (DE1, como el iPhone). */
  async function notInterested() {
    const p = current();
    if (!p) return null;
    const before = snapshot();
    await dismiss?.(p.key).catch(() => {});
    forget(p);
    shuffle({ fresh: true });
    return { title: p.title, undo: async () => { await undismiss?.(p.key); restore(before); } };
  }

  const snapshot = () => ({ picks, index, choice: { ...choice }, seen: new Map(seen) });

  /** «Deshacer»: regresan los tres de antes, con la quitada enfocada (si Decide sigue abierta). */
  function restore(before) {
    if (el.hidden) return;
    token++;
    ({ picks, index } = before);
    choice = before.choice;
    seen = before.seen;
    state = "ready";
    paintStrip();
    paint();
  }

  /** Tampoco regresa al volver a otro tipo. */
  function forget(p) {
    for (const [key, list] of seen) {
      const rest = list.filter((x) => x.meta_id !== p.meta_id);
      if (rest.length) seen.set(key, rest); else seen.delete(key);
    }
  }

  function open() {
    cancelExit();
    choice = { ...DEFAULT, time: rememberedTime(storage.get(TIME_KEY, null)) };
    picks = [];
    seen = new Map();
    index = 0;
    onTabs = false;
    panelFrom = null;
    mount(strip);
    el.hidden = false;
    clearInterval(ticking);
    ticking = setInterval(() => head.tick(), 30_000);
    shuffle();
  }

  function close() {
    if (el.hidden) return;
    token++;
    clearInterval(ticking);
    cancelExit = hideAfterExit(el, "screen--leaving", 300);
    onClose?.();
  }

  function handle(action) {
    if (el.hidden || el.classList.contains("screen--leaving")) return false;
    if (panelFrom != null) {
      if (action === "back") { onMove?.(); closePanel(); return true; }
      const rows = QUESTIONS.length + (filtersSummary(choice).count > 0 ? 1 : 0);
      const opts = row < QUESTIONS.length ? QUESTIONS[row].options.length : 1;
      const at = (r) => (r < QUESTIONS.length && !QUESTIONS[r].multi
        ? Math.max(0, QUESTIONS[r].options.findIndex(([v]) => v === (choice[QUESTIONS[r].id] || ""))) : 0);
      const multi = row < QUESTIONS.length && QUESTIONS[row].multi;
      // Como el Filtro avanzado: ◀▶ eligen al instante (lo elegido lleva el foco); A pasa a la siguiente; en la última, cierra.
      // En las de varias (según quién, premios): ◀▶ recorren y A marca o desmarca; ↓ pasa a la siguiente.
      if (action === "left" || action === "right") {
        if (row === QUESTIONS.length) return true;
        const next = (multi ? option : at(row)) + (action === "right" ? 1 : -1);
        if (next < 0 || next >= opts) return true;
        option = next;
        if (multi) { onMove?.(); paint(); } else answer();
        return true;
      }
      if (action === "select") {
        if (row === QUESTIONS.length || multi) { answer(); return true; }
        if (row < rows - 1) { row++; option = at(row); onMove?.(); paint(); return true; }
        onMove?.();
        closePanel();
        return true;
      }
      if (action === "up" && row > 0) { row--; option = at(row); }
      else if (action === "down" && row < rows - 1) { row++; option = at(row); }
      else return true;
      onMove?.();
      paint();
      return true;
    }
    if (action === "back") { close(); return true; }
    // DF: sin nada, A quita el filtro que más abre, X el otro y Y abre «Filtros» (los botones de la izquierda lo dicen).
    if (!picks.length && state === "ready" && relax.length && panelFrom == null && !onTabs) {
      if (action === "select") { relaxBy(relax[0]); return true; }
      if (action === "alt") { if (relax[1]) relaxBy(relax[1]); return true; }
      if (action === "options") { openPanel(); return true; }
    }
    if (action === "search") return false;
    if (action === "menu") return false; // TD-A: ☰ es el menú, como en todas partes
    if (action === "nextsection" || action === "prevsection") { if (onDeck) onDeck(); return true; } // AD-11: LB/RB, «Desliza y guarda»
    if (action === "alt") { const p = current(); if (p) onPick?.(p); return true; } // TD-A: X, la ficha (en «Filtros», nada)
    if (onTabs) { // ◀ ▶ o A en «Desliza y guarda» la abren; ↓ regresa a las tarjetas
      if (action === "right" || action === "select") { if (onDeck) onDeck(); return true; }
      if (action !== "down") return true;
      onTabs = false;
      onMove?.();
      paint();
      return true;
    }
    if (action === "options") { const p = current(); if (p && onOptions) onOptions(p); return true; } // TD-A: Y, «Hoy no» · «No me interesa»
    if (action === "select") { select(); return true; }
    if (action === "up") onTabs = true;
    else if (action === "left" && index > 0) index--;
    else if (action === "right" && index < FILTERS()) index++;
    else return true;
    onMove?.();
    paint();
    return true;
  }

  // El pie: lo que hacen A y X ya lo dicen los botones de la izquierda (como el Inicio); aquí lo demás. «Otras tres» ya no tiene
  // tecla (TD-A): es su tarjeta al final de la fila.
  const hints = (g) => (panelFrom != null
    ? (row < QUESTIONS.length && QUESTIONS[row].multi
      ? [{ glyph: g.sides, label: "Recorrer" }, { glyph: g.select, label: "Marcar" }, { glyph: g.down, label: "Siguiente pregunta" }, { glyph: g.back, label: "Listo", end: true }]
      : [{ glyph: g.sides, label: "Elegir" }, { glyph: g.select, label: "Siguiente pregunta" }, { glyph: g.back, label: "Listo", end: true }])
    : onTabs ? [{ glyph: g.right, label: "Desliza y guarda" }, { glyph: g.down, label: "Volver" }, { glyph: g.back, label: "Atrás", end: true }]
    : [picks.length > 0 && { glyph: g.sides, label: "Otra" }, current() && { glyph: g.alt, label: "Ficha", offscreen: true }, // el botón lo dice
      current() && { glyph: g.options, label: "Opciones" }, { glyph: g.section, label: "Desliza y guarda" },
      { glyph: g.back, label: "Atrás" }, { glyph: g.menu, label: "Menú", end: true, collapsible: true }]).filter(Boolean);

  return { el, open, close, handle, hints, notToday, notInterested, bringIn,
    get isOpen() { return !el.hidden && !el.classList.contains("screen--leaving"); } };
}

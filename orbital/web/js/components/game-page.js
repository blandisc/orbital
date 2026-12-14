import { clampWords, h, hideAfterExit, mount } from "../core/dom.js";
import { bytes, duration, genres, lastPlayed } from "../core/format.js";
import { gameReason } from "../core/games.js";
import { alternativeRunner, primaryLabel, systemRatio } from "../core/library.js";
import { switchPrepWords } from "../core/menus-settings.js";
import { Button } from "./button.js";
import { Card, coverSrc } from "./card.js";
import { Eyebrow, fitLine } from "./ui.js";

/**
 * La página de un juego (Juegos «C», como la página de producto del Apple TV; Opciones › «Ver ficha»): su arte a pantalla
 * (lo pone el fondo), a la izquierda su porqué, su logo, una línea de datos, la sinopsis y sus botones; a la derecha, en
 * vidrio, lo tuyo con él (última vez, horas, jugadores, mando, en disco, y en un juego de Switch pedido, en qué va en tu iPhone); abajo, los demás juegos de su consola. Recorrer
 * la fila cambia la página al juego enfocado (y el fondo con él). A juega · X con el otro emulador · Y Opciones · B atrás.
 *
 * Callbacks: onAction(action, item) («select» | «alt» | «options») · onShow(item) (el fondo) · onMove · onClose.
 */
/**
 * C8: las horas con su veredicto, contra los demás juegos de su consola (datos reales; sin con qué comparar, nada):
 * «Tu más jugado · 12 h más que el segundo», «Tu 2.º más jugado». Menos de una hora no cuenta como jugado.
 */
export function playtimeVerdict(item, games = []) {
  const played = games.filter((g) => (g.playtime || 0) >= 60).sort((a, b) => b.playtime - a.playtime);
  const at = played.findIndex((g) => g.id === item?.id);
  if (at < 0 || played.length < 2) return null;
  if (at === 0) {
    const ahead = played[0].playtime - played[1].playtime;
    return ahead >= 3600 ? `Tu más jugado · ${duration(ahead)} más que el segundo` : "Tu más jugado";
  }
  return at < 3 ? `Tu ${at + 1}.º más jugado` : null;
}

export function createGamePage({ onAction, onShow, onMove, onClose }) {
  const body = h("div", { class: "game-page__body" });
  const panel = h("div", { class: "game-page__panel" });
  const rowTitle = h("h2", { class: "game-page__row-title" });
  const track = h("div", { class: ["card-grid", "game-page__track"], role: "group" });
  const el = h("section", { class: "game-page screen", hidden: true, "aria-label": "Ficha del juego" },
    h("div", { class: "game-page__top" }, body, panel),
    h("div", { class: "game-page__row" }, rowTitle, h("div", { class: "game-page__viewport" }, track)));

  let games = [];
  let at = 0;
  let options = { glyphs: {}, runningId: null, prepOf: null };
  let panelPrep = null; // lo que dice «iPhone» en el panel ahora
  let cancelExit = () => {};

  const item = () => games[at] ?? null;

  /** Lo tuyo con el juego, en vidrio. Solo esto se vuelve a pintar si cambia en qué va su pedido (`refresh`). */
  function paintPanel(it) {
    const extra = it.extra || {};
    const players = extra.players ? (Number(extra.players) > 1 ? `1 a ${extra.players} jugadores` : "1 jugador") : null;
    const stats = [
      ["Última vez", it.last_played ? lastPlayed(it.last_played).replace(/^Jugado /, "") : "Sin jugar"],
      ["Jugado", it.playtime >= 60 ? duration(it.playtime) : null],
      ["Jugadores", players],
      // Steam: si se juega con mando y cuánto ocupa (lo de consola siempre es con mando y no se mide).
      ["Mando", { full: "Completo", partial: "Parcial" }[extra.controller] ?? null],
      ["En disco", it.category === "steam" ? bytes(extra.size) : null],
      // Switch sin emulador: en qué va lo que tu Mac convierte para tu iPhone (lo pides en Opciones › Bajar al iPhone).
      ["iPhone", prepValue(it)],
    ].filter(([, v]) => v);
    const verdict = { Jugado: playtimeVerdict(it, games) };
    // QJ-B (Fernando, 3 dic 2026: «todas tienen un espacio blanco», «donde dice dónde se juega se corta»): cada pieza, el dato
    // y su nombre, en un renglón cada uno, sin aire de más; si no cabe, se achica antes de cortarse (regla 16).
    mount(panel, stats.map(([k, v]) => h("div", { class: "game-page__stat" }, fitLine(h("span", { class: "game-page__stat-label" }, k)),
      fitLine(h("strong", { class: "game-page__stat-value" }, v)),
      verdict[k] && fitLine(h("span", { class: "game-page__stat-verdict" }, verdict[k])))));
    panel.hidden = !stats.length;
    panelPrep = prepValue(it);
  }

  function prepValue(it) {
    const prep = options.prepOf?.(it) ?? null;
    return prep?.entry ? switchPrepWords(prep.entry, prep).value : null;
  }

  function paintPage() {
    const it = item();
    if (!it) return;
    const extra = it.extra || {};
    const g = options.glyphs;
    const alt = alternativeRunner(it);
    const title = h("h2", { class: "game-page__title" }, it.title);
    const logo = extra.logo ? h("img", { class: "game-page__logo", src: extra.logo, alt: it.title, decoding: "async" }) : null;
    logo?.addEventListener("error", () => logo.replaceWith(title), { once: true });
    // QJ-C (Fernando, 3 dic 2026, la misma que el iPhone): con arte de fondo propio, la caja del juego a la izquierda, donde
    // empieza la lectura, y el logo a su derecha. Sin fondo propio, el arte ya es la caja: solo el logo.
    const box = it.hero && it.image ? h("img", { class: "game-page__box", src: coverSrc(it.image), alt: "", decoding: "async" }) : null;
    box?.addEventListener("error", () => box.remove(), { once: true });
    // M5 (6 dic 2026): la sinopsis se corta en palabra entera y «…» (`clampWords`, como la ficha), no a media palabra con la
    // «…» del navegador («…abres paso a golp…»).
    const synopsis = extra.description ? h("p", { class: "game-page__synopsis" }) : null;
    mount(body,
      // TV más ligera (30 nov 2026): sin «Lo jugaste hace… · N h en total» arriba (lo dice el panel: Última vez, Jugado).
      Eyebrow(/^(Lo jugaste|Llevas)\b/.test(gameReason(it)) ? null : gameReason(it), { className: "game-page__reason" }),
      box ? h("div", { class: "game-page__head" }, box, logo || title) : logo || title,
      fitLine(h("p", { class: "game-page__facts" }, h("b", {}, it.subtitle || ""),
        ...[extra.year, genres(extra.genres || []).slice(0, 3).join(", "), extra.developer].filter(Boolean).map((f) => ` · ${f}`))),
      synopsis,
      h("div", { class: "button-row" },
        Button({ label: primaryLabel(it, options.runningId), glyph: g.select, variant: "primary", onPress: () => onAction?.("select", it) }),
        alt && it.id !== options.runningId && Button({ label: alt.name, ariaLabel: `Abrir con ${alt.name}`, glyph: g.alt, yields: true, onPress: () => onAction?.("alt", it) }),
        Button({ label: "Opciones", glyph: g.options, icon: "more", onPress: () => onAction?.("options", it) })));
    if (synopsis) clampWords(synopsis, extra.description);
    paintPanel(it);
    body.classList.remove("browse__main--switch");
    void body.offsetWidth;
    body.classList.add("browse__main--switch");
    onShow?.(it);
  }

  function paintRow() {
    [...track.children].forEach((card, i) => card.classList.toggle("is-focused", i === at));
    const card = track.children[at];
    if (card) {
      const room = track.parentElement.clientWidth;
      const left = card.offsetLeft - room * .3;
      track.style.transform = `translateX(${-Math.max(0, Math.min(left, track.scrollWidth - room))}px)`;
    }
  }

  /** `list`: los juegos de su consola (en el orden de Juegos); `item`: el que se abre. */
  function open(it, list, { glyphs = {}, runningId = null, consoleName = "", prepOf = null } = {}) {
    cancelExit();
    games = list?.length ? list : [it];
    at = Math.max(0, games.findIndex((g) => g.id === it.id));
    options = { glyphs, runningId, prepOf };
    rowTitle.textContent = consoleName ? `Más de ${consoleName}` : "Más juegos";
    fitLine(rowTitle);
    track.style.setProperty("--grid-ratio", String(systemRatio(it.system || it.category)));
    mount(track, games.map((g, i) => Card(g, { onPress: () => (i === at ? onAction?.("select", g) : go(i)) })));
    el.hidden = false;
    paintPage();
    requestAnimationFrame(paintRow);
  }

  function go(i) {
    if (i < 0 || i >= games.length || i === at) return false;
    at = i;
    paintPage();
    paintRow();
    onMove?.();
    return true;
  }

  function close() {
    if (el.hidden) return;
    cancelExit = hideAfterExit(el, "screen--leaving", 300);
    onClose?.();
  }

  function handle(action) {
    if (el.hidden || el.classList.contains("screen--leaving")) return false;
    if (action === "back") { close(); return true; }
    if (action === "left" || action === "right") return go(at + (action === "left" ? -1 : 1)) || "edge";
    if (action === "pageleft" || action === "pageright") return go(Math.max(0, Math.min(games.length - 1, at + (action === "pageleft" ? -5 : 5)))) || "edge";
    if (["select", "alt", "options"].includes(action)) {
      if (action === "alt" && !alternativeRunner(item())) return "edge";
      onAction?.(action, item());
      return true;
    }
    if (action === "menu" || action === "search" || action === "prevsection" || action === "nextsection") return false;
    return true;
  }

  const hints = (g) => [
    { glyph: g.select, label: primaryLabel(item() || {}, options.runningId) },
    games.length > 1 && { glyph: g.page, label: "Saltar 5", secondary: true },
    { glyph: g.back, label: "Atrás", end: true },
  ].filter(Boolean);

  /** Lo que cambió por fuera (en qué va lo que tu Mac convierte): solo el panel, y solo si cambió (sin animar la página). */
  function refresh() {
    const it = item();
    if (!el.hidden && it && prepValue(it) !== panelPrep) paintPanel(it);
  }

  return {
    el, open, close, handle, hints, refresh,
    get item() { return item(); },
    get isOpen() { return !el.hidden && !el.classList.contains("screen--leaving"); },
  };
}

import { api } from "../core/api.js";
import * as impressions from "../core/impressions.js";
import { h, mount } from "../core/dom.js";
import { playOf, primaryAction, titleOf } from "../core/foryou.js";
import { createForYouMosaic } from "./foryou-mosaic.js";
import { TonightBand } from "./entradas.js";
import { Button } from "./button.js";
import { EmptyState, ErrorState } from "./ui.js";

/**
 * «Para ti»: la sección a la izquierda del Inicio, el mosaico de lo tuyo mezclado (foryou-mosaic). Las listas (Top 10,
 * tendencias, premios, tus listas…) viven en Películas y series, con el orden del iPhone: antes también había un modo
 * «Listas» aquí y estaban repetidas en dos lugares.
 * A ve (con su episodio) o juega lo tuyo; Y abre «Más» (ficha, «No me interesa»). Si el logo es oscuro llega al enfocar.
 *
 * onWatch(play) · onTitle(ref) · onLaunch(item) · onMore(sugerencia) · onFocus(sugerencia | null) · onEdge()
 */
const EMPTY = "Agrega juegos o conecta Trakt (Ajustes › Cuentas).";
const SAMPLE_MS = 5000; // F0: cada cuánto se mira qué está en pantalla (no en cada tecla)

export function createForYou({ onWatch, onTitle, onLaunch, onMore, onDecide, onFocus, onEdge, onChange, covered = () => false, glyphs = () => ({}) }) {
  const notice = h("div", { class: "foryou__notice", role: "status" });
  const details = new Map(); // clave → { overview, facts, logo_dark }
  let detailTimer = 0;
  // F0 del motor fresco: lo que el mosaico tiene en pantalla, a lo más cada SAMPLE_MS (al abrir, al moverte y en la deriva).
  let sampledAt = 0;
  const sample = (force = false) => {
    if (el.hidden || el.classList.contains("is-parked") || (!force && Date.now() - sampledAt < SAMPLE_MS)) return;
    sampledAt = Date.now();
    impressions.shown("mosaic", mosaic.onScreen().filter((key) => key.startsWith("video:")));
  };
  const focused = (item) => {
    sample();
    onFocus?.(item);
    clearTimeout(detailTimer);
    if (item?.key) detailTimer = setTimeout(() => fetchDetails(item), 250);
  };
  const mosaic = createForYouMosaic({ onFocus: (item) => focused(item), onPick: (item) => activate(item), covered });
  // D5-A: «Decide por mí» (con «Desliza y guarda», el mazo) es la entrada de Explorar. Con el mando, el teclado o el mouse está en
  // el pie (X, que también se pica); con el dedo no hay pie, así que va este botón.
  const decide = onDecide && Button({ icon: "dice", label: "Decide por mí", onPress: () => onDecide() });
  decide?.classList.add("foryou__decide");
  // EN8 «Para esta noche» (PV-A): la banda fija debajo del mosaico. RT (o tocarla) baja a ella; LT, ↑ o B regresan al mosaico.
  const bandBox = h("div", { class: "foryou__band", hidden: true });
  const el = h("section", { class: "foryou is-parked", hidden: true, "aria-label": "Explorar" }, h("div", { class: "foryou__stage" }, mosaic.el), bandBox, notice, decide);
  let band = null; // «Para esta noche» (/api/foryou/tonight): { mood, items }
  let bandAt = -1; // la enfocada de la banda; -1: el foco está en el mosaico
  const bandItems = () => band?.items || [];
  // A sobre la banda abre la ficha de la enfocada, como tocar su arte en el iPhone (4 dic 2026: sin «Ver ahora»).
  const openPart = (i) => {
    const item = bandItems()[i];
    if (!item) return;
    note("tapped", [item.meta_id]);
    impressions.opened(item.meta_id);
    onTitle?.(titleOf(item));
  };
  function renderBand() {
    bandBox.hidden = !band;
    el.classList.toggle("foryou--band", !!band);
    if (!band) return mount(bandBox);
    if (!el.hidden && !el.classList.contains("is-parked")) impressions.shown("band", bandItems().map((i) => i.meta_id)); // F0
    mount(bandBox, TonightBand(band, { focused: bandAt,
      onPick: (i) => enterBand(i), onTitle: () => openPart(Math.max(0, bandAt)) }));
  }
  function enterBand(i = null) {
    if (!band) return false;
    mosaic.wake();
    bandAt = i ?? 0;
    mosaic.away(true);
    renderBand();
    onChange?.();
    return true;
  }
  function leaveBand() {
    bandAt = -1;
    mosaic.away(false);
    renderBand();
    focused(mosaic.current);
    onChange?.();
    return true;
  }
  function loadBand() {
    api.tonight().then((res) => {
      band = (res?.items?.length ?? 0) >= 2 ? res : null; // como el iPhone: con menos de dos no sale
      if (bandAt >= bandItems().length) bandAt = -1;
      renderBand();
      mosaic.relayout(); // la banda le quita alto al mosaico
    }, () => {});
  }

  let data = null;
  let loading = null;
  const motorWatchers = new Set(); // MO-A: el Inicio pinta el momento del turno que trae `motor` (home-screen.js)
  let loads = 0;
  let failed = false; // no llegó: A (o el botón) lo vuelve a pedir
  // Motor fresco (FR-3 B): el mosaico guardado no cambia bajo el dedo. Al acabar su turno (`motor.turn.ends`, de la TV) se
  // renueva al salir de Para ti o la próxima vez que vuelves, nunca en vivo (como el iPhone).
  const turnOver = () => Number(data?.motor?.turn?.ends) > 0 && Date.now() / 1000 >= Number(data.motor.turn.ends);

  function paint() {
    if (el.hidden || el.classList.contains("is-parked")) return; // oculta o estacionada: el mosaico no arranca
    mosaic.start();
    focused(mosaic.current);
    requestAnimationFrame(() => { sample(true); if (band) impressions.shown("band", bandItems().map((i) => i.meta_id)); }); // F0: lo que abre
  }

  function render() {
    if (!data) return;
    mosaic.setPool(data.mosaic || []);
    // RS-A: lo que el mosaico pone al frente al abrir: sus primeras tres películas y series, como «lo que abre» en el iPhone (3),
    // para que los dos índices se comparen (el reacomodo de filas usa 5 en la tele: FRESH_LEAD).
    const front = (data.mosaic || []).filter((i) => i.key?.startsWith("video:")).slice(0, 3).map((i) => i.key.slice(6));
    if (front.length) note("shown", front);
    mount(notice, !(data.mosaic || []).length && EmptyState({ icon: "spark", title: "Aún no hay nada que sugerirte", text: EMPTY, className: "foryou__message" }));
    paint();
  }

  /** Lo de «Para ti» (en segundo plano: al arrancar ya queda listo para cuando llegues). */
  function load({ force = false } = {}) {
    if (loading && !force) return loading;
    failed = false;
    if (!data) mount(notice, h("p", { class: "foryou__message foryou__message--waiting" }, "Buscando qué recomendarte…"));
    const mine = ++loads; // una carga vieja y lenta no pisa a una más nueva (F5, «foryou-changed»)
    loadBand();
    const request = api.forYou().then((res) => {
      if (mine !== loads) return;
      data = res;
      mount(notice);
      render();
      for (const fn of motorWatchers) fn(data?.motor ?? null);
    }, (err) => {
      if (mine === loads && !data) {
        // C5: qué pasó y qué no se perdió, con «Reintentar» que lo vuelve a pedir (A o el botón), no «Vuelve a entrar».
        failed = true;
        mount(notice, ErrorState({ title: "No pude traer Explorar", text: "Tus juegos y tus listas siguen aquí. Revisa tu internet y vuelve a intentarlo.",
          glyph: glyphs().select, onRetry: () => load({ force: true }), className: "foryou__message" }));
        onChange?.();
      }
    }).finally(() => { if (mine === loads) loading = null; });
    loading = request;
    return request;
  }

  async function fetchDetails(item) {
    const kind = item.kind === "game" ? null : item.kind;
    let info = details.get(item.key);
    if (!info) {
      try {
        info = await api.forYouDetails(item.key, kind);
      } catch {
        return;
      }
      details.set(item.key, info);
    }
    if (info.logo_dark) mosaic.setLogoDark(item.key, true);
  }

  /** RS-A: lo que pasa con lo recomendado se cuenta en la TV (no sale de ella). Un tropiezo no se nota. */
  const note = (event, ids) => api.relevanceNote(event, ids).catch(() => {});

  /** A: ver o jugar lo enfocado. */
  function activate(item) {
    if (!item) return "edge";
    const what = primaryAction(item);
    if (item.key?.startsWith("video:")) { note(what === "watch" ? "played" : "tapped"); impressions.opened(item.meta_id); }
    if (what === "watch") onWatch?.(playOf(item));
    else if (what === "title") onTitle?.(titleOf(item));
    else if (what === "play") onLaunch?.(item.item);
    else { onEdge?.(); return "edge"; } // un juego que no tienes: aquí solo se ve su descripción
    return true;
  }

  /** true = lo atendió (se movió o hizo algo) · "edge" · "exit" (B en el principio) · false = no es suyo. */
  function handle(action) {
    if (!data && failed && action === "select") { load({ force: true }); return true; } // «Reintentar»
    if (!data) return action === "back" ? "exit" : false;
    // Del ambiente: si la pieza que tenías sigue a la vista, se queda enfocada y el botón cuenta (A, Y, X, flechas);
    // si ya se fue, el primer botón solo despierta. Los que llevan a otro lado (sección, menú, buscar) siempre pasan.
    if (mosaic.ambient && ["prevsection", "nextsection", "menu", "search"].includes(action)) { mosaic.wake(); return false; }
    if (action === "alt" && onDecide) { mosaic.wake(); onDecide(); return true; } // X: «Decide por mí», también en ambiente (el pie lo dice)
    if (bandAt >= 0) { // EN8: en la banda
      if (action === "left") { if (bandAt > 0) { bandAt -= 1; renderBand(); return true; } return "edge"; }
      if (action === "right") { if (bandAt < bandItems().length - 1) { bandAt += 1; renderBand(); return true; } return "edge"; }
      if (action === "select") { openPart(bandAt); return true; }
      if (["up", "pageleft", "back"].includes(action)) return leaveBand();
      if (action === "down" || action === "pageright" || action === "options") return "edge";
      return false;
    }
    if (action === "pageright" && band) return enterBand();
    if (mosaic.ambient && mosaic.wake() === true) return true;
    mosaic.wake();
    if (action === "select") return activate(mosaic.current);
    if (action === "options") { if (mosaic.current) onMore?.(mosaic.current); return mosaic.current ? true : "edge"; }
    return mosaic.handle(action);
  }

  /** Pistas del pie. */
  function hints(g) {
    const end = { glyph: g.menu, label: "Menú", end: true, collapsible: true }; // como en todas las pantallas base (las secciones ya las enseña la barra de arriba)
    if (!data) return [failed && { glyph: g.select, label: "Reintentar", offscreen: true }, end].filter(Boolean); // el botón ya lo dice
    const decide = onDecide && { glyph: g.alt, label: "Decide por mí" }; // D5-A: la entrada de Explorar, siempre a la vista
    const pages = String(g.page || "").split(" ");
    // En la banda manda la banda (antes el pie seguía en «Explorar» si el mosaico estaba en ambiente).
    if (bandAt < 0 && mosaic.ambient) return [{ glyph: g.select, label: "Explorar" }, decide, end].filter(Boolean); // A entra al mosaico: el pie dice eso, no «Elegir»
    if (bandAt >= 0) return [{ glyph: g.select, label: "Ficha" }, pages[0] && { glyph: pages[0], label: "Volver al mosaico", secondary: true }, end].filter(Boolean);
    const toBand = band && pages[1] && { glyph: pages[1], label: "Para esta noche", secondary: true };
    const item = mosaic.current;
    return [item?.action && { glyph: g.select, label: item.action }, item && { glyph: g.options, label: "Opciones" },
      decide, toBand, end].filter(Boolean);
  }

  /** «No me interesa»: se quita de todos lados y no vuelve. */
  async function dismiss(item) {
    await api.forYouDismiss(item.key);
    mosaic.removeItem(item.key);
    if (data) data.mosaic = (data.mosaic || []).filter((i) => i.key !== item.key);
  }

  return {
    el, load, handle, hints, dismiss,
    show: () => { el.hidden = false; el.classList.remove("is-parked"); if (!data || (turnOver() && !loading)) load({ force: !!data }); paint(); },
    // Con Orbital quieta (main.js · prepareParked): de oculta a estacionada, para que su layout y sus imágenes se hagan en
    // tiempo libre y no al entrar. Al arrancar sigue oculta: sus ~50 imágenes competían con el Inicio.
    prepare: () => { el.hidden = false; },
    hide: () => { mosaic.stop(); el.classList.add("is-parked"); if (turnOver() && !loading) load({ force: true }); }, // estacionada, no hidden: conserva su layout (base.css); el turno nuevo se arma sin verse
    setGlyphs: () => paint(),
    wake: () => mosaic.wake(),
    /** Protector de pantalla: el mosaico (ya es lo único que hay). */
    screensaver: (on) => { mosaic.saver(on); mosaic.relayout(); paint(); }, // con o sin protector cambian los márgenes y la deriva
    /** MO-A: `fn(motor)` cada vez que llega lo de Para ti (el Inicio toma de ahí el momento del turno); devuelve cómo dejar de oír. */
    watchMotor: (fn) => { motorWatchers.add(fn); if (data) fn(data.motor ?? null); return () => motorWatchers.delete(fn); },
    /** ¿Ya acabó el turno con el que se armó lo que hay? (FR-3 B; el Inicio pide el momento nuevo sin verse). */
    turnOver: () => turnOver(),
    get loading() { return !!loading; },
    get current() { return bandAt >= 0 ? null : mosaic.current; },
    get loaded() { return !!data; },
  };
}

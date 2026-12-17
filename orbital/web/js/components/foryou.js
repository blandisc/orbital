import { api } from "../core/api.js";
import * as impressions from "../core/impressions.js";
import { h, mount } from "../core/dom.js";
import { playOf, primaryAction, titleOf } from "../core/foryou.js";
import { createForYouMosaic } from "./foryou-mosaic.js";
import { EmptyState, ErrorState } from "./ui.js";

/**
 * «Para ti»: la sección a la izquierda del Inicio, el mosaico de lo tuyo mezclado (foryou-mosaic), y nada más (EX-M, Fernando,
 * 11 dic 2026: «que explorar pase a ser mosaico y que solamente sea mosaico»). Las listas (Top 10, tendencias, premios, tus
 * listas…) y las entradas («Para esta noche», la saga, el momento, «¿No sabes qué ver?» con «Decide por mí») viven en
 * Películas y series, con el orden del iPhone.
 * A ve (con su episodio) o juega lo tuyo; Y abre «Más» (ficha, «No me interesa»). Si el logo es oscuro llega al enfocar.
 *
 * onWatch(play) · onTitle(ref) · onLaunch(item) · onMore(sugerencia) · onFocus(sugerencia | null) · onEdge()
 */
const EMPTY = "Agrega juegos o conecta Trakt (Ajustes › Cuentas).";
const SAMPLE_MS = 5000; // F0: cada cuánto se mira qué está en pantalla (no en cada tecla)

export function createForYou({ onWatch, onTitle, onLaunch, onMore, onFocus, onEdge, onChange, covered = () => false, glyphs = () => ({}) }) {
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
  const el = h("section", { class: "foryou is-parked", hidden: true, "aria-label": "Explorar" }, h("div", { class: "foryou__stage" }, mosaic.el), notice);

  let data = null;
  let loading = null;
  let loads = 0;
  let failed = false; // no llegó: A (o el botón) lo vuelve a pedir
  // Motor fresco (FR-3 B): el mosaico guardado no cambia bajo el dedo. Al acabar su turno (`motor.turn.ends`, de la TV) se
  // renueva al salir de Para ti o la próxima vez que vuelves, nunca en vivo (como el iPhone).
  const turnOver = () => Number(data?.motor?.turn?.ends) > 0 && Date.now() / 1000 >= Number(data.motor.turn.ends);

  function paint() {
    if (el.hidden || el.classList.contains("is-parked")) return; // oculta o estacionada: el mosaico no arranca
    mosaic.start();
    focused(mosaic.current);
    requestAnimationFrame(() => sample(true)); // F0: lo que abre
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
    const request = api.forYou().then((res) => {
      if (mine !== loads) return;
      data = res;
      mount(notice);
      render();
    }, (err) => {
      if (mine === loads && !data) {
        // C5: qué pasó y qué no se perdió, con «Reintentar» que lo vuelve a pedir (A o el botón), no «Vuelve a entrar».
        failed = true;
        // «Reintentar» es lo único que se puede hacer: lleva el foco (A lo hace) y el pie lo dice.
        mount(notice, ErrorState({ title: "No pude traer Explorar", text: "Tus juegos y tus listas siguen aquí. Revisa tu internet y vuelve a intentarlo.",
          glyph: glyphs().select, onRetry: () => load({ force: true }), className: "foryou__message", focused: true }));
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
    // Del ambiente: si la pieza que tenías sigue a la vista, se queda enfocada y el botón cuenta (A, Y, flechas);
    // si ya se fue, el primer botón solo despierta. Los que llevan a otro lado (sección, menú, buscar) siempre pasan.
    if (mosaic.ambient && ["prevsection", "nextsection", "menu", "search"].includes(action)) { mosaic.wake(); return false; }
    // I4 (ronda 2): en reposo solo despiertan A, Y y las flechas; Esc sale de Explorar a la primera (antes despertaba y hacían
    // falta tres) y los demás botones (X ya no tiene función aquí) no hacen nada.
    if (mosaic.ambient && action === "back") return "exit";
    if (mosaic.ambient && !["select", "options", "up", "down", "left", "right"].includes(action)) return false;
    if (mosaic.ambient && mosaic.wake() === true) return true;
    mosaic.wake();
    if (action === "select") return activate(mosaic.current);
    if (action === "options") { if (mosaic.current) {
      const item = mosaic.current;
      const paths = (data?.paths?.[item.meta_id] || []).map(({ id, why }) =>
        ({ why, ref: data.mosaic.find((i) => i.meta_id === id) })).filter((p) => p.ref);
      onMore?.({ ...item, paths });
    } return mosaic.current ? true : "edge"; }
    return mosaic.handle(action);
  }

  /** Pistas del pie. */
  function hints(g) {
    const end = { glyph: g.menu, label: "Menú", end: true, collapsible: true }; // como en todas las pantallas base (las secciones ya las enseña la barra de arriba)
    if (!data) return [failed && { glyph: g.select, label: "Reintentar" }, end].filter(Boolean); // el botón enfocado y el pie lo dicen
    if (mosaic.ambient) return [{ glyph: g.select, label: "Explorar" }, end]; // A entra al mosaico: el pie dice eso, no «Elegir»
    const item = mosaic.current;
    return [item?.action && { glyph: g.select, label: item.action }, item && { glyph: g.options, label: "Opciones" }, end].filter(Boolean);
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
    get current() { return mosaic.current; },
    get loaded() { return !!data; },
  };
}

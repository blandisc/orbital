import { h, hideAfterExit, mount, svg } from "../core/dom.js";
import { duration, genres as genreNames, runtime, withoutRank } from "../core/format.js";
import { ICONS } from "../core/icons.js";
import { sized } from "../core/images.js";
import { reducedMotion } from "../core/motion.js";
import { storage } from "../core/storage.js";
import { TONIGHT, today, tonightPick } from "../core/tonight.js";
import { tokenMs } from "../core/tokens.js";
import { Button } from "./button.js";
import { DecideBackdrop, DecideHead, DecideInfo, DecideModes, endsAt } from "./decide.js";
import { EmptyState, ErrorState, Pill } from "./ui.js";

/**
 * «¿Qué vemos hoy?» · Encuentra tu match perfecto, como el iPhone (MatchDeckScreen y MatchCard, «como Tinder», 1 nov 2026): un
 * mazo de cartas con tus propuestas de hoy, sin lo que ya viste ni lo que descartaste hace poco. La carta es el póster grande
 * con su porqué, su nombre, año · duración · tipo, sus géneros y su calificación de Trakt. Abajo, ✕ · ★ · ♥ con su color y
 * ▶ «Ver ya» (A): ← Paso (rojo; no vuelve en un mes), ↑ Para hoy (el azul de Orbital: guardada y primera en Mi lista hoy) y
 * → Guardar (verde; en «Tu match perfecto» de Trakt, sin Trakt en Mi lista). Al decidir, la carta se tiñe, asoma su sello y
 * sale volando hacia allá. Y su ficha · X deshace lo último. Sin ánimos (Fernando, 1 nov 2026: el mazo es uno solo, de todo).
 * Con el dedo o el ratón, los botones y la carta.
 *
 * load() → { cards: [{ meta_id, kind, title, image, hero, genres, why, year, runtime, rating }] } · save(card, add) → "match" | "none"
 * onOpen(card) · onPlay(card) · onSaved(card, where, err, { tonight }) · onMove · onClose · onReady (llegaron las cartas)
 * onShowKept(where): al terminar el mazo, «Ver las que guardaste» (where: "match" | "mylist")
 */
const DISCARDED = "match-discarded";
export const DISCARD_DAYS = 30;

/** Lo descartado que sigue fuera del mazo (un mes, como el iPhone); lo viejo se olvida. */
export function freshDiscards(all, now = Date.now()) {
  return Object.fromEntries(Object.entries(all || {}).filter(([, at]) => now - at < DISCARD_DAYS * 86_400_000));
}

/**
 * DS-B (ronda 3, 14 dic 2026): las cartas que el mazo enseñaría hoy (sin lo que descartaste este mes). La puerta «Desliza y
 * guarda» de «¿No sabes qué ver?» solo va si queda alguna: nunca una puerta a un mazo vacío.
 */
export function deckLeft(cards, all = storage.get(DISCARDED, {}), now = Date.now()) {
  const gone = freshDiscards(all, now);
  return (cards || []).filter((c) => c?.meta_id && !gone[c.meta_id]);
}

/** Cada dirección con su nombre, su sello y su color (DS.Match.pass · tonight · keep). */
const WAYS = {
  pass: { label: "Paso", stamp: "Paso", icon: "close", arrow: "left" },
  tonight: { label: "Para hoy", stamp: "Para hoy", icon: "pin", arrow: "up" }, // OT-5: ★ es calificar
  keep: { label: "Guardar", stamp: "Guardar", icon: "bookmark", arrow: "right" }, // lo guardado es el marcador (Guardado); ♥ es favoritos
};

/** Los filtros del mazo (Fernando, 3 nov 2026, como el iPhone): «Todo · Películas · Series» y un género. */
export const DECK_KINDS = [["", "Todo"], ["movie", "Películas"], ["series", "Series"]];
const genreKey = (g) => genreNames([g])[0];

/** Solo lo del tipo y el género elegidos ("" es todo; null, cualquier género), como `MatchDeckModel.filter`. */
export function deckFilter(cards, kind = "", genre = null) {
  return cards.filter((c) => (!kind || (kind === "series") === (c.kind === "series"))
    && (!genre || (c.genres || []).some((g) => genreKey(g) === genre)));
}

/** Los géneros del tipo elegido, de los que más hay a los que menos (como el iPhone). */
export function deckGenres(cards, kind = "") {
  const counts = new Map();
  for (const c of deckFilter(cards, kind)) for (const g of new Set((c.genres || []).map(genreKey))) counts.set(g, (counts.get(g) || 0) + 1);
  return [...counts.keys()].sort((a, b) => counts.get(b) - counts.get(a) || a.localeCompare(b, "es"));
}

export function createMatchDeck({ load, save, onOpen, onPlay, onSaved, onMove, onClose, onReady, onDecide = null, onShowKept = null }) {
  // AD-1: el mismo fondo que «Elige entre tres», difuminado y más oscuro: la carta es lo importante.
  const backdrop = DecideBackdrop({ soft: true });
  const saved = h("span", { class: "match__saved", hidden: true });
  const stage = h("div", { class: "match__stage" });
  const info = h("div", { class: "decide__info match__info" }); // AD-10: los datos a la izquierda, donde en «Elige entre tres»
  const actions = h("div", { class: "button-row decide__actions match__actions" });
  // D5-A (R2-7): el mazo es la segunda pestaña de Decide, con su mismo encabezado (AD-2); «Elige entre tres» (tocarla, o LB/RB)
  // regresa a la primera, igual que B.
  const modes = h("div", { class: "decide__modes", role: "tablist", "aria-label": "Cómo decidir" });
  DecideModes(modes, { on: 1, onPick: (i) => (i === 0 ? toDecide() : null) });
  const head = DecideHead(modes);
  head.el.append(saved);
  // Los filtros, arriba de las cartas: ↓ llega a ellos (◀ ▶ y A eligen; en «Género», ▲ ▼ lo cambian); B regresa.
  const filters = h("div", { class: "match__filters", role: "toolbar", "aria-label": "Filtros del mazo" });
  const el = h("section", { class: "match screen", hidden: true, "aria-label": "Decide por mí · Desliza y guarda" },
    backdrop.el, head.el, info, filters, stage);
  let total = 0; // AD-3: «4 de 20»

  let cards = []; // lo que se ve con los filtros de ahora (la de arriba primero)
  let pool = []; // todo el mazo de hoy que queda (sin lo que ya decidiste)
  let kind = "";
  let genre = null;
  let onFilters = false; // el foco en los filtros
  let filterAt = 0; // 0–2 el tipo, 3 «Género»
  let kept = []; // lo que guardaste en esta vuelta
  let keptWhere = null; // dónde quedó lo guardado: "match" (Tu match perfecto) o "mylist"
  let ending = null; // TB-35: el mazo se acabó; lo que sigue con A («Ver las que guardaste» o «Elige entre tres»)
  let last = null; // lo último (para X Deshacer): { card, how: "save" | "discard", where }
  let flying = false; // la carta va saliendo: lo siguiente espera a que llegue la otra
  let token = 0;
  let glyphs = {};
  let cancelExit = () => {};
  let failed = false; // no se pudo armar: A reintenta

  const discards = () => freshDiscards(storage.get(DISCARDED, {}));

  async function open(options = {}) {
    cancelExit();
    glyphs = options.glyphs || glyphs;
    el.hidden = false;
    kept = [];
    keptWhere = null;
    kind = "";
    genre = null;
    onFilters = false;
    last = null;
    flying = false;
    await refill();
  }

  async function refill() {
    const mine = ++token;
    failed = false;
    ending = null;
    mount(stage, h("div", { class: "match__card match__card--skeleton", "aria-label": "Cargando tus propuestas" }));
    paintActions();
    try {
      const res = await load();
      if (mine !== token) return;
      const gone = discards();
      const keptIds = new Set(kept.map((c) => c.meta_id));
      pool = (res.cards || []).filter((c) => !gone[c.meta_id] && !keptIds.has(c.meta_id));
      refilter();
    } catch (err) {
      if (mine !== token) return;
      cards = [];
      pool = [];
      failed = true;
      // C5: qué pasó y qué no se perdió, con «Reintentar» (A, o el botón); el texto del servidor no es el aviso.
      mount(stage, ErrorState({ title: "No pude armar el mazo", text: "Lo que guardaste sigue guardado. Revisa tu internet y vuelve a intentarlo.",
        glyph: glyphs.select, onRetry: () => refill() }));
      paintActions();
      return onReady?.();
    }
    paint();
    onReady?.(); // las pistas del pie, ya con la carta («Ver ya», «Ficha»)
  }

  /** El mazo con los filtros de ahora; si el género ya no hay en ese tipo, vuelve a todos (como el iPhone). */
  function refilter() {
    if (genre && !deckGenres(pool, kind).includes(genre)) genre = null;
    cards = deckFilter(pool, kind, genre);
    total = cards.length;
  }

  const filtered = () => !!kind || !!genre;

  function setFilter(next) {
    if ("kind" in next) kind = next.kind;
    if ("genre" in next) genre = next.genre;
    refilter();
    onMove?.();
    paint();
    onReady?.();
  }

  /** «Género ⌃⌄»: el siguiente (o el anterior) de los que hay; después del último, «Género» (todos). */
  function stepGenre(by = 1) {
    const list = [null, ...deckGenres(pool, kind)];
    const at = list.indexOf(genre);
    setFilter({ genre: list[(at + by + list.length) % list.length] });
  }

  function paintFilters() {
    // Un solo foco: con el foco en los filtros, la carta de arriba deja de estar enfocada (salían las dos: la prueba de
    // humo del foco quedó en rojo desde fea276d2).
    stage.querySelector(".match__card:not(.match__card--behind)")?.classList.toggle("is-focused", !onFilters);
    const focus = (i) => onFilters && filterAt === i && "is-focused";
    mount(filters, ...DECK_KINDS.map(([value, label], i) => Pill(kind === value ? `✓ ${label}` : label, { on: kind === value, tone: "outline",
      className: focus(i), tabindex: "-1", role: "tab", onClick: () => { filterAt = i; setFilter({ kind: value }); } })),
    Pill(`${genre || "Género"} ⌃⌄`, { on: !!genre, tone: "outline", className: focus(3), tabindex: "-1",
      "aria-label": genre ? `Género: ${genre}` : "Género", onClick: () => { filterAt = 3; stepGenre(1); },
      onContextmenu: (e) => { e.preventDefault(); filterAt = 3; stepGenre(-1); } }));
  }

  function paint() {
    paintFilters();
    saved.hidden = !kept.length;
    mount(saved, svg(ICONS.bookmark), String(kept.length));
    head.tick();
    const [top, next, after] = cards;
    backdrop.show(top?.hero || top?.image || null);
    ending = null;
    if (!top) {
      // TB-35 (sin callejones): el final dice qué lograste y ofrece con A lo que sigue: lo que guardaste o, sin nada
      // guardado, «Elige entre tres» (la otra pestaña).
      if (filtered() && !kept.length) {
        // Con filtros y nada que ver (o ya decidiste todas las que cumplen): lo dice y ofrece quitarlos (como el iPhone).
        ending = { label: "Quitar filtros", run: () => setFilter({ kind: "", genre: null }) };
        mount(info);
        mount(stage, EmptyState({ icon: "sliders", title: "Ninguna con estos filtros", text: "Prueba quitando un filtro.",
          action: { label: ending.label, glyph: glyphs.select, onPress: () => ending?.run() } }));
        return paintActions();
      }
      ending = kept.length && onShowKept
        ? { label: "Ver las que guardaste", run: () => onShowKept(keptWhere) }
        : { label: "Elige entre tres", run: () => toDecide() };
      // BL-17 (25 nov 2026): título, texto y botón juntos, en el vacío del sistema (antes el botón iba a la izquierda y su
      // explicación ~860 px a la derecha).
      mount(info);
      const action = { label: ending.label, glyph: glyphs.select, onPress: () => ending?.run() };
      mount(stage, EmptyState(kept.length
        ? { icon: "bookmark", title: "Ya viste todo el mazo", text: `Guardaste ${kept.length}. ${filtered()
          ? "Si quieres ver más, cambia tus filtros o vuelve mañana: el mazo cambia cada día." : "Mañana hay mazo nuevo."}`, action }
        : { icon: "list", title: "Ya viste todo el mazo", text: "Mañana hay mazo nuevo. Hoy, «Elige entre tres» te propone tres para tu noche.", action }));
      return paintActions();
    }
    const at = Math.max(1, total - cards.length + 1);
    const length = Number(top.runtime) > 0 ? duration(Number(top.runtime) * 60) : runtime(top.runtime);
    const facts = [withoutRank(top.why), top.kind === "series" ? "Serie" : top.kind === "movie" ? "Película" : null, top.year, length,
      genreNames(top.genres || []).slice(0, 2).join(", ")].filter(Boolean).join(" · ");
    mount(info, ...DecideInfo(top, { eyebrow: [`${at} de ${total}`, endsAt(top)].filter(Boolean).join(" · "), facts }), actions);
    // AD-10: el póster grande con las dos siguientes asomando detrás.
    mount(stage, after && Card(after, { behind: 2 }), next && Card(next, { behind: 1 }), Card(top));
    paintActions();
  }

  /** Una carta: el póster (sus datos van a la izquierda, AD-10), con su tinte y su sello para cuando sale volando. */
  function Card(c, { behind = 0 } = {}) {
    const poster = h("img", { class: "match__poster", src: sized(c.image || c.hero || "", 480), alt: "", decoding: "async" });
    poster.addEventListener("error", () => poster.remove(), { once: true });
    if (behind) return h("div", { class: ["match__card", "match__card--behind", `match__card--behind-${behind}`], "aria-hidden": "true" }, poster);
    // R3 (11 nov): la de arriba es lo enfocado del mazo (las flechas deciden sobre ella, no mueven el foco).
    return h("div", { class: ["match__card", !onFilters && "is-focused"], role: "button", tabindex: "-1", "aria-label": `${c.title}: ver la ficha`, onClick: () => onOpen?.(c) },
      poster,
      h("span", { class: "match__tint", "aria-hidden": "true" }),
      h("span", { class: "match__stamp", "aria-hidden": "true" }));
  }

  /** AD-6: una sola fila: «Ver ya» (A) sólido y ✕ · ★ · ♥ redondos con su botón del mando y su nombre. */
  function paintActions() {
    const top = cards[0];
    if (!top && ending) return mount(actions); // su botón va en el vacío, junto a lo que dice (BL-17)
    mount(actions, top && [
      Button({ label: "Ver ya", glyph: glyphs.select, variant: "primary", onPress: () => play() }),
      ...Object.entries(WAYS).map(([way, w]) => h("span", { class: ["match__act", `match__act--${way}`] },
        Button({ label: w.label, icon: w.icon, glyph: glyphs[w.arrow], onPress: () => decide(way) }))),
    ]);
  }

  /** La carta de arriba se tiñe, asoma su sello y sale volando hacia donde la mandaste; después, lo que toca. */
  function decide(way) {
    const top = cards[0];
    const node = stage.querySelector(".match__card:not(.match__card--behind)");
    if (!top || flying) return;
    const then = () => {
      flying = false;
      if (way === "pass") discard();
      else keep({ tonight: way === "tonight" }).catch((err) => onSaved?.(null, null, err, { tonight: way === "tonight" }));
    };
    if (!node || reducedMotion()) return then();
    flying = true;
    const stamp = node.querySelector(".match__stamp");
    if (stamp) stamp.textContent = WAYS[way].stamp;
    node.classList.add(`match__card--${way}`);
    setTimeout(then, tokenMs("--duration-base", el)); // lo que tarda en salir (DS.Match.flyOut: 220 ms)
  }

  function discard() {
    const top = cards.shift();
    if (!top) return;
    pool = pool.filter((c) => c !== top);
    storage.set(DISCARDED, { ...discards(), [top.meta_id]: Date.now() });
    last = { card: top, how: "discard" };
    onMove?.();
    paint();
  }

  async function keep({ tonight = false } = {}) {
    const top = cards.shift();
    if (!top) return;
    pool = pool.filter((c) => c !== top);
    kept.push(top);
    last = { card: top, how: "save" };
    if (tonight) storage.set(TONIGHT, { meta_id: top.meta_id, day: today() });
    paint();
    try {
      const where = await save(top, true);
      last.where = where;
      keptWhere = where;
      onSaved?.(top, where, null, { tonight });
    } catch (err) {
      // No se guardó: la carta vuelve arriba (lo dice el aviso de error de quien la guarda).
      kept = kept.filter((c) => c !== top);
      cards.unshift(top);
      pool.unshift(top);
      last = null;
      paint();
      throw err;
    }
  }

  /** X: deshace lo último (la carta vuelve arriba; si la guardaste, sale de donde se guardó). */
  async function undo() {
    if (!last) return false;
    const { card, how, where } = last;
    last = null;
    if (how === "discard") {
      const all = discards();
      delete all[card.meta_id];
      storage.set(DISCARDED, all);
    } else {
      kept = kept.filter((c) => c !== card);
      if (tonightPick() === card.meta_id) storage.set(TONIGHT, null);
      save(card, false, where).catch(() => {});
    }
    cards.unshift(card);
    pool.unshift(card);
    paint();
    return true;
  }

  function play(card = cards[0]) {
    if (card) onPlay?.(card);
  }

  /** A «Elige entre tres»: el mazo se cierra y Decide (abierta debajo) queda a la vista. */
  function toDecide() {
    if (onDecide) onDecide(cards[0] || null);
    else close();
  }

  function close() {
    if (el.hidden) return;
    token++;
    cancelExit = hideAfterExit(el, "screen--leaving", 300);
    onClose?.();
  }

  function handle(action) {
    if (el.hidden || el.classList.contains("screen--leaving")) return false;
    if (action === "back") { close(); return true; }
    if (action === "menu" || action === "search") return false;
    if (action === "prevsection" || action === "nextsection") { toDecide(); return true; } // AD-11: LB/RB, la otra pestaña
    if (onFilters) return handleFilters(action);
    if (action === "down" && !failed) { onFilters = true; filterAt = Math.max(0, DECK_KINDS.findIndex(([v]) => v === kind)); onMove?.(); paint(); onReady?.(); return true; }
    if (action === "left") { decide("pass"); return true; }
    if (action === "right") { decide("keep"); return true; }
    if (action === "up") { decide("tonight"); return true; }
    if (action === "select") { if (failed) refill(); else if (cards[0]) play(); else ending?.run(); return true; }
    if (action === "options") { if (cards[0]) onOpen?.(cards[0]); return true; }
    if (action === "alt") { undo(); return true; }
    return true;
  }

  /** En los filtros: ◀ ▶ entre «Todo · Películas · Series · Género», A elige (en «Género», el siguiente), ▲ ▼ en «Género»
   * lo cambian; B (o ↓ fuera de «Género») regresa a las cartas. */
  function handleFilters(action) {
    if (action === "back" || (action === "down" && filterAt < 3)) { onFilters = false; onMove?.(); paint(); onReady?.(); return true; }
    if (action === "left" || action === "right") {
      const next = filterAt + (action === "right" ? 1 : -1);
      if (next < 0 || next > 3) return true;
      filterAt = next;
      onMove?.();
      paint();
      onReady?.();
      return true;
    }
    if (filterAt === 3 && (action === "up" || action === "down")) { stepGenre(action === "down" ? 1 : -1); return true; }
    if (action === "select") {
      if (filterAt === 3) stepGenre(1);
      else setFilter({ kind: DECK_KINDS[filterAt][0] });
      return true;
    }
    return true;
  }

  // El pie: A y ◀ ▲ ▶ ya los dicen los botones de la izquierda.
  const hints = (g) => (onFilters ? [{ glyph: g.sides, label: "Mover" },
    filterAt === 3 ? { glyph: `${g.up}${g.down}`, label: "Cambiar género" } : { glyph: g.select, label: "Elegir" },
    { glyph: g.back, label: "Volver a las cartas", end: true }] : [failed && { glyph: g.select, label: "Reintentar", offscreen: true }, // el botón ya lo dice
    cards[0] && { glyph: g.options, label: "Ficha" }, !failed && { glyph: g.down, label: "Filtros" }, { glyph: g.section, label: "Elige entre tres" },
    last && { glyph: g.alt, label: "Deshacer" }, { glyph: g.back, label: "Atrás", end: true }].filter(Boolean));

  return { el, open, close, handle, hints, play, get isOpen() { return !el.hidden && !el.classList.contains("screen--leaving"); } };
}

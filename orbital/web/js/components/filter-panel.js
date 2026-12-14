import { h, hideAfterExit, mount, svg } from "../core/dom.js";
import { ICONS } from "../core/icons.js";
import { sized } from "../core/images.js";
import { storage } from "../core/storage.js";
import { Button } from "./button.js";
import { DecideBackdrop, DecideHead } from "./decide.js";
import { Pill, Segmented } from "./ui.js";

/**
 * La búsqueda avanzada (FA-1, Fernando, 16 nov 2026: «dale una pulida mucho mayor»), en la misma línea que «Decide por mí»:
 * PA3-A (23 nov 2026): se llama como en el iPhone («Búsqueda avanzada», antes «Filtro avanzado»), se abre también desde Buscar
 * y suma «Tiempo» y «Ocultar lo que ya vi». Premios y Estudios siguen solo en el iPhone (decidido).
 * arriba su encabezado con lo que llevas elegido y el reloj, de fondo el arte del primer resultado. A la izquierda las nueve
 * preguntas en acordeón —solo la enfocada se abre con sus píldoras; las demás dicen su valor en un renglón, con su color— y a
 * la derecha, en vivo, cuántos hay y los primeros pósters: ves lo que estás armando antes de abrirlo.
 *   ↑↓ pregunta · ◀▶ elige (al instante) · A la siguiente pregunta · Y (o «Ver N resultados») los resultados · X borra · B cierra
 * BA-G (Fernando, 14 dic 2026: «que pueda escoger que sea terror y comedia o terror o comedia… y que sea como el iPhone»):
 * Género elige varios. En sus píldoras ◀▶ mueven y A marca o quita; con dos o más, debajo, «Todos · Cualquiera» (un
 * `Segmented`: ◀▶ eligen al instante, como las demás preguntas) dice si van todos a la vez o cualquiera de ellos.
 *
 * preview(filter) → { total, items } · onResults(filter, label) · onMove · onClose
 */
export const FILTERS = [
  { id: "kind", label: "Qué tipo", icon: "movie", hue: "orbital", options: [["movie", "Películas"], ["series", "Series"]] },
  // Varios a la vez (BA-G): `multi`, sin «Cualquiera» entre sus píldoras (sin ninguna marcada, es cualquiera).
  { id: "genres", multi: true, label: "Género", icon: "tag", hue: "coral", options: [["accion", "Acción"], ["aventura", "Aventura"],
    ["animacion", "Animación"], ["comedia", "Comedia"], ["crimen", "Crimen"], ["documental", "Documental"], ["drama", "Drama"],
    ["familia", "Familia"], ["fantasia", "Fantasía"], ["terror", "Terror"], ["misterio", "Misterio"], ["romance", "Romance"],
    ["ciencia-ficcion", "Ciencia ficción"], ["suspenso", "Suspenso"]] },
  // «Tiempo», como el iPhone: en películas, cuánto dura; en series, el capítulo (Cortita ≤ 30 min, Normal 30–50, Para echarse más).
  { id: "length", label: "Tiempo", icon: "clock", hue: "cielo", options: [["", "Cualquiera"], ["short", "Cortita"], ["regular", "Normal"], ["long", "Para echarse"]] },
  { id: "decade", label: "Época", icon: "calendar", hue: "rosa", options: [["", "Cualquiera"], ["2020", "Los 2020"], ["2010", "Los 2010"],
    ["2000", "Los 2000"], ["1990", "Los 90"], ["1980", "Los 80"], ["old", "Antes de 1980"]] },
  { id: "rating", label: "Calificación", icon: "star", hue: "lima", options: [["", "Cualquiera"], ["6", "6 o más"], ["7", "7 o más"], ["8", "8 o más"]] },
  { id: "fame", label: "Fama", icon: "trend", hue: "verde", options: [["", "Cualquiera"], ["known", "Muy conocidas"], ["hidden", "Joyas escondidas"]] },
  { id: "platform", label: "Dónde verla", icon: "tv", hue: "orbital", options: [["", "Donde sea"], ["netflix", "Netflix"], ["disney", "Disney+"], ["hbo", "HBO Max"]] },
  { id: "country", label: "País", icon: "home", hue: "lavanda", options: [["", "Cualquiera"], ["MX", "México"], ["US", "Estados Unidos"],
    ["GB", "Reino Unido"], ["KR", "Corea"], ["JP", "Japón"], ["ES", "España"], ["FR", "Francia"]] },
  // Con Trakt: lo que ya viste no sale (como «Ocultar lo que ya vi» del iPhone).
  { id: "unseen", label: "Ocultar lo que ya vi", icon: "hide", hue: "verde", options: [["", "No"], ["hide", "Sí"]] },
];
/** Cómo se juntan los géneros (BA-G): sus palabras, en un solo lugar. «all» = todos a la vez (TMDB «,»; el de siempre, como
 * el iPhone) · «any» = cualquiera de ellos («|»). `join`: cómo se leen juntos («Terror y Comedia», «Terror o Comedia»). */
export const GENRE_MODES = [
  { id: "all", label: "Todos", join: "y", hint: "Que tenga todos a la vez" },
  { id: "any", label: "Cualquiera", join: "o", hint: "Que tenga al menos uno" },
];
const KEY = "orbital.filter";
const EMPTY = { kind: "movie", genres: [], genres_mode: "all", length: "", decade: "", rating: "", fame: "", platform: "", country: "", unseen: "" };
const PREVIEW = 8; // los pósters de la derecha: dos renglones de cuatro (más grandes que diez)
const TRY_REMOVING = 5; // con cero: cuántas salidas se prueban (quitar un filtro o un género, o «Cualquiera») para sugerir una

/** TMDB no cuenta más allá de 20 001 por tipo (como `FilterCount.cap` del iPhone): de ahí, «Más de 20,000». */
export const COUNT_CAP = 20000;

/** Cuántos, al estilo de México (y del iPhone, `Strings.count`): «8,506», «Más de 20,000». */
export const countText = (total) => (total > COUNT_CAP ? `Más de ${COUNT_CAP.toLocaleString("es-MX")}` : total.toLocaleString("es-MX"));

/** «Ver hasta…»: el total de TMDB es un máximo cuando después se quitan títulos (series cuyo capítulo no cabe en «Tiempo», o lo
 * que ya viste), como el iPhone con Letterboxd o la duración de series. */
export const countIsUpTo = (f) => (f.kind === "series" && !!f.length) || f.unseen === "hide";

/** El botón de resultados, con las palabras del iPhone (Fernando, 2 nov 2026): «Ver 1,240 resultados», «Ver hasta 860
 * resultados», «Ver 1 resultado» y, con cero, «Nada con estos filtros». */
export function resultsLabel(total, upTo = false) {
  if (total === 0) return "Nada con estos filtros";
  const n = total > COUNT_CAP ? `más de ${COUNT_CAP.toLocaleString("es-MX")}` : countText(total);
  return `Ver ${upTo ? "hasta " : ""}${n} ${total === 1 ? "resultado" : "resultados"}`;
}

/** Los géneros en palabras (BA-G): «Terror y Comedia», «Terror, Comedia o Drama»; sin ninguno, null. */
export function genresText(f) {
  const row = FILTERS.find((r) => r.id === "genres");
  const names = (f.genres || []).map((slug) => row.options.find(([v]) => v === slug)?.[1]).filter(Boolean);
  if (!names.length) return null;
  const join = (GENRE_MODES.find((m) => m.id === f.genres_mode) || GENRE_MODES[0]).join;
  return names.length === 1 ? names[0] : `${names.slice(0, -1).join(", ")} ${join} ${names.at(-1)}`;
}

/** Lo guardado de antes (un solo `genre`) pasa a la lista de ahora; un modo que no existe, a «Todos». */
export function normalizeFilter(saved = {}) {
  const { genre, ...rest } = saved || {};
  const f = { ...EMPTY, ...rest };
  if (!Array.isArray(f.genres)) f.genres = [];
  if (!f.genres.length && genre) f.genres = [genre];
  const known = new Set(FILTERS.find((r) => r.id === "genres").options.map(([v]) => v));
  f.genres = [...new Set(f.genres.filter((g) => known.has(g)))];
  if (!GENRE_MODES.some((m) => m.id === f.genres_mode)) f.genres_mode = "all";
  return f;
}

/** Lo elegido en palabras, para el título de los resultados: «Series · Terror y Comedia · Los 90». */
export function filterLabel(f) {
  return FILTERS.map((row) => {
    if (row.multi) return genresText(f);
    const value = f[row.id] ?? "";
    if (row.id !== "kind" && !value) return null;
    if (row.id === "unseen") return "Sin lo que ya viste";
    return row.options.find(([v]) => v === value)?.[1] ?? null;
  }).filter(Boolean).join(" · ");
}

/**
 * C7 con cero: las salidas que se prueban, en orden (BA-G): con varios géneros en «Todos», pasar a «Cualquiera»; quitar cada
 * género por separado; y quitar cada uno de los demás filtros puestos. Cada una: { patch, say(n), button }.
 */
export function rescueTries(f, limit = TRY_REMOVING) {
  const quit = (label, patch) => ({ patch, say: (n) => `Quita «${label}» y ves ${n}.`, button: `Quitar «${label}»` });
  const any = GENRE_MODES.find((m) => m.id === "any");
  const genres = FILTERS.find((r) => r.multi);
  const chosen = f.genres || [];
  const tries = chosen.length > 1 && f.genres_mode !== "any"
    ? [{ patch: { genres_mode: any.id }, say: (n) => `Con «${any.label}» ves ${n}.`, button: `Cambiar a «${any.label}»` }] : [];
  // Con «Cualquiera» y varios, quitar un género nunca da más (es «o»): no gasta intentos y deja probar los demás filtros (como
  // el iPhone, 14 dic 2026).
  const anyOf = chosen.length > 1 && f.genres_mode === "any";
  if (!anyOf) for (const slug of chosen) tries.push(quit(genres.options.find(([v]) => v === slug)?.[1] ?? slug, { genres: chosen.filter((g) => g !== slug) }));
  for (const row of FILTERS.filter((r) => r.id !== "kind" && !r.multi && f[r.id])) {
    tries.push(quit(row.options.find(([v]) => v === f[row.id])?.[1] ?? f[row.id], { [row.id]: "" }));
  }
  return tries.slice(0, limit);
}

export function createFilterPanel({ preview, onResults, onMove, onClose, onChange }) {
  const backdrop = DecideBackdrop({ soft: true });
  const head = DecideHead(h("span", { class: "filter__spacer" }), { title: "Búsqueda avanzada", icon: "sliders" });
  const rows = h("div", { class: "filter__rows", role: "list" });
  const actions = h("div", { class: "button-row filter__actions" }); // pasada de UX (16 nov): bajo las preguntas, donde ↓ llega
  const side = h("div", { class: "filter__side" });
  const el = h("section", { class: "filter screen", hidden: true, "aria-label": "Búsqueda avanzada" },
    backdrop.el, head.el, h("div", { class: "filter__body" }, h("div", { class: "filter__main" }, rows, actions), side));

  let filter = normalizeFilter(storage.get(KEY, {}));
  let at = 0; // la pregunta enfocada; FILTERS.length = «Ver N resultados»
  // En Género (BA-G): `sub` dice si el foco va en sus píldoras («chips», `pick` la enfocada) o en «Todos · Cualquiera» («mode»).
  const GENRES = FILTERS.findIndex((row) => row.multi);
  let sub = "chips";
  let pick = 0;
  let found = null; // { total, items } | Error | null (contando)
  let rescue = null; // con cero: { patch, say, button, total } la salida que devuelve más (C7) · null si no hay o aún no se sabe
  let counting = false; // contando de nuevo: lo de antes se queda atenuado (no brinca a «…»)
  let token = 0;
  let timer = 0;
  let glyphs = {};
  let cancelExit = () => {};

  const valueOf = (row) => filter[row.id] ?? "";
  const indexOf = (row) => Math.max(0, row.options.findIndex(([v]) => v === valueOf(row)));
  const isSet = (row) => (row.multi ? filter.genres.length > 0 : !!valueOf(row));
  const active = () => FILTERS.filter((row) => row.id !== "kind" && isSet(row)).length;
  const several = () => filter.genres.length > 1; // «Todos · Cualquiera» solo con dos o más
  const modeOf = () => GENRE_MODES.find((m) => m.id === filter.genres_mode) || GENRE_MODES[0];

  /** Llegar a una pregunta: a Género desde arriba, a sus píldoras; desde abajo, a «Todos · Cualquiera» si está. */
  function goTo(next) {
    if (next === GENRES && at !== GENRES) {
      sub = next < at && several() ? "mode" : "chips";
      // M·B11 (ronda 3): al llegar, el foco va a la primera marcada (antes siempre a «Acción», aunque marcaste «Terror»).
      const first = FILTERS[GENRES].options.findIndex(([v]) => filter.genres.includes(v));
      pick = Math.max(0, first);
    }
    at = next;
  }

  function open(options = {}) {
    cancelExit();
    glyphs = options.glyphs || glyphs;
    el.hidden = false;
    at = 0;
    paint();
    refresh();
  }

  /** ◀▶: elige la de al lado en la pregunta enfocada (sin dar la vuelta), y la vista previa se pone al día. */
  function step(delta) {
    const row = FILTERS[at];
    const next = indexOf(row) + delta;
    if (next < 0 || next >= row.options.length) return "edge";
    choose(row, row.options[next][0]);
    return true;
  }

  function choose(row, value) {
    update({ [row.id]: value });
  }

  function update(patch) {
    filter = { ...filter, ...patch };
    if (!several() && sub === "mode") sub = "chips";
    storage.set(KEY, filter);
    paint();
    refresh();
    onMove?.();
  }

  /** A (o un toque) en una píldora de Género: la marca o la quita; las demás se quedan. */
  function toggleGenre(slug) {
    const on = filter.genres.includes(slug);
    update({ genres: on ? filter.genres.filter((g) => g !== slug) : [...filter.genres, slug] });
  }

  /** ◀▶ en Género: en sus píldoras, mueve el foco (sin elegir); en «Todos · Cualquiera», elige al instante. */
  function stepGenres(delta) {
    const row = FILTERS[GENRES];
    if (sub === "mode") {
      const next = GENRE_MODES.indexOf(modeOf()) + delta;
      if (next < 0 || next >= GENRE_MODES.length) return "edge";
      update({ genres_mode: GENRE_MODES[next].id });
      return true;
    }
    const next = pick + delta;
    if (next < 0 || next >= row.options.length) return "edge";
    pick = next;
    paint();
    onMove?.();
    return true;
  }

  /** Cuántos hay y los primeros, cuando dejas de moverte (no se le pregunta a TMDB en cada paso). */
  function refresh() {
    clearTimeout(timer);
    const mine = ++token;
    counting = true;
    rescue = null;
    paintSide();
    timer = setTimeout(async () => {
      try {
        const res = await preview(filter);
        if (mine !== token) return;
        found = { total: res.total ?? (res.items || []).length, items: (res.items || []).slice(0, PREVIEW) };
        counting = false;
        rescue = null;
        backdrop.show(found.items[0]?.hero || found.items[0]?.image || null);
        if (found.total === 0) findRescue(mine);
      } catch (err) {
        if (mine !== token) return;
        found = err instanceof Error ? err : new Error(String(err));
        counting = false;
      }
      paintSide();
    }, 350);
  }

  /**
   * C7: con cero, prueba quitar cada filtro puesto (hasta TRY_REMOVING, la cuenta la da el servidor) y se queda con el que
   * devuelve más: «Quita «Terror» y ves 12». Lo prueba en segundo plano; mientras, la frase de siempre.
   */
  async function findRescue(mine) {
    const tries = await Promise.all(rescueTries(filter).map((t) => preview({ ...filter, ...t.patch })
      .then((res) => ({ ...t, total: res.total ?? (res.items || []).length, items: (res.items || []).slice(0, PREVIEW) }), () => null)));
    if (mine !== token) return;
    // Con un filtro que se aplica después de la cuenta («Ocultar lo que ya vi», el «Tiempo» de una serie) la cifra es un tope:
    // una salida que no trae ni un título no se ofrece (prometía «ves 40» y luego no había nada).
    const real = (t) => t && t.total > 0 && (!countIsUpTo({ ...filter, ...t.patch }) || t.items.length > 0);
    rescue = tries.filter(real).sort((a, b) => b.total - a.total)[0] || null;
    if (rescue) paintSide();
  }

  /** «Quitar «Terror»» o «Cambiar a «Cualquiera»»: solo eso cambia (lo demás se queda). */
  function removeRescue() {
    if (!rescue) return false;
    update(rescue.patch);
    return true;
  }

  function paint() {
    head.tick();
    mount(rows, FILTERS.map((row, i) => {
      const open = i === at;
      const value = row.multi ? genresText(filter) || "Cualquiera" : row.options[indexOf(row)][1];
      const changed = row.id === "kind" || isSet(row); // el tipo siempre es una elección: en color
      return h("div", { class: ["filter__row", open && "filter__row--open", changed && "filter__row--on"], role: "listitem",
        "data-hue": row.hue, onClick: () => { if (at !== i) { goTo(i); paint(); onMove?.(); } } },
      h("span", { class: "filter__icon", "aria-hidden": "true" }, svg(ICONS[row.icon] || ICONS.list)),
      h("span", { class: "filter__label" }, row.label),
      !open && h("span", { class: "filter__value" }, value),
      ...(open ? (row.multi ? genreOptions(row) : [singleOptions(row)]) : []));
    }));
    rows.querySelector(".filter__row--open")?.scrollIntoView({ block: "nearest" });
    paintSide();
    requestAnimationFrame(wholeRows);
  }

  /** V4 (ronda 3): una pregunta a medias en la orilla de la lista («Dónde verla» cortada a media letra encima de los botones;
   *  «Época» con letra muy grande) no se ve: o entera o nada. La lista sigue deslizándose a la abierta. */
  function wholeRows() {
    const box = rows.getBoundingClientRect();
    for (const row of rows.children) {
      const r = row.getBoundingClientRect();
      row.classList.toggle("filter__row--cut", r.top < box.top - 1 || r.bottom > box.bottom + 1);
    }
  }
  addEventListener("resize", () => { if (!el.hidden) requestAnimationFrame(wholeRows); });
  rows.addEventListener("scroll", () => requestAnimationFrame(wholeRows), { passive: true });

  /** La enfocada se abre: sus respuestas en píldoras, la elegida con ✓ y con el foco (◀▶ eligen al instante). */
  function singleOptions(row) {
    return h("div", { class: "filter__options", role: "tablist", "aria-label": row.label }, row.options.map(([v, label]) => {
      const on = valueOf(row) === v;
      return Pill(on ? `✓ ${label}` : label, { on, tone: "outline", className: on && "is-focused", tabindex: "-1", role: "tab",
        onClick: (e) => { e.stopPropagation(); choose(row, v); } });
    }));
  }

  /** Género (BA-G): las marcadas con ✓ (varias), el foco aparte (◀▶ lo mueven, A marca o quita); con dos o más, debajo,
   * «Todos · Cualquiera» y qué quiere decir lo elegido. */
  function genreOptions(row) {
    const chips = h("div", { class: "filter__options", role: "group", "aria-label": row.label }, row.options.map(([v, label], k) => {
      const on = filter.genres.includes(v);
      return Pill(on ? `✓ ${label}` : label, { on, tone: "outline", className: sub === "chips" && k === pick && "is-focused", tabindex: "-1",
        "aria-pressed": on ? "true" : "false", onClick: (e) => { e.stopPropagation(); sub = "chips"; pick = k; toggleGenre(v); } });
    }));
    if (!several()) return [chips];
    const mode = modeOf();
    const seg = Segmented(GENRE_MODES.map((m) => ({ id: m.id, label: m.label, on: m === mode })),
      { onPick: (c) => { sub = "mode"; if (c.id === filter.genres_mode) { paint(); onMove?.(); } else update({ genres_mode: c.id }); } });
    if (sub === "mode") seg.querySelector(".pill--on")?.classList.add("is-focused");
    seg.setAttribute("aria-label", "Cómo se juntan los géneros");
    return [chips, h("div", { class: ["filter__mode", sub === "mode" && "filter__mode--focused"] }, seg,
      h("span", { class: "filter__mode-hint" }, mode.hint))];
  }

  function paintSide() {
    const g = glyphs;
    const failed = found instanceof Error;
    const total = found && !failed ? found.total : null;
    const none = total === 0 && !counting;
    const waiting = found === null;
    const label = waiting ? "Contando títulos…" : failed ? "Reintentar" : resultsLabel(total, countIsUpTo(filter));
    // Blanco solo con el foco (el blanco es el foco en Orbital); mientras eliges, de vidrio, con su Y a la vista. Contando, el
    // botón espera (C1): su ícono gira y dice qué hace.
    const go = Button({ label, variant: at === FILTERS.length ? "primary" : "ghost", glyph: g.options, busy: waiting, onPress: () => (failed ? refresh() : results()) });
    go.classList.toggle("is-focused", at === FILTERS.length);
    const posters = found && !failed ? found.items : [];
    // B8 (ronda 3): con cero, la salida va junto al «0» y su explicación (antes abajo a la izquierda, lejos de lo que la
    // explica) y a la derecha se ve, atenuado, lo que trae: «Con «Cualquiera» ves 740» con sus pósters.
    const fix = none && rescue ? Button({ label: rescue.button, glyph: g.options, variant: "primary",
      onPress: () => removeRescue() }) : null;
    if (fix) fix.classList.toggle("is-focused", at === FILTERS.length);
    const wall = none ? (rescue?.items || []) : posters;
    mount(side,
      h("div", { class: ["filter__count", (counting || found === null) && "filter__count--counting"] },
        h("strong", { class: "filter__total" }, found === null ? "…" : failed ? "—" : countText(total)),
        // C9: qué prepara · C5: qué pasó, en palabras de Orbital (Y abre los títulos igual) · C7: con cero, qué quitar.
        h("span", { class: "filter__total-label" }, found === null ? "Contando títulos…" : failed
          ? "No pude contarlos ahora; tus filtros siguen puestos." : none
          ? (rescue ? rescue.say(countText(rescue.total)) : "Nada con estos filtros. Prueba quitar uno (X borra todos).")
          : `${total === 1 ? "título" : "títulos"}${active() ? " con lo que elegiste" : ""}`),
        fix && h("div", { class: "button-row filter__rescue-row" }, fix)),
      // Con cero y sin salida, sin muro (las cajas vacías parecían «cargando»); con salida, sus pósters, atenuados.
      (!none || wall.length > 0) && h("div", { class: ["filter__wall", (counting || found === null) && "filter__wall--loading",
        none && "filter__wall--other"], "aria-hidden": "true" },
        Array.from({ length: PREVIEW }, (_, i) => {
          const p = wall[i];
          return p?.image ? h("img", { class: "filter__poster", src: sized(p.image, 240), alt: "", loading: "lazy", decoding: "async" })
            : h("span", { class: "filter__poster filter__poster--empty" });
        })));
    // V12 (ronda 3): «Borrar filtros», un botón con su nombre al lado (antes un redondo con la X montada en su orilla y
    // pegada a su nombre).
    const erase = (primary) => Button({ label: "Borrar filtros", glyph: g.alt, variant: primary ? "primary" : "ghost", onPress: () => clear() });
    mount(actions, none ? [erase(!rescue)] : [go, active() > 0 && erase(false)]);
    onChange?.(); // el pie depende de la cuenta (con cero, A hace la salida): se pone al día cuando llega
  }

  function results() {
    if (found?.total === 0) return;
    const many = found && !(found instanceof Error) ? `${countText(found.total)} ${found.total === 1 ? "título" : "títulos"} · ` : "";
    onResults?.({ ...filter }, `${many}${filterLabel(filter)}`);
  }

  function clear() {
    filter = { ...EMPTY, kind: filter.kind };
    sub = "chips";
    storage.set(KEY, filter);
    paint();
    refresh();
    onMove?.();
  }

  function close() {
    if (el.hidden) return;
    token++;
    clearTimeout(timer);
    cancelExit = hideAfterExit(el, "screen--leaving", 300);
    onClose?.();
  }

  function handle(action) {
    if (el.hidden || el.classList.contains("screen--leaving")) return false;
    if (action === "back") { close(); return true; }
    if (action === "menu" || action === "search") return false;
    if (action === "options") { // Y: los resultados (con cero, quitar el sugerido; sin cuenta, «Reintentar»)
      if (found instanceof Error) refresh();
      else if (!(found?.total === 0 && removeRescue())) results();
      return true;
    }
    if (action === "alt") { clear(); return true; }
    if (action === "up" || action === "down") {
      // En Género, ↓ de sus píldoras baja a «Todos · Cualquiera» (si está) y ↑ regresa, antes de cambiar de pregunta.
      if (at === GENRES && several() && sub === (action === "down" ? "chips" : "mode")) {
        sub = action === "down" ? "mode" : "chips";
        paint();
        onMove?.();
        return true;
      }
      const next = Math.max(0, Math.min(FILTERS.length, at + (action === "up" ? -1 : 1)));
      if (next === at) return "edge";
      goTo(next);
      paint();
      onMove?.();
      return true;
    }
    if (action === "left" || action === "right") {
      if (at === FILTERS.length) return "edge";
      return at === GENRES ? stepGenres(action === "left" ? -1 : 1) : step(action === "left" ? -1 : 1);
    }
    if (action === "select") {
      if (at === FILTERS.length) { if (found?.total === 0) removeRescue(); else results(); } // con cero, A hace la salida
      else if (at === GENRES && sub === "chips") toggleGenre(FILTERS[GENRES].options[pick][0]); // A marca o quita
      else { goTo(at + 1); paint(); onMove?.(); } // A: lista esta pregunta, a la siguiente
      return true;
    }
    return true;
  }

  const hints = (g) => {
    if (at === GENRES && sub === "chips") { // BA-G: en sus píldoras, ◀▶ mueven y A marca o quita
      const on = filter.genres.includes(FILTERS[GENRES].options[pick][0]);
      // M·B11 (ronda 3): con dos o más, ↓ baja a «Todos · Cualquiera»: el pie lo dice.
      return [{ glyph: g.sides, label: "Mover" }, { glyph: g.select, label: on ? "Quitar" : "Marcar" },
        several() && { glyph: g.down, label: "Todos · Cualquiera" }, { glyph: g.back, label: "Atrás", end: true }].filter(Boolean);
    }
    const zero = found?.total === 0;
    if (at === FILTERS.length && zero) return [rescue && { glyph: g.select, label: rescue.button }, { glyph: g.alt, label: "Borrar filtros" },
      { glyph: g.back, label: "Atrás", end: true }].filter(Boolean);
    return [at === FILTERS.length ? { glyph: g.select, label: "Ver los resultados" } : { glyph: g.sides, label: "Elegir" },
      at < FILTERS.length && { glyph: g.select, label: "Siguiente pregunta" }, { glyph: g.back, label: "Atrás", end: true }].filter(Boolean);
  };

  return { el, open, close, handle, hints, get isOpen() { return !el.hidden && !el.classList.contains("screen--leaving"); } };
}

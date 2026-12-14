import { h, svg } from "../core/dom.js";
import { ICONS } from "../core/icons.js";
import { reasonOnly } from "../core/format.js";
import { reducedMotion } from "../core/motion.js";
import { Button } from "./button.js";
import { dpadDirections, Glyph } from "./glyph.js";

/**
 * Piezas base del sistema de diseño (estilos en styles/components/ui.css). Las pantallas se arman
 * con estas para que un chip, una insignia o una pista de botón se vean igual en todas partes.
 * Todas devuelven un nodo y aceptan `className` para colocarlas (nunca para cambiar su aspecto).
 */

/** Un dato corto: «4K», «Inglés», «Al instante» (tone: "good" | "warn"). `plate`: sobre una imagen (póster, logo), en la placa oscura. */
export const Chip = (text, { tone = null, plate = false, className = null } = {}) =>
  h("span", { class: ["chip", plate && "chip--plate", tone && `chip--${tone}`, className] }, text);

/** La marca de una plataforma (platformMark: logo o foto real, a color); sin marca, el ícono de líneas que le pases. */
export const PlatformMark = (src, fallback = null) => (src ? h("img", { class: "platform-mark", src, alt: "", "aria-hidden": "true" }) : fallback);

/** Etiqueta que llama la atención: «+2 nuevos», «Recomendada» (large: sobre arte grande, el mosaico; plate: sobre una imagen, en la placa oscura). */
export const Badge = (text, { className = null, large = false, plate = false } = {}) =>
  h("span", { class: ["badge", large && "badge--lg", plate && "badge--plate", className] }, text);

/**
 * El velo bajo un texto que va sobre el arte (como ArtVeil del iPhone): una sola receta por lado, nunca un degradado a
 * mano. `sides`: "bottom" (de abajo), "leading" (del lado del texto), "top"; juntos se suman. Va dentro de la pieza (posición
 * relativa) y debajo de su texto.
 */
export const Veil = (...sides) => h("span", { class: ["veil", ...sides.map((s) => `veil--${s}`)], "aria-hidden": "true" });

/** El botón de un vacío o un error con el foco del mando (`.is-focused.button`, button.css). */
const focusedIf = (button, on) => { if (on) { button.classList.add("is-focused"); button.setAttribute("aria-current", "true"); } return button; };

/**
 * Algo que no tiene nada, o un error (como DSEmptyState): su ícono, un título que dice qué vas a tener ahí (o qué pasó) y una
 * línea. Sin culpar: nunca «No has…» (C4). `action` (C4/C5): el primer paso, un botón del catálogo con su glifo
 * ({ label, glyph, onPress, variant }); con el mando lo hace la tecla de su glifo (quien lo monta la atiende en su `handle`),
 * con el dedo o el mouse se toca. `tone: "error"`: el ícono en el color de peligro (ErrorState). `action.focused`: el botón lleva
 * el foco del mando (`.is-focused`), cuando es lo único que se puede hacer en la pantalla (QA 7 dic 2026: Explorar, Películas y
 * series y TV en vivo sin poder cargar se quedaban sin nada enfocado).
 */
export const EmptyState = ({ icon = null, title, text = null, className = null, tone = null, action = null }) =>
  h("div", { class: ["empty-state", tone && `empty-state--${tone}`, className], role: tone === "error" ? "alert" : "status" },
    icon && ICONS[icon] && h("span", { class: "empty-state__icon", "aria-hidden": "true" }, svg(ICONS[icon])),
    h("strong", { class: "empty-state__title" }, title),
    text && h("p", { class: "empty-state__text" }, text),
    action && h("div", { class: "button-row empty-state__action" },
      focusedIf(Button({ label: action.label, glyph: action.glyph || null, variant: action.variant || "primary", icon: action.icon || null,
        onPress: action.onPress }), action.focused)));

/**
 * El error de una pantalla, uno solo en el catálogo (C5, el gemelo de `failure()` de los avisos): qué pasó en palabras de
 * Orbital (`title`), qué no se perdió o qué revisar (`text`, nunca el mensaje crudo del servidor) y «Reintentar», que vuelve a
 * hacer lo mismo (`onRetry`). Con el mando, la tecla de `glyph` (la pantalla la atiende); con el dedo o el mouse, el botón.
 */
export const ErrorState = ({ title, text = null, onRetry, glyph = null, label = "Reintentar", className = null, focused = false }) =>
  EmptyState({ icon: "warning", tone: "error", title, text, className, action: onRetry ? { label, glyph, onPress: onRetry, focused } : null });

/**
 * Un filtro puesto, como chip con su × (C7): tocarlo (o hacerle clic) lo quita. Con el mando, el mismo camino está en ☰ (la
 * hoja de la pantalla lo dice). Del alto de una píldora; con el dedo, de `--touch-target`.
 */
export const FilterChip = (label, { onRemove = null, className = null } = {}) =>
  h("button", { class: ["filter-chip", className], type: "button", tabindex: "-1", "aria-label": `Quitar ${label}`,
    onClick: onRemove && ((event) => { event.stopPropagation(); onRemove(); }) },
  h("span", { class: "filter-chip__label" }, label),
  h("span", { class: "filter-chip__remove", "aria-hidden": "true" }, svg(ICONS.close)));

/** Lo que todavía carga, con la forma de lo que va a llegar (como FeedSkeleton): N casillas del tamaño de un póster. Quietas:
 *  nada se anima mientras se espera (Orbital no gasta). */
export const PosterSkeletons = (count = 8, { className = null } = {}) =>
  Array.from({ length: count }, () => h("span", { class: ["skeleton", "skeleton--poster", className], "aria-hidden": "true" }));

/** Un renglón que todavía carga: una barra gris del alto de su letra (la que le ponga quien la usa), quieta. Con `label`, el
 *  lector de pantalla dice qué se espera («Buscando versión»); sin él, se calla. Como `.redacted(reason: .placeholder)` del
 *  iPhone: la versión de la ficha y las filas de «Versión» mientras se buscan. */
export const LineSkeleton = ({ className = null, label = "" } = {}) =>
  h("span", { class: ["skeleton", "skeleton--line", className], ...(label ? { role: "img", "aria-label": label } : { "aria-hidden": "true" }) });

/** «Nuevo» sobre un póster: el listón en diagonal de la esquina (como DSCornerRibbon del iPhone). Va dentro de la pieza
 *  que lo lleva (posición relativa); «HOY» sigue siendo una insignia. Fernando (11 nov 2026) deshizo el puntito turquesa
 *  de R2-10: «no quiero que quites la cinta de nuevo». */
export const CornerRibbon = (text = "Nuevo", { className = null } = {}) =>
  h("span", { class: ["corner-ribbon", className], "aria-label": text }, h("span", { class: "corner-ribbon__band", "aria-hidden": "true" }, text));

/** La casilla de un póster mientras eliges varios en una lista tuya o en Guardado (G3-A, como `ListSelection` del iPhone):
 *  vacía (vidrio) o elegida (blanca con la palomita), en la esquina. Se toca o se le hace clic (`onPress`); con el mando, A
 *  sobre el póster. Va dentro de la pieza que la lleva (posición relativa). */
export const SelectMark = (on, { label = "", onPress = null, className = null } = {}) =>
  h("span", { class: ["select-mark", on && "select-mark--on", className], role: "checkbox", "aria-checked": on ? "true" : "false",
    "aria-label": label ? `Elegir ${label}` : "Elegir", onClick: onPress && ((event) => { event.stopPropagation(); onPress(); }) },
  h("span", { class: "select-mark__disc", "aria-hidden": "true" }, on ? svg(ICONS.check) : null));

/** Las plataformas con píldora a color (sus colores de `--platform-*`, los de design/tokens.json › platforms que usa el
 *  iPhone) y su logo de JustWatch (los mismos de orbital/library/charts.py › JUSTWATCH_PACKAGES). */
const JUSTWATCH = "https://images.justwatch.com";
export const PLATFORM_PILLS = {
  netflix: "/icon/207360008/s100/netflix.png", disney: "/icon/313118777/s100/disneyplus.png",
  hbo: "/icon/332884837/s100/max.png", prime: "/icon/322992749/s100/amazonprimevideo.png",
  paramount: "/icon/242706661/s100/paramountplus.png",
};

/** «En Netflix» como en el iPhone (PlatformBadge): una cápsula del color de la plataforma, con su logo chico a la
 *  izquierda y el texto en blanco. `brand` fuera de PLATFORM_PILLS: null (quien la usa pone su Badge de siempre). */
export const PlatformBadge = (text, brand, { large = false, className = null } = {}) => {
  if (!PLATFORM_PILLS[brand]) return null;
  const logo = h("img", { class: "badge__logo", src: JUSTWATCH + PLATFORM_PILLS[brand], alt: "", "aria-hidden": "true", decoding: "async" });
  logo.addEventListener("error", () => logo.remove(), { once: true });
  return h("span", { class: ["badge", "badge--platform", `badge--platform-${brand}`, large && "badge--lg", className] }, logo, text);
};

/**
 * La etiqueta de arriba (R2, 11 nov 2026): una sola receta en toda la interfaz, la del `Eyebrow` del iPhone. Va sobre el
 * logo o el título, en turquesa (`--color-reason`), y dice el porqué: «Seguir viendo», «En Mi lista», «En tendencia», «Lo que
 * pediste». Nunca un dato (tipo, año, «T1 E3», duración): eso va en la línea de datos; si llega uno, no se pinta
 * (`reasonOnly`). `className` solo la coloca (márgenes); su color y su letra son de `.eyebrow` (prueba del sistema).
 */
export const Eyebrow = (text, { className = null, tag = "span", icon = null } = {}) => {
  const why = reasonOnly(text);
  return why ? h(tag, { class: ["eyebrow", className] }, icon, why) : null;
};

/** Encabezado de una pantalla completa (una clave, Conectar Trakt): de dónde es, el título y una línea. */
export const ScreenHead = ({ eyebrow, title, lead = null, className = null }) =>
  h("div", { class: ["screen-head", className] },
    Eyebrow(eyebrow, { tag: "div", className: "screen-head__eyebrow" }),
    h("h1", { class: "screen-head__title" }, title),
    lead && h("p", { class: "screen-head__lead" }, lead));

/**
 * Píldora que se elige: un filtro (Juegos, ¿Qué vemos?), una pestaña (lista, temporada) o una búsqueda reciente. Lo elegido
 * lleva relleno tenue (`on`) y el foco se invierte (`.is-focused`, la clase de foco de todas las piezas).
 * `tone`: "outline" (con contorno, los filtros) o "fill" (con relleno). El resto de `attrs` va al botón (role, onClick…).
 */
export const Pill = (label, { on = false, tone = null, icon = null, className = null, ...attrs } = {}) =>
  h("button", { class: ["pill", tone && `pill--${tone}`, on && "pill--on", className], type: "button",
    ...(attrs.role === "tab" && !("aria-selected" in attrs) ? { "aria-selected": on ? "true" : "false" } : {}), ...attrs }, icon, label);

/**
 * Valores segmentados: todas las opciones de un ajuste a la vista (Ajustes), cada una una `Pill`; la elegida en papel. Tocar
 * o hacer clic en una la elige (`onPick(choice)`); con mando o teclado se cambian con ◀/▶ desde su fila.
 * choices: [{ label, on }]
 */
export const Segmented = (choices, { onPick = null } = {}) =>
  h("span", { class: "segmented", role: "radiogroup" }, choices.map((c) => Pill(c.label, { on: c.on, className: "segmented__item", role: "radio",
    "aria-checked": c.on ? "true" : "false", onClick: (event) => { event.stopPropagation(); onPick?.(c); } })));

/**
 * El selector de vidrio (el segundo piso, debajo de la barra de secciones, como el Apple TV): una cápsula de vidrio con las
 * opciones de una sección —las consolas de Juegos—, cada una con su foto o ícono y su nombre. La elegida, en blanco tenue; la
 * enfocada se invierte y crece, como toda píldora. items: [{ id, label, img, on, focusId }]; tocar una llama onPick(item).
 */
export const GlassSwitch = (items, { label, onPick = null, className = null } = {}) =>
  h("nav", { class: ["glass-switch", className], role: "tablist", "aria-label": label },
    h("span", { class: "glass-switch__glide", "aria-hidden": "true" }), items.map((item) => Pill(
    h("span", { class: "glass-switch__label" }, h("span", {}, item.label)), {
      on: item.on, className: "glass-switch__item", role: "tab", tabindex: "-1", "data-focus-id": item.focusId,
      icon: item.img ? h("img", { class: "glass-switch__img", src: item.img, alt: "", "aria-hidden": "true" }) : null,
      onClick: () => onPick?.(item),
    })));

/**
 * Elige otra opción del selector sin volver a pintarlo: la cápsula de la elegida viaja hasta ella como la de la barra de
 * secciones (el borde de adelante corre y el de atrás lo alcanza) y, compacto, su nombre se estira mientras el de la que dejas
 * se pliega. on(i): ¿la i-ésima es la elegida?
 */
export function glassSwitchSelect(nav, on) {
  [...nav.querySelectorAll(".glass-switch__item")].forEach((item, i) => {
    item.classList.toggle("pill--on", !!on(i));
    item.setAttribute("aria-selected", on(i) ? "true" : "false");
  });
  glassSwitchGlide(nav, true);
}

/** Coloca la cápsula de la elegida; con `travel`, la lleva hasta ella cuadro a cuadro mientras los nombres crecen o se pliegan. */
export function glassSwitchGlide(nav, travel = false) {
  const glide = nav.querySelector(".glass-switch__glide");
  if (!glide) return;
  const target = () => {
    const item = nav.querySelector(".glass-switch__item.pill--on");
    if (!item) return null;
    const base = nav.getBoundingClientRect();
    const r = item.getBoundingClientRect();
    return { l: r.left - base.left, r: r.right - base.left, top: r.top - base.top, h: r.height };
  };
  const state = (glide.glideState ??= { edges: null, frame: 0, until: 0 });
  const paint = (t) => {
    glide.style.transform = `translate(${state.edges.l}px, ${t.top}px)`;
    glide.style.width = `${Math.max(0, state.edges.r - state.edges.l)}px`;
    glide.style.height = `${t.h}px`;
  };
  const t0 = target();
  glide.hidden = !t0;
  if (!t0) return;
  if (!travel || !state.edges || reducedMotion()) {
    if (state.frame) return; // va viajando: la persecución ya la sigue
    state.edges = { l: t0.l, r: t0.r };
    paint(t0);
    return;
  }
  state.until = performance.now() + 900; // lo que tardan los nombres en estirarse, con holgura
  if (state.frame) return;
  let last = performance.now();
  const chase = (now) => {
    const t = target();
    if (!t) { state.frame = 0; return; }
    const k = (rate) => 1 - (1 - rate) ** (Math.min(64, now - last || 16.7) / 16.7);
    last = now;
    const right = (t.l + t.r) / 2 > (state.edges.l + state.edges.r) / 2;
    state.edges.r += (t.r - state.edges.r) * (right ? k(.24) : k(.13));
    state.edges.l += (t.l - state.edges.l) * (right ? k(.13) : k(.24));
    const done = Math.abs(t.l - state.edges.l) < .4 && Math.abs(t.r - state.edges.r) < .4;
    if (done && now > state.until) { state.edges = { l: t.l, r: t.r }; paint(t); state.frame = 0; return; }
    paint(t);
    state.frame = requestAnimationFrame(chase);
  };
  state.frame = requestAnimationFrame(chase);
}

/**
 * RowCount (T12, 10 nov 2026): el contador de una fila, uno solo en toda la TV. En lo enfocado dice dónde vas, «3 / 15»;
 * fuera, cuántos hay («15», o con su unidad: «21 juegos»). Antes había cuatro formatos («6», «3 / 6», «2 de 9» y puntos).
 * `veil`: sobre arte (Juegos), con su velo para leerse sobre cualquier fondo.
 */
export function RowCount({ className = null, veil = false } = {}) {
  return h("span", { class: ["row-count", veil && "row-count--veil", className] });
}

/** El texto del contador: `at` (desde 1) de `total`; sin `at` (o con uno solo), el total, con su `unit` si la hay. */
export function rowCountText(at, total, { unit = null } = {}) {
  if (!total) return "";
  if (at != null && total > 1) return `${at} / ${total}`;
  return unit ? unit(total) : String(total);
}

/** Cuánto llevas (0..1). Sin avance no se dibuja nada, salvo con `zero`: entonces 0 dibuja la pista vacía (BL-14: las
 *  tarjetas de Colecciones sin nada visto, del mismo alto que las demás). Sin dato (null), nada. */
export function Progress(fraction, { className = null, label = "Avance", zero = false } = {}) {
  if (!(fraction > 0) && !(zero && fraction === 0)) return null;
  const pct = Math.round(Math.min(1, fraction) * 100);
  return h("span", { class: ["progress", className], role: "progressbar", "aria-label": label, "aria-valuenow": pct, "aria-valuemin": 0, "aria-valuemax": 100 },
    h("span", { class: "progress__fill", style: { width: `${pct}%` } }));
}

/**
 * El encabezado de una zona, en dos niveles como el iPhone (DSSectionHead):
 *  · `level: "section"` (una sección: agrupa varias cosas): el rótulo — ícono en el azul de Orbital y el nombre escrito como
 *    el título de cualquier fila (EC-A, 3 dic 2026: sin línea hasta la orilla); un dato o algo más, a su lado.
 *  · por omisión, una subsección (una fila, un estante, una columna): el título blanco y, arriba, su porqué en turquesa solo
 *    si dice algo que el título no (`reason`).
 */
export function SectionHead(title, { level = "subsection", icon = null, reason = null, meta = null, end = null, className = null } = {}) {
  if (level === "section") {
    return h("div", { class: ["section-head", "section-head--section", className] },
      icon && ICONS[icon] && h("span", { class: "section-head__icon", "aria-hidden": "true" }, svg(ICONS[icon])),
      h("h2", { class: "section-head__label" }, title),
      (meta || end) && h("span", { class: "section-head__end" }, meta, end));
  }
  return h("div", { class: ["section-head", reason && "section-head--reason", className] },
    Eyebrow(reason, { tag: "p", className: "section-head__reason" }),
    h("h2", { class: "section-head__title" }, title),
    end && h("span", { class: "section-head__end" }, end));
}

/** Botón del mando + qué hace: «A Continuar». `glyph` puede traer dos («LB RB»). El pie de
 * controles (hints.js) y cualquier leyenda se arman con esta misma pieza. */
/** Cinco estrellas: las que diste en ámbar (`--color-rating`, como las del iPhone y de Trakt) y las demás tenues. Con 0, la
 * invitación a calificar (todas tenues). Fernando, 16 nov 2026: «adentro ponle color a las estrellas». */
export const Stars = (n = 0, { className = null } = {}) => h("span", { class: ["stars", className], role: "img",
  "aria-label": n ? `${n} de 5 estrellas` : "Sin calificar" },
Array.from({ length: 5 }, (_, i) => h("span", { class: ["stars__star", i < n && "stars__star--on"], "aria-hidden": "true" }, "★")));

export const KeyHint = (glyph, label, { className = null, small = true } = {}) =>
  // Un par de la cruceta («◀ ▶») es una sola cruz con sus dos flechas, no dos triángulos sueltos (14 dic 2026).
  h("span", { class: ["key-hint", className] }, (dpadDirections(glyph) ? [String(glyph)] : String(glyph).split(" ")).map((g) => Glyph(g, { small })),
    h("span", { class: "key-hint__label" }, label));


/**
 * Regla 16 (3 dic 2026, la misma que Juegos del iPhone con minimumScaleFactor): un texto de un renglón se achica antes de
 * cortarse, hasta `--fit-line-min` (tokens.css). Marca `el` con `.fit-line` (ui.css) y, ya puesto en pantalla, mide: si no
 * cabe, le pone su escala en `--fit-scale`. Un texto de varios renglones (sin `white-space: nowrap`) no se toca. Devuelve `el`.
 */
export function fitLine(el) {
  if (!el) return el;
  el.classList.add("fit-line");
  if (el.isConnected) refit(el);
  else requestAnimationFrame(() => refit(el));
  return el;
}

/**
 * Regla 16 para un nombre de varios renglones (4 dic 2026: «Beetlejui… el…» bajo los pósters de la saga): `el` lleva su
 * line-clamp (el CSS dice cuántos renglones). Si no cabe, primero se achica hasta `--fit-line-min`; si aun así no cabe, se corta
 * en una palabra entera con «…» (nunca «Beetlejui…»). El nombre completo queda en `title`. Devuelve `el`.
 */
export function fitLines(el) {
  if (!el) return el;
  el.classList.add("fit-line");
  el.dataset.fitLines = "";
  el.dataset.full = el.textContent;
  if (!el.title) el.title = el.textContent;
  // Se mide cuando lo que lo contiene ya tiene ancho (una fila que estaba escondida, la ventana que cambia).
  // Casi siempre se llama antes de que el texto entre a su caja (h(..., fitLines(...))): la caja se vigila cuando ya existe. Sin
  // esto, una tarjeta que cambia después (la portada que no llega y pasa a la foto de su consola) no volvía a medirse.
  const watch = () => el.parentElement && blockWatch()?.observe(el.parentElement);
  watch();
  if (el.isConnected) refit(el);
  else requestAnimationFrame(() => { watch(); refit(el); });
  return el;
}

let watcher;
const blockWatch = () => (typeof ResizeObserver === "undefined" ? null : watcher ??= new ResizeObserver((entries) => {
  for (const { target } of entries) for (const el of target.children) if ("fitLines" in el.dataset) refit(el);
}));

/** Vuelve a medir los textos de un renglón dentro de `root` (al cambiar de tamaño o de forma lo que los contiene). */
export function refitLines(root = document) {
  for (const el of root.querySelectorAll(".fit-line")) refit(el);
}

// De lado, sin holgura: scrollWidth es entero y el navegador ya pone «…» con una fracción de píxel de más («Recuerdos del
// ayer» medía 98 en 97 y salía «Recuerd…» con letra muy grande, 7 dic 2026).
// `data-fit-slack`: lo que un nombre grande deja asomar abajo a propósito (la cola de su último renglón, --clip-tail) no es no caber.
const overflows = (el) => el.scrollHeight > el.clientHeight + (Number(el.dataset.fitSlack) || 1) || el.scrollWidth > el.clientWidth;

/** Una fila de nombres bajo pósters (la saga, el momento, una cuadrícula, una fila): un solo tamaño para todos, el que necesite el
 *  nombre más difícil (QA 7 dic 2026: «Terminator» y «Depredador» quedaban más chicos que «Blade Runner» y la fila se veía
 *  dispareja). Se iguala por papel (el nombre con los nombres, el dato con los datos) después de medir cada uno. */
const FIT_ROWS = ".shelf__track, .home__track, .card-grid, .title__more-row, .search__set-cards, .list-screen__grid";
const pendingRows = new Set();
let rowsFrame = 0;
function equalizeSoon(el) {
  const row = el.closest(FIT_ROWS);
  if (!row) return;
  pendingRows.add(row);
  rowsFrame ||= requestAnimationFrame(() => {
    rowsFrame = 0;
    for (const r of pendingRows) equalize(r);
    pendingRows.clear();
  });
}
const scaleOf = (el) => parseFloat(el.style.getPropertyValue("--fit-scale")) || 1;
function equalize(row) {
  const roles = new Map();
  for (const el of row.querySelectorAll("[data-fit-lines]")) {
    if (!el.isConnected || !el.clientWidth) continue;
    const role = `${el.tagName}.${String(el.className).replace("fit-line", "").trim()}`;
    if (!roles.has(role)) roles.set(role, []);
    roles.get(role).push(el);
  }
  // Se iguala la letra que se ve (su tamaño por su escala), no solo la escala: en una fila, una tarjeta más ancha puede tener otro
  // tamaño de base (la foto de consola de un juego de GBA junto a uno de Switch; CI de Windows, 8 dic 2026).
  const base = (el) => parseFloat(getComputedStyle(el).fontSize) || 0;
  for (const els of roles.values()) {
    if (els.length < 2) continue;
    const min = Math.min(...els.map((el) => base(el) * scaleOf(el)));
    for (const el of els) {
      const want = base(el) ? Math.min(scaleOf(el), min / base(el)) : scaleOf(el);
      if (Math.abs(want - scaleOf(el)) < .005) continue;
      el.style.setProperty("--fit-scale", String(want));
      if (el.textContent !== el.dataset.full) { // a este tamaño quizá ya cabe entero
        const cut = el.textContent;
        el.textContent = el.dataset.full;
        if (overflows(el)) el.textContent = cut;
      }
    }
  }
}

function refitBlock(el) {
  equalizeSoon(el);
  el.textContent = el.dataset.full;
  if (!el.isConnected || !el.clientWidth || !overflows(el)) return;
  const min = parseFloat(getComputedStyle(document.documentElement).getPropertyValue("--fit-line-min")) || 1;
  for (let scale = .95; scale > min - .001 && overflows(el); scale -= .05) el.style.setProperty("--fit-scale", String(Math.max(min, scale)));
  // Una palabra más ancha que su caja («Oppenheimer» bajo un póster con letra muy grande) no se puede cortar en palabra entera
  // ni partir: se achica un poco más, hasta `--fit-word-min` (QA 7 dic 2026: salía «Oppenhei…»).
  const wordMin = parseFloat(getComputedStyle(document.documentElement).getPropertyValue("--fit-word-min")) || min;
  for (let scale = min - .05; scale > wordMin - .001 && el.scrollWidth > el.clientWidth + 1; scale -= .05) el.style.setProperty("--fit-scale", String(Math.max(wordMin, scale)));
  // Una línea de datos con « · » suelta primero los datos del final, enteros (como `player_ui.fit` del reproductor): «Bajando en
  // la nube · 42 %» en vez de «Bajando en la nube · 42 % · Lo…» (QA 7 dic 2026).
  const parts = el.dataset.full.split(" · ");
  while (overflows(el) && parts.length > 1) {
    parts.pop();
    el.textContent = parts.join(" · ");
  }
  const words = el.textContent.split(/\s+/);
  while (overflows(el) && words.length > 1) {
    words.pop();
    el.textContent = `${words.join(" ").replace(/[\s,.:;·–-]+$/, "")}…`;
  }
}

function refit(el) {
  el.style.removeProperty("--fit-scale");
  if ("fitLines" in el.dataset) return refitBlock(el);
  if (!el.isConnected || getComputedStyle(el).whiteSpace !== "nowrap") return;
  // Con fracciones de píxel: «GameCube» pedía 113,4 px en 113 y scrollWidth (entero) decía que cabía, pero el navegador ya le
  // ponía «GameCu…» (4 dic 2026). Se mide el texto (un Range) contra la caja sin su relleno.
  const range = document.createRange();
  range.selectNodeContents(el);
  const s = getComputedStyle(el);
  const room = el.getBoundingClientRect().width - parseFloat(s.paddingLeft) - parseFloat(s.paddingRight);
  const need = range.getBoundingClientRect().width;
  if (!room || need <= room + .05) return;
  const min = parseFloat(getComputedStyle(document.documentElement).getPropertyValue("--fit-line-min")) || 1;
  // Un pelo menos que la cuenta exacta: con ella el navegador aún ponía «…» por una fracción de píxel.
  el.style.setProperty("--fit-scale", String(Math.max(min, (room / need) * .99)));
}

if (typeof window !== "undefined") window.addEventListener("resize", () => refitLines());
// C2 (ronda 3): una letra que termina de cargar (Sora en la tele) mide distinto que la de respaldo: lo que se ajustó a su caja
// se vuelve a medir (antes se medía con Inter y, al cambiar, quedaba cortado).
globalThis.document?.fonts?.addEventListener?.("loadingdone", () => refitLines());

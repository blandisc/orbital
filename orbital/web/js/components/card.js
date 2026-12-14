import { h, svg } from "../core/dom.js";
import { shortAgo } from "../core/format.js";
import { logoUrl as titleLogo, rankOf, trendOf, trimmedLogo } from "../core/foryou.js";
import { SYSTEMS, platformColor, systemColor, systemOf, titleTint } from "../core/home.js";
import { ICONS, systemIconName } from "../core/icons.js";
import { sized } from "../core/images.js";
import { clampRatio, coverRatio, isWatchable, needsInternet } from "../core/library.js";
import { ArtFit } from "./art-fit.js";
import { Badge, Chip, CornerRibbon, fitLines, Progress, Veil } from "./ui.js";

/** Portada de un juego/app. Si no hay imagen (o falla), muestra el ícono de su tipo y el título. */
/**
 * Todas las tarjetas miden lo mismo de alto; el ancho sigue la proporción de la portada
 * (GBA cuadrada, Switch alta). Hasta que carga la imagen se usa la típica del sistema.
 * `onRatio` avisa si la real es distinta (la fila recalcula su desplazamiento).
 */
/** La portada al tamaño de la tarjeta (el servidor la reduce una vez: thumbs.py), no la de 2 MB. */
export const coverSrc = (url) => (typeof url === "string" && url.startsWith("/api/art/") && !/[?&](kind|w)=/.test(url)
  ? `${url}${url.includes("?") ? "&" : "?"}w=480` : sized(url, 240));

/** El ícono de una app: el que trae (ES-DE) o el logotipo de su plataforma. */
const APP_ICONS = {
  "steam:bigpicture": "img/consoles/steam.svg", "app:geforcenow": "img/consoles/geforcenow.svg",
};
export const appIcon = (item) => (item.category === "apps" ? item.extra?.icon || APP_ICONS[item.id] || null : APP_ICONS[item.id] ?? null);

/** Una pieza ancha (Destacados, como el carrusel de Stremio): el arte 16:9 a su tamaño real y el logo del título encima. */
export const WIDE_RATIO = 16 / 9;

/**
 * LG-A (ronda 3, 14 dic 2026: «THE BEAR» se comía la tarjeta e INTERSTELLAR quedaba diminuto): el logo de una ancha se mide por
 * lo que pesa a la vista, no por su ancho. Todos ocupan la misma área (`area`, fracción de la tarjeta) dentro de su caja
 * (`width` × `height`, fracciones del ancho y del alto de la tarjeta), corregida por cuánta tinta trae su rectángulo (`ink`:
 * un logo de trazo fino y espaciado crece, uno macizo se achica; amortiguado (`inkPower`) y con tope, para no exagerar). Antes todos crecían
 * hasta el mismo ancho: el ancho y macizo pesaba el triple que el delgado.
 */
export const LOGO_BOX = { width: .66, height: .4, area: .14, ink: .4, inkPower: .65, inkMin: .7, inkMax: 1.5 };

/**
 * Cuánto ocupa el logo (proporción `ratio` = ancho / alto de la imagen, ya sin su aire) en una tarjeta de proporción
 * `cardRatio`: { width, height } como fracción del ancho y del alto de la tarjeta. `coverage`: la tinta (0–1, el alfa medio
 * de la imagen); sin saberla, la de referencia.
 */
export function logoFit(ratio, { coverage = null, cardRatio = WIDE_RATIO, box = LOGO_BOX } = {}) {
  const r = Number.isFinite(ratio) && ratio > 0 ? ratio : 3;
  const ink = Number.isFinite(coverage) && coverage > 0 ? coverage : box.ink;
  const weight = Math.min(box.inkMax, Math.max(box.inkMin, (box.ink / ink) ** box.inkPower));
  // En unidades del ancho de la tarjeta: su alto es 1 / cardRatio.
  const area = (box.area * weight) / cardRatio;
  const maxW = box.width;
  const maxH = box.height / cardRatio;
  let w = Math.sqrt(area * r);
  let hgt = w / r;
  if (w > maxW) { w = maxW; hgt = w / r; }
  if (hgt > maxH) { hgt = maxH; w = hgt * r; }
  return { width: w, height: hgt * cardRatio };
}

/** La tinta de un logo ya cargado (alfa medio, en chico), una vez por dirección. Uno de otro sitio no se deja leer: null. */
const inks = new Map();
let inkCanvas = null;
export function logoInk(img) {
  const key = img.currentSrc || img.src;
  if (inks.has(key)) return inks.get(key);
  let ink = null;
  try {
    const w = 48;
    const hgt = Math.max(4, Math.round(w * img.naturalHeight / img.naturalWidth));
    inkCanvas ??= document.createElement("canvas");
    inkCanvas.width = w;
    inkCanvas.height = hgt;
    const ctx = inkCanvas.getContext("2d", { willReadFrequently: true });
    ctx.clearRect(0, 0, w, hgt);
    ctx.drawImage(img, 0, 0, w, hgt);
    const data = ctx.getImageData(0, 0, w, hgt).data;
    let sum = 0;
    for (let i = 3; i < data.length; i += 4) sum += data[i];
    ink = sum / (255 * w * hgt);
  } catch { ink = null; } // otro origen (lienzo «manchado») o sin lienzo: la de referencia
  if (inks.size > 400) inks.clear();
  inks.set(key, ink);
  return ink;
}

/** ¿Es el arte de respaldo de Orbital (el cielo genérico) y no el del título? Entonces no dice qué es. */
export const isStandInArt = (src) => typeof src === "string" && /(^|\/)img\/placeholders\//.test(src);

/**
 * V10 (P4, 10 nov): un solo oyente para todas las tarjetas, en el documento, en vez de dos por tarjeta (clic y clic
 * secundario). Cada tarjeta guarda qué hace (`actions`); una pieza de adentro que no quiere abrir la tarjeta (la casilla de
 * «Elegir varios») sigue deteniendo el clic como antes, y el arrastre táctil (swipe.js) lo sigue tragando antes.
 */
const actions = new WeakMap();
let delegated = false;
function delegate() {
  if (delegated || typeof document === "undefined") return;
  delegated = true;
  document.addEventListener("click", (event) => {
    const card = event.target.closest?.(".card");
    actions.get(card)?.onPress?.(event);
  });
  document.addEventListener("contextmenu", (event) => {
    const card = event.target.closest?.(".card");
    const onMore = actions.get(card)?.onMore;
    if (!onMore) return;
    event.preventDefault();
    onMore();
  });
}

/** Una ancha de un juego sin escena propia, en la tele: va con la foto de su consola (card--stand-in-wide). */
const tvStandIn = (item) => globalThis.document?.documentElement?.dataset?.layout === "tv"
  && item.extra?.placeholder_hero && (item.extra?.placeholder_cover || !item.image) && !!SYSTEMS[systemOf(item)]?.photo;

export function Card(item, { onPress, onMore, onRatio, showAgo = false, caption = false, pop = false, ranked = false, wide = false } = {}) {
  // El nombre sobre el arte y su dato: se achican antes de cortarse y se cortan en palabra entera, nunca a media palabra ni con
  // la «…» del navegador (regla 16; QA 7 dic 2026: «Monstruo: La historia de Ed Gein», «Game Boy Advance», «2005–2013»).
  const meta = h("span", { class: "card__meta" },
    fitLines(h("strong", { class: "card__title" }, item.title)),
    item.subtitle ? fitLines(h("small", { class: "card__subtitle" }, item.subtitle)) : h("small", { class: "card__subtitle" }));
  // Una esquina: tu favorito (estrella) o, en una lista de afuera (Para ti), que ya lo tienes (palomita).
  const badge = item.favorite ? h("span", { class: ["card__badge", "card__badge--favorite", pop && "card__badge--pop"], "aria-label": "Favorito" }, svg(ICONS.heartFill))
    : item.owned ? h("span", { class: "card__badge card__badge--owned", "aria-label": "Lo tienes" }, svg(ICONS.check))
      : item.extra?.installed === false ? h("span", { class: "card__badge", "aria-label": "Sin instalar" }, svg(ICONS.cloud))
        // PT22: un pedido a la nube dice su estado (bajando, en cola, sin gente, listo, no se dejó) con su ícono.
        : item.state_icon && ICONS[item.state_icon] ? h("span", { class: ["card__badge", item.state_big && "card__badge--state"], "aria-label": item.state_label || "" }, svg(ICONS[item.state_icon])) : null;
  // El puesto del Top 10 (Netflix oficial, lo más visto de una plataforma): la otra esquina, siempre
  // legible sobre cualquier póster (la misma receta de insignia que el resto de la app).
  const place = rankOf(item);
  const rank = place != null && !ranked ? Badge(String(place), { className: "card__rank", large: true, plate: true }) : null; // `ranked`: la cifra grande ya lo dice
  const move = trendOf(item); // ▲2 / ▼1 / Nuevo, debajo del puesto
  const trend = move ? Badge(move.text, { className: `card__trend card__trend--${move.dir}`, plate: true }) : null;
  // Lo que está abierto ahora (como las actividades de PS5): se ve desde la fila.
  const live = item.live ? h("span", { class: "card__live" }, h("span", { class: "card__live-dot" }), "Abierto") : null;
  const ago = showAgo ? shortAgo(item.last_played) : null;
  // `caption`: título y "Serie · 2005" debajo (en la búsqueda no hay héroe que lo diga, y dos
  // portadas pueden ser casi iguales: The Office de EE. UU. y la británica).
  // Regla 16 (QA 7 dic 2026: «Game Boy Advance», «Pokemon Emerald», «Bajando en la…» salían con «…» del navegador): el nombre y
  // su dato se achican antes de cortarse y, si aun así no caben, se cortan en palabra entera (fitLines). Cuántos renglones lleva
  // cada uno lo dice el CSS de quien la pone (card.css; dos el dato en las listas, list-screen.css).
  const chip = caption
    ? h("span", { class: "card__caption" }, fitLines(h("strong", {}, item.title)), item.subtitle ? fitLines(h("span", {}, item.subtitle)) : h("span", {}))
    : ago ? Chip(ago, { plate: true, className: "card__chip" }) : null; // C10: en su placa, legible sobre cualquier fondo
  const progress = Progress(item.progress, { className: "card__progress" });
  // Un nombre sobre el arte (Por género: «Terror»), como las tarjetas de Explora del iPhone.
  const label = item.label ? h("span", { class: "card__label" }, item.label) : null;
  // Ancha: el logo del título sobre el arte (sin él, el arte de fondo no dice qué es); si no carga, el nombre.
  // PU2-A: un logo en `null` (dice otro nombre que el que enseñamos) no se adivina por el id: va el nombre en letra.
  const noLogo = item.logo === null || item.extra?.logo === null;
  const logoUrl = noLogo ? null : item.extra?.logo || (/^tt\d+$/.test(item.meta_id ?? "") ? titleLogo(item.meta_id) : null);
  // Regla de toda tarjeta (P4, 10 nov 2026: The Office salía en blanco en «A continuación»): sin un logo que ya se vea, el
  // nombre va sobre el arte. El logo no se enseña hasta que cargó (`card--logo-ready` esconde el nombre); si tarda o no
  // llega, se queda el nombre: nunca una tarjeta muda.
  const logo = wide && logoUrl ? h("img", { class: "card__logo", src: trimmedLogo(logoUrl), alt: "", decoding: "async" }) : null;
  if (logo) {
    const ready = () => {
      if (!logo.naturalWidth) { logo.remove(); return; }
      // LG-A: su caja por área (logoFit), puesta antes de enseñarse: no brinca.
      const fit = logoFit(logo.naturalWidth / logo.naturalHeight, { coverage: logoInk(logo) });
      logo.style.setProperty("--logo-w", `${(fit.width * 100).toFixed(2)}%`);
      logo.style.setProperty("--logo-h", `${(fit.height * 100).toFixed(2)}%`);
      card.classList.add("card--logo-ready");
    };
    if (logo.complete) queueMicrotask(ready);
    else {
      logo.addEventListener("load", ready, { once: true });
      logo.addEventListener("error", () => logo.remove(), { once: true });
    }
  }
  const icon = appIcon(item);
  // Sin arte: la tarjeta toma el color de su consola o, si es video, uno de los tintes de la app, siempre el mismo para el
  // mismo título, como el iPhone (card.css · .card--no-art; 23 nov 2026), no el grafito de siempre (unslop, 2 nov 2026:
  // «un rectángulo negro con un ícono»).
  const tint = isWatchable(item) ? titleTint(item.title) : null;
  const fill = tint ? null : platformColor(item);
  const fallback = () => (icon
    ? h("span", { class: "card__placeholder card__placeholder--app", "aria-hidden": "true" }, h("img", { class: "card__app-icon", src: icon, alt: "" }))
    : h("span", { class: "card__placeholder", "aria-hidden": "true" }, svg(ICONS[systemIconName(item)])));

  // Sin portada propia: la foto de su consola sobre el color de la consola, con el nombre completo (antes una imagen
  // genérica, la misma para todos, con un punto negro y «Nintendo …» cortado).
  const standIn = item.extra?.placeholder_cover && SYSTEMS[systemOf(item)]?.photo && !wide;
  // Un póster que es el arte de respaldo (`img/placeholders/`) no dice qué es: lleva su nombre encima, como un juego sin portada.
  const genericArt = !wide && !standIn && isStandInArt(item.image);
  const card = h("button", {
    // Portada de respaldo (sin arte propio): la imagen genérica con el nombre del juego encima.
    // caption "focus": el nombre solo bajo la enfocada, como el Apple TV (Juegos, «A continuación»).
    class: ["card", wide && "card--wide", caption === "focus" && "card--name-on-focus", item.image || (wide && item.hero) ? "card--has-art" : "card--no-art", (item.extra?.placeholder_cover || genericArt) && "card--named",
      standIn && "card--stand-in", progress && "card--has-progress"],
    type: "button",
    "aria-label": item.title,
  });
  // Clic: lo que hace (onPress). Clic secundario o mantener el dedo: sus Opciones (lo mismo que Y), como el menú del iPhone.
  if (onPress || onMore) { actions.set(card, { onPress, onMore }); delegate(); }
  if (fill) card.style.setProperty("--fill", fill);
  if (tint) card.dataset.tint = tint;
  const setRatio = (ratio) => {
    card.dataset.ratio = String(ratio);
    card.style.setProperty("--ratio", String(ratio));
  };
  setRatio(wide ? WIDE_RATIO : coverRatio(item));
  const standInArt = () => {
    card.style.setProperty("--glow", systemColor(systemOf(item)));
    return h("span", { class: "card__stand-in", "aria-hidden": "true" },
      h("img", { class: "card__stand-in-photo", src: `img/consoles/${SYSTEMS[systemOf(item)].photo}`, alt: "", decoding: "async" }));
  };
  if (standIn) {
    card.append(standInArt());
  } else if ((item.hero || item.image) && wide && tvStandIn(item)) {
    // B-TV (11 dic 2026): un juego sin escena propia (el cielo genérico de respaldo) en la tele va con la foto de su consola
    // sobre su color, como su portada de respaldo: el cielo, igual en todos, no decía qué era. En la mano, como siempre.
    // P3 (ronda 1): solo se arma lo que se ve: en la tele, sin el cielo debajo; en la mano, sin la foto de la consola.
    card.classList.add("card--stand-in-wide");
    const art = standInArt();
    art.classList.add("card__stand-in--wide");
    card.append(art);
  } else if ((item.hero || item.image) && wide) {
    // Ancha (Destacados, «A continuación»): siempre 16:9 y, si hay, su escena (el mismo fondo ancho que lo enfocado pone
    // arriba): una sola imagen limpia con su logo, como el Apple TV y las tarjetas del iPhone. Sin escena, el póster va
    // entero sobre su copia desenfocada (ArtFit), no recortado a una franja del centro. Del tamaño en que se ve (~500 px).
    card.append(ArtFit(sized(item.hero || item.image, 520), { ratio: WIDE_RATIO, className: "card__image",
      onReady: ({ instant, el }) => el.classList.add("card__image--loaded", ...(instant ? ["card__image--instant"] : [])),
      onError: () => { card.classList.replace("card--has-art", "card--no-art"); card.prepend(fallback()); } }));
  } else if (item.image) {
    // Sin loading="lazy": las filas de abajo están fuera de vista y cada portada aparecería
    // vacía un instante al cambiar de fila. Son archivos locales; se cargan de una vez.
    const img = h("img", { class: "card__image", src: coverSrc(item.image), alt: "", decoding: "async" });
    // Ya cargada antes (volviste a esa consola o fila): se ve al instante, sin volver a fundirse.
    if (img.complete && img.naturalWidth) img.classList.add("card__image--loaded", "card__image--instant");
    // Sin póster (metahub no lo tiene: «Rise of the Empress» en el Top 10 salía como un cuadro rosa), su escena recortada a la
    // forma del póster con su nombre encima (`card--named`); si tampoco hay escena, el cuadro con su nombre de siempre.
    let scene = false;
    img.addEventListener("load", () => {
      img.classList.add("card__image--loaded");
      if (scene) return; // la escena va recortada a la forma del póster: no cambia la tarjeta
      const real = clampRatio(img.naturalWidth / img.naturalHeight);
      if (Math.abs(real - Number(card.dataset.ratio)) > .02) {
        setRatio(real);
        onRatio?.();
      }
    }, { once: true });
    img.addEventListener("error", () => {
      if (!scene && item.hero && item.hero !== item.image && !isStandInArt(item.hero)) {
        scene = true;
        card.classList.add("card--named");
        img.src = coverSrc(item.hero);
        return;
      }
      card.classList.replace("card--has-art", "card--no-art");
      // Un juego cuya portada no llegó (libretro caído) se ve como uno sin portada: la foto de su consola y su nombre con la
      // misma letra que los demás de la fila, no el cuadro de color con otra letra (G6 en la CI de Windows, 8 dic 2026).
      if (!wide && SYSTEMS[systemOf(item)]?.photo) {
        card.classList.add("card--named", "card--stand-in");
        img.replaceWith(standInArt());
        return;
      }
      card.classList.remove("card--named");
      img.replaceWith(fallback());
    });
    card.append(img);
  } else {
    card.append(fallback());
  }
  if (needsInternet(item)) card.classList.add("needs-internet"); // sin internet se atenúa (base.css)
  if (item.chosen) card.classList.add("card--chosen"); // «Porque viste»: el título del que salen las sugerencias
  // Recién llegado a tu carpeta (Mi media): el listón «Nuevo» en la esquina, como «Lo nuevo de lo tuyo» del iPhone.
  const fresh = (item.day_label === "Nuevo" || item.fresh) && !badge ? CornerRibbon() : null;
  // Lo que sale hoy (Lo nuevo de lo tuyo): «Hoy» en la otra esquina, como el HOY del iPhone.
  const today = item.today && !rank ? Badge("Hoy", { className: "card__rank card__today", plate: true }) : null;
  // C10: ningún texto va sobre un arte que no controlas sin su velo (Veil, como ArtVeil del iPhone): el nombre de una ancha
  // (y su logo) y el de una tarjeta con nombre encima («Terror»). Va debajo de su texto.
  const veil = (label || (wide && (item.hero || item.image))) ? Veil("bottom") : null;
  veil?.classList.add("card__veil");
  card.append(...[badge, rank, today, trend, live, chip, veil, label, logo, meta, progress, fresh].filter(Boolean));
  return card;
}

/**
 * Un puesto del Top 10 al estilo Netflix (como `RankedPosterCard` del iPhone): la cifra enorme en gris, detrás del
 * póster, que va encima a su derecha. La cifra es adorno: el puesto se dice en la etiqueta de la tarjeta.
 */
/** Las plataformas con color propio: su Top 10 lleva la cifra de ese color (como en la app de cada una). */
const BRAND_COLORS = new Set(["netflix", "prime", "disney", "hbo", "paramount", "appletv"]);

export function RankedCard(item, options = {}) {
  // R2 (11 nov 2026): solo es ranking la tarjeta que trae su puesto. Una lista del canon (Colección Criterion) se abría como
  // ranking sin puestos y enseñaba «null» gigante (y «Puesto null» al lector de pantalla): sin puesto, la portada de siempre.
  if (rankOf(item) == null) return { card: Card(item, options) };
  const card = Card(item, { ...options, ranked: true });
  const move = trendOf(item)?.spoken;
  card.setAttribute("aria-label", `Puesto ${rankOf(item)}: ${item.title}${move ? ` · ${move}` : ""}`);
  const brand = BRAND_COLORS.has(options.brand) ? options.brand : null;
  return { card, el: h("div", { class: ["card-ranked", brand && `card-ranked--${brand}`] },
    h("span", { class: "card-ranked__number", "aria-hidden": "true" }, String(rankOf(item))), card) };
}

import { h, mount, svg } from "../core/dom.js";
import { bytes, duration, genres, lastPlayed, percent, wordmark } from "../core/format.js";
import { ICONS, isTitleItem, platformMark, systemIconName } from "../core/icons.js";
import { alternativeRunner, isGame, isWatchable, primaryLabel, remindAction, runnerName } from "../core/library.js";
import { trimmedLogo } from "../core/foryou.js";
import { comingCountdown } from "../core/media-plan.js";
import { Button } from "./button.js";
import { appIcon } from "./card.js";
import { Eyebrow, fitLines, Pill, PlatformMark } from "./ui.js";
import { eyebrowOf } from "./tiles.js";
import { reasonOnly } from "../core/format.js";

/** Información grande del juego seleccionado: sistema, título, datos y acciones. */

/** El porqué de lo enfocado (R2): el de su lista («En tendencia», «Lo que pediste»), «Seguir viendo» o «Seguir jugando». */
export function reasonOf(item) {
  if (!item) return null;
  const extra = item.extra || {};
  if (item.source === "collection") return item.collection?.type === "platform" ? reasonOnly(extra.eyebrow) : null;
  if (item.category === "cloud") return reasonOnly(extra.eyebrow);
  if (item.source === "coming") return "Llega pronto"; // EN5
  if (item.source === "cinemeta" || item.source === "genre") return reasonOnly(extra.eyebrow) || (item.progress > 0 ? "Seguir viendo" : null);
  return eyebrowOf(item);
}

/** De dónde es lo enfocado, al principio de la línea de datos: su ícono (el de su app, su consola o su colección) y su nombre
 * («Steam», «Nintendo Switch», «Premio»). Una película o serie no: su tipo ya lo dicen el arte y sus datos. */
function whereOf(item) {
  if (item.source === "cinemeta" || item.source === "stremio" || item.source === "genre" || item.source === "coming" || item.category === "cloud") return null;
  const collection = item.source === "collection";
  if (collection && item.collection?.type === "platform") return null;
  const text = collection ? item.extra?.eyebrow : item.subtitle || item.category;
  if (!text) return null;
  const icon = appIcon(item);
  const mark = icon ? h("img", { class: "hero__fact-mark--platform", src: icon, alt: "" })
    : collection ? svg(ICONS[item.collection?.type === "award" ? "trophy" : "list"])
      : isTitleItem(item) ? null : PlatformMark(platformMark(item), svg(ICONS[systemIconName(item)]));
  return h("span", { class: "hero__fact--where" }, mark, text);
}

/** El episodio de algo que vas viendo («T1 E3» y su nombre, si no es solo «Episodio 3»), al principio de la línea de datos. */
export function episodeOf(item) {
  const text = [item.subtitle, item.extra?.eyebrow].filter(Boolean).join(" · ");
  const ep = /T(\d+)\s*E(\d+)/.exec(text);
  if (!ep) return [];
  const name = String(item.extra?.episode_title || "").trim();
  const plain = !name || /^(episodio|episode)\s*\d+$/i.test(name) || new RegExp(`^E${ep[2]}$`).test(name);
  return [`T${ep[1]} E${ep[2]}`, !plain && name].filter(Boolean);
}

export function createHero({ onAction, onKind = null, onTool = null, onLayout = null }) {
  // Todo · Películas · Series a la vista (como la franja del Inicio del iPhone): pestañas de texto que filtran toda la
  // sección. Con el mando, ☰ › Mostrar; con el dedo o el mouse, aquí mismo. Solo en Películas y series (setKinds).
  const kinds = h("div", { class: "hero__kinds", role: "tablist", "aria-label": "Mostrar", hidden: true });
  const eyebrow = h("div", { class: "hero__eyebrow" });
  const title = h("h1", { class: "hero__title" });
  // Logotipo del título (Stremio): más rico que el texto; si no carga, vuelve el texto.
  const logo = h("img", { class: "hero__logo", alt: "", hidden: true });
  logo.addEventListener("error", () => { logo.hidden = true; title.hidden = false; });
  logo.addEventListener("load", () => { title.hidden = true; logo.hidden = false; fitSoon(); });
  const facts = h("div", { class: "hero__facts" });
  const description = h("p", { class: "hero__description" });
  const actions = h("div", { class: "button-row hero__actions" });
  // Una frase para Alexa según lo enfocado (solo si Alexa está configurada).
  // La frase va al lado de los botones, no debajo: debajo se salía del destacado y se cortaba.
  const row = h("div", { class: "hero__row" }, actions);
  const content = h("div", { class: "hero__content" }, eyebrow, logo, title, facts, description, row);
  // Las pestañas, fuera de lo que se desvanece al cambiar de título: se quedan quietas (antes parpadeaban con cada cambio).
  const el = h("main", { class: "hero" }, kinds, content);
  let timer;

  /**
   * Que todo quepa y los botones nunca se corten: si no alcanza el alto, primero la descripción
   * baja a una línea, luego se va, y al final el título queda en una línea.
   */
  function fit() {
    fitText();
    fitControls();
  }

  /**
   * Los botones nunca salen recortados (QA 7 dic 2026: con una fila de fechas al frente, más alta, «Ver la serie» salía partido).
   * Si no caben enteros, primero se va el renglón de datos (`hero--no-facts`); si aun así no caben, se van los botones enteros
   * (`hero--no-buttons`) y el pie dice lo que hacían (main.js lee `buttonsShown`).
   */
  let buttonsShown = true;
  function fitControls() {
    el.classList.remove("hero--no-facts", "hero--no-buttons");
    if (!el.isConnected || !el.clientHeight || !row.offsetParent) return report(true);
    const floor = () => el.getBoundingClientRect().bottom - parseFloat(getComputedStyle(el).paddingBottom) + 1;
    const cut = () => row.getBoundingClientRect().bottom > floor();
    if (cut()) el.classList.add("hero--no-facts");
    if (cut()) el.classList.add("hero--no-buttons");
    report(!el.classList.contains("hero--no-buttons"));
  }
  function report(shown) {
    if (shown === buttonsShown) return;
    buttonsShown = shown;
    onLayout?.();
  }

  function fitText() {
    description.classList.remove("hero__description--short");
    title.classList.remove("hero__title--short");
    title.classList.toggle("hero__title--long", title.dataset.long === "1");
    description.style.display = "";
    // También si el nombre (sin logo) cedió alto y ya no le caben sus renglones: entonces va en uno.
    const overflows = () => content.scrollHeight > content.clientHeight + 1 || (!title.hidden && title.scrollHeight > title.clientHeight + 1);
    if (!overflows()) return;
    description.classList.add("hero__description--short");
    if (!overflows()) return;
    description.style.display = "none";
    if (!overflows()) return;
    // Antes de cortarlo en un renglón con «…», la letra del nombre largo: «Hasta el viento tiene miedo» (27 letras) en la
    // caja fija de Películas y series salía «Hasta el viento tien…» (4 nov). Y si aun así no cabe, en un renglón ya entero.
    title.classList.add("hero__title--long");
    if (!overflows()) return;
    title.classList.add("hero__title--short");
  }
  /** Si las herramientas no caben a lo ancho (letra grande o muy grande en 1280: «Búsqueda avanzada» se salía de la pantalla),
   *  sus nombres se pliegan al ícono y salen al enfocarlas o señalarlas, como Buscar (IN3-A); cabiendo, van completas (PS-2). */
  function fitKinds() {
    if (kinds.hidden) return;
    kinds.classList.remove("hero__kinds--tight");
    if (kinds.getBoundingClientRect().right > el.getBoundingClientRect().right + 1) kinds.classList.add("hero__kinds--tight");
  }
  if (globalThis.ResizeObserver) {
    new ResizeObserver(() => { fit(); fitKinds(); }).observe(el);
    // La fila también cambia sola (Ajustes › Tamaño del texto): se vuelve a medir. Estable: fitKinds deja la misma clase para
    // el mismo ancho, así que no rebota.
    new ResizeObserver(() => fitKinds()).observe(kinds);
  }
  // Medir en el siguiente cuadro, una sola vez (V2, 10 nov 2026): fit() lee el layout y, llamado en medio de pintar el
  // título nuevo (y otra vez cuando llega su logo), obligaba al navegador a calcularlo de más. En requestAnimationFrame lee
  // cuando ya se escribió todo lo de esa tecla, antes de pintar: lo que se ve es lo mismo, en el mismo cuadro.
  let fitting = 0;
  function fitSoon() {
    if (fitting) return;
    fitting = requestAnimationFrame(() => { fitting = 0; fit(); });
  }

  function fill(item, glyphs, runningId) {
    if (!item) {
      // Sin nada enfocado (Películas y series cargando o sin poder cargar) el destacado queda vacío: antes decía «Orbital» y se
      // quedaba con el logo de lo último que mostró (el de Hades, un juego, sobre las películas; QA 7 dic 2026).
      mount(eyebrow);
      title.textContent = "";
      logo.hidden = true;
      logo.removeAttribute("src");
      mount(facts);
      description.textContent = "";
      description.hidden = true;
      mount(actions);
      return;
    }
    const runner = item.runners?.length > 1 ? runnerName(item) : null;
    const extra = item.extra || {};
    // R2 (11 nov 2026): arriba, solo el porqué en turquesa (Eyebrow), como en toda la interfaz: «Seguir viendo», «N.º 1 en
    // Netflix», «Lo que pediste», «Seguir jugando». Lo que dice qué es («Serie · T1 E3», «Steam», «Premio») ya no va arriba:
    // de dónde es (con su ícono) y el episodio abren la línea de datos, sin repetirse.
    const where = whereOf(item);
    mount(eyebrow, Eyebrow(reasonOf(item)));
    title.textContent = item.title;
    title.dataset.long = item.title.length > 28 ? "1" : "";
    title.classList.toggle("hero__title--long", item.title.length > 28);
    // Un premio: su nombre con remate y su metal, como el logo de un título (Óscar en oro, Emmy en plata…).
    const award = item.source === "collection" && item.collection?.type === "award" ? item.collection.tint || "gold" : null;
    title.classList.toggle("award-wordmark", !!award);
    title.classList.toggle("award-wordmark--gold", award === "gold");
    title.classList.toggle("award-wordmark--silver", award === "silver");
    title.classList.toggle("award-wordmark--bronze", award === "bronze");
    if (award) title.textContent = wordmark(item.title);
    if (title.dataset.long === "1" && !award) fitLines(title); // dos renglones y, si no cabe, palabra entera (hero.css)
    else { delete title.dataset.fitLines; title.classList.remove("fit-line"); title.style.removeProperty("--fit-scale"); }
    title.hidden = false;
    logo.hidden = true;
    // El logo recortado y guardado por Orbital (/api/foryou/logo), no el original de internet: carga al instante.
    if (extra.logo) logo.src = trimmedLogo(extra.logo);
    else logo.removeAttribute("src");
    logo.classList.toggle("hero__logo--mono", !!extra.logoMono); // el logo de un estudio, en blanco
    // Películas y series: sin sinopsis, solo el año (Fernando, 11 nov 2026: «dejemos solamente el año como estaba antes»;
    // deshace T10, que ponía una oración de la sinopsis). La sinopsis vive en la ficha.
    const about = item.source === "cinemeta" ? "" : extra.description || "";
    description.textContent = about;
    description.hidden = !about;

    const watchable = isWatchable(item);
    const said = item.source === "stremio" ? (item.subtitle || "").split(" · ").find((p) => p.startsWith("quedan")) : null;
    const left = said || null;
    const list = item.category === "cloud" ? [h("span", {}, item.subtitle || "")] // PT22: «Bajando en la nube · 42 % · Lo acabas de pedir aquí»
      // Películas y series: de datos, solo el año (Fernando, 11 nov 2026, deshace T10: sin calificación, géneros ni duración);
      // en «Lo nuevo de lo tuyo», antes el episodio («T2 E7», R2: una vez, aquí y no en la etiqueta turquesa).
      : item.source === "cinemeta" ? [extra.episode, extra.year].filter(Boolean).map((text) => h("span", {}, String(text)))
      : item.source === "stremio" ? [
      ...episodeOf(item), left && left.replace(/^q/, "Q"), extra.rating && `★ ${extra.rating}`, genres(extra.genres).slice(0, 2).join(", "),
      lastPlayed(item.last_played, Date.now(), "Visto"),
    ].filter(Boolean).map((text) => h("span", {}, text)) : [
      lastPlayed(item.last_played, Date.now(), watchable ? "Visto" : "Jugado") || (isGame(item) ? "Sin jugar todavía" : null),
      watchable ? percent(item.progress) && `${percent(item.progress)} visto` : duration(item.playtime) && `${duration(item.playtime)} en total`,
    ].filter(Boolean).map((text) => h("span", {}, text));
    if (where) list.unshift(where);
    if (runner) list.push(h("span", {}, runner));
    if (item.source === "steam") { // Steam: tamaño en disco y si le falta una actualización
      if (bytes(extra.size)) list.push(h("span", {}, bytes(extra.size)));
      if (extra.update) list.push(h("span", { class: "hero__fact--warning" }, "Actualización pendiente"));
    }
    if (extra.port) list.push(h("span", {}, "Versión para PC")); // un port (gow3_pc…): en la sección de su consola, sin emulador
    if (item.favorite) list.push(h("span", { class: "hero__fact--favorite" }, svg(ICONS.heartFill), "Favorito"));
    if (item.source === "coming") { // EN5: un estreno dice qué día sale y cuánto falta («Película · Sábado 5 de diciembre · En 2 días»)
      const c = item.coming;
      list.splice(0, list.length, ...["Película", c.date[0].toUpperCase() + c.date.slice(1), comingCountdown(c.days)].map((text) => h("span", {}, text)));
    }
    if (item.source === "collection") { // una tarjeta de colección: qué es y cuántos tiene, no «Sin jugar todavía»
      const c = item.collection || {};
      list.splice(0, list.length, ...[where, ...[c.detail, c.count != null && `${c.count} títulos`].filter(Boolean).map((text) => h("span", {}, text))].filter(Boolean));
    }
    // Cada dato con su «·» delante en una sola pieza: el renglón parte entre datos (hero.css · .hero__facts).
    mount(facts, list.map((node, i) => (i ? h("span", { class: "hero__fact-pair" }, h("span", { class: "hero__fact-sep", "aria-hidden": "true" }, "·"), node) : node)));

    const alt = alternativeRunner(item);
    // Películas y series: X abre la ficha (episodios, desde el principio, elegir fuente). MN-A (Fernando, 27 nov 2026): sin su
    // botón redondo; con el dedo o el mouse se llega por ··· («Ver ficha» o «Ver episodios», lo primero, con «También con X»).
    const sheet = isWatchable(item) && item.id !== runningId;
    mount(actions,
      Button({ label: primaryLabel(item, runningId), glyph: glyphs.select, variant: "primary", onPress: () => onAction("select") }),
      !sheet && alt && item.id !== runningId && Button({ label: `Con ${alt.name}`, glyph: glyphs.alt, yields: true, ariaLabel: `Abrir con ${alt.name}`, onPress: () => onAction("alt") }),
      // Antes era "☰", el mismo glifo del botón Menú del mando: se confundían.
      // EN5 «Llega pronto»: con su ficha en A, Y es la campana (no hay Opciones); sin ficha, A ya la pide.
      item.source === "coming" ? item.coming?.imdb && Button({ label: remindAction(item), glyph: glyphs.options, icon: "bell", onPress: () => onAction("options") })
        : item.source !== "genre" && item.source !== "collection" && Button({ label: "Opciones", glyph: glyphs.options, icon: "more", onPress: () => onAction("options") }));
    fitSoon();
  }

  /** Actualiza con una transición corta. `immediate` evita la animación (p. ej. al cambiar glifos). */
  function update(item, glyphs, { immediate = false, runningId = null } = {}) {
    clearTimeout(timer);
    if (immediate) {
      // Si había una transición a medias, se cancela: que el héroe no se quede invisible.
      content.classList.remove("hero__content--leaving");
      return fill(item, glyphs, runningId);
    }
    content.classList.add("hero__content--leaving");
    timer = setTimeout(() => {
      fill(item, glyphs, runningId);
      content.classList.remove("hero__content--leaving");
    }, 110);
  }

  /**
   * Las pestañas Todo · Películas · Series: [[valor, nombre]] y el elegido; sin `choices`, se esconden.
   * `tools` (D5-A): lo que antes vivía en ☰, a la vista después de las pestañas como íconos (Guardado, Colecciones, Filtro
   * avanzado): [{ id, icon, label }]. Su nombre sale al enfocarlo o al pasar el mouse; con el dedo, el ícono basta.
   */
  function setKinds(choices = null, current = "all", tools = []) {
    kinds.hidden = !choices;
    el.classList.toggle("hero--steady", !!choices); // Películas y series: el héroe no cambia de alto entre títulos
    if (!choices) return mount(kinds);
    const tabs = choices.map(([value, label, icon]) => Pill(label, { on: value === current, tone: "tab", role: "tab", tabindex: "-1",
      icon: icon && ICONS[icon] ? svg(ICONS[icon]) : null, className: icon && "pill--named",
      onClick: (event) => { event.stopPropagation(); onKind?.(value); } }));
    // PS-2 (16 nov): el ícono con su nombre siempre a la vista, igual que las pestañas.
    const icons = tools.map((tool) => Pill(h("span", { class: "pill__name" }, tool.label), {
      icon: svg(ICONS[tool.icon]), tone: "tab", className: "pill--named", tabindex: "-1", "aria-label": tool.label, title: tool.label,
      onClick: (event) => { event.stopPropagation(); onTool?.(tool.id); } }));
    mount(kinds, ...tabs, icons.length ? h("span", { class: "hero__kinds-gap", "aria-hidden": "true" }) : null, ...icons);
    requestAnimationFrame(fitKinds);
  }

  /** T5: el foco del mando en una pestaña o un ícono (su índice, contando las pestañas primero), o en ninguno (null). */
  function focusKind(index = null) {
    [...kinds.querySelectorAll(".pill")].forEach((pill, i) => pill.classList.toggle("is-focused", i === index));
  }

  return { el, update, setKinds, focusKind, get buttonsShown() { return buttonsShown; } };
}

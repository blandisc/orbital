import { h, svg } from "../core/dom.js";
import { lastPlayed } from "../core/format.js";
import { kicker, platformColor, systemColor } from "../core/home.js";
import { ICONS, isTitleItem, platformMark, systemIconName } from "../core/icons.js";
import { alternativeRunner, isGame, isWatchable, needsInternet, primaryLabel } from "../core/library.js";
import { Button } from "./button.js";
import { Badge, Eyebrow, fitLine, PlatformMark, Progress } from "./ui.js";
import { reasonOnly } from "../core/format.js";

/**
 * Tiles del sistema de diseño: piezas grandes de las pantallas nuevas (Inicio y las que vienen). La consola es enfocable
 * (`.tile`, ui.css: mismo radio, mismo foco que se levanta) con `data-focus-id` (navegación espacial, core/spatial.js);
 * el destacado (`FeatureHero`) no: va sobre el arte a pantalla completa y enseña lo enfocado, como el Apple TV.
 */
const art = (src, className) => {
  if (!src) return null;
  const img = h("img", { class: className, src, alt: "", decoding: "async" });
  img.addEventListener("error", () => img.remove(), { once: true });
  return img;
};

/** Logotipo del destacado; si no carga, su lugar lo toma el título en texto. */
/** El logo, o el nombre mientras llega (4 dic 2026: «Tu infancia» enseñaba un hueco mudo mientras bajaba el logo de La
 * sirenita, como la regla de toda tarjeta, P4): si ya está a la mano va directo; si no, el nombre y al llegar, el logo. */
function featureLogo(src, title) {
  const img = h("img", { class: "feature-hero__logo", src, alt: title, decoding: "async" });
  if (img.complete && img.naturalWidth) return img;
  const name = h("h2", { class: "feature-hero__title" }, title);
  img.addEventListener("load", () => { if (img.naturalWidth && name.isConnected) name.replaceWith(img); }, { once: true });
  return name;
}

/** Dato debajo del título: lo que queda (videos) o cuándo jugaste (juegos). */
export function detailOf(item, now = Date.now()) {
  // «Película · quedan 1 h 40 min» → «Quedan 1 h 40 min»: la barra ya dice que es un video. Solo lo que falta, sin la hora.
  // Empieza con mayúscula, como todo texto suelto de Orbital («Jugaste hace 12 h», «Quedan 52 min»).
  // R2 (11 nov 2026): tampoco «Serie · »: «Serie · Serie · 2008» repetía el tipo, que ya dice `kicker`. Ni «Sigue: »: el
  // porqué va arriba; aquí, solo el dato («T1 E3», «2008»).
  const capital = (text) => (text ? text[0].toUpperCase() + text.slice(1) : null);
  if (isWatchable(item)) {
    const rest = (item.subtitle || "").replace(/^(Película|Serie)(?: · |$)/, "").replace(/^Sigue: /, "");
    return capital(rest || null);
  }
  // TV más ligera (30 nov 2026): sin «· 48 h en total» (lo dice la página del juego): «Steam · Jugaste hace 30 min».
  return capital(lastPlayed(item.last_played, now, "Jugaste"));
}

/**
 * El porqué sobre el título del destacado, como el `Eyebrow` del iPhone: «Seguir viendo» (a medias o el episodio que toca de
 * lo que sigues), «Seguir jugando», o el porqué que trae el título de su lista («En Mi lista», «En tendencia»). Lo abierto ya
 * lo dice su botón («Volver al juego»): sin rótulo. R2 (11 nov 2026): una serie de Mi lista que nunca empezaste decía
 * «Sigue»; ahora «En Mi lista». Nunca un dato («Serie · T1 E3»): ese va en la línea de datos (`reasonOnly`).
 */
export function eyebrowOf(item, runningId = null) {
  if (item.id === runningId) return null;
  if (isWatchable(item)) {
    if (item.progress > 0 || item.category === "continue") return "Seguir viendo";
    return reasonOnly(item.source === "cinemeta" ? item.extra?.eyebrow : null);
  }
  return isGame(item) && item.last_played ? "Seguir jugando" : null;
}

/** De dónde es: el ícono de su plataforma y su nombre («Steam», «Switch», «Película»), con su color. */
const mark = (item) => (isTitleItem(item) ? null : PlatformMark(platformMark(item), svg(ICONS[systemIconName(item)] || ICONS.apps)));
const tint = (item) => (platformColor(item) ? { "--platform": platformColor(item) } : undefined);

/**
 * El destacado del Inicio, como el Apple TV: sobre el arte a pantalla completa (lo pone el fondo), el logo (o el nombre), de dónde es y lo que queda o cuándo jugaste, su avance y sus botones como leyenda (A, X, Y):
 * «Jugar» o «Continuar» en blanco y los demás redondos de vidrio. Sin el porqué arriba del título (iPhone 19929ac5, 13 dic
 * 2026: «En tendencia esta semana…» sobraba sobre la portada; lo abierto ya lo dice su botón); solo `news`, un dato del día
 * («Sale hoy · 9:00 p. m.», «Nuevo hoy»). `onAction("select" | "alt" | "options")`.
 */
export function FeatureHero(item, { runningId = null, glyphs = {}, onAction, news = null }) {
  const open = item.id === runningId;
  // MN-A (Fernando, 27 nov 2026): un video ya no lleva su redondo de «Episodios» o «Ficha»: está primero en ··· (con su
  // tecla, X) y X sigue abriéndola. Un juego conserva «Con Ryujinx»: es otra cosa que hacer, no está en ···.
  const alt = !isWatchable(item) && alternativeRunner(item) && `Con ${alternativeRunner(item).name}`;
  const press = (action) => (event) => { event.stopPropagation(); onAction?.(action); };
  const detail = detailOf(item);
  // Sin «termina a las…» (DT-A quitado: Fernando, 3 dic 2026, «eso de que a qué hora acaba. Eso no me gusta»).
  return h("div", { class: ["feature-hero", needsInternet(item) && "needs-internet"] },
    Eyebrow(news, { className: "feature-hero__eyebrow" }),
    item.extra?.logo ? featureLogo(item.extra.logo, item.title) : h("h2", { class: "feature-hero__title" }, item.title),
    h("span", { class: "feature-hero__detail", style: tint(item) }, mark(item), [kicker(item), detail].filter(Boolean).join(" · ")),
    Progress(item.progress, { className: "feature-hero__progress" }),
    h("span", { class: "button-row feature-hero__actions" },
      Button({ label: primaryLabel(item, runningId), glyph: glyphs.select, variant: "primary", onPress: press("select") }),
      alt && !open && Button({ label: alt, glyph: glyphs.alt, yields: true, onPress: press("alt") }),
      Button({ label: "Opciones", glyph: glyphs.options, icon: "more", onPress: press("options") })));
}

/**
 * El destacado cuando enfocas una consola (D4-B, 10 nov 2026): antes se quedaba arriba el juego anterior, apagado y con su
 * «Jugar». Su nombre, cuántos juegos y el último que jugaste; «Entrar» en blanco y, si hay uno, «Seguir <juego>» de vidrio.
 * Lo nuevo desde la última vez es su porqué. `onAction("select" | "alt")`.
 */
export function ConsoleHero(system, { glyphs = {}, onAction, now = Date.now() }) {
  const press = (action) => (event) => { event.stopPropagation(); onAction?.(action); };
  const last = system.last;
  const games = `${system.count} juego${system.count === 1 ? "" : "s"}`;
  const played = last ? lastPlayed(last.last_played, now, `Jugaste ${last.title}`) : null;
  const why = system.fresh > 0 ? `${system.fresh} juego${system.fresh === 1 ? "" : "s"} nuevo${system.fresh === 1 ? "" : "s"}` : null;
  return h("div", { class: ["feature-hero", "feature-hero--console", system.system === "geforcenow" && "needs-internet"] },
    Eyebrow(why, { className: "feature-hero__eyebrow" }),
    // V14 (ronda 1): en la tele, sobre su nombre, la foto (o el logo) de la consola en la caja del logo del destacado: sin ella
    // quedaban ~330 px vacíos arriba de «Steam». En la mano, como siempre.
    globalThis.document?.documentElement?.dataset?.layout === "tv" && art(system.photo, "feature-hero__console"),
    h("h2", { class: "feature-hero__title" }, system.name),
    h("span", { class: "feature-hero__detail", style: { "--platform": systemColor(system.system) } },
      // TV más ligera (30 nov 2026): cuántos juegos ya lo dice la consola enfocada justo abajo; aquí solo si no jugaste nada.
      svg(ICONS.gamepad), played || games),
    h("span", { class: "button-row feature-hero__actions" },
      Button({ label: "Entrar", glyph: glyphs.select, variant: "primary", onPress: press("select") }),
      last && Button({ label: `Seguir ${last.title}`, glyph: glyphs.alt, yields: true, onPress: press("alt") })));
}

/** Consola: su foto (o la portada de lo último, si no hay foto) y cuántos juegos. Lo último que jugaste ya no va aquí
 * (lo dice la leyenda: «X · Seguir Pikmin 2»): la tarjeta queda cuadrada, sin hueco. */
export function ConsoleTile(system, { focusId, index = 0, onPress }) {
  return h("div", {
    class: ["tile", "tile--console", system.system === "geforcenow" && "needs-internet"], role: "button", tabindex: "-1", "data-focus-id": focusId, onClick: onPress,
    "aria-label": `${system.name}: ${system.count} juegos`, style: { "--i": index, "--glow": systemColor(system.system) },
  },
  h("span", { class: "tile--console__glow" }),
  // Lo nuevo, en la esquina: en su propio renglón empujaba el texto y se cortaba abajo (la «g» de «juegos» en Steam).
  system.fresh > 0 && Badge(`+${system.fresh} nuevo${system.fresh === 1 ? "" : "s"}`, { className: "tile--console__fresh" }),
  h("span", { class: "tile--console__media" },
    system.photo ? art(system.photo, system.logo ? "tile--console__logo" : "tile--console__photo") : art(system.cover, "tile--console__cover")),
  h("span", { class: "tile--console__text" },
    // Regla 16: si aun así no cabe («GameCu…» en 1280), se achica antes de cortarse (clipped_text.js ya ve la «…», 4 dic 2026).
    fitLine(h("strong", { class: "tile--console__name", style: { "--name-chars": String(Math.max(8, [...system.name].length)) } }, system.name)),
    fitLine(h("span", { class: "tile--console__count" }, `${system.count} juego${system.count === 1 ? "" : "s"}`)))); // regla 16: «116 juegos» con letra muy grande
}


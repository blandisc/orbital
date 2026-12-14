/** Lógica pura sobre la biblioteca (filas, foco, emuladores). */

export const clamp = (value, min, max) => Math.max(min, Math.min(value, max));

/** Ajusta (r, c) a los límites de las filas. */
export function clampFocus(rows, r, c) {
  if (!rows.length) return { r: 0, c: 0 };
  const row = clamp(r, 0, rows.length - 1);
  return { r: row, c: clamp(c, 0, rows[row].items.length - 1) };
}

/**
 * Después de recargar la biblioteca, intenta mantener el foco en el mismo juego,
 * dentro de la misma fila (por id de fila); si ya no existe, se queda en la misma posición.
 */
export function restoreFocus(rows, { rowId, itemId, r, c }) {
  const sameRow = rows.findIndex((row) => row.id === rowId);
  if (sameRow >= 0) {
    const col = rows[sameRow].items.findIndex((i) => i.id === itemId);
    if (col >= 0) return { r: sameRow, c: col };
    return clampFocus(rows, sameRow, c);
  }
  return clampFocus(rows, r, c);
}

export const itemAt = (rows, r, c) => rows[r]?.items[c] ?? null;

/**
 * Foco al cambiar de fila: cada fila recuerda en qué juego te quedaste (`memory`: id de fila ->
 * columna). Una fila que no has visitado empieza en su primer juego.
 */
export function rowJump(rows, memory, r, delta) {
  const target = clamp(r + delta, 0, Math.max(0, rows.length - 1));
  return clampFocus(rows, target, memory[rows[target]?.id] ?? rows[target]?.startAt ?? 0); // «Lo nuevo de lo tuyo» abre en hoy
}

/** Proporción típica (ancho / alto) de las portadas de cada sistema, medida en una biblioteca real. */
export const COVER_RATIOS = { gba: 1, gb: 1, gbc: 1, nds: .9, psx: 1, ps1: 1, gamecube: .71, gc: .71, wii: .71, xbox: .705,
  xbox360: .705, steam: .667, psp: .57, switch: .618, ps3: .86, ps4: .79 };

/** La forma de las cajas de una consola (Juegos: todas sus portadas con esa forma; GBA cuadradas). */
export const systemRatio = (system) => COVER_RATIOS[String(system || "").replace(/-.*/, "")] ?? .7;
export const RATIO_RANGE = [.55, 1.15]; // una captura mal descargada no deforma la fila

export const clampRatio = (ratio) => clamp(ratio, ...RATIO_RANGE);

/** Proporción con la que se pinta la tarjeta antes de que cargue su imagen. */
export function coverRatio(item) {
  const system = String(item?.source || "").replace(/-.*/, ""); // "switch-eden" -> "switch"
  return COVER_RATIOS[system] ?? COVER_RATIOS[item?.category] ?? .667;
}

/**
 * Cuánto desplazar una fila (px) para que la tarjeta `c` quede a la izquierda con una de
 * contexto, sin pasarse del final: una fila corta no se mueve y una larga no deja hueco.
 * `widths`: ancho de cada tarjeta (cambia con la proporción de su portada).
 */
export function rowOffset(widths, c, { gap, grow = 0, visible }) {
  const lefts = [];
  let x = 0;
  for (const w of widths) {
    lefts.push(x);
    x += w + gap;
  }
  const total = Math.max(0, x - gap) + grow; // la enfocada mide `grow` de más
  const max = Math.max(0, total - visible);
  return Math.min(lefts[Math.max(0, c - 1)] ?? 0, max);
}

/** Fila centrada (Tus plataformas, Premios…): la enfocada lo más cerca del centro de lo visible, como el carrusel centrado
 *  del iPhone, pero la fila siempre arranca con una tarjeta entera en el margen (antes la de la izquierda quedaba cortada a
 *  la mitad, «comida»): se elige el arranque de tarjeta más cercano al centro ideal. Las primeras arrancan pegadas a la
 *  izquierda y al final no se pasa de la última. La enfocada crece desde su centro. */
export function centeredOffset(widths, c, { gap, grow = 0, visible }) {
  const lefts = [];
  let x = 0;
  for (const w of widths) { lefts.push(x); x += w + gap; }
  const total = Math.max(0, x - gap) + grow;
  if (total <= visible) return 0; // caben todas
  const focusLeft = lefts[c] ?? 0;
  const need = focusLeft + (widths[c] ?? 0) + grow - visible; // desde aquí, la enfocada cabe entera a la derecha
  const ideal = Math.min(focusLeft + grow / 2 + (widths[c] ?? 0) / 2 - visible / 2, total - visible);
  const fits = lefts.filter((left) => left <= focusLeft && left >= need);
  if (!fits.length) return Math.max(0, Math.min(focusLeft, total - visible));
  return fits.reduce((best, left) => (Math.abs(left - ideal) < Math.abs(best - ideal) ? left : best));
}

/** El emulador alternativo (p. ej. Eden cuando el predeterminado es Ryujinx). */
export const alternativeRunner = (item) => item?.runners?.find((r) => r.id !== item.runner) ?? null;

export const runnerName = (item, runnerId) =>
  item?.runners?.find((r) => r.id === (runnerId || item.runner))?.name ?? null;

/** Una película o serie (lo tuyo de Trakt o del catálogo). */
export const isWatchable = (item) => item?.source === "stremio" || item?.source === "cinemeta";

/** Lo que no funciona sin internet: películas y series (se ven en línea), los juegos en la nube, las apps web, la TV en
 * vivo y un juego de Steam sin instalar (instalarlo baja de internet). Lo demás —tus juegos y emuladores— sí. */
export const needsInternet = (item) => !!item && item.download?.status !== "done" && (isWatchable(item) || item.source === "geforcenow"
  || item.category === "continue" || item.extra?.installed === false || /^https?:/i.test(item.uri || "") || item.kind === "channel");

/** Una serie (su ficha muestra los episodios). */
export const isSeries = (item) => item?.source === "cinemeta" && String(item?.id ?? "").startsWith("cinemeta:series:")
  || item?.kind === "series";

/** Las apps y la multimedia no muestran "Sin jugar todavía". */
export const isGame = (item) => !!item && !isWatchable(item) && item.category !== "media" && item.category !== "apps" && item.source !== "genre"
  && item.source !== "collection" && item.source !== "coming" && item.source !== "search"; // «Buscar» (y un puesto del Top 10 sin póster) no es un juego

/** EN5: lo que hace la campana de un estreno: «Avísame» o, ya pedido, «Quitar el aviso». */
export const remindAction = (item) => (item?.coming?.reminded ? "Quitar el aviso" : "Avísame");

/**
 * Texto del botón principal. `runningId`: lo que está abierto ahora (se vuelve a él, no se relanza).
 * Un solo vocabulario: "Volver al juego" para algo abierto; "Continuar la película" o "Continuar la serie" para un video a medias.
 */
export const primaryLabel = (item, runningId = null) => {
  if (item && item.id === runningId) {
    if (item.id.startsWith("media:") || isWatchable(item)) return "Volver al video"; // Stremio o el reproductor
    return item.category === "apps" || item.category === "media" ? "Volver a la app" : "Volver al juego";
  }
  if (item?.source === "search") return "Buscar";
  // Una descarga: lista, se ve (del disco); si no, cómo va. El avance de la barra es la descarga, no lo visto.
  if (item?.download) return item.download.status === "done" ? `Ver${item.download.detail ? ` ${item.download.detail}` : ""}` : "Cómo va";
  // Lo pedido a la nube (RX1-TV-A): ya listo, se ve; si no, su hoja (cuánto lleva). La barra es lo bajado, no lo visto.
  if (item?.request) return item.request.state === "ready" ? "Ver" : "Cómo va";
  if (item?.source === "genre") return "Ver títulos"; // Por género: abre su lista
  // EN5 «Llega pronto» (3 dic 2026): con su IMDb, A abre su ficha (la campana va con Y); sin él, A pide o quita el aviso.
  if (item?.source === "coming") return item.coming?.imdb ? "Ficha" : remindAction(item);
  // Una tarjeta de colección (plataforma, premio, estudio, año, lista) abre su lista; «Porque viste X», su ficha.
  if (item?.source === "collection") return item.collection?.type === "seed" ? "Ficha" : ["decide", "deck"].includes(item.collection?.type) ? "Empezar" : "Ver la lista"; // V15 (ronda 2): el título ya dice «Decide por mí»
  if (item?.category === "apps" || item?.category === "media") return "Abrir"; // YouTube, Stremio: no se «juegan»
  if (item?.extra?.installed === false) return "Instalar"; // de tu cuenta de Steam, sin instalar: abre su instalación
  // X1-B: «Continuar» con su objeto (como DecideView del iPhone). Una serie de Trakt en «A continuación» dice su tipo en `extra.kind`
  // (como altLabel): sin eso, Los Simpson decían «Continuar la película» (27 nov 2026).
  if (isSeries(item) || item?.extra?.kind === "series") return item.progress > 0 ? "Continuar la serie" : "Ver la serie";
  return isWatchable(item) ? (item.progress > 0 ? "Continuar la película" : "Ver") : "Jugar"; // V1 (TB-44): «Continuar» con su objeto
};

/**
 * Secciones de la barra superior (se cambian con LB/RB), para no navegar 13 filas seguidas.
 * Inicio mezcla lo tuyo; cada fila puede estar en más de una sección.
 */
export const SECTIONS = [
  // Para ti: recomendaciones (su propia vista, sin filas). A la izquierda del Inicio: LB desde el Inicio.
  { id: "foryou", title: "Explorar", rows: () => false, always: true },
  // Inicio: una sola fila para retomar (juegos y videos juntos) y tus favoritos.
  { id: "home", title: "Inicio", rows: (id) => ["jump", "favorites"].includes(id), always: true },
  { id: "games", title: "Juegos", rows: (id) => ["recent", "steam", "geforcenow"].includes(id) || id.startsWith("emulators:") },
  // Lo tuyo primero (Seguir viendo). Buscar es un atajo (botón Vista o la píldora de arriba).
  // Con la curaduría de Para ti (core/curation.js) entre lo tuyo y lo popular: Top 10, plataformas, tus listas.
  // Como Para ti › Listas del iPhone (core/media-plan.js): el mismo orden y los mismos nombres. Mi lista vive en
  // «Listas de Stremio». Sin la fila «Multimedia» (Buscar, Stremio, YouTube): el usuario ya no la usa; Buscar es ⧉.
  // Siempre en la barra (como TV): la curaduría llega unos segundos después y la pestaña aparecía tarde (y la barra se
  // recorría al llegar). Mientras, la sección dice que está cargando (main.js · emptyFor).
  // «Seguir viendo» (lo que dejaste a medias en Stremio, lo más reciente primero) va justo debajo de Destacados: lo tuyo
  // antes que lo popular. También sigue en el Inicio, mezclado con los juegos.
  { id: "media", title: "Películas y series", rows: (id) => id === "continue" || id.startsWith("curated:"),
    order: ["curated:spotlight", "continue", "curated:*"], always: true },
  // TV en vivo: los canales de México (su propia vista, sin filas de biblioteca). Siempre a la vista: aunque
  // la lista aún no llegue, la sección dice qué está pasando en vez de desaparecer de la barra.
  { id: "tv", title: "TV en vivo", rows: () => false, always: true },
  // (Sin «Apps»: los accesos de config.yaml —apps:— siguen en la biblioteca, pero sin sección propia; se abren con Buscar o por voz.)
];

/** Filas de una sección. Una sección vacía (p. ej. Inicio sin nada jugado) cae en Juegos. */
export function sectionRows(rows, sectionId) {
  const section = SECTIONS.find((s) => s.id === sectionId) ?? SECTIONS.find((s) => s.id === "home");
  const picked = rows.filter((row) => section.rows(row.id));
  // «curated:*» toma el lugar de todos los curados (que conservan su orden: el sort es estable).
  const place = (id) => { const at = section.order.indexOf(id); return at >= 0 ? at : section.order.indexOf(`${id.split(":")[0]}:*`); };
  if (section.order) picked.sort((a, b) => place(a.id) - place(b.id));
  return picked.length || section.id !== "home" ? picked : sectionRows(rows, "games");
}

const fold = (text) => String(text || "").normalize("NFD").replace(/[̀-ͯ]/g, "").toLowerCase();

/**
 * Buscar en tu biblioteca (juegos y apps) desde el buscador global: todas las palabras deben
 * aparecer en el título; primero lo que empieza igual. Películas y series las busca Cinemeta.
 */
export function searchLibrary(rows, query, limit = 8) {
  const words = fold(query).split(/\s+/).filter(Boolean);
  if (!words.length) return [];
  const seen = new Set();
  const found = [];
  for (const item of rows.flatMap((row) => row.items)) {
    if (seen.has(item.id) || ["search", "cinemeta", "stremio"].includes(item.source)) continue;
    seen.add(item.id);
    const title = fold(item.title);
    if (words.every((w) => title.includes(w))) found.push({ item, starts: title.startsWith(words[0]) });
  }
  found.sort((a, b) => Number(b.starts) - Number(a.starts));
  return found.slice(0, limit).map((f) => f.item);
}

/** Secciones con contenido (las vacías no se muestran en la barra; Para ti e Inicio, siempre). */
export const visibleSections = (rows) => SECTIONS.filter((s) => s.always || rows.some((r) => s.rows(r.id)));

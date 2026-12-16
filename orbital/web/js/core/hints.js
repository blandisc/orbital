import { barHints } from "./bar.js";

/**
 * Qué controles mostrar en el pie (lógica pura, con pruebas en tests/web).
 *
 * Una sola gramática: como mucho tres pistas a la vista y Menú al final (como el iPhone, 31 oct 2026; `capHints`), B siempre
 * «Atrás». Lo que la barra de arriba
 * ya enseña con su botón (Buscar, LB/RB · Sección) y lo obvio (↑↓) va con `offscreen`: la tele no lo dibuja, pero el
 * control del iPhone sí lo recibe (legendOf) para rotular sus botones.
 *
 * Jugar, "Con Eden" y Opciones ya están en los botones del héroe con su glifo, así que el
 * pie no los repite: solo enseña cómo moverse y cómo volver.
 */
export function footerHints(glyphs, { sheetOpen = false, adjustable = false, inert = false, atHome = true, atTop = true, longRow = false, groups = false, running = null, rows = 2,
  primary = null, alt = null, remind = null, heroButtons = false, stage = null, kinds = null, kindAction = null, status = null, retry = false,
  options = false } = {}) {
  if (sheetOpen) {
    // Una fila que solo informa («Cómo se usa», ejemplos de Alexa): A no hace nada, no se ofrece.
    // En una hoja larga de solo lectura («Qué hace cada botón», «Lo que puedes decir»), ↑↓ recorren la lista: el pie lo dice.
    if (inert) return [{ glyph: glyphs.rows, label: "Recorrer" }, { glyph: glyphs.back, label: "Atrás" }];
    // En un ajuste (‹ Grande ›) lo que se hace es cambiarlo: ◀ ▶ (A también pasa al siguiente).
    return [adjustable ? { glyph: glyphs.sides, label: "Cambiar" } : { glyph: glyphs.select, label: "Elegir" },
      { glyph: glyphs.back, label: "Atrás" }];
  }
  // T5: en las pestañas Todo · Películas · Series, A elige y ↓ regresa a la fila. D5-A: en un ícono, A dice qué abre.
  // Películas y series no pudo cargar: «Reintentar» va enfocado y A lo hace (QA 7 dic 2026).
  if (retry && kinds !== "on") return capHints([{ glyph: glyphs.select, label: "Reintentar" }, kinds === "above" && { glyph: glyphs.up, label: "Mostrar y Guardado", secondary: true },
    { glyph: glyphs.menu, label: "Menú", end: true, collapsible: true }].filter(Boolean), glyphs);
  if (kinds === "on") return capHints([{ glyph: glyphs.select, label: kindAction || "Mostrar" }, { glyph: glyphs.down, label: "Volver a la fila", secondary: true },
    { glyph: glyphs.menu, label: "Menú", end: true, collapsible: true }], glyphs);
  return capHints([
    // T9: un pedido a la nube enfocado dice su estado con palabras (el ícono de la esquina, en grande, no basta a 3 m).
    status && { glyph: "", label: status, status: true },
    // En la primera fila de Películas y series, ↑ sube a las pestañas (como los filtros de Juegos).
    // D5-A: arriba también están Guardado, Colecciones y Filtro avanzado.
    kinds === "above" && { glyph: glyphs.up, label: "Mostrar y Guardado", secondary: true },
    // Lo que hace A con la tarjeta enfocada («Continuar», «Ver»…) y X (su ficha): como en Inicio y Juegos.
    // Con el héroe a la vista, su botón ya dice A («Ver la serie»): el pie no lo repite. La X de una película o serie
    // («Episodios», «Ficha») ya no tiene botón en el héroe (MN-A, 27 nov 2026): el pie la dice, chica; «Con Ryujinx» sí lo tiene.
    primary && { glyph: glyphs.select, label: primary, offscreen: heroButtons },
    // EN5 «Llega pronto» (3 dic 2026): la campana va con Y; el pie siempre lo dice (es el único camino del mando a ella).
    remind && { glyph: glyphs.options, label: remind },
    // Sin lugar para los botones del destacado (una fila de fechas al frente con letra muy grande): Y dice lo suyo aquí.
    options && !remind && { glyph: glyphs.options, label: "Opciones" },
    alt && glyphs.alt && { glyph: glyphs.alt, label: alt, secondary: true, offscreen: heroButtons && !SHEET_ALTS.has(alt) },
    rows > 1 && { glyph: glyphs.rows, label: "Cambiar de fila", offscreen: true },
    glyphs.search && { glyph: glyphs.search, label: "Buscar", offscreen: true },
    glyphs.section && { glyph: glyphs.section, label: "Sección", offscreen: true },
    // Películas y series: LT/RT pasan de grupo (Plataformas, Premios…) en vez de saltar de 5 en 5.
    // «Porque viste»: RT salta de tus títulos a lo sugerido y LT regresa a tus títulos (solo el botón que hace eso).
    stage === "seeds" ? { glyph: String(glyphs.page).split(" ")[1], label: "Ver sugeridas", secondary: true }
      : stage === "related" ? { glyph: String(glyphs.page).split(" ")[0], label: "Tus títulos", secondary: true }
      : groups ? { glyph: glyphs.page, label: "Grupo", secondary: true } : longRow && { glyph: glyphs.page, label: "Saltar 5", secondary: true },
    // PS-4 (Fernando, 16 nov 2026: «un acceso directo para subir hasta arriba»): B ya sube; el pie lo dice.
    !atHome && { glyph: glyphs.back, label: atTop ? "Al principio" : "Subir", secondary: true },
    // Con un juego abierto, recuerda cómo volver a él (Home solo existe en el mando).
    running && glyphs.home && { glyph: glyphs.home, label: `Volver a ${shortTitle(running.title)}` },
    { glyph: glyphs.menu, label: "Menú", end: true, collapsible: true },
  ].filter(Boolean), glyphs);
}

/** Cuántas pistas se ven, sin contar Menú. */
export const MAX_HINTS = 3;

/**
 * Lo principal a la vista y lo demás en el menú: si hay más de MAX_HINTS, primero se deja de dibujar «Atrás» (B siempre
 * regresa, y con el dedo está el botón «Atrás» de la esquina) y luego «Volver a …» (Home, que también está en ☰ con su
 * botón). Quedan en la lista con `offscreen`: el control del iPhone los sigue rotulando. Nada más se esconde.
 */
export function capHints(list, glyphs = {}) {
  const shown = () => list.filter((i) => !i.offscreen && !i.end).length;
  // Primero cede la X chica de la ficha (MN-A: secundaria, también está en ···); luego B y, al último, «Volver a…».
  for (const drop of [(i) => i.secondary && SHEET_ALTS.has(i.label), (i) => i.glyph === glyphs.back, (i) => glyphs.home && i.glyph === glyphs.home]) {
    if (shown() <= MAX_HINTS) break;
    list = list.map((i) => (!i.offscreen && !i.end && drop(i) ? { ...i, offscreen: true } : i));
  }
  return list;
}

/**
 * Una frase para Alexa que sirve para lo que tienes enfocado (lógica pura, con pruebas).
 * Se ve debajo de los botones del héroe: enseña la voz sin un manual.
 */
export function alexaTip(item, { runningId = null } = {}) {
  const ask = (rest) => `«Alexa, pídele a mi consola que ${rest}»`;
  if (!item) return ask("abra Zelda");
  const title = shortTitle(item.title);
  if (item.id === runningId) return item.id === "media:player" ? ask("pause") : ask("cierre el juego");
  if (item.source === "search") return ask("busque Dune");
  if (item.source === "genre") return ask(`ponga algo de ${item.title.toLowerCase()}`); // la voz recomienda por género
  if (item.source === "collection") return null; // una lista (plataforma, premio…): la voz no la abre
  if (item.source === "stremio") return item.progress > 0 ? ask("siga viendo") : ask(`ponga ${title}`);
  if (item.source === "cinemeta") return item.kind === "series" || item.id?.startsWith("cinemeta:series:")
    ? ask(`quiero ver ${title}`) : ask(`ponga ${title}`);
  if (item.source === "geforcenow") return ask(`abra ${title} en la nube`);
  if (item.runners?.length > 1) return ask(`abra ${title} con ${item.runners.find((r) => r.id !== item.runner)?.name ?? "Eden"}`);
  return ask(`abra ${title}`);
}

/** "The Legend of Zelda: Tears of the Kingdom" -> "The Legend of Zelda" (más fácil de decir). */
export function shortTitle(title = "") {
  title = title == null ? "" : String(title);
  const clean = title.replace(/[™®©]/g, "").split(/\s*[:–—(]\s*/)[0].trim();
  return clean || title;
}


/**
 * Pie del Inicio según lo enfocado: A y X dicen exactamente qué hacen (lógica pura).
 * target = { kind: "item" | "console" | "pending" | "empty", item?, console? }
 */
/** La X de una película o serie (su ficha): desde MN-A no tiene botón en el destacado, así que el pie la dice. */
const SHEET_ALTS = new Set(["Episodios", "Ficha"]);

export function homeHints(glyphs, target, { running = null, primary = "Abrir", alt = null, sections = 2, onScreen = false, jump = null, cue = false, open = null } = {}) {
  // Buscar, Alexa o los controles, en la barra de arriba (core/bar.js): lo mismo que en TV en vivo.
  // PL-A: en lo abierto (la barra), A ya dice «Volver a …»: Home no lo repite.
  const bar = barHints(glyphs, target?.kind, { open: open && shortTitle(open) });
  if (bar) {
    return capHints([...bar, running && glyphs.home && target.kind !== "running" && { glyph: glyphs.home, label: `Volver a ${shortTitle(running.title)}` },
      { glyph: glyphs.menu, label: "Menú", end: true, collapsible: true }].filter(Boolean), glyphs);
  }
  const list = [];
  if (target?.kind === "console") {
    if (!onScreen) { // D4-B: lo de arriba ya enseña «Entrar» y «Seguir…» de la consola enfocada
      list.push({ glyph: glyphs.select, label: "Entrar" });
      if (target.console.last) list.push({ glyph: glyphs.alt, label: `Seguir ${shortTitle(target.console.last.title)}` });
    }
  } else if (target?.kind === "decide") {
    if (!onScreen) list.push({ glyph: glyphs.select, label: "Decide por mí" }); // NQ-1: lo de arriba ya enseña su botón
  } else if (target?.kind === "item") {
    if (!onScreen) {
      list.push({ glyph: glyphs.select, label: primary });
      if (alt) list.push({ glyph: glyphs.alt, label: alt });
      list.push({ glyph: glyphs.options, label: "Opciones", secondary: true });
    } else if (alt && SHEET_ALTS.has(alt)) { // el destacado enseña A y ···; su ficha (X) ya no tiene botón (MN-A): la dice el pie
      list.push({ glyph: glyphs.alt, label: alt, secondary: true });
    }
  } else {
    // El vacío del Inicio ya enseña su botón con este glifo (EmptyState): el pie no lo repite.
    list.push({ glyph: glyphs.select, label: target?.setup ? "Qué revisar" : target?.unhide ? "Mostrarlos" : "Ir a Juegos", offscreen: true });
  }
  if (glyphs.section && sections > 1) list.push({ glyph: glyphs.section, label: "Sección", offscreen: true });
  // LT/RT saltan entre lo de arriba y Tus consolas (`jump`: a dónde llevan desde aquí).
  // IN1-A: con la señal de abajo a la vista (`cue`) el pie no lo repite; la tecla la dice «Cómo se usa» (MN-A: la señal va sin tecla).
  if (jump && glyphs.page) list.push({ glyph: glyphs.page, label: jump, secondary: true, ...(cue && { offscreen: true }) });
  if (running && glyphs.home) list.push({ glyph: glyphs.home, label: `Volver a ${shortTitle(running.title)}` });
  // IN3-A (Fernando, 26 nov 2026; MN-A, 27 nov: en todas las pantallas): «Menú» queda en su tecla; la palabra sale al señalarla.
  list.push({ glyph: glyphs.menu, label: "Menú", end: true, collapsible: true });
  return capHints(list, glyphs);
}

/** Pie de Juegos (lógica pura): jugar lo enfocado, filtrar, o cambiar de consola en el riel. */
export function gamesHints(glyphs, target, { showAll = false } = {}) {
  const list = [];
  if (target?.kind === "filter") list.push({ glyph: glyphs.select, label: "Filtrar" });
  // Un filtro sin juegos: X es el «Ver todos» del vacío (JT-4); la tele ya lo dibuja en el botón, el iPhone lo rotula.
  if (showAll && glyphs.alt) list.push({ glyph: glyphs.alt, label: "Ver todos", offscreen: true });
  else if (target?.kind === "rail") list.push({ glyph: glyphs.select, label: "Ver sus juegos" });
  // Un juego enfocado: arriba ya se ven Jugar, Con … y Opciones con su botón; el pie no los repite.
  if (glyphs.page && target?.kind !== "rail") list.push({ glyph: glyphs.page, label: "Otra consola" });
  if (glyphs.search) list.push({ glyph: glyphs.search, label: "Buscar", offscreen: true });
  if (glyphs.section) list.push({ glyph: glyphs.section, label: "Sección", offscreen: true });
  // B: primero al primer juego; desde ahí, a Inicio. Siempre dice «Atrás», como en el resto de Orbital.
  list.push({ glyph: glyphs.back, label: "Atrás", secondary: true });
  list.push({ glyph: glyphs.menu, label: "Menú", end: true, collapsible: true });
  return capHints(list, glyphs);
}

/**
 * Pie de TV en vivo (lógica pura): A sintoniza el canal enfocado; LT/RT cambian de categoría (LB/RB, como en toda
 * la app, de sección); X vuelve a buscar y revisar los canales.
 */
export function tvHints(glyphs, target, { empty = false, failed = false, categories = 1, atStart = true, onAir = false, running = null, mine = false, tv = false, open = null } = {}) {
  const list = [];
  // En la tele, ↑ desde las pestañas sube a la barra (Buscar, Alexa, los controles): A lo abre; ↓ y B regresan a las categorías.
  // PL-A: en lo abierto (la barra), A ya dice «Volver a …»: Home no lo repite.
  const bar = barHints(glyphs, target?.kind, { open: open && shortTitle(open) });
  if (bar) {
    return capHints([...bar, running && glyphs.home && target.kind !== "running" && { glyph: glyphs.home, label: `Volver a ${shortTitle(running.title)}` },
      { glyph: glyphs.menu, label: "Menú", end: true, collapsible: true }].filter(Boolean), glyphs);
  }
  // El canal que ya está al aire: A vuelve a él (no lo sintoniza otra vez). En la tele (I7, ronda 1) el pie dice lo mismo que
  // el botón grande de arriba («Ver el canal»), y en las pestañas ◀ ▶ también cambian de categoría.
  if (!empty && target?.kind === "channel") list.push({ glyph: glyphs.select, label: onAir ? "Volver al canal" : tv ? "Ver el canal" : "Ver" });
  else if (!empty && target?.kind === "filter") list.push({ glyph: glyphs.select, label: tv ? "Ver sus canales" : "Elegir" });
  if (!empty && tv && target?.kind === "filter" && categories > 1 && glyphs.sides) list.push({ glyph: glyphs.sides, label: "Categoría" });
  else if (!empty && categories > 1 && glyphs.page) list.push({ glyph: glyphs.page, label: "Categoría" });
  if (mine && target?.kind === "channel") list.push({ glyph: glyphs.options, label: "Opciones" }); // uno de «Tus canales»
  // Sin canales, X es el botón del vacío («Reintentar» o «Buscar canales», JT-1): la tele ya lo dibuja; el iPhone lo rotula.
  // Con el error, «Reintentar» va enfocado y el pie dice su X (QA 7 dic 2026: antes callaba y no había foco).
  if (empty) list.push(failed ? { glyph: glyphs.alt, label: "Reintentar" } : { glyph: glyphs.alt, label: "Buscar canales", offscreen: true });
  else list.push({ glyph: glyphs.alt, label: "Actualizar", secondary: true });
  if (glyphs.search) list.push({ glyph: glyphs.search, label: "Buscar", offscreen: true });
  // I6 (ronda 2): «Atrás» siempre en el pie, a la derecha (como en la ficha): con tres pistas, el tope lo quitaba primero.
  list.push({ glyph: glyphs.back, label: "Atrás", end: true }); // de los canales, B vuelve a las categorías; de ahí, al Inicio
  // Con un canal al aire, recuerda cómo volver a él (Home solo existe en el mando).
  if (running && glyphs.home) list.push({ glyph: glyphs.home, label: `Volver a ${shortTitle(running.title)}` });
  list.push({ glyph: glyphs.menu, label: "Menú", end: true, collapsible: true });
  return capHints(list, glyphs);
}

/**
 * La leyenda del pie como {acción: texto} (select «Ver», back «Atrás», page «De 5 en 5», section «Sección»…), para que el
 * control del iPhone rotule sus botones igual que la tele. Una tecla que no sale en el pie no está (ahí no hace nada).
 */
export function legendOf(list, glyphs) {
  const byGlyph = new Map(Object.entries(glyphs || {}).map(([action, glyph]) => [glyph, action]));
  const legend = {};
  for (const entry of list || []) {
    const action = byGlyph.get(entry?.glyph);
    if (action && entry.label && !(action in legend)) legend[action] = entry.label;
  }
  return legend;
}

/**
 * La acción de un aviso de voz (el evento `toast` que manda la consola trae `action`):
 * - `voice-undo`: abrió algo parecido a lo que oyó («jades» → Hades). B «No era eso» lo cierra y busca lo que oyó.
 * - `voice-guide`: no entendió. ☰ «Lo que puedes decir».
 * Devuelve { kind, label, button, query } (button: qué botón la hace, «back» o «menu»), o null.
 */
export function voiceToastAction(action) {
  if (action?.type === "voice-undo") return { kind: "undo", label: "No era eso", button: "back", query: String(action.query || "") };
  if (action?.type === "voice-guide") return { kind: "guide", label: "Lo que puedes decir", button: "menu", query: "" };
  return null;
}

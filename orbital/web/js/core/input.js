/**
 * Entrada unificada: teclado, rueda del ratón y mando (Gamepad API) se traducen a
 * acciones abstractas ("up", "select", "options"...). La app solo conoce acciones.
 */
import { acquire as acquirePads, pads as readPads, release as releasePads } from "./pads.js";

export const KEYMAP = {
  ArrowUp: "up", ArrowDown: "down", ArrowLeft: "left", ArrowRight: "right",
  Enter: "select", " ": "select", Escape: "back", Backspace: "back",
  x: "alt", y: "options", o: "options", m: "menu", ContextMenu: "options",
  PageUp: "pageleft", PageDown: "pageright", F5: "refresh", F2: "menu", F3: "options",
  q: "prevsection", e: "nextsection", s: "search", "/": "search", d: "decide",
};

// Índices del mapeo estándar de la Gamepad API (Legion Go, Xbox, 8BitDo...).
export const PADMAP = {
  // LB/RB cambian de sección (Inicio, Juegos, Películas y series, TV en vivo); LT/RT saltan de 5 en 5.
  0: "select", 1: "back", 2: "alt", 3: "options", 4: "prevsection", 5: "nextsection", 6: "pageleft", 7: "pageright",
  // Vista (⧉) busca desde cualquier lugar; Menú (☰) abre el menú.
  8: "search", 9: "menu", 12: "up", 13: "down", 14: "left", 15: "right",
  // R3 (clic del stick derecho): «Decide por mí» desde cualquier sección (NQ-5, Fernando, 16 nov 2026).
  11: "decide",
  // 16 (Home/Guía) no: lo atiende el servidor para ir y volver entre Orbital y el juego.
};

export const REPEATABLE = new Set(["up", "down", "left", "right", "pageleft", "pageright"]);

export const GLYPHS = {
  gamepad: { select: "A", back: "B", alt: "X", options: "Y", menu: "☰", search: "⧉", rows: "↕", page: "LT RT", section: "LB RB", home: "Home",
    decide: "R3", up: "▲", down: "▼", left: "◀", right: "▶", sides: "◀ ▶" }, // la cruceta
  // home: el Home del teclado es Ctrl + Inicio (atajo global de la consola, orbital/hotkey.py).
  keyboard: { select: "Enter", back: "Esc", alt: "X", options: "Y", menu: "M", search: "S", rows: "↑↓", page: "RePág AvPág", section: "Q E", home: "Ctrl Inicio",
    decide: "D", up: "↑", down: "↓", left: "←", right: "→", sides: "← →" }, // las flechas: nadie las escribe a mano en el pie
};
// Escribiendo con un teclado físico las letras son texto: M, X y Y no pueden ser atajos ahí. Enter
// busca o avanza, Tab cambia de campo y las acciones van a teclas que no escriben.
GLYPHS.typing = { ...GLYPHS.keyboard, alt: "Retroceso", options: "F3", menu: "F2", page: "Tab" };
/** Los glifos de la leyenda mientras se escribe (con mando no cambian). */
export const typingGlyphs = (g) => (g === GLYPHS.keyboard ? GLYPHS.typing : g);
// Con el dedo no hay botones que enseñar: los glifos se ocultan con CSS ([data-input="touch"]).
GLYPHS.touch = GLYPHS.keyboard;

/** Qué hace cada glifo de la leyenda («Esc» → atrás, «Q» → la anterior): tocarlo en el pie hace lo mismo que la tecla. */
const GLYPH_ACTIONS = {
  Enter: "select", Esc: "back", X: "alt", Y: "options", M: "menu", S: "search", RePág: "pageleft", AvPág: "pageright",
  Q: "prevsection", E: "nextsection", F2: "menu", F3: "options", D: "decide", R3: "decide", "↑": "up", "↓": "down", "←": "left", "→": "right",
  A: "select", B: "back", "☰": "menu", "⧉": "search", LT: "pageleft", RT: "pageright", LB: "prevsection", RB: "nextsection", "▲": "up", "▼": "down", "◀": "left", "▶": "right",
};
export const glyphAction = (glyph) => GLYPH_ACTIONS[glyph] ?? null;
/** Las acciones de un glifo del pie, en orden: «LB RB» → [prevsection, nextsection]; la cruceta de un solo glifo, por sus
 *  flechas («↕» y «↑↓» → [up, down], M9 ronda 3: antes null y no se podía tocar). Las que no hacen nada, null. */
export const glyphActions = (glyph) => String(glyph ?? "").split(" ").filter(Boolean).flatMap((g) => {
  if (GLYPH_ACTIONS[g]) return [GLYPH_ACTIONS[g]];
  const arrows = [...g].flatMap((c) => (c === "↕" ? ["▲", "▼"] : [c]));
  return arrows.length > 1 && arrows.every((c) => GLYPH_ACTIONS[c]) ? arrows.map((c) => GLYPH_ACTIONS[c]) : [null];
});

export const keyToAction = (key) => KEYMAP[key] ?? KEYMAP[key?.toLowerCase?.()] ?? null;

// Stick: se activa al 55 % y se suelta por debajo del 35 % (histéresis: un stick que tiembla en el
// borde no dispara dos veces). En diagonal manda el eje dominante: nunca fila y columna a la vez.
export const STICK_PRESS = .55;
export const STICK_RELEASE = .35;

const dominant = (x, y) => (Math.abs(x) >= Math.abs(y) ? (x < 0 ? "left" : "right") : (y < 0 ? "up" : "down"));

/** Dirección del stick con zona muerta radial, eje dominante e histéresis. */
export function stickDirection(x, y, previous = null) {
  const magnitude = Math.hypot(x, y);
  if (previous) {
    if (magnitude < STICK_RELEASE) return null;
    const now = dominant(x, y);
    return magnitude >= STICK_PRESS && now !== previous ? now : previous;
  }
  return magnitude >= STICK_PRESS ? dominant(x, y) : null;
}

/**
 * Solo mandos con el mapeo estándar (XInput: Xbox, GameSir, la Legion Go en modo mando). Windows
 * también entrega los controles de la Legion Go como dispositivo genérico ("Legion-Controller",
 * sin mapeo) con los ejes en reposo en -1: se leían como el stick empujado sin parar (el foco se
 * movía solo y la leyenda saltaba entre teclado y mando).
 */
export const usablePad = (pad) => !!pad && pad.mapping === "standard";

/** Un stick se cuenta en el centro (para «armarlo») por debajo de esto. */
export const STICK_REST = .2;

/** ms quieto el ratón antes de esconder el cursor (con 3 s se quedaba demasiado en la tele). */
export const POINTER_IDLE = 1500;

/** Acciones activas según el estado de los mandos (botones + stick izquierdo). `memory` guarda
 * la dirección del stick de cada mando entre frames (para la histéresis) y si ya se le vio en el centro.
 *
 * Un stick no cuenta hasta verlo en el centro una vez desde que el mando se conectó: algunos mandos llegan
 * con el eje cargado hasta que se mueve por primera vez, y al conectarlo el foco se iba solo a la derecha
 * como si el stick estuviera pegado. Si de verdad lo estabas empujando, cuenta en cuanto lo sueltas. */
export function padActions(pads, memory = new Map()) {
  const active = new Set();
  pads.forEach((pad, i) => {
    if (!usablePad(pad)) return;
    for (const [index, action] of Object.entries(PADMAP)) {
      if (pad.buttons[index]?.pressed) active.add(action);
    }
    const [x = 0, y = 0] = pad.axes;
    const armedKey = `armed:${i}:${pad.id ?? ""}`;
    if (!memory.get(armedKey)) {
      if (Math.hypot(x, y) >= STICK_REST) return; // todavía sin verlo en reposo
      memory.set(armedKey, true);
    }
    const direction = stickDirection(x, y, memory.get(i) || null);
    memory.set(i, direction);
    if (direction) active.add(direction);
  });
  return active;
}

/**
 * Convierte "botón mantenido" en pulsaciones con autorrepetición (solo para moverse). Mantener
 * acelera: tras `accelerateAfter` repeticiones el paso baja a `fastRate` (filas largas).
 */
export class Repeater {
  /** `canRepeat(acción)`: qué se repite al mantener (moverse; y borrar mientras escribes, ver createInput). */
  constructor({ delay = 380, rate = 110, fastRate = 60, accelerateAfter = 8, canRepeat = (action) => REPEATABLE.has(action) } = {}) {
    this.canRepeat = canRepeat;
    this.delay = delay;
    this.rate = rate;
    this.fastRate = fastRate;
    this.accelerateAfter = accelerateAfter;
    this.held = new Map(); // acción -> próximo disparo
    this.repeats = new Map(); // acción -> repeticiones sin soltar
  }

  /**
   * Ignora lo que ya esté presionado hasta que se suelte. Al volver a Orbital desde un
   * juego con el atajo de cerrar aún sostenido, no deben abrir el menú.
   */
  swallow(active) {
    for (const action of active) this.held.set(action, Infinity);
  }

  /** ¿Esta acción se disparó por mantener el botón (no por una pulsación nueva)? */
  isRepeat(action) {
    return (this.repeats.get(action) || 0) > 0;
  }

  /** Devuelve las acciones a disparar en este frame. */
  update(active, now) {
    const fire = [];
    for (const action of [...this.held.keys()]) {
      if (!active.has(action)) {
        this.held.delete(action);
        this.repeats.delete(action);
      }
    }
    for (const action of active) {
      if (!this.held.has(action)) {
        this.held.set(action, now + this.delay);
        this.repeats.set(action, 0);
        fire.push(action);
      } else if (this.canRepeat(action) && now >= this.held.get(action)) {
        const count = (this.repeats.get(action) || 0) + 1;
        this.repeats.set(action, count);
        this.held.set(action, now + (count >= this.accelerateAfter ? this.fastRate : this.rate));
        fire.push(action);
      }
    }
    return fire;
  }
}

/** Borrar la última palabra (Retroceso mantenido; Ctrl+W). */
export const ERASE_WORD = "\u0017";

// Escribiendo: Retroceso borra, Enter busca o avanza de campo, Tab cambia de campo.
const TYPING_KEYS = { Backspace: "\b", Enter: "\n", Tab: "\t" };

/** ¿Es una tecla de texto? (para escribir en Buscar con un teclado físico) */
export const isTextKey = (event) => event.key.length === 1 && !event.ctrlKey && !event.altKey && !event.metaKey;

/**
 * Conecta teclado, rueda y mandos. onModality avisa si el usuario pasó a mando o teclado.
 * onAction(acción, { repeat }) — `repeat`: viene de mantener el botón (sin rebote).
 * Mientras `typing()` es verdadero (el teclado de Buscar), las letras van a onText y no son atajos.
 */
/**
 * `canSleep(pads)`: si con Orbital quieta se puede soltar el mando del navegador (pads.js); entonces el primer botón llega del
 * servidor y `wake()` lo vuelve a tomar. `onReading(sí)`: avisa cuando la interfaz empieza o deja de leer el mando ella misma.
 * `onError(error, {from, action})`: algo falló dentro de la lectura del mando; se anota y el mando sigue funcionando.
 */
export function createInput({ onAction, onModality, onTouch = () => {}, onText = null, typing = () => false, onTrace = null, resting = () => false,
  canSleep = () => false, onReading = () => {}, onError = (err) => console.error(err) }) {
  // Diagnóstico (entrada.log): lo que llega en bruto y lo que se dispara, con si Orbital tenía el foco.
  const trace = (entry) => onTrace?.({ ms: Date.now(), focus: document.hasFocus(), hidden: document.hidden, ...entry });
  // El cursor solo se ve mientras mueves el ratón: a los POINTER_IDLE quieto se esconde, en cualquier modo (antes solo con
  // el mando: al mover el ratón la leyenda pasaba a teclado y el cursor se quedaba en la tele). Una tecla o un botón del
  // mando lo esconde al momento.
  let pointerTimer = 0;
  const hidePointer = () => { clearTimeout(pointerTimer); delete document.body.dataset.pointer; };
  document.addEventListener("keydown", (event) => {
    hidePointer();
    if (onText && typing() && (isTextKey(event) || TYPING_KEYS[event.key])) {
      event.preventDefault();
      // Escribiendo solo se repite borrar: un Enter sostenido saltaba a los resultados y abría el primero. Mantener
      // Retroceso borra palabra por palabra («\u0017», como Ctrl+W), no letra por letra.
      if (event.repeat && event.key !== "Backspace") return;
      onModality("keyboard");
      onText(event.key === "Backspace" && event.repeat ? ERASE_WORD : TYPING_KEYS[event.key] || event.key);
      return;
    }
    trace({ src: "key", key: event.key, repeat: event.repeat });
    const action = keyToAction(event.key);
    if (!action) return;
    event.preventDefault();
    // Mantener Enter o Esc no repite: como en el mando, solo se repite moverse (antes un Enter sostenido
    // en ☰ → Apagar mandaba suspender y luego abría un juego).
    if (event.repeat && !REPEATABLE.has(action)) return;
    onModality("keyboard");
    trace({ src: "action", from: "key", action, repeat: event.repeat });
    onAction(action, { repeat: event.repeat });
  });
  // Un toque también genera eventos de ratón después: no deben devolver al modo teclado.
  let lastTouch = 0;
  // El modo táctil reacomoda la pantalla (el teclado de Buscar crece): puesto al bajar el dedo, el clic de ESE toque caía en
  // otra tecla o en nada (venías del mando, tocabas «Borrar todo» y no pasaba nada). Se marca el toque al momento (`onTouch`:
  // el primer toque solo enfoca) y el aspecto cambia cuando el toque ya hizo su clic.
  document.addEventListener("pointerdown", (event) => {
    if (event.pointerType === "touch") {
      lastTouch = performance.now();
      onTouch();
      let done = false;
      const apply = () => { if (!done) { done = true; onModality("touch"); } };
      window.addEventListener("click", () => setTimeout(apply, 0), { once: true });
      setTimeout(apply, 600); // deslizar no da clic
    }
  }, { capture: true, passive: true });
  // El ratón solo cambia la leyenda a teclado si se mueve DE VERDAD (40 px) y no estás usando el mando:
  // el touchpad y el modo ratón de la Legion Go mandan movimientos mínimos sin parar, y la leyenda
  // saltaba entre "A" y "Enter" todo el tiempo.
  let lastPad = -Infinity;
  let mouseFrom = null;
  document.addEventListener("mousemove", () => {
    document.body.dataset.pointer = "on";
    clearTimeout(pointerTimer);
    pointerTimer = setTimeout(hidePointer, POINTER_IDLE);
  }, { passive: true });
  document.addEventListener("mousemove", (event) => {
    const now = performance.now();
    if (now - lastTouch < 1000 || now - lastPad < 2000) { mouseFrom = null; return; }
    if (!mouseFrom) { mouseFrom = { x: event.screenX, y: event.screenY }; return; }
    if (Math.hypot(event.screenX - mouseFrom.x, event.screenY - mouseFrom.y) > 40) {
      mouseFrom = null;
      onModality("keyboard");
    }
  });
  // Rueda / touchpad: como mucho un paso cada 120 ms (un touchpad manda decenas de eventos).
  let lastWheel = 0;
  document.addEventListener("wheel", (event) => {
    const now = performance.now();
    if (now - lastWheel < 120) return;
    lastWheel = now;
    const vertical = Math.abs(event.deltaY) > Math.abs(event.deltaX);
    const wheeled = vertical ? (event.deltaY > 0 ? "down" : "up") : (event.deltaX > 0 ? "right" : "left");
    trace({ src: "wheel", dx: Math.round(event.deltaX), dy: Math.round(event.deltaY), mode: event.deltaMode });
    trace({ src: "action", from: "wheel", action: wheeled, repeat: false });
    onAction(wheeled, { repeat: false });
  }, { passive: true });

  // Con el teclado de Buscar abierto, mantener X (Retroceso) también se repite: borra palabra por palabra, rápido.
  const repeater = new Repeater({ canRepeat: (action) => REPEATABLE.has(action) || (action === "alt" && typing()) });
  const sticks = new Map();
  // Durante un momento tras recuperar el foco, lo que llegue presionado se ignora.
  let swallowUntil = 0;
  window.addEventListener("focus", () => { swallowUntil = performance.now() + 250; });
  const seen = new Map(); // mando → lo último anotado (solo se anotan los cambios)
  let sleeping = false;
  let exposed = false; // el navegador ya enseña un mando que sirve
  let forwarded = false; // el servidor pudo haber mandado ya el botón que llega apretado (no se cuenta dos veces)
  // El bucle del mando nunca se muere (A3, 10 nov): si algo dentro de una lectura lanza, se anota y la siguiente lectura
  // se programa igual (antes una excepción en onAction dejaba el mando sin responder hasta recargar la página).
  const loop = (now) => {
    let wait = 16;
    try {
      wait = read(now);
    } catch (err) {
      onError(err, { from: "pad" });
    } finally {
      if (wait !== null && !sleeping) next(wait); // dormido: lo vuelve a programar wake()
    }
  };
  /** Una lectura del mando. Devuelve en cuántos ms leer otra vez, o null si el mando se soltó (lo despierta wake()). */
  const read = (now) => {
    const pads = readPads();
    const usable = pads.some((pad) => pad && usablePad(pad));
    if (usable !== exposed) {
      exposed = usable;
      if (usable && forwarded) swallowUntil = now + 250;
      if (usable) forwarded = false;
      onReading(usable);
    }
    if (onTrace) {
      pads.forEach((pad, i) => {
        if (!pad) { if (seen.has(i)) { seen.delete(i); trace({ src: "pad", i, gone: true }); } return; }
        const pressed = pad.buttons.map((b, n) => (b.pressed ? n : -1)).filter((n) => n >= 0);
        const axes = pad.axes.map((a) => Math.round(a * 10) / 10);
        const sig = `${pad.id}|${pad.mapping}|${pressed}|${axes}`;
        if (seen.get(i) !== sig) { seen.set(i, sig); trace({ src: "pad", i, id: pad.id, mapping: pad.mapping, pressed, axes }); }
      });
    }
    const active = padActions(pads, sticks);
    if (now < swallowUntil) repeater.swallow([...active].filter((a) => !repeater.held.has(a)));
    const fire = repeater.update(active, now);
    if (active.size) lastPad = now;
    if (fire.length) { onModality("gamepad"); hidePointer(); }
    fire.forEach((action) => {
      trace({ src: "action", from: "pad", action, repeat: repeater.isRepeat(action) });
      // Una acción que falla no se lleva las demás ni el mando: se anota y se sigue (A3).
      try { onAction(action, { repeat: repeater.isRepeat(action) }); } catch (err) { onError(err, { from: "pad", action }); }
    });
    // El mando se lee con temporizadores, nunca pidiendo cuadros: requestAnimationFrame obliga a Edge a armar uno aunque no
    // haya nada que dibujar (la página se quedaba arriba del 2 % los 12 s después de cada tecla). 60 lecturas por segundo
    // mientras lo usas, 30 si lleva 2 s sin botones (el primero tarda a lo mucho 33 ms) y 15 con Orbital quieta.
    if (resting() && !active.size) {
      // Y si se puede, ni eso: se suelta el mando del navegador (pads.js) y el primer botón llega del servidor.
      if (canSleep(pads)) {
        sleeping = true;
        forwarded = true;
        exposed = false;
        releasePads();
        onReading(false);
        return null;
      }
      return 66;
    }
    return active.size || now - lastPad < 2000 ? 16 : 33;
  };
  const next = (ms) => setTimeout(() => loop(performance.now()), ms);
  acquirePads();
  next(16);
  /** Cualquier botón, tecla, toque o aviso: si el mando estaba suelto, se vuelve a tomar. `fresh`: lo despertó un mando que
   * el servidor no lee (pad-wake): nada llegó por el servidor, así que el primer botón que se vea sí cuenta. */
  function wake({ fresh = false } = {}) {
    if (!sleeping) return;
    sleeping = false;
    acquirePads();
    if (fresh) {
      forwarded = false;
      next(16);
      return;
    }
    swallowUntil = performance.now() + 250; // lo que ya venía apretado (el botón que despertó) no se repite
    next(16);
  }
  return { wake };
}

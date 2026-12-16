/**
 * Lo que ya aprendiste se retira (BR-C, AR-1, AR-2 · Fernando, 15 dic 2026: «que aparezcan cuando le piques… y que se vuelvan
 * a desaparecer… no solamente se los enseñas una vez, se los tienes que recordar»). Lógica pura, con pruebas en tests/web.
 *
 * Cada atajo que se puede aprender tiene su id. Se aprende usándolo `need` veces con el mando o el teclado, la última hace
 * menos de LEARN_DAYS días; si pasa una semana sin usarlo, se olvida y la cuenta vuelve a empezar. Aprendido, su glifo se
 * retira: en la barra queda su hueco (asoma al usarlo) y en el pie va con `offscreen` (el control del iPhone lo sigue rotulando).
 * Todo va en un solo ajuste (`learn_keys`: { id: { count, last } }, `last` en segundos), validado en orbital/api/ui.py.
 *
 * AR-3: nunca se retiran ☰ Menú, la A del botón principal, lo propio de cada pantalla (Y Opciones, X Ver todos, LT RT…), los
 * avisos ni el reproductor. Solo lo que es igual en todas las pantallas y está en esta lista.
 */
export const LEARN_SETTING = "learn_keys";
export const LEARN_DAYS = 7;
const DAY = 86_400;
/** El tope de la cuenta (el servidor no guarda más). */
export const LEARN_MAX = 1000;

/** Lo que se aprende: cuántas veces hacen falta y qué pistas del pie retira (su glifo y las palabras con que sale). */
export const LEARNABLE = {
  section: { need: 10, glyph: "section", labels: ["Sección"] }, // BR-C: LB/RB (Q/E) a los lados de las secciones
  back: { need: 10, glyph: "back", labels: ["Atrás"] }, // AR-1: B «Atrás»
  rows: { need: 10, glyph: "rows", labels: ["Cambiar de fila", "Recorrer"] }, // AR-1: ↕
  search: { need: 5, glyph: "search", labels: ["Buscar"] }, // AR-2: ⧉ junto a la lupa
};

const fresh = (entry, now) => !!entry && Number.isFinite(entry.last) && now - entry.last < LEARN_DAYS * DAY;

/** ¿Ya lo aprendiste? `entry` es { count, last } (o nada) y `now`, en segundos. */
export function learned(entry, now, need = 10) {
  return fresh(entry, now) && entry.count >= need;
}

/** Lo usaste ahora: una más, o la primera otra vez si pasó una semana sin usarlo. */
export function used(entry, now) {
  const count = fresh(entry, now) ? Math.min(LEARN_MAX, (entry.count | 0) + 1) : 1;
  return { count, last: Math.floor(now) };
}

/** Los ids aprendidos de todo el ajuste. */
export function learnedIds(all, now) {
  return new Set(Object.entries(LEARNABLE).filter(([id, { need }]) => learned(all?.[id], now, need)).map(([id]) => id));
}

/** «Volver a ver los avisos» (Ajustes › Aprende) también vuelve a enseñar los atajos. */
export const LEARN_RESET = { [LEARN_SETTING]: {} };

/**
 * El pie con lo aprendido retirado: la pista de un atajo aprendido (su glifo y sus palabras, nada más) va con `offscreen`.
 * Lo demás queda igual (AR-3).
 */
export function retireHints(list, glyphs, ids) {
  if (!ids?.size || !glyphs) return list;
  const retired = (hint) => [...ids].some((id) => {
    const rule = LEARNABLE[id];
    return rule && glyphs[rule.glyph] && hint.glyph === glyphs[rule.glyph] && rule.labels.includes(hint.label);
  });
  return list.map((hint) => (hint && !hint.offscreen && !hint.end && retired(hint) ? { ...hint, offscreen: true } : hint));
}

/**
 * Quien lleva la cuenta: en memoria al momento y al servidor una sola vez por ráfaga (`wait()` ms después del último uso;
 * sin usos, ningún reloj corre). `onChange(ids)` avisa cuando cambia lo aprendido.
 */
export function createLearner({ read, write, save, wait = () => 3000, clock = () => Date.now() / 1000, onChange = () => {},
  timers = globalThis } = {}) {
  let timer = 0;
  const all = () => read() || {};
  const ids = () => learnedIds(all(), clock());
  const same = (a, b) => a.size === b.size && [...a].every((id) => b.has(id));
  function put(id, entry) {
    const before = ids();
    write({ ...all(), [id]: entry });
    timers.clearTimeout(timer);
    timer = timers.setTimeout(flush, wait());
    const after = ids();
    if (!same(before, after)) onChange(after);
  }
  function flush() {
    timers.clearTimeout(timer);
    timer = 0;
    save({ [LEARN_SETTING]: all() });
  }
  return {
    /** Lo usaste con el mando o el teclado. */
    use(id) { if (LEARNABLE[id]) put(id, used(all()[id], clock())); },
    /** Un rodeo (AR-2: llegar a la lupa con las flechas y A): se olvida, la tecla vuelve a verse hasta aprenderla otra vez. */
    forget(id) { if (LEARNABLE[id] && all()[id]?.count) put(id, { count: 0, last: 0 }); },
    learned: (id) => ids().has(id),
    ids,
    flush,
    get pending() { return !!timer; },
  };
}

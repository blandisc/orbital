/**
 * F0 del motor fresco (Fernando, 6 dic 2026): qué se te mostró de verdad en cada entrada (el mosaico de Para ti, la banda
 * «Para esta noche», la saga, el momento, «Porque viste» y la puerta de «Decide por mí»). Se junta aquí y se manda de vez en
 * cuando en una sola petición (`FLUSH_MS`, o al esconderse la página), nunca en cada tecla. El servidor lo guarda en su propio
 * archivo (impresiones.json) y el motor no te repite lo que ya viste en pantalla.
 *
 * shown(entrada, ids) · opens(entrada, ids) (con lo que abrió; cuenta la primera del día) · opened(id) · flush()
 *
 * Una sola llave por título (`titleId`, como `motor.title_id` de la TV y la copia Swift): su IMDb («tt…», también de
 * «video:tt…»); sin IMDb, la clave tal cual («game:12»).
 */
import { api } from "./api.js";

export const FLUSH_MS = 60_000;
export const ENTRIES = ["mosaic", "band", "saga", "moment", "because", "decide", "lists"];

const pending = { shown: new Map(), opens: new Map(), opened: new Set() };
const openedToday = new Set(); // entrada: ya mandó con lo que abrió en esta página
let timer = 0;

export function titleId(id) {
  const s = String(id ?? "");
  const tail = s.slice(s.lastIndexOf(":") + 1);
  if (/^tt\d{1,12}$/.test(tail)) return tail;
  return /^[a-z]{1,12}:[A-Za-z0-9_.:-]{1,80}$/.test(s) ? s : null; // el respaldo: una clave que parezca clave
}

function schedule() {
  if (!timer) timer = setTimeout(flush, FLUSH_MS); // solo hay temporizador mientras hay algo que mandar
}

/** Lo que estuvo en pantalla en una entrada. */
export function shown(entry, ids) {
  if (!ENTRIES.includes(entry)) return;
  newDay();
  const set = pending.shown.get(entry) ?? new Set();
  for (const id of ids || []) { const key = titleId(id); if (key) set.add(key); }
  if (!set.size) return;
  pending.shown.set(entry, set);
  if (!openedToday.has(entry)) { openedToday.add(entry); pending.opens.set(entry, [...set].slice(0, 30)); }
  schedule();
}

/** Lo que abriste de una entrada (A, el clic o el dedo). */
export function opened(id) {
  const key = titleId(id);
  if (!key) return;
  pending.opened.add(key);
  schedule();
}

/** Lo juntado, en una sola petición. Un tropiezo no se nota (se pierde ese rato: no es indispensable). */
export function flush() {
  clearTimeout(timer);
  timer = 0;
  if (!pending.shown.size && !pending.opened.size) return null;
  const body = {
    shown: Object.fromEntries([...pending.shown].map(([k, v]) => [k, [...v]])),
    opens: Object.fromEntries(pending.opens),
    opened: [...pending.opened],
  };
  pending.shown.clear(); pending.opens.clear(); pending.opened.clear();
  return api.impressions?.(body)?.catch?.(() => {}) ?? null;
}

/** Al día siguiente, cada entrada vuelve a contar con lo que abre (la página de la tele vive días). */
let day = new Date().toDateString();
function newDay() {
  const now = new Date().toDateString();
  if (now !== day) { day = now; openedToday.clear(); }
}

if (typeof document !== "undefined") {
  document.addEventListener("visibilitychange", () => { if (document.hidden) flush(); });
  window.addEventListener("pagehide", () => flush());
}
export const _test = { pending, openedToday, reset: () => { pending.shown.clear(); pending.opens.clear(); pending.opened.clear(); openedToday.clear(); clearTimeout(timer); timer = 0; }, newDay };

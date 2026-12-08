/**
 * MO-A (Fernando, 3 dic 2026: «nostalgia de tu niñez, aquí te pongo las películas viejitas de Disney y con un marco
 * personalizado»): los «momentos» del Inicio. Desde el 7 dic 2026 los arma el motor de la TV (orbital/foryou/moments.py:
 * estudio × década, tus directores, tus colecciones, lo que más ves, «Hace N años…») y llega uno por turno en `motor.moment`
 * de GET /api/foryou (`motorMoment`). Esta lista es solo el respaldo de siempre (sin red, sin TMDB o mientras llega): la
 * misma que `Moment.all` del iPhone (HomeMoment.swift), que tests/fixtures/momentos/momentos.json y que `moments.FALLBACK`
 * de la TV (tests/web/moments.test.mjs y tests/test_moments.py cuidan que digan lo mismo).
 */
export const MOMENTS = [
  { id: "disney-childhood", eyebrow: "Tu infancia", heading: "Los clásicos de Disney", titles: [
    ["tt0097757", "La sirenita", 1989], ["tt0101414", "La bella y la bestia", 1991], ["tt0103639", "Aladdín", 1992],
    ["tt0110357", "El rey león", 1994], ["tt0114709", "Toy Story", 1995], ["tt0114148", "Pocahontas", 1995],
    ["tt0116583", "El jorobado de Notre Dame", 1996], ["tt0119282", "Hércules", 1997], ["tt0120762", "Mulán", 1998],
    ["tt0120855", "Tarzán", 1999],
  ] },
];

/** La semana del año (ISO 8601): el momento de hoy cambia cada lunes. */
export function weekOfYear(date = new Date()) {
  const d = new Date(Date.UTC(date.getFullYear(), date.getMonth(), date.getDate()));
  const day = d.getUTCDay() || 7;
  d.setUTCDate(d.getUTCDate() + 4 - day);
  const start = new Date(Date.UTC(d.getUTCFullYear(), 0, 1));
  return Math.ceil(((d - start) / 86400000 + 1) / 7);
}

/** El de hoy: cambia cada semana entre los que hay (`Moment.current` del iPhone). null si no hay ninguno. */
export function currentMoment(week = weekOfYear(), moments = MOMENTS) {
  return moments.length ? moments[week % moments.length] : null;
}

/** «1989–1999» (un solo año si todas son del mismo). El del motor ya lo trae (`span`, de los títulos que van en su fila). */
export function momentSpan(moment) {
  if (moment.span) return moment.span;
  const years = moment.titles.map((t) => t[2]);
  const a = Math.min(...years);
  const b = Math.max(...years);
  return a === b ? String(a) : `${a}–${b}`;
}

/** El momento del turno que manda la TV (`motor.moment`: {id, eyebrow, title, span, items}) en la forma de esta lista
 * (`heading`), con sus títulos ya armados (`items`). null si no trae uno que se pueda pintar. */
export function motorMoment(moment) {
  if (!moment?.id || !moment.title || !Array.isArray(moment.items) || !moment.items.length) return null;
  return { id: String(moment.id), eyebrow: String(moment.eyebrow || ""), heading: String(moment.title), span: String(moment.span || ""),
    items: moment.items, fallback: !!moment.fallback };
}

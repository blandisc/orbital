/**
 * MO-A (Fernando, 3 dic 2026: «nostalgia de tu niñez, aquí te pongo las películas viejitas de Disney y con un marco
 * personalizado»): los «momentos» del Inicio. Uno a la vez. ME-A (7 dic 2026): ya no hay uno fijo; el servidor arma los que se
 * pueden con lo tuyo y elige el del turno con el motor (`entries.moment`, `rotation.pick_moment`, la misma cuenta que el
 * iPhone); Disney es un candidato más y sus películas viven aquí (`resolveMoment`). Mientras llega, Disney. La misma lista que
 * `Moment.all` del iPhone (HomeMoment.swift) y que tests/fixtures/momentos/momentos.json (tests/web/moments.test.mjs cuida
 * que digan lo mismo). Para sumar otro momento basta agregarlo aquí, en el JSON y en el iPhone.
 */
export const MOMENTS = [
  { id: "disney-childhood", eyebrow: "Tu infancia", heading: "Los clásicos de Disney", titles: [
    ["tt0097757", "La sirenita", 1989], ["tt0101414", "La bella y la bestia", 1991], ["tt0103639", "Aladdín", 1992],
    ["tt0110357", "El rey león", 1994], ["tt0114709", "Toy Story", 1995], ["tt0114148", "Pocahontas", 1995],
    ["tt0116583", "El jorobado de Notre Dame", 1996], ["tt0119282", "Hércules", 1997], ["tt0120762", "Mulán", 1998],
    ["tt0120855", "Tarzán", 1999],
  ] },
];

/** Lo que manda el servidor (`/api/foryou/moment`) como momento para pintar: uno de aquí si solo trae su id (Disney). */
export function resolveMoment(sent, moments = MOMENTS) {
  if (!sent?.id) return null;
  if (Array.isArray(sent.titles) && sent.titles.length) return sent;
  return moments.find((m) => m.id === sent.id) ?? null;
}

/** La llave de un momento en la memoria del motor (no repetir uno en dos semanas). */
export const momentKey = (moment) => (moment?.id ? `momento:${moment.id}` : null);

/** «1989–1999» (un solo año si todas son del mismo). */
export function momentSpan(moment) {
  const years = moment.titles.map((t) => t[2]);
  const a = Math.min(...years);
  const b = Math.max(...years);
  return a === b ? String(a) : `${a}–${b}`;
}

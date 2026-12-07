/**
 * Los avisos de la primera vez (F3, Fernando, 3 nov 2026; como `LearnModel.CoachID` y `LearnCoach` del iPhone): la primera
 * vez que entras a algo propio de Orbital, un aviso dice qué hace. Cada uno sale una sola vez, uno por arranque, nunca si
 * ya usaste la función, y «Saltar avisos» (☰ o tocándolo) los apaga todos. Ajustes › Aprende › «Volver a ver los avisos»
 * los regresa.
 *
 * Distinto a propósito: en la TV es el aviso de siempre (abajo, sin velo ni anillo), porque el foco del mando ya señala lo
 * que se usa; y no hay el de Descargas ni el de los gestos del reproductor (la TV no descarga ni se toca así).
 */
export const COACHES = {
  "title-play": { key: "coach_title_play", title: "«Ver» elige la mejor versión en tu idioma.",
    detail: "Si quieres otra, «Versión» está junto a «Ver»." },
  "advanced-search": { key: "coach_advanced_search", title: "Búsqueda avanzada",
    detail: "Junta filtros: comedias de los 90, en Netflix, con más de 7." },
  explore: { key: "coach_explore", title: "Explorar", detail: "Muévete por el mosaico: lo que enfocas se acerca y A abre su ficha." },
};

/** Todos los ajustes que dicen «ya lo viste» (y el de apagarlos): Ajustes › Aprende los pone en falso para volver a verlos. */
export const COACH_RESET = Object.fromEntries([...Object.values(COACHES).map((c) => [c.key, false]), ["coach_off", false]]);

let shownThisLaunch = false;

/** El aviso `id` si toca ahora (null si no): no apagados, no visto, no ya usado, y uno por arranque. */
export function coachFor(id, settings, { used = false } = {}) {
  const coach = COACHES[id];
  if (!coach || !settings || settings.coach_off || settings[coach.key] || used || shownThisLaunch) return null;
  return { id, ...coach };
}

/** Salió: no se repite y no sale otro hasta que Orbital vuelva a arrancar. */
export function coached() { shownThisLaunch = true; }

/** Para las pruebas: como si Orbital acabara de arrancar. */
export function resetLaunch() { shownThisLaunch = false; }

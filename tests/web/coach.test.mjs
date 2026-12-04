import assert from "node:assert/strict";
import test from "node:test";

import { COACHES, COACH_RESET, coached, coachFor, resetLaunch } from "../../orbital/web/js/core/coach.js";

test("F3: los avisos de la primera vez, como el iPhone: una vez cada uno, uno por arranque, nunca si ya la usaste ni apagados", () => {
  resetLaunch();
  assert.equal(coachFor("title-play", {}).title, "«Ver» elige la mejor versión en tu idioma.");
  assert.equal(COACHES["advanced-search"].detail, "Junta filtros: comedias de los 90, en Netflix, con más de 7.");
  assert.equal(coachFor("title-play", { coach_title_play: true }), null); // ya lo viste
  assert.equal(coachFor("title-play", { coach_off: true }), null); // «Saltar avisos»
  assert.equal(coachFor("title-play", {}, { used: true }), null); // ya usaste la función
  coached();
  assert.equal(coachFor("explore", {}), null); // uno por arranque
  resetLaunch();
  assert.ok(coachFor("explore", {}));
  assert.equal(coachFor("downloads", {}), null); // la TV no descarga: distinto a propósito
  assert.deepEqual(Object.keys(COACH_RESET).sort(), ["coach_advanced_search", "coach_explore", "coach_off", "coach_title_play"]);
});

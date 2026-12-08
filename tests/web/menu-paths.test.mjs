import assert from "node:assert/strict";
import test from "node:test";
import { DECIDE_MODES } from "../../orbital/web/js/components/decide.js";
import { mainMenu } from "../../orbital/web/js/core/menus.js";

// D5-A (revisión del 10 nov): ☰ queda para el sistema. Que lo que salió de ahí tenga camino a la vista con mando y mouse
// (Guardado, Colecciones y Filtro avanzado desde los íconos de Películas y series; «Decide por mí» y «Desliza y guarda» desde
// Explorar) se comprueba en un navegador (tests/smoke/test_behavior.py · test_entries_that_left_the_menu_have_a_path_with_the_pad,
// R3-3); antes aquí se buscaban expresiones en main.js, foryou.js y decide.js.

test("D5-A: ☰ no lleva lo de ver; sí lo del sistema", () => {
  const labels = mainMenu({ running: null, hiddenCount: 0, alexa: true }).options.map((o) => o.label);
  for (const gone of ["¿Qué vemos hoy?", "Guardado", "Colecciones", "Filtro avanzado", "Búsqueda avanzada"]) assert.ok(!labels.includes(gone), gone);
  for (const kept of ["Panel rápido", "Jugadores", "Lo que puedes decir", "Ajustes"]) assert.ok(labels.includes(kept), kept);
});

// Regla de las cuatro superficies (§ 5, CLAUDE.md): un atajo del mando siempre tiene camino visible en ☰ y ☰ dice su tecla, con
// el mando y con el teclado (QA 7 dic 2026: R3/D «Decide por mí» y ⧉/S Buscar no salían en el menú).
test("☰ dice los atajos del mando que valen desde cualquier sección", async () => {
  const { GLYPHS, KEYMAP, PADMAP } = await import("../../orbital/web/js/core/input.js");
  const everywhere = { search: "Buscar", decide: "Decide por mí" };
  for (const [kind, g] of [["mando", GLYPHS.gamepad], ["teclado", GLYPHS.keyboard]]) {
    const menu = mainMenu({ running: { title: "Zelda" }, hiddenCount: 0, glyphs: g });
    for (const [action, label] of Object.entries(everywhere)) {
      const option = menu.options.find((o) => o.label === label);
      assert.ok(option, `${kind}: falta «${label}»`);
      assert.deepEqual(option.command, { type: action });
      assert.equal(option.hint, `También con ${g[action]}`, `${kind}: «${label}» no dice su tecla`);
      assert.equal(option.keyHint, true); // con el dedo la tecla no sale
    }
    assert.equal(menu.options.find((o) => o.label === "Volver a Zelda").hint, `También con ${g.home}`);
  }
  // Lo que el mando y el teclado mandan en verdad: si cambia la tecla, el menú la sigue diciendo bien.
  assert.equal(PADMAP[11], "decide");
  assert.equal(PADMAP[8], "search");
  assert.equal(KEYMAP[GLYPHS.keyboard.decide.toLowerCase()], "decide");
  assert.equal(KEYMAP[GLYPHS.keyboard.search.toLowerCase()], "search");
});

test("D5-A: «Decide por mí» tiene dos pestañas, «Elige entre tres» y «Desliza y guarda»", () => {
  assert.deepEqual(DECIDE_MODES, ["Elige entre tres", "Desliza y guarda"]);
});

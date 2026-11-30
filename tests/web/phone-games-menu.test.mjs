import assert from "node:assert/strict";
import test from "node:test";

import { phoneGamesMenu } from "../../orbital/web/js/core/menus-settings.js";

test("Juegos en tu iPhone: listos arriba con su peso, lo que falta preparar abajo con el cómo", () => {
  const menu = phoneGamesMenu({ games: [
    { title: "Pokemon - Esmeralda", state: "listo", size: 16777216, prepared: false },
    { title: "God of War III", state: "preparar", how: "Se prepara con Olympus" },
  ] });
  const labels = menu.options.map((o) => o.label);
  assert.deepEqual(labels, ["Listos para bajar", "Pokemon - Esmeralda", "Falta preparar", "God of War III", "Revisar ahora"]);
  assert.equal(menu.options[3].hint, "Se prepara con Olympus");
  assert.match(menu.options[1].value, /MB/);
});

test("Vacío: dice qué va aquí y deja revisar", () => {
  const menu = phoneGamesMenu({ games: [] });
  assert.equal(menu.options.length, 1);
  assert.deepEqual(menu.options[0].command, { type: "phone-games", force: true });
  assert.ok(menu.options[0].hint);
});

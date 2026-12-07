import assert from "node:assert/strict";
import test from "node:test";

import { phoneGameUncarryMenu, phoneGamesMenu } from "../../orbital/web/js/core/menus-settings.js";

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

test("Fase 3: cada problema con su nombre y qué hacer; lo que se prepara se puede volver a revisar", () => {
  const menu = phoneGamesMenu({ games: [
    { title: "Kirby", state: "huella", size: 10 },
    { title: "God of War III", state: "demasiados", how: "Tiene más de 20 000 archivos" },
    { title: "Mario Party Superstars", state: "mac", how: "Va dentro de su app: se instala desde la Mac" },
  ] });
  const labels = menu.options.map((o) => o.label);
  assert.deepEqual(labels, ["Preparando", "Kirby", "Falta preparar", "God of War III", "Se instalan desde la Mac",
    "Mario Party Superstars", "Revisar ahora"]);
  assert.equal(menu.options[1].value, "Preparando");
  assert.deepEqual(menu.options[1].command, { type: "phone-games", force: true });
  assert.equal(menu.options[3].value, "Demasiados archivos");
  assert.equal(menu.options[3].icon, "warning");
  assert.equal(menu.options[5].value, "Desde la Mac");
});

test("Fase 8: «Llevar conmigo» dice cómo va en OneDrive, pide permiso si falta y deja apagar la revisión semanal", () => {
  const games = [
    { id: "a", title: "Kirby", state: "listo", size: 10 },
    { id: "b", title: "Pokemon - Esmeralda", state: "listo", size: 16777216, cloud: { carry: true, state: "subiendo", done: 4, total: 10 } },
    { id: "c", title: "Pikmin", state: "listo", size: 5, cloud: { carry: true, state: "problema", how: "Tu OneDrive está lleno" } },
  ];
  const noPermission = phoneGamesMenu({ games, cloud: { linked: true, write: false, weekly: true } });
  const kirby = noPermission.options.find((o) => o.label === "Kirby");
  assert.deepEqual(kirby.command, { type: "onedrive-link", write: true }, "sin permiso, llevarlo primero lo pide");
  assert.ok(noPermission.options.some((o) => o.label === "Guardar copias en tu OneDrive" && o.value === "Dar permiso"));

  const menu = phoneGamesMenu({ games, cloud: { linked: true, write: true, weekly: true } });
  const row = (label) => menu.options.find((o) => o.label === label);
  assert.deepEqual(row("Kirby").command, { type: "phone-game-carry", id: "a", carry: true });
  assert.equal(row("Pokemon - Esmeralda").value, "Subiendo 40 %");
  assert.equal(row("Pokemon - Esmeralda").icon, "cloud");
  assert.deepEqual(row("Pokemon - Esmeralda").command,
    { type: "phone-game-uncarry-ask", id: "b", title: "Pokemon - Esmeralda", problem: false, how: undefined });
  assert.equal(row("Pikmin").value, "No se pudo subir", "las mismas palabras que el iPhone");
  assert.equal(row("Pikmin").hint, "Tu OneDrive está lleno", "el problema dice qué hacer");
  assert.ok(!menu.options.some((o) => o.label === "Guardar copias en tu OneDrive"), "con permiso ya no se pide");
  assert.deepEqual(row("Revisar cada semana").command, { type: "phone-games-weekly", on: false });
});

test("Fase 8: dejar de llevar un juego pregunta antes y lo que se queda va primero", () => {
  const menu = phoneGameUncarryMenu({ id: "b", title: "Pokemon - Esmeralda" });
  assert.deepEqual(menu.options.map((o) => o.label), ["Dejarla", "No guardar en OneDrive"]);
  assert.deepEqual(menu.options[1].command, { type: "phone-game-carry", id: "b", carry: false });
  assert.ok(menu.options[1].danger);
  const broken = phoneGameUncarryMenu({ id: "c", title: "Pikmin", problem: true, how: "Tu OneDrive está lleno" });
  assert.equal(broken.options[0].label, "Reintentar", "un problema trae su arreglo primero");
  assert.deepEqual(broken.options[0].command, { type: "phone-game-carry", id: "c", carry: true });
  assert.equal(broken.subtitle, "Tu OneDrive está lleno");
});

test("Fase 7: un juego de Switch dice que lleva su actualización y sus extras", () => {
  const menu = phoneGamesMenu({ games: [
    { id: "mk8", title: "Mario Kart 8 Deluxe", state: "listo", size: 1e9, update: "MK8 [v262144].nsp", dlc: 2 },
    { id: "lm3", title: "Luigi's Mansion 3", state: "listo", size: 1e9, update: "", dlc: 1 },
  ] });
  const hint = (title) => menu.options.find((o) => o.label === title).hint;
  assert.equal(hint("Mario Kart 8 Deluxe"), "Se baja tal cual · Con su actualización · 2 extras");
  assert.equal(hint("Luigi's Mansion 3"), "Se baja tal cual · 1 extra");
});

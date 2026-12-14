// Switch sin emulador en la TV (14 dic 2026): un juego de Switch no se baja tal cual; tu Mac lo convierte en su propia app y
// la instala en tu iPhone. La TV lo pide («Bajar al iPhone»), dice en qué va con las palabras del iPhone y lo cancela.
import assert from "node:assert/strict";
import test from "node:test";

import { gameMenu, phoneGamesMenu, switchPrepMenu, switchPrepOf, switchPrepWords } from "../../orbital/web/js/core/menus.js";

const lm3 = { id: "emu:switch:lm3", title: "Luigi's Mansion 3", category: "emulators", system: "switch", runners: [] };
const prep = (games = [], extra = {}) => ({ games, switch: [lm3.id], iphone: true, mac: true, ...extra });

test("las palabras de cada paso son las del iPhone, con «tu iPhone»", () => {
  const words = (state, progress = null, detail = null) => switchPrepWords({ state, progress, detail }).value;
  assert.equal(words("pedido"), "Esperando a tu Mac");
  assert.equal(words("bajando", 0.5), "Preparando en tu Mac · 16 %");
  assert.equal(words("convirtiendo", 0.5), "Preparando en tu Mac · 50 %");
  assert.equal(words("compilando", 1), "Preparando en tu Mac · 100 %");
  assert.equal(words("instalando", 0.4), "Instalando en tu iPhone · 40 %");
  assert.equal(words("lista"), "En tu iPhone");
  assert.equal(words("error"), "No se pudo preparar");
  assert.equal(words("no-convertible"), "No se puede convertir");
  assert.equal(switchPrepWords({ state: "error", detail: "No cupo en tu iPhone" }).hint, "No cupo en tu iPhone", "el porqué de la Mac");
  assert.match(switchPrepWords({ state: "pedido" }, { mac: false }).hint, /Aparatos y voz/, "sin Mac, dice dónde conectarla");
  assert.equal(switchPrepWords(null).value, undefined, "sin pedir, no hay estado que decir");
});

test("Opciones de un juego de Switch: «Bajar al iPhone»; mientras va, en qué va y «Cancelar el pedido»", () => {
  const labels = (menu) => menu.options.map((o) => o.label);
  const none = gameMenu(lm3, { switchPrep: prep() });
  const ask = none.options.find((o) => o.label === "Bajar al iPhone");
  assert.deepEqual(ask.command, { type: "switch-prep-ask", id: lm3.id, title: lm3.title });
  assert.match(ask.hint, /Mac lo convierte en su propia app y la instala en tu iPhone/);

  const going = gameMenu(lm3, { switchPrep: prep([{ id: lm3.id, state: "convirtiendo", progress: 0.4 }]) });
  const row = going.options.find((o) => o.label === "Bajar al iPhone");
  assert.equal(row.value, "Preparando en tu Mac · 46 %");
  const cancel = going.options.find((o) => o.label === "Cancelar el pedido");
  assert.ok(cancel.danger);
  assert.deepEqual(cancel.command, { type: "switch-prep-cancel", id: lm3.id, title: lm3.title });
  assert.ok(labels(going).indexOf("Cancelar el pedido") === labels(going).indexOf("Bajar al iPhone") + 1, "juntos");

  const failed = gameMenu(lm3, { switchPrep: prep([{ id: lm3.id, state: "error", detail: "No cupo" }]) });
  assert.ok(labels(failed).includes("Pedirlo otra vez"));
  assert.ok(!labels(failed).includes("Cancelar el pedido"));

  // Sin iPhone emparejado, o un juego que no es de Switch: nada.
  assert.ok(!labels(gameMenu(lm3, { switchPrep: prep([], { iphone: false }) })).includes("Bajar al iPhone"));
  assert.ok(!labels(gameMenu({ ...lm3, id: "emu:gba:1" }, { switchPrep: prep() })).includes("Bajar al iPhone"));
  assert.equal(switchPrepOf(lm3, null), null, "sin la lista (una TV de antes), nada");
});

test("su hoja (desde Juegos en tu iPhone): pide, o en qué va con cancelar y revisar", () => {
  const ask = switchPrepMenu({ id: lm3.id, title: lm3.title });
  assert.equal(ask.crumb, "Bajar al iPhone");
  assert.deepEqual(ask.options.map((o) => o.label), ["Bajar al iPhone"]);
  assert.match(ask.subtitle, /si está apagada, sigue solo al prenderla/);
  const going = switchPrepMenu({ id: lm3.id, title: lm3.title, entry: { id: lm3.id, state: "pedido" }, mac: false });
  assert.deepEqual(going.options.map((o) => o.label), ["Revisar ahora", "Cancelar el pedido"], "lo que quita, al final");
  assert.match(going.subtitle, /^Esperando a tu Mac\. Falta conectar tu Mac/);
});

test("Juegos en tu iPhone: los de Switch van aparte y ya no dicen «Se baja tal cual»", () => {
  const menu = phoneGamesMenu({ mac: true, games: [
    { id: "a", title: "Pokemon - Esmeralda", state: "listo", size: 16777216 },
    { id: lm3.id, title: lm3.title, state: "listo", size: 9e9, switch: true, update: true, prep: null },
    { id: "mk8", title: "Mario Kart 8 Deluxe", state: "listo", size: 9e9, switch: true, prep: { id: "mk8", state: "instalando", progress: 0.7 } },
  ] });
  const labels = menu.options.map((o) => o.label);
  assert.deepEqual(labels, ["Listos para bajar", "Pokemon - Esmeralda", "Los convierte tu Mac", lm3.title, "Mario Kart 8 Deluxe", "Revisar ahora"]);
  const row = (label) => menu.options.find((o) => o.label === label);
  assert.match(row("Pokemon - Esmeralda").hint, /^Se baja tal cual/, "lo que sí se baja tal cual lo sigue diciendo");
  assert.equal(row(lm3.title).hint, "Tu Mac lo convierte en su propia app y la instala en tu iPhone · Con su actualización");
  assert.ok(!menu.options.some((o) => /tal cual/.test(o.hint || "") && o.label !== "Pokemon - Esmeralda"));
  assert.deepEqual(row(lm3.title).command, { type: "switch-prep-menu", id: lm3.id, title: lm3.title });
  assert.equal(row("Mario Kart 8 Deluxe").value, "Instalando en tu iPhone · 70 %");
});

test("un juego que no se puede convertir solo lo dice: sin «Pedirlo otra vez» ni acción (como el iPhone)", () => {
  const labels = (menu) => menu.options.map((o) => o.label);
  const entry = { id: lm3.id, state: "no-convertible", detail: "Este juego usa algo que tu Mac aún no sabe convertir" };
  const menu = gameMenu(lm3, { switchPrep: prep([entry]) });
  assert.ok(!labels(menu).includes("Pedirlo otra vez"));
  const row = menu.options.find((o) => o.label === "No se puede convertir");
  assert.ok(row && row.info && !row.command, "un renglón que se lee, no se elige");
  const sheet = switchPrepMenu({ id: lm3.id, title: lm3.title, entry });
  assert.ok(!sheet.options.some((o) => o.command?.type === "switch-prep-ask"));
});

import assert from "node:assert/strict";
import test from "node:test";
import { keyToAction, padActions, Repeater, stickDirection } from "../../orbital/web/js/core/input.js";

const pad = (pressed = [], axes = [0, 0], mapping = "standard") => ({
  buttons: Array.from({ length: 17 }, (_, i) => ({ pressed: pressed.includes(i) })),
  axes,
  mapping,
});

test("teclas", () => {
  assert.equal(keyToAction("ArrowLeft"), "left");
  assert.equal(keyToAction("Enter"), "select");
  assert.equal(keyToAction("Y"), "options");
  assert.equal(keyToAction("q"), "prevsection"); // Q y E cambian de sección
  assert.equal(keyToAction("E"), "nextsection");
  assert.equal(keyToAction("z"), null);
});

test("botones y stick del mando", () => {
  assert.deepEqual([...padActions([pad([0, 3])])].sort(), ["options", "select"]);
  // En diagonal manda el eje dominante: nunca fila y columna a la vez.
  const memory = new Map();
  padActions([pad()], memory); // el stick se ve en reposo: ya cuenta
  assert.deepEqual([...padActions([pad([], [0.9, -0.8])], memory)], ["right"]);
  const calm = new Map([["armed:0:", true]]);
  assert.deepEqual([...padActions([pad([], [0.3, 0.2]), null], calm)], []); // dentro de la zona muerta
});

test("un mando que llega con el stick cargado no mueve el foco solo (como si estuviera pegado)", () => {
  const memory = new Map();
  // Al conectarse reporta el eje a la derecha sin que nadie lo toque: no cuenta…
  assert.deepEqual([...padActions([pad([], [1, 0])], memory)], []);
  assert.deepEqual([...padActions([pad([], [1, 0])], memory)], []);
  // …pero los botones sí, desde el primer instante.
  assert.deepEqual([...padActions([pad([0], [1, 0])], memory)], ["select"]);
  // En cuanto se ve en el centro, el stick funciona normal.
  assert.deepEqual([...padActions([pad([], [0, 0])], memory)], []);
  assert.deepEqual([...padActions([pad([], [.8, 0])], memory)], ["right"]);
});

test("stick con histéresis: se activa al 55 % y se suelta por debajo del 35 %", () => {
  assert.equal(stickDirection(.5, 0), null);
  assert.equal(stickDirection(.6, 0), "right");
  assert.equal(stickDirection(.4, 0, "right"), "right"); // tiembla en el borde: sigue igual
  assert.equal(stickDirection(.3, 0, "right"), null);
  assert.equal(stickDirection(.1, .7, "right"), "down"); // cambió claramente de eje
  const memory = new Map();
  padActions([pad()], memory);
  assert.deepEqual([...padActions([pad([], [.6, 0])], memory)], ["right"]);
  assert.deepEqual([...padActions([pad([], [.45, 0])], memory)], ["right"]);
});

test("mantener acelera y avisa que es repetición", () => {
  const r = new Repeater({ delay: 300, rate: 100, fastRate: 50, accelerateAfter: 2 });
  const on = new Set(["right"]);
  r.update(on, 0);
  assert.equal(r.isRepeat("right"), false);
  assert.deepEqual(r.update(on, 300), ["right"]);
  assert.equal(r.isRepeat("right"), true);
  assert.deepEqual(r.update(on, 400), ["right"]); // 2ª repetición: ahora cada 50 ms
  assert.deepEqual(r.update(on, 450), ["right"]);
});

test("autorrepetición solo para moverse", () => {
  const r = new Repeater({ delay: 300, rate: 100 });
  assert.deepEqual(r.update(new Set(["right", "select"]), 0), ["right", "select"]);
  assert.deepEqual(r.update(new Set(["right", "select"]), 200), []);
  assert.deepEqual(r.update(new Set(["right", "select"]), 300), ["right"]); // A no se repite
  assert.deepEqual(r.update(new Set(["right"]), 400), ["right"]);
  assert.deepEqual(r.update(new Set(), 450), []);
  assert.deepEqual(r.update(new Set(["select"]), 460), ["select"]); // nueva pulsación
});

test("swallow: lo que venía presionado no dispara hasta soltarlo", () => {
  const r = new Repeater({ delay: 100, rate: 50 });
  r.swallow(["menu", "up"]);
  assert.deepEqual(r.update(new Set(["menu", "up"]), 0), []);
  assert.deepEqual(r.update(new Set(["menu", "up"]), 1000), []); // ni con autorrepetición
  assert.deepEqual(r.update(new Set(), 1001), []);
  assert.deepEqual(r.update(new Set(["menu"]), 1002), ["menu"]); // la siguiente pulsación sí
});

test("los controles genéricos de la Legion Go (sin mapeo, ejes en -1) no mueven nada", () => {
  const legionHid = pad([], [-1, -1, -1, -1, -1, -1, 0, 0, 0, -1], "");
  assert.deepEqual([...padActions([legionHid, legionHid])], []);
  assert.deepEqual([...padActions([legionHid, pad([0])])], ["select"]); // el mando XInput sí
});

test("los glifos de la leyenda dicen qué acción hacen (tocarlos en el pie = la tecla)", async () => {
  const { glyphAction, GLYPHS } = await import("../../orbital/web/js/core/input.js");
  assert.equal(glyphAction("Esc"), "back");
  assert.equal(glyphAction("Q"), "prevsection");
  assert.equal(glyphAction("E"), "nextsection");
  assert.equal(glyphAction("B"), "back");
  assert.equal(glyphAction("↑↓"), null); // moverse no es un botón
  // M9 (ronda 3): pero en el pie la cruz de «↕» o «↑↓» se toca por mitades, como «◀ ▶».
  const { glyphActions } = await import("../../orbital/web/js/core/input.js");
  assert.deepEqual(glyphActions("↕"), ["up", "down"]);
  assert.deepEqual(glyphActions("↑↓"), ["up", "down"]);
  assert.deepEqual(glyphActions("◀ ▶"), ["left", "right"]);
  assert.deepEqual(glyphActions("LB RB"), ["prevsection", "nextsection"]);
  assert.deepEqual(glyphActions("Esc"), ["back"]);
  assert.deepEqual(glyphActions("Ctrl Inicio"), [null, null]);
  // Todo glifo de una acción de un botón (teclado y mando) tiene su acción.
  for (const set of [GLYPHS.keyboard, GLYPHS.gamepad]) {
    for (const key of ["select", "back", "alt", "options", "menu", "search", "page", "section"]) {
      for (const g of set[key].split(" ")) assert.ok(glyphAction(g), `${key}: ${g}`);
    }
  }
});

test("la cruceta se dibuja como cruz con sus flechas, nunca como triángulo suelto (14 dic 2026)", async () => {
  const { dpadDirections } = await import("../../orbital/web/js/components/glyph.js");
  const { GLYPHS } = await import("../../orbital/web/js/core/input.js");
  // Fernando: «▲ Mostrar y Guardado» parecía el triángulo de PlayStation. Cada glifo de la cruceta del mando es una cruz.
  for (const key of ["up", "down", "left", "right", "sides", "rows"]) assert.ok(dpadDirections(GLYPHS.gamepad[key]), key);
  assert.deepEqual(dpadDirections("▲"), ["up"]);
  assert.deepEqual(dpadDirections("◀ ▶"), ["left", "right"]); // un par: una sola cruz con sus dos flechas (KeyHint)
  assert.deepEqual(dpadDirections("↕"), ["up", "down"]);
  assert.deepEqual(dpadDirections("▲▼"), ["up", "down"]);
  for (const other of ["A", "LB RB", "↑", "← →", "", "▲ 2"]) assert.equal(dpadDirections(other), null, other);
  const fs = await import("node:fs");
  const ui = fs.readFileSync(new URL("../../orbital/web/js/components/ui.js", import.meta.url), "utf8");
  assert.match(ui, /dpadDirections\(glyph\) \? \[String\(glyph\)\]/); // KeyHint no parte «◀ ▶» en dos
});

test("borrar en Buscar: una pulsación borra una letra; mantener, palabra por palabra", async () => {
  const typing = { on: true };
  const r = new Repeater({ delay: 300, rate: 100, canRepeat: (a) => a === "alt" && typing.on });
  const held = new Set(["alt"]);
  assert.deepEqual(r.update(held, 0), ["alt"]);
  assert.equal(r.isRepeat("alt"), false); // la primera: una letra
  assert.deepEqual(r.update(held, 300), ["alt"]);
  assert.equal(r.isRepeat("alt"), true); // mantenido: Buscar borra una palabra
  typing.on = false;
  assert.deepEqual(r.update(held, 400), []); // fuera de Buscar, X (la ficha) no se repite
});

test("una acción que falla no mata el mando: el error se anota y el siguiente botón sigue llegando (A3)", async () => {
  // Un documento mínimo: el marco de pads.js y un mando cuyo botón A se aprieta, se suelta y se vuelve a apretar.
  let pressed = [];
  const gamepad = () => ({ id: "Xbox 360 Controller (XInput STANDARD GAMEPAD)", mapping: "standard",
    buttons: Array.from({ length: 17 }, (_, i) => ({ pressed: pressed.includes(i) })), axes: [0, 0, 0, 0] });
  const frame = { hidden: false, setAttribute() {}, remove() {},
    contentWindow: { addEventListener() {}, navigator: { getGamepads: () => [gamepad()] } } };
  const saved = { document: globalThis.document, window: globalThis.window };
  globalThis.document = { addEventListener() {}, hasFocus: () => true, hidden: false, createElement: () => frame,
    body: { dataset: {}, append() {} } };
  globalThis.window = { addEventListener() {} };
  const { createInput } = await import(`../../orbital/web/js/core/input.js?a3=${Date.now()}`);
  const actions = [];
  const errors = [];
  let still = false; // al final, Orbital «quieta»: el bucle suelta el mando y deja de programarse (la prueba termina)
  try {
    createInput({
      resting: () => still,
      canSleep: () => still,
      onModality() {},
      onAction: (action) => { actions.push(action); if (actions.length === 1) throw new Error("se rompió la vista"); },
      onError: (err, where) => errors.push({ message: err.message, ...where }),
    });
    const tick = (ms) => new Promise((done) => setTimeout(done, ms));
    await tick(40);
    pressed = [0]; // A: la primera vez la acción lanza
    await tick(80);
    pressed = [];
    await tick(80);
    pressed = [0]; // A otra vez: si el bucle hubiera muerto, no llegaría
    await tick(80);
    pressed = [];
    still = true;
    await tick(120);
  } finally {
    globalThis.document = saved.document;
    globalThis.window = saved.window;
  }
  assert.deepEqual(actions, ["select", "select"]);
  assert.deepEqual(errors, [{ message: "se rompió la vista", from: "pad", action: "select" }]);
});

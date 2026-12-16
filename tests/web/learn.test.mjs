import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";
import { barHint, barHints, BAR } from "../../orbital/web/js/core/bar.js";
import { footerHints, gamesHints, homeHints, tvHints } from "../../orbital/web/js/core/hints.js";
import { GLYPHS } from "../../orbital/web/js/core/input.js";
import {
  createLearner, LEARN_DAYS, LEARN_RESET, LEARN_SETTING, LEARNABLE, learned, learnedIds, retireHints, used,
} from "../../orbital/web/js/core/learn.js";

// BR-C, AR-1, AR-2, AR-3 (Fernando, 15 dic 2026): lo que ya aprendiste se retira y vuelve si lo dejas de usar.
const DAY = 86_400;
const NOW = 1_800_000_000;
const ALL = new Set(Object.keys(LEARNABLE));
const read = (p) => readFileSync(new URL(p, import.meta.url), "utf8");

test("se aprende con 10 usos (Buscar con 5) y la última hace menos de una semana", () => {
  assert.equal(LEARN_DAYS, 7);
  assert.equal(LEARNABLE.section.need, 10);
  assert.equal(LEARNABLE.back.need, 10);
  assert.equal(LEARNABLE.rows.need, 10);
  assert.equal(LEARNABLE.search.need, 5);
  assert.equal(learned(undefined, NOW), false);
  assert.equal(learned({ count: 9, last: NOW }, NOW), false);
  assert.equal(learned({ count: 10, last: NOW }, NOW), true);
  assert.equal(learned({ count: 10, last: NOW - 7 * DAY + 1 }, NOW), true);
  assert.equal(learned({ count: 10, last: NOW - 7 * DAY }, NOW), false, "una semana sin usarlos: se olvidan");
  assert.equal(learned({ count: 5, last: NOW }, NOW, LEARNABLE.search.need), true);
});

test("usarlo suma uno; tras una semana sin usarlo la cuenta vuelve a empezar", () => {
  let entry;
  for (let i = 0; i < 10; i++) entry = used(entry, NOW + i);
  assert.deepEqual(entry, { count: 10, last: NOW + 9 });
  assert.ok(learned(entry, NOW + 10));
  const later = used(entry, NOW + 8 * DAY);
  assert.deepEqual(later, { count: 1, last: NOW + 8 * DAY }, "se volvió a enseñar: hay que aprenderlo otra vez");
  assert.ok(!learned(later, NOW + 8 * DAY));
  assert.equal(used({ count: 1000, last: NOW }, NOW).count, 1000, "la cuenta tiene tope (el servidor no guarda más)");
  assert.equal(used({ count: 3, last: NOW }, NOW + 0.7).last, NOW, "en segundos enteros");
});

test("cada atajo se aprende por separado", () => {
  const all = { section: { count: 10, last: NOW }, back: { count: 3, last: NOW }, search: { count: 5, last: NOW - 8 * DAY } };
  assert.deepEqual([...learnedIds(all, NOW)], ["section"]);
  assert.deepEqual([...learnedIds({}, NOW)], []);
  assert.deepEqual([...learnedIds(null, NOW)], []);
});

test("quien lleva la cuenta guarda una sola vez por ráfaga y avisa cuando cambia lo aprendido", () => {
  let store = {};
  const saved = [];
  const changes = [];
  const pending = new Map();
  let id = 0;
  const timers = { setTimeout: (fn) => { pending.set(++id, fn); return id; }, clearTimeout: (t) => pending.delete(t) };
  let now = NOW;
  const learner = createLearner({ read: () => store, write: (all) => { store = all; }, save: (body) => saved.push(body),
    wait: () => 3000, clock: () => now, onChange: (ids) => changes.push([...ids]), timers });
  for (let i = 0; i < 9; i++) learner.use("section");
  assert.equal(saved.length, 0, "mientras usas los atajos no se guarda nada");
  assert.equal(pending.size, 1, "un solo reloj, el de la ráfaga");
  assert.ok(!learner.learned("section"));
  learner.use("section");
  assert.ok(learner.learned("section"));
  assert.deepEqual(changes, [["section"]]);
  [...pending.values()].forEach((fn) => fn());
  assert.deepEqual(saved, [{ [LEARN_SETTING]: { section: { count: 10, last: NOW } } }]);
  assert.equal(learner.pending, false, "guardado: ningún reloj queda corriendo");
  learner.use("menu"); // AR-3: no es de los que se aprenden
  assert.equal(store.menu, undefined);
  assert.equal(pending.size, 0);
  // AR-2: el rodeo (flechas hasta la lupa y A) olvida la tecla de Buscar.
  for (let i = 0; i < 5; i++) learner.use("search");
  assert.ok(learner.learned("search"));
  learner.forget("search");
  assert.ok(!learner.learned("search"));
  assert.deepEqual(store.search, { count: 0, last: 0 });
  now = NOW + 8 * DAY;
  assert.ok(!learner.learned("section"), "una semana después ya no está aprendido");
});

test("«Volver a ver los avisos» también borra lo aprendido", () => {
  assert.deepEqual(LEARN_RESET, { [LEARN_SETTING]: {} });
  const main = read("../../orbital/web/js/main.js");
  assert.match(main, /function resetCoach\(\) \{[\s\S]*?LEARN_RESET[\s\S]*?api\.setSettings\(\{ \.\.\.COACH_RESET, \.\.\.LEARN_RESET \}\)/);
});

const shown = (list) => list.filter((i) => !i.offscreen).map((i) => `${i.glyph} ${i.label}`);

test("AR-1: B «Atrás», ↕ y LB RB «Sección» se retiran del pie cuando se aprenden, cada uno por su lado", () => {
  for (const g of [GLYPHS.gamepad, GLYPHS.keyboard]) {
    const games = gamesHints(g, { kind: "game" });
    assert.ok(shown(games).includes(`${g.back} Atrás`));
    const noBack = retireHints(games, g, new Set(["section"]));
    assert.ok(shown(noBack).includes(`${g.back} Atrás`), "solo LB/RB aprendidos: B sigue");
    const retired = retireHints(games, g, new Set(["back"]));
    assert.ok(!shown(retired).includes(`${g.back} Atrás`));
    assert.ok(retired.some((i) => i.glyph === g.back && i.label === "Atrás" && i.offscreen), "sigue en la lista para el iPhone");
    const sheet = footerHints(g, { sheetOpen: true, inert: true });
    assert.deepEqual(shown(retireHints(sheet, g, new Set(["rows"]))), [`${g.back} Atrás`]);
    assert.deepEqual(shown(retireHints(sheet, g, ALL)), []);
    // LB RB «Sección» y ⧉ «Buscar» ya no se dibujan nunca en el pie (la barra los enseña); aprendidos, tampoco.
    for (const list of [footerHints(g), homeHints(g, { kind: "item", item: { title: "Hades" } }), games]) {
      for (const hint of list.filter((i) => ["Sección", "Buscar"].includes(i.label))) assert.ok(hint.offscreen, hint.label);
      assert.ok(retireHints(list, g, ALL).filter((i) => ["Sección", "Buscar"].includes(i.label)).every((i) => i.offscreen));
    }
  }
});

test("AR-3: Menú, la A principal, lo propio de cada pantalla y los avisos nunca se retiran", () => {
  const g = GLYPHS.gamepad;
  const never = (list, what) => {
    const before = list.filter((i) => !i.offscreen && !(i.glyph === g.back && i.label === "Atrás")
      && !(i.glyph === g.rows && ["Cambiar de fila", "Recorrer"].includes(i.label)));
    const after = retireHints(list, g, ALL);
    for (const hint of before) assert.ok(after.find((i) => i.glyph === hint.glyph && i.label === hint.label && !i.offscreen), `${what}: ${hint.label}`);
  };
  never(footerHints(g, { primary: "Ver", alt: "Episodios", remind: "Avisarme" }), "Películas y series");
  never(footerHints(g, { retry: true }), "Reintentar");
  never(footerHints(g, { longRow: true, primary: "Jugar" }), "Saltar 5");
  never(footerHints(g, { sheetOpen: true }), "una hoja");
  never(homeHints(g, { kind: "item", item: { title: "Hades" } }, { primary: "Jugar", alt: "Con Ryujinx" }), "Inicio");
  never(gamesHints(g, { kind: "game" }, { showAll: true }), "Juegos");
  never(gamesHints(g, { kind: "rail" }), "Juegos, riel");
  never(tvHints(g, { kind: "channel" }, { categories: 3, mine: true }), "TV en vivo");
  never([{ glyph: g.section, label: "Temporadas" }, { glyph: "Q E", label: "Temporada" }, { glyph: g.page, label: "Otra consola" },
    { glyph: g.alt, label: "Ver todos" }, { glyph: g.options, label: "Opciones" }, { glyph: g.select, label: "Jugar" },
    { glyph: g.back, label: "Al principio" }, { glyph: g.back, label: "No era eso" }, { glyph: g.menu, label: "Menú", end: true },
    { glyph: "", label: "Bajando · 42 %", status: true }], "sueltas");
  // Menú siempre al final y siempre a la vista.
  for (const list of [footerHints(g), gamesHints(g, { kind: "game" }), homeHints(g, { kind: "item", item: {} })]) {
    assert.ok(retireHints(list, g, ALL).some((i) => i.label === "Menú" && !i.offscreen));
  }
  // El reproductor (mpv, orbital/player_ui) no usa el pie de la interfaz.
  assert.doesNotMatch(read("../../orbital/web/js/core/learn.js"), /player/i);
});

test("la barra: LB/RB quedan en su hueco (opacidad) y Buscar pierde la tecla, solo con mando o teclado", () => {
  const css = read("../../orbital/web/styles/components/status-bar.css");
  const rule = css.match(/([^{}]*\.status-bar--learn-section[^{}]*)\{([^}]*)\}/);
  assert.ok(rule, "la regla de LB/RB aprendidos");
  assert.match(rule[1], /data-input="gamepad"/);
  assert.match(rule[1], /data-input="keyboard"/);
  assert.match(rule[1], /:not\(\[data-pointer\]\)/, "con el mouse moviéndose, como siempre");
  assert.match(rule[1], /:not\(\.status-bar--peek\)/, "asoman al usarlos");
  assert.match(rule[2], /^\s*opacity:\s*0;\s*$/, "solo opacidad: no salen del acomodo y las secciones no se recorren");
  assert.match(css, /\.status-bar__tabs > \.glyph \{ transition: opacity var\(--duration-[\w-]+\)/, "se desvanecen con una transición de tokens");
  const main = read("../../orbital/web/js/main.js");
  assert.match(main, /if \(pressed\) learner\.use\("section"\)/, "cuenta solo con LB/RB o Q/E");
  assert.match(main, /onLanded: \(\) => peekSections\(null, \{ boot: true \}\)/, "asoman al arrancar");
  assert.match(main, /onPadConnected\(\(gamepad\) => \{\s*tellPad\(true\);\s*peekSections\(\);/, "y al llegar un control");
  assert.match(main, /function barFocus\(on\) \{\s*if \(on && !wasOnBar\) peekSections\(\);/, "y al subir a la barra");
});

test("PL-A: lo abierto es una pieza de la barra y A vuelve a él", () => {
  const g = GLYPHS.gamepad;
  assert.ok(BAR.includes("running"));
  assert.deepEqual(barHint(g, "running", { open: "Hades" }), { glyph: g.select, label: "Volver a Hades" });
  assert.deepEqual(barHints(g, "running", { open: "Hades" })[0].label, "Volver a Hades");
  const home = homeHints(g, { kind: "running" }, { open: "The Legend of Zelda: Tears of the Kingdom", running: { title: "The Legend of Zelda: Tears of the Kingdom" } });
  assert.deepEqual(shown(home), ["A Volver a The Legend of Zelda", "▼ Volver", "☰ Menú"], "Home no repite «Volver a…»");
  assert.deepEqual(shown(tvHints(g, { kind: "running" }, { open: "Hades", tv: true })), shown(homeHints(g, { kind: "running" }, { open: "Hades" })));
  const main = read("../../orbital/web/js/main.js");
  assert.equal(main.match(/outside: \(\) => \[ui\.status\.searchButton, ui\.status\.runningButton, ui\.status\.alexaButton, ui\.status\.padsButton\]/g)?.length, 2,
    "el Inicio y TV en vivo lo alcanzan con ↑ y ← →");
  assert.match(main, /onResume: \(\) => runCommand\(\{ type: "resume" \}\)/, "un clic o un toque vuelven a lo abierto");
  assert.match(read("../../orbital/web/js/app/home-screen.js"), /target\.kind === "running"\) return action === "select" \? runCommand\(\{ type: "resume" \}\)/);
  assert.match(read("../../orbital/web/js/app/tv-screen.js"), /target\.kind === "running"\) return runCommand\(\{ type: "resume" \}\)/);
  const bar = read("../../orbital/web/js/components/status-bar.js");
  assert.match(bar, /h\("button", \{ class: "status-bar__playing", type: "button", hidden: true, "data-focus-id": "running"/);
  // Y el menú lo dice (regla de las cuatro superficies: el atajo tiene camino visible).
  assert.match(read("../../orbital/web/js/core/menus.js"), /label: `Volver a \$\{running\.title\}`[^\n]*command: \{ type: "resume" \}/);
});

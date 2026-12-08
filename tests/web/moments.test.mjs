import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";
import { MOMENTS, momentKey, momentSpan, resolveMoment } from "../../orbital/web/js/core/moments.js";
import { listKey, MORE_LISTS, visibleCollections } from "../../orbital/web/js/components/showcase.js";

// MO-A (Fernando, 3 dic 2026): los momentos del Inicio son los mismos en la TV, en el iPhone y en el JSON común.
const read = (path) => readFileSync(new URL(`../../${path}`, import.meta.url), "utf8");

test("MO-A: la lista de momentos de la TV es la del JSON común", () => {
  const shared = JSON.parse(read("tests/fixtures/momentos/momentos.json")).moments;
  assert.deepEqual(MOMENTS, shared);
});

test("MO-A: y la del iPhone (Moment.all): cada película con su IMDb, su nombre y su año, en orden", () => {
  const swift = read("ios/App/Sources/Screens/HomeMoment.swift");
  for (const m of MOMENTS) {
    assert.match(swift, new RegExp(`id: "${m.id}", eyebrow: "${m.eyebrow}", heading: "${m.heading}"`));
    const order = m.titles.map(([imdb, name, year]) => {
      const at = swift.indexOf(`("${imdb}", "${name}", ${year})`);
      assert.ok(at >= 0, `${name} no está igual en el iPhone`);
      return at;
    });
    assert.deepEqual(order, [...order].sort((a, b) => a - b));
  }
});

test("MO-A: la primera es «Tu infancia · Los clásicos de Disney, 1989–1999», de La sirenita a Tarzán", () => {
  const m = MOMENTS[0];
  assert.equal(`${m.eyebrow} · ${m.heading}, ${momentSpan(m)}`, "Tu infancia · Los clásicos de Disney, 1989–1999");
  assert.equal(m.titles[0][1], "La sirenita");
  assert.equal(m.titles.at(-1)[1], "Tarzán");
});

test("ME-A: el servidor elige el del turno; Disney llega solo con su id y sus películas son las de aquí", () => {
  assert.equal(resolveMoment({ id: "disney-childhood" }), MOMENTS[0]);
  const sight = { id: "sight-sound", eyebrow: "Te faltan 2", heading: "Las mejores de la historia", titles: [["tt1", "A", 1950]], progress: "98 de 100" };
  assert.equal(resolveMoment(sight), sight);
  assert.equal(resolveMoment(null), null);
  assert.equal(momentKey(sight), "momento:sight-sound");
});

test("ME-A: la tabla de momentos es la misma en la TV, el iPhone y la batería común del motor", () => {
  const cases = JSON.parse(read("tests/fixtures/motor/momento.json")).cases;
  const all = cases.find((c) => c.input.fn === "eligible_moments" && c.input.director).expected;
  assert.deepEqual(all, ["disney-childhood", "director", "sight-sound", "decade", "cahiers-sunday"]);
  const py = read("orbital/foryou/rotation.py");
  const swift = read("ios/OrbitalCore/Sources/OrbitalCore/Motor+Rotation.swift");
  for (const id of all) { assert.ok(py.includes(`"${id}"`), `${id} en la TV`); assert.ok(swift.includes(`"${id}"`), `${id} en el iPhone`); }
  assert.ok(cases.every((c) => c.expected !== undefined), "cada caso trae lo esperado (ORBITAL_UPDATE_MOTOR=1)");
});

test("LR-A y LN-A: Descubre rota las ocho de la tabla, cada una con su porqué y su fuente; al final, «Ver todas las listas»", () => {
  const table = JSON.parse(read("listas/explorar.json"));
  const wheel = table.lists.filter((l) => !l.from);
  const fixture = JSON.parse(read("tests/fixtures/motor/descubre.json")).cases[0].input.ids;
  assert.deepEqual(wheel.map((l) => l.id), fixture);
  assert.equal(table.rotate, 2);
  for (const l of wheel) assert.ok(l.eyebrow && l.title && l.source, l.id);
  const items = [{ id: "canon:sight-sound", family: "list", eyebrow: "Las que nunca fallan" }, { id: "canon:cahiers", family: "list", eyebrow: "x", more: true }];
  assert.deepEqual(visibleCollections(items, false), [items[0], MORE_LISTS]);
  assert.deepEqual(visibleCollections(items, true), items);
  assert.equal(listKey(items[0]), "lista:sight-sound");
});


test("MO-A dinámico: un momento nuevo nunca cambia bajo el dedo (si estás en su fila, espera)", () => {
  const screen = read("orbital/web/js/app/home-screen.js");
  assert.match(screen, /if \(onMomentRow\(\)\) \{ waiting = next; return; \}/);
  assert.match(screen, /if \(waiting && !onMomentRow\(\)\) \{ moment = waiting; waiting = null; \}/);
});

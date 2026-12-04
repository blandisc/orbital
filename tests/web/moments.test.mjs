import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";
import { currentMoment, MOMENTS, momentSpan, weekOfYear } from "../../orbital/web/js/core/moments.js";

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

test("MO-A: cambia cada semana entre los que hay", () => {
  const two = [{ id: "a" }, { id: "b" }];
  assert.equal(currentMoment(10, two).id, "a");
  assert.equal(currentMoment(11, two).id, "b");
  assert.equal(currentMoment(5, []), null);
  assert.equal(weekOfYear(new Date(2026, 11, 3)), 49);
  assert.equal(weekOfYear(new Date(2026, 0, 1)), 1);
});

// La ficha en la tele (14 dic 2026, la maqueta «Ficha» de «La B en la tele»): las partes en pestañas de texto y los títulos
// grandes en Sora (LT-B). No hay jsdom: se revisa el código (el recorrido con el mando lo prueba el humo, test_behavior.py).
import assert from "node:assert/strict";
import { readdirSync, readFileSync } from "node:fs";
import test from "node:test";
import { rowScroll, rowStep } from "../../orbital/web/js/components/search.js";
import { oneKind, withoutKind } from "../../orbital/web/js/core/format.js";

const read = (path) => readFileSync(new URL(`../../orbital/web/${path}`, import.meta.url), "utf8");

test("la ficha en la tele: las partes en pestañas (Episodios · Reparto · Más como esto · Detalles) y el mando no se pierde", () => {
  const js = read("js/components/title.js");
  // Los nombres cortos de las pestañas, en el orden de la ficha del iPhone.
  assert.match(js, /TAB_NAMES = \{ episodes: "Episodios", cast: "Reparto", saga: "La saga", more: "Más como esto", reviews: "Reseñas", details: "Detalles" \}/);
  // Solo en la tele: en la mano no hay pestañas (la ficha de siempre).
  assert.match(js, /const tabIds = \(\) => \(tvLayout\(\) \?/);
  // ↓ desde los botones llega a las pestañas.
  assert.match(js, /const below = tabbed\(\) \? "tabs" : series \? "episodes" : panelZone\(\);/);
  // En las pestañas: ◀ ▶ cambian de parte (sin dar la vuelta), ↓ o A entran a su contenido, ↑ a los botones.
  const tabs = js.slice(js.indexOf("function tabsKey"), js.indexOf("/** ↓ desde los botones (o los episodios)"));
  assert.match(tabs, /act === "left" \|\| act === "right"/);
  assert.match(tabs, /if \(!to\) return false;/);
  assert.match(tabs, /act === "down" \|\| act === "select"\) return enterTab\(\)/);
  assert.match(tabs, /act === "up"\) \{ zone = "actions"/);
  // Del contenido, ↑ o B regresan a las pestañas; de las pestañas, B cierra.
  assert.match(js, /if \(act === "up"\) \{ zone = tabbed\(\) \? "tabs" : "actions";/);
  assert.match(js, /act === "up" && tabbed\(\)\) \{ zone = "tabs";/);
  assert.match(js, /if \(zone === "tabs"\) return close\(\);\s+zone = "tabs";/);
  // Con el dedo o el mouse, una pestaña se toca (la elige; otra vez, entra).
  assert.match(js, /onClick: \(\) => pickTab\(id\)/);
  const css = read("styles/components/title.css");
  assert.match(css, /\.title__deck \{ display: contents; \}/); // en la mano, el bloque no cuenta para el acomodo
  assert.match(css, /\.title__sections \{ display: none; \}/);
  assert.match(css, /\[data-layout="tv"\] \.title--tabs \.title__sections \{ display: flex;/);
  // Lo de arriba no brinca al cambiar de pestaña: el bloque mide lo mismo.
  assert.match(css, /min-height: var\(--title-deck-height\)/);
});

test("LT-B en la tele: los títulos grandes (hero, display) en Sora, una sola letra por receta", () => {
  const tokens = read("styles/tokens.css");
  assert.match(tokens, /font-family: "Orbital Display"; src: url\("\.\.\/fonts\/sora-semibold\.woff2"\)/); // dentro de Orbital, sin internet
  assert.match(tokens, /--font-display: var\(--font-sans\);/); // en la mano, la de siempre
  assert.match(tokens, /--font-display: "Orbital Display", var\(--font-sans\);/); // en la tele, Sora
  const dir = new URL("../../orbital/web/styles/components/", import.meta.url);
  for (const file of readdirSync(dir).filter((f) => f.endsWith(".css"))) {
    const css = readFileSync(new URL(file, dir), "utf8");
    for (const rule of css.split("}")) {
      if (!/font-size: var\(--type-(hero|display)\)/.test(rule) || !/font-family:/.test(rule)) continue;
      assert.match(rule, /font-family: var\(--font-display\)/, `${file}: un título grande con otra letra:\n${rule.trim().slice(0, 200)}`);
    }
  }
  // Ligera: el subconjunto latino de un solo peso (abajo).
  const size = readFileSync(new URL("../../orbital/web/fonts/sora-semibold.woff2", import.meta.url)).length;
  assert.ok(size < 20_000, `sora-semibold.woff2 pesa ${size} bytes`);
});

// Buscar en la tele (ronda 3, C7): se prueba lo que hace, no cómo está escrito.
test("Buscar en la tele: ← → se quedan en su fila y ↑ ↓ van a la de arriba o de abajo, sin brincar en diagonal (M3)", () => {
  const rows = [[0, 1, 2, 3], [4, 5, 6, 7, 8, 9], [10]];
  const centers = [100, 300, 500, 700, 100, 300, 500, 700, 900, 1100, 100];
  assert.equal(rowStep(rows, 3, "right", centers), "edge"); // la orilla: su golpe, no la fila de abajo
  assert.equal(rowStep(rows, 2, "right", centers), 3);
  assert.equal(rowStep(rows, 5, "left", centers), 4);
  assert.equal(rowStep(rows, 0, "left", centers), "keys"); // ← desde la primera, al teclado
  assert.equal(rowStep(rows, 3, "down", centers), 7); // a la de abajo, a lo más cercano a lo ancho
  assert.equal(rowStep(rows, 9, "down", centers), 10);
  assert.equal(rowStep(rows, 10, "down", centers), "edge");
  assert.equal(rowStep(rows, 1, "up", centers), "edge");
  assert.equal(rowStep(rows, 99, "up", centers), null);
});

test("Buscar en la tele: la fila corre lo justo para que la enfocada y lo que crece se vean; la primera, desde el principio (M1/M2)", () => {
  const room = 46;
  const view = 1189;
  const width = 231;
  assert.equal(rowScroll({ scroll: 0, at: room, width, room, view }), 0); // la primera: entera, sin cortarse a la izquierda
  assert.equal(rowScroll({ scroll: 0, at: 1141, width, room, view }), 229); // la quinta: lo justo
  assert.equal(rowScroll({ scroll: 229, at: room, width, room, view }), 0); // de regreso a la primera
  assert.equal(rowScroll({ scroll: 229, at: 600, width, room, view }), 229); // ya se ve: no se mueve
});

test("el pie de un póster no repite el tipo que ya dice su grupo o su lista (B3)", () => {
  assert.equal(withoutKind("Película · 1946"), "1946");
  assert.equal(withoutKind("Serie · 2005–2013"), "2005–2013");
  assert.equal(withoutKind("Colección · 2 películas"), "Colección · 2 películas");
  assert.ok(oneKind([{ kind: "movie" }, { extra: { kind: "movie" } }]));
  assert.ok(!oneKind([{ kind: "movie" }, { kind: "series" }]));
  assert.ok(!oneKind([{ kind: "game" }]));
  assert.ok(!oneKind([]));
});

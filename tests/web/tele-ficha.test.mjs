// La ficha en la tele (14 dic 2026, la maqueta «Ficha» de «La B en la tele»): las partes en pestañas de texto y los títulos
// grandes en Sora (LT-B). No hay jsdom: se revisa el código (el recorrido con el mando lo prueba el humo, test_behavior.py).
import assert from "node:assert/strict";
import { readdirSync, readFileSync } from "node:fs";
import test from "node:test";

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

test("Buscar en la tele: filas panorámicas, un solo formato de nombre por fila y la de abajo solo se adivina", () => {
  const css = read("styles/components/search.css");
  // Cada grupo, una fila que corre de lado (no la cuadrícula de la mano).
  assert.match(css, /\[data-layout="tv"\] \.search__set-cards\.card-grid \{\s+display: flex; flex-wrap: nowrap;/);
  // Con portada o sin ella, el nombre va debajo (antes «Zelda» con el nombre encima y «Cult of the Lamb» debajo).
  assert.match(css, /\[data-layout="tv"\] \.search \.card-grid :is\(\.card--named, \.card--no-art\) \.card__caption \{ display: grid;/);
  assert.match(css, /\[data-layout="tv"\] \.search \.card-grid :is\(\.card--named, \.card--no-art\) \.card__meta \{ display: none; \}/);
  // Un grupo que no cabe entero abajo no enseña pósters a medias («Series» vacío, sin nombre, cortado por el fundido).
  assert.match(css, /\[data-layout="tv"\] \.search__set--peek > \.search__set-cards \{ visibility: hidden; \}/);
  const js = read("js/components/search.js");
  assert.match(js, /set\.classList\.toggle\("search__set--peek", peek\[i\]\)/);
  assert.match(js, /closest\("\.search__set"\)\?\.scrollIntoView\(\{ block: "nearest"/); // al bajar, el grupo sube entero
  // El arte de atrás solo en la tele, y nunca el cielo de respaldo de Orbital.
  assert.match(js, /function paintArt\(\) \{\s+if \(!tvLayout\(\)\) return;/);
  assert.match(js, /!isStandInArt\(url\)/);
  assert.match(css, /^\.search__art \{ display: none; \}/m);
});


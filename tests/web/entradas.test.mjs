import assert from "node:assert/strict";
import test from "node:test";
import { comingCountdown, comingItem, keyOf, mediaRows } from "../../orbital/web/js/core/media-plan.js";
import { isGame, primaryLabel } from "../../orbital/web/js/core/library.js";
import { watchingNext } from "../../orbital/web/js/components/tiles.js";

// Las entradas de recomendación en la TV (EN2, EN3, EN5, EN6; plan del motor, 3 dic 2026).

const at = (h, m) => { const d = new Date(2026, 11, 3, h, m); return d; };

test("EN3: lo que dejaste a medias dice a qué hora termina; el capítulo que sigue no se adelanta (DT-A)", () => {
  const item = { category: "continue", extra: { left: 40 * 60, after: "T4 E4" } };
  assert.deepEqual(watchingNext(item, at(21, 0)).filter(Boolean), ["termina a las 9:40 p. m."]);
  // A la una dice «termina a la 1:05», como el iPhone.
  assert.match(watchingNext({ category: "continue", extra: { left: 65 * 60 } }, at(0, 0))[0], /^termina a la 1:05/);
  // Sin lo que falta medido (el episodio que sigue, sin empezar) no inventa una hora.
  assert.deepEqual(watchingNext({ category: "continue", extra: { left: null } }, at(21, 0)).filter(Boolean), []);
  // Fuera de Seguir viendo, nada.
  assert.deepEqual(watchingNext({ category: "stremio", extra: { left: 600 } }), []);
});

test("EN6: la que sigue de una saga dice a qué hora termina entera", () => {
  assert.deepEqual(watchingNext({ source: "cinemeta", extra: { ends: 166 } }, at(20, 0)), ["termina a las 10:46 p. m."]);
});

test("EN5: un estreno es una tarjeta con su día, su cuenta atrás y su aviso; A pide el aviso, no abre ni juega", () => {
  const item = comingItem({ tmdb_id: 7, title: "Odisea", image: "p", hero: "b", release: "2026-12-05", days: 2, reminded: false });
  assert.equal(item.coming.day, "5");
  assert.equal(item.coming.date, "sábado 5 de diciembre"); // sin la coma de toLocaleDateString
  assert.equal(comingCountdown(2), "En 2 días");
  assert.equal(comingCountdown(1), "Mañana");
  assert.equal(primaryLabel(item), "Avísame");
  assert.equal(primaryLabel({ ...item, coming: { ...item.coming, reminded: true } }), "Quitar el aviso");
  assert.equal(isGame(item), false); // no dice «Sin jugar todavía»
});

test("EN5: «Llega pronto» sale con los estrenos de la lista `coming` (sin IMDb) y no en «Series»", () => {
  const lists = [{ id: "coming", title: "Llega pronto" }];
  const items = { [keyOf("coming", null)]: [{ tmdb_id: 1, title: "A", release: "2026-12-10", days: 7, reminded: true }] };
  const row = mediaRows(lists, items).find((r) => r.id === "curated:coming");
  assert.equal(row.group, "coming");
  assert.equal(row.coming, true);
  assert.equal(row.items[0].coming.reminded, true);
  assert.equal(mediaRows(lists, items, { filter: "series" }).find((r) => r.id === "curated:coming"), undefined);
});

// Una sola manera de armar una fila (Fernando, 3 dic 2026), igual que el iPhone (docs/ios-interfaz.md).
import { readdirSync, readFileSync } from "node:fs";
const web = (path) => readFileSync(new URL(`../../orbital/web/${path}`, import.meta.url), "utf8");

test("EC-A: un solo estilo de encabezado: el capítulo se escribe como una fila, sin línea hasta la orilla", () => {
  assert.doesNotMatch(web("js/components/ui.js"), /section-head__rule/);
  assert.match(web("styles/components/ui.css"), /\.section-head__label \{[^}]*font-size: var\(--type-section\)/);
});

test("DT-A: bajo lo de Seguir viendo, el dato y, en su renglón, la hora de terminar en turquesa (Eyebrow)", () => {
  assert.match(web("js/components/tiles.js"), /ends && Eyebrow\(ends, \{ className: "feature-hero__ends" \}\)/);
});

test("NE-A: la cifra del Top 10 de una plataforma brilla con su color, más fuerte con el foco", () => {
  const css = web("styles/components/card.css");
  assert.match(css, /text-shadow: 0 0 var\(--neon-near-blur\) color-mix\(in oklab, var\(--rank-color\)/);
  assert.match(css, /\.card-ranked:has\(\.is-focused\) \.card-ranked__number \{ --neon-power: 1; \}/);
});

test("NM-A: una tarjeta ancha con su logo sobre el arte no repite el nombre debajo", () => {
  // `caption` (el nombre bajo la portada) nunca va en una ancha: el logo o el nombre ya van sobre el arte.
  assert.doesNotMatch(web("js/components/home.js"), /wide: true, [^}]*caption/);
  assert.doesNotMatch(web("js/components/shelf.js"), /wide: [^,}]*, [^}]*caption/);
});

test("TM-A: las tarjetas de contenido vienen en tres tamaños (póster, paisaje, destacado)", () => {
  const tokens = web("styles/tokens.css");
  for (const name of ["--card-poster", "--card-landscape", "--card-featured"]) assert.match(tokens, new RegExp(`${name}: [0-9.]+rem;`));
  assert.match(tokens, /--card-height: var\(--card-featured\);/);
  // Toda fila que cambia su alto usa uno de los tres. Las de esta lista todavía no: esperan qué tamaño les toca (registro de
  // paridad, TM-A). Solo puede encogerse.
  const PENDING = new Set([]);
  const dir = new URL("../../orbital/web/styles/components/", import.meta.url);
  for (const file of readdirSync(dir)) {
    for (const [, value] of web(`styles/components/${file}`).matchAll(/--card-height: ([^;]+);/g)) {
      if (PENDING.has(file) || /var\(--saga-height\)/.test(value) || file === "decide.css") continue; // Decide: excepción contada
      assert.match(value, /^var\(--card-(poster|landscape|featured|game)\)$/, `${file}: --card-height: ${value}`); // los juegos, aparte
    }
  }
});

test("EN8 (BA-T2): la banda va fija debajo del mosaico de Para ti, con su desvanecido (FR-A), y RT baja a ella", () => {
  const foryou = web("js/components/foryou.js");
  assert.match(foryou, /if \(action === "pageright" && band\) return enterBand\(\);/);
  assert.match(foryou, /\["up", "pageleft", "back"\]\.includes\(action\)\) return leaveBand\(\)/);
  assert.match(web("js/components/foryou-mosaic.js"), /mode === "focus" && !away/); // una sola pieza enfocada
  const css = web("styles/components/entradas.css");
  assert.match(css, /mask-image: linear-gradient\(to bottom, transparent, var\(--mask-solid\) var\(--band-fade\)/);
  assert.match(css, /filter: blur\(var\(--band-blur\)\) brightness\(var\(--band-dim\)\)/);
});

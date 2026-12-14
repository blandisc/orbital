import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { join } from "node:path";
import test from "node:test";
import { fileURLToPath } from "node:url";
import { LOGO_BOX, logoFit, WIDE_RATIO } from "../../orbital/web/js/components/card.js";
import { sagaParts, sagaStart } from "../../orbital/web/js/components/entradas.js";
import { DECK_DOOR, decideRowItems, DOOR_RATIO } from "../../orbital/web/js/components/decide.js";
import { deckLeft } from "../../orbital/web/js/components/match-deck.js";
import { primaryLabel } from "../../orbital/web/js/core/library.js";

// Lo que quedó pendiente de la ronda 3 de la tele (14 dic 2026): LG-A, SF-A y DS-B.

const web = (f) => readFileSync(join(fileURLToPath(new URL("../../orbital/web/", import.meta.url)), f), "utf8");
const area = ({ width, height }) => width * height; // fracción de la tarjeta

test("LG-A: el logo de una ancha se mide por área, no por ancho: con la misma tinta, ancho y alto pesan lo mismo", () => {
  const wide = logoFit(4); // «THE BEAR»: 4 a 1
  const mid = logoFit(2.5);
  const tall = logoFit(1.6); // «Breaking Bad»: casi cuadrado
  assert.ok(Math.abs(area(wide) - area(mid)) < 1e-9, "4:1 y 2,5:1 ocupan la misma área");
  assert.ok(Math.abs(area(mid) - area(tall)) < 1e-9);
  assert.ok(Math.abs(area(mid) - LOGO_BOX.area) < 1e-9);
  // Antes todos crecían hasta el 58 % del ancho: el de 4:1 llegaba al tope y pesaba más que el de 2,5:1.
  assert.ok(wide.width < .58, `«THE BEAR» ya no llega al tope (${wide.width})`);
  // Siempre dentro de su caja, aun en los extremos (un logo de una sola palabra muy ancha, uno casi cuadrado).
  for (const ratio of [12, 8, 4, 2.5, 1.6, 1, .6]) {
    for (const coverage of [.05, .2, .4, .7, 1, null]) {
      const fit = logoFit(ratio, { coverage });
      assert.ok(fit.width <= LOGO_BOX.width + 1e-9 && fit.height <= LOGO_BOX.height + 1e-9, `${ratio} ${coverage}: ${JSON.stringify(fit)}`);
      // La caja respeta la proporción de la imagen: nada se estira.
      assert.ok(Math.abs((fit.width * WIDE_RATIO) / fit.height - ratio) < 1e-6);
    }
  }
  assert.ok(Math.abs(logoFit(12).width - LOGO_BOX.width) < 1e-9); // el muy ancho topa con el ancho…
  assert.ok(Math.abs(logoFit(.6).height - LOGO_BOX.height) < 1e-9); // …y el alto con el alto
});

test("LG-A: la tinta corrige el peso: el trazo fino y espaciado (INTERSTELLAR) crece, el macizo (THE BEAR) se achica", () => {
  // Las medidas reales de metahub (alfa medio del logo ya recortado): The Bear 4,09:1 con 0,58; Interstellar 3,53:1 con 0,22.
  const bear = logoFit(4.09, { coverage: .58 });
  const interstellar = logoFit(3.53, { coverage: .217 });
  assert.ok(area(interstellar) > 1.6 * area(bear), `${area(interstellar)} vs ${area(bear)}`);
  // La tinta a la vista (área × tinta) queda mucho más pareja que antes (con el mismo ancho, 2,7 veces).
  const ink = (fit, c) => area(fit) * c;
  assert.ok(ink(bear, .58) / ink(interstellar, .217) < 1.7);
  // Con tope: una imagen casi vacía no se vuelve gigante, una maciza no desaparece.
  assert.ok(area(logoFit(3, { coverage: .01 })) <= LOGO_BOX.area * LOGO_BOX.inkMax + 1e-9);
  assert.ok(area(logoFit(3, { coverage: 1 })) >= LOGO_BOX.area * LOGO_BOX.inkMin - 1e-9);
  // Sin saber la tinta (otro origen) o con una proporción rara, la de referencia.
  assert.deepEqual(logoFit(3, { coverage: null }), logoFit(3, { coverage: LOGO_BOX.ink }));
  assert.ok(Number.isFinite(logoFit(NaN).width) && Number.isFinite(logoFit(0).height));
});

test("LG-A: card.js pone la caja antes de enseñar el logo y el CSS la usa, con el halo oscuro para un arte claro", () => {
  const card = web("js/components/card.js");
  assert.match(card, /const fit = logoFit\(logo\.naturalWidth \/ logo\.naturalHeight, \{ coverage: logoInk\(logo\) \}\);[\s\S]*?card\.classList\.add\("card--logo-ready"\)/);
  const css = web("styles/components/card.css");
  assert.match(css, /\.card__logo \{[^}]*width: var\(--logo-w, auto\); height: var\(--logo-h, auto\);/);
  assert.match(css, /\.card__logo \{[^}]*filter: drop-shadow\(var\(--drop-logo\) color-mix\(in oklab, var\(--color-bg\) 85%, transparent\)\) var\(--shadow-drop-sm\);/);
});

const SAGA = {
  name: "El señor de los anillos - Colección",
  next: { imdb: "tt2" },
  parts: [{ imdb: "tt1", title: "La comunidad del anillo", seen: true }, { imdb: "tt2", title: "Las dos torres" }, { imdb: "tt3", title: "El retorno del rey" }],
};

test("SF-A: una saga abre con el foco en la que sigue, no en una que ya viste", () => {
  assert.equal(sagaStart(sagaParts(SAGA)), 1);
  // Sin «la que sigue» marcada: la primera que no has visto; todas vistas (o nada): la primera.
  const noNext = sagaParts(SAGA).map((p) => ({ ...p, saga: { ...p.saga, next: false } }));
  assert.equal(sagaStart(noNext), 1);
  assert.equal(sagaStart(noNext.map((p) => ({ ...p, saga: { ...p.saga, seen: true } }))), 0);
  assert.equal(sagaStart([]), 0);
  assert.equal(sagaStart(null), 0);
  // La fila de Películas y series (`startAt`, como «Lo nuevo de lo tuyo») y la lista de Colecciones (list-screen · startAt).
  const main = web("js/main.js");
  assert.match(main, /items: parts, startAt: sagaStart\(parts\)/);
  assert.match(main, /if \(c\.family === "saga"\) \{[\s\S]*?startAt: sagaStart,/);
  // «Ir a…», LT/RT y el dedo también caen en ella la primera vez (no en la primera parte).
  assert.equal((main.match(/state\.memory\[state\.rows\[to\]\.id\] \?\? state\.rows\[to\]\.startAt \?\? 0/g) || []).length, 2);
  const list = web("js/components/list-screen.js");
  assert.match(list, /startAt = typeof next\.startAt === "function" \? next\.startAt : null;/);
  assert.match(list, /if \(startAt && shown\.length\) \{[\s\S]*?index = Math\.max\(0, Number\(startAt\(shown\)\) \|\| 0\);[\s\S]*?startAt = null;/);
});

const picks = [{ meta_id: "tt10", title: "Uno", hero: "h10", image: "p10" }, { meta_id: "tt11", title: "Dos" }, { meta_id: "tt12", title: "Tres" }];
const deck = [{ meta_id: "tt10", hero: "h10" }, { meta_id: "tt20", hero: "h20", image: "p20" }, { meta_id: "tt21" }];

test("DS-B: «¿No sabes qué ver?» lleva sus dos puertas y los tres de hoy; sin cartas, sin la puerta del mazo", () => {
  const items = decideRowItems(picks, deck, { line: "Tres para hoy" });
  assert.deepEqual(items.map((i) => i.collection?.type ?? i.meta_id), ["decide", "deck", "tt10", "tt11", "tt12"]);
  const door = items[1];
  assert.equal(door.title, DECK_DOOR.hero); // arriba, qué es en un renglón (como «Tres para hoy» de la otra)
  assert.equal(door.collection.detail, DECK_DOOR.detail);
  assert.equal(door.hero, "h20"); // su luz, de una carta que no es de los tres de al lado
  assert.equal(primaryLabel(door), "Empezar");
  assert.equal(items[0].title, "Tres para hoy");
  // Sin mazo (sin cartas, o no llegó): la fila de antes, sin puerta muerta. Sin propuestas, no hay fila.
  assert.deepEqual(decideRowItems(picks, []).map((i) => i.collection?.type ?? i.meta_id), ["decide", "tt10", "tt11", "tt12"]);
  assert.deepEqual(decideRowItems(picks, null).length, 4);
  assert.deepEqual(decideRowItems([], deck), []);
});

test("DS-B: el mazo cuenta sin lo que descartaste este mes; lo de hace más de un mes vuelve", () => {
  const now = Date.UTC(2026, 11, 14);
  const all = { tt20: now - 86_400_000, tt21: now - 40 * 86_400_000 };
  assert.deepEqual(deckLeft(deck, all, now).map((c) => c.meta_id), ["tt10", "tt21"]);
  assert.deepEqual(deckLeft(null, {}, now), []);
  assert.deepEqual(deckLeft([{ title: "sin id" }], {}, now), []);
});

test("DS-B: la puerta del mazo se pinta, abre el mazo (A, clic, toque) y caben las cinco piezas", () => {
  const shelf = web("js/components/shelf.js");
  assert.match(shelf, /if \(item\.collection\?\.type === "deck"\) return \{ card: DeckDoor\(\{ \.\.\.options, ratio: DOOR_RATIO \}\) \};/);
  const main = web("js/main.js");
  assert.match(main, /if \(c\.type === "deck"\) return runCommand\(\{ type: "match" \}\);/);
  assert.match(main, /items: decideRowItems\(mediaDecide, deckLeft\(mediaDeck\)\)/);
  assert.match(main, /impressions\.shown\("decide", decide\.items\.filter\(\(i\) => i\.meta_id\)/); // las puertas no cuentan
  // Dos puertas en 16:9 y tres pósters no cabían a 1920 ni a 1280 (el tercero se cortaba): más angostas, y la fila mide con data-ratio.
  assert.ok(DOOR_RATIO < 1.5 && DOOR_RATIO > 1.2);
  const decide = web("js/components/decide.js");
  assert.match(decide, /"data-ratio": String\(ratio\), style: \{ "--ratio": ratio \}/);
  const css = web("styles/components/decide.css");
  assert.match(css, /\.decide-door--deck \{ --door-tint: var\(--color-match-keep\); \}/);
});

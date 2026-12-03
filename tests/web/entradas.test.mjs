import assert from "node:assert/strict";
import test from "node:test";
import { comingCountdown, comingItem, keyOf, mediaRows } from "../../orbital/web/js/core/media-plan.js";
import { isGame, primaryLabel } from "../../orbital/web/js/core/library.js";
import { watchingNext } from "../../orbital/web/js/components/tiles.js";

// Las entradas de recomendación en la TV (EN2, EN3, EN5, EN6; plan del motor, 3 dic 2026).

const at = (h, m) => { const d = new Date(2026, 11, 3, h, m); return d; };

test("EN3: lo que dejaste a medias dice a qué hora termina y el capítulo que sigue", () => {
  const item = { category: "continue", extra: { left: 40 * 60, after: "T4 E4" } };
  assert.deepEqual(watchingNext(item, at(21, 0)).filter(Boolean), ["termina a las 9:40 p. m.", "Después: T4 E4"]);
  // A la una dice «termina a la 1:05», como el iPhone.
  assert.match(watchingNext({ category: "continue", extra: { left: 65 * 60 } }, at(0, 0))[0], /^termina a la 1:05/);
  // Sin lo que falta medido (el episodio que sigue, sin empezar) no inventa una hora; sí dice el que viene después.
  assert.deepEqual(watchingNext({ category: "continue", extra: { left: null, after: "T1 E4" } }, at(21, 0)).filter(Boolean), ["Después: T1 E4"]);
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

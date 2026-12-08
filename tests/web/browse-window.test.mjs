// V4 sin navegador (CI-2, 8 dic 2026): una cuadrícula larga arma solo lo que está cerca de la vista (browse.js · windowCells y
// fillWindow). Antes lo probaban tres recorridos de humo (Juegos, TV en vivo y una lista larga); queda uno en el navegador
// (test_long_grid_arms_only_what_is_near) y la regla, aquí, con una cuadrícula de mentira: 6 por renglón de 300 px.
import assert from "node:assert/strict";
import test from "node:test";

const ROW = 300;
const PER_ROW = 6;

class FakeElement {
  constructor(tag) {
    this.tagName = tag.toUpperCase();
    this.children = [];
    this.parentNode = null;
    this.dataset = {};
    this.attributes = {};
    this.style = { setProperty() {} };
    this.tabIndex = -1;
    const names = new Set();
    this.classList = {
      add: (...n) => n.forEach((x) => names.add(x)), remove: (...n) => n.forEach((x) => names.delete(x)),
      contains: (n) => names.has(n), toggle: (n, on = !names.has(n)) => (on ? names.add(n) : names.delete(n), on),
    };
    this._names = names;
  }
  set className(v) { this._names.clear(); String(v).split(/\s+/).filter(Boolean).forEach((n) => this._names.add(n)); }
  get className() { return [...this._names].join(" "); }
  setAttribute(k, v) { this.attributes[k] = String(v); if (k.startsWith("data-")) this.dataset[k.slice(5).replace(/-(.)/g, (_, c) => c.toUpperCase())] = String(v); }
  getAttribute(k) { return this.attributes[k] ?? null; }
  addEventListener() {}
  append(...kids) { for (const k of kids) { k.parentNode = this; this.children.push(k); } }
  replaceWith(other) {
    const list = this.parentNode.children;
    list[list.indexOf(this)] = other;
    other.parentNode = this.parentNode;
    this.parentNode = null;
  }
  get isConnected() { return true; }
  getClientRects() { return [1]; }
  get offsetTop() { return Math.floor(this.parentNode.children.indexOf(this) / PER_ROW) * ROW; }
  get offsetHeight() { return ROW; }
}

globalThis.Node ??= FakeElement;
globalThis.document ??= { createElement: (t) => new FakeElement(t), createTextNode: (t) => ({ text: t }), addEventListener() {} };
globalThis.window ??= { innerHeight: 1080, addEventListener() {}, matchMedia: () => ({ matches: false, addEventListener() {} }) };

const { LAZY_FROM, fillWindow, windowCells } = await import("../../orbital/web/js/components/browse.js");

const made = (grid) => grid.children.filter((c) => !c.classList.contains("card--slot")).length;
function grid(count) {
  const g = new FakeElement("div");
  g.append(...windowCells(g, count, (i) => { const c = new FakeElement("button"); c.className = "card"; c.dataset.i = String(i); return c; }));
  return g;
}

test("una cuadrícula corta se arma entera, como siempre", () => {
  const g = grid(LAZY_FROM - 1);
  assert.equal(made(g), LAZY_FROM - 1);
});

test("una larga arma solo lo de cerca y cada casilla guarda su lugar y su foco", () => {
  const g = grid(600);
  assert.equal(g.children.length, 600);
  assert.ok(made(g) < 60, made(g));
  assert.equal(g.children[400].getAttribute("data-focus-id"), "400");
  fillWindow(g, { clientHeight: 1080 });
  const near = made(g);
  assert.ok(near > 0 && near < 120, near);
});

test("al bajar se arma lo nuevo y se vacía lo que quedó lejos, salvo lo enfocado", () => {
  const g = grid(600);
  fillWindow(g, { clientHeight: 1080 });
  g.children[0].classList.add("is-focused");
  g.dataset.shift = String(60 * ROW);
  fillWindow(g, { clientHeight: 1080 });
  assert.ok(!g.children[360].classList.contains("card--slot"), "lo que está a la vista se arma");
  assert.ok(g.children[6].classList.contains("card--slot"), "lo de arriba, lejos, vuelve a ser hueco");
  assert.ok(!g.children[0].classList.contains("card--slot") && g.children[0].classList.contains("is-focused"), "lo enfocado se queda");
  assert.ok(made(g) < 150, made(g));
});

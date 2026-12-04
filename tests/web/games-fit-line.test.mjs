// Regla 16 en Juegos de la TV (Fernando, 3 dic 2026; la misma que testGamesOneLineTextsShrinkBeforeCutting del iPhone):
// ningún texto de un renglón se corta, primero se achica. En la TV eso es `fitLine` (components/ui.js), que mide y achica
// hasta `--fit-line-min`. Aquí: en el CSS de Juegos (games.css, game-page.css) cada regla que deja un texto en un renglón
// (`white-space: nowrap` o `-webkit-line-clamp: 1`) es de una clase que su JS pasa por fitLine, y nada se corta con «…».
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";

const web = new URL("../../orbital/web/", import.meta.url);
const read = (path) => readFileSync(new URL(path, web), "utf8");
const PAIRS = [["styles/components/games.css", "js/components/games.js"], ["styles/components/game-page.css", "js/components/game-page.js"]];

test("Juegos: un texto de un renglón se achica antes de cortarse (fitLine), nunca con «…» ni line-clamp de uno", () => {
  const bad = [];
  for (const [css, js] of PAIRS) {
    const style = read(css).replace(/\/\*[\s\S]*?\*\//g, "");
    const code = read(js);
    const fitted = new Set();
    // Las clases que el JS pasa por fitLine(h("tag", { class: "x" … o fitLine(variable) con su clase al crearla.
    for (const m of code.matchAll(/fitLine\(h\("\w+", \{ class: (?:\[\s*)?"([\w-]+)"/g)) fitted.add(m[1]);
    for (const m of code.matchAll(/fitLine\((\w+)\)/g)) {
      const made = code.match(new RegExp(`const ${m[1]} = (?:fitLine\\()?h\\("\\w+", \\{ class: (?:\\[\\s*)?"([\\w-]+)"`));
      if (made) fitted.add(made[1]);
    }
    for (const m of code.matchAll(/const (\w+) = fitLine\(h\("\w+", \{ class: (?:\[\s*)?"([\w-]+)"/g)) fitted.add(m[2]);
    for (const rule of style.matchAll(/([^{}]+)\{([^{}]*)\}/g)) {
      const [, selector, body] = rule;
      if (/text-overflow:\s*ellipsis/.test(body)) bad.push(`${css}: ${selector.trim()} corta con «…»`);
      // La sinopsis es un párrafo (se recorta a propósito, como la del iPhone), no un texto de un renglón.
      if (/-webkit-line-clamp:\s*1\b/.test(body) && !/__synopsis/.test(selector)) bad.push(`${css}: ${selector.trim()} corta en un renglón (line-clamp: 1)`);
      if (!/white-space:\s*nowrap/.test(body)) continue;
      const classes = [...selector.matchAll(/\.((?:games|game-page)__[\w-]+)/g)].map((c) => c[1]);
      const last = classes.at(-1);
      // `.game-page__stat > *`: lo que va dentro de la pieza, todo por fitLine.
      const inside = /> \*/.test(selector) ? [...fitted].filter((c) => c.startsWith(`${last}-`)) : null;
      if (inside ? inside.length < 2 : !fitted.has(last)) bad.push(`${css}: ${selector.trim()} va en un renglón sin fitLine`);
    }
  }
  assert.deepEqual(bad, []);
});

test("fitLine achica con un token, no con un número a mano", () => {
  assert.match(read("styles/tokens.css"), /--fit-line-min:\s*\.\d+/);
  assert.match(read("js/components/ui.js"), /getPropertyValue\("--fit-line-min"\)/);
  assert.match(read("styles/components/ui.css"), /\.fit-line\s*\{\s*zoom:\s*var\(--fit-scale, 1\)/);
});

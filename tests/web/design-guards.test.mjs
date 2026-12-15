// Las guardias que el iPhone tenía y la TV no (Fernando, 7 dic 2026: «verifica que tu sistema de diseño más vigilado también
// salga en el iPhone»; registro de paridad, «Guardias del sistema de diseño en el iPhone»). Aquí van las que se leen del código,
// sin navegador; las que se miden en pantalla están en tests/smoke/test_design_guards.py.
//   G3 · contraste calculado con los tokens (DesignTests.swift: testMutedTextIsReadableOnEveryArtTint, …);
//   G4 · los datos no van encima del arte y el nombre se dice una vez (DesignRulesTests+Decide/OnArt);
//   G5 · sombras solo de tokens (DesignRulesTests.swift: testShadowsComeFromElevationOrGlow);
//   G6 · movimiento sin rebote y cerrar más rápido que abrir (DesignRulesTests+Motion.swift).
// Cada falla dice en español qué arreglar, en qué pieza y con qué medida. docs/sistema-de-diseno.md § «Guardias del iPhone».
import assert from "node:assert/strict";
import { readdirSync, readFileSync } from "node:fs";
import { join } from "node:path";
import test from "node:test";
import { fileURLToPath } from "node:url";
import { paletteFor } from "../../orbital/web/js/core/color.js";

const ROOT = fileURLToPath(new URL("../../", import.meta.url));
const WEB = join(ROOT, "orbital", "web");
const STYLES = join(WEB, "styles");
const read = (path) => readFileSync(path, "utf8").replaceAll("\r\n", "\n");
const stripComments = (css) => css.replace(/\/\*[\s\S]*?\*\//g, (m) => m.replace(/[^\n]/g, " "));
const COMPONENT_CSS = readdirSync(join(STYLES, "components")).filter((f) => f.endsWith(".css")).sort()
  .map((f) => join(STYLES, "components", f));
const STYLE_FILES = [join(STYLES, "base.css"), ...COMPONENT_CSS];
const TOKENS_CSS = read(join(STYLES, "tokens.css"));
const THEME_CSS = read(join(STYLES, "themes", "orbital.css"));
const short = (file) => file.slice(WEB.length + 1).replaceAll("\\", "/");

// ── Los tokens, leídos y resueltos ─────────────────────────────────────────────────────────────────────────────────────────
// Solo lo de :root (tokens.css) y lo del tema ([data-theme="orbital"], su primer bloque): los valores de siempre, no los de
// un @media.
function declarations(css, opener) {
  const text = stripComments(css);
  const start = text.indexOf(opener);
  const open = text.indexOf("{", start);
  let depth = 0, end = open;
  for (; end < text.length; end++) {
    if (text[end] === "{") depth++;
    else if (text[end] === "}" && --depth === 0) break;
  }
  const body = text.slice(open + 1, end);
  const out = new Map();
  for (const m of body.matchAll(/(--[\w-]+)\s*:\s*([^;]+);/g)) if (!out.has(m[1])) out.set(m[1], m[2].trim().replace(/\s+/g, " "));
  return out;
}
// El tema tiene dos bloques: los valores de siempre y el color del arte (que se vuelve a poner en cada pieza teñida).
const TOKENS = new Map([...declarations(TOKENS_CSS, ":root {"), ...declarations(THEME_CSS, '[data-theme="orbital"] {'),
  ...declarations(THEME_CSS, '[data-theme="orbital"],')]);

/** Sustituye cada var(--x) por su valor (con lo que se le pase encima, p. ej. el tinte del arte). */
export function resolve(value, extra = {}, depth = 0) {
  assert.ok(depth < 20, `var() sin fin: ${value}`);
  const next = value.replace(/var\((--[\w-]+)(?:\s*,\s*([^()]*(?:\([^()]*\))?[^()]*))?\)/g, (_, name, fallback) => {
    const v = extra[name] ?? TOKENS.get(name) ?? fallback;
    assert.ok(v !== undefined, `el token ${name} no existe`);
    return v;
  });
  return next === value ? value : resolve(next, extra, depth + 1);
}

// ── Colores: sRGB con alfa, de 0 a 1 ─────────────────────────────────────────────────────────────────────────────────────
const lin = (c) => (c <= .04045 ? c / 12.92 : ((c + .055) / 1.055) ** 2.4);
const gam = (c) => (c <= .0031308 ? 12.92 * c : 1.055 * c ** (1 / 2.4) - .055);
function toOklab([r, g, b]) {
  const [R, G, B] = [r, g, b].map(lin);
  const l = Math.cbrt(.4122214708 * R + .5363325363 * G + .0514459929 * B);
  const m = Math.cbrt(.2119034982 * R + .6806995451 * G + .1073969566 * B);
  const s = Math.cbrt(.0883024619 * R + .2817188376 * G + .6299787005 * B);
  return [.2104542553 * l + .793617785 * m - .0040720468 * s, 1.9779984951 * l - 2.428592205 * m + .4505937099 * s,
    .0259040371 * l + .7827717662 * m - .808675766 * s];
}
function fromOklab([L, a, b]) {
  const l = (L + .3963377774 * a + .2158037573 * b) ** 3;
  const m = (L - .1055613458 * a - .0638541728 * b) ** 3;
  const s = (L - .0894841775 * a - 1.291485548 * b) ** 3;
  return [4.0767416621 * l - 3.3077115913 * m + .2309699292 * s, -1.2684380046 * l + 2.6097574011 * m - .3413193965 * s,
    -.0041960863 * l - .7034186147 * m + 1.707614701 * s].map((c) => Math.min(1, Math.max(0, gam(Math.min(1, Math.max(0, c))))));
}
/** Parte por comas de primer nivel. */
function args(text) {
  const out = [""];
  let depth = 0;
  for (const ch of text) {
    if (ch === "(") depth++;
    if (ch === ")") depth--;
    if (ch === "," && depth === 0) out.push("");
    else out[out.length - 1] += ch;
  }
  return out.map((s) => s.trim());
}
/** Un color de CSS (ya resuelto) → [r, g, b, a]. Lo que se usa en los tokens: #hex, rgb(a), oklch, color-mix en oklab. */
export function parseColor(input) {
  const v = input.trim();
  if (v === "transparent") return [0, 0, 0, 0];
  if (v === "white") return [1, 1, 1, 1];
  if (v === "black") return [0, 0, 0, 1];
  let m = v.match(/^#([0-9a-f]{3,8})$/i);
  if (m) {
    let hex = m[1];
    if (hex.length <= 4) hex = [...hex].map((c) => c + c).join("");
    const n = hex.match(/../g).map((h) => parseInt(h, 16) / 255);
    return [n[0], n[1], n[2], n[3] ?? 1];
  }
  m = v.match(/^rgba?\(([^)]*)\)$/);
  if (m) {
    const parts = m[1].split(/[\s,/]+/).filter(Boolean).map((p) => (p.endsWith("%") ? parseFloat(p) / 100 : parseFloat(p)));
    return [parts[0] / 255, parts[1] / 255, parts[2] / 255, parts[3] ?? 1];
  }
  m = v.match(/^oklch\(\s*([\d.]+)\s+([\d.]+)\s+([\d.]+)\s*\)$/);
  if (m) {
    const [L, C, H] = m.slice(1).map(Number);
    return [...fromOklab([L, C * Math.cos((H * Math.PI) / 180), C * Math.sin((H * Math.PI) / 180)]), 1];
  }
  m = v.match(/^color-mix\(in oklab,(.*)\)$/s);
  if (m) {
    const [a, b] = args(m[1]).map((part) => {
      const pm = part.match(/^(.*?)\s+([\d.]+)%$/);
      return pm ? { color: parseColor(pm[1]), share: Number(pm[2]) / 100 } : { color: parseColor(part), share: undefined };
    });
    const pa = a.share ?? 1 - (b.share ?? .5), pb = b.share ?? 1 - pa;
    // Con premultiplicado (la regla de CSS): el transparente no tiñe, solo baja el alfa.
    const alpha = a.color[3] * pa + b.color[3] * pb;
    if (alpha === 0) return [0, 0, 0, 0];
    const la = toOklab(a.color), lb = toOklab(b.color);
    const mix = la.map((c, i) => (c * a.color[3] * pa + lb[i] * b.color[3] * pb) / alpha);
    return [...fromOklab(mix), alpha];
  }
  throw new Error(`color que la prueba no sabe leer: ${v}`);
}
/** Lo de arriba (con su alfa) sobre lo de abajo (opaco), como pinta el navegador. */
const over = (top, bottom) => [0, 1, 2].map((i) => top[i] * top[3] + bottom[i] * (1 - top[3])).concat(1);
/** Un fondo de capas (`a, b, c`: la primera arriba) sobre algo opaco. Un degradado vale lo de su punto más claro. */
function paint(layers, base) {
  let out = base;
  for (const layer of args(layers).reverse()) {
    const grad = layer.match(/^linear-gradient\((.*)\)$/s);
    if (grad) {
      const stops = args(grad[1]).filter((s) => !/^\d+deg$|^to /.test(s)).map((s) => parseColor(s.replace(/\s+[\d.]+%$/, "")));
      const lit = stops.map((s) => over(s, out)).sort((x, y) => luminance(y) - luminance(x))[0];
      out = lit;
    } else out = over(parseColor(layer), out);
  }
  return out;
}
const luminance = ([r, g, b]) => .2126 * lin(r) + .7152 * lin(g) + .0722 * lin(b);
export const contrast = (fg, bg) => {
  const text = fg[3] < 1 ? over(fg, bg) : fg;
  const [hi, lo] = [luminance(text), luminance(bg)].sort((x, y) => y - x);
  return (hi + .05) / (lo + .05);
};
const color = (name, extra) => parseColor(resolve(`var(${name})`, extra));
const hex = (c) => `#${c.slice(0, 3).map((v) => Math.round(v * 255).toString(16).padStart(2, "0")).join("")}`;

// Todos los tintes que el arte puede dar (color.js · paletteFor, el mismo cálculo que art_tone.py): cada tono de 0 a 355° y
// cada saturación que pasa el filtro de dominantHue (≥ 0,2), y el grafito de una portada gris.
const ART = [{ name: "gris", tint: "var(--art-tint-neutral)", accent: "var(--art-accent-neutral)" }];
for (let hue = 0; hue < 360; hue += 5) {
  for (const saturation of [.2, .35, .55, .75, 1]) ART.push({ name: `${hue}° s${saturation}`, ...paletteFor({ hue, saturation }) });
}
const artVars = (art) => ({ "--art-tint": art.tint, "--art-accent": art.accent });

// ── G3 · Contraste con los tokens ────────────────────────────────────────────────────────────────────────────────────────
// Las tintas que son texto (AA: 4,5:1) y las que solo son íconos o texto grande (3:1). La cifra del Top 10
// (--color-decorative) es un adorno y no entra (§ Escala de texto). Dos de ellas son solo del grafito opaco (la tenue y el
// rojo de peligro: sobre el color del arte o el vidrio no llegan a 4,5:1); ahí van sus versiones «sobre el arte», como el
// iPhone (DesignTokens.PhoneRole.faintOnArt).
const ON_ART = ["--color-text", "--color-text-muted", "--color-text-faint-on-art", "--color-reason", "--color-ok", "--color-live",
  "--color-danger-text", "--color-warning", "--color-rating", "--color-success", "--color-new", "--color-orbital",
  "--color-on-art-secondary"];
const ONLY_ON_SOLID = ["--color-text-faint", "--color-danger"];
const ICON = ["--rainbow-coral", "--rainbow-ambar", "--rainbow-lima", "--rainbow-verde", "--rainbow-cielo", "--rainbow-lavanda",
  "--rainbow-rosa", "--color-favorite", "--assistant-accent", ...ONLY_ON_SOLID];
// Los fondos opacos de la interfaz.
const SOLID = ["--color-bg", "--color-surface", "--color-surface-raised", "--color-backdrop-deep"];

function failures(pairs) {
  return pairs.filter(([, , ratio, min]) => ratio < min)
    .map(([fg, bg, ratio, min]) => `${fg} sobre ${bg}: ${ratio.toFixed(2)}:1 (pide ${min}:1)`);
}

test("G3 · contraste: cada tinta de texto se lee (AA) sobre cada fondo de la interfaz y sobre lo que flota encima", () => {
  const pairs = [];
  for (const bgName of SOLID) {
    const bg = color(bgName);
    // Una hoja o un menú (--color-glass-strong) encima: se mide en su orilla de arriba, la más clara de su degradado.
    const glass = paint(resolve("var(--color-glass-strong)"), bg);
    for (const fg of [...ON_ART, ...ONLY_ON_SOLID]) pairs.push([fg, bgName, contrast(color(fg), bg), 4.5]);
    for (const fg of ON_ART) pairs.push([fg, `una hoja (--color-glass-strong) sobre ${bgName}`, contrast(color(fg), glass), 4.5]);
    for (const fg of ICON) {
      pairs.push([fg, `${bgName} (ícono)`, contrast(color(fg), bg), 3]);
      pairs.push([fg, `una hoja sobre ${bgName} (ícono)`, contrast(color(fg), glass), 3]);
    }
  }
  // Lo de encima de lo blanco (el principal y el foco invertido). Las estrellas son íconos.
  const white = color("--color-primary");
  for (const fg of ["--color-on-primary", "--inverse-fg"]) pairs.push([fg, "--color-primary", contrast(color(fg), white), 7]);
  for (const fg of ["--on-light-live", "--on-light-warning", "--on-light-success"]) {
    pairs.push([fg, "--color-primary (foco invertido)", contrast(color(fg), white), 4.5]);
  }
  pairs.push(["--color-rating-on-light", "--color-primary (estrellas, ícono)", contrast(color("--color-rating-on-light"), white), 3]);
  // Una placa oscura sobre el arte (números, «Abierto»): el blanco encima, aun con el arte más claro detrás.
  pairs.push(["--color-text", "--color-badge-bg sobre blanco", contrast(color("--color-text"), over(color("--color-badge-bg"), [1, 1, 1, 1])), 4.5]);
  const bad = failures(pairs);
  assert.deepEqual(bad, [], `Tintas que no se leen (sube la tinta o baja el fondo en themes/orbital.css):\n${bad.join("\n")}`);
});

test("G3 · contraste: el texto se lee sobre el fondo teñido de cualquier arte (todos los tonos y saturaciones de color.js)", () => {
  const worst = new Map();
  const keep = (key, ratio, min, art, bg) => {
    if (!worst.has(key) || worst.get(key).ratio > ratio) worst.set(key, { ratio, min, art: art.name, bg: hex(bg) });
  };
  for (const art of ART) {
    const vars = artVars(art);
    const tinted = color("--color-tinted-bg", vars);
    const sheet = paint(resolve("var(--color-glass-strong)", vars), tinted);
    for (const fg of [...ON_ART, "--color-accent"]) {
      keep(`${fg} sobre --color-tinted-bg (las pantallas, el fondo y la carga)`, contrast(color(fg, vars), tinted), 4.5, art, tinted);
      keep(`${fg} sobre una hoja (--color-glass-strong) en el fondo teñido`, contrast(color(fg, vars), sheet), 4.5, art, sheet);
    }
    for (const fg of ICON) keep(`${fg} sobre --color-tinted-bg (ícono)`, contrast(color(fg, vars), sheet), 3, art, sheet);
    // El acento claro lleva letra oscura encima (la placa de «Cambiar el arte»).
    const accent = color("--color-accent", vars);
    keep("--color-on-primary sobre --color-accent", contrast(color("--color-on-primary"), accent), 4.5, art, accent);
  }
  const bad = [...worst].filter(([, w]) => w.ratio < w.min)
    .map(([key, w]) => `${key}: ${w.ratio.toFixed(2)}:1 con el arte ${w.art} (fondo ${w.bg}; pide ${w.min}:1)`);
  assert.deepEqual(bad, [], `Texto que no se lee sobre el color de algún arte (oscurece --color-tinted-bg o aclara la tinta):\n${bad.join("\n")}`);
});

// Dónde puede ir cada tinta que solo es del grafito: como texto, solo en estas piezas (sobre un fondo opaco, con su porqué);
// como ícono, dibujo o adorno, en cualquiera (3:1, medido arriba).
const SOLID_TEXT_ALLOWED = [
  [".trakt-link__placeholder", "los guiones del código, dentro de su caja de --color-bg"],
];
const ICON_SELECTOR = /(?:__|-)(?:icon|ring|arc|level|dots|light|body)\b|::before|::after|stars?__/;
test("G3 · contraste: la tinta tenue y el rojo de peligro, como texto, solo sobre el grafito opaco", () => {
  const offenders = [];
  for (const file of COMPONENT_CSS) {
    const css = stripComments(read(file));
    for (const [, selector, body] of css.matchAll(/([^{}]+)\{([^{}]*)\}/g)) {
      const ink = body.match(/(?:^|[;\s])color:\s*var\((--color-text-faint|--color-danger)\)/)?.[1];
      if (!ink) continue;
      const sel = selector.trim().replace(/\s+/g, " ");
      if (ICON_SELECTOR.test(sel) || SOLID_TEXT_ALLOWED.some(([s]) => sel.includes(s))) continue;
      const fix = ink === "--color-danger" ? "--color-danger-text" : "--color-text-faint-on-art";
      offenders.push(`${short(file)} · ${sel}: texto en ${ink}, que sobre el arte o el vidrio no llega a 4,5:1 → usa ${fix}`);
    }
  }
  assert.deepEqual(offenders, [], offenders.join("\n"));
});

// ── G5 · Sombras solo de tokens ──────────────────────────────────────────────────────────────────────────────────────────
// Como el iPhone (`.shadow(DS.Elevation.…)` o `.glow(color, …)`; testShadowsComeFromElevationOrGlow): una sombra de caja, de
// texto o un drop-shadow se arma con tokens. design-system.test.mjs ya pide que el color sea un token; aquí, además, que su
// forma (desplazamiento, desenfoque, extensión) también lo sea: --shadow-*, --edge-*, --ring-*, --glow-*, --drop-*, sin un
// número suelto en px, rem o em (el 0 no cuenta).
test("G5 · sombras: box-shadow, text-shadow y drop-shadow solo con tokens (sin desplazamientos ni desenfoques a mano)", () => {
  const offenders = [];
  for (const file of STYLE_FILES) {
    const css = stripComments(read(file));
    for (const m of css.matchAll(/(?:^|[;{\s])((?:box-shadow|text-shadow|-webkit-filter|filter)\s*:)\s*([^;}]+)/g)) {
      const [, prop, value] = m;
      if (/filter/.test(prop) && !/drop-shadow\(/.test(value)) continue;
      let rest = value, before;
      do { before = rest; rest = rest.replace(/var\(--[\w-]+(?:\s*,[^()]*(?:\([^()]*\))?[^()]*)?\)/g, "T"); } while (rest !== before);
      const loose = rest.match(/(?<![\w.#-])-?\d*\.?\d+(?:px|rem|em)\b/g);
      if (!loose) continue;
      const line = css.slice(0, m.index).split("\n").length;
      offenders.push(`${short(file)}:${line} ${prop} ${value.trim().slice(0, 90)} → ${loose.join(" ")} a mano`);
    }
  }
  assert.deepEqual(offenders, [], `Sombras a mano (usa un token de tokens.css: --ring-*, --glow-*, --drop-*, o la sombra entera):\n${offenders.join("\n")}`);
});

// ── G6 · Movimiento: sin rebote, y cerrar más rápido que abrir ───────────────────────────────────────────────────────────
// Como el iPhone (DesignRulesTests+Motion.swift: «lo que crece no choca»; grow casi no se pasa y fold, cerrar, es más corto).
/** Cuánto se pasa una curva de su destino (y se va abajo de su inicio), en fracción del recorrido. */
export function overshoot(value) {
  const bezier = value.match(/^cubic-bezier\(\s*([-\d.]+)\s*,\s*([-\d.]+)\s*,\s*([-\d.]+)\s*,\s*([-\d.]+)\s*\)$/);
  if (bezier) {
    const [, , y1, , y2] = bezier.map(Number);
    let hi = 1, lo = 0;
    for (let t = 0; t <= 1; t += .001) {
      const y = 3 * (1 - t) ** 2 * t * y1 + 3 * (1 - t) * t ** 2 * y2 + t ** 3;
      hi = Math.max(hi, y); lo = Math.min(lo, y);
    }
    return Math.max(hi - 1, -lo);
  }
  const linear = value.match(/^linear\((.*)\)$/s);
  if (linear) {
    const ys = linear[1].split(",").map((p) => parseFloat(p));
    return Math.max(Math.max(...ys) - 1, -Math.min(...ys), 0);
  }
  return 0; // ease, linear…: no se pasan
}
const EASES = [...TOKENS].filter(([name]) => name.startsWith("--ease-"));
// Las que rebasan a propósito, contadas (como el tope de excepciones: solo bajan). Cada una con su porqué y su medida tope.
const BOUNCE_ON_PURPOSE = {
  "--ease-pop": [.05, "el foco que «salta» y se asienta (Apple TV, 31 oct 2026): portadas, caras, el ícono de un aviso"],
  "--ease-spring": [.06, "lo enfocado de una casilla, una tecla o un botón crece y se asienta; con la escala de 1,08 se pasa medio píxel"],
  "--ease-snappy": [.01, "DS.Motion.snap del iPhone: el hundido de A y el empujón del foco; un rebote que no se ve (0,6 %)"],
  "--ease-brand-moon": [.05, "la luna del arranque cae con su rebote corto (0.3), como la del iPhone (DS.Splash.moon): solo al abrir Orbital"],
};
const LAYOUT = /^(height|width|max-height|max-width|min-height|min-width|margin[\w-]*|padding[\w-]*|top|left|right|bottom|inset[\w-]*|flex(-basis)?|grid-template[\w-]*|gap)$/;

test("G6 · movimiento: las curvas no se pasan de su destino (salvo las contadas a propósito, y nunca más de su tope)", () => {
  const problems = [];
  for (const [name, value] of EASES) {
    const over = overshoot(value);
    const allowed = BOUNCE_ON_PURPOSE[name];
    if (over > 1e-3 && !allowed) problems.push(`${name} se pasa ${(over * 100).toFixed(1)} % (${value.slice(0, 40)}): usa puntos de control con y entre 0 y 1`);
    if (allowed && over > allowed[0]) problems.push(`${name} se pasa ${(over * 100).toFixed(1)} %, más que su tope a propósito (${allowed[0] * 100} %)`);
    if (allowed && over <= 1e-3) problems.push(`${name} ya no rebota: quítala de BOUNCE_ON_PURPOSE`);
  }
  for (const name of Object.keys(BOUNCE_ON_PURPOSE)) if (!TOKENS.has(name)) problems.push(`${name} ya no existe: quítala de BOUNCE_ON_PURPOSE`);
  assert.deepEqual(problems, [], problems.join("\n"));
  assert.ok(Object.keys(BOUNCE_ON_PURPOSE).length <= 4, "Más curvas con rebote: usa --ease-out o --ease-smooth (sin rebote)");
});

test("G6 · movimiento: lo que crece junto a otra cosa no rebota (un rebote en el alto, el ancho o el margen empuja a las vecinas)", () => {
  const bouncy = new Set(Object.keys(BOUNCE_ON_PURPOSE));
  const offenders = [];
  for (const file of STYLE_FILES) {
    const css = stripComments(read(file));
    for (const m of css.matchAll(/(?:^|[;{\s])transition\s*:\s*([^;}]+)/g)) {
      for (const part of args(m[1])) {
        const [prop] = part.split(/\s+/);
        const ease = part.match(/var\((--ease-[\w-]+)\)/)?.[1];
        if (LAYOUT.test(prop) && bouncy.has(ease)) {
          offenders.push(`${short(file)}:${css.slice(0, m.index).split("\n").length} ${part.trim()}: «${prop}» con una curva que rebota mueve a lo de al lado → usa --ease-out`);
        }
      }
    }
  }
  assert.deepEqual(offenders, [], offenders.join("\n"));
});

const ms = (value) => {
  const v = resolve(value);
  const m = v.match(/^([\d.]+)(ms|s)$/);
  assert.ok(m, `duración que la prueba no sabe leer: ${value} → ${v}`);
  return Number(m[1]) * (m[2] === "s" ? 1000 : 1);
};

test("G6 · movimiento: cerrar dura lo mismo o menos que abrir (los pares de tokens)", () => {
  const pairs = [
    ["--duration-enter", "--duration-exit", "algo que aparece y se va"],
    ["--duration-base", "--duration-exit", "una capa que se funde (las pantallas, el velo de un panel)"],
    ["--duration-slow", "--duration-exit", "un panel lateral que entra de lado"],
    ["--duration-enter-long", "--duration-launch-out", "la pantalla de carga de un juego"],
  ];
  const bad = pairs.filter(([enter, exit]) => ms(`var(${exit})`) > ms(`var(${enter})`))
    .map(([enter, exit, what]) => `${what}: ${exit} (${ms(`var(${exit})`)} ms) dura más que ${enter} (${ms(`var(${enter})`)} ms)`);
  assert.deepEqual(bad, [], bad.join("\n"));
});

// Una pieza que se va (`--leaving`, `--returning`, `--fading`, `--closing`) no tarda más que lo que tardó en llegar: se compara con
// la regla de la misma pieza sin ese estado, en el mismo archivo (si no hay, con --duration-enter). El arranque (#boot) no cuenta:
// es la marca que viaja a la barra, lenta a propósito (§ Movimiento, «Fuera de la regla»).
test("G6 · movimiento: cada salida dura lo mismo o menos que su entrada (en el CSS de cada pieza)", () => {
  const LEAVING = /--(leaving|returning|fading|closing)\b/;
  const durations = (body) => [...body.matchAll(/(?:^|[;\s])(?:animation|transition)(?:-duration)?\s*:\s*([^;]+)/g)]
    .flatMap((m) => [...m[1].matchAll(/var\((--duration-[\w-]+)\)/g)].map((d) => [d[1], ms(`var(${d[1]})`)]))
    .filter(([name]) => name !== "--duration-none");
  const last = (sel) => sel.trim().split(/\s+|>/).filter(Boolean).at(-1);
  const problems = [];
  for (const file of STYLE_FILES) {
    const rules = [...stripComments(read(file)).matchAll(/([^{}]+)\{([^{}]*)\}/g)].map((m) => ({ sel: m[1].trim().replace(/\s+/g, " "), body: m[2] }));
    // (Sin el arranque ni las reglas de «movimiento reducido», que valen igual para la pieza que llega y la que se va.)
    for (const r of rules.filter((x) => LEAVING.test(x.sel) && !/#boot|:is\(/.test(x.sel))) {
      const out = durations(r.body);
      if (!out.length) continue;
      const [outName, outMs] = out.sort((a, b) => b[1] - a[1])[0];
      const keys = r.sel.split(",").map((p) => last(p).replace(/--(leaving|returning|fading|closing)\b/g, ""));
      const enter = rules.filter((x) => !LEAVING.test(x.sel) && x.sel.split(",").some((p) => keys.includes(last(p))))
        .flatMap((x) => durations(x.body));
      const [inName, inMs] = enter.length ? enter.sort((a, b) => b[1] - a[1])[0] : ["--duration-enter", ms("var(--duration-enter)")];
      if (outMs > inMs) problems.push(`${short(file)} · ${r.sel}: sale en ${outName} (${outMs} ms) y entra en ${inName} (${inMs} ms) → la salida, más corta (--duration-exit)`);
    }
  }
  assert.deepEqual(problems, [], problems.join("\n"));
});

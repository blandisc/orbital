// Guardián del sistema de diseño (docs/sistema-de-diseno.md). Falla si alguien:
//   · escribe a mano en el CSS de un componente un color, una duración, una capa, un tamaño de letra
//     mayúsculas espaciadas o la paleta cruda --palette-* (todo eso vive en tokens.css / themes/*.css);
//   · usa un token que no existe;
//   · crea un componente (JS o CSS) que no está en el catálogo del documento;
//   · deja clases de CSS que ningún componente usa (CSS muerto);
//   · pinta colores fijos desde JS.
// Una excepción se permite solo si la línea lleva `ds-exception: <motivo>` y el motivo está en la
// sección «Excepciones» del documento.
import assert from "node:assert/strict";
import { readdirSync, readFileSync } from "node:fs";
import { dirname, join, resolve } from "node:path";
import test from "node:test";
import { fileURLToPath } from "node:url";

const ROOT = fileURLToPath(new URL("../../", import.meta.url));
const WEB = join(ROOT, "orbital", "web");
const STYLES = join(WEB, "styles");
const read = (path) => readFileSync(path, "utf8").replaceAll("\r\n", "\n");
const list = (dir, ext) => readdirSync(dir).filter((f) => f.endsWith(ext)).sort();

const DOC = read(join(ROOT, "docs", "sistema-de-diseno.md"));
const TOKEN_FILES = [join(STYLES, "tokens.css"), ...list(join(STYLES, "themes"), ".css").map((f) => join(STYLES, "themes", f))];
const COMPONENT_CSS = list(join(STYLES, "components"), ".css").map((f) => join(STYLES, "components", f));
const STYLE_FILES = [join(STYLES, "base.css"), ...COMPONENT_CSS];
const JS_FILES = ["components", "core", "app"].flatMap((dir) => {
  try { return list(join(WEB, "js", dir), ".js").map((f) => join(WEB, "js", dir, f)); } catch { return []; }
}).concat(join(WEB, "js", "main.js"));

const stripComments = (line) => line.replace(/\/\*.*?\*\//g, "");
const exceptionOf = (line) => line.match(/ds-exception:\s*([^*]+?)\s*\*\//)?.[1];

// Una parada de una animación (`from {`, `50% {`, una @keyframes en una línea).
const KEYFRAME = /@keyframes|(?:^|[\s{};])(?:from|to|\d+%)\s*\{/;

/** Valores que deben ser tokens. */
const RULES = [
  ["color", /#[0-9a-fA-F]{3,8}\b|\brgba?\(|\bhsla?\(|(?<![-\w])(white|black)(?![-\w])/],
  ["tiempo", /(?<![\w.-])\d*\.?\d+m?s\b/],
  ["capa", /z-index:\s*-?\d/],
  // Ronda 1 (D1, 11 dic 2026): un tamaño de letra es una receta (--type-*), no un token propio ni una cuenta (antes pasaba
  // --title-name-tv: calc(var(--type-display) * 1.5), un tamaño fuera de la escala).
  ["letra", /font-size:(?!\s*(?:var\(--type-|var\(--caption-size,\s*var\(--type-|min\(var\(--type-|inherit|100%|var\(--root-size\)|calc\(var\(--card-height\) \* var\(--rank-figure\)\)))/], // la cifra del Top 10 mide lo que su póster
  ["escala de letra directa", /var\(--text-(?:2xs|xs|sm|md|lg|xl|2xl|3xl|display)\)/], // un componente usa la receta --type-* (TB-03: quedan 2xs, sm, lg, xl, 2xl y 3xl)
  ["interlineado", /line-height:\s*[\d.]/],
  ["trazo", /stroke-width:\s*[\d.]/], // --stroke-*
  ["espaciado de letras", /letter-spacing:\s*-?[\d.]/],
  ["mayúsculas", /text-transform:\s*uppercase/],
  // La paleta cruda es del tema: un componente usa el nombre semántico (--color-…, --gradient-…).
  ["paleta", /var\(--palette-/],
  // Una opacidad de estado dice qué es (--opacity-*); 0 y 1 no son grados. Dentro de @keyframes es movimiento: se deja.
  ["opacidad", /opacity:\s*0?\.\d/, KEYFRAME],
  ["radio", /border-radius:[^;]*?(?<![\w-])\d*\.?\d+(px|rem|em)\b/], // --radius-*
  ["borde fino", /inset 0 0 0 1px var\(--color-hairline/], // --edge-hairline / --edge-strong
  // A5 (6 dic 2026): cuánto crece lo enfocado es un token por tamaño de pieza (--focus-scale-sm/md/lg), no un número por pantalla.
  ["escala del foco", /--[\w-]*focus-scale:\s*[\d.]/],
  // SD1-A (26 nov 2026): los espacios entre piezas son --space-*. En `em` quedan libres (ajuste óptico de la letra); 0 no cuenta.
  ["espacio", /(?:^|[;{\s])(?:padding|margin|gap|inset|top|left|right|bottom|row-gap|column-gap)[\w-]*:[^;]*?(?<![\w.-])\d*\.?\d*[1-9]\d*(?:px|rem)\b/, KEYFRAME],
];

test("CSS de componentes: colores, tiempos, capas, letra, opacidad, radios y bordes siempre con tokens", () => {
  const problems = [];
  for (const file of STYLE_FILES) {
    read(file).split("\n").forEach((line, i) => {
      const code = stripComments(line);
      for (const [kind, rx, skip] of RULES) {
        if (!rx.test(code) || skip?.test(code)) continue;
        const why = exceptionOf(line);
        if (why && DOC.includes(why)) continue;
        problems.push(`${file.slice(WEB.length + 1)}:${i + 1} [${kind}] ${line.trim().slice(0, 110)}${why ? "  ← excepción sin documentar" : ""}`);
      }
    });
  }
  assert.deepEqual(problems, [], `Valores sueltos (usa un token o documenta la excepción):\n${problems.join("\n")}`);
});

test("cada token que se usa existe", () => {
  const css = [...TOKEN_FILES, ...STYLE_FILES].map(read).join("\n");
  const js = JS_FILES.map(read).join("\n");
  const defined = new Set([...css.matchAll(/(--[\w-]+)\s*:/g)].map((m) => m[1]));
  // Los que pone JavaScript (h(..., { style: { "--glow": … } }) o setProperty("--x", …)).
  for (const m of js.matchAll(/["'`](--[\w-]+)["'`]/g)) defined.add(m[1]);
  const used = new Set([...css.matchAll(/var\((--[\w-]+)/g), ...js.matchAll(/var\((--[\w-]+)/g)].map((m) => m[1]));
  // `var(--system-${consola})`: el prefijo se arma en JS; cada --system-* está en el tema.
  const missing = [...used].filter((name) => !name.endsWith("-") && !defined.has(name)).sort();
  assert.deepEqual(missing, [], `Tokens que no existen: ${missing.join(", ")}`);
});

test("todo componente está en el catálogo del sistema de diseño", () => {
  const components = list(join(WEB, "js", "components"), ".js").map((f) => f.replace(/\.js$/, ""));
  const styles = COMPONENT_CSS.map((f) => f.split(/[\\/]/).pop().replace(/\.css$/, ""));
  const missing = [...new Set([...components, ...styles])].filter((name) => !DOC.includes(`\`${name}\``)).sort();
  assert.deepEqual(missing, [], `Componentes sin documentar en docs/sistema-de-diseno.md (agrégalos al catálogo): ${missing.join(", ")}`);
});

// Los módulos que de verdad cargan: los que se alcanzan desde js/main.js siguiendo sus import (C4, ronda 2: ArtFrame seguía
// en el disco, sin que nadie lo llamara, y su CSS contaba como usado porque la clase aparecía en su propio archivo).
function reachableJs() {
  const seen = new Set();
  const visit = (file) => {
    if (seen.has(file)) return;
    seen.add(file);
    const src = read(file);
    for (const m of src.matchAll(/(?:import|export)\s[^;]*?from\s*["'](\.[^"']+)["']|import\(\s*["'](\.[^"']+)["']\s*\)|import\s*["'](\.[^"']+)["']/g)) {
      visit(resolve(dirname(file), m[1] || m[2] || m[3]));
    }
  };
  visit(resolve(WEB, "js", "main.js"));
  return seen;
}

test("todo componente del catálogo lo carga main.js (una pieza que nadie importa es código muerto)", () => {
  const reached = reachableJs();
  const orphans = JS_FILES.map((f) => resolve(f)).filter((f) => /[\\/]components[\\/]/.test(f) && !reached.has(f))
    .map((f) => f.slice(WEB.length + 1));
  assert.deepEqual(orphans, [], `Módulos que nadie importa (bórralos con su CSS y sus tokens): ${orphans.join(", ")}`);
});

test("sin CSS muerto: cada clase de un componente la usa algún JavaScript (o index.html)", () => {
  // index.html trae el DOM del arranque (#boot): sus clases las usa el HTML, no un componente. Solo cuenta el JavaScript que
  // se carga (reachableJs): una clase que solo nombra un módulo huérfano está muerta.
  const js = [...[...reachableJs()].map(read), read(join(WEB, "index.html"))].join("\n");
  const problems = [];
  for (const file of COMPONENT_CSS) {
    const classes = new Set([...stripCssComments(read(file)).matchAll(/\.([a-z][\w-]*__?[\w-]*|[a-z][\w]*--[\w-]+)/g)].map((m) => m[1]));
    for (const cls of classes) {
      if (js.includes(cls)) continue;
      const [base, mod] = cls.split(/--(.+)/);
      // Clases armadas en JS: `${name}--logo`, `home__cards--${n}`, ["tile--wide", …].
      if (mod !== undefined && js.includes(base) && (js.includes(`--${mod}`) || js.includes(`${base}--\${`))) continue;
      problems.push(`${file.slice(WEB.length + 1)}: .${cls}`);
    }
  }
  assert.deepEqual(problems, [], `Clases que ningún componente usa (bórralas):\n${problems.join("\n")}`);
});

test("JavaScript no pinta colores fijos (salvo excepciones documentadas)", () => {
  const problems = [];
  for (const file of JS_FILES) {
    read(file).split("\n").forEach((line, i) => {
      if (!/["'`][^"'`]*(#[0-9a-fA-F]{6}\b|\brgba?\(\d)/.test(line)) return;
      const why = line.match(/ds-exception:\s*(.+?)\s*(\*\/|$)/)?.[1];
      if (why && DOC.includes(why)) return;
      problems.push(`${file.slice(WEB.length + 1)}:${i + 1} ${line.trim().slice(0, 110)}`);
    });
  }
  assert.deepEqual(problems, [], `Colores fijos en JS:\n${problems.join("\n")}`);
});

test("JavaScript no pone mayúsculas a un texto entero (salvo logotipos documentados)", () => {
  // «Sin mayúsculas espaciadas» (docs/sistema-de-diseno.md · Texto): un logotipo en mayúsculas es una excepción con su motivo.
  // Una letra suelta (la inicial de una frase, las iniciales de una persona, una tecla) no es un texto entero.
  const problems = [];
  for (const file of JS_FILES) {
    read(file).split("\n").forEach((line, i) => {
      const whole = /toLocaleUpperCase\(/.test(line) || (/\.toUpperCase\(\)/.test(line) && !/\[0\]|charAt\(0\)|\bkey\b|\bk\.toUpperCase/.test(line));
      if (!whole) return;
      const why = line.match(/ds-exception:\s*(.+?)\s*(\*\/|$)/)?.[1];
      if (why && DOC.includes(why)) return;
      problems.push(`${file.slice(WEB.length + 1)}:${i + 1} ${line.trim().slice(0, 110)}`);
    });
  }
  assert.deepEqual(problems, [], `Mayúsculas en JS (documenta la excepción):\n${problems.join("\n")}`);
});

test("movimiento: ni el JS ni el CSS escriben a mano tiempos o curvas", () => {
  // Web Animations (`.animate(…, { duration: 620 })`) no pasa por el CSS: sus tiempos y curvas salen de los tokens (core/motion.js · flight).
  const problems = [];
  for (const file of JS_FILES) {
    read(file).split("\n").forEach((line, i) => {
      if (/\b(duration|delay)\s*:\s*\d|cubic-bezier\(/.test(line)) problems.push(`${file.slice(WEB.length + 1)}:${i + 1} ${line.trim().slice(0, 110)}`);
    });
  }
  for (const file of STYLE_FILES) {
    read(file).split("\n").forEach((line, i) => {
      const code = stripComments(line);
      if (/(?:^|[\s:,(])ease(?:-in-out|-in|-out)?(?=[\s;,)]|$)|cubic-bezier\(/.test(code) && !/var\(--ease/.test(code.replace(/--ease[\w-]*:/g, ""))) {
        problems.push(`${file.slice(WEB.length + 1)}:${i + 1} ${line.trim().slice(0, 110)}`);
      }
    });
  }
  assert.deepEqual(problems, [], `Tiempos o curvas a mano (usa --duration-* y --ease-*):\n${problems.join("\n")}`);
});

function stripCssComments(text) {
  return text.replace(/\/\*[\s\S]*?\*\//g, "");
}

test("sin tokens muertos: cada token definido se usa en algún lado", () => {
  const tokenCss = TOKEN_FILES.map(read).join("\n");
  const everything = [...TOKEN_FILES, ...STYLE_FILES, ...JS_FILES].map(read).join("\n");
  const defined = [...new Set([...tokenCss.matchAll(/^\s*(--[\w-]+)\s*:/gm)].map((m) => m[1]))];
  // --palette-*: la paleta cruda también la usa el reproductor (palette.json); --system-*: por nombre en JS.
  const unused = defined.filter((name) => !/^--(palette|system)-/.test(name)
    && !everything.includes(`var(${name})`) && !everything.includes(`var(${name},`)
    && !everything.includes(`"${name}"`) && !everything.includes(`'${name}'`)).sort();
  assert.deepEqual(unused, [], `Tokens que nadie usa (bórralos o úsalos): ${unused.join(", ")}`);
});

test("el mando solo se pide en core/pads.js (pedirlo una vez deja a Edge leyéndolo sin parar)", () => {
  // docs/sistema-de-diseno.md § 5: desde la ventana no se puede soltar; desde el marco de pads.js, sí (Orbital quieta).
  const offenders = JS_FILES.filter((file) => !file.endsWith(join("core", "pads.js")))
    .flatMap((file) => read(file).split("\n").map((line, i) => [file, i, line]))
    .filter(([, , line]) => /navigator\.getGamepads|["']gamepad(dis)?connected["']/.test(line.replace(/\/\/.*$/, "")))
    .map(([file, i, line]) => `${file.slice(WEB.length + 1)}:${i + 1} ${line.trim().slice(0, 100)}`);
  assert.deepEqual(offenders, [], `Usa core/pads.js (pads(), onConnected()):\n${offenders.join("\n")}`);
});

// El lenguaje de la TV (Apple TV, 31 oct 2026; docs/sistema-de-diseno.md § «Lenguaje de la TV»).
const cssLines = () => COMPONENT_CSS.flatMap((file) => stripCssComments(read(file)).split("\n").map((line, i) => [file, i, line]));
const where = ([file, i, line]) => `${file.slice(WEB.length + 1)}:${i + 1} ${line.trim().slice(0, 110)}`;

test("vidrio: lo que flota se desenfoca con la receta (--filter-glass), nunca con un blur a mano", () => {
  const offenders = cssLines().filter(([, , line]) => /backdrop-filter\s*:/.test(line) && !/backdrop-filter:\s*(var\(--filter-glass\)|none)/.test(line));
  assert.deepEqual(offenders.map(where), [], "Usa background: var(--color-glass); box-shadow: var(--edge-glass); backdrop-filter: var(--filter-glass)");
});

// Vidrio riguroso (Fernando, 1 nov 2026: «que sea riguroso de los elementos de vidrio»). Tres papeles: un control (lo que se
// toca o se enfoca) es vidrio con su filo; lo que flota encima de todo (paneles, avisos, hojas) es vidrio fuerte; el contenido
// (portadas, fotos, tarjetas) y los esqueletos de carga no. El relleno gris de antes (--color-fill) solo queda en los esqueletos.
const cssRules = () => COMPONENT_CSS.flatMap((file) => [...stripCssComments(read(file)).matchAll(/([^{}]+)\{([^{}]*)\}/g)]
  .map((m) => ({ file: file.slice(WEB.length + 1), sel: m[1].trim().replace(/\s+/g, " "), body: m[2] })));
const rule = (r) => `${r.file} ${r.sel.slice(0, 90)}`;

// Las recetas de texto (las del iPhone, DS.TextRecipe): una pieza usa el tamaño y el grosor de la misma receta, siempre juntos.
// Torcer una receta con otro grosor es otra receta (como hizo el iPhone con label, labelLarge, badge…): no se vale a mano.
test("recetas de texto: cada tamaño va con el grosor de su misma receta (y los números de «data» y «stat», tabulares)", () => {
  const offenders = [];
  for (const r of cssRules()) {
    const size = r.body.match(/font-size:\s*var\(--type-([a-z-]+)\)/)?.[1];
    const short = r.body.match(/font:\s*var\(--type-([a-z-]+)-weight\)\s+var\(--type-([a-z-]+)\)/);
    if (short && short[1] !== short[2]) offenders.push(`${rule(r)}: font con dos recetas`);
    if (/font:\s*var\(--weight-/.test(r.body)) offenders.push(`${rule(r)}: font con un grosor suelto (usa --type-<receta>-weight)`);
    if (!size) continue;
    const weight = r.body.match(/font-weight:\s*var\(--([a-z-]+)\)/)?.[1];
    if (weight !== `type-${size}-weight`) offenders.push(`${rule(r)}: --type-${size} con ${weight ? `--${weight}` : "el grosor heredado"}`);
    if ((size === "data" || size === "stat") && !/tabular-nums/.test(r.body)) offenders.push(`${rule(r)}: --type-${size} sin tabular-nums`);
  }
  assert.deepEqual(offenders, [], "font-size: var(--type-X); font-weight: var(--type-X-weight)");
});

// Tipografía de cerca (2 nov 2026): las recetas con aire propio entre letras (--type-X-tracking: lo grande se aprieta, lo chico
// se abre) lo llevan siempre; una pieza puede pedir otro (la cifra del Top 10, un código), pero nunca quedarse sin ninguno.
test("recetas de texto: las que tienen su aire entre letras lo llevan", () => {
  const tracked = [...read(TOKEN_FILES[0]).matchAll(/--type-([a-z-]+)-tracking:/g)].map((m) => m[1]);
  assert.ok(tracked.length >= 8, `recetas con aire propio: ${tracked.join(", ")}`);
  const offenders = [];
  for (const r of cssRules()) {
    const size = r.body.match(/font-size:\s*(?:min\([^;]*?)?var\(--type-([a-z-]+)\)/)?.[1];
    if (tracked.includes(size) && !/letter-spacing:/.test(r.body)) offenders.push(`${rule(r)}: --type-${size} sin letter-spacing (var(--type-${size}-tracking))`);
  }
  assert.deepEqual(offenders, [], "Recetas sin su aire entre letras");
});

test("vidrio: ningún control se pinta con el gris de antes (--color-fill), solo los esqueletos de carga", () => {
  const offenders = cssRules().filter((r) => /background[^;]*var\(--color-fill(-hover)?\)/.test(r.body) && !/skeleton|search__ghost|shimmer/.test(r.sel));
  assert.deepEqual(offenders.map(rule), [], "Un control: background: var(--color-glass) y su filo (--edge-glass, --edge-glass-hairline)");
});

test("vidrio: lo que flota encima de todo (con --shadow-overlay) es vidrio fuerte", () => {
  // El arte (la portada que se abre) es contenido, no vidrio.
  const offenders = cssRules().filter((r) => r.body.includes("var(--shadow-overlay)") && /background\s*:/.test(r.body) && !/cover|poster|__art/.test(r.sel)
    && !/var\(--color-glass-strong\)/.test(r.body));
  assert.deepEqual(offenders.map(rule), [], "background: var(--color-glass-strong); box-shadow: var(--edge-glass), var(--shadow-overlay); backdrop-filter: var(--filter-glass)");
});

test("vidrio: cada control de vidrio lleva su filo (un vidrio sin filo es un gris más)", () => {
  // Las filas dentro de un panel de vidrio, los :hover, los modificadores y lo enfocado (su regla de siempre ya trae el filo, o
  // el foco lo cambia por su sombra) no llevan uno propio.
  const inside = /:hover|--focused|is-focused|sheet__item|filter__row|status-bar__brand|assistant|\w--(go|on)\b/;
  const offenders = cssRules().filter((r) => /background\s*:\s*var\(--color-glass(-hover|-selected)?\)/.test(r.body)
    && !/box-shadow[^;]*var\(--edge-glass/.test(r.body) && !inside.test(r.sel));
  assert.deepEqual(offenders.map(rule), [], "box-shadow: var(--edge-glass) (flota) o var(--edge-glass-hairline) (dentro de una fila o un panel)");
});

test("el foco se levanta: ningún componente dibuja un anillo con --color-focus (solo :focus-visible en base.css)", () => {
  const offenders = cssLines().filter(([, , line]) => line.includes("var(--color-focus)"));
  assert.deepEqual(offenders.map(where), [], "Enfocado: crece y flota con var(--focus-lift); en una fila o una tecla, el foco invertido");
});

test("«Jugar» y los principales van en blanco: nada pinta un botón principal con el color del arte", () => {
  const button = stripCssComments(read(join(STYLES, "components", "button.css")));
  assert.match(button, /\.button--primary\s*\{[^}]*background:\s*var\(--color-primary\)/);
  const offenders = cssLines().filter(([, , line]) => /primary|play/.test(line) && /background[^;]*--art-accent/.test(line));
  assert.deepEqual(offenders.map(where), []);
});

// Ritmo (Fernando, 5 nov 2026): una esquina chica, una de tarjeta y la cápsula; nada más.
test("ritmo: los radios de la escala solo valen .5rem, 1rem o la cápsula", () => {
  const css = read(join(STYLES, "tokens.css"));
  const radii = [...css.matchAll(/--radius-[\w-]+:\s*([^;]+);/g)].map((m) => m[1].trim()).filter((v) => !v.startsWith("calc") && !v.startsWith("var"));
  assert.ok(radii.length > 0);
  for (const value of radii) assert.ok([".5rem", "1rem", "999px"].includes(value), `radio fuera del ritmo: ${value}`);
});

// R2 (11 nov 2026): la etiqueta de arriba es una sola receta (`Eyebrow` + `.eyebrow`, ui.js/ui.css): turquesa y solo un porqué.
// Ninguna otra regla con «eyebrow» o «reason» en su nombre le cambia el color o la letra (solo la coloca), nadie más pinta
// con --color-reason, y ningún componente arma una etiqueta así a mano (sin Eyebrow, que deja fuera los datos).
test("la etiqueta de arriba (eyebrow) es una sola receta: turquesa, sin otros colores y solo con Eyebrow()", () => {
  const problems = [];
  for (const file of COMPONENT_CSS) {
    const css = read(file).replace(/\r\n/g, "\n").replace(/\/\*[\s\S]*?\*\//g, "");
    for (const [, selector, body] of css.matchAll(/([^{}]+)\{([^{}]*)\}/g)) {
      const sel = selector.trim();
      const isTheOne = /(^|,)\s*\.eyebrow\s*(,|$)/.test(sel);
      if (/color-reason/.test(body) && !isTheOne) problems.push(`${file.split(/[\\/]/).pop()}: ${sel} pinta con --color-reason`);
      if (!isTheOne && /(eyebrow|__reason)/.test(sel) && /(^|;)\s*(color|font-size|font-weight)\s*:/.test(body)) {
        problems.push(`${file.split(/[\\/]/).pop()}: ${sel} cambia el color o la letra de la etiqueta de arriba`);
      }
    }
  }
  for (const file of JS_FILES) {
    read(file).replace(/\r\n/g, "\n").split("\n").forEach((line, i) => {
      if (/h\(\s*"[a-z0-9]+"\s*,\s*\{\s*class:\s*(\[[^\]]*|"[^"]*)(eyebrow|__reason)/.test(line) && !/"hero__eyebrow"/.test(line)) {
        problems.push(`${file.split(/[\\/]/).pop()}:${i + 1}: arma la etiqueta de arriba a mano (usa Eyebrow)`);
      }
    });
  }
  assert.deepEqual(problems, []);
});

// D2-B (20 nov 2026) y OT-2: la negrita es solo del título más grande (las recetas `hero` y `display`). Desde TB-06 (24 nov
// 2026, sistema base B5) las placas y las cifras (`badge`, `stat`), la marca de una plataforma y la nota de la ficha van en
// seminegrita en la TV (el iPhone sigue igual hasta que Fernando lo vea allá). Ninguna pieza pone negrita a mano: lo que antes se marcaba en negrita (el botón «Jugar», la pestaña
// elegida, el nombre enfocado de una fila, la tecla «Buscar», un <strong> dentro de un texto) va en seminegrita. Las únicas
// negritas sueltas son cifras o marcas que no tienen receta, con su selector aquí y su porqué en el comentario de la línea.
const BOLD_RECIPES = /var\(--type-(hero|display)-weight\)/;
const BOLD_ALLOWED = [
  [/\.card-ranked__number\b/, "la cifra enorme del Top 10: lo más grande de su fila"],
];
test("negrita (D2-B, TB-06): solo las recetas del título más grande y la cifra del Top 10", () => {
  const offenders = [];
  for (const r of cssRules()) {
    for (const [, value] of r.body.matchAll(/font-weight:\s*([^;]+)/g)) {
      const v = value.trim();
      if (BOLD_RECIPES.test(v)) continue;
      const bold = /var\(--weight-(bold|heavy)\)|\b(bold|bolder|[7-9]00)\b/.test(v);
      if (bold && !BOLD_ALLOWED.some(([sel]) => sel.test(r.sel))) offenders.push(`${rule(r)}: font-weight ${v}`);
    }
    const short = r.body.match(/(?:^|;)\s*font:\s*([^;]+)/)?.[1] || "";
    if (short && !BOLD_RECIPES.test(short) && /var\(--weight-(bold|heavy)\)|\b(bold|bolder|[7-9]00)\b/.test(short)) offenders.push(`${rule(r)}: font ${short}`);
  }
  assert.deepEqual(offenders, [], "Usa --weight-semibold o el grosor de su receta (--type-<receta>-weight); la negrita es de hero y display");
  // Y las recetas en negrita son esas dos (las demás, seminegrita o normal).
  const bold = [...read(TOKEN_FILES[0]).matchAll(/--type-([a-z-]+)-weight:\s*var\(--weight-(bold|heavy)\)/g)].map((m) => m[1]).sort();
  assert.deepEqual(bold, ["display", "hero"]);
});

// OT-8 (20 nov 2026): un token se define una sola vez por archivo (--icon-xl estaba dos veces, con 1,75 y 1,8 rem, y valía el
// segundo sin que nadie lo viera).
test("cada token se define una sola vez en su archivo", () => {
  const problems = [];
  for (const file of TOKEN_FILES) {
    const seen = new Map();
    stripCssComments(read(file)).split("\n").forEach((line, i) => {
      // Solo lo de :root (sin sangría extra de un @media o de un tema dentro de otra regla).
      const m = line.match(/^ {2}(--[\w-]+)\s*:/);
      if (!m) return;
      if (seen.has(m[1])) problems.push(`${file.slice(WEB.length + 1)}: ${m[1]} en las líneas ${seen.get(m[1])} y ${i + 1}`);
      else seen.set(m[1], i + 1);
    });
  }
  assert.deepEqual(problems, []);
});

// OT-8: con el mouse, las cápsulas (40 px) y el segmentado (32 px) se tocan en --touch-target (~44 px) sin verse distintos.
test("las cápsulas y el segmentado se tocan en al menos --touch-target (con mouse, sin cambiar cómo se ven)", () => {
  const ui = stripCssComments(read(join(STYLES, "components", "ui.css")));
  for (const piece of ["pill", "segmented__item"]) {
    const hit = ui.match(new RegExp(`\\.${piece}::before[^{]*\\{([^}]*)\\}`))?.[1] || ui.match(new RegExp(`[,\\s]\\.${piece}::before\\s*\\{([^}]*)\\}`))?.[1] || "";
    assert.match(hit, /height:\s*max\(100%,\s*var\(--touch-target\)\)/, `.${piece}: su zona de toque crece hasta --touch-target`);
    assert.match(hit, /content:\s*""/, `.${piece}: la zona es una capa invisible (sin fondo ni borde)`);
    assert.doesNotMatch(hit, /background|box-shadow|border/, `.${piece}: la zona no se ve`);
  }
  const tokens = read(TOKEN_FILES[0]);
  const rem = (name) => Number(tokens.match(new RegExp(`${name}:\\s*([\\d.]+)rem`))?.[1]);
  assert.ok(rem("--touch-target") * 16 >= 44, "--touch-target mide al menos 44 px");
  assert.ok(rem("--pill-height") < rem("--touch-target"), "por eso la cápsula necesita su zona más alta");
});

// OT-6 (20 nov 2026): el ámbar de aviso solo es de los avisos. Las estrellas y los favoritos tienen su propio token (no se
// definen con --color-warning) y «Listo» (el tono `good`) se ve verde, como el iPhone (DS.success).
test("colores de estado: el ámbar es de los avisos; las estrellas, los favoritos y «Listo» tienen el suyo", () => {
  const theme = read(join(STYLES, "themes", "orbital.css"));
  for (const name of ["--color-rating", "--color-favorite"]) {
    const value = theme.match(new RegExp(`${name}:\\s*([^;]+);`))?.[1] || "";
    assert.ok(value && !/--color-warning/.test(value), `${name} tiene su propio valor (no el de los avisos): ${value}`);
  }
  const offenders = cssRules().filter((r) => /var\(--color-warning\)/.test(r.body) && /star|rating|favorite|good|ok\b|success|date/.test(r.sel));
  assert.deepEqual(offenders.map(rule), [], "Estrellas: --color-rating; favoritos: --color-favorite; «Listo»: --color-success");
  const ui = stripCssComments(read(join(STYLES, "components", "ui.css")));
  assert.match(ui, /\.chip--good\s*\{[^}]*color:\s*var\(--color-success\)/, "«Listo», «Descargado», «Al instante»: verde");
});

test("negrita (D2-B): la del navegador (<strong>, <b>, <h1>…<h3>) no se cuela", () => {
  const base = stripCssComments(read(join(STYLES, "base.css")));
  assert.match(base, /strong, b, h1, h2, h3\s*\{\s*font-weight:\s*var\(--weight-semibold\);?\s*\}/);
});

// Excepciones contadas (3 dic 2026, auditoría de toda la app): solo bajan. Una pieza nueva usa una receta o un token; si de
// verdad no cabe, primero se quita una excepción vieja. Al quitar, baja el tope (nunca sube sin el OK de Fernando). El iPhone
// tiene el suyo en DesignRulesTests+ExceptionBudget.swift.
const WEB_EXCEPTION_BUDGET = 11;
test("las excepciones al sistema son contadas y solo bajan", () => {
  const walk = (dir) => readdirSync(dir, { withFileTypes: true }).flatMap((e) =>
    e.isDirectory() ? walk(join(dir, e.name)) : /\.(js|css|html)$/.test(e.name) ? [join(dir, e.name)] : []);
  const count = walk(WEB).reduce((n, f) => n + read(f).split("\n").filter((l) => l.includes("ds-exception")).length, 0);
  assert.ok(count <= WEB_EXCEPTION_BUDGET, `Más excepciones al sistema (${count} > ${WEB_EXCEPTION_BUDGET}): usa una receta o un token`);
  assert.equal(count, WEB_EXCEPTION_BUDGET, `Quitaste excepciones: baja WEB_EXCEPTION_BUDGET a ${count}`);
});

// Aire parejo (Fernando, 11 nov 2026, en el iPhone: «"Guardar / Viendo" como que tiene muy poco espacio abajo… establecer una
// regla para que ya no vuelva a pasar»; la TV, 4 dic 2026): todo contenedor con fondo (botón, tecla, cápsula, tarjeta, hoja)
// tiene el mismo aire arriba y abajo de su contenido. Quedan fuera las pantallas que reservan abajo el pie de botones
// (`--hints-room`), los degradados que oscurecen el arte (un velo, no una caja) y los ajustes ópticos de la letra en `em`.
test("aire parejo: todo contenedor con fondo tiene el mismo aire arriba y abajo", () => {
  const split = (value) => { // por espacios, sin partir lo de dentro de un calc(…)
    const parts = [""]; let depth = 0;
    for (const ch of value.trim()) {
      if (ch === "(") depth++; else if (ch === ")") depth--;
      if (/\s/.test(ch) && depth === 0) { if (parts.at(-1)) parts.push(""); } else parts[parts.length - 1] += ch;
    }
    return parts;
  };
  const problems = [];
  for (const file of COMPONENT_CSS) {
    const css = read(file).replace(/\/\*[\s\S]*?\*\//g, "");
    for (const [, selector, body] of css.matchAll(/([^{}]+)\{([^{}]*)\}/g)) {
      const background = body.match(/(?:^|[;\s])background(?:-color)?\s*:\s*([^;]+)/)?.[1]?.trim();
      if (!background || /^(none|transparent)$/.test(background) || /gradient/.test(background)) continue;
      let top, bottom;
      for (const [, prop, raw] of body.matchAll(/(?:^|[;\s])(padding(?:-top|-bottom|-block)?)\s*:\s*([^;]+)/g)) {
        const parts = split(raw);
        if (prop === "padding") { top = parts[0]; bottom = parts[2] ?? parts[0]; }
        else if (prop === "padding-block") { top = parts[0]; bottom = parts[1] ?? parts[0]; }
        else if (prop === "padding-top") top = raw.trim();
        else bottom = raw.trim();
      }
      if (top === undefined && bottom === undefined) continue;
      if (/--hints-room/.test(bottom || "")) continue; // una pantalla: abajo va el pie de botones
      const optical = (v) => v === undefined || v === "0" || /^[\d.]+em$/.test(v);
      if ((top ?? "0") === (bottom ?? "0") || (optical(top) && optical(bottom))) continue;
      problems.push(`${file.split(/[\/]/).pop()} · ${selector.trim().replace(/\s+/g, " ")}: arriba ${top ?? "0"}, abajo ${bottom ?? "0"}`);
    }
  }
  assert.deepEqual(problems, [], "un contenedor con fondo lleva el mismo aire arriba y abajo (docs/sistema-de-diseno.md · Aire parejo)");
});

// Receta «Cápsula» (docs/sistema-de-diseno.md § «Recetas»): botón, píldora, GlassSwitch y Segmented van en cápsula.
test("cápsula: el botón, la píldora, el selector de vidrio y el segmentado llevan --radius-pill", () => {
  const ui = stripCssComments(read(join(STYLES, "components", "ui.css")));
  const button = stripCssComments(read(join(STYLES, "components", "button.css")));
  const body = (css, sel) => css.match(new RegExp(`(?:^|\\n)${sel.replace(".", "\\.")}\\s*\\{([^}]*)\\}`))?.[1] ?? "";
  const problems = [[button, ".button"], [ui, ".pill"], [ui, ".glass-switch"], [ui, ".segmented"]]
    .filter(([css, sel]) => !/border-radius:\s*var\(--radius-pill\)/.test(body(css, sel))).map(([, sel]) => sel);
  assert.deepEqual(problems, [], "border-radius: var(--radius-pill)");
});

// M2 (6 dic 2026): lo primero de una fila empieza en el margen (la portada de la ficha y la primera pestaña de texto).
test("lo primero de una fila empieza en el margen: la fila de la ficha y la primera pestaña de texto", () => {
  const ui = stripCssComments(read(join(STYLES, "components", "ui.css")));
  const title = stripCssComments(read(join(STYLES, "components", "title.css")));
  assert.match(ui, /\.pill--tab:first-child\s*\{\s*margin-inline-start:\s*calc\(-1 \* var\(--space-2\)\)/, "la primera pestaña recupera su relleno");
  assert.match(title, /\.title__more-row\s*\{[^}]*padding:[^;]*var\(--page-gutter\);\s*margin:\s*0 calc\(-1 \* var\(--page-gutter\)\)/,
    "la fila de la ficha empieza en el margen de la página (sin --space-2 de más a la izquierda)");
});

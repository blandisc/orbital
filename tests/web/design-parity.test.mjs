// Una sola experiencia: la TV y el iPhone usan los mismos valores (design/tokens.json) y dicen lo mismo
// (design/vocabulario.json). Si alguien cambia un valor o un texto en un solo lado, esto falla en CI (el iPhone no
// compila en CI, así que su lado se lee del código Swift). Ver docs/producto/propuesta-una-sola-experiencia.md.
import assert from "node:assert/strict";
import { readdirSync, readFileSync, statSync } from "node:fs";
import { join } from "node:path";
import test from "node:test";
import { fileURLToPath } from "node:url";

const ROOT = fileURLToPath(new URL("../../", import.meta.url));
const read = (...parts) => readFileSync(join(ROOT, ...parts), "utf8").replace(/\r\n/g, "\n");
const TOKENS = JSON.parse(read("design", "tokens.json"));
const VOCAB = JSON.parse(read("design", "vocabulario.json"));
const PALETTE_JSON = JSON.parse(read("orbital", "web", "styles", "palette.json"));
const SWIFT_TOKENS = read("ios", "OrbitalCore", "Sources", "OrbitalCore", "DesignTokens.swift");
// Solo las recetas (`enum TextRecipe`): el archivo tiene otros `case .display`.
const SWIFT_DS = read("ios", "App", "Sources", "Design", "Tokens.swift").split("enum TextRecipe")[1]?.split("MARK:")[0] ?? "";
const entries = (obj) => Object.entries(obj).filter(([k]) => k !== "_");

// --- La TV: cada variable de tokens.css y del tema, con var(--palette-…) ya resuelto -----------------------------
const css = [read("orbital", "web", "styles", "tokens.css"), read("orbital", "web", "styles", "themes", "orbital.css")]
  .join("\n").replace(/\/\*[\s\S]*?\*\//g, "");
const tv = Object.fromEntries([...css.matchAll(/(--[\w-]+)\s*:\s*([^;]+);/g)].map((m) => [m[1], m[2].trim()]));
const tvValue = (name) => {
  assert.ok(name in tv, `la TV no define ${name}`);
  return tv[name].replace(/var\(--palette-([\w-]+)\)/g, (_, p) => TOKENS.palette[p] ?? `?${p}`);
};
const rem = (name) => Number(tvValue(name).replace(/rem$/, "")) * 16;
const ms = (name) => {
  const v = tvValue(name);
  return v.endsWith("ms") ? Number(v.slice(0, -2)) : Number(v.replace(/s$/, "")) * 1000;
};
/** La opacidad de una capa: rgba(…, .09), color-mix(… 62%, transparent) o la opacidad sola (--opacity-faint: .5). */
const alpha = (name) => {
  const v = tvValue(name);
  if (/^\d*\.?\d+$/.test(v)) return Number(v);
  const rgba = v.match(/^rgba\([^)]*,\s*([\d.]+)\)$/);
  if (rgba) return Number(rgba[1]);
  const mix = v.match(/^color-mix\(.*?\s([\d.]+)%/);
  assert.ok(mix, `${name} no es una capa (rgba o color-mix): ${v}`);
  return Number(mix[1]) / 100;
};

// --- El iPhone: los números de DesignTokens.swift ----------------------------------------------------------------
const swiftEnum = (name) => {
  // En una línea (`enum Space { … }`) o en varias, hasta su llave de cierre.
  const m = SWIFT_TOKENS.match(new RegExp(`public enum ${name} \\{([^\\n]*)\\}\\n`))
    ?? SWIFT_TOKENS.match(new RegExp(`public enum ${name} \\{\\n([\\s\\S]*?)\\n    \\}`));
  assert.ok(m, `DesignTokens.swift no tiene «enum ${name}»`);
  return Object.fromEntries([...m[1].matchAll(/(\w+)\s*=\s*([\d.]+)/g)].map((x) => [x[1], Number(x[2])]));
};
const swiftPalette = Object.fromEntries([...SWIFT_TOKENS.match(/palette: \[String: String\] = \[([\s\S]*?)\]/)[1]
  .matchAll(/"([\w-]+)":\s*"(#[0-9a-f]{6})"/gi)].map((m) => [m[1], m[2].toLowerCase()]));
/** El color en oscuro de un papel: `case .surface: (palette["ink-850"]!, "#ffffff")` → #18181c. */
const swiftRoleDark = (role) => {
  const m = SWIFT_TOKENS.match(new RegExp(`case \\.${role}: \\((?:palette\\["([\\w-]+)"\\]!|"(#[0-9a-fA-F]{6})")`));
  assert.ok(m, `DesignTokens.Role no tiene «${role}»`);
  return (m[1] ? swiftPalette[m[1]] : m[2]).toLowerCase();
};
const hex = (rgb) => `#${rgb.map((c) => Math.round(c).toString(16).padStart(2, "0")).join("")}`;
const channels = (h) => [1, 3, 5].map((i) => parseInt(h.slice(i, i + 2), 16));
/** Una capa blanca de esa opacidad sobre un fondo, como color sólido (lo que el iPhone guarda). */
const overWhite = (opacity, bg) => hex(channels(bg).map((c) => c + (255 - c) * opacity));

test("la paleta es una sola: palette.json, tokens.json, tokens.css y DesignTokens.swift", () => {
  const { _: _note, ...json } = PALETTE_JSON;
  assert.deepEqual(json, TOKENS.palette, "palette.json y design/tokens.json no coinciden");
  for (const [name, value] of Object.entries(TOKENS.palette)) {
    assert.equal(tv[`--palette-${name}`]?.toLowerCase(), value, `tokens.css: --palette-${name}`);
    assert.equal(swiftPalette[name], value, `DesignTokens.palette["${name}"]`);
  }
  assert.deepEqual(Object.keys(swiftPalette).sort(), Object.keys(TOKENS.palette).sort(), "el iPhone tiene colores de más o de menos");
});

test("los papeles valen lo mismo (o la diferencia está explicada)", () => {
  for (const [role, spec] of entries(TOKENS.roles)) {
    const bg = TOKENS.palette[TOKENS.roles.background.color];
    if (spec.overlay != null) {
      // TB-13 (24 nov 2026, B9): la TV también la escribe como gris opaco, el mismo del iPhone (no un blanco translúcido).
      assert.equal(tvValue(spec.tv).toLowerCase(), overWhite(spec.overlay, bg), `TV ${spec.tv}: gris opaco, el blanco al ${spec.overlay * 100} % sobre el fondo`);
      assert.equal(swiftRoleDark(role), overWhite(spec.overlay, bg), `iPhone .${role}: blanco al ${spec.overlay * 100} % sobre el fondo`);
      continue;
    }
    assert.equal(tvValue(spec.tv).toLowerCase(), TOKENS.palette[spec.color], `TV ${spec.tv} (${role})`);
    if (spec.ios) assert.ok(spec.porque, `${role}: si el iPhone vale distinto, explica por qué`);
    assert.equal(swiftRoleDark(role), TOKENS.palette[spec.ios ?? spec.color], `iPhone .${role}`);
  }
  const roles = [...SWIFT_TOKENS.match(/enum Role[^{]*\{([\s\S]*?)public var hex/)[1].matchAll(/case ([\w, ]+)\n/g)]
    .flatMap((m) => m[1].split(",").map((s) => s.trim()));
  assert.deepEqual(roles.sort(), Object.keys(TOKENS.roles).filter((k) => k !== "_").sort(), "DesignTokens.Role y tokens.json tienen papeles distintos");
});

test("espacios, radios y duraciones: los mismos números", () => {
  const space = swiftEnum("Space");
  for (const [n, px] of entries(TOKENS.space)) {
    assert.equal(rem(`--space-${n}`), px, `TV --space-${n}`);
    assert.equal(space[`s${n}`], px, `iPhone Space.s${n}`);
  }
  const radius = swiftEnum("Radius");
  for (const [name, { value, tv: suffix }] of entries(TOKENS.radius)) {
    assert.equal(Math.round(rem(`--radius-${suffix}`)), value, `TV --radius-${suffix}`);
    assert.equal(radius[name], value, `iPhone Radius.${name}`);
  }
  const motion = swiftEnum("Motion");
  // TB-19 (24 nov 2026): la TV lleva sus movimientos a 180–300 ms (durationTv, con su porqué); el iPhone sigue con duration
  // hasta que Fernando lo vea allá (paridad-registro).
  const tvOnly = TOKENS.durationTv ?? {};
  assert.ok(entries(tvOnly).length === 0 || tvOnly._, "durationTv dice por qué la TV vale distinto");
  for (const [name, value] of entries(TOKENS.duration)) {
    assert.equal(ms(`--duration-${name}`), tvOnly[name] ?? value, `TV --duration-${name}`);
    assert.equal(Math.round(motion[name] * 1000), value, `iPhone Motion.${name} (segundos)`);
  }
});

// D3-B (Fernando, 20 nov 2026): siete pasos y nada más. 12, 20, 40 y 56 se fueron (12→8, 20→24, 40→48, 56→64).
const SPACE_STEPS = [4, 8, 16, 24, 32, 48, 64];

test("la escala de espacios es de siete pasos (4·8·16·24·32·48·64) en la TV y en el iPhone (D3-B)", () => {
  assert.deepEqual(entries(TOKENS.space).map(([, px]) => px), SPACE_STEPS, "design/tokens.json › space");
  const tvSteps = Object.keys(tv).filter((k) => /^--space-\d+$/.test(k)).map((k) => rem(k));
  assert.deepEqual(tvSteps, SPACE_STEPS, "tokens.css: solo --space-1, 2, 4, 6, 8, 12 y 16");
  assert.deepEqual(Object.values(swiftEnum("Space")), SPACE_STEPS, "DesignTokens.Space: solo s1, s2, s4, s6, s8, s12 y s16");
  const allowed = new Set(entries(TOKENS.space).map(([n]) => n));
  const strays = [];
  const text = (path) => readFileSync(path, "utf8");
  for (const file of walk(join(ROOT, "orbital", "web"), [".css", ".js"])) {
    for (const m of text(file).matchAll(/--space-(\d+)/g)) if (!allowed.has(m[1])) strays.push(`${file.slice(ROOT.length)}: --space-${m[1]}`);
  }
  for (const file of ["App", "OrbitalCore"].flatMap((d) => walk(join(ROOT, "ios", d), [".swift"])).filter((f) => !f.includes("/Build/"))) {
    for (const m of text(file).matchAll(/\bSpace\.s(\d+)\b/g)) if (!allowed.has(m[1])) strays.push(`${file.slice(ROOT.length)}: Space.s${m[1]}`);
  }
  assert.deepEqual(strays, [], "un espacio fuera de los siete pasos (D3-B): usa el más cercano de la escala");
  for (const [name, spec] of entries(TOKENS.layout)) assert.ok(SPACE_STEPS.includes(spec.value), `layout.${name} = ${spec.value}`);
});

test("los espacios de una pantalla valen lo mismo (DS.Layout), o la TV dice por qué no los usa", () => {
  const swiftDS = read("ios", "App", "Sources", "Design", "Tokens.swift");
  const layout = swiftDS.match(/enum Layout \{([\s\S]*?)\n    \}/)?.[1] ?? "";
  const iosValue = (name) => {
    const space = layout.match(new RegExp(`\\b${name} = Space\\.s(\\d+)`))?.[1];
    assert.ok(space, `DS.Layout no tiene «${name}»`);
    return TOKENS.space[space];
  };
  for (const [name, spec] of entries(TOKENS.layout)) {
    assert.equal(iosValue(spec.ios), spec.value, `iPhone DS.Layout.${spec.ios}`);
    // La TV la define como un espacio de la escala (var(--space-N)): su valor es el de ese espacio.
    if (spec.tv) assert.equal(rem(tv[spec.tv]?.match(/var\((--space-\d+)\)/)?.[1] ?? spec.tv), spec.value, `TV ${spec.tv}`);
    else assert.ok(spec.porque, `${name}: si la TV no lo usa, di por qué`);
  }
});

test("el arcoíris es el azul de Orbital girado: misma luz y misma intensidad en cada tono", () => {
  const { l, c, hues } = TOKENS.rainbow;
  for (const [name, h] of entries(hues)) {
    const value = tvValue(`--rainbow-${name}`).replace(/\s+/g, " ");
    const m = value.match(/^oklch\(([\d.]+) ([\d.]+) ([\d.]+)\)$/);
    assert.ok(m, `TV --rainbow-${name}: ${value}`);
    assert.deepEqual(m.slice(1).map(Number), [l, c, h], `TV --rainbow-${name}`);
  }
});

test("un aviso dura lo mismo en la TV y en el iPhone", () => {
  // El iPhone lo llama Timing.banner (segundos); la TV, --duration-notice (los errores duran más solo en la TV: se leen
  // desde el sillón).
  assert.equal(ms("--duration-notice"), Math.round(swiftEnum("Timing").banner * 1000), "TV --duration-notice = iPhone Timing.banner");
  assert.ok(ms("--duration-notice-long") > ms("--duration-notice"));
});

test("capas translúcidas y el tono del arte: las mismas opacidades", () => {
  const opacity = swiftEnum("Opacity");
  for (const [name, { value, tv: variable }] of entries(TOKENS.opacity)) {
    assert.equal(alpha(variable), value, `TV ${variable}`);
    assert.equal(opacity[name], value, `iPhone Opacity.${name}`);
  }
  const projection = swiftEnum("Projection");
  for (const [name, { value, tv: variable }] of entries(TOKENS.projection)) {
    assert.equal(alpha(variable), value, `TV ${variable}`);
    assert.equal(projection[name], value, `iPhone Projection.${name}`);
  }
});

test("el mosaico espera lo mismo antes de subir solo", () => {
  const tvIdle = Number(read("orbital", "web", "js", "components", "foryou-mosaic.js").match(/const IDLE_MS = ([\d_]+)/)[1].replace(/_/g, ""));
  assert.equal(tvIdle, TOKENS.mosaic.idleMs, "TV IDLE_MS");
  assert.equal(Math.round(swiftEnum("Mosaic").idleSeconds * 1000), TOKENS.mosaic.idleMs, "iPhone Mosaic.idleSeconds");
});

test("las recetas de texto son las mismas en los dos lados: nombre, tamaño y grosor (las de solo la TV, con su porqué)", () => {
  const kebab = (s) => s.replace(/[A-Z]/g, (c) => `-${c.toLowerCase()}`);
  // Los grosores se llaman igual y valen lo mismo (Font.Weight del iPhone ↔ --weight-<nombre> de la TV).
  // TB-06 (24 nov 2026): una receta puede pesar distinto en la TV (pesoTv) si dice por qué; el iPhone, siempre `peso`. La TV
  // define solo los grosores que usan sus recetas (el heavy es solo del iPhone).
  const tvPeso = (spec) => spec.pesoTv ?? spec.peso;
  const used = new Set([TOKENS.type, TOKENS.typeTvOnly].flatMap((group) => entries(group).map(([, spec]) => tvPeso(spec))));
  for (const [name, value] of entries(TOKENS.weight)) {
    if (used.has(name)) assert.equal(Number(tv[`--weight-${name}`]), value, `TV --weight-${name}`);
    else assert.ok(!(`--weight-${name}` in tv), `TV --weight-${name}: ninguna receta de la TV lo usa`);
  }
  for (const group of [TOKENS.type, TOKENS.typeTvOnly]) {
    for (const [recipe, spec] of entries(group)) if (spec.pesoTv) assert.ok(spec.porqueTv, `${recipe}: si la TV pesa distinto, di por qué (porqueTv)`);
  }
  for (const [recipe, spec] of entries(TOKENS.typeTvOnly)) {
    assert.ok(spec.porque, `${recipe}: una receta solo de la TV dice por qué`);
    assert.equal(tv[`--type-${recipe}`], `var(${spec.tv})`, `TV --type-${recipe}`);
    assert.equal(tv[`--type-${recipe}-weight`], `var(--weight-${tvPeso(spec)})`, `TV --type-${recipe}-weight`);
  }
  // Toda receta de la TV está en tokens.json (en type o en typeTvOnly): nada se inventa en un solo lado sin decirlo.
  const known = new Set([...Object.keys(TOKENS.type), ...Object.keys(TOKENS.typeTvOnly)].filter((k) => k !== "_").map(kebab));
  const tvRecipes = Object.keys(tv).filter((k) => /^--type-[a-z-]+$/.test(k) && !/-(weight|tracking)$/.test(k)).map((k) => k.slice("--type-".length));
  assert.deepEqual(tvRecipes.filter((r) => !known.has(r)), [], "recetas de la TV que no están en design/tokens.json");
  for (const [recipe, spec] of entries(TOKENS.type)) {
    assert.equal(tv[`--type-${kebab(recipe)}`], `var(${spec.tv})`, `TV --type-${kebab(recipe)}`);
    assert.equal(tv[`--type-${kebab(recipe)}-weight`], `var(--weight-${tvPeso(spec)})`, `TV --type-${kebab(recipe)}-weight`);
    // «case .badge, .groupLabel:» también cuenta (dos recetas con la misma letra).
    const line = SWIFT_DS.match(new RegExp(`case [^:\\n]*\\.${recipe}\\b[^:\\n]*: ([^\\n]+)`))?.[1];
    assert.ok(line, `el iPhone no tiene la receta .${recipe}`);
    // `DS.styled(.estilo)`: el estilo de iOS, con su tamaño propio en la Mac (MAC-A, 16 nov 2026).
    // LT-B (10 dic 2026): los títulos llevan `brand: true` (Sora, la del logo); el texto, Inter, como la TV.
    assert.ok(line.includes(`DS.styled(.${spec.ios})`) || line.includes(`DS.styled(.${spec.ios}, brand: true)`), `iPhone .${recipe}: ${spec.ios} (es ${line.trim()})`);
    const weight = line.match(/\.weight\(\.(\w+)\)/)?.[1] ?? (spec.ios === "headline" ? "semibold" : "regular");
    assert.equal(weight, spec.peso, `iPhone .${recipe}: peso`);
  }
});

test("negrita solo en el título más grande de la pantalla y en placas y cifras (D2-B)", () => {
  const kebab = (s) => s.replace(/[A-Z]/g, (c) => `-${c.toLowerCase()}`);
  const allowed = new Set(TOKENS.boldOnly.recipes);
  const heavy = (w) => /^(bold|heavy|black)$/.test(w);
  // design/tokens.json y la TV.
  for (const group of [TOKENS.type, TOKENS.typeTvOnly]) {
    for (const [recipe, spec] of entries(group)) if (heavy(spec.peso)) assert.ok(allowed.has(recipe), `${recipe} va en negrita: solo ${[...allowed]}`);
  }
  for (const [name, value] of Object.entries(tv)) {
    const m = name.match(/^--type-([a-z-]+)-weight$/);
    if (m && /--weight-(bold|heavy)/.test(value)) assert.ok([...allowed].map(kebab).includes(m[1]), `TV ${name} en negrita`);
  }
  // El iPhone: toda receta de DS.TextRecipe, también las que solo tiene él (sectionQuiet).
  const recipes = SWIFT_DS.split("enum Marquee")[0];   // SWIFT_DS ya empieza en `enum TextRecipe`
  assert.ok(recipes.includes("var font: Font"), "no encontré DS.TextRecipe");
  for (const [, names, body] of recipes.matchAll(/case ([^:\n]+): ([^\n]+)/g)) {
    const w = body.match(/\.weight\(\.(\w+)\)/)?.[1];
    if (w && heavy(w)) for (const n of names.split(",").map((x) => x.trim().replace(/^\./, ""))) assert.ok(allowed.has(n), `iPhone .${n} en ${w}`);
  }
});

test("el color de cada plataforma es el mismo en la TV y en el iPhone", () => {
  // Halo de su tarjeta y cifras de su Top 10 (design/tokens.json › platforms; `otra` = --platform-other).
  const swift = Object.fromEntries([...SWIFT_TOKENS.match(/enum Platform \{[\s\S]*?hex: \[String: String\] = \[([\s\S]*?)\]/)[1]
    .matchAll(/"(\w+)":\s*"(#[0-9a-f]{6})"/gi)].map((m) => [m[1], m[2].toLowerCase()]));
  for (const [name, value] of entries(TOKENS.platforms)) {
    assert.equal(tvValue(`--platform-${name === "otra" ? "other" : name}`).toLowerCase(), value.toLowerCase(), `TV --platform-${name}`);
    assert.equal(swift[name], value.toLowerCase(), `iPhone Platform.hex[${name}]`);
  }
});

// --- Vocabulario ---------------------------------------------------------------------------------------------------
const walk = (dir, exts) => readdirSync(dir).flatMap((name) => {
  const path = join(dir, name);
  if (name === "__pycache__" || name === "node_modules" || name === "vendor") return [];
  return statSync(path).isDirectory() ? walk(path, exts) : exts.some((e) => name.endsWith(e)) ? [path] : [];
});
/** Los textos entre comillas de un archivo, sin comentarios ni docstrings (ahí se vale citar lo que se evita). */
function literals(path) {
  let text = readFileSync(path, "utf8").replaceAll("\r\n", "\n");
  if (path.endsWith(".xcstrings")) return Object.keys(JSON.parse(text).strings ?? {});
  if (path.endsWith(".py")) text = text.replace(/"""[\s\S]*?"""|'''[\s\S]*?'''/g, "").replace(/(^|\s)#.*$/gm, "");
  else text = text.replace(/\/\*[\s\S]*?\*\//g, "").replace(/(^|[\s;{}(,])\/\/.*$/gm, "$1");
  const quote = path.endsWith(".swift") ? /"((?:[^"\\\n]|\\.)*)"/g : /"((?:[^"\\\n]|\\.)*)"|'((?:[^'\\\n]|\\.)*)'|`((?:[^`\\]|\\.)*)`/g;
  return [...text.matchAll(quote)].map((m) => m[1] ?? m[2] ?? m[3]);
}
const SIDES = {
  tv: walk(join(ROOT, "orbital"), [".js", ".py"]).flatMap(literals),
  ios: [...walk(join(ROOT, "ios", "App"), [".swift", ".xcstrings"]), ...walk(join(ROOT, "ios", "OrbitalCore", "Sources"), [".swift"])].flatMap(literals),
};

const TERMS = [...VOCAB.verbos, ...VOCAB.nombres, ...VOCAB.formatos, ...(VOCAB.causas ?? [])];
/** Lo que un lado todavía dice mal de un término: que no lo diga (si le toca) o que diga lo que se evita. */
function faults(term, side) {
  const out = [];
  if (term.en.includes(side) && !SIDES[side].some((s) => s.includes(term.texto))) out.push(`${side}: no dice «${term.texto}»`);
  for (const avoid of term.evitar ?? []) {
    const hit = SIDES[side].find((s) => s.includes(avoid));
    if (hit) out.push(`${side}: dice «${avoid}» (va «${term.texto}»): ${hit.slice(0, 90)}`);
  }
  return out;
}

test("las dos apps dicen lo mismo (design/vocabulario.json)", () => {
  // Un lado con `pendiente` se salta: lo que falta está en el registro de paridad, con su ola.
  const problems = TERMS.flatMap((term) => Object.keys(SIDES).filter((side) => !term.pendiente?.[side]).flatMap((side) => faults(term, side)));
  assert.deepEqual(problems, [], problems.join("\n"));
});

test("un pendiente del vocabulario es de verdad y está en el registro de paridad", () => {
  // El trinquete: cuando un lado ya cumple, se quita la marca (y desde ahí la prueba lo cuida).
  const registro = read("docs", "producto", "paridad-registro.md");
  const problems = [];
  for (const term of TERMS) {
    for (const side of Object.keys(term.pendiente ?? {})) {
      if (!(side in SIDES)) problems.push(`«${term.texto}»: pendiente en un lado que no existe (${side})`);
      else if (faults(term, side).length === 0) problems.push(`«${term.texto}»: ${side} ya cumple; quita su pendiente`);
      if (!registro.includes(`«${term.texto}»`)) problems.push(`«${term.texto}»: su pendiente no está en docs/producto/paridad-registro.md`);
    }
  }
  assert.deepEqual(problems, [], problems.join("\n"));
});

test("nube = Real-Debrid; descargar = a este aparato (RX4-A, 3 nov): las palabras del iPhone", () => {
  // Fernando, 3 nov: «que no diga "Real-Debrid la está buscando", sino que se entienda que lo está descargando». Lo que pasa
  // en Real-Debrid se dice «la nube» («Pedir a la nube», «Bajando en la nube · 42 %»); «Descargar» es solo guardar en este
  // aparato. «Real-Debrid» queda para la cuenta y la marca (Ajustes › Cuentas › Real-Debrid, «Tu Real-Debrid venció»).
  // La TV lo iguala en su sesión (pendiente en design/vocabulario.json); aquí se cuida el iPhone.
  const rules = [
    [/lo está buscando|la está buscando/, "nunca «lo está buscando»: lo está bajando, en la nube"],
    [/Real-Debrid (lo|la|las|los) (está|baja|recibió|guarda)\b/, "lo que hace Real-Debrid con un pedido lo hace «la nube»"],
    [/Pedirlo y avisarme|Pedirlo a Real-Debrid/, "el botón es «Pedir a la nube»"],
    [/Bajando en Real-Debrid/, "«Bajando en la nube · 42 %»"],
    [/Real-Debrid (aún|todavía) no (lo|la) tiene/, "«Todavía no está en la nube»"],
    [/[Dd]escarg\w* (a|en) (la nube|Real-Debrid)/, "«Descargar» es solo a este aparato; a la nube se pide"],
  ];
  const problems = [...SIDES.ios, ...SIDES.tv].flatMap((text) => rules.filter(([re]) => re.test(text)).map(([, why]) => `${why}: ${text.slice(0, 90)}`));
  assert.deepEqual(problems, [], problems.join("\n"));
});

// --- La tabla espejo: cada papel del iPhone tiene su pieza en la TV (o dice por qué no) ---------------------------
test("cada papel del lenguaje del iPhone está en la tabla espejo de la TV", () => {
  const doc = read("docs", "sistema-de-diseno.md");
  const section = (title, until) => doc.split(title)[1]?.split(until)[0] ?? "";
  const firstCells = (text) => text.split("\n").filter((l) => l.startsWith("| ") && !l.startsWith("|---"))
    .map((l) => l.split("|")[1].trim()).filter((c) => c && c !== "Papel");
  const iphone = firstCells(section("### Lenguaje de diseño del iPhone", "**Glosario"));
  assert.ok(iphone.length > 10, "no encontré la tabla del lenguaje del iPhone");
  const mirrorRows = section("### Tabla espejo (iPhone ↔ TV)", "\n### ").split("\n").filter((l) => l.startsWith("| ") && !l.startsWith("|---"));
  const mirror = new Map(mirrorRows.map((l) => l.split("|").map((c) => c.trim())).map((c) => [c[1], c[3]]));
  const problems = [];
  for (const papel of iphone) if (!mirror.has(papel)) problems.push(`falta «${papel}» en la tabla espejo`);
  for (const [papel, estado] of mirror) {
    if (papel === "Papel") continue;
    if (!/^(Igual|Pendiente · ola \d|Distinto a propósito: .+|Solo iPhone: .+)$/.test(estado)) problems.push(`«${papel}»: estado «${estado}» (Igual · Pendiente · ola N · Distinto a propósito: … · Solo iPhone: …)`);
  }
  assert.deepEqual(problems, [], problems.join("\n"));
});

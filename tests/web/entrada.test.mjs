// EN-A · La entrada de la TV con los tiempos del iPhone (Fer, 14 dic 2026: «quiero que me ayudes a pulir la animación de
// entrada»; registro de paridad, renglón EN-A). Los números se leen del iPhone (Tokens+Screens.swift › DS.Splash), así que si
// uno cambia allá esta prueba lo dice aquí.
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { join } from "node:path";
import test from "node:test";
import { fileURLToPath } from "node:url";

const ROOT = fileURLToPath(new URL("../../", import.meta.url));
const read = (...parts) => readFileSync(join(ROOT, ...parts), "utf8").replaceAll("\r\n", "\n");
const TOKENS = read("orbital", "web", "styles", "tokens.css");
const BOOT_CSS = read("orbital", "web", "styles", "components", "boot.css");
const BASE_CSS = read("orbital", "web", "styles", "base.css");
const BOOT_JS = read("orbital", "web", "js", "app", "boot.js");
const SPLASH = read("ios", "App", "Sources", "Design", "Tokens+Screens.swift").match(/enum Splash \{([\s\S]*?)\n {4}\}/)[1];

const ms = (name) => {
  const value = TOKENS.match(new RegExp(`${name}:\\s*([\\d.]+)(ms|s)`));
  assert.ok(value, `falta ${name} en tokens.css`);
  return Number(value[1]) * (value[2] === "s" ? 1000 : 1);
};
const swift = (name) => Number(SPLASH.match(new RegExp(`\\b${name} = ([\\d.]+)`))[1]) * 1000;

test("EN-A · la luna cae, la marca vuela, espera a Inicio y se cruza con la de la barra a los tiempos del iPhone", () => {
  assert.equal(ms("--delay-brand-moon"), swift("moonAt"), "la luna cae a DS.Splash.moonAt");
  assert.equal(ms("--delay-brand-glide"), swift("leaveAt"), "la marca vuela a DS.Splash.leaveAt");
  assert.equal(ms("--duration-brand-wait"), swift("waitMax"), "el reloj espera a Inicio hasta DS.Splash.waitMax");
  assert.equal(ms("--duration-brand-handoff"), swift("handoff"), "el cruce con la de la barra dura DS.Splash.handoff");
  assert.equal(ms("--delay-brand-ring"), swift("start"), "el planeta y su anillo entran en DS.Splash.start");
  assert.equal(ms("--duration-brand-ring"), swift("ring"), "el anillo se traza en DS.Splash.ring");
  // La luna, asentada antes del vuelo.
  assert.ok(ms("--delay-brand-moon") + ms("--duration-brand-moon") <= ms("--delay-brand-glide"), "la luna se asienta antes del vuelo");
});

test("EN-A · la luna rebota 0.3 (DS.Splash.moon), no 0.45: se pasa ~4.6 % y nada más", () => {
  // El iPhone lo escribe como `moonSpring = Spring(…)` (o, antes, `moon = Animation.spring(…)`): el rebote es el mismo número.
  const bounce = Number(SPLASH.match(/(?:moonSpring = Spring|moon = Animation\.spring)\(duration: moonSeconds, bounce: ([\d.]+)\)/)[1]);
  const zeta = 1 - bounce;
  const overshoot = Math.exp(-Math.PI * zeta / Math.sqrt(1 - zeta * zeta));
  const ys = TOKENS.match(/--ease-brand-moon:\s*linear\(([^)]*)\)/)[1].split(",").map(Number);
  assert.ok(Math.abs(Math.max(...ys) - 1 - overshoot) < .005, `la luna se pasa ${((Math.max(...ys) - 1) * 100).toFixed(1)} %; con rebote ${bounce} son ${(overshoot * 100).toFixed(1)} %`);
});

test("EN-A · el reloj espera: nada se anima hasta que la ventana se ve y pintó (Legion Go) e Inicio está armado", () => {
  assert.match(BOOT_CSS, /#boot:not\(\.boot--go\) \* \{ animation-play-state: paused; \}/, "boot.css: la entrada espera en su primer cuadro sin .boot--go");
  assert.match(BOOT_JS, /document\.visibilityState === "visible"/, "boot.js: el reloj arranca con la ventana a la vista");
  assert.match(BOOT_JS, /requestAnimationFrame\(\(\) => requestAnimationFrame\(fn\)\)/, "boot.js: …y con un cuadro ya pintado");
  assert.match(BOOT_JS, /setTimeout\(pose, tokenMs\("--duration-brand-wait"\)\)/, "boot.js: sin Inicio, arranca al tope");
  assert.match(BOOT_JS, /classList\.add\("boot--handoff"\)/, "boot.js: al llegar se cruza con la de la barra");
});

test("EN-A · la marca aterriza sobre un Inicio quieto (el aterrizaje con escala es solo al volver de un juego)", () => {
  assert.doesNotMatch(BASE_CSS, /\[data-landing="boot"\][^{]*\{[^}]*animation/, "base.css: al arrancar, Inicio no hace su propia entrada");
  assert.match(BASE_CSS, /\[data-landing="return"\] \.hero/, "base.css: al volver de un juego, sí");
});

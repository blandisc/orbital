import assert from "node:assert/strict";
import test from "node:test";
import { createLaunching } from "../../orbital/web/js/app/launching.js";
import { api } from "../../orbital/web/js/core/api.js";
import { sound } from "../../orbital/web/js/core/sound.js";
import { createState } from "../../orbital/web/js/core/store.js";

sound.play = () => {}; // sin Web Audio en Node

function setup(overrides = {}) {
  const state = createState();
  const calls = { launched: [], menus: [], shown: [], toasts: [], titles: [], polled: 0 };
  const ui = {
    launch: { show: (item) => { calls.shown.push(item.title); }, hide: () => {}, hold: () => {}, status: () => {}, visible: true },
    toast: { show: (text) => calls.toasts.push(text) },
    shelf: { focused: () => null },
    sources: { isOpen: false, close: () => {} },
  };
  api.launch = async (id, runner, keep) => { calls.launched.push({ id, runner, keep }); return { ok: true }; };
  Object.assign(api, overrides);
  const flows = createLaunching({
    state, ui, current: () => null, openMenu: (menu) => calls.menus.push(menu),
    openTitle: (item) => calls.titles.push(item.id), openSearch: () => {}, pollStatus: () => { calls.polled++; },
  });
  return { state, calls, flows };
}

const hades = { id: "steam:1145360", title: "Hades", source: "steam", subtitle: "Steam" };

test("abrir un juego: pantalla de carga, llamada y estado", async () => {
  const { calls, flows } = setup();
  await flows.launch(hades);
  assert.deepEqual(calls.shown, ["Hades"]);
  assert.deepEqual(calls.launched, [{ id: "steam:1145360", runner: null, keep: false }]);
  assert.equal(calls.polled, 1);
});

test("A dos veces seguidas abre una sola vez", async () => {
  const { calls, flows } = setup();
  await flows.launch(hades);
  await flows.launch(hades);
  assert.equal(calls.launched.length, 1);
});

test("con otro juego abierto, primero pregunta", async () => {
  const { state, calls, flows } = setup();
  state.running = { id: "eden:mario", title: "Mario", managed: true };
  await flows.launch(hades);
  assert.equal(calls.launched.length, 0);
  assert.equal(calls.menus.length, 1);
});

test("el mismo juego abierto: se continúa en vez de abrir otra copia", async () => {
  let resumed = 0;
  const { state, calls, flows } = setup({ resume: async () => { resumed++; return { ok: true }; } });
  state.running = { id: hades.id, title: "Hades", managed: true };
  await flows.launch(hades);
  assert.equal(resumed, 1);
  assert.equal(calls.launched.length, 0);
});

test("si no abre, ofrece el otro emulador", async () => {
  const { calls, flows } = setup({ launch: async () => { throw new Error("No encuentro Ryujinx"); } });
  const zelda = { id: "emu:switch:1", title: "Zelda", source: "switch", subtitle: "Switch", runner: "switch",
    runners: [{ id: "switch", name: "Ryujinx" }, { id: "switch-eden", name: "Eden" }] };
  await flows.launch(zelda);
  assert.equal(calls.menus.length, 1);
  assert.equal(calls.menus[0].options[0].label, "Abrir con Eden");
});

test("películas del catálogo abren su ficha", async () => {
  const { calls, flows } = setup();
  await flows.launch({ id: "cinemeta:movie:tt1", title: "Dune", source: "cinemeta", extra: { kind: "movie" } });
  assert.deepEqual(calls.titles, ["cinemeta:movie:tt1"]);
});

test("el juego se pide con el arte ya decodificado; B mientras tanto no abre nada", async () => {
  const state = createState();
  const launched = [];
  let artReady;
  const launch = { show: () => new Promise((resolve) => { artReady = resolve; }), hide: () => {}, hold: () => {}, status: () => {}, visible: true };
  api.launch = async (id) => { launched.push(id); return { ok: true }; };
  const flows = createLaunching({
    state, ui: { launch, toast: { show: () => {} }, shelf: { focused: () => null }, sources: { isOpen: false, close: () => {} } },
    current: () => null, openMenu: () => {}, openTitle: () => {}, openSearch: () => {}, pollStatus: () => {},
  });
  const pending = flows.launch(hades);
  await Promise.resolve();
  assert.deepEqual(launched, []); // todavía decodificando el fondo
  launch.visible = false; // B
  artReady();
  await pending;
  assert.deepEqual(launched, []);
});

test("si la versión ya no está, el aviso son dos frases cortas (revisión 2, punto 11)", async () => {
  const { playProblem } = await import("../../orbital/web/js/app/launching.js");
  assert.deepEqual(playProblem(new Error("Esa versión ya no está disponible; vuelve a abrir la lista"), "Dune"),
    { title: "Esa versión ya no está", detail: "Elige otra de la lista", gone: true });
  // OT-3: lo demás lo dice Orbital («No pude abrir Dune»); lo del servidor va al detalle del aviso, nunca de título.
  assert.deepEqual(playProblem(new Error("Sin conexión"), "Dune"), { title: "No pude abrir Dune", detail: "", gone: false });
});

test("OT-3: si un juego no abre, el aviso lo dice con palabras de Orbital y ofrece Reintentar (también sin internet)", async () => {
  const shown = [];
  let tries = 0;
  const { state } = setup({ launch: async () => { tries++; throw Object.assign(new Error("Orbital no pudo hacerlo (error 500). Intenta de nuevo."), { status: 500 }); } });
  const ui = { launch: { show: () => {}, hide: () => {}, hold: () => {}, status: () => {}, visible: true },
    toast: { show: (text, options) => shown.push({ text, ...options }) }, shelf: { focused: () => null }, sources: { isOpen: false, close: () => {} } };
  const own = createLaunching({ state, ui, current: () => null, openMenu: () => {}, openTitle: () => {}, openSearch: () => {}, pollStatus: () => {} });
  await own.launch(hades);
  assert.equal(shown.at(-1).text, "No pude abrir Hades");
  assert.equal(shown.at(-1).error, true);
  assert.equal(shown.at(-1).fix.label, "Reintentar");
  assert.equal(shown.at(-1).detail, "Orbital no pudo hacerlo (error 500)");
  state.launchLockedUntil = 0;
  await shown.at(-1).fix.run();
  assert.equal(tries, 2);
  state.online = false;
  await own.launch({ ...hades, id: "gfn:1", source: "geforcenow", title: "Fortnite" });
  assert.equal(shown.at(-1).text, "Sin internet");
  assert.equal(shown.at(-1).fix.label, "Reintentar");
});

// Sigue abierto pero sin ventana (30 nov 2026, en la TV): antes, un aviso «Se cerró por su cuenta» mientras Inicio, la
// insignia, la cápsula y el menú seguían diciendo «Abierto». Ahora, una sola hoja con sus dos salidas.
test("volver a un juego sin ventana: una hoja con «Cerrar Hades» y «Abrir otra vez», sin aviso que diga que se cerró", async () => {
  const { state, calls, flows } = setup({ resume: async () => ({ ok: false, reason: "no_window" }) });
  state.running = { id: hades.id, title: "Hades", managed: true };
  await flows.launch(hades);
  assert.equal(calls.toasts.length, 0);
  assert.equal(calls.menus.length, 1);
  const menu = calls.menus[0];
  assert.equal(menu.title, "No encuentro la ventana de Hades");
  assert.deepEqual(menu.options.map((o) => o.label), ["Cerrar Hades", "Abrir otra vez"]);
  assert.deepEqual(menu.options[0].command, { type: "stop" });
  assert.deepEqual(menu.options[1].command, { type: "launch", id: hades.id, confirmed: true, again: true });
  assert.deepEqual(menu.cancel, { type: "close" }); // B: nada cambia
  assert.equal(state.running?.id, hades.id); // sigue abierto de verdad: no se finge cerrado
});

test("volver a algo que ya se cerró: deja de decir «Abierto» al instante y ofrece abrirlo otra vez", async () => {
  const { state, calls, flows } = setup({ resume: async () => ({ ok: false, reason: "gone" }) });
  state.running = { id: hades.id, title: "Hades", managed: true };
  await flows.launch(hades);
  assert.equal(state.running, null);
  assert.equal(calls.menus.length, 0);
  assert.equal(calls.toasts[0], "No encuentro la ventana de Hades");
});

test("«Abrir otra vez» pide al servidor una copia nueva (again) aunque Orbital lo crea abierto", async () => {
  let resumed = 0;
  const launched = [];
  const { state, calls, flows } = setup({ resume: async () => { resumed++; return { ok: true }; },
    launch: async (id, runner, keep, again) => { launched.push({ id, again }); return { ok: true }; } });
  state.running = { id: hades.id, title: "Hades", managed: true };
  await flows.launch(hades, null, { confirmed: true, again: true });
  assert.equal(resumed, 0);
  assert.deepEqual(launched, [{ id: hades.id, again: true }]);
  assert.equal(calls.menus.length, 0);
});

test("si el servidor contesta no_window al abrir, sale la misma hoja (no «No pude abrir»)", async () => {
  const { calls, flows } = setup({ launch: async () => { throw Object.assign(new Error("No encuentro la ventana de Hades"), { status: 409, code: "no_window" }); } });
  await flows.launch(hades);
  assert.equal(calls.toasts.length, 0);
  assert.equal(calls.menus[0].title, "No encuentro la ventana de Hades");
});

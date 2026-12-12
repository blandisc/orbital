import assert from "node:assert/strict";
import test from "node:test";
import { layoutFor, tvScreen } from "../../orbital/web/js/core/layout.js";

// MT-B (Fernando, 11 dic 2026): con la tele por HDMI, el modo tele; sin ella, en la mano; Ajustes lo fija.
test("el modo de pantalla: 16:9 es la tele, 16:10 la Legion Go, y Ajustes manda", () => {
  assert.equal(tvScreen(1920, 1080), true); // la tele
  assert.equal(tvScreen(3840, 2160), true);
  assert.equal(tvScreen(2560, 1600), false); // la pantalla de la Legion Go
  assert.equal(tvScreen(1280, 800), false);
  assert.equal(layoutFor("auto", 1920, 1080), "tv");
  assert.equal(layoutFor("auto", 2560, 1600), "handheld");
  assert.equal(layoutFor("tv", 2560, 1600), "tv");
  assert.equal(layoutFor("handheld", 1920, 1080), "handheld");
  assert.equal(layoutFor(undefined, 1920, 1080), "tv");
});

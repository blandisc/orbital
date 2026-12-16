/**
 * La entrada (la marca de Orbital, como el iPhone) y el regreso de un juego: cuándo se va, qué dice mientras
 * espera y el aviso de «Tu consola» la primera vez.
 */
import { api } from "../core/api.js";
import { setupMenu, welcomeNotice } from "../core/menus.js";
import { reducedMotion } from "../core/motion.js";
import { tokenMs } from "../core/tokens.js";

const LANDING_BLOCK_MS = 400; // la marca todavía tapa la interfaz los primeros instantes de la salida
// La interfaz desocupada (DS.Splash.onTime y quietFrames del iPhone): tantos cuadros seguidos que llegan a tiempo. Recién
// armado Inicio, la página pinta sus imágenes unos 200 ms: si el reloj arranca ahí, la marca entra a tirones.
const ON_TIME_MS = 34, QUIET_FRAMES = 3;

let landTimer = 0;

/** Dónde está la marca de la barra: del planeta al final de «orbital» (sin el relleno del botón). */
function brandRect(bar) {
  const mark = bar?.querySelector(".mark")?.getBoundingClientRect();
  const word = bar?.querySelector(".status-bar__wordmark")?.getBoundingClientRect();
  if (!mark?.width || !word?.width) return null;
  const top = Math.min(mark.top, word.top), bottom = Math.max(mark.bottom, word.bottom);
  return { left: mark.left, top, width: word.right - mark.left, height: bottom - top };
}

/** Llama a `fn` cuando la ventana ya se ve y pintó un cuadro (dos rAF): en la Legion Go la ventana del kiosco sale tarde y,
 *  con las animaciones corriendo desde que abre la página, la entrada se comía su principio. */
function whenShown(fn) {
  const painted = () => requestAnimationFrame(() => requestAnimationFrame(fn));
  if (document.visibilityState === "visible") return painted();
  document.addEventListener("visibilitychange", function shown() {
    if (document.visibilityState !== "visible") return;
    document.removeEventListener("visibilitychange", shown);
    painted();
  });
}

/** Llama a `fn` cuando la página queda desocupada (QUIET_FRAMES cuadros seguidos a tiempo) o `cancelled()` dice que ya no. */
function whenQuiet(fn, cancelled) {
  let last = performance.now(), quiet = 0;
  const step = (now) => {
    if (cancelled()) return;
    quiet = now - last < ON_TIME_MS ? quiet + 1 : 0;
    last = now;
    if (quiet >= QUIET_FRAMES) fn();
    else requestAnimationFrame(step);
  };
  requestAnimationFrame(step);
}

/** Movimiento reducido: el de Ajustes o el del sistema. */
const stillMotion = () => reducedMotion() || !!globalThis.matchMedia?.("(prefers-reduced-motion: reduce)").matches;

/** Cuánto está escalada la marca al centro (--boot-brand-scale): su ancho sin escalar es el de la barra. */
const scaleOf = (node) => new DOMMatrixReadOnly(getComputedStyle(node).transform).a || 1;

export function createBoot({ state, applySettings, openMenu, notify = null, busy = () => false, onLanded = () => {}, el = document.getElementById("boot") }) {
  let leavingAt = 0;
  /** EN-A (como el iPhone, LaunchSplash): el reloj de la entrada arranca cuando la ventana se ve y pintó, e Inicio está
   *  armado (`finish`) y la página desocupada, o pasó `--duration-brand-wait`; hasta entonces la marca espera en su primer
   *  cuadro (boot.css). */
  let shown = false, ready = false, posedAt = 0, finishing = false;
  function pose() {
    if (posedAt || !el?.isConnected) return;
    posedAt = performance.now();
    el.classList.add("boot--go");
    if (finishing) leaveLater();
  }
  if (el) {
    whenShown(() => {
      shown = true;
      setTimeout(pose, tokenMs("--duration-brand-wait"));
      if (ready) whenQuiet(pose, () => !!posedAt);
    });
  }

  /** La primera vez: un aviso de «Tu consola» (qué encontró Orbital), una sola vez. Ya no tapa Inicio con la hoja (T6,
   *  10 nov 2026): el aviso la abre con su botón y queda en Ajustes › Resumen. Sin quién avise, la hoja de antes. */
  async function welcome() {
    try {
      const settings = state.settings.welcomed === undefined ? await api.settings() : state.settings;
      if (settings.welcomed) return;
      const status = await api.setup();
      // Después de que aterrice la interfaz, y no encima de algo que ya abriste (un juego cargando).
      const open = () => openMenu(setupMenu(status, { welcome: true }));
      const show = () => (busy() ? setTimeout(show, 1500) : notify ? notify(welcomeNotice(status), open) : open());
      setTimeout(show, 1200);
      applySettings(await api.setSettings({ welcomed: true }));
    } catch { /* sin servidor: ya saldrá la próxima vez */ }
  }

  function leaveLater() {
    const still = stillMotion();
    const wait = Math.max(0, tokenMs(still ? "--delay-brand-still" : "--delay-brand-glide") - (performance.now() - posedAt));
    setTimeout(() => leave(still), wait);
  }

  function leave(still) {
    if (!el.isConnected || el.classList.contains("boot--leaving")) return;
    welcome();
    const brand = el.querySelector(".boot__brand");
    const to = brandRect(document.querySelector(".status-bar__brand"));
    const from = brand?.getBoundingClientRect();
    const glide = !still && to?.width > 0 && from?.width > 0;
    document.body.dataset.landing = "boot";
    leavingAt = performance.now();
    const done = () => {
      el.remove();
      delete document.body.dataset.bootGlide;
      delete document.body.dataset.landing;
      onLanded(); // BR-C: LB/RB asoman los primeros segundos (main.js)
    };
    if (glide) {
      // Del centro de la marca grande al de la de la barra, y de su ancho al de ella (los dos se arman igual).
      const dx = to.left + to.width / 2 - (from.left + from.width / 2);
      const dy = to.top + to.height / 2 - (from.top + from.height / 2);
      document.body.dataset.bootGlide = "";
      el.classList.add("boot--leaving");
      brand.style.transform = `translate(-50%, -50%) translate(${dx}px, ${dy}px) scale(${to.width / (from.width / scaleOf(brand))})`;
      // Al llegar, la de la barra aparece debajo y la que voló se desvanece encima (antes, un cambio seco).
      setTimeout(() => {
        delete document.body.dataset.bootGlide;
        el.classList.add("boot--handoff");
        setTimeout(done, tokenMs("--duration-brand-handoff"));
      }, tokenMs("--duration-brand-glide"));
      return;
    }
    if (still) {
      // El CSS de movimiento reducido apaga las animaciones: el fundido va por su cuenta (Web Animations).
      el.classList.add("boot--leaving");
      el.animate([{ opacity: 1 }, { opacity: 0 }], { duration: tokenMs("--duration-brand-fade"), fill: "forwards" });
    } else {
      el.classList.add("boot--leaving", "boot--fading");
    }
    setTimeout(done, tokenMs("--duration-brand-fade") + 60);
  }

  return {
    get waiting() { return !!el?.isConnected; },
    /** El planeta tapa la interfaz: la entrada todavía no cuenta (ya aterrizando, sí). */
    get blocking() {
      return !!el?.isConnected && (!el.classList.contains("boot--leaving") || performance.now() - leavingAt < LANDING_BLOCK_MS);
    },

    /** La biblioteca llegó (Inicio armado): el reloj arranca si la ventana ya se ve y, como el iPhone, a 0.85 s de
     * arrancar (con la luna ya quieta) la marca vuela y se encoge hasta su lugar en la barra; el fondo se abre y deja ver
     * Inicio quieto, y al llegar se cruza con la de la barra. Sin barra a la vista, se desvanece ahí. Con «Reducir
     * movimiento», quieta 0.5 s y un fundido de 0.3 s. */
    finish() {
      if (!el || finishing) return;
      finishing = ready = true;
      if (posedAt) leaveLater();
      else if (shown) whenQuiet(pose, () => !!posedAt);
    },

    status(text) {
      const node = el?.querySelector(".boot__status");
      if (node) node.textContent = text;
    },

    /** De vuelta de un juego o un video: la interfaz "aterriza" desde negro (entra desde un poco más cerca y lo
     *  enfocado se asienta al último) en vez de aparecer de golpe. */
    land() {
      if (document.body.dataset.landing === "boot") return; // el arranque ya hace su entrada
      document.body.dataset.landing = "return";
      clearTimeout(landTimer);
      landTimer = setTimeout(() => { if (document.body.dataset.landing === "return") delete document.body.dataset.landing; }, 1300);
    },
  };
}

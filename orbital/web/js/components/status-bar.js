import { h, mount, svg } from "../core/dom.js";
import { reducedMotion } from "../core/motion.js";
import { Glyph } from "./glyph.js";
import { clock, padsLabel } from "../core/format.js";
import { ICONS } from "../core/icons.js";

const ALEXA_LIVE_SECONDS = 600;

/** El ícono de cada sección en la barra (la palabra solo sale en la activa). */
const SECTION_ICONS = { foryou: "spark", home: "home", games: "gamepad", media: "trailer", tv: "tv" };

/**
 * Barra superior: la marca (abre el menú), Buscar con su botón, las secciones como íconos —la activa se expande con su
 * nombre— entre LB y RB y, a la derecha, lo abierto, Alexa, Wi-Fi, la pila y la hora.
 */
/** ¿Se esconde la batería? Sin el cargador nunca; cargando, de 95 % para arriba (ya casi llena, no dice nada). */
export const batteryHidden = (pct, charging) => !!charging && pct >= 95;

/** IN2-A: el foco de cada jugador según su batería (sin dato o con cable, prendido en turquesa). */
const PAD_LIGHT = { low: "pad-lights__light--low", empty: "pad-lights__light--empty" };

export function createStatusBar({ onBrand, onSection, onSearch, onAlexa, onPads, onResume }) {
  // Buscar siempre a la mano (botón Vista ⧉): juegos, películas y series desde cualquier sección. IN3-A (Fernando, 26 nov
  // 2026): en reposo, la lupa y su tecla; la palabra se abre de lado al enfocarlo o señalarlo (status-bar.css).
  const searchGlyph = h("span", { class: "status-bar__search-glyph" });
  const search = h("button", { class: "status-bar__search", type: "button", "aria-label": "Buscar", "data-focus-id": "search", onClick: () => onSearch?.() },
    svg(ICONS.search), h("span", { class: "status-bar__search-label" }, h("span", {}, "Buscar")), searchGlyph);
  const searchSlot = h("span", { class: "status-bar__search-slot" }, search);
  const playingTitle = h("span", { class: "status-bar__playing-title" });
  // Lo abierto: un ícono quieto, en verde, y su nombre: ▶ si es un video, el control si es un juego (setRunning).
  // PL-A (Fernando, 15 dic 2026): es un botón de vidrio, como Buscar: A, Enter, un clic o un toque vuelven a él (lo mismo que
  // «Volver a …» del menú y que Home); con el mando o el teclado se llega con ↑ y ← →, como a las demás piezas de la barra.
  const liveIcon = h("span", { class: "status-bar__live", "aria-hidden": "true" });
  const playing = h("button", { class: "status-bar__playing", type: "button", hidden: true, "data-focus-id": "running",
    onClick: () => onResume?.() }, liveIcon, playingTitle);
  let liveKind = null;
  // Alexa: el anillo de asistente de voz y su nombre, discretos ("Orbital está conectado a Alexa").
  // Cuando acaba de escucharte, el anillo se pinta de azul y el texto dice «Te escuché» un momento.
  const alexaLabel = h("span", { class: "assistant__label" }, "Alexa");
  // Se alcanza navegando (↑ desde el Inicio, como Buscar): A muestra ejemplos de qué pedirle.
  const alexa = h("button", { class: "assistant", type: "button", hidden: true, "data-focus-id": "alexa",
    "aria-label": "Alexa: ver ejemplos de órdenes", onClick: () => onAlexa?.() },
    h("span", { class: "assistant__ring", "aria-hidden": "true" }, svg(ICONS.assistant)), alexaLabel);
  let heardTimer = 0;
  const wifi = h("span", { hidden: true }, svg(ICONS.wifi));
  // Sin Internet, se dice antes de que falle Películas, Fuentes o Buscar (que no haya ícono no dice nada).
  const offline = h("span", { class: "status-bar__offline", role: "status", hidden: true }, "Sin Internet");
  const level = h("i", { class: "battery__level" });
  const bolt = svg(ICONS.bolt);
  // La batería: la pila con su nivel (el rayo dentro al cargar) y, al lado, cuánto le queda.
  const percent = h("span", { class: "battery__percent" });
  const battery = h("span", { class: "battery", hidden: true }, h("b", { class: "battery__body" }, level, bolt), percent);
  // IN2-A (Fernando, 26 nov 2026): los controles, a la izquierda de la hora: la silueta de un control con cuatro focos encima,
  // prendidos tantos como jugadores (el 1 a la izquierda). Ámbar: ese control tiene la batería baja; rojo, casi vacía. Su
  // nombre sale al enfocarlo o señalarlo, como Buscar; A, un clic o un toque abren Jugadores.
  const lights = [0, 1, 2, 3].map(() => h("i", { class: "pad-lights__light" }));
  const padsName = h("span", {});
  const pads = h("button", { class: "pad-lights", type: "button", hidden: true, "data-focus-id": "pads", onClick: () => onPads?.() },
    h("span", { class: "pad-lights__mark", "aria-hidden": "true" }, h("span", { class: "pad-lights__lights" }, ...lights), svg(ICONS.gamepad)),
    h("span", { class: "pad-lights__label" }, padsName));
  // Su hueco se queda aunque no haya controles: si no, las secciones (centradas) se recorrían al llegar el primero o irse
  // el último (auditoría, 27 nov 2026). Sin nadie que lea los mandos (fuera de Windows), tampoco el hueco.
  const padsSlot = h("span", { class: "status-bar__pads-slot", hidden: true }, pads);
  const time = h("span", { class: "status-bar__clock" });

  const tabs = h("nav", { class: "status-bar__tabs", "aria-label": "Secciones" });
  // A3 (6 dic 2026): tres columnas (lo de la izquierda, las secciones, lo de la derecha) para que las secciones queden en el
  // centro de la pantalla; antes, con `margin: auto` entre dos lados de distinto ancho, quedaban 47 px a la derecha.
  const el = h("header", { class: "status-bar" },
    h("div", { class: "status-bar__left" },
      h("button", { class: "status-bar__brand", type: "button", "aria-label": "Orbital: menú", onClick: onBrand },
        svg(ICONS.mark), h("span", { class: "status-bar__wordmark" }, "orbital", h("i", { class: "status-bar__moon", "aria-hidden": "true" }))),
      searchSlot),
    tabs,
    h("div", { class: "status-bar__right" }, playing, alexa, offline, wifi, battery, padsSlot, time));

  // La píldora de la sección activa es una sola: al cambiar de sección viaja hasta la nueva y se ajusta a ella mientras
  // su nombre se despliega.
  const pill = h("span", { class: "status-bar__pill", "aria-hidden": "true" });
  let keys = []; // LB y RB (Q y E) a los lados de las secciones
  let shown = null;
  let shownIds = "";

  /** Las secciones: íconos (la activa, con su nombre: se despliega al llegar, se pliega al irte), con LB/RB a los lados. */
  function setSections(sections, active, glyphs) {
    const [prev, next] = (glyphs?.section || "").split(" ");
    const ids = `${sections.map((s) => s.id).join(",")}|${glyphs?.section || ""}`;
    if (ids !== shownIds) {
      shownIds = ids;
      mount(tabs, pill, prev && Glyph(prev, { small: true }), sections.map((section) => h("button", {
        class: "status-bar__tab", type: "button", "data-section": section.id, title: section.title,
        onClick: () => onSection?.(section.id),
      }, svg(ICONS[SECTION_ICONS[section.id]] || ICONS.apps), h("span", { class: "status-bar__tab-label" }, h("span", {}, section.title)))),
      next && Glyph(next, { small: true }));
    }
    mount(searchGlyph, glyphs?.search && Glyph(glyphs.search, { small: true }));
    keys = [...tabs.querySelectorAll(":scope > .glyph")];
    for (const tab of tabs.querySelectorAll(".status-bar__tab")) {
      const on = tab.dataset.section === active;
      tab.classList.toggle("status-bar__tab--active", on);
      if (on) tab.setAttribute("aria-current", "page");
      else tab.removeAttribute("aria-current");
    }
    placePill(shown !== null && active !== shown);
    shown = active;
    fit();
  }

  /**
   * La píldora persigue a la pestaña activa cuadro a cuadro, como una gota: el borde de adelante va más rápido que el de
   * atrás (se estira a medio camino) y los dos siguen a la pestaña mientras su nombre se despliega, hasta asentarse.
   */
  let edges = null;
  let chasing = 0;
  let last = 0;
  let settle = 0;
  const target = () => {
    const tab = tabs.querySelector(".status-bar__tab--active");
    if (!tab) return null;
    const base = tabs.getBoundingClientRect();
    const r = tab.getBoundingClientRect();
    return { l: r.left - base.left, r: r.right - base.left, top: r.top - base.top, h: r.height };
  };
  const paint = () => {
    pill.style.transform = `translateX(${edges.l}px)`;
    pill.style.width = `${Math.max(0, edges.r - edges.l)}px`;
  };
  function chase(now) {
    const t = target();
    if (!t) { chasing = 0; return; }
    const dt = Math.min(64, now - last || 16.7);
    last = now;
    const k = (rate) => 1 - (1 - rate) ** (dt / 16.7); // igual a 60 o a 30 cuadros por segundo
    const right = (t.l + t.r) / 2 > (edges.l + edges.r) / 2;
    const [lead, tail] = [k(.24), k(.13)];
    edges.r += (t.r - edges.r) * (right ? lead : tail);
    edges.l += (t.l - edges.l) * (right ? tail : lead);
    pill.style.top = `${t.top}px`;
    pill.style.height = `${t.h}px`;
    if (Math.abs(t.l - edges.l) < .4 && Math.abs(t.r - edges.r) < .4) {
      edges = { l: t.l, r: t.r };
      paint();
      chasing = 0;
      return;
    }
    paint();
    chasing = requestAnimationFrame(chase);
  }
  function placePill(travel) {
    if (!tabs.querySelector(".status-bar__tab--active")) { pill.hidden = true; return; }
    pill.hidden = false;
    const still = reducedMotion();
    // Con viaje no se mide aquí: la sección nueva acaba de cambiar todo y medir ya obligaba a calcular la página entera
    // dentro del botón (118 ms al entrar a Para ti). La persecución mide en el siguiente cuadro, cuando se calcula de todos modos.
    if (travel && edges && !still) {
      if (!chasing) { last = performance.now(); chasing = requestAnimationFrame(chase); }
      // Seguro: si la ventana deja de pintar a medio viaje (tapada, minimizada), la píldora no se queda a medias.
      clearTimeout(settle);
      settle = setTimeout(() => { if (chasing) { cancelAnimationFrame(chasing); chasing = 0; placePill(false); } }, 900);
      return;
    }
    if (chasing) return; // va viajando: la persecución ya sigue a la pestaña (también si cambia de tamaño)
    const t = target();
    edges = { l: t.l, r: t.r };
    pill.style.top = `${t.top}px`;
    pill.style.height = `${t.h}px`;
    paint();
  }
  if (typeof ResizeObserver !== "undefined") new ResizeObserver(() => placePill(false)).observe(tabs);

  // Si la barra no cabe (letra grande en la Legion Go: la letra crece con el alto de la pantalla y la hora se salía por la
  // derecha), cede en pasos, midiendo de verdad: 1) «Buscar» queda en la lupa y lo abierto en su ▶; 2) menos aire;
  // 3) sin el número de la batería; 4) sin la palabra «orbital» (queda el planeta); 5) sin los glifos Q/E junto a las
  // pestañas (el pie ya dice «Q E Sección»); 6) pestañas y hora un poco más chicas. La hora nunca se va.
  const TIGHT = 6;
  // M5 (ronda 3): también cuenta que un lado no quepa en su mitad (Alexa, el Wi-Fi y los controles a la derecha): antes se
  // salía hacia las secciones y se encimaba en «TV en vivo» y la E. Las secciones siguen al centro y la barra cede.
  const overflows = () => {
    const t = tabs.getBoundingClientRect();
    const air = parseFloat(getComputedStyle(el).columnGap) / 2 || 0; // al menos medio hueco entre cada lado y las secciones
    return time.getBoundingClientRect().right > el.getBoundingClientRect().right + 1
      || time.parentElement.getBoundingClientRect().left < t.right + air
      || searchSlot.getBoundingClientRect().right > t.left - air;
  };
  let fitting = 0;
  /** IN3-A: el hueco de Buscar mide lo que mide plegado (abierto, crece encima del aire de su derecha). */
  const open = () => search.matches(":hover, :focus-visible, .is-focused");
  function fit() {
    cancelAnimationFrame(fitting);
    fitting = requestAnimationFrame(() => {
      if (!open()) searchSlot.style.width = `${search.offsetWidth}px`;
      for (let i = 1; i <= TIGHT; i++) el.classList.remove(`status-bar--tight-${i}`);
      for (let i = 1; i <= TIGHT && overflows(); i++) el.classList.add(`status-bar--tight-${i}`);
      placePill(false);
    });
  }
  // La barra mide lo mismo aunque cambie la letra (Ajustes → Tamaño del texto): se observa también lo de adentro.
  if (typeof ResizeObserver !== "undefined") {
    const watch = new ResizeObserver(fit);
    [el, tabs, search, time, time.parentElement].forEach((node) => watch.observe(node));
  }

  /**
   * BR-C y AR-2 (Fernando, 15 dic 2026): lo que ya aprendiste se retira. `section`: LB/RB quedan invisibles en su hueco (las
   * secciones no se recorren) y asoman al usarlos; `search`: la tecla de Buscar se va (vuelve al enfocar la lupa). Solo con el
   * mando o el teclado; con el mouse o el dedo, como siempre (status-bar.css).
   */
  function setLearned({ section = false, search: searchKey = false } = {}) {
    el.classList.toggle("status-bar--learn-section", section);
    el.classList.toggle("status-bar--learn-search", searchKey);
    fit();
  }

  /** LB/RB asoman un rato y se desvanecen; `side` ("prev" o "next") es el que apretaste: se marca como una tecla hundida. */
  let peekTimer = 0;
  let pressTimer = 0;
  function peek(ms, side = null, pressMs = 0) {
    el.classList.add("status-bar--peek");
    clearTimeout(peekTimer);
    peekTimer = setTimeout(() => el.classList.remove("status-bar--peek"), ms);
    if (!side) return;
    const key = keys[side === "prev" ? 0 : 1];
    keys.forEach((k) => k.classList.toggle("status-bar__key--pressed", k === key));
    clearTimeout(pressTimer);
    pressTimer = setTimeout(() => keys.forEach((k) => k.classList.remove("status-bar__key--pressed")), pressMs);
  }

  function setRunning(running) {
    playing.hidden = !running;
    playing.classList.toggle("status-bar__playing--paused", !!running?.paused);
    playingTitle.textContent = running ? running.title : "";
    if (running) playing.setAttribute("aria-label", `Volver a ${running.title}${running.paused ? " (en pausa)" : ""}`);
    const kind = running?.id === "media:player" ? "video" : "game";
    if (running && kind !== liveKind) {
      liveKind = kind;
      liveIcon.classList.toggle("status-bar__live--video", kind === "video");
      mount(liveIcon, svg(kind === "video" ? ICONS.play : ICONS.gamepad));
    }
    fit();
  }

  /** Los focos: `players` es [{ player, battery }] o null (nadie lee los mandos). MN-A (Fernando, 27 nov 2026): sin
   *  controles no se enseñan (la silueta apagada era ruido); aparecen cuando llega uno. */
  function setPlayers(players) {
    padsSlot.hidden = !Array.isArray(players);
    pads.hidden = !Array.isArray(players) || !players.length;
    if (pads.hidden) return fit();
    lights.forEach((light, i) => {
      const battery = players[i]?.battery;
      light.classList.toggle("pad-lights__light--on", !!players[i]);
      // CF-2: el que nunca mandó nada (heard: false), atenuado, como el iPhone; uno de Windows (heard: null) no se sabe.
      light.classList.toggle("pad-lights__light--quiet", players[i]?.heard === false);
      for (const [level, cls] of Object.entries(PAD_LIGHT)) light.classList.toggle(cls, battery === level);
    });
    const label = padsLabel(players);
    padsName.textContent = label;
    pads.setAttribute("aria-label", `${label} · Jugadores`);
    fit();
  }

  function setSystem({ wifi: info, alexa_last: alexaLast, online = true, players }) {
    if (players !== undefined) setPlayers(players);
    offline.hidden = online !== false;
    wifi.hidden = !info;
    if (info) {
      const icon = wifi.firstElementChild;
      icon.classList.toggle("wifi--weak", info.signal < 40);
      icon.classList.toggle("wifi--fair", info.signal >= 40 && info.signal < 70);
      wifi.title = `${info.ssid || "Wi-Fi"} · ${info.signal}%`;
    }
    alexa.hidden = !alexaLast;
    alexa.classList.toggle("assistant--live", !!alexaLast && Date.now() / 1000 - alexaLast < ALEXA_LIVE_SECONDS);
  }

  function pulseAlexa() {
    alexa.hidden = false;
    alexa.classList.remove("assistant--heard");
    void alexa.offsetWidth;
    alexa.classList.add("assistant--live", "assistant--heard");
    alexaLabel.textContent = "Te escuché";
    clearTimeout(heardTimer);
    heardTimer = setTimeout(() => { alexa.classList.remove("assistant--heard"); alexaLabel.textContent = "Alexa"; }, 2400);
  }


  async function watchBattery() {
    if (!navigator.getBattery) return;
    try {
      const info = await navigator.getBattery();
      const update = () => {
        const pct = Math.round(info.level * 100);
        // Sin el cargador siempre se ve, tenga lo que tenga; cargando, solo debajo de 95 (Fernando, 3 nov; antes se escondía
        // de 95 para arriba también sin cargador).
        battery.hidden = batteryHidden(pct, info.charging);
        battery.classList.toggle("battery--low", pct <= 15 && !info.charging);
        battery.classList.toggle("battery--charging", info.charging);
        level.style.setProperty("--battery-level", `${pct}%`);
        bolt.style.display = info.charging ? "" : "none";
        battery.title = `${info.charging ? "Batería cargándose" : "Batería"} · ${pct} %`;
        percent.textContent = `${pct}%`;
      };
      update();
      info.addEventListener("levelchange", update);
      info.addEventListener("chargingchange", update);
    } catch { /* sin API de batería */ }
  }

  const tick = () => { time.textContent = clock(); };
  tick();
  setInterval(tick, 10_000);
  watchBattery();

  return { el, setRunning, setSystem, setSections, setLearned, peek, pulseAlexa, searchButton: search, alexaButton: alexa, padsButton: pads,
    runningButton: playing };
}

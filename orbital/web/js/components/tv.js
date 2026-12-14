import { api } from "../core/api.js";
import { BAR, barPieces, markBar, onBar } from "../core/bar.js";
import { h, mount, svg } from "../core/dom.js";
import { ICONS } from "../core/icons.js";
import { reducedMotion, settler } from "../core/motion.js";
import { measureFocusables, nextFocus } from "../core/spatial.js";
import { swipeArea, swipeSteps } from "../core/swipe.js";
import { clock } from "../core/format.js";
import { sized } from "../core/images.js";
import { airingLine, ALL, nextLine, categoriesOf, categoryHue, categoryIcon, channelLabel, channelsIn, emptyState, headMeta, initials, isShaky } from "../core/tv.js";
import { keepInView, replay, windowCells } from "./browse.js";
import { Badge, Chip, EmptyState, ErrorState, Eyebrow } from "./ui.js";
import { Button } from "./button.js";
import { rememberedMap } from "../core/storage.js";

const FRESH_MS = 4000; // lo que llegó hace menos que esto no se vuelve a pedir al volver a la sección
const TYPE_MS = 1300; // tecleando un número: lo que se espera al siguiente dígito antes de sintonizar
const PREVIEW_STALL_MS = 16000; // si la miniatura no da imagen en este rato, se queda el logo (hay canales de pedazos de 10 s)
const RECENT = "recent";
/** MT-B: con la tele conectada (core/layout.js), la B «Protagonista». */
const tvLayout = () => document.documentElement.dataset.layout === "tv";
/** Un token de largo (tokens.css, «4rem») en píxeles: tv.js mide con lo mismo que dibuja tv.css (D4, ronda 1). */
function tokenPx(name) {
  const root = document.documentElement;
  const raw = getComputedStyle(root).getPropertyValue(name).trim();
  const n = parseFloat(raw) || 0;
  return raw.endsWith("rem") ? n * parseFloat(getComputedStyle(root).fontSize) : n;
}

/**
 * TV en vivo: a la izquierda, las categorías siempre a la vista («Tus canales», Todos, Noticias…); a la derecha, arriba,
 * el canal enfocado en vivo, en miniatura y sin sonido, y abajo los canales de la categoría. ↑↓ en la lista cambian de
 * categoría al instante; → pasa a los canales y ← regresa. LT/RT también cambian de categoría. A sintoniza en grande.
 * Teclear un número (como el control del cable) sintoniza ese canal.
 *
 * La miniatura es una a la vez (la del canal donde te detienes) y pasa por Orbital en la calidad más baja
 * (library/iptv_preview.py); se apaga al salir de la sección.
 *
 * En la tele (MT-B, Fernando, 11 dic 2026: la B «Protagonista»), lo mismo acomodado de otra forma: lo que está al aire a
 * pantalla completa con su velo; arriba a la izquierda «En vivo», el logo del canal y «Ver el canal»; debajo, las categorías
 * como pestañas de texto con su raya y una fila de canales grandes (la siguiente solo asoma). Ahí ←→ cambian de categoría y
 * ↓ baja a los canales; ↑ desde la primera fila sube a las categorías. A, B, X, Y, LT/RT y los números hacen lo mismo.
 *
 * Callbacks: onFocus(target | null) · onPick(target, id) (dedo, ratón o número) · onRefresh() (el botón «Buscar canales»
 * del vacío, lo mismo que X) · onOptions() (el botón «Opciones» de la tele, lo mismo que Y)
 * target = { kind: "channel", channel } | { kind: "filter", value } | { kind: "search" | "alexa" | "pads" } (la barra de arriba)
 *
 * `outside()`: las piezas de la barra de arriba (Buscar, Alexa, los controles). En la tele, ↑ desde las pestañas sube a ellas
 * (como desde el destacado del Inicio, core/bar.js); ← → van de una a otra y ↓ o B regresan a la categoría elegida.
 */
export function createTv({ onFocus, onPick, onRefresh, onOptions, outside = () => [] }) {
  const cats = h("nav", { class: "tv__cats", "aria-label": "Categorías" });
  const video = h("video", { class: "tv__video", muted: true, playsInline: true, autoplay: true, "aria-hidden": "true" });
  video.muted = true; // el atributo solo no basta para que se pueda reproducir solo
  const previewLogo = h("div", { class: "tv__preview-logo" });
  const previewBadge = h("span", { class: "tv__preview-badge" });
  const preview = h("div", { class: "tv__preview" }, previewLogo, video, previewBadge);
  const nowText = h("div", { class: "tv__now-text" });
  const now = h("div", { class: "tv__now" }, preview, nowText);
  const grid = h("div", { class: "tv__grid", role: "group", "aria-label": "Canales" });
  const viewport = h("div", { class: "browse__viewport tv__viewport" }, grid);
  const main = h("div", { class: "tv__main" }, now, viewport);
  const typed = h("div", { class: "tv__typed", hidden: true, "aria-live": "polite" });
  const notice = h("div", { class: "tv__notice", role: "status" });
  const el = h("section", { class: "tv", hidden: true, "aria-label": "TV en vivo" }, cats, main, typed, notice);

  let data = null; // lo último que contestó /api/tv
  let error = false; // no llegó la lista (el vacío es el error del catálogo, con «Reintentar»)
  let loading = false;
  let playing = null; // el canal que está al aire en el reproductor (viene del estado de Orbital)
  let fetchedAt = 0;
  let glyphs = {}; // el botón del vacío lleva la tecla que lo hace (X)
  let category = null;
  let list = []; // [{ id, title, count }]
  let channels = [];
  let focusId = "channel:0";
  const memory = rememberedMap("orbital.tv.channel"); // categoría -> canal enfocado (id); P6: sobrevive al reiniciar
  const targets = new Map();
  let digits = "";
  let typeTimer = 0;
  let previewing = null; // el canal de la miniatura
  let previewTimer = 0;
  let stallTimer = 0;
  const settle = settler({ quick: 450, held: 700 });

  // En la tele, el renglón de categorías también se corre con el dedo o la rueda: los fundidos de las orillas lo siguen.
  cats.addEventListener("scroll", () => { if (tvLayout()) showTab(null); }, { passive: true });
  swipeArea(viewport, ({ dx, dy }) => {
    if (Math.abs(dx) > Math.abs(dy) * 1.5) return handle(dx < 0 ? "pageright" : "pageleft");
    // I1 (ronda 2): de arriba abajo, el dedo recorre las filas de canales (antes solo se llegaba a los que se veían): una fila
    // por cada alto de casilla que corre el dedo; hacia arriba, las de abajo.
    if (Math.abs(dy) > Math.abs(dx) * 1.5) {
      const size = grid.querySelector(".tv__tile")?.offsetHeight || 1;
      // M6 (ronda 3): el dedo se detiene en la primera fila (en la tele seguía de largo a las pestañas y a la barra de arriba;
      // en la mano ya paraba). A las pestañas se llega tocándolas.
      for (let i = swipeSteps(dy, size); i > 0; i--) {
        if (dy > 0 && firstRow()) break;
        handle(dy < 0 ? "down" : "up");
      }
    }
  });

  /** ¿El foco está en la primera fila de canales (o fuera de ellos)? */
  function firstRow() {
    if (!focusId.startsWith("channel:")) return true;
    const first = grid.querySelector(".tv__tile");
    const node = grid.querySelector(`[data-focus-id="${focusId}"]`);
    return !first || !node || node.offsetTop <= first.offsetTop;
  }
  const allChannels = () => channelsIn(data, ALL);
  const byId = (id) => allChannels().find((c) => c.id === id) ?? null;
  const recent = () => (data?.recent || []).map(byId).filter(Boolean);

  /** Las categorías: «Recientes» (si ya viste alguno), Todos y las del servidor (con «Tus canales», tu lista de series). */
  function categories() {
    const mine = recent();
    return [...(mine.length ? [{ id: RECENT, title: "Recientes", count: mine.length }] : []), ...categoriesOf(data)];
  }
  const channelsOf = (id) => (id === RECENT ? recent() : channelsIn(data, id));

  /** Una casilla: su número y el logo (o las letras del nombre y el nombre, si no hay logo o no carga). */
  function tile(channel, i) {
    const id = `channel:${i}`;
    const fallback = h("span", { class: "tv__initials" }, initials(channel.name));
    const logo = channel.logo && h("img", { class: "tv__logo", src: channel.logo, alt: "", loading: "lazy", decoding: "async" });
    // Con logo, sin el nombre debajo (Fernando, 30 nov 2026): el logo ya lo dice, el lector de pantalla lo lee en aria-label y
    // el enfocado lo pone grande arriba. Sin logo (o si no carga), las letras y su nombre.
    const name = h("span", { class: "tv__name", hidden: !!logo && !tvLayout() }, channel.name);
    // V11 (ronda 1): en la tele cada canal dice su nombre (tv.css lo enseña aunque haya logo) y, si es de Orbital, lo que va.
    const airing = tvLayout() && channel.synthetic && channel.now?.label ? h("span", { class: "tv__tile-now" }, channel.now.label) : null;
    logo?.addEventListener("error", () => { logo.replaceWith(fallback); name.hidden = false; }, { once: true });
    return h("button", {
      class: ["tile", "tv__tile", "needs-internet", isShaky(channel) && "tile--dimmed"], type: "button", tabindex: "-1", "data-focus-id": id,
      "aria-label": channelLabel(channel), onClick: () => onPick?.(targets.get(id), id),
    }, !channel.synthetic && channel.number && Chip(String(channel.number), { plate: true, className: "tv__number" }), // sin «24/7»: lo llevaban casi todos (TV-2)
    channel.id === playing ? Badge("Al aire", { plate: true, className: "tv__flag" })
      : isShaky(channel) && Chip("Sin señal reciente", { tone: "warn", plate: true, className: "tv__flag" }),
    h("span", { class: "tv__media" }, logo || fallback),
    name, airing);
  }

  function renderCats() {
    mount(cats, list.map((c, i) => {
      const id = `cat:${i}`;
      targets.set(id, { kind: "filter", value: c.id });
      return h("button", { class: ["tv__cat", c.id === category && "tv__cat--on"], type: "button", tabindex: "-1", "data-focus-id": id, "data-hue": categoryHue(c.title),
        onClick: () => onPick?.(targets.get(id), id) },
      svg(ICONS[categoryIcon(c.title)] || ICONS.tv), h("span", { class: "tv__cat-name" }, c.title), h("span", { class: "tv__cat-count" }, String(c.count)));
    }));
  }

  function render() {
    const kept = targets.get(focusId);
    const keptChannel = kept?.kind === "channel" ? kept.channel.id : null;
    targets.clear();
    list = categories();
    if (!list.some((c) => c.id === category)) category = list.some((c) => c.id === RECENT) ? RECENT : ALL;
    channels = channelsOf(category);
    renderCats();
    // Cientos de canales no se arman todos (V4, como Juegos y las listas): cada casilla existe con su lugar y su
    // `data-focus-id`, pero lejos de la vista es un hueco; el foco, la rueda y el dedo la miden igual (browse.js).
    channels.forEach((channel, i) => targets.set(`channel:${i}`, { kind: "channel", channel }));
    for (const id of BAR) targets.set(id, { kind: id }); // la barra de arriba, con ↑ desde las pestañas (en la tele)
    mount(grid, windowCells(grid, channels.length, (i) => tile(channels[i], i),
      { focusIdOf: (i) => `channel:${i}`, slotClass: ["tv__tile", "tv__tile--slot"] }));
    const empty = emptyState(data, { loading, error });
    mount(notice, empty && emptyPiece(empty));
    main.hidden = cats.hidden = !!empty;
    if (focusId.startsWith("cat:")) focusId = `cat:${list.findIndex((c) => c.id === category)}`;
    else if (onBar(focusId)) {
      if (empty || !tvLayout()) focusId = `cat:${list.findIndex((c) => c.id === category)}`; // sin pestañas (o en la mano), a ellas
    } else {
      const again = keptChannel ? channels.findIndex((c) => c.id === keptChannel) : -1;
      const remembered = channels.findIndex((c) => c.id === memory[category]);
      focusId = `channel:${again >= 0 ? again : Math.max(0, remembered)}`;
    }
    paint();
  }

  /** El vacío o el error del catálogo (C4/C5) con su botón; con el mando lo hace X (tv-screen.js), con el dedo se toca. */
  function emptyPiece(empty) {
    if (empty.tone === "error") {
      // «Reintentar» lleva el foco (A o X lo hacen; QA 7 dic 2026: no había nada enfocado) y el pie dice su X.
      return ErrorState({ title: empty.title, text: empty.text, glyph: glyphs.alt, onRetry: () => load({ force: true }), className: "tv__message", focused: true });
    }
    const action = empty.action === "refresh" && onRefresh ? { label: "Buscar canales", glyph: glyphs.alt, onPress: () => onRefresh() } : null;
    return EmptyState({ icon: "tv", title: empty.title, text: empty.text, className: "tv__message", action });
  }

  /** Marca el foco, deja a la vista la casilla y pone la miniatura del canal donde te detienes. */
  function paint() {
    const target = targets.get(focusId);
    if (target?.kind === "channel") memory[category] = target.channel.id;
    keepInView(grid, viewport, focusId); // antes de marcar: arma la casilla enfocada si era un hueco
    for (const node of el.querySelectorAll("[data-focus-id]")) {
      const on = node.dataset.focusId === focusId;
      node.classList.toggle("is-focused", on);
      if (on) node.setAttribute("aria-current", "true");
      else node.removeAttribute("aria-current");
    }
    markBar(outside(), onBar(focusId) ? focusId : null);
    el.dataset.zone = focusId.startsWith("cat:") ? "cats" : onBar(focusId) ? "bar" : "channels";
    // La categoría enfocada (o la elegida), a la vista dentro de su lista; si quedan más abajo, la última se desvanece.
    const cat = cats.querySelector(focusId.startsWith("cat:") ? `[data-focus-id="${focusId}"]` : ".tv__cat--on");
    if (tvLayout()) showTab(cat);
    else {
      cat?.scrollIntoView({ block: "nearest" });
      cats.classList.toggle("tv__cats--more", cats.scrollTop + cats.clientHeight < cats.scrollHeight - 2);
    }
    // En los canales, el enfocado; en las categorías, el que ya se veía en la miniatura (o el al aire, o el último que viste).
    // En la tele (V10, I1: ronda 1) arriba va siempre un canal de la categoría elegida: el último que enfocaste en ella o el
    // primero. Antes se quedaba el de otra categoría y «Ver el canal» te regresaba a «Todos».
    const shown = target?.kind === "channel" ? target.channel
      : tvLayout() ? channels.find((c) => c.id === memory[category]) ?? channels[0] ?? null
        : byId(previewing) ?? byId(playing) ?? recent()[0] ?? channels[0] ?? null;
    describe(shown);
    schedulePreview(shown);
    markPeek();
    onFocus?.(target ?? null);
  }

  /** I8 (ronda 1): en la tele, la fila que solo asoma bajo el fundido no se toca (el dedo o el mouse sintonizaban un canal
   *  que casi no se ve). Se mide contra donde quedará la cuadrícula (keepInView la corre con una transición). */
  let peeking = false; // ¿quedó alguna marcada? En la mano se limpian una vez y ya no se mide nada
  function markPeek() {
    if (!tvLayout()) {
      if (peeking) { for (const node of grid.querySelectorAll(".tv__tile--peek")) node.classList.remove("tv__tile--peek"); peeking = false; }
      return;
    }
    // C11 (ronda 2): primero se lee todo y luego se escribe (antes se intercalaban: 180 relayouts con «Todos»).
    const shift = Number(grid.dataset.shift || 0);
    const bottom = viewport.clientHeight - tokenPx("--tv-row-fade");
    const nodes = [...grid.querySelectorAll(".tv__tile")];
    const peek = nodes.map((node) => node.offsetTop - shift + node.offsetHeight > bottom + 1);
    nodes.forEach((node, i) => node.classList.toggle("tv__tile--peek", peek[i]));
    peeking = peek.some(Boolean);
  }

  /** En la tele las categorías van en un renglón que corre de lado si no caben (letra grande): la pestaña enfocada (o la
   *  elegida) queda entera y lejos del fundido de la orilla, y cada orilla se desvanece solo si de ese lado queda algo. */
  function showTab(cat) {
    if (cat) {
      const room = tokenPx("--tv-tab-fade"); // el ancho del fundido (tokens.css, el mismo que dibuja tv.css)
      const box = cats.getBoundingClientRect();
      const tab = cat.getBoundingClientRect();
      const left = tab.left - box.left + cats.scrollLeft;
      const right = left + tab.width;
      let to = cats.scrollLeft;
      if (left - room < to) to = left - room;
      else if (right + room > to + cats.clientWidth) to = right + room - cats.clientWidth;
      cats.scrollLeft = Math.max(0, Math.min(to, cats.scrollWidth - cats.clientWidth));
    }
    cats.classList.toggle("tv__cats--less", cats.scrollLeft > 2);
    cats.classList.toggle("tv__cats--more", cats.scrollLeft + cats.clientWidth < cats.scrollWidth - 2);
    // V4 (ronda 3): la pestaña que cruza una orilla (o queda en su tramo transparente) se esconde entera: nunca media letra.
    const box = cats.getBoundingClientRect();
    const clear = tokenPx("--tv-tab-fade-clear");
    const lo = box.left + (cats.scrollLeft > 2 ? clear : -1);
    const hi = box.right - (cats.scrollLeft + cats.clientWidth < cats.scrollWidth - 2 ? clear : -1);
    for (const tab of cats.children) {
      const r = tab.getBoundingClientRect();
      tab.classList.toggle("tv__cat--cut", r.left < lo || r.right > hi);
    }
  }

  /** Lo que dice al lado de la miniatura: qué canal es y qué hace A. En la tele, además, su logo grande y sus botones. */
  let described = null; // lo que ya dice (canal, al aire, lo que va y los glifos): pintar otra vez lo mismo no recarga el logo
  function describe(channel) {
    const live = channel?.id === playing;
    const airing = channel?.synthetic ? airingLine(channel, clock) || channel.tagline || "Al aire todo el día" : null;
    const key = channel && [channel.id, live, airing, nextLine(channel, clock), headMeta(data), glyphs.select, glyphs.options].join("|");
    if (described?.key === key && described.channel === channel) return;
    described = channel ? { key, channel } : null;
    if (!channel) { mount(nowText); return; }
    if (channel.synthetic) { // un canal de Orbital: qué episodio va y a qué hora termina
      mount(nowText,
        Eyebrow(live ? "Al aire en grande" : channel.categories?.includes("Tus canales") ? "Tu canal" : "Canal de Orbital", { className: "tv__now-eyebrow" }),
        ...heading(channel),
        h("span", { class: "tv__now-meta tv__now-airing" }, airing),
        nextLine(channel, clock) && h("span", { class: "tv__now-meta" }, nextLine(channel, clock)),
        h("span", { class: "tv__now-hint" }, live ? "Elígelo para volver a él." : "Al elegirlo entras a media emisión, como en la tele."),
        actions(channel, live));
      return;
    }
    mount(nowText,
      Eyebrow(live ? "Al aire en grande" : "En vivo", { className: "tv__now-eyebrow" }),
      ...heading(channel),
      h("span", { class: "tv__now-meta" }, [channel.categories?.[0], channel.quality, channel.number && `Canal ${channel.number}`].filter(Boolean).join(" · ")),
      // En la tele, el renglón de «lo que va» se guarda aunque un canal en vivo no lo tenga: nada brinca (V10, ronda 1).
      tvLayout() && h("span", { class: "tv__now-meta tv__now-airing", "aria-hidden": "true" }),
      h("span", { class: "tv__now-hint" }, live ? "Elígelo para volver a él." : `Elígelo para verlo en grande · ${headMeta(data)}`),
      actions(channel, live));
  }

  /** El nombre; en la tele, el logo del canal hace de título (en la mano tv.css lo esconde; si no carga, queda el nombre). */
  function heading(channel) {
    const name = h("h2", { class: "tv__now-title" }, channel.name);
    if (!channel.logo || !tvLayout()) return [name]; // P4 (ronda 1): el logo grande solo se pide en la tele
    const logo = h("img", { class: "tv__now-logo", src: channel.logo, alt: channel.name, decoding: "async" });
    logo.addEventListener("error", () => logo.remove(), { once: true });
    return [logo, name];
  }

  /** Los botones de la tele (en la mano basta la leyenda del pie): «Ver el canal» hace lo de A; «Opciones», lo de Y, solo en
   *  uno de «Tus canales» (en los demás Y no hace nada). Con el mouse y el dedo se tocan. */
  function actions(channel, live) {
    if (!tvLayout()) return null; // P4 (ronda 1): en la mano no se arman (tv.css los escondía, pero existían)
    const mine = channel.categories?.includes("Tus canales") && String(channel.id).startsWith("mine:");
    // V20/I5 (ronda 1): «Opciones» con su nombre, en cápsula como «Ver el canal» (el redondo «···» no decía qué era y, con el
    // dedo, su nombre bajaba a otro renglón y todo el bloque brincaba 31 px).
    return h("div", { class: "button-row tv__now-actions" },
      Button({ label: live ? "Volver al canal" : "Ver el canal", glyph: glyphs.select, variant: "primary", size: "lg",
        onPress: () => { if (aim(channel)) onPick?.(targets.get(focusId), focusId); } }),
      mine && onOptions && Button({ label: "Opciones", glyph: glyphs.options, size: "lg", onPress: () => { if (aim(channel)) onOptions(); } }));
  }

  /** El foco en ese canal (en su categoría o, si no está en esta, en Todos), como si lo hubieras elegido con el mando. */
  function aim(channel) {
    if (!channels.some((c) => c.id === channel.id)) { category = ALL; focusId = "channel:0"; render(); }
    const i = channels.findIndex((c) => c.id === channel.id);
    if (i < 0) return false;
    focusId = `channel:${i}`;
    paint();
    return true;
  }

  // --- la miniatura en vivo -----------------------------------------------------------------------------------------
  function showLogo(channel, text) {
    preview.classList.remove("tv__preview--live", "tv__preview--still");
    mount(previewLogo, channel?.logo ? h("img", { src: channel.logo, alt: "" }) : h("span", { class: "tv__initials" }, initials(channel?.name || "")));
    previewBadge.textContent = text;
  }

  function stopPreview() {
    clearTimeout(previewTimer);
    clearTimeout(stallTimer);
    if (video.getAttribute("src")) {
      video.removeAttribute("src");
      video.load(); // suelta la conexión y la decodificación
    }
    preview.classList.remove("tv__preview--live");
  }

  /** Recorriendo rápido no se abre nada: la miniatura cambia cuando te detienes. Una sola a la vez. */
  function schedulePreview(channel) {
    clearTimeout(previewTimer);
    if (!channel || el.hidden || covered) return;
    if (channel.id === previewing && (video.getAttribute("src") || channel.id === playing)) return;
    showLogo(channel, "");
    previewTimer = setTimeout(() => startPreview(channel), settle());
  }

  /** Un canal de Orbital no tiene señal que enseñar: la imagen del episodio que va. */
  function showStill(channel) {
    const still = channel.now?.still;
    if (!still) return showLogo(channel, channel.now ? `Al aire · ${channel.now.label}` : "");
    showLogo(channel, `Al aire · ${channel.now.label}`);
    const img = h("img", { src: sized(still, tvLayout() ? 1280 : 640), alt: "" }); // en la tele va a pantalla completa
    img.addEventListener("error", () => showLogo(channel, `Al aire · ${channel.now.label}`), { once: true });
    preview.classList.add("tv__preview--still");
    mount(previewLogo, img);
  }

  function startPreview(channel) {
    stopPreview();
    previewing = channel.id;
    if (channel.id === playing) return showLogo(channel, "Al aire en grande"); // ya se ve en el reproductor
    if (channel.synthetic) return showStill(channel);
    if (reducedMotion()) return showLogo(channel, "");
    previewBadge.textContent = "Conectando…";
    video.src = `/api/tv/preview.m3u8?id=${encodeURIComponent(channel.id)}`;
    video.play().catch(() => {});
    stallTimer = setTimeout(() => { if (previewing === channel.id && !preview.classList.contains("tv__preview--live")) { stopPreview(); showLogo(channel, "Sin vista previa"); } }, PREVIEW_STALL_MS);
  }

  video.addEventListener("playing", () => {
    clearTimeout(stallTimer);
    preview.classList.add("tv__preview--live");
    previewBadge.textContent = "En vivo";
  });
  video.addEventListener("error", () => {
    const channel = byId(previewing);
    stopPreview();
    showLogo(channel, "Sin vista previa");
  });

  async function load({ force = false } = {}) {
    if (loading || (!force && data && Date.now() - fetchedAt < FRESH_MS)) return;
    loading = !data;
    if (loading) render();
    try {
      data = await api.tv();
      error = false;
      fetchedAt = Date.now();
      if (data.playing !== undefined && playing === null) playing = data.playing ?? null;
    } catch {
      error = true; // C5: el vacío dice qué pasó con palabras de Orbital, nunca el texto crudo del servidor
    }
    loading = false;
    render();
    scheduleAiringRefresh();
  }

  /** Los canales de Orbital cambian de episodio: al terminar lo que va, la sección se pone al día sola (antes se quedaba
   *  con el episodio que ya había acabado hasta salir y volver). */
  let airingTimer = 0;
  function scheduleAiringRefresh() {
    clearTimeout(airingTimer);
    const ends = (data?.channels || []).filter((c) => c.synthetic && c.now?.ends).map((c) => c.now.ends * 1000);
    if (!ends.length || el.hidden) return;
    const wait = Math.max(5000, Math.min(...ends) - Date.now() + 3000);
    airingTimer = setTimeout(() => { if (!el.hidden) load({ force: true }); }, Math.min(wait, 30 * 60_000));
  }

  /** Teclear un número: se junta (hasta 3 cifras) y, si no llega otro, se sintoniza ese canal. */
  function typeDigit(d) {
    digits = (digits + d).slice(-3);
    typed.hidden = false;
    typed.textContent = digits;
    clearTimeout(typeTimer);
    typeTimer = setTimeout(() => {
      const number = Number(digits);
      digits = "";
      typed.hidden = true;
      const channel = allChannels().find((c) => c.number === number);
      if (!channel) return;
      if (!channels.some((c) => c.id === channel.id)) { category = ALL; focusId = "channel:0"; render(); }
      const i = channels.findIndex((c) => c.id === channel.id);
      focusId = `channel:${i}`;
      paint();
      onPick?.(targets.get(focusId), focusId);
    }, TYPE_MS);
  }
  document.addEventListener("keydown", (event) => {
    if (el.hidden || event.ctrlKey || event.altKey || event.metaKey || !/^[0-9]$/.test(event.key)) return;
    if (document.activeElement?.matches?.("input, textarea")) return;
    event.preventDefault();
    typeDigit(event.key);
  });

  /** Otra categoría: los canales de la derecha cambian al instante; el foco se queda donde estaba (lista o canales). */
  function setCategory(id) {
    if (!id || id === category || !list.some((c) => c.id === id)) return false;
    category = id;
    grid.dataset.shift = "0";
    // Y de verdad arriba: con el foco en las categorías keepInView no corre, y la cuadrícula se quedaba corrida lo que
    // bajaste en la anterior («Orbital 24/7», con 2 canales, se veía vacía).
    grid.style.transform = "";
    if (!focusId.startsWith("cat:")) focusId = "channel:0";
    replay(main);
    render();
    return true;
  }

  function stepCategory(delta) {
    const i = list.findIndex((c) => c.id === category) + delta;
    if (i < 0 || i >= list.length) return "edge";
    if (focusId.startsWith("cat:")) focusId = `cat:${i}`;
    return setCategory(list[i].id);
  }

  /**
   * Botones. true = se movió · "edge" = nada hacia allá · "exit" = B sin a dónde volver (al Inicio) ·
   * false = no es suyo (LB/RB: cambian de sección, como en toda la app).
   */
  /** Desde la barra de arriba, de vuelta a la pestaña de la categoría elegida. */
  function toTabs() {
    focusId = `cat:${list.findIndex((c) => c.id === category)}`;
    paint();
    return true;
  }

  function handle(action) {
    const inCats = focusId.startsWith("cat:");
    // En la mano las categorías van en columna a la izquierda; en la tele, en un renglón arriba de los canales.
    const [back, forward, into, toCats] = tvLayout() ? ["left", "right", "down", "up"] : ["up", "down", "right", "left"];
    // En la barra de arriba (Buscar, Alexa, los controles): ← → entre ellas; ↓ o B, a las pestañas. A lo hace tv-screen.js.
    if (onBar(focusId)) {
      if (action === "left" || action === "right") {
        const next = nextFocus(barPieces(outside()), focusId, action);
        if (!next) return "edge";
        focusId = next;
        paint();
        return true;
      }
      if (action === "down" || action === "back") return toTabs();
      if (action === "up") return "edge";
      if (action === "pageleft" || action === "pageright") { toTabs(); return stepCategory(action === "pageleft" ? -1 : 1); }
      return false;
    }
    if (action === "pageleft" || action === "pageright") return stepCategory(action === "pageleft" ? -1 : 1);
    if (inCats) {
      if (action === back || action === forward) return stepCategory(action === back ? -1 : 1);
      if (action === into) {
        if (!channels.length) return "edge";
        const remembered = channels.findIndex((c) => c.id === memory[category]);
        focusId = `channel:${Math.max(0, remembered)}`;
        paint();
        return true;
      }
      if (action === toCats) {
        // 14 dic 2026 (Fernando: «Arregla todo lo que tienes en modo tele»): en la tele, ↑ desde las pestañas sube a la barra de
        // arriba, a la pieza más cercana sobre la pestaña (como desde el destacado del Inicio). En la mano, ← no tiene a dónde.
        const tab = cats.querySelector(`[data-focus-id="${focusId}"]`)?.getBoundingClientRect();
        const bar = tvLayout() ? barPieces(outside()) : [];
        if (!bar.length || !tab) return "edge";
        focusId = nextFocus([{ id: focusId, x: tab.left, y: tab.top, w: tab.width, h: tab.height }, ...bar], focusId, "up") ?? bar[0].id;
        paint();
        return true;
      }
      if (action === "back") return "exit";
      return false;
    }
    if (["up", "down", "left", "right"].includes(action)) {
      const rects = measureFocusables(grid).filter((r) => r.w > 0);
      const next = nextFocus(rects, focusId, action);
      if (!next) {
        if (action !== toCats) return "edge";
        focusId = `cat:${list.findIndex((c) => c.id === category)}`; // del borde izquierdo (en la tele, de arriba), a las categorías
      } else focusId = next;
      paint();
      return true;
    }
    if (action === "back") {
      focusId = `cat:${list.findIndex((c) => c.id === category)}`;
      paint();
      return true;
    }
    return false;
  }

  /** M1/I2 (ronda 1): cambió el modo de pantalla con la sección abierta: las pestañas, sus fundidos, el bloque de arriba y la
   *  imagen del episodio (de otro tamaño) se vuelven a armar. */
  addEventListener("layoutchange", () => {
    cats.scrollLeft = 0;
    cats.scrollTop = 0;
    cats.classList.remove("tv__cats--less", "tv__cats--more");
    if (el.hidden || !data) return;
    stopPreview();
    previewing = null;
    described = null;
    render();
  });

  /** P1 (ronda 1): con una pantalla completa encima (Ajustes, la ficha, Buscar) la señal se suelta; al quitarla, vuelve. */
  let covered = false;
  function setCovered(on) {
    if (on === covered) return;
    covered = on;
    if (on) { clearTimeout(previewTimer); stopPreview(); previewing = null; }
    else if (!el.hidden && data) { described = null; paint(); }
  }

  function setPlaying(id) {
    if ((id ?? null) === playing) return;
    playing = id ?? null;
    if (data) render();
  }

  /** El canal que sintonizaste sube a «Tus canales» de inmediato (el servidor lo confirma cuando da imagen). */
  function remember(channel) {
    if (!data) return;
    data.recent = [channel.id, ...(data.recent || []).filter((id) => id !== channel.id)].slice(0, 12);
    stopPreview(); // se va a ver en grande: la miniatura ya no hace falta
  }

  return {
    el, load, render, handle, setCategory, remember, setPlaying, setCovered,
    /** La flecha que entra de las categorías a los canales (en la tele van en renglón: abajo; en la mano, a la derecha). */
    get into() { return tvLayout() ? "down" : "right"; },
    // Las categorías se ven a la izquierda (LT/RT las cambian, la leyenda lo dice); el glifo es el del botón del vacío.
    // En la tele, también los de «Ver el canal» y «Opciones».
    setGlyphs: (g) => {
      glyphs = g || {};
      if (el.hidden) return;
      if (emptyState(data, { loading, error })) render();
      else if (described) describe(described.channel);
    },
    focus: (id) => { if (targets.has(id)) { focusId = id; paint(); } },
    show: () => { el.hidden = false; load(); if (data) { paint(); scheduleAiringRefresh(); } },
    hide: () => { // la barra de arriba no se queda marcada al salir de TV en vivo
      el.hidden = true; stopPreview(); previewing = null; clearTimeout(airingTimer);
      if (onBar(focusId)) { focusId = `cat:${Math.max(0, list.findIndex((c) => c.id === category))}`; markBar(outside(), null); }
    },
    get current() { return targets.get(focusId) ?? null; },
    get focusId() { return focusId; },
    get category() { return category === RECENT ? ALL : category ?? ALL; },
    get categories() { return list.length; },
    get empty() { return allChannels().length === 0; },
    /** No llegó la lista (el vacío es un error): X la vuelve a pedir en vez de buscar canales nuevos. */
    get failed() { return emptyState(data, { loading, error })?.action === "retry"; },
    get playing() { return playing; },
    get onAir() { return playing !== null && targets.get(focusId)?.channel?.id === playing; },
    get atStart() { return focusId.startsWith("cat:"); },
  };
}

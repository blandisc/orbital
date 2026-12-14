import { api } from "../core/api.js";
import { motion } from "../core/motion.js";
import { Badge, Chip, EmptyState, ErrorState, Eyebrow, LineSkeleton } from "./ui.js";
import { AddonMark } from "./addon-mark.js";
import { Button } from "./button.js";
import { bytes } from "../core/format.js";
import { cloudLine, isOwnSource, languageLine, pendingRequest, plainFacts, versionGroups, versionRows, versionStart, versionStep,
  yoursAside } from "../core/watch.js";
import { h, hideAfterExit, mount, svg } from "../core/dom.js";
import { ICONS } from "../core/icons.js";
import { Flag, Flags } from "./flag.js";
import { cloudSay, requestLabel } from "../core/menus.js";
import { serverDetail } from "../core/notices.js";

/**
 * «Versión» (Y en la ficha): un panel que sube desde abajo, encima de la ficha. Lo normal es no necesitarlo: «Ver»
 * arranca solo con la recomendada. Aquí, una fila por IDIOMA DE AUDIO (tu idioma primero, luego el original y los
 * demás) y en cada una solo las calidades que hay, la mejor de cada una. Abajo, en una línea, cómo sabemos el idioma
 * de la enfocada (lo dice el nombre, el sitio, es el original, tal vez, comprobado). X enseña todas las de esa fila y
 * calidad con su nombre técnico, como el iPhone.
 * En un episodio, LB/RB: «Solo este episodio» o «Desde aquí» (la serie sigue con el idioma de la que elijas).
 * Las que Real-Debrid todavía no tiene van abajo, en su propio grupo «Hay que pedirlas · tardan» (T8-A, plan v5): A no
 * las reproduce (solo daría el video de aviso de Real-Debrid), las pide y avisa; si ya están pedidas, dicen cómo van.
 *   ↑/↓ idioma · ◀/▶ calidad · A ver (o pedir) · X ver todas las de esa calidad · LB/RB alcance · B volver a la ficha
 */
/** FI-9: lo que abre X, con su número y su calidad: «ver las 23 en 1080p» (antes «Todas las de aquí»). */
const seeAll = (opt) => `ver las ${opt.all.length} en ${opt.res}`;
const sentence = (t) => t.charAt(0).toUpperCase() + t.slice(1);
/** FI-8 (24 nov): los datos de una calidad, cada uno entero: el que no cabe en el renglón se suelta completo (sources.css ·
 *  version__facts) en vez de cortarse a media palabra («5,9 GB · Dolby Visi…» a 1280). */
const Facts = (list) => h("span", { class: "version__facts" }, list.map((f) => h("span", { class: "version__fact" }, f)));

/** PT7: la misma frase corta que el iPhone (los días, solo en «¿Qué es esto?», como peor caso). */
const ASK_WAIT = "La nube las baja por ti: suele tardar de minutos a horas.";

export function createSources({ onPlay, onAsk, onFirstAsk, requests = () => [], onMove, onClose, onChange, glyphs = () => ({}) }) {
  // R2: arriba, la etiqueta del sistema (Eyebrow, turquesa), no el salmón del arte.
  const heading = Eyebrow("Elige la versión", { tag: "div", className: "sources__heading" });
  const title = h("h2", { class: "sources__title" });
  const subtitle = h("div", { class: "sources__subtitle" });
  // Un episodio: ¿esta versión es solo para él o la serie sigue así? (LB/RB; como «Solo este | Desde aquí» del iPhone).
  const scopeRow = h("div", { class: "sources__scope", hidden: true });
  const list = h("div", { class: "sources__list", role: "group" });
  // El fundido solo donde hay más (revisión 2, punto 11): arriba si ya bajaste (antes la fila de arriba se cortaba en seco) y
  // abajo si falta algo; al llegar al final, la última fila («Ver los demás») se ve entera, sin velo.
  const edges = () => {
    list.classList.toggle("sources__list--up", list.scrollTop > 2);
    list.classList.toggle("sources__list--down", list.scrollTop + list.clientHeight < list.scrollHeight - 2);
  };
  list.addEventListener("scroll", edges, { passive: true });
  /** Lleva lo enfocado a la vista FUERA del fundido (3 rem, sources.css): `scrollIntoView` lo dejaba a medias bajo el velo
   *  (la fila de arriba cortada al subir; «Ver los demás» con el velo encima al llegar abajo). Cerca de una orilla, hasta
   *  la orilla: así la primera y la última fila quedan enteras y su fundido se apaga. Hacia donde vas manda: si a la lista le
   *  sobra menos que el fundido (6 px en 1280×800 con cuatro idiomas), «cerca de arriba» también era «cerca de abajo» y ganaba
   *  arriba: la última fila («Ver los demás») nunca subía y se quedaba cortada bajo el velo (Fernando, 14 nov). */
  function reveal(el) {
    if (!el) return;
    // En la tele el fundido es de --space-16 (sources.css; V4, ronda 2: con 3 rem la fila enfocada quedaba 20 px bajo el velo).
    const rem = parseFloat(getComputedStyle(document.documentElement).fontSize) || 16;
    const fade = (document.documentElement.dataset.layout === "tv" ? 4 : 3) * rem;
    const box = list.getBoundingClientRect(), r = el.getBoundingClientRect();
    const max = Math.max(0, list.scrollHeight - list.clientHeight);
    let top = list.scrollTop;
    if (r.top - box.top < fade) top += r.top - box.top - fade;
    else if (box.bottom - r.bottom < fade) top += r.bottom - box.bottom + fade;
    top = Math.max(0, Math.min(max, top));
    const down = top > list.scrollTop;
    if (down && max - top < fade) top = max;
    else if (top < fade) top = 0;
    else if (max - top < fade) top = max;
    if (Math.abs(top - list.scrollTop) > 1) list.scrollTo({ top, behavior: motion() });
  }
  new MutationObserver(() => requestAnimationFrame(edges)).observe(list, { childList: true });
  const why = h("div", { class: "sources__why", role: "status" });
  // FI-10 (24 nov): sin versiones o con error, las piezas del catálogo (EmptyState / ErrorState) con su siguiente paso; antes
  // un renglón ámbar suelto y un «Reintentar» aparte.
  const status = h("div", { class: "sources__status", hidden: true });
  // LN1 (como `AddonQuietLine(retry:)` del iPhone): «No contestó a tiempo: Torrentio» con «Reintentar» (Y), que le pregunta
  // otra vez a todos. Lo que el lento traiga después se suma solo (`late`).
  const quietLine = h("div", { class: "sources__quiet", role: "status", hidden: true });
  let quiet = [];
  const panel = h("div", { class: ["side-panel__panel", "sources__panel"] },
    h("div", { class: "sources__head" }, heading, title, subtitle, scopeRow), quietLine, status, list, why);
  const el = h("section", { class: ["side-panel", "side-panel--bottom", "sources"], hidden: true, "aria-label": "Versión",
    onClick: (e) => e.target === el && close() }, panel);

  let request = null; // { kind, id, video_id, title, item }
  let recommended = null; // la que pone «Ver» (el servidor lo dice: con «Continuar», la de antes)
  let fromHere = false; // «Desde aquí»: la serie sigue con el idioma de la versión que elijas
  let found = [];
  let rows = []; // versionRows(found): [{ code, name, role, options: [{ res, source, proof, all }] }]
  let groups = { now: [], ask: [] }; // las filas de cada grupo (Al instante / Hay que pedirlas), antes de esconder «Más idiomas»
  let opened = { now: false, ask: false }; // PT-V: «Más idiomas» abierto en ese grupo
  let at = { row: 0, col: 0 };
  let cells = []; // los botones, rows × options
  let cell = null; // X: la fila y calidad abiertas (todas las de ahí); null = las filas
  let index = 0; // dentro de `cell`
  let items = [];
  let token = 0;
  let cancelExit = () => {};

  const facts = (src) => [bytes(src.size), ...plainFacts(src)].filter(Boolean); // R3: en palabras de todos los días
  const state = (src) => (src.requested ? ["Al instante · la pediste", "good"] : isOwnSource(src) || src.cached ? ["Al instante", "good"]
    : src.debrid ? ["Tarda en empezar", "warn"] : [src.addon, null]);
  // T8-A: ¿ya se pidió? (la libreta, por la huella de la versión). Lo olvidado y la lápida no cuentan.
  const asked = (src) => (src?.hash ? (requests() || []).find((q) => q.hash === src.hash && q.state !== "gone") : null);
  const askState = (src) => {
    const known = asked(src);
    // RX2-A: lo ya pedido dice cómo va («Bajando · 42 %»), no «Por pedir».
    // PT4 (Fernando, 4 nov): ámbar solo para lo que necesita tu atención; pedir, en cola o bajando van en gris.
    // PT11: «Bajando en la nube · 42 %» en todos lados.
    if (known?.state === "downloading") return [`Bajando en la nube · ${Math.round(known.percent || 0)} %`, null];
    if (known) return [cloudSay(requestLabel(known), known.service), // «TorBox no lo dejó bajar» con TorBox
      known.state === "ready" ? "good" : ["refused", "no_peers", "too_many"].includes(known.state) ? "warn" : null];
    return ["↓ Por pedir", null];
  };
  // N2-A (Fernando, 4 nov; escenarios 24 y 30): la que pediste, o la trae un paquete tuyo, y sigue en camino. Su tarjeta va
  // con las de arriba (nunca en «Hay que pedirlas») y dice cómo va («Bajando en la nube · 40 %»); A abre el pedido, nunca lo
  // pide otra vez. Como el iPhone (`requested_pending`).
  const pending = (src) => pendingRequest(asked(src));
  const isAsk = (r) => !!rows[r]?.ask;
  // De qué complemento viene (Ⓣ Torrentio, Ⓒ Comet, la pieza para los demás), junto a la calidad; lo tuyo no lleva.
  const mark = (src) => (src && !isOwnSource(src) ? AddonMark(src.addon_kind) : null);

  let start = { row: 0, col: 0 }; // dónde está la recomendada (una versión con dos idiomas sale en dos filas: se marca una)
  // La recomendada es la que pone «Ver» (con «Continuar», la de antes); si el servidor no lo dice, la primera.
  const best = () => found.find((s) => s.id === recommended) || found[0];

  /** PT-V (Fernando, 4 nov): tus idiomas arriba y, en cada grupo, una fila «Más idiomas» que abre el resto (como el iPhone).
   *  Si un grupo no trae nada de tus idiomas, o la recomendada está en lo demás, se ven todas. */
  function compose() {
    const out = [];
    for (const g of ["now", "ask"]) {
      const list = groups[g].map((row) => (g === "ask" ? { ...row, ask: true } : row));
      const main = list.filter((row) => !row.more), extra = list.filter((row) => row.more);
      const all = opened[g] || !main.length || extra.length < 2 || extra.some((row) => row.options.some((o) => o.source === best()));
      out.push(...(all ? list : main));
      if (!all) out.push({ code: "more", name: "Más idiomas", role: `${extra.length} idiomas`, ask: g === "ask", moreOf: g,
        names: extra.map((row) => row.name), options: [{ res: "Más idiomas", more: true, source: null, all: [] }] });
    }
    return out;
  }

  /** A en «Más idiomas»: se abren los de ese grupo y el foco va al primero que apareció. */
  function openMore(r) {
    const g = rows[r]?.moreOf;
    if (!g) return;
    opened[g] = true;
    rows = compose();
    at = { row: Math.min(r, rows.length - 1), col: 0 };
    renderRows();
    reveal(cells[at.row]?.[at.col]);
    onChange?.();
  }

  function option(opt, r, c) {
    if (opt.more) {
      return h("button", { class: ["version", "version--more", r === at.row && c === at.col && "is-focused"], type: "button",
        "aria-label": `Más idiomas: ${rows[r].names.join(", ")}`,
        onClick: () => (r === at.row && c === at.col ? openMore(r) : focus({ row: r, col: c })) },
      h("span", { class: "version__res" }, "Ver los demás"),
      Facts([rows[r].names.slice(0, 3).join(", ") + (rows[r].names.length > 3 ? "…" : "")]));
    }
    const [label, tone] = rows[r].ask || pending(opt.source) ? askState(opt.source) : state(opt.source);
    const recommended = r === start.row && c === start.col && opt.source === best();
    const button = h("button", {
      class: ["version", r === at.row && c === at.col && "is-focused"], type: "button",
      "aria-label": [rows[r].name, opt.res, recommended && "Recomendada"].filter(Boolean).join(" · "),
      onClick: () => (r === at.row && c === at.col ? act(opt.source, rows[r].ask) : focus({ row: r, col: c })),
      // Clic derecho o dedo sostenido: «Ver las N en 1080p», lo de X (con el dedo no hay pie que lo diga).
      onContextmenu: opt.all.length > 1 ? (event) => { event.preventDefault(); focus({ row: r, col: c }); handle("alt"); } : null,
    },
    // La recomendada: un destello antes de la calidad, como el iPhone (VersionListRow · sparkles), no la cápsula «Recomendada»
    // en la esquina, que tapaba la marca del complemento en las tarjetas angostas (T12, revisión del 10 nov).
    h("span", { class: "version__top" },
      recommended && h("span", { class: "version__badge", title: "Recomendada", "aria-hidden": "true" }, svg(ICONS.spark)),
      h("span", { class: ["version__res", opt.res === "4K" && "version__res--4k"] }, opt.res), mark(opt.source)),
    h("span", { class: ["version__state", tone && `version__state--${tone}`] }, label),
    Facts([...facts(opt.source).slice(0, 2), opt.proof === "maybe" && "tal vez"].filter(Boolean)),
    // Fernando, 4 nov: que se entienda qué quiere decir (antes «¿Otro episodio?» y «¿Otro título?»).
    opt.source.other_episode ? Chip("Parece de otra temporada", { tone: "warn", className: "version__other" })
      : opt.source.other_title && Chip(request?.kind === "series" ? "Puede ser otra serie" : "Puede ser otra película",
        { tone: "warn", className: "version__other" }));
    return button;
  }

  function renderRows() {
    cells = rows.map((row, r) => row.options.map((opt, c) => option(opt, r, c)));
    const firstAsk = rows.findIndex((row) => row.ask);
    mount(list, rows.flatMap((row, r) => [r === firstAsk && h("div", { class: "versions__ask", role: "presentation" },
      h("span", { class: "versions__ask-title" }, "Hay que pedirlas · tardan"),
      h("span", { class: "versions__ask-hint" }, ASK_WAIT)),
    h("div", { class: "versions__row", role: "group", "aria-label": row.name },
      h("div", { class: "versions__lang" },
        h("span", { class: "versions__name" }, row.moreOf ? null : Flag(row.code), row.name),
        (row.role || row.options.every((o) => o.proof === "maybe")) &&
          h("span", { class: "versions__role" }, row.role || "Tal vez")),
      h("div", { class: "versions__options" }, cells[r]))].filter(Boolean)));
    describe();
  }

  /** Las banderas de los audios que sí trae (los «tal vez» no): una versión con dos audios lleva las dos. */
  const sureFlags = (src) => Flags((src.audio_langs || []).filter((l) => l.proof !== "maybe").map((l) => l.code));

  /** La línea de abajo: lo que trae la enfocada y cómo lo sabemos. */
  function describe() {
    const opt = rows[at.row]?.options[at.col];
    if (!opt) return mount(why);
    if (opt.more) return mount(why, h("span", { class: "sources__why-langs" }, rows[at.row].names.join(", ")));
    const src = opt.source;
    const more = opt.all.length > 1 ? `X: ${seeAll(opt)}` : ""; // FI-9: qué hace X («las 23 de aquí» no lo decía)
    mount(why,
      h("span", { class: "sources__why-langs" }, ...sureFlags(src), languageLine(src, rows[at.row].code) || src.languages?.join(" + ") || "No dice idioma"),
      h("span", { class: "sources__why-more" }, [src.other_episode ? "El nombre dice otra temporada" : src.other_title && "El nombre no dice este título", cloudLine(src), src.site, more].filter(Boolean).join(" · ")));
  }

  function renderCell() {
    const opt = rows[cell.row].options[cell.col];
    items = opt.all;
    mount(list, h("div", { class: "sources__group", role: "group", "aria-label": `${rows[cell.row].name} · ${opt.res}` },
      h("div", { class: "sources__group-title" }, Flag(rows[cell.row].code), `${rows[cell.row].name} · ${opt.res}`),
      ...items.map((src, i) => {
        const [label, tone] = isAsk(cell.row) || pending(src) ? askState(src) : state(src);
        return h("button", { class: ["source", i === index && "is-focused"], type: "button", role: "listitem",
          onClick: () => (i === index ? act(src, isAsk(cell.row)) : setIndex(i)) },
        h("span", { class: ["source__res", src.resolution === "4K" && "source__res--4k"] }, src.resolution || "SD"),
        h("span", { class: "source__main" },
          h("span", { class: "source__chips" }, Chip(label, { tone }), ...facts(src).map((f) => Chip(f)), mark(src)),
          h("span", { class: "source__release" }, ...sureFlags(src), languageLine(src, rows[cell.row].code)),
          h("span", { class: "source__release" }, [src.release, src.site].filter(Boolean).join(" · "))));
      })));
    mount(why);
  }

  function focus(next) {
    if (next.row === at.row && next.col === at.col) return;
    cells[at.row]?.[at.col]?.classList.remove("is-focused");
    at = next;
    const button = cells[at.row]?.[at.col];
    button?.classList.add("is-focused");
    reveal(button);
    describe();
    onMove?.();
  }

  function setIndex(i) {
    const next = Math.max(0, Math.min(items.length - 1, i));
    if (next === index) return;
    const buttons = list.querySelectorAll(".source");
    buttons[index]?.classList.remove("is-focused");
    index = next;
    buttons[index]?.classList.add("is-focused");
    reveal(buttons[index]);
    onMove?.();
  }

  function play(src) {
    if (!src || !request) return;
    onPlay({ ...request, source: src.id, remember: isEpisode() && fromHere, source_chosen: true }); // a mano: SL-1 no la cambia
  }

  /** A en una versión: verla o, si hay que pedirla (T8-A), pedir justo esa (o ver cómo va su pedido). */
  function act(src, ask) {
    if (!ask && !pending(src)) return play(src);
    if (!src || !request) return;
    const known = asked(src);
    onAsk?.({ ...request, hash: src.hash, known, instead: known ? readyInstead() : null });
  }

  /** RX2-A: la que ya arranca en tus idiomas, la misma que pondría «Ver» (la recomendada, si arranca ya): «Latino · 720p». */
  function readyInstead() {
    const src = best();
    const r = rows.findIndex((row) => !row.ask && row.options.some((o) => o.source === src));
    if (!src || r < 0 || !(src.cached || isOwnSource(src))) return null;
    const opt = rows[r].options.find((o) => o.source === src);
    return { label: `${rows[r].name} · ${opt.res}`, play: { ...request, source: src.id } };
  }

  let failed = false; // sin fuentes o con error: A reintenta y el pie lo dice

  /** Mientras se busca (Fernando, 6 nov: «el parrafito sin info»): las filas de «Versión» en gris con su forma, quietas, en
   *  lugar de «Buscando dónde verlo…»: dos idiomas, el primero con dos calidades. Como `VersionsSkeleton` del iPhone. */
  const skeleton = () => h("div", { class: "versions__skeleton", role: "status", "aria-label": "Buscando versiones" },
    [2, 1].map((count) => h("div", { class: "versions__row", "aria-hidden": "true" },
      h("div", { class: "versions__lang" }, LineSkeleton({ className: "versions__skeleton-name" }), LineSkeleton({ className: "versions__skeleton-role" })),
      h("div", { class: "versions__options" }, Array.from({ length: count }, () => h("div", { class: ["version", "version--skeleton"] },
        LineSkeleton({ className: "versions__skeleton-res" }), LineSkeleton({ className: "versions__skeleton-state" }),
        LineSkeleton({ className: "versions__skeleton-facts" })))))));

  const isEpisode = () => request?.kind === "series" && !!request?.video_id;

  function renderScope() {
    scopeRow.hidden = !isEpisode();
    const option = (on, label) => (on ? Badge(label) : Chip(label));
    mount(scopeRow, isEpisode() ? [option(!fromHere, "Solo este episodio"), option(fromHere, "Desde aquí")] : []);
  }

  function renderQuiet(names) {
    quiet = names;
    quietLine.hidden = !names.length;
    mount(quietLine, names.length ? [h("span", { class: "sources__quiet-text" }, `No contestó a tiempo: ${names.join(", ")}`),
      Button({ label: "Reintentar", glyph: glyphs().options, onPress: () => retry() })] : []);
  }

  /** «Reintentar»: se le pregunta otra vez a todos. */
  async function retry() {
    if (!request) return;
    onMove?.();
    await api.sourcesRetry(request.kind, request.id, request.video_id).catch(() => {});
    if (request) open(request);
  }

  /** Un complemento lento llegó tarde con versiones (evento «sources-late»): «Versión» las suma, si es este video. */
  function late(event) {
    if (el.hidden || !request || cell) return;
    if ((request.video_id || request.id) !== event?.video_id) return;
    open(request);
  }

  async function open(req) {
    request = req;
    renderQuiet([]);
    fromHere = false;
    renderScope();
    failed = false;
    const mine = ++token;
    cancelExit();
    found = [];
    rows = [];
    cell = null;
    title.textContent = req.title || "";
    subtitle.textContent = "";
    mount(list, skeleton());
    mount(why);
    mount(status);
    const started = performance.now();
    // Si falla otra vez enseguida, que se note que sí lo intentó (antes nada cambiaba en pantalla).
    const settle = () => new Promise((resolve) => setTimeout(resolve, Math.max(0, 600 - (performance.now() - started))));
    status.hidden = true; // los esqueletos ya dicen que se está buscando
    list.hidden = false;
    el.hidden = false;
    try {
      const data = await api.stremioSources(req.kind, req.id, req.video_id);
      if (mine !== token) return;
      if (!Array.isArray(data?.sources)) throw new Error("No pude leer las versiones. Intenta de nuevo.");
      found = data.sources;
      renderQuiet(Array.isArray(data.quiet) ? data.quiet : []);
      recommended = data.recommended?.id ?? null;
      if (!title.textContent && data.meta?.title) title.textContent = data.meta.title;
      const prefs = { audio: data.audio, spanish: data.spanish, plan: data.plan || [], recommended: data.recommended?.id }; // su SD nunca se esconde
      const split = versionGroups(found, asked); // la nube aún no la tiene: se pide (salvo lo que ya viene en camino, N2-A)
      groups = { now: versionRows(split.now, prefs), ask: versionRows(split.ask, prefs) };
      opened = { now: false, ask: false };
      rows = compose();
      at = versionStart(rows, best());
      start = { ...at };
      // PT7 (Fernando, 4 nov): sin nada al instante, el aviso del iPhone arriba: «Real-Debrid aún no tiene este título.»
      // FI-10: sin versiones no se explica «Al instante» (no hay ninguna).
      const aside = yoursAside(groups, prefs); // LN1: «Hay latino, pero hay que pedirlo a la nube»
      subtitle.textContent = !rows.length ? "" : !groups.now.length ? "Tu nube aún no tiene este título. Se piden y te aviso cuando estén."
        : aside ? `${aside}: está abajo, en «Hay que pedirlas».`
        : rows.some((row) => row.ask)
          ? "«Al instante»: arranca en segundos. Las de abajo, la nube primero las baja: se piden y te avisa." // RX4-A
          : "«Al instante»: arranca en segundos.";
      status.hidden = !!rows.length;
      list.hidden = !rows.length; // sin filas, la lista no guarda su aire de abajo
      // Ni la nube tiene a quién pedírsela (las que sí, salen en «Hay que pedirlas»): el paso que queda es buscar otra vez.
      mount(status, rows.length ? null : EmptyState({ icon: "search", title: "No encontré dónde ver esto",
        text: "Tus complementos no lo tienen, ni para pedirlo a la nube. A veces aparece días después.",
        action: { label: "Buscar otra vez", glyph: glyphs().select, onPress: () => request && open(request) } }));
      failed = !rows.length;
      renderRows();
      if (rows.some((row) => row.ask)) onFirstAsk?.(); // RX3-A: «Así funciona», una sola vez
    } catch (err) {
      if (mine !== token) return;
      await settle();
      if (mine !== token) return;
      mount(list); // sin esqueletos: el porqué y «Reintentar»
      list.hidden = true;
      status.hidden = false;
      // C5: qué pasó y por qué (el servidor lo explica en palabras de Orbital: sin internet, sin complementos…); A lo intenta
      // otra vez. «Ver» de la ficha no se pierde.
      mount(status, ErrorState({ title: "No pude buscar las versiones", text: serverDetail(err) || "Revisa tu internet y vuelve a intentarlo.",
        glyph: glyphs().select, onRetry: () => request && open(request) }));
      failed = true;
    }
    onChange?.(); // el pie cambia: con la lista, «Ver con esta»; sin ella, «Reintentar»
  }

  function close() {
    if (el.hidden) return;
    token++;
    cancelExit = hideAfterExit(el, "side-panel--leaving", 300);
    onClose?.();
  }

  function handle(action) {
    if (el.hidden || el.classList.contains("side-panel--leaving")) return false;
    if (action === "menu") return false; // ☰ abre el menú desde cualquier pantalla
    if (cell) { // X: todas las de una fila y calidad
      if (action === "back" || action === "alt") {
        cell = null;
        renderRows();
        onChange?.();
      } else if (action === "options") close();
      else if (action === "up") setIndex(index - 1);
      else if (action === "down") setIndex(index + 1);
      else if (action === "select") act(items[index], isAsk(cell.row));
      return true;
    }
    if (action === "options" && quiet.length) retry(); // LN1: Y «Reintentar» mientras dice «No contestó a tiempo»
    else if (action === "back" || action === "options") close();
    else if ((action === "prevsection" || action === "nextsection") && isEpisode()) {
      fromHere = action === "nextsection";
      renderScope();
      onChange?.(); // el pie: «Solo este episodio» / «Desde aquí»
    } else if (["up", "down", "left", "right"].includes(action) && rows.length) focus(versionStep(rows, at, action));
    else if (action === "alt" && rows[at.row]?.options[at.col]?.all.length) {
      cell = { ...at };
      index = 0;
      renderCell();
      onChange?.(); // el pie: «Volver a los idiomas»
    } else if (action === "select") {
      if (failed && request) open(request); // sin fuentes o con error: A reintenta
      else if (rows[at.row]?.moreOf) openMore(at.row);
      else act(rows[at.row]?.options[at.col]?.source, isAsk(at.row));
    }
    return true;
  }

  /** Pistas del pie mientras el panel está abierto. */
  const hints = (g) => {
    const verb = (r, src) => (rows[r]?.moreOf ? "Ver más idiomas" : !isAsk(r) ? "Ver con esta" : asked(src) ? "Ver su pedido" : "Pedir a la nube");
    if (cell) {
      return [{ glyph: g.select, label: verb(cell.row, items[index]) }, items.length > 1 && { glyph: g.rows, label: "Otra versión" },
        { glyph: g.back, label: "Volver a los idiomas", end: true }].filter(Boolean);
    }
    // FI-10: el botón de la pieza ya lo dice (con su glifo): el pie no lo repite.
    if (!rows.length) return [failed && { glyph: g.select, label: status.querySelector(".empty-state--error") ? "Reintentar" : "Buscar otra vez", offscreen: true },
      { glyph: g.back, label: "Atrás", end: true }].filter(Boolean);
    const here = rows[at.row]?.options[at.col];
    const many = here?.all.length > 1;
    return [{ glyph: g.select, label: verb(at.row, rows[at.row]?.options[at.col]?.source) }, rows.length > 1 && { glyph: g.rows, label: "Idioma" },
      rows.some((r) => r.options.length > 1) && { glyph: g.sides, label: "Calidad" },
      many && { glyph: g.alt, label: sentence(seeAll(here)), secondary: true },
      isEpisode() && { glyph: g.section, label: fromHere ? "Desde aquí" : "Solo este episodio", secondary: true },
      quiet.length && { glyph: g.options, label: "Reintentar", offscreen: true }, // el botón ya lo dice
      { glyph: g.back, label: "Atrás", end: true }].filter(Boolean);
  };

  return { el, open, close, handle, hints, late, get isOpen() { return !el.hidden && !el.classList.contains("side-panel--leaving"); } };
}

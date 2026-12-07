// ¿Lo enfocado, ya crecido, choca con lo de arriba o queda cortado? (Fernando, 7 dic 2026: «checa que cuando crece un póster que
// lo seleccionas no choque con lo de arriba. Eso chécalo en todos casos que crece».) Lo usa
// tests/smoke/test_design_guards.py · test_focus_growth_never_hits_what_is_above.
//
// Espera a que la pieza enfocada quede quieta (su caja igual varios cuadros seguidos, no un tiempo fijo) y mide:
//  · choque: su caja visible (la pieza crecida con su órbita) contra todo lo que está arriba de ella sin crecer: el texto (cada
//    renglón), las otras piezas, imágenes, botones y chips, y las barras con fondo. «Arriba» es lo que tiene su centro arriba
//    del borde de arriba de la pieza sin crecer y no baja más que ella (un fondo o un contenedor no cuentan).
//  · corte: un contenedor que la recorta (overflow) o un fundido (mask-image con degradado) que la apaga en su orilla.
// Lo de arriba que ya no se ve (opacidad 0, recortado, bajo un fundido) no cuenta: no hay con qué chocar.
async () => {
  const HOSTS = ".card, .tile, .band__poster, .foryou-mosaic__tile, .calendar__cell, .person-chip, .episode, .rail__item, .title__review";
  // Lo que crece dentro de la pieza (la pieza misma no siempre: en el reparto crece la foto, en un episodio su imagen).
  const GROWN = ":scope > .orbit, :scope .episode__thumb, :scope .episode__thumb > .orbit, :scope .person-chip__photo, :scope .rail__tile";
  const SOLIDS = "img, video, svg, canvas, .button, .chip, .pill, .badge, .filter-chip, .segmented, .glyph, .keyboard__key, .tv__cat";
  const TOL = 1;
  const frame = () => new Promise((r) => requestAnimationFrame(() => r()));
  const css = (el) => getComputedStyle(el);
  const shown = (el) => {
    const r = el.getBoundingClientRect();
    return r.width > 0 && r.height > 0 && css(el).visibility !== "hidden" && !el.closest("[hidden], .is-parked");
  };
  const union = (rs) => rs.reduce((a, b) => ({ left: Math.min(a.left, b.left), top: Math.min(a.top, b.top), right: Math.max(a.right, b.right), bottom: Math.max(a.bottom, b.bottom) }));
  const plain = (r) => ({ left: r.left, top: r.top, right: r.right, bottom: r.bottom });
  const boxOf = (el) => {
    const rects = [el, ...el.querySelectorAll(GROWN)].filter((n) => n.getClientRects().length).map((n) => plain(n.getBoundingClientRect()));
    return rects.length ? union(rects) : { left: 0, top: 0, right: 0, bottom: 0 };
  };
  const nameOf = (el) => (el.getAttribute("aria-label") || el.textContent || "").trim().replace(/\s+/g, " ").slice(0, 40);
  const where = (el) => {
    const bits = [];
    for (let a = el; a && a !== document.body && bits.length < 3; a = a.parentElement) {
      const c = [...a.classList].find((k) => !k.startsWith("is-") && !k.includes("--")) || "";
      if (c) bits.unshift(c);
    }
    return bits.join(" › ");
  };

  // La capa (el hijo de <body>) de algo, y si en un punto lo de arriba es de su misma capa: una pantalla encima (la ficha sobre el
  // Inicio) tapa lo de abajo, que ya no cuenta. La pieza enfocada y su órbita no tapan (encimarse con ella es el choque).
  const layerOf = (n) => { while (n && n.parentElement && n.parentElement !== document.body) n = n.parentElement; return n; };
  let skip = null;
  const onTop = (el, x, y) => {
    const top = document.elementsFromPoint(x, y).find((s) => !(skip && (skip.contains(s) || s.closest(".orbit"))));
    return !top || layerOf(top) === layerOf(el);
  };
  const focused = [...document.querySelectorAll(".is-focused")].filter((el) => {
    if (!el.matches(HOSTS) || !shown(el) || el.parentElement.closest(".is-focused:is(" + HOSTS + ")")) return false;
    const r = el.getBoundingClientRect();
    return onTop(el, Math.min(Math.max((r.left + r.right) / 2, 1), innerWidth - 1), Math.min(Math.max((r.top + r.bottom) / 2, 1), innerHeight - 1));
  });
  if (!focused.length) return { pieces: 0, hits: [], cuts: [] };

  // Quieta: la caja de cada pieza (y la de su fila) igual seis cuadros seguidos; a lo más 4 s.
  const key = () => focused.map((el) => Object.values(boxOf(el)).map((v) => v.toFixed(1)).join(",")).join("|");
  let last = "", same = 0;
  const t0 = performance.now();
  while (same < 6 && performance.now() - t0 < 4000) {
    await frame();
    const k = key();
    if (k === last) same += 1; else { last = k; same = 0; }
  }

  // ── Fundidos: el alfa de un mask-image de degradados lineales en un punto (la capa de arriba se suma a las de abajo). ──
  const probe = document.createElement("div");
  probe.style.cssText = "position:absolute;left:0;top:0;visibility:hidden;pointer-events:none;height:0";
  const probeIn = document.createElement("div");
  probe.append(probeIn);
  document.body.append(probe);
  const lengthOf = (text, total) => {
    if (/^-?[\d.]+%$/.test(text)) return parseFloat(text) / 100 * total;
    if (/^-?[\d.]+px$/.test(text)) return parseFloat(text);
    probe.style.width = `${total}px`;
    probeIn.style.width = text;
    return probeIn.getBoundingClientRect().width;
  };
  const splitTop = (s) => {
    const out = []; let depth = 0, cur = "";
    for (const ch of s) {
      if (ch === "(") depth += 1;
      if (ch === ")") depth -= 1;
      if (ch === "," && depth === 0) { out.push(cur.trim()); cur = ""; } else cur += ch;
    }
    if (cur.trim()) out.push(cur.trim());
    return out;
  };
  const alphaOfColor = (c) => {
    if (c === "transparent") return 0;
    const m = c.match(/rgba?\(([^)]*)\)/);
    if (!m) return 1;
    const parts = m[1].split(/[,/ ]+/).filter(Boolean);
    return parts.length >= 4 ? parseFloat(parts[3]) : 1;
  };
  const layers = (value) => {
    const out = [];
    for (const layer of splitTop(value)) {
      const m = layer.match(/^linear-gradient\((.*)\)$/s);
      if (!m) { out.push(null); continue; }
      const args = splitTop(m[1]);
      let angle = 180;
      if (/deg$/.test(args[0]) || /^to /.test(args[0])) {
        const d = args.shift();
        angle = d.endsWith("deg") ? parseFloat(d) : ({ "to top": 0, "to right": 90, "to bottom": 180, "to left": 270 })[d] ?? 180;
      }
      const stops = args.map((a) => {
        const cm = a.match(/^(rgba?\([^)]*\)|transparent|#[0-9a-f]+|[a-z]+)\s*(.*)$/i);
        const rest = cm ? cm[2] : "";
        return { alpha: alphaOfColor(cm ? cm[1] : a), pos: splitTop(rest.replace(/\s+(?![^(]*\))/g, ",")).filter(Boolean) };
      });
      out.push({ angle: ((angle % 360) + 360) % 360, stops });
    }
    return out;
  };
  const gradientAlpha = (g, rect, x, y) => {
    let total, t;
    if (g.angle === 180) { total = rect.height; t = y - rect.top; }
    else if (g.angle === 0) { total = rect.height; t = rect.bottom - y; }
    else if (g.angle === 90) { total = rect.width; t = x - rect.left; }
    else if (g.angle === 270) { total = rect.width; t = rect.right - x; }
    else return 1;
    const pts = [];
    g.stops.forEach((s, i) => {
      if (!s.pos.length) pts.push({ alpha: s.alpha, at: null, i });
      for (const p of s.pos) pts.push({ alpha: s.alpha, at: lengthOf(p, total), i });
    });
    if (pts[0].at === null) pts[0].at = 0;
    if (pts[pts.length - 1].at === null) pts[pts.length - 1].at = total;
    for (let i = 1; i < pts.length; i += 1) {
      if (pts[i].at === null) {
        let j = i; while (pts[j].at === null) j += 1;
        const a = pts[i - 1].at, b = pts[j].at;
        for (let k = i; k < j; k += 1) pts[k].at = a + (b - a) * (k - i + 1) / (j - i + 1);
      }
      pts[i].at = Math.max(pts[i].at, pts[i - 1].at);
    }
    if (t <= pts[0].at) return pts[0].alpha;
    for (let i = 1; i < pts.length; i += 1) {
      if (t <= pts[i].at) {
        const span = pts[i].at - pts[i - 1].at;
        return span <= 0 ? pts[i].alpha : pts[i - 1].alpha + (pts[i].alpha - pts[i - 1].alpha) * (t - pts[i - 1].at) / span;
      }
    }
    return pts[pts.length - 1].alpha;
  };
  const maskCache = new Map();
  const maskAlpha = (el, x, y) => {
    const value = css(el).maskImage || css(el).webkitMaskImage;
    if (!value || value === "none") return 1;
    if (!maskCache.has(el)) maskCache.set(el, layers(value));
    const rect = el.getBoundingClientRect();
    let a = 0;
    for (const g of maskCache.get(el)) {
      const v = g ? gradientAlpha(g, rect, x, y) : 1;
      a = v + a * (1 - v); // mask-composite: add
    }
    return a;
  };
  // Lo que se ve de un rectángulo: recortado por los contenedores con overflow; y si un fundido lo apaga.
  const visible = (el, rect, stop) => {
    let r = plain(rect), alpha = 1;
    for (let a = el; a && a !== document.documentElement; a = a.parentElement) {
      const cs = css(a);
      if (cs.display === "none" || cs.visibility === "hidden") return null;
      alpha *= parseFloat(cs.opacity);
      if (a === stop) continue;
      if (a !== el && !(cs.overflowX === "visible" && cs.overflowY === "visible" && !/paint|strict|content/.test(cs.contain))) {
        const c = a.getBoundingClientRect();
        r = { left: Math.max(r.left, c.left), top: Math.max(r.top, c.top), right: Math.min(r.right, c.right), bottom: Math.min(r.bottom, c.bottom) };
      }
    }
    if (alpha < .05 || r.right - r.left < 2 || r.bottom - r.top < 2) return null;
    if (!onTop(el, (Math.max(r.left, 0) + Math.min(r.right, innerWidth)) / 2, (Math.max(r.top, 0) + Math.min(r.bottom, innerHeight)) / 2)) return null;
    r.left = Math.max(r.left, 0); r.top = Math.max(r.top, 0); r.right = Math.min(r.right, innerWidth); r.bottom = Math.min(r.bottom, innerHeight);
    if (r.right - r.left < 2 || r.bottom - r.top < 2) return null;
    // El fundido: se mira la orilla de abajo (la que tocaría la pieza que sube).
    const cx = (r.left + r.right) / 2, by = r.bottom - 1;
    for (let a = el; a && a !== document.documentElement; a = a.parentElement) {
      if (maskAlpha(a, cx, by) < .15) return null;
    }
    return r;
  };

  const hits = [], cuts = [], near = [];
  for (const el of focused.filter((n) => n.isConnected && n.classList.contains("is-focused") && shown(n))) {
    skip = el;
    const grown = boxOf(el);
    // Sin crecer: la misma pieza sin transform (se quita un momento, sin transición, y se regresa igual).
    const moved = [el, ...el.querySelectorAll(GROWN)];
    const saved = moved.map((n) => [n.style.transition, n.style.transform, n.style.scale, n.style.translate]);
    moved.forEach((n) => { n.style.transition = "none"; n.style.transform = "none"; n.style.scale = "none"; n.style.translate = "none"; });
    const natural = boxOf(el);
    moved.forEach((n, i) => { n.style.transform = saved[i][1]; n.style.scale = saved[i][2]; n.style.translate = saved[i][3]; });
    void el.getBoundingClientRect();
    moved.forEach((n, i) => { n.style.transition = saved[i][0]; });
    const piece = nameOf(el);
    const kind = where(el);
    const above = (r) => (r.top + r.bottom) / 2 < natural.top && r.bottom <= natural.bottom && r.right > grown.left + TOL && r.left < grown.right - TOL;
    let nearest = null;
    const report = (what, r) => {
      if (!(r.right > grown.left + TOL && r.left < grown.right - TOL)) return; // lo que se ve de él, no su caja entera
      const px = r.bottom - grown.top;
      if (!nearest || px > nearest.px) nearest = { against: what, px: Math.round(px * 10) / 10 };
      if (px > TOL) hits.push({ piece, kind, against: what, px: Math.round(px * 10) / 10, grownTop: Math.round(grown.top), naturalTop: Math.round(natural.top), room: Math.round((natural.top - r.bottom) * 10) / 10,
        box: [r.left, r.top, r.right, r.bottom].map(Math.round), grown: [grown.left, grown.top, grown.right, grown.bottom].map(Math.round) });
    };
    const mine = (n) => el.contains(n) || n.contains(el) || n.closest(".orbit, .scroll-cue, [aria-hidden='true'].focus-mark");
    // El texto, renglón por renglón.
    const walker = document.createTreeWalker(document.body, NodeFilter.SHOW_TEXT);
    const range = document.createRange();
    const seenText = new Set();
    for (let t = walker.nextNode(); t; t = walker.nextNode()) {
      if (!t.textContent.trim()) continue;
      const host = t.parentElement;
      if (!host || mine(host) || host.closest("script, style, template, title")) continue;
      if (alphaOfColor(css(host).color) < .05) continue;
      range.selectNodeContents(t);
      for (const line of range.getClientRects()) {
        if (line.width < 1 || line.height < 1 || !above(line)) continue;
        const r = visible(host, line);
        if (!r) continue;
        const label = `«${t.textContent.trim().replace(/\s+/g, " ").slice(0, 32)}» (${where(host)})`;
        if (seenText.has(label + r.bottom)) continue;
        seenText.add(label + r.bottom);
        report(label, r);
      }
    }
    // Las otras piezas, imágenes, botones, chips y barras con fondo.
    for (const n of document.querySelectorAll(`${HOSTS}, ${SOLIDS}, [class*="__bar"], [class*="__head"], [class*="__tabs"]`)) {
      if (mine(n) || !n.getClientRects().length) continue;
      const rect = n.getBoundingClientRect();
      if (!above(rect)) continue;
      if (n.matches('[class*="__bar"], [class*="__head"], [class*="__tabs"]')) {
        const cs = css(n);
        if (alphaOfColor(cs.backgroundColor) < .05 && cs.backgroundImage === "none" && !/blur/.test(cs.backdropFilter)) continue;
      }
      const r = visible(n, rect);
      if (r) report(`${n.matches(HOSTS) ? "la pieza" : n.tagName.toLowerCase() === "img" ? "la imagen" : "la caja"} ${nameOf(n) ? `«${nameOf(n)}» ` : ""}(${where(n)})`, r);
    }
    // Cortada: overflow o fundido de sus contenedores.
    for (let a = el.parentElement; a && a !== document.documentElement; a = a.parentElement) {
      const cs = css(a);
      const r = a.getBoundingClientRect();
      const sides = [];
      if (cs.overflowY !== "visible" || /paint|strict|content/.test(cs.contain)) {
        if (grown.top < r.top - TOL) sides.push(`arriba ${Math.round(r.top - grown.top)} px`);
        if (grown.bottom > r.bottom + TOL) sides.push(`abajo ${Math.round(grown.bottom - r.bottom)} px`);
      }
      if (cs.overflowX !== "visible" || /paint|strict|content/.test(cs.contain)) {
        if (grown.left < r.left - TOL) sides.push(`izquierda ${Math.round(r.left - grown.left)} px`);
        if (grown.right > r.right + TOL) sides.push(`derecha ${Math.round(grown.right - r.right)} px`);
      }
      const cx = (grown.left + grown.right) / 2, cy = (grown.top + grown.bottom) / 2;
      for (const [side, x, y] of [["arriba", cx, grown.top + 2], ["abajo", cx, grown.bottom - 2], ["izquierda", grown.left + 2, cy], ["derecha", grown.right - 2, cy]]) {
        const alpha = maskAlpha(a, x, y);
        if (alpha < .9) sides.push(`fundido ${side} (se ve al ${Math.round(alpha * 100)} %)`);
      }
      if (sides.length) cuts.push({ piece, kind, by: where(a), sides });
    }
    near.push({ piece, grown: Math.round(grown.top), natural: Math.round(natural.top), nearest });
    if (grown.top < -TOL || grown.bottom > innerHeight + TOL || grown.left < -TOL || grown.right > innerWidth + TOL) cuts.push({ piece, kind, by: "la ventana", sides: [] });
  }
  probe.remove();
  hits.sort((a, b) => b.px - a.px);
  return { pieces: focused.length, names: focused.map(nameOf), hits, cuts, near };
}

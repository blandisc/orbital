// G1 · Aire parejo, medido en píxeles (7 dic 2026; como EvenAir.swift del iPhone): de la tinta del contenido al borde del fondo
// de su pieza. Recibe [selector, modo] y devuelve, por cada pieza a la vista con fondo propio, su aire de cada lado en px.
// La tinta:
// - del texto, su caja de mayúscula: de lo alto de la «H» a la línea base (las colas de g, p, y y los acentos no cuentan; así
//   lo centra Inter y así lo mide glyph_align.js);
// - de un ícono (svg), su caja: la cuadrícula en la que está dibujado (como el rectángulo de alineación de un SF Symbol; el
//   aire de adentro del dibujo es del ícono, no de la pieza); de una imagen, su caja;
// - de una pieza de adentro con fondo propio (una tecla, una casilla) o que se enfoca (un renglón, un botón), su caja.
// modo "both": lo de una cápsula, un botón o una tecla, centrado: izquierda = derecha y arriba = abajo.
// modo "block": una tarjeta, una hoja o un panel, alineado al inicio: arriba = abajo y a la derecha al menos lo de la izquierda.
([selector, mode]) => {
  const shown = (el) => {
    for (let a = el; a; a = a.parentElement) {
      const s = getComputedStyle(a);
      if (s.display === "none" || s.visibility === "hidden" || parseFloat(s.opacity) < 0.05) return false;
    }
    return true;
  };
  const alpha = (c) => { const m = c.match(/rgba?\(([^)]*)\)/); if (!m) return c === "transparent" ? 0 : 1; const p = m[1].split(/[\s,/]+/).filter(Boolean); return p.length > 3 ? parseFloat(p[3]) : 1; };
  const hasFill = (el) => {
    const s = getComputedStyle(el);
    return alpha(s.backgroundColor) > 0.05 || (s.backgroundImage && s.backgroundImage !== "none") || parseFloat(s.borderTopWidth) > 0.5;
  };
  const canvas = document.createElement("canvas").getContext("2d");
  const metrics = new Map();
  // Las medidas de la letra, tomadas a 1000 px (el lienzo las da en píxeles enteros: a 29 px se equivocaba en uno) y llevadas a
  // su tamaño.
  const capBox = (el) => {
    const s = getComputedStyle(el);
    const font = `${s.fontStyle} ${s.fontWeight} 1000px ${s.fontFamily}`;
    if (!metrics.has(font)) {
      canvas.font = font;
      const m = canvas.measureText("H");
      metrics.set(font, { cap: m.actualBoundingBoxAscent / 1000, asc: m.fontBoundingBoxAscent / 1000, desc: m.fontBoundingBoxDescent / 1000 });
    }
    const size = parseFloat(s.fontSize), m = metrics.get(font);
    return { cap: m.cap * size, asc: m.asc * size, desc: m.desc * size };
  };
  // Un renglón o un botón de adentro cuenta por su caja aunque esté en reposo: es la que se ilumina al enfocarlo.
  const TARGET = "button, [role=button], [role=menuitem], .sheet__item, .version, .source";
  const out = [];
  for (const el of document.querySelectorAll(selector)) {
    if (!shown(el) || !hasFill(el)) continue;
    const R = el.getBoundingClientRect();
    if (R.width < 8 || R.height < 8 || R.bottom < 0 || R.top > innerHeight || R.right < 0 || R.left > innerWidth) continue;
    const ink = { left: Infinity, top: Infinity, right: -Infinity, bottom: -Infinity, lead: "", tail: "" };
    const add = (l, t, r, b, kind = "texto") => {
      [l, r] = [Math.max(l, R.left), Math.min(r, R.right)];
      [t, b] = [Math.max(t, R.top), Math.min(b, R.bottom)];
      if (r - l < .5 || b - t < .5) return;
      if (l < ink.left - .5) ink.lead = kind;
      if (r > ink.right + .5) ink.tail = kind;
      ink.left = Math.min(ink.left, l); ink.top = Math.min(ink.top, t); ink.right = Math.max(ink.right, r); ink.bottom = Math.max(ink.bottom, b);
    };
    // Lo que cuelga de una esquina (el glifo del mando en la orilla de un botón redondo, un listón): un adorno que se sale de la
    // pieza a propósito, no su contenido.
    const hanging = (n) => {
      if (n.nodeType !== 1 || !/absolute|fixed/.test(getComputedStyle(n).position)) return false;
      const r = n.getBoundingClientRect();
      return r.left < R.left - .5 || r.top < R.top - .5 || r.right > R.right + .5 || r.bottom > R.bottom + .5;
    };
    const walker = document.createTreeWalker(el, NodeFilter.SHOW_TEXT | NodeFilter.SHOW_ELEMENT,
      { acceptNode: (n) => (hanging(n) ? NodeFilter.FILTER_REJECT : NodeFilter.FILTER_ACCEPT) });
    while (walker.nextNode()) {
      const node = walker.currentNode;
      if (node.nodeType === 1) {
        if (!shown(node)) continue;
        const tag = node.tagName.toLowerCase();
        if (tag === "svg" || ["img", "video", "canvas"].includes(tag) || (node.closest("svg") === null && (hasFill(node) || node.matches(TARGET)))) {
          const r = node.getBoundingClientRect();
          add(r.left, r.top, r.right, r.bottom, tag === "img" ? "imagen" : tag === "svg" ? "ícono" : "pieza");
        }
        continue;
      }
      if (!node.textContent.trim() || !shown(node.parentElement)) continue;
      const m = capBox(node.parentElement);
      const ls = parseFloat(getComputedStyle(node.parentElement).letterSpacing) || 0;
      const range = document.createRange();
      // Sin los espacios de las orillas (no se ven).
      const text = node.textContent;
      const start = text.length - text.trimStart().length, end = text.trimEnd().length;
      range.setStart(node, start); range.setEnd(node, end);
      for (const line of range.getClientRects()) {
        if (line.width < 1) continue;
        const scale = line.height / (m.asc + m.desc || line.height);
        const base = line.top + m.asc * scale;
        add(line.left, base - m.cap * scale, line.right - Math.max(0, ls), base);
      }
    }
    if (!isFinite(ink.left)) continue;
    const name = [...el.classList].filter((c) => !/is-focused|--focused/.test(c)).slice(0, 2).join(".") || el.tagName.toLowerCase();
    out.push({
      where: name, text: (el.getAttribute("aria-label") || el.textContent || "").trim().replace(/\s+/g, " ").slice(0, 40), mode,
      focused: el.classList.contains("is-focused"), lead: ink.lead, tail: ink.tail,
      // Si lo de adentro se recorre, la orilla de abajo corta el contenido a propósito: no hay aire que medir ahí.
      scrolls: [el, ...el.querySelectorAll("*")].some((n) => n.scrollHeight > n.clientHeight + 2 && /auto|scroll/.test(getComputedStyle(n).overflowY)),
      left: +(ink.left - R.left).toFixed(2), right: +(R.right - ink.right).toFixed(2),
      top: +(ink.top - R.top).toFixed(2), bottom: +(R.bottom - ink.bottom).toFixed(2),
    });
  }
  return out;
}

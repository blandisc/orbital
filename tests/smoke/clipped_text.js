// Busca texto cortado a la mitad en la pantalla: un renglón que asoma solo en parte por arriba o por abajo de lo que lo
// recorta (un contenedor con overflow, la ventana). Un renglón que queda entero fuera (una fila que se desliza, el tercer
// renglón de un line-clamp) no cuenta: eso es a propósito; tampoco lo que tapa otra capa (una ficha encima de las filas) ni lo
// que se desvanece en el borde de una máscara (la fila siguiente que asoma). Devuelve [{ text, where, cut, kind }] (cut: px que
// faltan). Lo usan las pruebas de humo (test_ui_smoke.py) y el recorrido de capturas.
// `kind` (4 dic 2026: «Beetlejui… el…» y el año bajo el marco de la saga pasaron como «sin cortes»):
// - "mitad": un renglón partido arriba o abajo (lo de siempre);
// - "lado": un renglón que se sale por un lado de un ancestro con overflow hidden (y no se desvanece en una máscara);
// - "elipsis": el navegador puso «…» (text-overflow: ellipsis en un renglón o un line-clamp que no alcanza). La «…» que pone
//   fitLines (ui.js) en palabra entera es a propósito y no cuenta (ya no desborda).
() => {
  const SLACK = 2; // px: el antialias del borde no es un corte
  const ELLIPSIS = 4; // px que le faltan a una caja para que el navegador le ponga «…»
  const shown = (el) => {
    for (let a = el; a; a = a.parentElement) {
      const s = getComputedStyle(a);
      if (s.display === "none" || s.visibility === "hidden" || parseFloat(s.opacity) < 0.05) return false;
    }
    return true;
  };
  const clips = (el) => {
    let box = { top: 0, bottom: innerHeight, left: 0, right: innerWidth };
    for (let a = el.parentElement; a && a !== document.documentElement; a = a.parentElement) {
      const s = getComputedStyle(a);
      if (/hidden|clip|auto|scroll/.test(s.overflowY)) {
        const r = a.getBoundingClientRect();
        const margin = s.overflowY === "clip" ? parseFloat(s.overflowClipMargin) || 0 : 0;
        box = { ...box, top: Math.max(box.top, r.top - margin), bottom: Math.min(box.bottom, r.bottom + margin) };
      }
      // De lado solo cuenta un recorte que no se puede recorrer (hidden/clip): una fila con scroll se desliza a propósito.
      if (/hidden|clip/.test(s.overflowX)) {
        const r = a.getBoundingClientRect();
        box = { ...box, left: Math.max(box.left, r.left), right: Math.min(box.right, r.right) };
      }
    }
    return box;
  };
  /** ¿El navegador le puso «…»? Un renglón con text-overflow: ellipsis más ancho que su caja, o un line-clamp que no alcanza. */
  const ellipsized = (el) => {
    const s = getComputedStyle(el);
    const clamp = s.webkitLineClamp && s.webkitLineClamp !== "none";
    // Más de ELLIPSIS px: la tinta de una letra gruesa («Steam» en negritas) o el aire del interlineado no son un corte.
    if (clamp) return el.scrollHeight > el.clientHeight + ELLIPSIS || el.scrollWidth > el.clientWidth + ELLIPSIS;
    if (s.textOverflow !== "ellipsis" || !s.whiteSpace.startsWith("nowrap")) return false;
    // En un renglón basta una fracción de píxel para la «…» («GameCu…»: 113,4 px en 113; scrollWidth, entero, decía 113): se
    // mide el texto con un Range contra la caja sin su relleno.
    const range = document.createRange();
    range.selectNodeContents(el);
    const room = el.getBoundingClientRect().width - parseFloat(s.paddingLeft) - parseFloat(s.paddingRight);
    return range.getBoundingClientRect().width > room + .05;
  };
  const masked = (el) => {
    for (let a = el; a && a !== document.documentElement; a = a.parentElement) {
      const s = getComputedStyle(a);
      if ((s.maskImage && s.maskImage !== "none") || (s.webkitMaskImage && s.webkitMaskImage !== "none")) return true;
    }
    return false;
  };
  const name = (el) => {
    const parts = [];
    for (let a = el; a && parts.length < 3 && a !== document.body; a = a.parentElement) {
      const cls = [...a.classList].filter((c) => !/--focused|is-focused/.test(c))[0];
      if (cls) parts.unshift(cls);
    }
    return parts.join(" > ");
  };
  const found = [];
  const seen = new Set();
  const report = (el, text, cut, kind) => {
    const key = `${kind}|${name(el)}|${text.trim().slice(0, 40)}`;
    if (!seen.has(key)) { seen.add(key); found.push({ text: text.trim().slice(0, 60), where: name(el), cut: Math.round(cut), kind }); }
  };
  const walker = document.createTreeWalker(document.body, NodeFilter.SHOW_TEXT);
  while (walker.nextNode()) {
    const node = walker.currentNode;
    const el = node.parentElement;
    if (!el || !node.textContent.trim() || !shown(el)) continue;
    const range = document.createRange();
    range.selectNodeContents(node);
    const box = clips(el);
    // El «…» lo pone la caja que recorta (el texto o un ancestro cercano con el line-clamp o la elipsis). Cuenta aunque la fila
    // vaya bajo una máscara (el Inicio entero lo está): la «…» se ve igual.
    for (let a = el, hops = 0; a && hops < 3; a = a.parentElement, hops++) {
      if (ellipsized(a)) {
        const r = a.getBoundingClientRect();
        const top = r.width && r.height && document.elementFromPoint(Math.min(innerWidth - 1, Math.max(0, r.left + 4)), Math.min(innerHeight - 1, Math.max(0, r.top + 4)));
        if (top && (a.contains(top) || top.contains(a)) && r.bottom > box.top && r.top < box.bottom) report(a, a.textContent, Math.max(1, a.scrollWidth - a.clientWidth + a.scrollHeight - a.clientHeight), "elipsis");
        break;
      }
    }
    if (masked(el)) continue; // se desvanece en una máscara: a propósito
    for (const line of range.getClientRects()) {
      if (line.height < 4 || line.width < 4) continue;
      const inside = Math.min(line.bottom, box.bottom) - Math.max(line.top, box.top);
      if (inside <= SLACK) continue; // entero fuera: a propósito
      // ¿Se ve de verdad? Lo que está debajo de otra capa no cuenta.
      const x = Math.min(innerWidth - 1, Math.max(0, line.left + Math.min(line.width / 2, 12)));
      const y = Math.max(line.top, box.top) + inside / 2;
      const top = document.elementFromPoint(x, y);
      if (!top || !(el.contains(top) || top.contains(el))) continue;
      const cut = Math.max(box.top - line.top, line.bottom - box.bottom);
      if (cut > SLACK) report(el, node.textContent, cut, "mitad");
      // De lado: asoma en parte (no entero fuera, que es una fila que se desliza).
      const across = Math.min(line.right, box.right) - Math.max(line.left, box.left);
      const side = Math.max(box.left - line.left, line.right - box.right);
      if (across > SLACK && side > SLACK) report(el, node.textContent, side, "lado");
    }
  }
  return found;
}

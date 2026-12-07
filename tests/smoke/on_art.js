// G4 · Los datos no van encima del arte y el nombre se dice una vez (7 dic 2026; como DesignRulesTests+Decide/OnArt del iPhone).
// Recorre cada tarjeta o entrada a la vista (un póster, una portada, una escena) y devuelve:
// - over: cada texto a la vista que cae encima de su arte (más de la mitad de su renglón sobre la imagen), con su clase y si
//   parece un dato (una fecha, un episodio, «en N días», una hora, un año, una duración, una cifra);
// - twice: las piezas que dicen su propio nombre dos veces (en texto, o en el logo y otra vez en texto).
// Los textos del lector de pantalla (aria-label, .sr-only) no cuentan: no se ven.
() => {
  const PIECES = ".card, .shelf__stage, .match__card, .collection, .entrada, .tile:not(.tile--console)";
  const ART = ".card__image, .shelf__stage-art, .match__art, .collection__poster, .collection__art, img[class*='art'], img[class*='poster'], img[class*='still'], img[class*='cover']";
  const DATA = /(\bT\d+\s*·?\s*E\d+\b|\bE\d+\b|\ben \d+ d[ií]as?\b|\b(hoy|mañana|ayer)\b|\b\d{1,2}(:\d{2})\b|\b\d{1,2} (ene|feb|mar|abr|may|jun|jul|ago|sep|oct|nov|dic)\b|\b(19|20)\d{2}\b|\b\d+ ?(min|h)\b|\bquedan?\b|\d+ ?%)/i;
  const shown = (el) => {
    for (let a = el; a; a = a.parentElement) {
      const s = getComputedStyle(a);
      if (s.display === "none" || s.visibility === "hidden" || parseFloat(s.opacity) < 0.05) return false;
    }
    return true;
  };
  const onScreen = (r) => r.width > 4 && r.height > 4 && r.right > 0 && r.bottom > 0 && r.left < innerWidth && r.top < innerHeight;
  const hidden = (el) => el.closest(".sr-only, [aria-hidden='true'] .sr-only");
  const norm = (t) => t.normalize("NFD").replace(/[\u0300-\u036f]/g, "").toLowerCase().replace(/[^a-z0-9]+/g, " ").trim();
  const cls = (el) => [...el.classList].filter((c) => !/is-focused|--focused|--loaded|--instant/.test(c))[0] || el.tagName.toLowerCase();
  const over = [], twice = [];
  for (const piece of document.querySelectorAll(PIECES)) {
    if (!shown(piece) || !onScreen(piece.getBoundingClientRect())) continue;
    // El arte de respaldo de Orbital (el cielo con un planeta, img/placeholders/) no es arte que tapar: sobre él van el nombre
    // y su dato a propósito (P4-1, test_every_card_says_what_it_is).
    const arts = [...piece.querySelectorAll(ART)].filter((a) => shown(a) && onScreen(a.getBoundingClientRect())
      && ![a, ...a.querySelectorAll("img")].some((i) => /\/img\/placeholders\//.test(i.getAttribute("src") || "")));
    const said = [];
    const name = norm(piece.getAttribute("aria-label") || "");
    const walker = document.createTreeWalker(piece, NodeFilter.SHOW_TEXT);
    while (walker.nextNode()) {
      const node = walker.currentNode, el = node.parentElement;
      const text = node.textContent.trim();
      if (!text || !el || hidden(el) || !shown(el)) continue;
      const range = document.createRange();
      range.selectNodeContents(node);
      const lines = [...range.getClientRects()].filter(onScreen);
      if (!lines.length) continue;
      said.push({ text, el });
      for (const art of arts) {
        const a = art.getBoundingClientRect();
        const area = lines.reduce((s, l) => s + l.width * l.height, 0);
        const on = lines.reduce((s, l) => s + Math.max(0, Math.min(l.right, a.right) - Math.max(l.left, a.left))
          * Math.max(0, Math.min(l.bottom, a.bottom) - Math.max(l.top, a.top)), 0);
        if (on > area / 2) {
          over.push({ piece: cls(piece), name: piece.getAttribute("aria-label") || "", text: text.slice(0, 40), where: cls(el), data: DATA.test(text) });
          break;
        }
      }
    }
    // El nombre, dos veces: dos textos a la vista que son el nombre de la pieza, o el logo (su alt) y el nombre en texto.
    if (name.length >= 3) {
      const logos = [...piece.querySelectorAll("img[alt]")].filter((i) => shown(i) && onScreen(i.getBoundingClientRect()) && norm(i.alt) === name);
      const texts = said.filter((s) => norm(s.text) === name);
      if (texts.length + Math.min(logos.length, 1) > 1) {
        twice.push({ piece: cls(piece), name: piece.getAttribute("aria-label"), where: [...texts.map((t) => cls(t.el)), ...logos.slice(0, 1).map(() => "logo")] });
      }
    }
  }
  return { over, twice };
}

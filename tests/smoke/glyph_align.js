// Mide cada tecla (.glyph) a la vista (A1, 6 dic 2026; versión de la auditoría `align.js`): el centro de su letra contra el
// centro de su caja (la letra va recortada a su mayúscula en `.glyph__text`, así su caja es la mayúscula) y, si va junto a un
// ícono en la misma fila (la lupa de Buscar), el centro de la tecla contra el del ícono, y sus altos.
() => {
  const shown = (el) => {
    const r = el.getBoundingClientRect();
    if (r.width < 1 || r.height < 1 || r.bottom < 0 || r.top > innerHeight || r.right < 0 || r.left > innerWidth) return false;
    for (let a = el; a; a = a.parentElement) {
      const s = getComputedStyle(a);
      if (s.display === "none" || s.visibility === "hidden" || parseFloat(s.opacity) < 0.05) return false;
    }
    return true;
  };
  const mid = (r) => r.top + r.height / 2;
  const out = [];
  for (const g of document.querySelectorAll(".glyph")) {
    if (!shown(g)) continue;
    const box = g.getBoundingClientRect();
    const text = g.querySelector(".glyph__text");
    const row = g.closest(".status-bar__search");
    const icon = row && row.querySelector(":scope > svg");
    out.push({
      glyph: g.textContent.trim() || "(dibujo)",
      where: [...new Set([g.parentElement, g.parentElement?.parentElement].filter(Boolean).map((e) => String(e.className).split(" ")[0]))].join(" > "),
      letter: text ? +(mid(text.getBoundingClientRect()) - mid(box)).toFixed(2) : null,
      icon: icon && shown(icon) ? { dy: +(mid(box) - mid(icon.getBoundingClientRect())).toFixed(2), dh: +(box.height - icon.getBoundingClientRect().height).toFixed(2) } : null,
    });
  }
  return out;
}

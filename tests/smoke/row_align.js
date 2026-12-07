// G2 · Lo que comparte renglón comparte centro y alto (7 dic 2026; como DecidePolishUITests y GamesPolishUITests del iPhone):
// los botones y las cápsulas de una misma fila miden lo mismo de alto y tienen el mismo centro vertical. Recibe una lista de
// [nombre, fila, piezas] (selectores) y devuelve, por cada fila a la vista, sus piezas con su alto y su centro.
// - El alto es el de su caja sin el crecimiento del foco (offsetHeight: lo enfocado crece a propósito).
// - Un botón redondo cuenta por su círculo (.button__disc), no por su nombre de abajo.
// - Una pieza que no está en el renglón de la primera (otra línea de una fila que se parte) no cuenta: es otro renglón.
(rows) => {
  const shown = (el) => {
    const r = el.getBoundingClientRect();
    if (r.width < 2 || r.height < 2 || r.bottom < 0 || r.top > innerHeight || r.right < 0 || r.left > innerWidth) return false;
    for (let a = el; a; a = a.parentElement) {
      const s = getComputedStyle(a);
      if (s.display === "none" || s.visibility === "hidden" || parseFloat(s.opacity) < 0.05) return false;
    }
    return true;
  };
  const label = (el) => (el.getAttribute("aria-label") || el.textContent || "").trim().replace(/\s+/g, " ").slice(0, 24)
    || [...el.classList][0] || el.tagName.toLowerCase();
  const out = [];
  for (const [name, rowSel, itemSel] of rows) {
    for (const row of document.querySelectorAll(rowSel)) {
      if (!shown(row)) continue;
      const items = [...row.querySelectorAll(itemSel)]
        .map((el) => (el.classList.contains("button--round") ? el.querySelector(".button__disc") || el : el))
        .filter(shown);
      if (items.length < 2) continue;
      const measured = items.map((el) => {
        const r = el.getBoundingClientRect();
        return { what: label(el), cls: [...el.classList].filter((c) => !/is-focused/.test(c)).slice(0, 2).join("."),
                 height: +(el.offsetHeight || r.height).toFixed(2), center: +(r.top + r.height / 2).toFixed(2), top: r.top, bottom: r.bottom };
      });
      // El renglón: lo que se encima en vertical con la primera pieza.
      const first = measured[0];
      const line = measured.filter((m) => m.top < first.bottom && m.bottom > first.top);
      if (line.length < 2) continue;
      out.push({ row: name, items: line.map(({ what, cls, height, center }) => ({ what, cls, height, center })) });
    }
  }
  return out;
}

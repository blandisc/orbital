// G7 · Hojas y paneles a la medida (7 dic 2026; como DesignRulesTests+Sheets del iPhone: «una hoja a su medida no deja hueco
// al pie»). Por cada panel lateral, hoja o menú a la vista, mide el hueco vacío al pie: de lo último que trae (la caja de su
// última pieza a la vista, dentro del panel) a su orilla de abajo menos su relleno. Devuelve también si el contenido se
// recorre (entonces el panel ya está a su tope y no hay hueco que medir) y el paso de la escala con el que se compara
// (--space-2 a este tamaño).
(selector) => {
  const shown = (el) => {
    for (let a = el; a; a = a.parentElement) {
      const s = getComputedStyle(a);
      if (s.display === "none" || s.visibility === "hidden" || parseFloat(s.opacity) < 0.05) return false;
    }
    return true;
  };
  const probe = document.createElement("div");
  probe.style.cssText = "position:absolute;visibility:hidden;height:var(--space-2)";
  document.body.append(probe);
  const step = probe.getBoundingClientRect().height;
  probe.remove();
  const out = [];
  for (const panel of document.querySelectorAll(selector)) {
    if (!shown(panel)) continue;
    const P = panel.getBoundingClientRect();
    if (P.width < 40 || P.height < 40) continue;
    const s = getComputedStyle(panel);
    const inner = P.bottom - parseFloat(s.paddingBottom) - parseFloat(s.borderBottomWidth);
    let bottom = P.top + parseFloat(s.paddingTop), scrolls = false;
    for (const el of panel.querySelectorAll("*")) {
      if (!shown(el)) continue;
      const cs = getComputedStyle(el);
      if (/absolute|fixed/.test(cs.position)) continue; // un adorno que flota no es contenido
      if (el.scrollHeight > el.clientHeight + 2 && /auto|scroll|hidden/.test(cs.overflowY)) scrolls = true;
      const r = el.getBoundingClientRect();
      if (r.width < 1 || r.height < 1) continue;
      bottom = Math.max(bottom, Math.min(r.bottom, P.bottom));
    }
    if (panel.scrollHeight > panel.clientHeight + 2) scrolls = true;
    out.push({ where: [...panel.classList].slice(0, 2).join("."), title: (panel.querySelector("h1, h2, h3, [class*='title']")?.textContent || "").trim().slice(0, 30),
               gap: +(inner - bottom).toFixed(2), step: +step.toFixed(2), scrolls, height: +P.height.toFixed(1) });
  }
  return out;
}

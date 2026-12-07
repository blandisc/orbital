// G8 · la señal de abajo (ScrollCue: «Top 10 en Netflix ⌄») y su fundido nunca tapan lo de la fila enfocada (QA 7 dic 2026, Fernando:
// «asegúrate que ese tipo de transiciones se vean bien»). Devuelve { row, problems }: cada pieza de la fila enfocada (póster, su
// pie, el día, el episodio, la fecha) que baja al fundido de abajo o queda bajo la señal.
() => {
  // Lo de la fila enfocada (pósters, su pie, fechas, episodios) no queda bajo la señal de abajo (ScrollCue) ni en su fundido.
  const px = (v) => { const p = document.createElement('div'); p.style.cssText = `position:absolute;visibility:hidden;height:${v}`;
    document.body.append(p); const h = p.getBoundingClientRect().height; p.remove(); return h; };
  const vis = (el) => { const r = el.getBoundingClientRect(); if (r.width < 2 || r.height < 2) return false;
    for (let n = el; n && n !== document.documentElement; n = n.parentElement) { const s = getComputedStyle(n);
      if (s.display === 'none' || s.visibility === 'hidden' || +s.opacity < .05) return false; }
    return r.right > 0 && r.left < innerWidth; };
  let row, cue, fade;
  const view = document.body.dataset.view;
  if (view === 'rows') {
    row = document.querySelector('.shelf__row--current');
    const clip = document.querySelector('.shelf__clip').getBoundingClientRect();
    fade = clip.bottom - px('var(--row-peek)') - px('var(--space-2)');
    cue = document.querySelector('.shelf__cue');
  } else if (view === 'home') {
    row = document.querySelector('.is-focused')?.closest('.home__row');
    cue = document.querySelector('.home__cue');
    fade = innerHeight;
  }
  if (!row) return { problems: [], row: null };
  const cueR = cue && vis(cue) ? cue.getBoundingClientRect() : null;
  const name = row.querySelector('.shelf__heading, .section-head__title, h2')?.textContent?.trim().slice(0, 40) || '?';
  const out = [];
  const pieces = [...row.querySelectorAll('.card, .tile, .shelf__stage, .card__caption, .card__chip, .shelf__day, .shelf__episode, .coming__when, .saga__step, .collection')].filter(vis);
  for (const el of pieces) {
    const r = el.getBoundingClientRect();
    const label = (el.getAttribute('aria-label') || el.textContent || '').trim().slice(0, 30);
    if (r.bottom > fade + 1) out.push(`${name}: «${label}» (${el.className.split(' ')[0]}) baja ${(r.bottom - fade).toFixed(1)} px al fundido`);
    if (cueR && r.bottom > cueR.top + 1 && r.top < cueR.bottom && r.right > cueR.left && r.left < cueR.right)
      out.push(`${name}: «${label}» (${el.className.split(' ')[0]}) queda bajo la señal «${cue.textContent.trim()}»`);
  }
  return { problems: out, row: name };
}

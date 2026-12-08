// Lo que se ve, entero (QA 7 dic 2026, la segunda revisión: los botones del destacado salían recortados, los pies de Biblioteca
// bajo la orilla y «Superst / ars» partido, y ninguna guardia lo veía). Devuelve una lista de problemas en palabras:
// - «control»: un botón, una tecla, una cápsula o una opción recortada por la orilla de la pantalla o por lo que la contiene
//   (overflow), o la enfocada dentro de un fundido;
// - «texto»: un texto de la pieza enfocada o de su fila bajo la orilla de la pantalla, recortado por lo que lo contiene o dentro
//   de un fundido de abajo;
// - «palabra»: una palabra partida en dos renglones sin guion.
() => {
  const vw = innerWidth, vh = innerHeight, SLACK = 1.5;
  const out = [];
  const shown = (el) => {
    const r = el.getBoundingClientRect();
    if (r.width < 2 || r.height < 2) return false;
    for (let n = el; n && n !== document.documentElement; n = n.parentElement) {
      const s = getComputedStyle(n);
      if (s.display === 'none' || s.visibility === 'hidden' || +s.opacity < .05) return false;
    }
    return true;
  };
  const name = (el) => `${String(el.className.baseVal ?? el.className).split(' ')[0]} «${(el.getAttribute('aria-label') || el.textContent || '').trim().replace(/\s+/g, ' ').slice(0, 40)}»`;
  // Lo que lo recorta: el primer antepasado con overflow distinto de visible (su caja) y los fundidos de abajo (un mask con
  // «transparent» al final): su franja de abajo, `--space-12` como mucho.
  const rem = parseFloat(getComputedStyle(document.documentElement).fontSize) || 16;
  function clipOf(el) {
    let box = { top: 0, left: 0, right: vw, bottom: vh }, fade = Infinity;
    for (let n = el.parentElement; n && n !== document.body; n = n.parentElement) {
      const s = getComputedStyle(n);
      const r = n.getBoundingClientRect();
      if (/(hidden|clip|auto|scroll)/.test(s.overflowY + s.overflowX) && r.width > 2 && r.height > 2) {
        box = { top: Math.max(box.top, r.top), left: Math.max(box.left, r.left), right: Math.min(box.right, r.right), bottom: Math.min(box.bottom, r.bottom) };
      }
      const mask = s.maskImage && s.maskImage !== 'none' ? s.maskImage : s.webkitMaskImage;
      const m = (mask || '').replace(/\s+/g, ' ').trim();
      if (m && m !== 'none' && !/(90deg|to right|to left|0deg|to top)/.test(m) && /(rgba\(0, 0, 0, 0\)|transparent)[^,]*\)$/.test(m)) {
        fade = Math.min(fade, r.bottom - 3 * rem);
      }
    }
    return { box, fade };
  }
  const cut = (r, box) => r.top < box.top - SLACK || r.bottom > box.bottom + SLACK || r.left < box.left - SLACK || r.right > box.right + SLACK;

  // Controles.
  const controls = [...document.querySelectorAll('.button, .keyboard__key, .pill, .glass-switch__item, .sheet__item, .segmented__item, .filter-chip')].filter(shown);
  for (const el of controls) {
    // Una pestaña de texto (sin fondo) se mide por su texto: su caja sale a propósito del margen para alinear la letra (M2).
    let r = el.getBoundingClientRect();
    if (el.classList.contains('pill--tab') && !el.classList.contains('is-focused')) {
      const range = document.createRange();
      range.selectNodeContents(el);
      r = range.getBoundingClientRect();
    }
    if (r.right < 0 || r.left > vw || r.bottom < 0 || r.top > vh) continue; // fuera del todo: una fila que se desliza, no un recorte
    const { box, fade } = clipOf(el);
    if (r.bottom <= box.top || r.top >= box.bottom || r.right <= box.left || r.left >= box.right) continue; // escondido entero a propósito
    if (cut(r, box)) out.push(`control ${name(el)} recortado (${Math.round(r.left)},${Math.round(r.top)}–${Math.round(r.right)},${Math.round(r.bottom)} en ${Math.round(box.left)},${Math.round(box.top)}–${Math.round(box.right)},${Math.round(box.bottom)})`);
    else if (el.classList.contains('is-focused') && r.bottom > fade + SLACK) out.push(`control enfocado ${name(el)} dentro de un fundido`);
    // Lo de adentro se sale (la tecla «Buscar AvPág»): el texto y el glifo, no lo que va colgado a propósito (el glifo en la orilla
    // de un botón redondo).
    const inner = el.classList.contains('button--round') ? el.querySelector('.button__name') : el;
    if (inner && shown(inner) && inner.scrollWidth > inner.clientWidth + 2) out.push(`control ${name(el)}: lo de adentro se sale (${inner.scrollWidth} de ${inner.clientWidth} px)`);
  }

  // Textos de la pieza enfocada y de su fila.
  const focused = [...document.querySelectorAll('.is-focused')].filter(shown).filter((el) => !el.closest('.sheet, .keyboard'));
  const rows = new Set(focused.map((el) => el.closest('.shelf__row, .home__row, .card-grid, .list-screen__grid, .tv__grid, .title__more-section, .decide__strip') || el));
  for (const row of rows) {
    const walker = document.createTreeWalker(row, NodeFilter.SHOW_TEXT);
    for (let n = walker.nextNode(); n; n = walker.nextNode()) {
      if (!n.nodeValue.trim() || !n.parentElement || !shown(n.parentElement)) continue;
      const range = document.createRange();
      range.selectNodeContents(n);
      const r = range.getBoundingClientRect();
      if (r.width < 1 || r.right < 0 || r.left > vw) continue; // una tarjeta lejos en la fila: se desliza
      const { box, fade } = clipOf(n.parentElement);
      if (r.top >= box.bottom || r.bottom <= box.top) continue;
      const what = `«${n.nodeValue.trim().slice(0, 30)}»`;
      if (r.bottom > vh + SLACK) out.push(`texto ${what} bajo la orilla de la pantalla`);
      else if (r.bottom > box.bottom + SLACK) out.push(`texto ${what} recortado por abajo`);
      else if (r.bottom > fade + SLACK && n.parentElement.closest('.is-focused, .shelf__row--current')) out.push(`texto ${what} dentro de un fundido`);
    }
  }

  // Palabras partidas (sin guion) en cualquier texto a la vista.
  const words = document.createTreeWalker(document.body, NodeFilter.SHOW_TEXT);
  let checked = 0;
  for (let n = words.nextNode(); n && checked < 4000; n = words.nextNode()) {
    const text = n.nodeValue;
    if (!/\S{4,}/.test(text) || !n.parentElement || !shown(n.parentElement)) continue;
    const pr = n.parentElement.getBoundingClientRect();
    if (pr.bottom < 0 || pr.top > vh || pr.right < 0 || pr.left > vw) continue;
    for (const m of text.matchAll(/[^\s­-]{4,}/g)) {
      checked++;
      const range = document.createRange();
      range.setStart(n, m.index);
      range.setEnd(n, m.index + m[0].length);
      const rects = [...range.getClientRects()].filter((x) => x.width > .5);
      if (rects.length > 1 && Math.abs(rects[0].top - rects[rects.length - 1].top) > 2) out.push(`palabra «${m[0]}» partida en dos renglones (${name(n.parentElement)})`);
    }
  }
  // Un solo tamaño de nombre por fila (QA 7 dic 2026: en el momento, «Terminator» y «Depredador» más chicos que los demás): los
  // nombres que se achican (fitLines) de una misma fila y el mismo papel, con la misma letra.
  for (const row of document.querySelectorAll('.shelf__track, .home__track, .card-grid, .band__track, .title__more-row, .search__set-cards, .list-screen__grid')) {
    if (!shown(row)) continue;
    const roles = new Map();
    for (const el of row.querySelectorAll('[data-fit-lines]')) {
      if (!shown(el)) continue;
      const r = el.getBoundingClientRect();
      if (r.right < 0 || r.left > vw || r.bottom < 0 || r.top > vh) continue;
      const role = `${el.tagName}.${String(el.className).replace('fit-line', '').trim()}`;
      const size = parseFloat(getComputedStyle(el).fontSize) * (parseFloat(getComputedStyle(el).zoom) || 1);
      if (!roles.has(role)) roles.set(role, []);
      roles.get(role).push([el, size]);
    }
    for (const list of roles.values()) {
      const sizes = list.map(([, s]) => s);
      if (Math.max(...sizes) - Math.min(...sizes) > .6) out.push(`nombres de una misma fila con distinta letra: ${list.map(([el, s]) => `«${el.textContent.slice(0, 20)}» ${s.toFixed(1)}`).join(', ')}`);
    }
  }
  return [...new Set(out)];
}

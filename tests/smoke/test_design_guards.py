"""Las guardias del iPhone que se miden en pantalla (7 dic 2026; docs/sistema-de-diseno.md § «Guardias del iPhone»).

G1 · aire parejo medido en píxeles (EvenAir.swift), G2 · lo que comparte renglón comparte centro y alto
(DecidePolishUITests, GamesPolishUITests), G4 · los datos no van encima del arte y el nombre se dice una vez
(DesignRulesTests+Decide/OnArt), G7 · hojas y paneles a la medida (DesignRulesTests+Sheets) y G8 · lo que crece al enfocarse no
choca con lo de arriba (Fernando, 7 dic 2026; su propio recorrido, con las flechas y con el dedo). Las estáticas (G3, G5, G6) están
en tests/web/design-guards.test.mjs.

Se recorren las pantallas una vez por tamaño (1920×1080 y 1280×720) y letra (normal y muy grande) y cada guardia revisa lo
suyo. Cada una tiene su autoprueba: una página hecha a mano que sabe fallar (como test_clipped_text_sees_ellipses_and_side_cuts).
"""

from __future__ import annotations

import datetime
import json
import os
import urllib.request
from pathlib import Path

import pytest
from test_ui_flows import with_videos
from test_ui_smoke import fetch_retry, playwright, ready, server  # noqa: F401  (server es un fixture)

from orbital.foryou.items import day_label

HERE = Path(__file__).parent
# Dos tamaños: 1920 con letra normal y 1280×720 (el chico de la tele) con la más grande (CI-2, 8 dic 2026).
SIZES = [(1920, 1080, "normal"), (1280, 720, "xlarge")]
# Lo que mide cada guardia en cada pantalla: nombre → función(page) que devuelve lo medido. Cada sección de abajo pone la suya.
MEASURES: dict = {}


def measurer(name: str) -> str:
    return (HERE / name).read_text(encoding="utf-8")


def _set_text_size(base: str, size: str) -> None:
    body = json.dumps({"text_size": size}).encode()
    urllib.request.urlopen(urllib.request.Request(f"{base}/api/settings", data=body, method="POST",
                                                  headers={"Content-Type": "application/json"}), timeout=5)


def _scenes(page, base: str):
    """Las pantallas, una tras otra (el mismo camino que test_no_text_is_cut_in_half). Cede el nombre de cada una."""
    page.goto(base, timeout=90_000)
    ready(page)
    page.wait_for_timeout(900)
    yield "Inicio"
    page.keyboard.press("y")  # las opciones de lo enfocado (The Office): una hoja
    page.locator(".sheet .sheet__item").first.wait_for(timeout=5000)
    page.wait_for_timeout(700)
    yield "Opciones de una tarjeta"
    page.keyboard.press("Escape")
    page.wait_for_timeout(500)
    yield from _down(page, "Inicio", 6)  # las filas de abajo: Mi lista y Tus consolas
    for name in ("Juegos", "Películas y series", "TV en vivo"):
        page.keyboard.press("e")
        page.wait_for_timeout(1300)
        if name == "Juegos":
            page.locator(".games__bar").hover()  # los filtros plegados se abren
            page.wait_for_timeout(400)
        yield name
        if name == "Películas y series":
            yield from _down(page, name, 9)  # Llega pronto, Lo nuevo de lo tuyo, el Top 10, las listas…
            for _ in range(9):
                page.keyboard.press("ArrowUp")
                page.wait_for_timeout(120)
    page.keyboard.press("q")
    page.keyboard.press("q")  # a Juegos
    page.locator('.games button.card[aria-label="Hollow Knight"]').first.wait_for(timeout=8000)
    page.keyboard.press("y")
    page.locator(".sheet__item", has_text="Ver ficha").first.click()
    page.wait_for_timeout(1200)
    yield "La ficha de un juego"
    page.keyboard.press("Escape")
    page.wait_for_timeout(500)
    for _ in range(3):  # a Explorar
        page.keyboard.press("q")
        page.wait_for_timeout(400)
    page.keyboard.press("d")  # R3/D: Decide por mí (EX-M: X ya no es suya en Explorar)
    page.wait_for_timeout(1800)
    yield "Decide por mí"
    page.keyboard.press("e")
    page.locator(".match__card").first.wait_for(timeout=8000)
    page.wait_for_timeout(900)
    yield "Desliza y guarda"
    page.keyboard.press("Escape")
    page.wait_for_timeout(500)
    page.keyboard.press("Escape")
    page.wait_for_timeout(500)
    page.keyboard.press("m")
    page.locator(".sheet__item").first.wait_for(timeout=5000)
    page.wait_for_timeout(700)
    yield "El menú"
    for sheet in ("Panel rápido", "Jugadores"):
        page.locator(".sheet__item", has_text=sheet).first.click()
        page.wait_for_timeout(900)
        yield sheet
        page.keyboard.press("Escape")
        page.wait_for_timeout(500)
        if sheet == "Panel rápido":
            page.wait_for_timeout(200)
            if not page.locator(".sheet__item", has_text="Jugadores").first.is_visible():
                page.keyboard.press("m")
                page.wait_for_timeout(600)
    page.keyboard.press("Escape")
    page.wait_for_timeout(500)
    page.keyboard.press("s")
    page.wait_for_timeout(600)
    page.keyboard.type("hades")
    page.wait_for_timeout(1600)
    yield "Buscar con resultados"
    page.goto(f"{base}/?pelicula=tt15239678")  # la ficha de Dune y sus versiones (la demo las sirve sin internet)
    ready(page)
    page.locator("section.title:not([hidden])").wait_for(timeout=8000)
    page.wait_for_timeout(1500)
    yield "La ficha de una película"
    page.keyboard.press("y")
    page.locator(".sources .version").first.wait_for(timeout=8000)
    page.wait_for_timeout(900)
    if page.locator(".sheet__title", has_text="Así funciona").is_visible():
        yield "Así funciona (Elegir versión)"
        page.keyboard.press("Enter")
        page.wait_for_timeout(700)
    yield "Elegir versión"


def _down(page, screen: str, rows: int):
    """Baja fila por fila (con ↓) y cede cada una: lo de abajo también se revisa."""
    for i in range(rows):
        page.keyboard.press("ArrowDown")
        page.wait_for_timeout(800)
        yield f"{screen} · fila {i + 2}"


@pytest.fixture(scope="module", params=SIZES, ids=lambda s: f"{s[0]}x{s[1]}-{s[2]}")
def walk(request, server):  # noqa: F811
    """Recorre las pantallas una vez por tamaño y letra y guarda lo que mide cada guardia."""
    width, height, size = request.param
    _set_text_size(server, size)
    found: dict[str, dict] = {name: {} for name in MEASURES}
    seen: list[str] = []
    errors: list[str] = []
    try:
        with playwright.sync_playwright() as p:
            browser = p.chromium.launch(channel=os.environ.get("ORBITAL_SMOKE_BROWSER") or None)
            page = browser.new_page(viewport={"width": width, "height": height}, reduced_motion="reduce")
            with_videos(page)
            page.on("pageerror", lambda exc: errors.append(str(exc)))
            for scene in _scenes(page, server):
                seen.append(scene)
                for name, measure in MEASURES.items():
                    found[name][scene] = measure(page)
            browser.close()
    finally:
        _set_text_size(server, "normal")
    assert not errors, errors
    return {"size": f"{width}×{height}, letra {size}", "seen": seen, **found}


def _report(walk, key, check) -> dict:
    return {scene: problems for scene in walk["seen"] if (problems := check(walk[key][scene]))}


def _self_check_page(html: str, measure):
    """Una página hecha a mano, medida con el mismo medidor que las pantallas."""
    with playwright.sync_playwright() as p:
        browser = p.chromium.launch(channel=os.environ.get("ORBITAL_SMOKE_BROWSER") or None)
        page = browser.new_page(viewport={"width": 700, "height": 500})
        page.set_content('<!doctype html><meta charset="utf-8"><style>body { margin: 0; font: 600 20px/1.3 sans-serif; color: #fff; '
                         f'background: #111; }}</style>{html}')
        got = measure(page)
        browser.close()
    return got


# ── G1 · Aire parejo medido en píxeles (EvenAir.swift) ────────────────────────────────────────────────────────────────────
# Las piezas con fondo. «both»: centradas (botones, cápsulas, teclas, chips): el mismo aire a la izquierda y a la derecha, y
# arriba y abajo. «block»: alineadas al inicio (tarjetas con fondo, renglones de una hoja, paneles): el mismo aire arriba y
# abajo, y a la derecha al menos el de la izquierda.
EVEN_AIR = measurer("even_air.js")
AIR = [
    (".button:not(.button--round), .button__disc, .pill, .chip, .filter-chip, .segmented__item, .shelf__stage-next, .badge, "
     ".tv__cat, .title__version, .title__action-tile, .keyboard__key, .status-bar__search, .status-bar__tabs, .glyph", "both"),
    (".decide__filters, .home__empty, .toast__glass, .sheet__item, .side-panel__panel, .decide__panel, .phone-link__box, "
     ".trakt-link__box, .empty-state", "block"),
]
AIR_SLACK = 1  # px
MEASURES["air"] = lambda page: [m for sel, mode in AIR for m in page.evaluate(EVEN_AIR, [sel, mode])]


def even_air_problems(measured: list[dict]) -> list[str]:
    """Lo que no tiene el mismo aire. Un logo o un disco en la punta de una cápsula va concéntrico (su aire es el de arriba)."""
    out = []
    for m in measured:
        if m["mode"] == "both" and abs(m["left"] - m["right"]) > AIR_SLACK:
            concentric = m["lead"] in ("imagen", "pieza") and abs(m["left"] - m["top"]) <= AIR_SLACK
            if not concentric:
                out.append(f"{m['where']} «{m['text']}»: aire a los lados {m['left']:.1f} y {m['right']:.1f} px (±{AIR_SLACK})")
        if m["mode"] == "block" and m["right"] < m["left"] - AIR_SLACK:
            out.append(f"{m['where']} «{m['text']}»: a la derecha {m['right']:.1f} px, menos que a la izquierda {m['left']:.1f}")
        if abs(m["top"] - m["bottom"]) > AIR_SLACK and not m.get("scrolls"):
            out.append(f"{m['where']} «{m['text']}»: aire arriba {m['top']:.1f} y abajo {m['bottom']:.1f} px (±{AIR_SLACK})")
    return out


def test_g1_even_air_in_pixels(walk):
    """G1 · El aire de la tinta al borde del fondo es parejo (EvenAir del iPhone; complementa la regla estática de aire parejo de
    design-system.test.mjs, que solo lee el relleno): botones, cápsulas, teclas, tarjetas con fondo, renglones, hojas y paneles."""
    measured = sum(len(walk["air"][s]) for s in walk["seen"])
    assert measured > 40, f"solo {measured} piezas medidas en {walk['size']}"
    bad = _report(walk, "air", even_air_problems)
    assert not bad, f"Aire disparejo en {walk['size']}:\n{json.dumps(bad, ensure_ascii=False, indent=1)}"


def test_g1_self_check_sees_lopsided_air():
    """Un botón con 10 px a un lado y 30 al otro, y uno con el texto pegado abajo: el medidor los ve; el parejo pasa."""
    html = """<style>
      .button { position: absolute; display: inline-flex; align-items: center; height: 40px; border-radius: 20px; background: #345; }
      .lopsided { left: 20px; top: 20px; padding: 0 30px 0 10px; }
      .even { left: 20px; top: 80px; padding: 0 20px; }
      .low { left: 220px; top: 20px; padding: 20px 20px 0; box-sizing: border-box; height: 56px; align-items: flex-start; }
    </style><span class="button lopsided">Ver ya</span><span class="button even">Ver ya</span><span class="button low">Ver ya</span>"""
    air = _self_check_page(html, lambda page: page.evaluate(EVEN_AIR, [".button", "both"]))
    lopsided = [m for m in air if m["left"] < m["right"] - 5]
    assert lopsided and even_air_problems(lopsided), air
    even = [m for m in air if abs(m["left"] - m["right"]) <= 1 and abs(m["top"] - m["bottom"]) <= 1]
    assert even and not even_air_problems(even), air
    low = [m for m in air if m["top"] > m["bottom"] + 5]
    assert low and any("arriba" in p for p in even_air_problems(low)), air


# ── G2 · Lo que comparte renglón comparte centro y alto (DecidePolishUITests, GamesPolishUITests) ────────────────────────────
ROW_ALIGN = measurer("row_align.js")
ROWS = [
    ["los botones del destacado", ".button-row", ":scope > .button"],
    ["las acciones de la ficha", ".title__actions", ":scope > button, :scope > .button"],
    ["la barra de arriba", ".status-bar", ".status-bar__search, .status-bar__tabs"],
    ["los filtros", ".browse__filters", ".pill"],
    ["los tipos de Películas y series", ".hero__kinds", ".pill"],
    ["las consolas", ".glass-switch", ".pill"],
    ["el pie de atajos", ".hints", ".glyph"],
    ["los modos de Decide por mí", ".decide__modes", "button"],
    ["los botones del mazo", ".match__actions, .match__buttons", "button"],
    ["el segmentado", ".segmented", ".segmented__item"],
]
ROW_SLACK = .5  # px
MEASURES["rows"] = lambda page: page.evaluate(ROW_ALIGN, ROWS)


def row_problems(rows: list[dict]) -> list[str]:
    """Las filas cuyas piezas no miden lo mismo o no tienen el mismo centro."""
    out = []
    for r in rows:
        hs = [i["height"] for i in r["items"]]
        cs = [i["center"] for i in r["items"]]
        if max(hs) - min(hs) > ROW_SLACK or max(cs) - min(cs) > ROW_SLACK:
            parts = ", ".join(f"«{i['what']}» {i['height']:.1f} px de alto con centro en {i['center']:.1f}" for i in r["items"])
            out.append(f"{r['row']}: {parts} (±{ROW_SLACK})")
    return out


def test_g2_what_shares_a_row_shares_center_and_height(walk):
    """G2 · Los botones y las cápsulas de una misma fila: el mismo alto y el mismo centro (±0,5 px)."""
    rows = [r["row"] for s in walk["seen"] for r in walk["rows"][s]]
    assert {"los botones del destacado", "la barra de arriba", "el pie de atajos", "las acciones de la ficha"} <= set(rows), rows
    bad = _report(walk, "rows", row_problems)
    assert not bad, f"Filas que no cuadran en {walk['size']}:\n{json.dumps(bad, ensure_ascii=False, indent=1)}"


def test_g2_self_check_sees_a_taller_button():
    """Una fila con un botón de 40 px y otro de 52: el medidor lo ve; dos iguales pasan."""
    html = """<style>
      .button-row { display: flex; gap: 8px; align-items: flex-start; margin: 20px; }
      .button { display: inline-flex; align-items: center; height: 40px; padding: 0 16px; background: #345; }
      .tall { height: 52px; }
    </style><div class="button-row"><span class="button">Jugar</span><span class="button tall">Ficha</span></div>
    <div class="button-row"><span class="button">Jugar</span><span class="button">Ficha</span></div>"""
    rows = _self_check_page(html, lambda page: page.evaluate(ROW_ALIGN, [["fila", ".button-row", ".button"]]))
    assert len(rows) == 2, rows
    assert row_problems(rows[:1]) and not row_problems(rows[1:]), rows


# ── G4 · Los datos no van encima del arte y el nombre se dice una vez (DesignRulesTests+Decide/OnArt) ───────────────────────
ON_ART = measurer("on_art.js")
# Lo que sí puede ir sobre el arte, contado (solo baja): el nombre de la pieza (texto o logo) y estas clases, con su porqué.
ON_ART_ALLOWED = {
    "card-ranked__number": "la cifra del Top 10: un adorno que mide con la portada (§ Escala de texto)",
    "award-wordmark": "el logotipo de un premio (ÓSCAR) en su tarjeta: es el nombre de la lista",
}
MEASURES["art"] = lambda page: page.evaluate(ON_ART)


def art_problems(found: dict) -> list[str]:
    """Datos encima del arte (salvo el nombre y lo contado) y el nombre dicho dos veces."""
    out = [f"«{o['name']}» ({o['piece']}): «{o['text']}» ({o['where']}) va encima del arte; los datos van debajo"
           for o in found["over"] if o["where"] not in ON_ART_ALLOWED and o["text"].casefold() != o["name"].casefold()]
    out += [f"«{t['name']}» ({t['piece']}) dice su nombre dos veces: {', '.join(t['where'])}" for t in found["twice"]]
    return sorted(set(out))


def test_g4_data_stays_off_the_art_and_the_name_is_said_once(walk):
    """G4 · En tarjetas y entradas, ningún dato (fecha, episodio, «en N días») va encima del arte salvo lo contado, y una pieza
    no repite su nombre (la TV lo arregló a mano el 6 dic: «Llega pronto», «Lo nuevo de lo tuyo», «Tu infancia» dos veces)."""
    assert len(ON_ART_ALLOWED) <= 2, "Más excepciones sobre el arte: los datos van debajo del póster"
    bad = _report(walk, "art", art_problems)
    assert not bad, f"Sobre el arte en {walk['size']}:\n{json.dumps(bad, ensure_ascii=False, indent=1)}"


def test_g4_self_check_sees_a_date_on_the_poster_and_a_name_twice():
    """Un póster con «8 dic» encima y su nombre dos veces: el medidor ve los dos; el nombre una vez sobre el arte pasa."""
    html = """<style>
      .card { position: absolute; left: 20px; top: 20px; width: 120px; height: 180px; }
      .card + .card { left: 200px; }
      .card__image { width: 120px; height: 180px; display: block; background: #a33; }
      .card__date { position: absolute; left: 8px; bottom: 8px; }
      .card__title { position: absolute; left: 8px; top: 8px; }
    </style>
    <div class="card" aria-label="Dune"><img class="card__image" alt="" src="data:image/gif;base64,R0lGODlhAQABAAAAACw=">
      <span class="card__date">8 dic</span><span class="card__title">Dune</span><span class="card__title">Dune</span></div>
    <div class="card" aria-label="Arrival"><img class="card__image" alt="" src="data:image/gif;base64,R0lGODlhAQABAAAAACw=">
      <span class="card__title">Arrival</span></div>"""
    art = _self_check_page(html, lambda page: page.evaluate(ON_ART))
    problems = art_problems(art)
    assert any("8 dic" in p for p in problems), (art, problems)
    assert any("Dune" in p and "dos veces" in p for p in problems), (art, problems)
    assert not any("Arrival" in p for p in problems), (art, problems)


# ── G7 · Hojas y paneles a la medida (DesignRulesTests+Sheets) ─────────────────────────────────────────────────────────────
SHEET_FIT = measurer("sheet_fit.js")
PANELS = ".side-panel__panel, .decide__panel, .phone-link__box, .trakt-link__box"
MEASURES["fit"] = lambda page: page.evaluate(SHEET_FIT, PANELS)


def fit_problems(panels: list[dict]) -> list[str]:
    """Un panel que deja más de un paso de la escala vacío al pie sin que su contenido se recorra."""
    return [f"{p['where']} «{p['title']}»: {p['gap']:.1f} px vacíos al pie (más de un paso, {p['step']:.1f} px); que mida lo que trae"
            for p in panels if p["gap"] > p["step"] and not p["scrolls"]]


def test_g7_sheets_and_panels_fit_what_they_hold(walk):
    """G7 · Un panel lateral, una hoja o un menú no deja hueco vacío al pie mayor que un paso de la escala (DS.Sheet del iPhone)."""
    panels = [p for s in walk["seen"] for p in walk["fit"][s]]
    assert len(panels) >= 4, panels
    bad = _report(walk, "fit", fit_problems)
    assert not bad, f"Hojas con hueco al pie en {walk['size']}:\n{json.dumps(bad, ensure_ascii=False, indent=1)}"


def test_g7_self_check_sees_an_empty_foot():
    """Un panel de 260 px con dos renglones (media hoja vacía): el medidor ve el hueco; uno de su alto pasa."""
    html = """<style>
      :root { --space-2: 8px; }
      .side-panel__panel { position: absolute; top: 20px; width: 200px; padding: 16px; box-sizing: border-box; background: #234; }
      .tall { left: 20px; height: 260px; }
      .fit { left: 300px; }
    </style><div class="side-panel__panel tall"><div>Orbital</div><div>Ajustes</div></div>
    <div class="side-panel__panel fit"><div>Orbital</div><div>Ajustes</div></div>"""
    fit = _self_check_page(html, lambda page: page.evaluate(SHEET_FIT, ".side-panel__panel"))
    assert len(fit) == 2, fit
    assert fit_problems(fit[:1]) and not fit_problems(fit[1:]), fit


# ── G8 · Lo que crece al enfocarse no choca con lo de arriba (Fernando, 7 dic 2026) ───────────────────────────────────────
# «Checa que cuando crece un póster que lo seleccionas no choque con lo de arriba. Eso chécalo en todos casos que crece.» Se
# recorre cada pantalla con las flechas (la primera pieza de cada fila y una de en medio) y con el dedo, y se mide la pieza
# enfocada ya crecida y quieta (focus_room.js espera a que deje de moverse): ni se encima con lo de arriba (el título de su
# fila, la línea de días, la fecha, las pestañas, el destacado, la barra, la fila anterior) ni la recorta un contenedor o un
# fundido.
FOCUS_ROOM = measurer("focus_room.js")
FOCUS_SLACK = 1  # px
FOCUS_HOSTS = ".card, .tile, .foryou-mosaic__tile, .calendar__cell, .person-chip, .episode, .rail__item, .title__review"
# Qué pieza es la enfocada y en qué fila va (su lugar entre las de su renglón y el título de la fila).
FOCUS_AT = """(hosts) => {
  const on = (e) => e.getClientRects().length && !e.closest('[hidden], .is-parked');
  const layer = (n) => { while (n && n.parentElement && n.parentElement !== document.body) n = n.parentElement; return n; };
  const el = [...document.querySelectorAll('.is-focused')].filter((e) => e.matches(hosts) && on(e)).find((e) => {
    const r = e.getBoundingClientRect();
    const top = document.elementFromPoint(Math.min(Math.max((r.left + r.right) / 2, 1), innerWidth - 1),
      Math.min(Math.max((r.top + r.bottom) / 2, 1), innerHeight - 1));
    return !top || layer(top) === layer(e); });
  if (!el) return null;
  let row = el.parentElement;
  while (row && row !== document.body && [...row.querySelectorAll(hosts)].filter(on).length < 2) row = row.parentElement;
  const pieces = row && row !== document.body ? [...row.querySelectorAll(hosts)].filter(on) : [el];
  let label = '';
  for (let a = el.parentElement; a && a !== document.body && !label; a = a.parentElement) {
    const head = a.querySelector(':scope > :is([class*="heading"], [class*="__head"], [class*="row-head"], h2, h3)');
    if (head && !head.contains(el)) label = (head.querySelector('h2, h3, [class*="title"], [class*="name"]') || head).textContent;
    else if (a.getAttribute('aria-label') && a.matches('section, [role="group"], [class*="row"]')) label = a.getAttribute('aria-label');
  }
  const top = el.getBoundingClientRect().top;
  const line = pieces.filter((p) => Math.abs(p.getBoundingClientRect().top - top) < 40);
  return { name: (el.getAttribute('aria-label') || el.textContent).trim().replace(/\\s+/g, ' ').slice(0, 40),
    label: label.trim().replace(/\\s+/g, ' ').slice(0, 40), index: line.indexOf(el), count: line.length };
}"""


def _focus_at(page) -> dict | None:
    return page.evaluate(FOCUS_AT, FOCUS_HOSTS)


def _press(page, *keys, wait=350):
    for key in keys:
        page.keyboard.press(key)
        page.wait_for_timeout(wait)


def _to_first(page):
    """A la primera pieza de su renglón (←, mientras haya una antes)."""
    for _ in range(25):
        at = _focus_at(page)
        if not at or at["index"] <= 0:
            return
        _press(page, "ArrowLeft", wait=160)
        if (_focus_at(page) or {}).get("index", -1) >= at["index"]:
            return


def _rows(page, screen: str, most: int = 16, down: str = "ArrowDown"):
    """Fila por fila (↓): la primera pieza y una de en medio de cada una. Termina cuando ↓ ya no cambia de fila."""
    seen: set = set()
    for n in range(most):
        at = _focus_at(page)
        if not at or at["label"] + at["name"] in seen:
            return
        _to_first(page)
        at = _focus_at(page) or at
        row = at["label"] or f"fila {n + 1}"
        seen.add(at["label"] + at["name"])
        yield f"{screen} · {row} · la primera"
        if at["count"] > 2:
            _press(page, "ArrowRight", "ArrowRight", wait=200)
            if (_focus_at(page) or {}).get("index", 0) > 0:
                yield f"{screen} · {row} · en medio"
        before = _focus_at(page) or {}
        seen.add(before.get("label", "") + before.get("name", ""))
        _press(page, down, wait=700)
        after = _focus_at(page) or {}
        if after.get("label") == before.get("label") and after.get("name") == before.get("name"):
            return


def _latest_lists(base: str, days=(-5, -3, -1, 0, 2, 4, 6)):
    """«Lo nuevo de lo tuyo» necesita Trakt (la demo no lo trae): la lista con días de la semana pasada, hoy y lo que viene, con
    las series de «En tendencia» (repetidas si `days` pide más de las que hay)."""
    def route_catalog(route):
        res = fetch_retry(route)
        data = res.json()
        if not any(entry.get("id") == "nuevo" for entry in data.get("lists", [])):
            data["lists"].insert(0, {"id": "nuevo", "title": "Lo nuevo de lo tuyo", "group": "video", "source": "Trakt"})
        route.fulfill(response=res, json=data)

    def route_lists(route):
        res = fetch_retry(route)
        data = res.json()
        for entry in data.get("lists", []):
            if entry.get("id") != "nuevo":
                continue
            body = json.dumps({"lists": [{"id": "trend", "kind": "series"}]}).encode()
            with urllib.request.urlopen(urllib.request.Request(f"{base}/api/foryou/lists", data=body, method="POST",
                                                               headers={"Content-Type": "application/json"}), timeout=10) as got:
                series = json.load(got)["lists"][0]["items"]
            today = datetime.date.today()
            # Cada uno es otra serie (una vez cada serie: media-plan.js · oncePerSeries): las repetidas llevan otro imdb.
            entry["items"] = [{**s, **({"meta_id": f"{s['meta_id']}{i}", "id": f"{s.get('id')}{i}"} if i >= len(series) else {}),
                               "day": (today + datetime.timedelta(days=d)).isoformat(), "time": "9:00 p. m.",
                               "day_label": day_label(today + datetime.timedelta(days=d), today)[0],
                               "released": d < 0, "today": d == 0, "episode_label": f"T{1 + i // 9} E{i + 1}"}
                              for i, (s, d) in enumerate(zip((series * 3)[:len(days)], days, strict=False))]
            entry.pop("error", None)
            entry.pop("status", None)
        route.fulfill(response=res, json=data)
    return route_catalog, route_lists


def _open(page, url: str, wait: int = 1500):
    page.goto(url, timeout=90_000, wait_until="load")
    ready(page)
    page.wait_for_timeout(wait)


def _focus_scenes(page, base: str):
    """Cada lugar donde algo crece al enfocarse, con las flechas. Cede el nombre de cada parada."""
    catalog, lists = _latest_lists(base)
    page.route("**/api/foryou", catalog)
    page.route("**/api/foryou/lists", lists)
    _open(page, base, 900)
    yield from _rows(page, "Inicio", most=8)
    # Explorar: solo el mosaico (EX-M; «Para esta noche» es una fila de Películas y series).
    _press(page, "q", wait=2200)
    if not _focus_at(page):
        _press(page, "ArrowRight")
    yield "Explorar · el mosaico · la primera"
    _press(page, "ArrowRight", "ArrowDown")
    yield "Explorar · el mosaico · en medio"
    # Decide por mí y su mazo (la tarjeta del mazo no crece: se mide por si un día crece).
    _press(page, "d", wait=900)
    page.wait_for_timeout(1500)
    yield "Decide por mí · la primera"
    _press(page, "ArrowRight", "ArrowRight")
    yield "Decide por mí · en medio"
    _press(page, "ArrowRight", "ArrowRight")
    yield "Decide por mí · Otras tres"
    _press(page, "e", wait=2000)
    yield "Desliza y guarda"
    # Juegos: las recientes y la ficha de un juego («Más de su consola»).
    _open(page, f"{base}/?seccion=games")
    yield from _rows(page, "Juegos", most=4)
    _press(page, "y", wait=700)
    page.locator(".sheet__item", has_text="Ver ficha").first.click()
    page.wait_for_timeout(1500)
    _press(page, "ArrowDown", "ArrowDown", wait=600)
    yield from _rows(page, "La ficha de un juego", most=3)
    # Películas y series, fila por fila hasta «Llega pronto» (con «Lo nuevo de lo tuyo» y su línea de días).
    _open(page, f"{base}/?seccion=media", 2500)
    yield from _rows(page, "Películas y series", most=24)  # EX-M: tres filas más arriba (las entradas)
    # Una lista en cuadrícula con su Top 10 (Tus plataformas › Netflix) y Colecciones.
    for _ in range(20):
        at = _focus_at(page)
        if at and at["label"] == "Tus plataformas":
            break
        _press(page, "ArrowUp", wait=450)
    _to_first(page)
    _press(page, "Enter", wait=2500)
    yield from _rows(page, "Top 10 de Netflix", most=2)
    _open(page, f"{base}/?seccion=media", 2500)
    page.locator(".pill--tab", has_text="Colecciones").first.click()
    page.wait_for_timeout(2500)
    yield from _rows(page, "Colecciones", most=3)
    _press(page, "Enter", wait=2500)
    yield from _rows(page, "Una colección", most=2)
    # TV en vivo.
    _open(page, f"{base}/?seccion=media")
    _press(page, "e", wait=1500)
    _press(page, "ArrowRight", wait=600)
    yield from _rows(page, "TV en vivo", most=3)
    # Buscar: lo sugerido con la caja vacía y los resultados.
    _open(page, base, 900)
    _press(page, "s", wait=900)
    _press(page, "PageDown", wait=700)
    yield from _rows(page, "Buscar · sugerencias", most=3)
    _open(page, f"{base}/?buscar=hades")
    _press(page, "PageDown", wait=700)
    yield from _rows(page, "Buscar · resultados", most=3)
    # La ficha de una serie (temporadas y episodios, el reparto, más como esto) y la de una película.
    for kind, imdb, name in (("serie", "tt0386676", "La ficha de una serie"), ("pelicula", "tt15239678", "La ficha de una película")):
        _open(page, f"{base}/?{kind}={imdb}", 0)
        page.locator("section.title:not([hidden])").wait_for(timeout=8000)
        page.wait_for_timeout(1500)
        if not _focus_at(page):
            _press(page, "ArrowDown", wait=700)
        yield from _rows(page, name, most=6)


def _touch_scenes(page, base: str):
    """Con el dedo: tocar una pieza que no tiene el foco la enfoca y crece (una fila del Inicio, Películas y series, Juegos y
    Explorar)."""
    def tap_piece(selector: str, nth: int):
        box = page.locator(selector).nth(nth).bounding_box()
        page.touchscreen.tap(box["x"] + box["width"] / 2, box["y"] + box["height"] / 2)
        page.wait_for_timeout(900)
    _open(page, base, 900)
    tap_piece(".home__track--upnext > .card", 2)
    yield "Inicio · A continuación · tocada"
    _open(page, f"{base}/?seccion=media", 2500)
    tap_piece(".shelf__row--current .shelf__track .card", 1)
    yield "Películas y series · Destacados · tocada"
    _open(page, f"{base}/?seccion=games")
    tap_piece(".games__grid > .card", 2)
    yield "Juegos · tocada"
    _open(page, base, 900)
    _press(page, "q", wait=2200)
    tap_piece(".foryou-mosaic__tile", 2)
    yield "Explorar · el mosaico · tocada"


DATED_LINES = """() => {
  // Las líneas de fecha de la fila actual («Lo nuevo de lo tuyo»: el día arriba y el episodio abajo; «Llega pronto»: la fecha):
  // ninguna se monta en el título de su fila, ninguna queda bajo el fundido de abajo, no se pegan entre sí y no se cortan.
  const row = document.querySelector('.shelf__row--current');
  if (!row) return null;
  const px = (v) => { const p = document.createElement('div'); p.style.cssText = `position:absolute;visibility:hidden;height:${v}`;
    document.body.append(p); const h = p.getBoundingClientRect().height; p.remove(); return h; };
  const head = row.querySelector('.shelf__heading').getBoundingClientRect();
  const clip = document.querySelector('.shelf__clip').getBoundingClientRect();
  const solid = clip.bottom - px('var(--row-peek)') - px('var(--space-2)');
  const step = px('var(--space-1)'); // dos etiquetas vecinas, al menos un paso de la escala entre ellas
  const seen = (el) => { const s = getComputedStyle(el); const r = el.getBoundingClientRect();
    return r.width > 1 && s.visibility !== 'hidden' && +s.opacity > .05 && r.left >= 0 && r.right <= innerWidth; };
  const name = (el) => (el.textContent || '').trim();
  const lines = [...row.querySelectorAll('.shelf__day, .coming__when, .shelf__episode')].filter(seen);
  const out = [];
  for (const el of lines) {
    const r = el.getBoundingClientRect();
    if (r.top < head.bottom - 1) out.push(`«${name(el)}» se monta ${(head.bottom - r.top).toFixed(1)} px en el título de la fila`);
    if (r.bottom > solid + 1) out.push(`«${name(el)}» queda ${(r.bottom - solid).toFixed(1)} px bajo el fundido de abajo`);
    if (el.scrollWidth > el.clientWidth + 1) out.push(`«${name(el)}» se corta (${el.scrollWidth} de ${el.clientWidth} px)`);
  }
  for (const cls of ['shelf__day', 'coming__when', 'shelf__episode']) {
    const same = lines.filter((el) => el.classList.contains(cls)).map((el) => [el, el.getBoundingClientRect()]).sort((a, b) => a[1].left - b[1].left);
    for (let i = 1; i < same.length; i++) {
      const [a, ra] = same[i - 1], [b, rb] = same[i];
      const air = rb.left - ra.right, overlapY = Math.min(ra.bottom, rb.bottom) - Math.max(ra.top, rb.top);
      if (overlapY > 1 && air < step) out.push(`«${name(a)}» y «${name(b)}» quedan pegadas (${air.toFixed(1)} px entre ellas; mínimo un paso, ${step.toFixed(1)} px)`);
    }
  }
  return { title: row.querySelector('.shelf__heading').textContent, lines: lines.length, problems: out };
}"""

# Como la tele de Fernando (7 dic 2026): 14 episodios con «Hoy» y uno lejano que ya dice el mes, y siete estrenos (la demo).
TV_LIKE_DAYS = (-6, -5, -4, -3, -2, -1, 0, 0, 1, 2, 4, 6, 10, 30)


@pytest.mark.parametrize("size", SIZES, ids=lambda s: f"{s[0]}x{s[1]}-{s[2]}")
def test_g8_dated_rows_keep_their_lines(server, size):  # noqa: F811
    """G8 · Las filas con fechas («Lo nuevo de lo tuyo» y «Llega pronto») tienen su propio alto (tokens.css · --row-height-timeline,
    --row-height-coming): la línea del día no se monta en el título, el episodio de abajo no lo corta el fundido y las fechas no
    se pegan ni se cortan, con la pieza enfocada al principio, en medio y al final (QA 7 dic 2026, medido en la tele: 4 px del
    porqué, «T1 E7» partido, «10 dic en 3 días10 dic en 3 días» y «18 día:»)."""
    width, height, text = size
    _set_text_size(server, text)
    problems, checked = [], set()
    try:
        with playwright.sync_playwright() as p:
            browser = p.chromium.launch(channel=os.environ.get("ORBITAL_SMOKE_BROWSER") or None)
            page = browser.new_page(viewport={"width": width, "height": height})
            with_videos(page)
            catalog, lists = _latest_lists(server, TV_LIKE_DAYS)
            page.route("**/api/foryou", catalog)
            page.route("**/api/foryou/lists", lists)
            _open(page, f"{server}/?seccion=media", 2500)
            for _ in range(40):
                _press(page, "ArrowDown", wait=800)
                title = page.evaluate("document.querySelector('.shelf__row--current .shelf__heading')?.textContent || ''")
                kind = "Lo nuevo de lo tuyo" if "Lo nuevo de lo tuyo" in title else "Llega pronto" if "Llega pronto" in title else None
                if not kind or kind in checked:
                    continue
                checked.add(kind)
                for step in range(16):
                    got = page.evaluate(DATED_LINES)
                    problems += [f"{kind}, pieza {step + 1} ({width}×{height}, letra {text}): {x}" for x in got["problems"]]
                    before = _focus_at(page)
                    _press(page, "ArrowRight", wait=700)
                    if _focus_at(page) == before:
                        break
                if len(checked) == 2:
                    break
            browser.close()
    finally:
        _set_text_size(server, "normal")
    assert checked == {"Lo nuevo de lo tuyo", "Llega pronto"}, f"No llegué a las dos filas con fechas: {checked}"
    assert not problems, "Las líneas de fecha chocan, se cortan o se pegan: " + " | ".join(sorted(set(problems)))


@pytest.fixture(scope="module", params=SIZES, ids=lambda s: f"{s[0]}x{s[1]}-{s[2]}")
def focus_walk(request, server):  # noqa: F811
    """Recorre cada lugar donde algo crece, una vez por tamaño y letra, y mide la pieza enfocada en cada parada."""
    width, height, size = request.param
    _set_text_size(server, size)
    found: dict[str, dict] = {}
    errors: list[str] = []
    shots = os.environ.get("ORBITAL_FOCUS_SHOTS")  # una carpeta: una captura por parada (para revisar a ojo)
    try:
        with playwright.sync_playwright() as p:
            browser = p.chromium.launch(channel=os.environ.get("ORBITAL_SMOKE_BROWSER") or None)
            for scenes in (_focus_scenes, _touch_scenes):
                context = browser.new_context(viewport={"width": width, "height": height}, has_touch=scenes is _touch_scenes)
                page = context.new_page()
                with_videos(page)
                page.on("pageerror", lambda exc: errors.append(str(exc)))
                for scene in scenes(page, server):
                    found[scene] = page.evaluate(FOCUS_ROOM)
                    if shots:
                        name = "".join(c if c.isalnum() else "-" for c in f"{width}x{height}-{size}-{scene}")
                        page.screenshot(path=str(Path(shots) / f"{name}.png"))
                # Un pedido interceptado que sigue en vuelo al cerrar tiraba la siguiente vuelta (TargetClosedError, CI de Windows).
                page.unroute_all(behavior="ignoreErrors")
                context.close()
            browser.close()
    finally:
        _set_text_size(server, "normal")
    assert not errors, errors
    return {"size": f"{width}×{height}, letra {size}", "found": found}


def focus_problems(scene: str, size: str, m: dict) -> list[str]:
    """Lo que choca con lo de arriba o queda cortado, en palabras: la pieza, la pantalla, el tamaño, cuánto y qué arreglar."""
    out = []
    for h in m["hits"]:
        if h["px"] > FOCUS_SLACK:
            out.append(f"{scene} ({size}): «{h['piece']}» ({h['kind']}) crecida choca {h['px']:.1f} px con {h['against']}. "
                       "Arreglo: reserva arriba lo que crece (--focus-room de su escala) o separa el título de la fila.")
    for c in m["cuts"]:
        sides = ", ".join(c["sides"]) or "se sale"
        out.append(f"{scene} ({size}): «{c['piece']}» ({c['kind']}) crecida queda cortada por {c['by']}: {sides}. "
                   "Arreglo: que su contenedor deje el lugar de lo que crece (o que crezca hacia adentro) y que la fila se "
                   "corra hasta que el fundido no la toque.")
    return out


def test_g8_focus_growth_never_hits_what_is_above(focus_walk):
    """G8 · Lo enfocado, ya crecido y quieto, no se encima (más de 1 px) con nada de arriba ni lo corta su contenedor, en cada
    pantalla donde algo crece: el Inicio, Explorar, Decide, Juegos, Películas y series (con «Lo nuevo de lo tuyo», «Llega
    pronto» y el Top 10), Colecciones, TV en vivo, Buscar y las fichas; con las flechas y con el dedo (Fernando, 7 dic 2026)."""
    found = focus_walk["found"]
    measured = [s for s, m in found.items() if m["pieces"]]
    must = ["Inicio · A continuación", "Explorar · el mosaico", "Películas y series · Para esta noche", "Películas y series · Lo nuevo de lo tuyo",
            "Películas y series · Llega pronto", "Top 10 de Netflix", "La ficha de una serie", "Buscar · resultados",
            "TV en vivo", "Juegos", "tocada"]
    missing = [m for m in must if not any(m in s for s in measured)]
    assert not missing, f"Sin pieza enfocada que medir en {missing} ({focus_walk['size']}); medidas: {measured}"
    bad = [p for scene, m in found.items() for p in focus_problems(scene, focus_walk["size"], m)]
    assert not bad, "Lo enfocado choca o se corta:\n" + "\n".join(bad)


def test_g8_self_check_sees_a_card_growing_over_its_title():
    """Una fila con su título pegado a la tarjeta enfocada, que crece 1,1 desde el centro (choca con el título), y otra con lugar
    arriba (no choca); y una tarjeta que crece dentro de un contenedor que la recorta: el medidor ve el choque y el corte."""
    html = """<style>
      .row { position: absolute; left: 40px; width: 600px; }
      .row h2 { margin: 0; font-size: 24px; line-height: 30px; height: 30px; }
      .track { display: flex; gap: 20px; align-items: flex-end; }
      .card { width: 100px; height: 150px; background: #a33; border: 0; transition: transform .2s; }
      .card.is-focused { transform: scale(1.1); }
      .tight { top: 20px; }
      .roomy { top: 220px; } .roomy .track { padding-top: 12px; }
      .clip { position: absolute; left: 420px; top: 220px; width: 200px; height: 160px; overflow: hidden; padding-top: 5px; }
    </style>
    <section class="row tight"><h2>Destacados</h2><div class="track"><button class="card is-focused" aria-label="Dune"></button>
      <button class="card" aria-label="Arrival"></button></div></section>
    <section class="row roomy"><h2>En tendencia</h2><div class="track"><button class="card is-focused" aria-label="Severance"></button>
      <button class="card" aria-label="Silo"></button></div></section>
    <div class="clip"><button class="card is-focused" aria-label="Andor"></button></div>"""
    got = _self_check_page(html, lambda page: page.evaluate(FOCUS_ROOM))
    problems = focus_problems("Autoprueba", "700×500", got)
    assert any("«Dune»" in p and "Destacados" in p and "choca" in p for p in problems), (got, problems)
    assert not any("«Severance»" in p for p in problems), (got, problems)
    assert any("«Andor»" in p and "cortada" in p for p in problems), (got, problems)


CUE_ROOM = measurer("cue_room.js")


@pytest.mark.parametrize("size", SIZES, ids=lambda s: f"{s[0]}x{s[1]}-{s[2]}")
def test_g8_nothing_of_the_focused_row_goes_under_the_cue(server, size):  # noqa: F811
    """G8 · En Películas y series y en el Inicio, lo de la fila enfocada (pósters, su pie, el día y el episodio de «Lo nuevo de lo
    tuyo», la fecha de «Llega pronto») nunca queda bajo la señal de abajo que anuncia el grupo siguiente ni dentro de su fundido,
    bajando fila por fila con ↓ y subiendo de grupo en grupo con RePág, con datos como los de la tele (14 episodios con «Hoy» y
    siete estrenos). QA 7 dic 2026: los «T1 E7» de abajo salían partidos por el fundido y a 1280 bajo «Top 10 en Netflix ⌄»."""
    width, height, text = size
    _set_text_size(server, text)
    problems, rows = set(), []
    try:
        with playwright.sync_playwright() as p:
            browser = p.chromium.launch(channel=os.environ.get("ORBITAL_SMOKE_BROWSER") or None)
            page = browser.new_page(viewport={"width": width, "height": height})
            with_videos(page)
            catalog, lists = _latest_lists(server, TV_LIKE_DAYS)
            page.route("**/api/foryou", catalog)
            page.route("**/api/foryou/lists", lists)
            _open(page, f"{server}/?seccion=media", 2500)
            for key in ["ArrowDown"] * 30 + ["PageUp"] * 12:
                _press(page, key, wait=750)
                got = page.evaluate(CUE_ROOM)
                if got["row"] and got["row"] not in rows:
                    rows.append(got["row"])
                problems.update(got["problems"])
            _open(page, server, 900)
            for _ in range(6):
                _press(page, "ArrowDown", wait=750)
                problems.update(page.evaluate(CUE_ROOM)["problems"])
            browser.close()
    finally:
        _set_text_size(server, "normal")
    assert any("Lo nuevo de lo tuyo" in r for r in rows) and any("Llega pronto" in r for r in rows), rows
    assert not problems, f"Lo de la fila enfocada queda bajo la señal o su fundido ({width}×{height}, letra {text}): " + " | ".join(sorted(problems))


WHOLE = measurer("whole_pieces.js")


def _whole_scenes(page, base: str):
    """Las pantallas donde la revisión del 7 dic encontró controles recortados, pies bajo la orilla o palabras partidas."""
    catalog, lists = _latest_lists(base, TV_LIKE_DAYS)
    page.route("**/api/foryou", catalog)
    page.route("**/api/foryou/lists", lists)
    _open(page, base, 900)
    yield "Inicio"
    _press(page, "q", wait=2200)
    yield "Explorar"
    _open(page, f"{base}/?seccion=media", 2500)
    yield "Películas y series"
    for _ in range(30):
        _press(page, "ArrowDown", wait=500)
        title = page.evaluate("document.querySelector('.shelf__row--current .shelf__heading')?.textContent || ''")
        if "Lo nuevo de lo tuyo" in title:
            page.wait_for_timeout(500)
            yield "Películas y series · Lo nuevo de lo tuyo"
        if "Llega pronto" in title:
            page.wait_for_timeout(500)
            yield "Películas y series · Llega pronto"
            break
    _open(page, f"{base}/?seccion=media", 1500)
    page.locator('.hero__kinds .pill[aria-label="Biblioteca"]').click()
    page.wait_for_timeout(2000)
    yield "Biblioteca"
    _open(page, base, 900)
    _press(page, "s", wait=1200)
    yield "Buscar"
    page.keyboard.type("dune")
    page.wait_for_timeout(2500)
    yield "Buscar con resultados"
    _open(page, f"{base}/?serie=tt0386676", 1800)
    yield "La ficha de una serie"
    _press(page, "ArrowDown", "ArrowDown", wait=700)
    yield "La ficha · abajo"
    _open(page, f"{base}/?seccion=tv", 1800)
    yield "TV en vivo"


@pytest.mark.parametrize("size", SIZES, ids=lambda s: f"{s[0]}x{s[1]}-{s[2]}")
def test_controls_texts_and_words_are_whole(server, size):  # noqa: F811
    """Lo que se ve está entero (QA 7 dic 2026, segunda revisión): ningún control (botón, tecla, cápsula, opción) recortado por
    la orilla o por lo que lo contiene, ni el enfocado dentro de un fundido; ningún texto de la pieza enfocada o de su fila bajo
    la orilla, recortado o dentro del fundido; ninguna palabra partida en dos renglones sin guion. A 1920 y 1280, letra normal
    y muy grande, con datos como los de la tele."""
    width, height, text = size
    _set_text_size(server, text)
    found: dict[str, list] = {}
    try:
        with playwright.sync_playwright() as p:
            browser = p.chromium.launch(channel=os.environ.get("ORBITAL_SMOKE_BROWSER") or None)
            page = browser.new_page(viewport={"width": width, "height": height})
            with_videos(page)
            for scene in _whole_scenes(page, server):
                got = page.evaluate(WHOLE)
                if got:
                    found[scene] = got
            browser.close()
    finally:
        _set_text_size(server, "normal")
    assert not found, f"Algo no se ve entero ({width}×{height}, letra {text}): " + json.dumps(found, ensure_ascii=False)[:4000]


# ── IN-3 b · lo que sube en Colecciones se desvanece (Fer, 15 dic 2026) ───────────────────────────────────────────────────────
# Antes (V14) la tarjeta que la orilla de arriba cortaba se escondía entera y dejaba un hueco; ahora sigue a la vista y se
# desvanece hacia arriba en el fundido fijo de la lista. Abajo sigue «o entero o nada». clipped_text.js no cuenta lo que va bajo
# una máscara: esta prueba mide que esa máscara de verdad funde el renglón cortado (no un fundido que acaba antes, o ninguno).
CLIPPED = (HERE / "clipped_text.js").read_text(encoding="utf-8")
CUT_AT_TOP = """() => {
  const grid = document.querySelector('.showcase__grid');
  // La segunda tarjeta con texto propio: su primer renglón queda partido justo en la orilla de arriba.
  const card = [...grid.querySelectorAll('.showcase__tiles > *')][1];
  const line = card.querySelector('.eyebrow, .list-entry__text *, .showcase__text *') || card;
  const r = line.getBoundingClientRect();
  grid.scrollTop += r.top + r.height / 2 - grid.getBoundingClientRect().top;
  grid.dispatchEvent(new Event('scroll'));
  return card.getAttribute('data-focus-id');
}"""
FADE_STATE = """(id) => {
  const grid = document.querySelector('.showcase__grid');
  const card = grid.querySelector(`[data-focus-id="${id}"]`);
  const box = grid.getBoundingClientRect(), r = card.getBoundingClientRect();
  const s = getComputedStyle(grid);
  const mask = s.maskImage && s.maskImage !== 'none' ? s.maskImage : s.webkitMaskImage;
  const stops = [...mask.matchAll(/(rgba?\\([^)]*\\))\\s+([\\d.]+)px/g)].map((m) => [m[1], parseFloat(m[2])]);
  const bottomCut = [...grid.querySelectorAll('.showcase__tiles > *')].filter((t) => t.getBoundingClientRect().bottom > box.bottom + 1
    && t.getBoundingClientRect().top < box.bottom);
  // ¿Algún renglón de texto de la tarjeta cruza la orilla? (solo entonces la autoprueba sin fundido tiene algo que ver).
  const walker = document.createTreeWalker(card, NodeFilter.SHOW_TEXT);
  let crosses = false;
  for (let n = walker.nextNode(); n && !crosses; n = walker.nextNode()) {
    if (!n.textContent.trim()) continue;
    const range = document.createRange(); range.selectNodeContents(n);
    crosses = [...range.getClientRects()].some((q) => q.top < box.top - 1 && q.bottom > box.top + 1);
  }
  return { visible: getComputedStyle(card).visibility !== 'hidden', cutTop: r.top < box.top - 1 && r.bottom > box.top + 1, crosses,
           stops, bottomHidden: bottomCut.every((t) => getComputedStyle(t).visibility === 'hidden') };
}"""


def _cut_colecciones(page, base: str) -> str:
    _open(page, f"{base}/?seccion=media", 2500)
    page.locator('.hero__kinds .pill[aria-label="Colecciones"]').click()
    page.locator(".showcase [data-focus-id^='col:']").first.wait_for(timeout=30000)
    page.wait_for_timeout(1500)
    card = page.evaluate(CUT_AT_TOP)
    page.wait_for_timeout(400)
    return card


@pytest.mark.parametrize("size", SIZES, ids=lambda s: f"{s[0]}x{s[1]}-{s[2]}")
def test_in3b_a_card_cut_at_the_top_fades_instead_of_hiding(server, size):  # noqa: F811
    """La tarjeta que sube bajo la orilla de arriba se ve (no deja hueco) y su renglón partido cae en el fundido: la máscara de
    la lista empieza transparente en la orilla y llega a sólido más abajo de ese renglón. La de abajo sigue escondida entera."""
    width, height, text = size
    _set_text_size(server, text)
    try:
        with playwright.sync_playwright() as p:
            browser = p.chromium.launch(channel=os.environ.get("ORBITAL_SMOKE_BROWSER") or None)
            page = browser.new_page(viewport={"width": width, "height": height}, reduced_motion="reduce")
            card = _cut_colecciones(page, server)
            state = page.evaluate(FADE_STATE, card)
            cut = [c for c in page.evaluate(CLIPPED) if "showcase" in c["where"] or "list-entry" in c["where"]]
            page.evaluate("document.querySelector('.showcase__grid').style.setProperty('mask-image', 'none')")
            page.evaluate("document.querySelector('.showcase__grid').style.setProperty('-webkit-mask-image', 'none')")
            bare = [c for c in page.evaluate(CLIPPED) if c["kind"] == "mitad"]
            browser.close()
    finally:
        _set_text_size(server, "normal")
    assert state["cutTop"] and state["visible"], f"la tarjeta cortada arriba se esconde (hueco): {state}"
    first, solid = state["stops"][0], next((px for color, px in state["stops"] if color.startswith("rgb(")), 0)
    assert first[0].startswith("rgba") and first[0].endswith(", 0)") and first[1] == 0, f"sin fundido en la orilla: {state['stops']}"
    assert solid >= 24, f"el fundido de arriba es muy corto: {state['stops']}"
    assert state["bottomHidden"], "abajo sigue «o entero o nada»"
    assert not [c for c in cut if c["kind"] == "mitad"], cut
    if state["crosses"]:  # con un renglón en la orilla, sin el fundido la guardia sí lo ve partido
        assert bare, "autoprueba: sin el fundido, el renglón partido sí se ve cortado (la guardia lo ve)"

"""Las guardias del iPhone que se miden en pantalla (7 dic 2026; docs/sistema-de-diseno.md § «Guardias del iPhone»).

G1 · aire parejo medido en píxeles (EvenAir.swift), G2 · lo que comparte renglón comparte centro y alto
(DecidePolishUITests, GamesPolishUITests), G4 · los datos no van encima del arte y el nombre se dice una vez
(DesignRulesTests+Decide/OnArt) y G7 · hojas y paneles a la medida (DesignRulesTests+Sheets). Las estáticas (G3, G5, G6) están
en tests/web/design-guards.test.mjs.

Se recorren las pantallas una vez por tamaño (1920×1080 y 1280×720) y letra (normal y muy grande) y cada guardia revisa lo
suyo. Cada una tiene su autoprueba: una página hecha a mano que sabe fallar (como test_clipped_text_sees_ellipses_and_side_cuts).
"""

from __future__ import annotations

import json
import os
import urllib.request
from pathlib import Path

import pytest
from test_ui_flows import with_videos
from test_ui_smoke import playwright, ready, server  # noqa: F401  (server es un fixture)

HERE = Path(__file__).parent
SIZES = [(1920, 1080, "normal"), (1280, 720, "normal"), (1920, 1080, "xlarge"), (1280, 720, "xlarge")]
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
    yield from _down(page, "Inicio", 6)  # las filas de abajo: la saga, el momento, lo que llega…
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
    page.keyboard.press("x")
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

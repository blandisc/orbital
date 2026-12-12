"""Pruebas de comportamiento en un navegador de verdad (R3-3, 11 nov 2026): lo que antes se cuidaba buscando expresiones en el
código fuente (`tests/web/tint.test.mjs`, `search.test.mjs`, `menu-paths.test.mjs`, `rendimiento.test.mjs`) se comprueba aquí
haciendo lo que haría alguien en el sillón: mover el foco, escribir, abrir y volver. Mismo servidor de demostración."""

from __future__ import annotations

from test_ui_flows import browser, open_at  # noqa: F401  (browser es un fixture)
from test_ui_smoke import fetch_retry, server  # noqa: F401  (server es un fixture)

FOCUSED = "(sel) => { const f = document.querySelector(sel + ' .is-focused'); return f ? (f.getAttribute('aria-label') || f.textContent).trim() : null; }"


def press(page, *keys, wait=350):
    for key in keys:
        page.keyboard.press(key)
        page.wait_for_timeout(wait)


def to_media(page):
    """Inicio → Juegos → Películas y series."""
    press(page, "e", "e", wait=500)
    page.wait_for_timeout(1300)


# --- El color del arte solo en las piezas que lo usan (antes: tint.test.mjs comparaba dos listas en el código) ------------

TINT_SNAPSHOT = """async () => {
  const { TINTED } = await import('/js/components/backdrop.js');
  const all = [document.documentElement, ...document.querySelectorAll('body *')];
  const tinted = TINTED.join(', ');
  // Cada elemento se recuerda por sí mismo (no por su lugar): un aviso que entra o sale no corre a los demás.
  window.__tintBefore = new Map(all.map((el) => [el, [getComputedStyle(el).getPropertyValue('--art-accent').trim(), !!el.closest(tinted)]]));
  return { values: all.map((el) => getComputedStyle(el).getPropertyValue('--art-accent').trim()), tinted,
    inside: all.map((el) => !!el.closest(tinted)),
    // Cada pieza teñida saca su --color-accent de su propio --art-accent (si el tema no la nombrara, heredaría el de <html>).
    stale: [...document.querySelectorAll(tinted)].filter((el) => { const s = getComputedStyle(el);
      return s.getPropertyValue('--color-accent').trim() !== s.getPropertyValue('--art-accent').trim(); }).map((el) => el.className),
    root: document.documentElement.style.cssText };
}"""

TINT_CHANGED = """([, tinted]) => {
  const all = [document.documentElement, ...document.querySelectorAll('body *')];
  const seen = window.__tintBefore;  // lo nuevo desde la foto de antes no tenía color que cambiar
  const changed = all.filter((el) => seen.has(el) && getComputedStyle(el).getPropertyValue('--art-accent').trim() !== seen.get(el)[0]);
  return { changed: changed.length, outside: changed.filter((el) => !el.closest(tinted) && !seen.get(el)[1]).map((el) => el.tagName + '.' + el.className).slice(0, 10),
    rootChanged: changed.includes(document.documentElement),
    orbit: (() => { const f = document.querySelector('.is-focused.card'); if (!f) return null; const s = getComputedStyle(f);
      return [s.getPropertyValue('--orbit-color'), s.getPropertyValue('--art-accent').trim()]; })() };
}"""


def test_art_tint_only_reaches_the_pieces_that_use_it(browser, server):  # noqa: F811
    """V1: al mover el foco a un título de otro color, el color del arte cambia solo en las piezas que lo usan (el fondo, las
    pantallas, los paneles, la tarjeta enfocada; la que deja el foco sale de ese grupo y eso no cuenta), nunca en <html> (que obligaba a recalcular toda la página), y cada pieza
    teñida lo lleva de verdad (su --color-accent es su --art-accent, no el de antes). Lo enfocado recibe el color en su órbita."""
    page = open_at(browser, server)
    to_media(page)
    press(page, "ArrowDown", wait=1200)
    before = page.evaluate(TINT_SNAPSHOT)
    assert not before["stale"], before["stale"]
    result = None
    for _ in range(8):  # hasta dar con un título de otro color
        press(page, "ArrowRight", wait=900)
        result = page.evaluate(TINT_CHANGED, [before["values"], before["tinted"], before["inside"]])
        if result["changed"]:
            break
    assert result and result["changed"], "ningún título de otro color en la fila"
    assert not result["outside"], result["outside"]
    assert not result["rootChanged"], "el color del arte se escribió en <html>"
    after = page.evaluate(TINT_SNAPSHOT)
    assert not after["stale"], after["stale"]
    assert "--art" not in after["root"], after["root"]
    orbit, accent = result["orbit"]
    assert accent and accent in orbit, result["orbit"]  # la órbita de lo enfocado sale del color de su arte
    assert not page.errors, page.errors


# --- Lo que salió del menú ☰ tiene camino con mando (antes: menu-paths.test.mjs buscaba expresiones en main.js) ------------

def test_entries_that_left_the_menu_have_a_path_with_the_pad(browser, server):  # noqa: F811
    """D5-A: Biblioteca (antes Guardado, BI-TV 3 dic 2026), Colecciones y Búsqueda avanzada se abren desde los íconos junto a «Todo · Películas · Series» (↑, ▶ y A;
    B vuelve al mismo ícono; también con un clic), y «Decide por mí» con «Desliza y guarda» desde Explorar (X; ↑ y A abren el mazo
    encima de Decide; B regresa a Decide). Con Trakt conectado en la demo (Guardado vive en Trakt)."""
    import urllib.request
    post = lambda path: urllib.request.urlopen(urllib.request.Request(f"{server}/api/foryou/trakt/{path}", method="POST"), timeout=10).read()  # noqa: E731
    post("link")
    try:
        paths_from_the_menu(browser, server)
    finally:
        post("unlink")


def paths_from_the_menu(browser, server):  # noqa: F811
    page = open_at(browser, server)
    to_media(page)
    for _ in range(5):
        if page.locator(".hero__kinds .pill.is-focused").count():
            break
        press(page, "ArrowUp", wait=400)
    opened = {}
    for label, screen in (("Biblioteca", "section.list-screen"), ("Colecciones", "section.showcase"), ("Búsqueda avanzada", "section.filter")):
        for _ in range(8):
            if page.locator(".hero__kinds .pill.is-focused").get_attribute("aria-label") == label:
                break
            press(page, "ArrowRight", wait=250)
        assert page.locator(".hero__kinds .pill.is-focused").get_attribute("aria-label") == label
        press(page, "Enter", wait=1200)
        opened[label] = page.locator(f"{screen}:not([hidden])").count() == 1
        press(page, "Escape", wait=900)
        assert page.locator(".hero__kinds .pill.is-focused").get_attribute("aria-label") == label, f"B no volvió a {label}"
    assert all(opened.values()), opened
    # Con el mouse: un clic en el ícono abre lo mismo.
    page.locator('.hero__kinds .pill[aria-label="Colecciones"]').click()
    page.locator("section.showcase:not([hidden])").wait_for(timeout=5000)
    press(page, "Escape", wait=900)
    # Explorar: D (R3) abre Decide por mí (EX-M: Explorar es solo el mosaico, X ya no); RB abre «Desliza y guarda» (AD-11: el pie lo dice, «RB · Desliza y guarda»); B vuelve a Decide.
    press(page, "q", "q", "q", wait=600)
    page.wait_for_timeout(1200)
    assert page.locator("section.foryou:not([hidden])").count() == 1
    press(page, "d", wait=1500)
    page.locator("section.decide:not([hidden])").wait_for(timeout=5000)
    assert "Desliza y guarda" in page.locator(".decide").inner_text(), "El camino del mando se ve en el pie"
    press(page, "e", wait=1500)
    page.locator("section.match:not([hidden])").wait_for(timeout=5000)
    press(page, "Escape", wait=900)
    assert page.locator("section.match:not([hidden])").count() == 0
    assert page.locator("section.decide:not([hidden])").count() == 1, "B en el mazo no regresó a Decide"
    assert not page.errors, page.errors


# --- Buscar escribe, filtra y elige (antes: search.test.mjs buscaba expresiones en search.js y search.css) -----------------

SEARCH_LAYOUT = """() => {
  const kb = document.querySelector('.search .keyboard').getBoundingClientRect();
  const res = document.querySelector('.search__results').getBoundingClientRect();
  const first = document.querySelector('.search .keyboard .key, .search .keyboard button');
  const row = [...document.querySelectorAll('.search .keyboard button')].filter((b) => Math.abs(b.getBoundingClientRect().top - first.getBoundingClientRect().top) < 2);
  const bg = getComputedStyle(document.querySelector('section.search')).backgroundImage;
  return { left: kb.right <= res.left + 1, columns: row.length, firstKey: row[0]?.textContent.trim(),
    focusedKey: document.querySelector('.search .keyboard .is-focused')?.textContent.trim(), sky: /radial-gradient/.test(bg),
    heads: [...document.querySelectorAll('.search__results h2, .search__results h3, .search__results .section-head')].map((n) => n.textContent.trim()) };
}"""


def test_search_writes_filters_and_picks(browser, server):  # noqa: F811
    """T7/P4: Buscar abre con el teclado alfabético de 7 columnas a la izquierda (empieza en la A) y los resultados a la derecha,
    sobre el cielo del sistema; con la caja vacía sugiere lo tuyo (sin «Populares»); con el mando A escribe y los resultados se
    filtran en vivo; → desde la orilla entra a los resultados y ← regresa al teclado. (A abre lo elegido: test_ui_flows ·
    test_search_types_and_picks.)"""
    page = open_at(browser, server)
    press(page, "s", wait=1200)
    layout = page.evaluate(SEARCH_LAYOUT)
    assert layout["left"] and layout["columns"] == 7 and layout["firstKey"] == "A" and layout["focusedKey"] == "A", layout
    assert layout["sky"], layout
    heads = " · ".join(layout["heads"])
    assert "Seguir viendo" in heads and "Tus juegos" in heads and "Populares" not in heads, heads
    # GB1 (Fernando, 3 dic 2026): sin «Por género», como el iPhone; el género vive en la búsqueda avanzada.
    assert "Por género" not in heads, heads
    # Con el mando: A escribe la letra enfocada («A»), ▶ ▶ y A escriben «C»… hasta «ha» de Hades (H es la primera de la fila 2).
    press(page, "ArrowDown", "Enter", wait=300)  # H
    press(page, "ArrowUp", "Enter", wait=300)  # A
    page.wait_for_timeout(1200)
    typed = page.locator(".search input, .search .search__field").first.input_value() if page.locator(".search input").count() \
        else page.locator(".search .search__field").first.inner_text()
    assert typed.lower().startswith("ha"), typed
    names = page.evaluate("() => [...document.querySelectorAll('.search__results .card')].map((c) => c.getAttribute('aria-label') || '')")
    assert names and all("ha" in n.lower() for n in names), names  # filtra: solo lo que dice «ha»
    assert any("Hades" in n for n in names), names
    # → desde la orilla del teclado entra a los resultados; ← desde la primera columna vuelve.
    for _ in range(8):
        if page.locator(".search__results .is-focused").count():
            break
        press(page, "ArrowRight", wait=150)
    assert page.locator(".search__results .is-focused").count() == 1
    press(page, "ArrowLeft", wait=300)
    assert page.locator(".search__results .is-focused").count() == 0 and page.locator(".search .keyboard .is-focused").count() == 1
    for _ in range(8):
        if page.locator(".search__results .is-focused").count():
            break
        press(page, "ArrowRight", wait=150)
    assert page.evaluate(FOCUSED, ".search__results")  # A abre lo elegido: test_ui_flows · test_search_types_and_picks
    assert not page.errors, page.errors


# --- Moverse en una fila solo repinta dos tarjetas (antes: rendimiento.test.mjs leía shelf.js) -----------------------------

def test_moving_in_a_row_repaints_only_two_cards(browser, server):  # noqa: F811
    """V2: en Películas y series, ▶ dentro de una fila cambia la clase de la tarjeta que deja el foco y la que lo recibe, nada
    más (antes recorría todas las filas en cada tecla)."""
    page = open_at(browser, server)
    to_media(page)
    press(page, "ArrowDown", wait=1200)
    page.evaluate("""() => { window.__touched = new Set();
      window.__watch = new MutationObserver((list) => { for (const m of list) if (m.target.classList?.contains('card')) window.__touched.add(m.target); });
      window.__watch.observe(document.querySelector('.shelf'), { subtree: true, attributes: true, attributeFilter: ['class'] }); }""")
    counts = []
    for _ in range(3):
        page.evaluate("() => window.__touched.clear()")
        press(page, "ArrowRight", wait=500)
        counts.append(page.evaluate("() => window.__touched.size"))
    assert max(counts) <= 2, counts
    assert not page.errors, page.errors


# --- Un solo nombre por título (R3-8): lo que la ficha trae en tu idioma lo toman las filas al volver ------------------------

FOCUSED_CARD = """() => { const f = document.querySelector('.shelf .card.is-focused'); if (!f) return null;
  const row = f.closest('.shelf__row'); const rows = [...document.querySelectorAll('.shelf__row')];
  return { at: [rows.indexOf(row), [...row.querySelectorAll('.card')].indexOf(f)], label: f.getAttribute('aria-label') || '' }; }"""
CARD_AT = """([r, c]) => [...document.querySelectorAll('.shelf__row')][r]?.querySelectorAll('.card')[c]?.getAttribute('aria-label') || ''"""


def test_the_title_page_name_is_the_one_the_rows_show(browser, server):  # noqa: F811
    """La ficha llega con el nombre en tu idioma (aquí, «… en español»): al volver, la tarjeta de la fila dice lo mismo, sin
    esperar a la siguiente vuelta del servidor (antes: «Dune: Part Two» en la fila y «Dune: Parte dos» en la ficha)."""
    page = open_at(browser, server)

    def spanish(route):
        res = fetch_retry(route)
        data = res.json()
        if isinstance(data, dict) and data.get("title"):
            data["title"] = f"{data['title']} en español"
        route.fulfill(response=res, json=data)

    page.route("**/api/stremio/title/**", spanish)
    page.route("**/api/launch", lambda route: route.fulfill(status=409, json={"detail": "prueba"}))  # nada se abre
    to_media(page)
    page.locator(".shelf .card.is-focused").wait_for()
    before = page.evaluate(FOCUSED_CARD)
    assert before and "en español" not in before["label"], before
    press(page, "x", wait=600)  # X: la ficha (A en «Seguir viendo» lo pondría a ver)
    page.locator(".title__name, .title h1, .title [class*=name]").first.wait_for(state="attached")
    page.wait_for_function("() => /en español/.test(document.querySelector('section.title')?.textContent || '')", timeout=8000)
    press(page, "Escape", wait=900)
    page.wait_for_function(f"(at) => /en español/.test(({CARD_AT})(at))", arg=before["at"], timeout=5000)
    after = page.evaluate(FOCUSED_CARD)
    assert after["at"] == before["at"] and "en español" in after["label"], (before, after)
    assert not page.errors, page.errors
    page.close()


# --- Menos ruido (MN-A, 27 nov 2026) -------------------------------------------------------------------------------------

def _with_players(browser, server, players):  # noqa: F811
    """Una página cuyo /api/system dice estos jugadores (la demo no lee mandos: dice null)."""
    import json

    from test_ui_flows import ready

    page = browser.new_page(viewport={"width": 1920, "height": 1080})
    errors: list[str] = []
    page.on("pageerror", lambda exc: errors.append(str(exc)))
    page.errors = errors

    def system(route):
        response = fetch_retry(route)
        route.fulfill(response=response, body=json.dumps({**response.json(), "players": players}))

    page.route("**/api/system", system)
    page.goto(server)
    ready(page)
    page.wait_for_timeout(600)
    return page


TABS_LEFT = "() => Math.round(document.querySelector('.status-bar__tabs').getBoundingClientRect().left)"


def test_controllers_hide_without_moving_the_sections(browser, server):  # noqa: F811
    """Sin controles el indicador no se ve; con uno, sí. Las secciones de en medio no se mueven entre una y otra (auditoría:
    se recorrían 43 px al llegar el primero o irse el último)."""
    none = _with_players(browser, server, [])
    assert none.locator(".pad-lights").is_hidden()
    left_none = none.evaluate(TABS_LEFT)
    one = _with_players(browser, server, [{"player": 1, "battery": "low"}])
    assert one.locator(".pad-lights").is_visible()
    assert one.locator(".pad-lights").get_attribute("aria-label") == "1 control · batería baja · Jugadores"
    assert abs(one.evaluate(TABS_LEFT) - left_none) <= 1
    assert not none.errors and not one.errors, none.errors + one.errors


HERO_BUTTONS = "() => [...document.querySelectorAll('.hero .button-row button, .feature-hero__actions button')].map((b) => b.getAttribute('aria-label') || b.textContent.trim())"
CUE = "() => { const c = document.querySelector('.shelf__cue'); return c && !c.hidden ? c.textContent.trim() : null; }"
CURRENT_ROW = "() => document.querySelector('.shelf__row--current .shelf__heading')?.textContent || ''"


def test_shelf_says_what_comes_next_instead_of_peeking(browser, server):  # noqa: F811
    """Películas y series: el destacado ya no lleva el redondo de «Episodios»/«Ficha» (está en ··· y en el pie); abajo, la
    señal dice el nombre de la fila siguiente, un clic baja a ella, y en la última fila no hay señal."""
    page = open_at(browser, server)
    to_media(page)
    buttons = page.evaluate(HERO_BUTTONS)
    assert not any(label.endswith(("Episodios", "Ficha")) for label in buttons), buttons
    first = page.evaluate(CUE)
    assert first, "sin señal en la primera fila"
    page.locator(".shelf__cue").click()
    page.wait_for_timeout(900)
    assert page.evaluate(CURRENT_ROW).startswith(first), (first, page.evaluate(CURRENT_ROW))
    for _ in range(40):  # hasta la última fila
        before = page.evaluate(CURRENT_ROW)
        press(page, "ArrowDown", wait=250)
        if page.evaluate(CURRENT_ROW) == before:
            break
    assert page.evaluate(CUE) is None
    assert not page.errors, page.errors


DOOR = """() => { const d = document.querySelector('.decide-door'); return d && { dice: !!d.querySelector('.decide-door__dice svg'),
  posters: d.querySelectorAll('img').length, title: d.querySelector('.decide-door__title')?.textContent };}"""


def test_the_interface_is_in_inter_and_the_door_shows_the_dice(browser, server):  # noqa: F811
    """TF-B: la letra que se pinta es Inter (cargada de Orbital, no la del sistema). PD-B: la puerta de «Decide por mí» lleva el
    dado y ningún póster."""
    page = open_at(browser, server)
    assert page.evaluate("document.fonts.check('600 24px Inter') && [...document.fonts].some((f) => f.family.includes('Inter') && f.status === 'loaded')")
    to_media(page)
    assert page.evaluate(DOOR) == {"dice": True, "posters": 0, "title": "Decide por mí"}
    assert not page.errors, page.errors


KINDS_RIGHT = "() => Math.round(document.querySelector('.hero__kinds').getBoundingClientRect().right)"


def test_media_tools_never_leave_the_screen(browser, server):  # noqa: F811
    """1280 con letra muy grande: «Búsqueda avanzada» se salía por la derecha. BC-A (11 dic 2026): la barra va siempre plegada
    en sus íconos y solo la enfocada (o la señalada) abre su nombre, sin salirse de la pantalla."""
    page = open_at(browser, server, width=1280, height=800)  # la Legion Go en la mano
    page.evaluate("document.documentElement.dataset.textSize = 'xlarge'")
    to_media(page)
    assert page.evaluate(KINDS_RIGHT) <= 1280
    assert page.evaluate(NAMES_OPEN) == []  # plegada: ningún nombre a la vista
    # Señalada (el puntero; con el mando, enfocada): su nombre se abre y la fila sigue dentro de la pantalla.
    page.locator('.hero__kinds .pill--named[aria-label="Búsqueda avanzada"]').hover()
    page.wait_for_timeout(500)
    assert page.evaluate(NAMES_OPEN) == ["Búsqueda avanzada"]
    assert page.evaluate(KINDS_RIGHT) <= 1280
    page.evaluate("document.documentElement.dataset.textSize = 'normal'")
    assert not page.errors, page.errors


NAMES_OPEN = """() => [...document.querySelectorAll('.hero__kinds .pill')].filter((p) => p.querySelector('.pill__name')
  .getBoundingClientRect().width > 20).map((p) => p.getAttribute('aria-label'))"""
HERO_FRAME = """() => { const q = (s) => document.querySelector(s); const name = q('.hero__logo:not([hidden])') || q('.hero__title');
  const r = (e) => { const b = e.getBoundingClientRect(); return [Math.round(b.top), Math.round(b.height)]; };
  return { bar: r(q('.hero__kinds')), name: r(name), buttons: !q('.hero').classList.contains('hero--no-buttons'),
    facts: !q('.hero').classList.contains('hero--no-facts'), eyebrow: q('.hero__eyebrow').innerText.trim(),
    row: q('.shelf__row--current .shelf__heading')?.textContent.trim(), factsHeight: Math.round(q('.hero__facts').getBoundingClientRect().height),
    text: q('.hero__facts').innerText.replace(/\\s+/g, ' ') }; }"""


def test_media_hero_is_the_same_in_every_row(browser, server):  # noqa: F811
    """BC-A (Fernando, 11 dic 2026: «que esa barra… sea fija y que no estés cambiando el ancho del título… dependiendo del
    renglón»; «debería aparecer en todos el call to action»): en cada fila la barra queda donde estaba, el nombre mide lo mismo,
    y se ven sus datos y sus botones; sin porqué arriba (lo dice la fila)."""
    for width, height in ((1920, 1080), (1280, 800), (1280, 720)):
        page = open_at(browser, server, width=width, height=height)
        to_media(page)
        frames = []
        for _ in range(14):
            page.wait_for_timeout(700)
            frames.append(page.evaluate(HERO_FRAME))
            press(page, "ArrowDown", wait=200)
        assert len({str(f["bar"]) for f in frames}) == 1, (width, frames)
        assert len({str(f["name"]) for f in frames}) == 1, (width, frames)
        assert all(f["buttons"] and f["facts"] and not f["eyebrow"] for f in frames), (width, frames)
        assert not page.errors, page.errors
        page.close()


# --- «Decide por mí» › Filtros como el iPhone: varios premios y «según» quién (Fernando, 3 dic 2026) ----------------------

CURRENT_QUESTION = """() => { const q = document.querySelector('.decide__question.is-current'); return q && {
  label: q.querySelector('.decide__label').textContent,
  on: [...q.querySelectorAll('.pill[aria-checked="true"]')].map((p) => p.textContent.replace('✓ ', '')),
  focused: q.querySelector('.pill.is-focused')?.textContent.replace('✓ ', '') }; }"""


def test_decide_filters_pick_several_awards_and_rating_sources(browser, server):  # noqa: F811
    """Con el mando: en «Premios» ◀ ▶ recorren y A marca o desmarca (varios a la vez); en «Con que cumpla una basta», IMDb y
    Trakt de entrada y al menos una. Con el mouse, un clic marca o desmarca. El pie lo dice («A Marcar») y al cerrar se pide con
    todos los premios elegidos."""
    page = open_at(browser, server)
    asked = []
    page.on("request", lambda r: "/api/foryou/decide?" in r.url and asked.append(r.url))
    to_media(page)
    press(page, "q", "q", "q", wait=600)
    page.wait_for_timeout(1200)
    press(page, "d", wait=1500)
    page.locator("section.decide:not([hidden])").wait_for(timeout=5000)
    for _ in range(6):
        if page.locator(".decide__strip .decide__filters[aria-label='Filtros'].is-focused").count():
            break
        press(page, "ArrowRight", wait=300)
    press(page, "Enter", wait=600)
    page.locator(".decide__panel:not([hidden])").wait_for(timeout=3000)
    for _ in range(10):
        if page.evaluate(CURRENT_QUESTION)["label"] == "Premios":
            break
        press(page, "ArrowDown", wait=250)
    assert page.evaluate(CURRENT_QUESTION) == {"label": "Premios", "on": [], "focused": "Óscar"}
    assert "Marcar" in page.locator(".hints").inner_text(), "el pie dice qué hace A en una pregunta de varias"
    press(page, "Enter", "ArrowRight", "Enter", "ArrowRight", "ArrowRight", "Enter")
    assert page.evaluate(CURRENT_QUESTION)["on"] == ["Óscar", "Emmy", "Cannes"]
    page.locator(".decide__question.is-current .pill", has_text="Emmy").click()  # con el mouse: desmarca
    page.wait_for_timeout(300)
    assert page.evaluate(CURRENT_QUESTION)["on"] == ["Óscar", "Cannes"]
    for _ in range(5):
        if page.evaluate(CURRENT_QUESTION)["label"] == "Con que cumpla una basta":
            break
        press(page, "ArrowUp", wait=250)
    assert page.evaluate(CURRENT_QUESTION)["on"] == ["IMDb", "Trakt"]
    press(page, "Enter", "ArrowRight", "Enter")  # quita IMDb; Trakt, la última, se queda
    assert page.evaluate(CURRENT_QUESTION)["on"] == ["Trakt"]
    press(page, "Escape", wait=1500)
    assert page.locator(".decide__panel:not([hidden])").count() == 0
    assert asked and "awards=oscar%2Cpalm" in asked[-1] and "sources=trakt" in asked[-1], asked
    assert not page.errors, page.errors


# --- T10-1 B (Fernando, 6 dic 2026): el Top 10 nunca se renumera; el puesto sin póster lleva su nombre y A lo busca ----------

TOP10_ROW = """() => { const row = [...document.querySelectorAll('.shelf__row')].find((r) => r.querySelector('.shelf__heading')?.textContent.includes('Top 10'));
  return row && { numbers: [...row.querySelectorAll('.card-ranked__number')].map((n) => n.textContent),
    labels: [...row.querySelectorAll('.card')].map((c) => c.getAttribute('aria-label')) }; }"""
TOP10_HEADING = """() => { const f = document.querySelector('.shelf .is-focused'); return f?.closest('.shelf__row')?.querySelector('.shelf__heading')?.textContent || ''; }"""
TOP10_FOCUSED = "() => document.querySelector('.shelf .card.is-focused')?.getAttribute('aria-label') || null"


def _to_top10(page):
    to_media(page)
    for _ in range(12):
        if "Top 10" in page.evaluate(TOP10_HEADING):
            return
        press(page, "ArrowDown", wait=500)
    raise AssertionError("no llegué a la fila del Top 10")


def test_top10_keeps_every_rank_and_the_gap_searches_its_name(browser, server):  # noqa: F811
    """En el demo, el 4 y el 7 de series no se identifican: la fila dice 1 a 10 sin saltarse ninguno, el 4 es una tarjeta con su
    nombre, el destacado no dice «Sin jugar todavía» y A (Enter) abre la búsqueda con ese nombre escrito. Con el mouse, el
    segundo clic hace lo mismo."""
    page = open_at(browser, server)
    _to_top10(page)
    row = page.evaluate(TOP10_ROW)
    assert row["numbers"] == [str(n) for n in range(1, 11)], row
    assert row["labels"][3] == "Puesto 4: Monstruo: La historia de Ed Gein" and row["labels"][6].startswith("Puesto 7: Salish")
    press(page, "ArrowRight", "ArrowRight", "ArrowRight", wait=400)
    assert page.evaluate(TOP10_FOCUSED) == "Puesto 4: Monstruo: La historia de Ed Gein"
    assert "Sin jugar" not in page.locator(".hero").first.inner_text()
    press(page, "Enter", wait=1200)
    assert page.locator(".search__query").inner_text().lower() == "monstruo: la historia de ed gein"
    press(page, "Escape", wait=800)
    # Con el mouse: el primer clic enfoca, el segundo busca.
    gap = page.locator('.shelf .card[aria-label^="Puesto 7:"]')
    gap.click()
    page.wait_for_timeout(500)
    gap.click()
    page.wait_for_timeout(1200)
    assert "salish" in page.locator(".search__query").inner_text().lower()
    assert not page.errors, page.errors

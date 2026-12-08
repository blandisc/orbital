"""Pruebas de humo de la interfaz en un navegador de verdad (Playwright), contra scripts/demo_server.py.

Corren en CI (que instala Playwright y Chromium). En la Legion Go se saltan si Playwright no está
instalado: no hace falta para usar Orbital.

    pip install playwright && python -m playwright install chromium
    python -m pytest tests/smoke          (ORBITAL_SMOKE_BROWSER=msedge: con el Edge instalado)
"""

from __future__ import annotations

import base64
import json
import os
import re
import socket
import subprocess
import sys
import time
import urllib.request
from pathlib import Path

import pytest

playwright = pytest.importorskip("playwright.sync_api")
ROOT = Path(__file__).resolve().parents[2]


def free_port() -> int:
    with socket.socket() as s:
        s.bind(("127.0.0.1", 0))
        return s.getsockname()[1]


@pytest.fixture(scope="module")
def server():
    port = free_port()
    process = subprocess.Popen([sys.executable, str(ROOT / "scripts" / "demo_server.py"), "--port", str(port)])
    url = f"http://127.0.0.1:{port}"
    deadline = time.monotonic() + 30
    while time.monotonic() < deadline:
        try:
            urllib.request.urlopen(f"{url}/api/health", timeout=1)
            break
        except OSError:
            time.sleep(.2)
    else:
        process.kill()
        pytest.fail("El servidor de prueba no arrancó")
    yield url
    process.kill()
    process.wait(5)


@pytest.fixture
def page(server):
    with playwright.sync_playwright() as p:
        browser = p.chromium.launch(channel=os.environ.get("ORBITAL_SMOKE_BROWSER") or None)
        page = browser.new_page(viewport={"width": 1280, "height": 800})
        errors: list[str] = []
        page.on("pageerror", lambda exc: errors.append(str(exc)))
        page.goto(server, timeout=90_000)  # con la máquina cargada, la primera carga pasaba de 30 s
        yield page
        assert not errors, f"Errores de JavaScript: {errors}"
        browser.close()



def fetch_retry(route, tries: int = 3):
    """route.fetch() con reintento: el servidor de demostración a veces corta una conexión (ECONNRESET en Windows) y
    una sola falla tumbaba la prueba entera (CI, 3 dic). Toda prueba que intercepta y reescribe una respuesta usa esto."""
    for left in range(tries - 1, -1, -1):
        try:
            return route.fetch()
        except Exception:  # noqa: BLE001  (playwright lanza Error genérico)
            if not left:
                raise
            time.sleep(0.2)

def ready(page) -> None:
    """Pasó la animación de arranque y, si salió "Tu consola" (primera vez), se cerró."""
    page.wait_for_selector("#boot", state="detached", timeout=60_000)  # con la máquina cargada, el arranque tarda
    page.wait_for_timeout(1500)  # "Tu consola" aparece un momento después de aterrizar
    if page.locator(".sheet__title", has_text="Tu consola").is_visible():
        page.keyboard.press("Escape")
        page.wait_for_timeout(400)


def status(server) -> dict:
    with urllib.request.urlopen(f"{server}/api/status", timeout=5) as res:
        return json.load(res)


def test_boots_and_shows_the_library(page):
    ready(page)
    # Inicio (como el Apple TV): lo que te toca a lo grande, «A continuación» y tus consolas (con foto; sin arte, el respaldo).
    page.locator(".feature-hero").wait_for(timeout=5000)
    assert page.locator(".tile--console").count() >= 4
    # Lo de arriba y los cuatro que siguen; la puerta de «Decide por mí» (NQ-1) va aparte.
    assert page.locator(".home__track--upnext .card:not(.decide-door)").count() == 5
    page.keyboard.press("e")  # RB: a Juegos, con sus filas de portadas
    page.locator('.games button.card[aria-label="Hollow Knight"]').first.wait_for(timeout=5000)
    assert page.locator("button.card").count() >= 6


def test_focused_piece_is_marked_with_aria_current(page):
    """El sistema de diseño promete `aria-current` en lo enfocado, en cualquier pieza (core/focus-mark.js)."""
    ready(page)
    page.keyboard.press("e")  # Juegos: portada enfocada, filtro y consola del riel
    page.locator('.games button.card[aria-label="Hollow Knight"]').first.wait_for(timeout=5000)
    page.wait_for_timeout(400)
    assert page.locator(".card.is-focused[aria-current=true]:visible").count() == 1  # las vistas ocultas conservan su último foco
    page.keyboard.press("m")  # el menú: una opción enfocada (.sheet__item.is-focused) sin que la hoja lo ponga a mano
    page.locator(".sheet__item.is-focused").first.wait_for(timeout=3000)
    first = page.locator(".sheet__item[aria-current=true]:visible")
    assert first.count() == 1
    before = first.inner_text()
    page.keyboard.press("ArrowDown")
    page.wait_for_timeout(300)
    after = page.locator(".sheet__item[aria-current=true]:visible")
    assert after.count() == 1 and after.inner_text() != before  # el foco se movió: la marca se fue con él
    page.keyboard.press("Escape")
    page.wait_for_timeout(500)


def test_screensaver_fills_the_screen_edges(page):
    """Protector de pantalla: el margen de la TV se llena con una columna de más en cada orilla (solo asoma un pedazo)."""
    ready(page)
    page.keyboard.press("q")  # Para ti
    page.locator(".foryou-mosaic__tile").first.wait_for(timeout=8000)
    page.evaluate("document.body.dataset.screensaver = 'true'")  # lo que hace main.js · saver al pasar el rato sin usarla
    page.wait_for_function("document.querySelectorAll('.foryou-mosaic__col:not([hidden])').length === 8", timeout=8000)
    width = page.evaluate("innerWidth")
    left, right = [page.evaluate(f"(() => {{ const r = document.querySelectorAll('.foryou-mosaic__col')[{i}].getBoundingClientRect(); return [r.left, r.right]; }})()") for i in (6, 7)]
    assert left[0] < 0 < left[1] < width / 4 and 3 * width / 4 < right[0] < width < right[1]  # asoman por los dos lados
    assert all(page.locator(".foryou-mosaic__col").nth(i).locator(".foryou-mosaic__tile").count() > 0 for i in (6, 7))
    # Sin protector también se quedan: desde ff4561a1 las orillas llenan el margen de la TV siempre (antes solo con el
    # protector; esta prueba esperaba que se retiraran y fallaba desde entonces).
    page.evaluate("delete document.body.dataset.screensaver")
    page.wait_for_timeout(600)
    assert page.evaluate("document.querySelectorAll('.foryou-mosaic__col:not([hidden])').length") == 8


PIXEL = base64.b64decode("iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8DwHwAFBQIAX8jx0gAAAABJRU5ErkJggg==")


def _open_with_art(page, server, art) -> None:
    """Abre lo enfocado con el arte de Steam servido (`art`: "ok") o caído ("fail"), sin depender de internet."""
    page.route("**/steam/apps/**", lambda route: route.fulfill(body=PIXEL, content_type="image/png") if art == "ok" else route.abort())
    page.reload()  # que nada venga de la memoria del navegador
    ready(page)
    page.keyboard.press("e")  # Juegos: una portada con su fondo
    page.locator('.games button.card[aria-label="Hollow Knight"]').first.wait_for(timeout=8000)
    page.wait_for_timeout(400)
    page.keyboard.press("Enter")
    page.locator(".launch").wait_for(timeout=5000)


def _stop(server) -> None:
    """Cierra lo que abrió la prueba (cuando ya se registró): la siguiente abre de cero, no «Volver al juego»."""
    deadline = time.monotonic() + 10
    while not status(server)["running"] and time.monotonic() < deadline:
        time.sleep(.2)
    urllib.request.urlopen(urllib.request.Request(f"{server}/api/stop", method="POST"), timeout=5)
    while status(server)["running"] and time.monotonic() < deadline:
        time.sleep(.2)


def test_loading_screen_paints_each_image_once_it_is_decoded(page, server):
    """La pantalla de carga: el fondo ambiental (el arte difuminado en un lienzo diminuto) y la portada entran ya
    decodificados (antes se pintaban a medias o nunca)."""
    _open_with_art(page, server, "ok")
    page.locator(".launch.launch--ambient").wait_for(timeout=5000)
    page.locator(".launch__cover--ready .launch__poster img").wait_for(timeout=5000)
    assert page.evaluate("document.querySelector('.launch__poster img').naturalWidth") > 0
    assert page.evaluate("getComputedStyle(document.querySelector('.launch__art')).filter") == "none"  # sin filtros caros
    _stop(server)


def test_loading_screen_without_art_still_looks_intentional(page, server):
    """Sin internet (o con el arte caído): las estrellas de la marca y la inicial del título en la tarjeta, nunca un hueco."""
    _open_with_art(page, server, "fail")
    page.locator(".launch.launch--plain").wait_for(timeout=8000)
    page.locator(".launch__cover--missing").wait_for(timeout=8000)
    assert not page.locator(".launch.launch--art").count()
    _stop(server)


def test_opening_a_game_and_coming_back(page, server):
    ready(page)
    page.keyboard.press("Enter")  # abre lo enfocado (el lanzador de prueba no abre nada de verdad)
    deadline = time.monotonic() + 10
    while not status(server)["running"] and time.monotonic() < deadline:
        time.sleep(.2)
    assert status(server)["running"]
    urllib.request.urlopen(urllib.request.Request(f"{server}/api/stop", method="POST"), timeout=5)
    # Llegó el aviso por SSE (con portada: el título arriba y «Jugaste…» o «De vuelta en Orbital» abajo).
    page.locator(".toast", has_text=re.compile("Jugaste|De vuelta en Orbital")).wait_for(timeout=10_000)


def test_diagnostics_screen(page):
    ready(page)
    page.locator(".status-bar__brand").click()  # el logo abre el menú
    page.locator(".sheet__item", has_text="Ajustes").click()  # Ajustes a pantalla completa
    page.locator(".settings .rail__item", has_text="Sistema").click()  # lo técnico vive en Ajustes › Sistema
    page.locator(".settings__page-title", has_text="Sistema").wait_for()
    page.locator(".settings .sheet__item", has_text="Diagnóstico").click()
    page.get_by_text("Memoria libre").wait_for(timeout=15_000)


def test_live_tv_categories_and_tuning_a_channel(page, server):
    """TV en vivo: categorías a la izquierda (LT/RT o ↑↓ las cambian), canales en cuadrícula, A sintoniza y B vuelve
    (canales de mentiras, sin mpv; la miniatura en vivo de un canal de mentiras se queda en su logo)."""
    ready(page)
    for _ in range(3):  # Inicio → Juegos → Películas y series → TV en vivo
        page.keyboard.press("e")
        page.wait_for_timeout(350)
    page.locator(".tv__tile").first.wait_for(timeout=5000)
    assert page.locator(".status-bar__tab--active").inner_text() == "TV en vivo"
    assert page.locator(".tv__cat").count() > 1  # las categorías, siempre a la vista
    assert page.locator(".tv__cat--on").inner_text().startswith("Todos")
    assert page.locator(".tv__tile").count() == 47 and page.locator(".tv__tile.is-focused").count() == 1  # 42 de la lista y los 5 de «Tus canales» (las de arranque)
    # Los canales de Orbital (una serie al aire todo el día) van primero, sin número ni «24/7» encima (TV-2).
    first = page.locator(".tv__tile").first
    # Con logo, la casilla no repite el nombre debajo (30 nov 2026): lo lleva su aria-label.
    assert "Los Simpson 24/7" in first.get_attribute("aria-label") and first.locator(".tv__number").count() == 0
    # Un canal que ya falló una vez sale atenuado y con su aviso; los que nadie ha revisado, normales.
    assert page.locator(".tv__tile.tile--dimmed").count() >= 1
    assert page.locator(".tv__flag", has_text="Sin señal reciente").count() >= 1
    # Los logos los sirve Orbital (parejos) y cargan; el que no trae logo muestra las letras de su nombre.
    page.wait_for_function("document.querySelectorAll('.tv__logo').length > 5 && [...document.querySelectorAll('.tv__logo')].some((i) => i.complete && i.naturalWidth > 0)")
    assert page.locator(".tv__initials").count() >= 1
    # La página no se ensancha.
    assert page.evaluate("document.documentElement.scrollWidth <= document.documentElement.clientWidth")
    page.keyboard.press("PageDown")  # la categoría siguiente (AvPág / RT); Q y E (LB RB) son las secciones
    page.wait_for_timeout(400)
    assert page.locator(".tv__cat--on").inner_text().startswith("Tus canales")  # tus series al aire (las de arranque)
    assert page.locator(".tv__tile").count() == 5
    page.keyboard.press("PageDown")
    page.wait_for_timeout(400)
    assert page.locator(".tv__cat--on").inner_text().startswith("Orbital 24/7")
    assert page.locator(".tv__tile").count() == 2
    page.keyboard.press("PageDown")
    page.wait_for_timeout(400)
    assert page.locator(".tv__cat--on").inner_text().startswith("General")
    assert 1 < page.locator(".tv__tile").count() < 40
    page.keyboard.press("Enter")  # sintoniza el canal enfocado (el lanzador de prueba no abre nada de verdad)
    deadline = time.monotonic() + 10
    while not status(server)["running"] and time.monotonic() < deadline:
        time.sleep(.2)
    assert status(server)["running"]["id"] == "media:player"
    # Al aire: su casilla lo dice y A vuelve a él.
    page.locator(".tv__flag", has_text="Al aire").wait_for(timeout=5000)
    assert status(server)["running"]["live"]
    assert "Volver al canal" in page.locator(".hints").inner_text()
    page.wait_for_timeout(2000)  # que se vaya la pantalla de carga del primer canal
    page.keyboard.press("ArrowRight")  # con uno al aire, otro canal se sintoniza sin pantalla de carga
    page.keyboard.press("Enter")
    page.wait_for_timeout(500)
    assert not page.locator(".launch").is_visible()
    assert page.locator(".tv__flag", has_text="Al aire").count() == 1
    urllib.request.urlopen(urllib.request.Request(f"{server}/api/stop", method="POST"), timeout=5)
    page.locator(".toast", has_text="De vuelta de la TV en vivo").wait_for(timeout=10_000)  # no «dónde ibas»: la tele no lo guarda
    page.keyboard.press("Escape")  # B: primero a las categorías; otra vez, a Inicio
    page.wait_for_timeout(300)
    page.keyboard.press("Escape")
    page.wait_for_timeout(500)
    assert page.locator(".status-bar__tab--active").inner_text() == "Inicio"


def test_search_with_results(page):
    """Escribir en Buscar con resultados a la vista: la leyenda ofrece saltar a ellos (antes, un
    ReferenceError en cada tecla dejaba la leyenda congelada)."""
    ready(page)
    page.keyboard.press("s")
    page.keyboard.type("hol")
    page.locator(".search button.card").first.wait_for(timeout=5000)
    page.locator(".hints", has_text="Buscar").wait_for(timeout=5000)


CLIPPED = (ROOT / "tests" / "smoke" / "clipped_text.js").read_text(encoding="utf-8")
OVERLAPS = (ROOT / "tests" / "smoke" / "overlaps.js").read_text(encoding="utf-8")


def _set_text_size(server, size: str) -> None:
    body = json.dumps({"text_size": size}).encode()
    urllib.request.urlopen(urllib.request.Request(f"{server}/api/settings", data=body, method="POST",
                                                  headers={"Content-Type": "application/json"}), timeout=5)


@pytest.mark.parametrize(("width", "height", "size"), [(1920, 1080, "normal"), (1280, 800, "xlarge")])
def test_no_text_is_cut_in_half(server, width, height, size):
    """Ningún texto queda partido a la mitad, arriba o abajo, ni un botón tapado a medias por otra pieza (Fernando, 31 oct
    2026: «es el tipo de cosas que tú tienes que detectar»): las secciones, la ficha de un juego, «¿Qué vemos hoy?» y Ajustes,
    en la tele y en la Legion Go con la letra más grande. clipped_text.js ignora lo que queda entero fuera (filas que se
    deslizan, line-clamp), lo tapado y lo que se desvanece; overlaps.js, lo que una capa tapa entero."""
    _set_text_size(server, size)
    try:
        with playwright.sync_playwright() as p:
            browser = p.chromium.launch(channel=os.environ.get("ORBITAL_SMOKE_BROWSER") or None)
            page = browser.new_page(viewport={"width": width, "height": height})
            page.goto(server)
            ready(page)
            cuts: dict[str, list] = {}

            def look(name: str) -> None:
                page.wait_for_timeout(900)
                found = page.evaluate(CLIPPED) + page.evaluate(OVERLAPS)
                if found:
                    cuts[name] = found

            look("Inicio")
            for name in ("Juegos", "Películas y series", "TV en vivo"):
                page.keyboard.press("e")
                look(name)
            page.keyboard.press("q")  # de TV en vivo a Juegos
            page.keyboard.press("q")
            page.locator('.games button.card[aria-label="Hollow Knight"]').first.wait_for(timeout=8000)
            page.keyboard.press("y")
            page.locator(".sheet__item", has_text="Ver ficha").first.click()
            look("La ficha de un juego")
            page.keyboard.press("Escape")
            page.wait_for_timeout(500)
            # D5-A: Búsqueda avanzada y Colecciones son íconos de Películas y series (ya no están en ☰).
            page.keyboard.press("e")  # de Juegos a Películas y series
            page.wait_for_timeout(800)
            for screen, ready_sel in (("Búsqueda avanzada", ".filter__row"), ("Colecciones", ".showcase [data-focus-id^='col:'], .showcase .empty-state")):
                page.locator(f'.hero__kinds .pill[aria-label="{screen}"]').click()  # PS-2: con su nombre, ya no solo ícono
                page.locator(ready_sel).first.wait_for(timeout=10000)
                look(screen)
                page.keyboard.press("Escape")
                page.wait_for_timeout(500)
            # Las pantallas menos comunes también (Fernando, 2 nov: «pantallas secundarias, no tan comunes»): Decide por mí
            # (X en Explorar) y, adentro, «Desliza y guarda» (el mazo de «¿Qué vemos hoy?»), Buscar con resultados y las hojas del menú.
            for _ in range(3):  # de Películas y series a Explorar
                page.keyboard.press("q")
                page.wait_for_timeout(400)
            page.keyboard.press("x")
            page.wait_for_timeout(1500)
            look("Decide por mí")
            page.keyboard.press("e")  # AD-11: RB abre «Desliza y guarda» (ya no se sube a las pestañas)
            page.locator(".match__card").first.wait_for(timeout=8000)
            look("¿Qué vemos hoy?")
            page.keyboard.press("Escape")  # del mazo a Decide por mí
            page.wait_for_timeout(500)
            page.keyboard.press("Escape")  # y de Decide a Explorar (desde TD-A, ☰ también es el menú en Decide)
            page.wait_for_timeout(500)
            for sheet in ("Panel rápido", "Jugadores"):
                page.keyboard.press("m")
                page.locator(".sheet__item", has_text=sheet).first.click()
                look(sheet)
                page.keyboard.press("Escape")
                page.keyboard.press("Escape")
                page.wait_for_timeout(500)
            page.keyboard.press("s")
            page.wait_for_timeout(600)
            page.keyboard.type("hades")
            page.wait_for_timeout(1500)
            look("Buscar con resultados")
            page.keyboard.press("Escape")
            page.keyboard.press("Escape")
            page.wait_for_timeout(500)
            page.keyboard.press("m")
            page.locator(".sheet__item", has_text="Ajustes").first.click()
            for i in range(7):
                look(f"Ajustes {i + 1}")
                page.keyboard.press("ArrowDown")
            browser.close()
    finally:
        _set_text_size(server, "normal")
    assert not cuts, f"Texto partido: {json.dumps(cuts, ensure_ascii=False, indent=1)}"


PERF = """
// Trabajo de la página medido contra la propia máquina (11 nov 2026). Medir milisegundos sueltos dependía de la máquina: en el
// runner de Windows (compartido, sin tarjeta de video) el ritmo de cuadros y el pintado fallaban la prueba sin que la interfaz
// cambiara. Ahora todo se cuenta en «unidades»: lo que tarda esta misma página, en esta misma corrida, en una cuenta fija de
// JavaScript (`calib`, la mediana de 9). Una máquina el doble de lenta tarda el doble en las dos cosas y la razón no cambia.
// - lat: de la tecla a que el foco cambió (lo que corren los manejadores) más el estilo y el acomodo que ese cambio cuesta
//   (un acomodo forzado y medido); sin esperar al siguiente cuadro, que es tiempo de la pantalla, no de Orbital.
// - loaf: el JavaScript de cada cuadro largo (Long Animation Frames de Chromium); no el pintado, que es de la tarjeta de video.
const spin = () => { let x = 0; for (let i = 0; i < 2e6; i++) x += Math.sqrt(i); return x; };
const runs = [];
for (let i = 0; i < 9; i++) { const t = performance.now(); spin(); runs.push(performance.now() - t); }
window.__perf = { lat: [], loaf: [], on: true, loafOk: false, calib: runs.sort((a, b) => a - b)[4] };
let t0 = null;
addEventListener("keydown", () => { t0 = performance.now(); }, true);
new MutationObserver(() => {
  if (t0 === null) return;
  const handled = performance.now() - t0;
  t0 = null;
  const s = performance.now();
  void document.body.offsetHeight;
  window.__perf.lat.push(handled + performance.now() - s);
}).observe(document.body, { subtree: true, attributes: true, attributeFilter: ["class"] });
if ((PerformanceObserver.supportedEntryTypes || []).includes("long-animation-frame")) {
  window.__perf.loafOk = true;
  new PerformanceObserver((list) => {
    if (window.__perf.on) for (const e of list.getEntries()) window.__perf.loaf.push((e.scripts || []).reduce((t, x) => t + x.duration, 0));
  }).observe({ type: "long-animation-frame" });
}
"""

# Títulos como los de la tele de Fernando (QA 7 dic 2026, recorrido con datos reales): la demo los trae cortos y no se veía que
# el destacado, las tarjetas, Colecciones y el mosaico los cortaban con «…» a media palabra.
LONG_TITLES = ("Guerra y paz, Parte I: Andrei Bolkonsky", "WWE Survivor Series: 2026 - Survivor Series: WarGames",
               "The 25 Best Sci-Fi Movies of the 21st Century (So Far)", "STAR WARS Empire at War - Gold Pack",
               "Monstruo: La historia de Ed Gein")


def _lengthen(data, counter=None):
    """Cambia los títulos (los que acompañan a un id) por los largos, en todo lo que contesta el servidor."""
    counter = counter if counter is not None else [0]
    if isinstance(data, dict):
        for key, value in data.items():
            if key in ("title", "name") and isinstance(value, str) and any(k in data for k in ("meta_id", "imdb", "id", "key")):
                data[key] = LONG_TITLES[counter[0] % len(LONG_TITLES)]
                counter[0] += 1
            else:
                _lengthen(value, counter)
    elif isinstance(data, list):
        for value in data:
            _lengthen(value, counter)
    return data


@pytest.mark.parametrize(("width", "height", "size"), [(1920, 1080, "normal"), (1280, 720, "normal"), (1920, 1080, "xlarge"),
                                                       (1280, 720, "xlarge")])
def test_long_titles_are_never_cut(server, width, height, size):
    """Con títulos largos de verdad, nada sale con la «…» del navegador ni partido: el destacado de Películas y series pasa a
    dos renglones, las tarjetas, Colecciones y el mosaico de Explorar se achican y cortan en palabra entera (regla 16)."""
    _set_text_size(server, size)

    def longer(route):
        res = fetch_retry(route)
        try:
            route.fulfill(response=res, json=_lengthen(res.json()))
        except ValueError:
            route.fulfill(response=res)
    try:
        with playwright.sync_playwright() as p:
            browser = p.chromium.launch(channel=os.environ.get("ORBITAL_SMOKE_BROWSER") or None)
            page = browser.new_page(viewport={"width": width, "height": height})
            for path in ("**/api/foryou", "**/api/foryou/lists", "**/api/foryou/list/**", "**/api/foryou/collections**"):
                page.route(path, longer)
            cuts: dict[str, list] = {}

            def look(name: str) -> None:
                page.wait_for_timeout(900)
                found = [c for c in page.evaluate(CLIPPED) if c.get("text") in LONG_TITLES or any(t[:12] in c.get("text", "") for t in LONG_TITLES)]
                if found:
                    cuts[name] = found
            page.goto(f"{server}/?seccion=media")
            ready(page)
            page.wait_for_timeout(2500)
            for row in range(6):
                look(f"Películas y series · fila {row + 1}")
                page.keyboard.press("ArrowDown")
            page.goto(server)
            ready(page)
            page.keyboard.press("q")
            page.wait_for_timeout(2200)
            look("Explorar")
            page.goto(f"{server}/?seccion=media")
            ready(page)
            page.wait_for_timeout(1500)
            page.locator('.hero__kinds .pill[aria-label="Colecciones"]').click()
            page.locator(".showcase [data-focus-id^='col:'], .showcase .empty-state").first.wait_for(timeout=10000)
            look("Colecciones")
            browser.close()
    finally:
        _set_text_size(server, "normal")
    assert not cuts, f"Títulos largos cortados ({width}×{height}, letra {size}): {json.dumps(cuts, ensure_ascii=False)[:2500]}"


# Topes en unidades de `calib` (PERF). En la Mac de desarrollo una unidad son ~2 ms: mover el foco cuesta ~2 unidades y el
# tope de 50 unidades equivale a los 100 ms de siempre; un cuadro con 25 unidades de JavaScript (~50 ms) es uno trabado.
MOVE_UNITS = 50
HEAVY_FRAME_UNITS = 25


@pytest.mark.reloj  # mide tiempos (aunque relativos a la propia máquina): `-m "not reloj"` la deja fuera en una máquina ocupada
def test_moving_feels_instant(page):
    """Velocidad como premium (2 nov 2026): de apretar a ver el foco moverse, Orbital trabaja poco (el equivalente a 100 ms en
    la Mac de desarrollo), y recorriendo una fila casi ningún cuadro se traba de JavaScript. Lo nuevo de movimiento (el
    destello, el empujón, el fondo vivo) pasa por aquí: si cuesta trabajo por cuadro, no entra. Desde el 11 nov 2026 mide el
    trabajo de la página contra una cuenta fija hecha en la misma corrida (PERF · `calib`), no milisegundos: así no depende de
    la velocidad del runner de Windows, que la hacía fallar a ratos. Lleva la marca `reloj` (docs/pruebas-y-configuracion.md)."""
    ready(page)
    page.keyboard.press("e")  # Juegos: filas de portadas, el fondo a pantalla y su color
    page.locator('.games button.card[aria-label="Hollow Knight"]').first.wait_for(timeout=30000)
    page.wait_for_function("() => document.getAnimations().filter((a) => a.playState === 'running' && a.effect?.getTiming().iterations !== Infinity).length === 0",
                           timeout=30000)  # que termine de entrar (sin contar lo que late siempre)
    page.evaluate(PERF)
    for _ in range(12):
        page.keyboard.press("ArrowRight")
        page.wait_for_timeout(160)
    for _ in range(12):
        page.keyboard.press("ArrowLeft")
        page.wait_for_timeout(160)
    perf = page.evaluate("(() => { window.__perf.on = false; return window.__perf; })()")
    unit = max(perf["calib"], .01)
    lat = sorted(x / unit for x in perf["lat"])
    assert len(lat) >= 12, f"solo {len(lat)} movimientos medidos"  # al final de la fila, rebota: no hay cambio que medir
    median = lat[len(lat) // 2]
    info = f"unidad {perf['calib']:.1f} ms; movimientos en unidades: {[round(x, 1) for x in lat]}"
    print(info, "· cuadros largos (JS, unidades):", [round(js / unit, 1) for js in perf["loaf"]])
    assert median < MOVE_UNITS, f"de apretar a verlo: mediana {median:.1f} unidades ({info})"
    if perf["loafOk"]:  # Chromium 123 o más nuevo
        heavy = [round(js / unit, 1) for js in perf["loaf"] if js / unit >= HEAVY_FRAME_UNITS]
        assert len(heavy) <= 2, f"cuadros trabados de JavaScript (unidades): {heavy} ({info})"


def test_every_side_sheet_speaks_with_one_title_size(page):
    """Las hojas del lado dicen su título con un solo tamaño; el grande es solo para una pregunta («¿Cerrar…?»). Antes, la que
    traía un texto abajo («Jugadores», «Diagnóstico») salía enorme y las demás chicas: tres tamaños para lo mismo."""
    ready(page)
    sizes = {}
    for sheet in ("Panel rápido", "Jugadores", "Lo que puedes decir", "Apagar"):
        page.keyboard.press("m")
        page.locator(".sheet__item", has_text=sheet).first.click()
        page.wait_for_timeout(500)
        title = page.locator(".sheet__title").first
        sizes[sheet] = (title.evaluate("e => getComputedStyle(e).fontSize"), title.evaluate("e => e.classList.contains('sheet__title--question')"))
        page.keyboard.press("Escape")
        page.keyboard.press("Escape")
        page.wait_for_timeout(500)
    assert not any(question for _, question in sizes.values()), sizes
    assert len({size for size, _ in sizes.values()}) == 1, sizes


def test_special_situations_look_like_the_rest(page, server):
    """Las pantallas que solo salen en situaciones especiales (Fernando, 2 nov): sin internet, buscar algo que no existe y
    con un juego abierto. Nada partido ni encimado, y un aviso largo se parte en título y detalle (no con «…»)."""
    def offline(route):
        res = fetch_retry(route)
        route.fulfill(response=res, body=json.dumps({**res.json(), "online": False}), content_type="application/json")
    page.route("**/api/system", offline)
    page.reload()  # el estado de la red se pide al arrancar
    ready(page)
    cuts = {}

    def look(name):
        page.wait_for_timeout(900)
        found = page.evaluate(CLIPPED) + page.evaluate(OVERLAPS)
        if found:
            cuts[name] = found

    page.keyboard.press("e")
    page.keyboard.press("e")
    page.locator(".toast__detail").first.wait_for(timeout=8000)
    look("Sin internet")
    assert not page.locator(".toast__title").first.inner_text().endswith("…")
    page.keyboard.press("s")
    page.wait_for_timeout(500)
    page.keyboard.type("zqxjvw")
    page.locator(".search__empty").wait_for(timeout=8000)
    look("Buscar sin resultados")
    page.keyboard.press("Escape")
    page.keyboard.press("Escape")
    page.wait_for_timeout(500)
    page.goto(f"{server}/?seccion=games")  # directo a Juegos (sin internet sigue)
    ready(page)
    page.locator('.games button.card[aria-label="Hollow Knight"]:visible').first.wait_for(timeout=8000)
    page.keyboard.press("Enter")
    page.locator(".launch").wait_for(timeout=5000)
    look("Abriendo un juego")
    _stop(server)
    assert not cuts, f"Texto partido: {json.dumps(cuts, ensure_ascii=False, indent=1)}"


SAGA_AS_IT_WAS = """<!doctype html><meta charset="utf-8"><style>
  body { margin: 0; font: 16px/1.35 sans-serif; }
  .frame { position: absolute; left: 20px; top: 20px; width: 400px; height: 210px; overflow: hidden; }
  .card { position: relative; width: 100px; height: 150px; background: #345; }
  .caption { position: absolute; left: 0; right: 0; top: calc(100% + 8px); display: flex; flex-direction: column; }
  .caption strong { display: -webkit-box; -webkit-line-clamp: 2; -webkit-box-orient: vertical; overflow: hidden; }
  .one { position: absolute; left: 20px; top: 260px; width: 80px; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
  .side { position: absolute; left: 20px; top: 300px; width: 90px; overflow: hidden; white-space: nowrap; }
</style>
<div class="frame"><div class="card"><span class="caption"><strong>Beetlejuice, el súper fantasma</strong><span>1988</span></span></div></div>
<div class="one">El jorobado de Notre Dame</div>
<div class="side"><span>Pocahontas: una leyenda india</span></div>"""


def test_clipped_text_sees_ellipses_and_side_cuts():
    """4 dic 2026: clipped_text.js dijo «sin cortes» con «Beetlejui… el…» (line-clamp), «El jorobado…» (text-overflow) y el
    año de la saga partido por el marco. Ahora los ve los tres, y uno que se sale de lado de un overflow hidden."""
    with playwright.sync_playwright() as p:
        browser = p.chromium.launch(channel=os.environ.get("ORBITAL_SMOKE_BROWSER") or None)
        page = browser.new_page(viewport={"width": 600, "height": 400})
        page.set_content(SAGA_AS_IT_WAS)
        found = page.evaluate(CLIPPED)
        browser.close()
    kinds = {(f["kind"], f["text"][:11]) for f in found}
    assert ("elipsis", "Beetlejuice") in kinds, found
    assert ("elipsis", "El jorobado") in kinds, found
    assert ("mitad", "1988") in kinds, found
    assert ("lado", "Pocahontas:") in kinds, found


def test_saga_and_moment_names_fit_without_cuts(server):
    """La saga y el momento del Inicio (4 dic 2026): los nombres caben (fitLines: dos renglones, se achican y si no, se cortan
    en palabra entera), el año queda dentro del marco y el marco no pasa del ancho que piden sus partes."""
    with playwright.sync_playwright() as p:
        browser = p.chromium.launch(channel=os.environ.get("ORBITAL_SMOKE_BROWSER") or None)
        for width, height in ((1280, 800), (1920, 1080)):
            page = browser.new_page(viewport={"width": width, "height": height})
            page.goto(server)
            page.locator('.home [data-focus-id="saga:0"]').wait_for(timeout=10000)
            for row in ("saga", "moment"):
                for _ in range(6):  # con ↓, fila por fila, hasta la suya
                    if page.locator(f'.home .is-focused[data-focus-id^="{row}:"]').count():
                        break
                    page.keyboard.press("ArrowDown")
                    page.wait_for_timeout(700)
                page.wait_for_timeout(1200)
                cuts = [c for c in page.evaluate(CLIPPED) if "card__caption" in c["where"] or "art-frame" in c["where"]]
                assert not cuts, (width, row, cuts)
                if row == "saga":  # 6 dic 2026: sin caja; la línea une los pasos y el nombre queda a la vista, sobre el pie
                    assert not page.locator(".home__saga .art-frame").count()
                    steps = page.locator(".home__saga .saga__step").evaluate_all(
                        "els => els.map(e => { const r = e.getBoundingClientRect(); return [r.x + r.width / 2, r.y + r.height / 2] })")
                    lines = page.locator(".home__saga .saga__line").evaluate_all(
                        "els => els.map(e => { const r = e.getBoundingClientRect(); return [r.x, r.right, r.y + r.height / 2] })")
                    assert len(lines) == len(steps) - 1, (width, steps, lines)
                    for (x0, x1, y), (a, b) in zip(lines, zip(steps, steps[1:], strict=False), strict=True):
                        assert abs(x0 - a[0]) < 6 and abs(x1 - b[0]) < 24 and abs(y - a[1]) < 4, (width, a, b, (x0, x1, y))
                    caps = page.locator(".home__saga .card__caption").evaluate_all("els => els.map(e => e.getBoundingClientRect().bottom)")
                    rows = page.locator(".home__rows").bounding_box()
                    assert rows and max(caps) <= rows["y"] + rows["height"], (width, caps, rows)
                else:
                    assert page.locator(f".home__{row} .art-frame").count()
            page.close()
        browser.close()


SAGA_PARTS = [("tt0241527", "Harry Potter y la piedra filosofal", 2001), ("tt0295297", "Harry Potter y la cámara secreta", 2002),
              ("tt0304141", "Harry Potter y el prisionero de Azkaban", 2004), ("tt0330373", "Harry Potter y el cáliz de fuego", 2005),
              ("tt0373889", "Harry Potter y la Orden del Fénix", 2007)]


def _saga(n: int) -> dict:
    seen = max(1, n // 2)
    parts = [{"imdb": i, "tmdb_id": k, "title": t, "year": y, "runtime": 150, "seen": k < seen,
              "poster": f"https://images.metahub.space/poster/medium/{i}/img",
              "backdrop": f"https://images.metahub.space/background/medium/{i}/img"} for k, (i, t, y) in enumerate(SAGA_PARTS[:n])]
    return {"saga": {"id": 1, "name": "Harry Potter - Colección", "total": n, "seen": seen, "next": parts[seen], "parts": parts}}


def _serve(body: str):
    """Responde siempre con `body` (un solo argumento: con dos, Playwright le pasa también la petición)."""
    return lambda route: route.fulfill(status=200, content_type="application/json", body=body)


SAGA_STEPS = """() => [...document.querySelectorAll('.home__saga .card--saga')].map((card) => {
  const p = card.querySelector('.card__image').getBoundingClientRect(), s = card.querySelector('.saga__step').getBoundingClientRect();
  const line = card.querySelector('.saga__line'), l = line?.getBoundingClientRect();
  return { seen: card.classList.contains('card--saga-seen'), poster: p.x + p.width / 2, step: [s.x + s.width / 2, s.y + s.height / 2],
    line: l && [l.x, l.right, l.y + l.height / 2], color: line && getComputedStyle(line).backgroundColor,
    ok: getComputedStyle(document.querySelector('.home__saga .saga__step--seen')).backgroundColor };
})"""


def test_saga_steps_sit_under_their_posters(server):
    """La línea de la saga (7 dic 2026, como `SagaStep` del iPhone, fd83c9ae): cada punto (✓ ▶ ○) cae centrado bajo su póster
    (±1 px) y la línea va de centro a centro, a la altura de los puntos, turquesa desde cada vista. Con 2, 3 y 5 partes, en
    1920 y 1280, con letra normal y muy grande, y con la primera o la última enfocadas (crecen): antes el tramo de la enfocada
    crecía con ella y se pasaba 20 px del centro de la siguiente (13 en 1280)."""
    with playwright.sync_playwright() as p:
        browser = p.chromium.launch(channel=os.environ.get("ORBITAL_SMOKE_BROWSER") or None)
        for width, height in ((1920, 1080), (1280, 720)):
            for size in ("normal", "xlarge"):
                for n in (2, 3, 5):
                    page = browser.new_page(viewport={"width": width, "height": height})
                    page.route("**/api/foryou/saga*", _serve(json.dumps(_saga(n))))
                    page.goto(server, timeout=90_000)
                    page.evaluate(f"document.documentElement.dataset.textSize = '{size}'")
                    page.locator('.home [data-focus-id="saga:0"]').wait_for(timeout=15000)
                    for _ in range(8):  # con ↓, hasta la saga
                        if page.locator('.home .is-focused[data-focus-id^="saga:"]').count():
                            break
                        page.keyboard.press("ArrowDown")
                        page.wait_for_timeout(600)
                    for focus in ("first", "last"):
                        if focus == "last":
                            for _ in range(n - 1):
                                page.keyboard.press("ArrowRight")
                                page.wait_for_timeout(200)
                        page.wait_for_timeout(1000)  # que el foco termine de crecer
                        parts = page.evaluate(SAGA_STEPS)
                        where = (width, size, n, focus)
                        assert len(parts) == n, (where, parts)
                        for part in parts:
                            assert abs(part["step"][0] - part["poster"]) <= 1, (where, part)
                        for a, b in zip(parts, parts[1:], strict=False):
                            x0, x1, y = a["line"]
                            assert abs(x0 - a["step"][0]) <= 1 and abs(x1 - b["step"][0]) <= 1, (where, a, b)
                            assert abs(y - a["step"][1]) <= 1 and abs(y - b["step"][1]) <= 1, (where, a, b)
                            assert (a["color"] == a["ok"]) == a["seen"], (where, a)
                        assert parts[-1]["line"] is None, (where, parts[-1])
                    page.close()
        browser.close()


BAND_LOGO = """() => {
  const hero = document.querySelector('.band__hero'), h = hero.getBoundingClientRect();
  const el = hero.querySelector('.band__logo, .band__title'); let r = el.getBoundingClientRect();
  if (el.tagName === 'IMG') { // lo que se pinta (object-fit: contain, pegado abajo al centro), no la caja
    const k = Math.min(r.width / el.naturalWidth, r.height / el.naturalHeight), w = el.naturalWidth * k, hh = el.naturalHeight * k;
    r = new DOMRect(r.x + (r.width - w) / 2, r.bottom - hh, w, hh);
  }
  const side = document.querySelector('.band__side').getBoundingClientRect();
  return { tag: el.tagName, loaded: el.tagName !== 'IMG' || el.naturalWidth > 0, off: (r.x + r.width / 2) - (h.x + h.width / 2),
    w: r.width / h.width, h: r.height / h.height, inside: r.left >= h.left && r.right <= h.right && r.top >= h.top && r.bottom <= h.bottom,
    hitsSide: r.right > side.left && r.left < side.right && r.bottom > side.top && r.top < side.bottom,
    cut: el.tagName === 'SPAN' && (el.scrollHeight > el.clientHeight + 1 || el.scrollWidth > el.clientWidth + 1 || el.textContent.endsWith('…')),
    others: [...hero.children].filter((n) => n !== el && !n.matches('.band__still')).map((n) => n.textContent) };
}"""


def test_tonight_band_logo_centered_at_the_bottom(server):
    """«Para esta noche» (7 dic 2026, como el iPhone en fd83c9ae): sobre el arte solo el logo, sin año ni duración, centrado
    abajo (±1 px) y hasta el 75 % del ancho y el 45 % del alto del arte; sin logo, el nombre en el mismo lugar y sin cortarse.
    Nunca se sale del arte ni pisa el lado de los pósters, con la banda quieta y con su pieza enfocada."""
    tonight = json.loads(urllib.request.urlopen(f"{server}/api/foryou/tonight", timeout=10).read())
    nameless = json.loads(json.dumps(tonight))
    nameless["items"][0].update(logo=None, title="Lo que el viento se llevó: edición especial del aniversario")
    with playwright.sync_playwright() as p:
        browser = p.chromium.launch(channel=os.environ.get("ORBITAL_SMOKE_BROWSER") or None)
        for width, height in ((1920, 1080), (1280, 720)):
            for size in ("normal", "xlarge"):
                for variant in ("logo", "name"):
                    page = browser.new_page(viewport={"width": width, "height": height})
                    if variant == "name":
                        page.route("**/api/foryou/tonight*", _serve(json.dumps(nameless)))
                    page.goto(server, timeout=90_000)
                    page.evaluate(f"document.documentElement.dataset.textSize = '{size}'")
                    ready(page)
                    page.keyboard.press("q")  # a Explorar: el mosaico y, abajo, la banda
                    page.locator(".band__hero").wait_for(timeout=15000)
                    for state in ("quieta", "enfocada"):
                        if state == "enfocada":
                            page.keyboard.press("PageDown")
                            page.locator(".band__poster.is-focused").wait_for(timeout=5000)
                        page.wait_for_function("() => { const i = document.querySelector('.band__logo'); return !i || i.complete }")
                        page.wait_for_timeout(600)
                        m = page.evaluate(BAND_LOGO)
                        where = (width, size, variant, state, m)
                        assert m["tag"] == ("IMG" if variant == "logo" else "SPAN") and m["loaded"], where
                        assert abs(m["off"]) <= 1 and m["inside"] and not m["hitsSide"] and not m["others"], where
                        if variant == "logo":
                            assert m["w"] <= .751 and m["h"] <= .451 and (m["w"] >= .749 or m["h"] >= .449), where  # 75 % × 45 % (3b228247, 8 dic 2026)
                        else:
                            assert not m["cut"], where
                    page.close()
        browser.close()

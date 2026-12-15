"""SI-A / PF-B (Fer, 14 dic 2026; en la TV, 15 dic): «Audio y subtítulos» es una sola tarjeta, como en el iPhone: arriba las
pestañas «Audio» y «Subtítulos» con lo puesto debajo, «Aa» abre «Cómo se ven» (Tamaño y Tiempo) en la misma tarjeta, y
debajo la lista de la pestaña sin caja. Con mando, teclado, mouse y dedo (regla de las cuatro superficies)."""

import pytest
from test_player import make_player

from orbital import player_ui

TRACKS = [{"type": "audio", "id": 1, "lang": "spa", "title": "Latino", "selected": True},
          {"type": "audio", "id": 2, "lang": "eng"},
          {"type": "sub", "id": 3, "lang": "spa", "forced": True, "selected": True},
          {"type": "sub", "id": 4, "lang": "eng"}]


@pytest.fixture(autouse=True)
def canvas_back():
    yield
    player_ui.set_canvas(1920, 1080)
    player_ui.set_text_size("normal")
    player_ui.set_input("gamepad")


def test_the_tabs_say_what_you_hear_next_to_what_you_read():
    """Bajo «Audio», lo que suena (con su bandera); bajo «Subtítulos», lo que lees: «Solo carteles» (antes «Forzados»), el
    idioma o «Apagados»."""
    panel = player_ui.tracks_panel(TRACKS, 1.0)
    audio, subs = panel.find("audio"), panel.find("sub")
    assert player_ui.tab_detail(audio) == ("Español latino", "mx")
    assert player_ui.tab_detail(subs)[0] == "Solo carteles"
    assert "Español · Solo carteles" in [o["label"] for o in subs.options] and "Forzados" not in player_ui.panel_ass(panel)
    off = player_ui.tracks_panel([t for t in TRACKS if t["type"] == "audio"], 1.0)
    assert player_ui.tab_detail(off.find("sub"))[0] == "Apagados" and off.find("sub").options[0]["label"] == "Apagados"
    drawn = player_ui.panel_ass(panel)
    for words in ("Audio", "Subtítulos", "Español latino", "Solo carteles", "Aa"):
        assert words in drawn
    assert "Tamaño de los subtítulos" not in drawn and "Ajustar tiempo" not in drawn  # ya no son columnas sueltas


def test_one_card_not_edge_to_edge_and_as_tall_as_its_longest_tab():
    """Una tarjeta del ancho de su lista (el video sigue a la derecha) y del alto de su pestaña más larga (no se encoge al
    pasar de Subtítulos a Audio); «Cómo se ven» siempre cabe."""
    short = player_ui.tracks_panel(TRACKS[:2], 1.0)
    long_subs = [{"type": "sub", "id": 10 + i, "lang": "eng"} for i in range(9)]
    tall = player_ui.tracks_panel(TRACKS[:2] + long_subs, 1.0)
    assert player_ui.tracks_rows(short) == player_ui.panels.LOOK_ROWS  # dos pistas de cada uno: lo que pide «Cómo se ven»
    assert player_ui.tracks_rows(tall) == player_ui.PANEL_ROWS
    audio = player_ui.tracks_panel(TRACKS[:2] + long_subs, 1.0, focus="audio")
    sub = player_ui.tracks_panel(TRACKS[:2] + long_subs, 1.0, focus="sub")
    assert player_ui.tracks_rows(audio) == player_ui.tracks_rows(sub)
    player_ui.set_input("touch")
    player_ui.panel_ass(short)
    closes = [t for t in player_ui.targets["panel"] if t[4] == "close"]
    beside = next(t for t in closes if t[0] > 0)
    assert beside[0] < 1400, "la tarjeta no va de orilla a orilla"
    above = next(t for t in closes if t[0] == 0 and t[1] == 0)
    assert above[3] > player_ui.PANEL_TOP, "más baja con menos renglones: tocar el video arriba de ella la cierra"


def test_gamepad_goes_audio_subtitles_aa_and_back():
    """◀ ▶: Audio → Subtítulos → «Aa» (Cómo se ven); ahí ↑↓ Tamaño o Tiempo y ◀▶ sus opciones, y del borde regresa a
    Subtítulos. Las pistas del pie lo dicen."""
    p, mpv = make_player()
    p.press("x")
    assert p.menu.column.key == "audio" and "Pestaña" in mpv.overlays[2]
    p.press("right")
    assert p.menu.column.key == "sub"
    p.press("right")
    assert p.menu.column.key == "look" and "Cómo se ven" in mpv.overlays[2] and "Tamaño o tiempo" in mpv.overlays[2]
    p.press("down")
    assert p.menu.column.options[p.menu.column.index]["label"] == "Tiempo"
    assert p.menu.column.chosen["label"] == "A tiempo"  # la casilla de en medio (venía de «Normal»)
    p.press("left")
    p.press("left")
    assert p.menu.column.key == "sub", "del borde de «Cómo se ven», de vuelta a Subtítulos"
    p.press("b")
    assert p.menu is None


def test_keyboard_shows_its_keys():
    """Con teclado: X (la tecla) abre la tarjeta, ← → cambian de pestaña y el pie dice las teclas."""
    p, mpv = make_player()
    p._on_mpv_message(["orbital-key", "x"])
    assert p.menu is not None and player_ui.KEYBOARD
    assert "← →" in mpv.overlays[2] and "Esc" in mpv.overlays[2] and "Pestaña" in mpv.overlays[2]
    p._on_mpv_message(["orbital-key", "right"])
    assert p.menu.column.key == "sub"


def test_touch_and_mouse_tap_the_tabs_aa_and_the_options():
    """Con el dedo (y el clic del mouse, que llega igual): tocar «Subtítulos», «Aa», una casilla de Tamaño; tocar el video
    a un lado de la tarjeta la cierra."""
    p, mpv = make_player()
    p._on_mpv_message(["orbital-tap", "960", "300", "1920", "1080"])  # tocar el video: los botones
    x = next(t for t in player_ui.targets["hud"] if t[4] == "x")
    p._on_mpv_message(["orbital-tap", str(x[0] + 5), str(x[1] + 5), "1920", "1080"])  # «Audio y subtítulos»
    assert player_ui.TOUCH and p.menu is not None and "Cerrar" in mpv.overlays[2]

    def target(kind):
        return next(t for t in player_ui.targets["panel"] if isinstance(t[4], tuple) and t[4][:len(kind)] == kind)

    look = p.menu.columns.index(p.menu.find("look"))
    sub = p.menu.columns.index(p.menu.find("sub"))
    tab = target(("column", sub))
    p.tap(tab[0] + tab[2] / 2, tab[1] + tab[3] / 2)
    assert p.menu.column.key == "sub"
    aa = target(("column", look))
    p.tap(aa[0] + aa[2] / 2, aa[1] + aa[3] / 2)
    assert p.menu.column.key == "look"
    big = target(("cell", look, 0, 2))  # Tamaño › Grande
    p.tap(big[0] + big[2] / 2, big[1] + big[3] / 2)
    assert p.sub_scale == 1.25 and p.menu is not None
    p.tap(player_ui.W - 100, 700)  # el video, a la derecha de la tarjeta
    assert p.menu is None


@pytest.mark.parametrize("size", ["normal", "xlarge"])
@pytest.mark.parametrize("width", [1920, 1728, 1440])
def test_the_tabs_never_cut_a_short_name(size, width):
    """Con la letra más grande y en 4:3, «Español» y «Solo carteles» se leen enteros bajo su pestaña (se cortaba en «Españ…»
    por un redondeo)."""
    player_ui.set_canvas(width, 1080)
    player_ui.set_text_size(size)
    for focus in ("audio", "sub"):
        drawn = player_ui.panel_ass(player_ui.tracks_panel(TRACKS, 1.0, focus=focus))
        assert "Español latino" in drawn
        assert "Solo carteles" in drawn and "Españ…" not in drawn and "Solo cart…" not in drawn

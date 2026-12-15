"""CL-C (Fer, 14 dic 2026): los paneles del reproductor de la TV se tiñen del color de lo que ves, el texto sigue en AA y lo
elegido va en turquesa hondo con su palomita (como `PlayerSheetTint` del iPhone, medido con lo que mpv de verdad pinta)."""

import pytest
from test_player import eventually, make_player

from orbital import player_ui
from orbital.art_tone import palette_for, rgb_to_hsl
from orbital.player_ui import tint

RED, BLUE = {"hue": 2.0, "saturation": .7}, {"hue": 215.0, "saturation": .6}


@pytest.fixture(autouse=True)
def canvas_back():
    yield
    player_ui.set_canvas(1920, 1080)
    player_ui.set_text_size("normal")
    player_ui.set_input("gamepad")


def test_tinted_panels_keep_text_readable_on_every_hue():
    """Todo el círculo (cada 3°, con poco, medio y mucho color), con una escena negra y una blanca detrás del velo y del
    vidrio: el texto (blanco, gris claro, gris y ámbar) ≥ 4.5:1, el turquesa de los íconos ≥ 3:1; sobre lo elegido, el
    nombre y su pista ≥ 4.5:1 y la palomita ≥ 3:1; y lo elegido 1.3 veces más claro u oscuro que el panel."""
    worst = {"text": 99.0, "graphic": 99.0, "on_selected": 99.0, "apart": 99.0}
    for hue in range(0, 360, 3):
        for saturation in (.2, .55, 1.0):
            colors = tint.for_tone(palette_for({"hue": hue, "saturation": saturation}))
            assert colors.sheet is not None, f"un arte con color tiñe ({hue}°)"
            for plain, chosen in tint.backgrounds(colors):
                worst["text"] = min(worst["text"], *(tint.contrast(t, plain) for t in tint.TEXTS))
                worst["graphic"] = min(worst["graphic"], tint.contrast(tint.TEAL, plain))
                worst["on_selected"] = min(worst["on_selected"], *(tint.contrast(t, chosen) for t in tint.SELECTED_TEXTS))
                worst["apart"] = min(worst["apart"], tint.contrast(plain, chosen))
    assert worst["text"] >= 4.5 and worst["graphic"] >= 3 and worst["on_selected"] >= 4.5 and worst["apart"] >= 1.3, worst
    assert (255.0, 255.0, 255.0) in tint.SCENES, "se mide con una escena blanca de verdad detrás"


def test_the_chosen_row_is_teal_and_the_sheet_never_is():
    """Lo elegido es turquesa con cualquier arte (también sin tinte), y un arte turquesa corre su panel de tono (con el cian
    solo se veía la palomita)."""
    for hue in range(0, 360, 15):
        colors = tint.colors(float(hue), .6)
        teal_hue, teal_sat, _ = rgb_to_hsl(*colors.selected)
        assert 165 <= teal_hue <= 185 and teal_sat >= .6, f"{hue}°: lo elegido es turquesa ({tint.hex_of(colors.selected)})"
        sheet_hue = tint.hue_of(colors.sheet)
        assert abs((sheet_hue - teal_hue + 540) % 360 - 180) >= 20, f"{hue}°: el panel no es del tono de lo elegido"
    plain = tint.plain()
    assert plain.sheet is None and 165 <= rgb_to_hsl(*plain.selected)[0] <= 185
    assert all(tint.contrast(p, c) >= 1.3 for p, c in tint.backgrounds(plain)), "sin tinte, lo elegido también se distingue"


def test_tinted_panels_are_colorful_and_gray_art_is_not():
    """Sin miedo al color: saturado, el rojo se ve rojo y el azul azul; un arte gris o sin medir deja el vidrio de siempre."""
    assert tint.for_tone({"neutral": True}).sheet is None and tint.for_tone(None).sheet is None
    assert tint.for_tone({"hue": "x"}).sheet is None  # un tono roto nunca tumba el panel
    red, blue = tint.colors(0, .4).sheet, tint.colors(220, .4).sheet
    assert red is not None and blue is not None
    assert rgb_to_hsl(*red)[1] >= .75 and red[0] > red[2] + 60, "el rojo se ve rojo"
    assert blue[2] > blue[0] + 40, "el azul se ve azul"
    for hue, least in ((0, .15), (220, .15), (120, .07), (280, .15), (60, .07)):
        sheet = tint.colors(float(hue), .6).sheet
        assert sheet is not None and rgb_to_hsl(*sheet)[2] >= least, f"{hue}° con luz (no casi negro)"


def test_the_panel_glass_wears_the_color_and_the_chosen_row_is_teal():
    """El vidrio del panel lleva el color del tono (no el gris de siempre) y la pista puesta, el relleno turquesa con su ✓;
    su pista, en el gris claro (el gris no se lee sobre el turquesa)."""
    tracks = [{"type": "audio", "id": 1, "lang": "spa", "selected": True}, {"type": "audio", "id": 2, "lang": "eng"},
              {"type": "sub", "id": 3, "lang": "spa", "selected": True}]
    extra = [{"label": "Buscar más subtítulos", "hint": "Mantén X", "action": ("try", None), "current": False, "first": True}]
    panel = player_ui.tracks_panel(tracks, 1.0, extra, "sub")
    panel.column.index = 0  # el foco en «Buscar más»: la pista puesta («Español») se ve como elegida, no como enfocada
    colors = tint.for_tone(RED)
    sheet, teal = tint.sheet_fill(colors), tint.selected_fill(colors)
    assert sheet is not None
    red = player_ui.panel_ass(panel, tone=RED)
    assert f"\\1c{sheet[0]}\\1a&H{sheet[1]}&" in red and f"\\1c{teal[0]}\\1a&H{teal[1]}&" in red
    plain = player_ui.panel_ass(panel)
    glass_color, glass_alpha = player_ui.draw.glass_fill("glass-strong")
    assert f"\\1c{glass_color}\\1a&H{glass_alpha}&" in plain and sheet[0] not in plain
    assert f"\\1c{tint.selected_fill(tint.plain())[0]}" in plain, "sin tinte, lo elegido también va en turquesa"
    assert "✓" in red
    # Y (Episodios, Versión): el mismo vidrio teñido, y el episodio que ves en turquesa.
    episodes = [{"id": f"e{i}", "label": f"E{i}", "season": 1, "current": i == 2, "hint": ""} for i in range(1, 4)]
    more = player_ui.more_panel(episodes=episodes)
    more.column.index = 0
    blue = tint.for_tone(BLUE)
    drawn = player_ui.panel_ass(more, tone=BLUE)
    assert tint.sheet_fill(blue)[0] in drawn and tint.selected_fill(blue)[0] in drawn


def test_the_player_measures_the_art_once_and_repaints_the_open_panel():
    """El tono se pide una vez por título, por detrás (nunca frena el panel), y el panel abierto se vuelve a pintar con él."""
    p, mpv = make_player()
    asked = []
    p.tone_provider = lambda meta: asked.append(meta["meta_id"]) or RED
    p.current.meta = {"meta_id": "tt0816692"}
    p.press("x")
    assert eventually(lambda: p._art_tone() == RED)
    assert eventually(lambda: tint.sheet_fill(tint.for_tone(RED))[0] in (mpv.overlays.get(2) or ""))
    p._measure_tone(p.current.meta)
    p.press("b")
    p.press("x")
    assert asked == ["tt0816692"], "una sola vez por título"
    q, _ = make_player()
    q.tone_provider = lambda meta: 1 / 0  # un arte que no se pudo medir: el vidrio de siempre, sin error
    q.current.meta = {"meta_id": "tt1"}
    q._measure_tone(q.current.meta)
    assert eventually(lambda: "tt1" in q._tones and q._tones["tt1"] is None) and q._art_tone() is None


def test_the_tv_counts_like_the_iphone():
    """Una sola Orbital: los números del tinte son los de `PlayerSheetTint` del iPhone (lo que cambia es contra qué se mide:
    la TV pinta un velo y un vidrio sin desenfoque, sin el aclarado de iOS)."""
    import re
    from pathlib import Path

    swift = (Path(__file__).parent.parent / "ios/OrbitalCore/Sources/OrbitalCore/PlayerSheetTint.swift").read_text(encoding="utf-8")

    def number(name: str) -> float:
        return float(re.search(rf"\b{name} = ([0-9.]+)", swift).group(1))

    assert (number("alpha"), number("selectedAlpha"), number("tealApart")) == (tint.SHEET_ALPHA, tint.SELECTED_ALPHA, tint.TEAL_APART)
    assert (number("selectedHue"), number("selectedSaturation")) == (tint.SELECTED_HUE, tint.SELECTED_SATURATION)
    assert re.search(r"saturation = \(min: ([0-9.]+), max: ([0-9.]+)\)", swift).groups() == tuple(str(v) for v in tint.SATURATION)

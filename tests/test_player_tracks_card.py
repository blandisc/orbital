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


# --- RP-1 c (Fer, 15 dic 2026): «Acomodar solo» en «Cómo se ven», donde el iPhone tiene «Una línea» -------------------------
def _srt_tracks(path):
    return [{"type": "audio", "id": 1, "lang": "eng", "selected": True},
            {"type": "sub", "id": 7, "lang": "spa", "external": True, "external-filename": str(path), "selected": True}]


def _srt_player(tmp_path):
    path = tmp_path / "s.srt"
    path.write_text("1\n00:00:01,000 --> 00:00:02,000\nHola\n", "utf-8")
    p, mpv = make_player(**{"track-list": _srt_tracks(path), "current-tracks/sub/external-filename": str(path)})
    work = []
    p.background = work.append  # lo que va en su hilo, a mano
    return p, mpv, work


def _to_autosync(p):
    p.press("x")
    p.press("right")
    p.press("right")
    p.press("down")
    p.press("down")
    assert p.menu.column.key == "look" and p.menu.column.options[p.menu.column.index]["label"] == "Acomodar solo"


def test_autosync_row_says_why_when_it_cannot(monkeypatch):
    """Sin subtítulos, o con unos que vienen dentro del video (no hay archivo que medir contra la voz), el renglón dice por
    qué y A no hace nada; el pie no ofrece A."""
    for tracks, words in (([t for t in TRACKS if t["type"] == "audio"], "Sin subtítulos"), (TRACKS, "No se puede aquí")):
        p, mpv = make_player(**{"track-list": tracks})
        started = []
        monkeypatch.setattr(p, "auto_sync", lambda *a, started=started, **k: started.append(a))
        _to_autosync(p)
        drawn = mpv.overlays[2]
        assert words in drawn and "Acomodar solo" in drawn
        assert "Poner" not in drawn and "Oír otra vez" not in drawn  # el pie: sin A
        p.press("a")
        assert started == [] and p.menu is not None and not p.resync()


def test_autosync_row_listens_and_says_how_it_went(monkeypatch, tmp_path):
    """Con un subtítulo de archivo: A oye (ST2 a pedido) y se queda en la tarjeta; la casilla dice «Acomodando…» con su raya
    y, al acabar, «Acomodados» con lo que movió. Oír otra vez parte de la sincronía que ya tiene (no suma dos veces)."""
    from orbital.player import subsync

    p, mpv, work = _srt_player(tmp_path)
    _to_autosync(p)
    assert "Oye la película y los pone a tiempo" in mpv.overlays[2] and "Acomodar" in mpv.overlays[2]
    p.press("a")
    assert p.menu is not None and work, "se queda en la tarjeta y oye en su hilo"
    assert "Acomodando…" in mpv.overlays[2] and "Escuchando… sigue viendo" in mpv.overlays[2]
    calls = []

    def fake(path_, get, command, still, apply, *, offset, progress, report):
        calls.append(offset)
        progress(.5)
        assert p.autosync_status()["heard"] == .5
        apply(2.5)
        report("adjusted")

    monkeypatch.setattr(subsync, "listen_and_fix", fake)
    work.pop()()
    assert p.sub_delay == 2.5 and calls == [0.0]
    drawn = mpv.overlays[2]
    assert "Acomodados" in drawn and "+2,5 s · ajustado solo" in drawn and "Oír otra vez" in drawn
    p.press("a")
    monkeypatch.setattr(subsync, "listen_and_fix", lambda *a, offset, report, **k: (calls.append(offset), report("unsure")))
    work.pop()()
    assert calls == [0.0, 2.5] and "No pude saber" in mpv.overlays[2]


def test_autosync_moving_the_time_yourself_wins(monkeypatch, tmp_path):
    """Si mueves Tiempo mientras oye, se deja de oír y el renglón vuelve a ofrecerlo (tu sincronía manda)."""
    from orbital.player import subsync

    p, mpv, work = _srt_player(tmp_path)
    _to_autosync(p)
    p.press("a")
    p.press("up")
    p.press("right")  # Tiempo › «Después»
    p.press("a")
    seen = []
    monkeypatch.setattr(subsync, "listen_and_fix",
                        lambda path_, get, command, still, apply, **k: (seen.append(still()), k["report"]("stopped")))
    work.pop()()
    assert seen == [False] and p.autosync_status()["state"] == "ready"


def test_autosync_tap_and_the_card_does_not_jump(tmp_path):
    """Con el dedo (y el mouse) se toca la casilla; la tarjeta mide lo mismo en todos sus estados (RP-3 a) y los tres
    renglones caben dentro del vidrio, sin cortar nada."""
    p, mpv, work = _srt_player(tmp_path)
    p._on_mpv_message(["orbital-tap", "960", "300", "1920", "1080"])
    x = next(t for t in player_ui.targets["hud"] if t[4] == "x")
    p._on_mpv_message(["orbital-tap", str(x[0] + 5), str(x[1] + 5), "1920", "1080"])
    look = p.menu.columns.index(p.menu.find("look"))
    aa = next(t for t in player_ui.targets["panel"] if t[4] == ("column", look))
    p.tap(aa[0] + aa[2] / 2, aa[1] + aa[3] / 2)
    rows = player_ui.tracks_rows(p.menu)
    cell = next(t for t in player_ui.targets["panel"] if t[4] == ("cell", look, 2, 0))
    assert cell[1] + cell[3] <= player_ui.panels.PANEL_BOTTOM - 12, "«Acomodar solo» cabe dentro del vidrio"
    p.tap(cell[0] + cell[2] / 2, cell[1] + cell[3] / 2)
    assert work and "Acomodando…" in mpv.overlays[2] and player_ui.tracks_rows(p.menu) == rows
    for size in ("normal", "xlarge"):
        player_ui.set_text_size(size)
        for state in ("off", "inside", "ready", "listening", "adjusted", "fine", "unsure"):
            panel = player_ui.tracks_panel(TRACKS[:2], 1.0, focus="look", autosync={"state": state, "heard": .3, "shift": -1.5})
            assert player_ui.tracks_rows(panel) == player_ui.panels.LOOK_ROWS
            drawn = player_ui.panel_ass(panel).replace("Acomodando…", "").replace("Escuchando…", "")
            assert "…" not in drawn, (size, state)

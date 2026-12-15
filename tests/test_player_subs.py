"""«Probar otros» subtítulos en la TV (player_subs.py) y el panel X que ya no se cierra al elegir."""

from test_player import FakeMpv

from orbital import player, player_ui

SUBS = [
    {"id": 1, "type": "video"},
    {"id": 1, "type": "audio", "lang": "eng", "selected": True},
    {"id": 1, "type": "sub", "lang": "eng"},
    {"id": 2, "type": "sub", "lang": "spa", "forced": True},
    {"id": 3, "type": "sub", "lang": "spa", "title": "Latino", "selected": True},
    {"id": 4, "type": "sub", "lang": "spa", "title": "SDH"},
    {"id": 5, "type": "sub", "lang": "spa", "title": "Castellano"},
]
ADDON = ["https://subs.example/es/1.srt", "https://subs.example/es/2.srt", "https://subs.example/es/3.srt"]


def trial_player(urls=ADDON, tracks=SUBS):
    mpv = FakeMpv({"track-list": [dict(t) for t in tracks]})
    p = player.OrbitalPlayer(mpv=mpv)
    p.current = player.Playback("Dune", None, 0, {"meta_id": "tt1160419", "video_id": "tt1160419"})
    p.background = lambda work: work()  # sin hilos: lo de internet pasa en el momento
    p.TRY_PRELOAD_WAIT = 60  # la precarga se prueba a mano (_try_preload)
    p._subs_lang = "es"
    p._fallback_subs = (lambda: list(urls)) if urls is not None else None
    fetched = []

    def fetch(url):
        fetched.append(url)
        return f"C:/cache/subs/{url.rsplit('/', 1)[-1]}"

    p.fetch_subtitle = fetch
    return p, mpv, fetched


def sids(mpv):
    return [c[2] for c in mpv.sent if c[:2] == ("set_property", "sid")]


def test_choosing_a_subtitle_keeps_the_panel_open_and_lifts_the_subtitles():
    p, mpv, _ = trial_player()
    mpv.props["sub-pos"] = 95
    p.press("x")
    p.press("right")  # Subtítulos
    assert p.menu.column.key == "sub" and ("set_property", "sub-pos", 46) in mpv.sent
    labels = [o["label"] for o in p.menu.options]
    assert "Buscar más subtítulos" in labels and labels[-1].startswith("Buscar en español")
    p.press("down")  # de «Español · Latino» a «Español · Para sordos»
    p.press("a")
    assert sids(mpv) == [4] and p.menu is not None and mpv.overlays[2]  # sigue abierto: pruebas el siguiente
    assert [o["label"] for o in p.menu.options if o.get("current")] == ["Español · Para sordos"]
    p.press("down")
    p.press("a")
    assert sids(mpv) == [4, 5] and p.menu is not None
    p.press("b")
    assert p.menu is None and mpv.sent[-1] == ("set_property", "sub-pos", 95)  # de vuelta a donde estaban


def test_try_others_steps_through_same_language_skipping_sdh_and_forced():
    p, mpv, _ = trial_player()
    p.press("x")
    p.press("right")
    p.menu.column.index = next(i for i, o in enumerate(p.menu.options) if o["label"] == "Buscar más subtítulos")
    p.press("a")
    assert p.menu is None and p._try is not None
    strip = mpv.overlays[p.TRY]
    # Las del video en español (sin la de sordos ni la forzada) y las 3 de tu complemento.
    assert "Español · Subtítulo 1 de 5" in strip and "Del video" in strip and "Sincronía: A tiempo" in strip
    assert "Otro" in strip and "Sincronía" in strip and "Este va bien" in strip and "Listo" in strip
    p.press("right")
    assert sids(mpv) == [5] and mpv.sent[-1] == ("seek", -8, "relative")  # el de Castellano, y la misma frase otra vez
    assert "Subtítulo 2 de 5" in mpv.overlays[p.TRY]
    p.press("right")  # el primero de tu complemento: se baja y se agrega
    assert ("sub-add", "C:/cache/subs/1.srt", "select", "Subtítulo 3", "es") in mpv.sent
    assert mpv.sent[-1] == ("seek", -8, "relative") and "Subtítulo 3 de 5" in mpv.overlays[p.TRY]
    p.press("left")
    assert sids(mpv)[-1] == 5 and mpv.sent[-1] == ("seek", -8, "relative")
    for _ in range(4):  # 2 → 5 y da la vuelta al primero, como el iPhone
        p.press("right")
    assert "De vuelta al primero" in mpv.overlays[p.TRY] and "Subtítulo 1 de 5" in mpv.overlays[p.TRY]
    assert sids(mpv)[-1] == 3
    p.press("left")  # y al revés: del primero al último
    assert "Del primero al último" in mpv.overlays[p.TRY] and "Subtítulo 5 de 5" in mpv.overlays[p.TRY]
    assert 4 not in sids(mpv) and 2 not in sids(mpv)  # nunca pasó por la de sordos ni la forzada


def test_sdh_is_offered_when_you_already_had_sdh():
    tracks = [dict(t, selected=t.get("id") == 4) if t["type"] == "sub" else t for t in SUBS]
    p, mpv, _ = trial_player(urls=None, tracks=tracks)
    assert p.try_subtitles() is None
    assert [c["track"] for c in p._try["candidates"]] == [3, 4, 5]  # la de sordos sí (era la tuya); la forzada no


def test_each_subtitle_keeps_its_own_sync_and_b_leaves_the_last_one():
    p, mpv, _ = trial_player()
    kept = []
    p.on_sub_kept = lambda meta: kept.append(p.sub_delay)
    p.try_subtitles()
    p.press("left")  # al último y de vuelta: así el primero queda «puesto» en la franja
    p.press("right")
    p.press("up")
    p.press("up")
    p.press("down")
    delays = [c[2] for c in mpv.sent if c[:2] == ("set_property", "sub-delay")]
    assert delays[-3:] == [-.5, -1.0, -.5] and "0,5 s antes" in mpv.overlays[p.TRY]
    p.press("right")  # el siguiente arranca a tiempo: la sincronía era del otro
    assert mpv.sent[-3] == ("set_property", "sub-delay", 0.0) or ("set_property", "sub-delay", 0.0) in mpv.sent[-4:]
    p.press("left")  # de regreso al primero: otra vez su medio segundo
    assert ("set_property", "sub-delay", -.5) in mpv.sent[-4:]
    assert kept and kept[-1] == -.5  # cada cambio se recuerda al momento, sin A
    p.press("right")
    p.press("b")
    assert p._try is None and mpv.overlays[p.TRY] is None
    assert sids(mpv)[-1] == 5  # B deja el último que probaste, como el iPhone
    assert "· opción 2" in mpv.overlays[3]  # PI-C: la pista con su ícono y su bandera, y cuál de las opciones


def test_a_keeps_it_and_the_title_remembers_it_with_its_sync():
    p, mpv, _ = trial_player()
    remembered, kept = [], []
    p.on_language = lambda meta, kind, lang: remembered.append((kind, lang))
    p.on_sub_kept = lambda meta: kept.append(p.current_subtitle())
    p.segment = player.Segment({"source_key": "rd:abc"}, "Dune", "u")
    p.try_subtitles()
    p.press("right")
    p.press("down")  # medio segundo después
    mpv.props["track-list"] = [dict(t, selected=t.get("id") == 5) if t["type"] == "sub" else t for t in SUBS]
    p.press("a")
    assert p._try is None and mpv.overlays[p.TRY] is None and sids(mpv)[-1] == 5
    assert remembered and set(remembered) == {("subtitles", "spa")}  # cada cambio, al momento
    assert kept[-1] == {"off": False, "lang": "spa", "title": "Castellano", "url": "", "delay": .5, "delay_source": "rd:abc",
                        "chosen": True}  # «Probar otros»: los elegiste tú (SA-2)
    assert "opción 2 · 0,5 s después" in mpv.overlays[3]
    # «Continuar» con esa misma versión: los mismos subtítulos y su sincronía.
    q, qmpv, _ = trial_player()
    q.segment = player.Segment({"source_key": "rd:abc"}, "Dune", "u")
    q._sub_pick = kept[-1]
    assert q._apply_sub_pick(SUBS) and ("set_property", "sid", 5) in qmpv.sent and ("set_property", "sub-delay", .5) in qmpv.sent
    other, ompv, _ = trial_player()  # otra versión: la sincronía no le va
    other.segment = player.Segment({"source_key": "rd:otra"}, "Dune", "u")
    other._sub_pick = kept[-1]
    other._apply_sub_pick(SUBS)
    assert not any(c[:2] == ("set_property", "sub-delay") for c in ompv.sent)


def test_preloads_only_the_next_internet_subtitle():
    p, mpv, fetched = trial_player()
    p.try_subtitles()
    p.press("right")  # 2 de 5 (Castellano); el siguiente es el 1 de tu complemento
    p._try_preload(p._try["token"], p._try["index"])
    assert fetched == [ADDON[0]] and not any(c[0] == "sub-add" for c in mpv.sent)  # se baja, no se pone
    p._try_preload(p._try["token"], p._try["index"])
    assert fetched == [ADDON[0]]  # ya está: no se baja otra vez
    p.press("right")
    assert fetched == [ADDON[0]] and ("sub-add", "C:/cache/subs/1.srt", "select", "Subtítulo 3", "es") in mpv.sent
    p._try_preload(p._try["token"], p._try["index"] - 1)  # te moviste: la precarga vieja ya no hace nada
    assert fetched == [ADDON[0]]
    p._try_preload(p._try["token"], p._try["index"])
    assert fetched == [ADDON[0], ADDON[1]]  # solo el siguiente, nunca dos


def test_without_internet_or_more_subtitles_the_strip_says_so():
    def offline():
        raise OSError("sin red")

    p, mpv, _ = trial_player()
    p._fallback_subs = offline
    p.try_subtitles()
    assert "Sin internet" in mpv.overlays[p.TRY] and len(p._try["candidates"]) == 2
    p._try_end()

    def fails(url):
        raise OSError("timed out")

    p, mpv, _ = trial_player(tracks=[t for t in SUBS if t.get("id") != 5 or t["type"] != "sub"])
    p.fetch_subtitle = fails
    p.try_subtitles()
    p.press("right")
    assert "No pude bajar este subtítulo" in mpv.overlays[p.TRY] and not any(c[0] == "sub-add" for c in mpv.sent)


def test_phone_legend_and_back_while_trying():
    p, mpv, _ = trial_player()
    p.try_subtitles()
    legend = p.phone_legend()
    assert legend["right"] == "Subtítulo siguiente" and legend["select"] == "Este va bien"
    assert legend["back"] == "Listo" and legend["nextsection"] == "Idioma siguiente"
    p.phone_button("right")
    p.phone_button("back")
    assert p._try is None and sids(mpv) == [5] and ("quit",) not in mpv.sent  # se queda el que probaste
    assert p.phone_legend()["alt"] == "Audio y subtítulos"


def test_from_the_phone_menu_tries_subtitles_and_the_video_keeps_playing():
    """Fernando, 24 nov 2026: con el control del iPhone no se puede mantener X; ☰ entra en un toque. Y mientras pruebas
    el video sigue (cada cambio regresa unos segundos para oír la misma frase): en pausa no se oye nada."""
    p, mpv, _ = trial_player()
    assert p.phone_legend()["menu"] == "Buscar más subtítulos"
    mpv.props["pause"] = True
    p.phone_button("menu")
    assert p._try is not None and ("set_property", "pause", False) in mpv.sent
    mpv.props["pause"] = True  # la pausaste a media prueba
    mpv.sent.clear()
    p.phone_button("right")
    assert ("set_property", "pause", False) in mpv.sent
    p.phone_button("back")
    assert p._try is None


def test_the_strip_with_the_finger_has_buttons():
    p, mpv, _ = trial_player(urls=None)
    player_ui.set_touch(True)
    try:
        p.try_subtitles()
        right = next(t for t in player_ui.targets["try"] if t[4] == "right")
        p.tap(right[0] + 5, right[1] + 5)
        assert sids(mpv) == [5]
        keep = next(t for t in player_ui.targets["try"] if t[4] == "a")
        p.tap(keep[0] + 5, keep[1] + 5)
        assert p._try is None
    finally:
        player_ui.set_touch(False)


# --- #8 (oct 2026): entrar con un gesto, otro idioma, el orden del iPhone ---------------------------------------------
def test_holding_x_enters_the_trial_and_a_tap_opens_the_panel_on_release():
    from orbital.gamepad import X_BUTTON

    p, mpv, _ = trial_player()
    p.SUBS_HOLD = .01  # el anillo se llena al momento
    p.HOLD_SHOW_AFTER = 0
    p.remote.update(X_BUTTON, 0)  # baja X
    assert p.menu is None  # todavía nada: puede ser un toque o mantener
    deadline = __import__("time").monotonic() + 2
    while p._try is None and __import__("time").monotonic() < deadline:
        __import__("time").sleep(.01)
    assert p._try is not None and p.menu is None
    p.remote.update(0, .1)  # soltar X ya dentro no abre el panel
    assert p.menu is None and p._try is not None

    q, _, _ = trial_player()
    q.SUBS_HOLD = 60
    q.remote.update(X_BUTTON, 0)
    q.remote.update(0, .1)  # un toque: al soltar, Audio y subtítulos
    assert q.menu is not None and q.menu.kind == "tracks" and q._try is None
    q._subs_hold = None


def test_keyboard_s_mouse_wheel_and_the_touch_button(monkeypatch):
    from orbital import player_screen

    class Timer:  # los relojes de la pantalla del reproductor quietos: repintaban los botones a media prueba (fallaba a veces)
        def __init__(self, *a, **kw):
            self.daemon = True

        def start(self):
            pass

        def cancel(self):
            pass

    monkeypatch.setattr(player_screen.threading, "Timer", Timer)
    p, mpv, _ = trial_player()
    p.HUD_TICK = 0  # sin su reloj: redibujaba su barra en segundo plano y a veces borraba los botones de la pausa de abajo
    p.key("subs")  # la tecla S
    assert p._try is not None
    p.key("wheel-down")
    assert sids(mpv) == [5] and "Subtítulo 2 de 5" in mpv.overlays[p.TRY]
    p.key("wheel-up")
    assert sids(mpv) == [5, 3]
    p.key("esc")  # Esc = Listo
    assert p._try is None
    p.key("wheel-down")  # fuera de la franja la rueda es el volumen (V2-A), no otro subtítulo
    assert sids(mpv) == [5, 3] and p.menu is None
    p.key("x")  # una tecla no avisa al soltar: X abre el panel directo
    assert p.menu is not None and p.menu.find("sub").options[0]["hint"] == "Tecla S"
    p.close_menu()

    q, qmpv, _ = trial_player(urls=None)
    q.HUD_TICK = 0
    qmpv.props["pause"] = True
    player_ui.set_touch(True)
    try:
        q.show_hud(paused=True)
        # Pausa minimalista (29 nov 2026): con el dedo ya no hay pastilla «Probar subtítulos» abajo; su camino es el botón
        # «Audio y subtítulos», que abre el panel con «Probar subtítulos».
        assert not any(t[4] == "subs" for t in player_ui.targets["hud"])
        button = next(t for t in player_ui.targets["hud"] if t[4] == "x")
        q.tap(button[0] + 5, button[1] + 5)
        assert q.menu is not None and q.menu.find("sub") is not None
    finally:
        player_ui.set_touch(False)


INTERNET = [
    {"url": "https://os/es-a.srt", "lang": "spa", "release": "Dune.2021.1080p.BluRay.x264-SPARKS", "downloads": 9000},
    {"url": "https://os/es-b.srt", "lang": "spa", "release": "Dune.2021.2160p.WEB-DL.DDP5.1-NTb", "downloads": 300},
    {"url": "https://os/es-sdh.srt", "lang": "spa", "release": "Dune.2021.WEB-DL-NTb.SDH", "downloads": 50000},
    {"url": "https://os/en-a.srt", "lang": "eng", "release": "Dune.2021.WEB-DL-NTb", "downloads": 10},
    {"url": "https://os/fr-a.srt", "lang": "fre", "release": "Dune.2021.BluRay-FR", "downloads": 10},
]


def internet_player():
    tracks = [{"id": 1, "type": "video"}, {"id": 3, "type": "sub", "lang": "spa", "selected": True}]
    p, mpv, fetched = trial_player(urls=None, tracks=tracks)
    p.current.meta["release"] = "Dune.Part.One.2021.2160p.WEB-DL.DDP5.1.Atmos-NTb.mkv"
    p.subtitle_search = lambda meta, url: [dict(o) for o in INTERNET]
    return p, mpv, fetched


def test_internet_subtitles_come_in_the_iphone_order_with_their_copy_and_downloads():
    p, mpv, _ = internet_player()
    p.try_subtitles()
    assert [c["url"] or c["track"] for c in p._try["candidates"]] == [3, "https://os/es-b.srt", "https://os/es-a.srt"]
    p.press("right")  # el hecho para tu copia (mismo grupo y fuente), aunque tenga menos descargas; sin el de sordos
    strip = mpv.overlays[p.TRY]
    assert "Hecho para tu copia" in strip and "Dune.2021.2160p.WEB-DL.DDP5.1-NTb" in strip and "300 descargas" in strip
    assert "LB RB" in strip  # hay más idiomas: lo dice


def test_lb_rb_change_language_inside_the_strip():
    p, mpv, fetched = internet_player()
    p.try_subtitles()
    p.press("rb")  # español → inglés (los preferidos primero)
    assert p._try["lang"] == "en" and "Inglés · Subtítulo 1 de 1" in mpv.overlays[p.TRY]
    assert fetched == ["https://os/en-a.srt"]
    p.press("rb")
    assert p._try["lang"] == "fr"
    p.press("rb")  # da la vuelta al español
    assert p._try["lang"] == "es"


def test_a_in_a_series_remembers_the_good_copy_for_the_next_episodes():
    p, mpv, _ = internet_player()
    p.current.meta["kind"] = "series"
    good = []
    p.on_good_release = lambda meta, release: good.append(release)
    p.try_subtitles()
    p.press("right")
    p.press("a")
    assert good == ["Dune.2021.2160p.WEB-DL.DDP5.1-NTb"]
    q, _, _ = internet_player()  # el siguiente episodio: la copia buena manda
    q.current.meta["release"] = "otra.copia.HDTV-XYZ"
    q.good_release = lambda meta: "Dune.2021.1080p.BluRay.x264-SPARKS"
    q.try_subtitles()
    assert q._try["candidates"][1]["url"] == "https://os/es-a.srt"


def test_spanish_audio_goes_without_subtitles_and_english_with_english_ones():
    """SA-1 (Fernando, 11 dic 2026: «español sin subtítulos… inglés con subtítulos, pero en inglés»). Con los subtítulos en
    inglés (lo de siempre): el audio en inglés ya no los quita (antes contaba como «lo entiendes»), y al cambiar el audio a
    media película los subtítulos lo siguen: a español se van; de vuelta a inglés, regresan los ingleses."""
    tracks = [{"id": 1, "type": "audio", "lang": "spa", "title": "Latino"}, {"id": 2, "type": "audio", "lang": "eng", "selected": True},
              {"id": 1, "type": "sub", "lang": "spa"}, {"id": 2, "type": "sub", "lang": "eng"}]
    p, mpv, _ = trial_player(tracks=tracks)
    p._subs_lang = "en"
    assert not p._audio_needs_no_subtitles(mpv.props["track-list"], "en")  # inglés: sí lleva subtítulos
    p.follow_audio()
    assert sids(mpv) == [2]  # los ingleses
    mpv.props["track-list"] = [dict(t, selected=(t["type"] == "audio" and t["id"] == 1) or (t["type"] == "sub" and t["id"] == 2))
                               for t in tracks]
    p.follow_audio()
    assert sids(mpv)[-1] == "no"  # a español: sin subtítulos
    assert "--subs-with-matching-audio=yes" in player.build_command("mpv.exe", "u", "t", audio="en", subtitles="en")


def test_a_version_that_keeps_stalling_is_swapped_once():
    """SL-1 (Fernando, 11 dic 2026: «se está trabando el video»; «Ted» esperó al búfer 10 veces a 0,2–0,8 Mbps): tres esperas
    en dos minutos bajando a menos de 2 Mbps cambian a otra versión, una sola vez por video; con buena velocidad, no."""
    from orbital.playback import too_slow
    assert too_slow([0, 30, 60], 61, 0.5)
    assert not too_slow([0, 30, 60], 61, 8.0)  # internet bueno: solo se llenaba el búfer
    assert not too_slow([0, 200], 201, 0.5)  # dos esperas lejos una de otra
    p, mpv, _ = trial_player()
    seg = player.Segment({"meta_id": "tt1", "video_id": "tt1", "source": 3, "kind": "series"}, "Ted", "u")
    asked = []
    p.on_slow = lambda meta, pos: asked.append((meta["source"], pos)) or True
    p._in_background = lambda fn, *args, failed: fn(*args)
    seg.position = 1560.0
    for _ in range(5):
        p._maybe_too_slow(seg, 0.4)
    assert asked == [(3, 1560.0)] and seg.slow_switched


def test_the_loading_notice_sits_in_the_middle_and_says_why_when_it_lasts():
    """CA-1 (Fernando, 11 dic 2026: «pule la notificación de cargando, su posición y su contenido»): al centro, con su anillo
    (sin «40 %» suelto); a los 5 s dice por qué y qué hacer; si Orbital ya busca otra versión, lo dice."""
    import re
    assert player_ui.buffer_words(1, 0.4) == ("Cargando", "")
    title, detail = player_ui.buffer_words(6, 0.4)
    assert title == "Va lento" and player_ui.button("Y", "Versión") in detail  # el botón, como en el pie
    assert "Mbps" not in detail and player_ui.buffer_words(7, 3.1) == (title, detail)  # sin cifra: no tiembla a cada vistazo
    assert player_ui.buffer_words(9, 0.4, switching=True)[1] == "Busco otra versión más rápida"
    ass = player_ui.buffer_ass(40, 1, 0.4)
    placed = [(float(x), float(y)) for x, y in re.findall(r"\\pos\(([\d.]+),([\d.]+)\)", ass) if float(x) or float(y)]  # el texto
    xs, ys = [x for x, _ in placed], [y for _, y in placed]
    assert "%" not in ass.split("\\pos")[-1]  # el avance lo dice el anillo, no una cifra
    assert all(abs(y - 540) < 40 for y in ys) and all(800 < x < 1120 for x in xs)  # al centro de la pantalla

"""El reproductor como servicio de streaming: B, adelantar, fuentes que fallan, siguiente episodio, intro."""

from test_player import make_player

from orbital import player
from orbital.library import cinemeta, streams
from orbital.server import humane_error


def series_player(**props):
    p, mpv = make_player(**props)
    meta = {"kind": "series", "meta_id": "s", "video_id": "s:1:1", "title": "The Office · T1 E1"}
    p.current.meta = meta
    p.segment = player.Segment(meta, "The Office · T1 E1", "http://a")
    p.current.process = type("Proc", (), {"poll": lambda self: None})()
    return p, mpv


def test_b_hides_the_controls_and_holding_it_leaves():
    import time
    p, mpv = make_player()
    p.press("a")  # pausa: la barra se queda
    assert mpv.overlays[1]
    p.press("b")  # en pausa el «En pausa» se queda (si no, parecía colgado); un toque aún no enseña el anillo
    assert mpv.overlays[1] and not mpv.overlays.get(6) and ("quit",) not in mpv.sent
    time.sleep(p.HOLD_SHOW_AFTER + .1)  # mantenido: ya sale el anillo de «Salir»
    assert "Salir" in mpv.overlays[6] and ("quit",) not in mpv.sent
    p.press("b-up")  # soltaste antes: no sale
    assert mpv.overlays[6] is None and ("quit",) not in mpv.sent
    p.press("a")  # reproduciendo, B sí oculta los controles
    p.press("b")
    assert mpv.overlays[1] is None
    p.press("b-up")
    p.press("b")
    p.remote._repeats["b"] = 3  # sigue mantenido…
    p.press("b")
    assert ("quit",) not in mpv.sent  # …pero aún no se llena
    p._quit_hold = time.monotonic() - 2
    p.press("b")
    assert ("quit",) in mpv.sent


def test_holding_right_seeks_faster_and_faster():
    assert [player.seek_step(n) for n in (0, 3, 4, 9, 10, 40)] == [10, 10, 30, 30, 60, 60]
    p, mpv = make_player()
    remote = p.remote
    remote.update(player.DPAD_RIGHT, 0)
    t = .35
    for _ in range(12):
        remote.update(player.DPAD_RIGHT, t)
        t += .16
    seeks = [c[1] for c in mpv.sent if c[0] == "seek"]
    assert seeks[0] == 10 and 30 in seeks and seeks[-1] == 60


def test_lb_rb_jump_chapters_when_the_file_has_them():
    p, mpv = make_player()
    p.press("rb")
    assert ("seek", 60, "relative") in mpv.sent  # sin capítulos: 1 min
    p.segment = player.Segment({}, "x", "u", chapters=[{"time": 0, "title": "a"}, {"time": 300, "title": "b"}])
    p.press("rb")
    assert ("add", "chapter", 1) in mpv.sent


def test_a_source_that_never_starts_tries_the_next_one():
    p, mpv = series_player(**{"time-pos": None, "duration": None, "idle-active": True})
    tried = []
    p.on_failed = lambda meta, pos, alive: tried.append((meta["video_id"], pos, alive)) or True
    segment = p.segment
    p.tick(segment, segment.loaded + 1, False)
    assert not tried  # recién cargado: se le da un momento
    p.tick(segment, segment.loaded + 3, False)
    assert tried == [("s:1:1", 0.0, True)] and "probando otra" in mpv.overlays[3]
    p.tick(segment, segment.loaded + 4, False)
    assert len(tried) == 1  # no se reintenta dos veces la misma


def test_when_no_source_works_it_says_so_and_closes():
    p, mpv = series_player(**{"time-pos": None, "duration": None})
    p.on_failed = None  # sin quién busque otra (con on_failed, Orbital dice la causa: watch.give_up_words)
    p.tick(p.segment, p.segment.loaded + player.STARTUP_TIMEOUT + 1, False)
    assert "ninguna versión" in mpv.overlays[3]


def test_fallback_tries_your_language_first_then_another_and_says_why_it_gave_up():
    from orbital import watch
    from orbital.library import streams

    def src(index, langs, cached=True, debrid=True):
        s = streams.Source(index=index, addon="Torrentio", stream={"url": f"http://x/{index}"}, transport_url="", resolution="1080p")
        s.languages = langs
        s.cached, s.debrid = cached, debrid
        return s
    later_es, en, es = src(1, ["es"], cached=False), src(2, ["en"]), src(3, ["es"])
    assert watch.fallback_source([later_es, en, es], "es").index == 3  # tu idioma y al instante primero
    assert watch.fallback_source([later_es, en], "es").index == 2  # luego otro idioma; nunca una que aún hay que bajar
    assert watch.fallback_source([later_es], "es") is None
    message, detail = watch.give_up_words("Nocturne · T1 E1", [later_es], "es")
    assert message == "Nocturne · T1 E1 todavía no está en la nube en español" and "Pídelo a la nube desde la ficha" in detail


def test_progress_is_saved_every_minute_not_only_at_the_end():
    p, mpv = series_player()
    saved = []
    p.on_progress = lambda meta, pos, dur, watched: saved.append((pos, watched))
    segment = p.segment
    p.tick(segment, 100, False)  # primera imagen
    mpv.props["time-pos"] = 660.0
    p.tick(segment, 100 + player.SAVE_EVERY + 1, False)
    for _ in range(50):
        if saved:
            break
        import time
        time.sleep(.01)
    assert saved and saved[0][0] == 660.0 and saved[0][1] > 0


def test_next_episode_card_counts_down_and_plays_in_the_same_window():
    p, mpv = series_player(**{"time-pos": 5980.0, "duration": 6000.0})
    started = []
    p.next_provider = lambda meta: {"label": "T1 E2", "title": "Diversity Day", "play": lambda: started.append("T1 E2")}
    segment = p.segment
    p.tick(segment, 0, False)  # primera imagen
    segment.upnext = p.next_provider(segment.meta)  # (lo busca en segundo plano)
    segment.upnext_requested = True
    p.tick(segment, 1, False)
    card = mpv.overlays[4]
    assert "Siguiente episodio" in card and "Diversity Day" in card and "}8" in card  # cuenta atrás en el anillo
    p.tick(segment, 1 + player.UPNEXT_COUNTDOWN + .1, False)
    import time
    for _ in range(50):
        if started:
            break
        time.sleep(.01)
    assert started == ["T1 E2"] and mpv.overlays[4] is None


def test_watch_now_turns_the_same_card_into_loading_until_the_episode_shows():
    """«Ver ahora»: la tarjeta no se va ni sale otro aviso «Cargando…»; ella misma lo dice (y gira) hasta que el episodio
    da imagen, y entonces se va."""
    import threading
    p, mpv = series_player(**{"time-pos": 5980.0, "duration": 6000.0})
    release = threading.Event()
    loaded = []

    def play():
        release.wait(2)
        loaded.append(p.load("http://b", "The Office · T1 E2", {"kind": "series", "meta_id": "s", "video_id": "s:1:2"}))
        return loaded[-1]

    p.next_provider = lambda meta: {"label": "T1 E2", "title": "Diversity Day", "play": play}
    segment = p.segment
    p.tick(segment, 0, False)
    segment.upnext, segment.upnext_requested = p.next_provider(segment.meta), True
    p.tick(segment, 1, False)
    mpv.overlays[3] = None
    p.press("a")  # «Ver ahora»
    card = mpv.overlays[4]
    assert "Cargando T1 E2…" in card and "Diversity Day" in card and "Ver ahora" not in card
    assert mpv.overlays[3] is None  # ningún aviso aparte
    p.press("a")  # otra A mientras carga: ni pausa ni nada
    assert mpv.props["pause"] is False
    release.set()
    import time
    for _ in range(100):
        if loaded:
            break
        time.sleep(.01)
    assert loaded == [True] and "Cargando T1 E2…" in mpv.overlays[4] and mpv.overlays[3] is None  # cargando: sigue ella
    new = p.segment
    assert new is not segment
    p._started(new)  # ya hay imagen
    assert mpv.overlays[4] is None and p._card is None
    p.hide_hud()  # la barra que sacó _started no sigue redibujándose en las pruebas de después


def test_the_loading_card_goes_away_if_the_episode_could_not_load():
    p, mpv = series_player(**{"time-pos": 5980.0, "duration": 6000.0})
    p.next_provider = lambda meta: {"label": "T1 E2", "title": "", "play": lambda: False}
    segment = p.segment
    p.tick(segment, 0, False)
    segment.upnext, segment.upnext_requested = p.next_provider(segment.meta), True
    p.tick(segment, 1, False)
    p.press("a")
    import time
    for _ in range(100):
        if mpv.overlays.get(4) is None:
            break
        time.sleep(.01)
    assert mpv.overlays[4] is None and "No pude cargar el siguiente episodio" in (mpv.overlays[3] or "")


def test_the_card_shows_the_episode_still_and_moves_smoothly():
    """El cuadro del episodio a la izquierda (una imagen de mpv encima, con su lugar ya guardado mientras llega) y la cuenta
    atrás redibujada muchas veces por segundo, no una."""
    import io
    import time

    from PIL import Image

    from orbital import player_ui
    p, mpv = series_player(**{"time-pos": 5980.0, "duration": 6000.0, "osd-height": 1080})
    buf = io.BytesIO()
    Image.new("RGB", (480, 270), (200, 40, 40)).save(buf, "PNG")
    p.still_provider = lambda url, width: buf.getvalue()
    info = {"label": "T1 E2", "title": "Diversity Day", "still": "https://episodes.metahub.space/s/1/2/w780.jpg",
            "play": lambda: None}
    segment = p.segment
    p.tick(segment, 0, False)
    segment.upnext, segment.upnext_requested = info, True
    p._still_for(info["still"])
    for _ in range(200):
        if isinstance(p._stills.get((info["still"], 1.0)), tuple):
            break
        time.sleep(.01)
    p.CARD_FRAME = 1 / 30
    frames = []
    real = mpv.command_named
    mpv.command_named = lambda **a: (frames.append(a["data"]) if a["id"] == 4 else None, real(**a))
    segment.upnext_deadline = None
    p._show_card({"kind": "next", "segment": segment})
    segment.upnext_deadline = time.monotonic() + 8
    time.sleep(.5)
    assert len(set(frames)) >= 8  # entra y el anillo corre seguido (antes: un cuadro por segundo)
    added = [c for c in mpv.sent if c[0] == "overlay-add" and c[1] == p.STILL_OVERLAY]
    assert added and added[-1][-3:] == (242, 136, 242 * 4)  # el cuadro, del tamaño de su lugar
    x, y, w, h = player_ui.placed["still"]
    assert (added[-1][2], added[-1][3]) == (round(x), round(y)) and "Siguiente episodio · T1 E2" in frames[-1]
    p._card_anim = None  # que el hilo pare
    p.CARD_FRAME = 0
    p._hide_card()
    assert ("overlay-remove", p.STILL_OVERLAY) in mpv.sent  # se va con su tarjeta


def test_subtitles_rise_over_the_next_episode_card():
    """La tarjeta de «Siguiente episodio» (de 664 a 870 de 1080): los subtítulos suben encima mientras está, la barra no
    los baja hasta ella, y al irse la tarjeta vuelven a su lugar (8 dic 2026)."""
    p, mpv = series_player(**{"time-pos": 5980.0, "duration": 6000.0})
    p.CARD_FRAME = 0
    segment = p.segment
    p.tick(segment, 0, False)
    segment.upnext = {"label": "T1 E2", "title": "Diversity Day", "play": lambda: None}
    p._show_card({"kind": "next", "segment": segment})
    assert mpv.sent[-1] == ("set_property", "sub-pos", p.SUBS_OVER_CARD)
    sent = len(mpv.sent)
    p.show_hud()  # la barra encima de la tarjeta: los subtítulos no bajan a 83
    assert ("set_property", "sub-pos", p.SUBS_OVER_HUD) not in mpv.sent[sent:]
    p._hide_card()  # con la barra todavía a la vista: encima de la barra
    assert [c for c in mpv.sent if c[:2] == ("set_property", "sub-pos")][-1] == ("set_property", "sub-pos", p.SUBS_OVER_HUD)
    p.hide_hud()
    assert [c for c in mpv.sent if c[:2] == ("set_property", "sub-pos")][-1] == ("set_property", "sub-pos", 100)
    p._show_card({"kind": "next", "segment": segment})
    p._hide_card()  # sin barra: abajo, donde estaban
    assert [c for c in mpv.sent if c[:2] == ("set_property", "sub-pos")][-1] == ("set_property", "sub-pos", 100)


def test_b_on_the_card_stays_in_the_credits():
    p, mpv = series_player(**{"time-pos": 5980.0, "duration": 6000.0})
    p.next_provider = lambda meta: {"label": "T1 E2", "title": "", "play": lambda: None}
    segment = p.segment
    p.tick(segment, 0, False)
    segment.upnext, segment.upnext_requested = p.next_provider(segment.meta), True
    p.tick(segment, 1, False)
    p.press("b")
    assert mpv.overlays[4] is None and ("quit",) not in mpv.sent and segment.upnext_dismissed


def test_after_three_episodes_without_touching_anything_it_asks():
    p, mpv = series_player(**{"time-pos": 5980.0, "duration": 6000.0})
    p._quiet_episodes = 2
    p.next_provider = lambda meta: {"label": "T1 E4", "title": "", "play": lambda: None}
    segment = p.segment
    p.tick(segment, 0, False)
    segment.upnext, segment.upnext_requested = p.next_provider(segment.meta), True
    p.tick(segment, 1, False)
    assert "¿Sigues viendo?" in mpv.overlays[4]
    p.press("b")  # un toque: empieza el anillo, no sale (como en todo el reproductor)
    assert ("quit",) not in mpv.sent and "¿Sigues viendo?" in mpv.overlays[4]
    import time
    p._quit_hold = time.monotonic() - 2  # mantenido hasta llenarse
    p.remote._repeats["b"] = 3
    p.press("b")
    assert ("quit",) in mpv.sent


def test_skip_intro_from_chapters():
    chapters = [{"time": 0, "title": "Prologue"}, {"time": 60, "title": "Opening"}, {"time": 150, "title": "Part A"}]
    p, mpv = series_player(**{"time-pos": 65.0, "chapter-list": chapters, "chapter": 1})
    segment = p.segment
    p.tick(segment, 0, False)
    p.tick(segment, 1, False)
    assert "Saltar intro" in mpv.overlays[4]
    p.press("a")
    assert ("seek", 150.0, "absolute") in mpv.sent and mpv.overlays[4] is None
    assert player.chapter_kind("End Credits") == "credits" and player.chapter_kind("Part B") is None


def test_skip_intro_by_voice_without_the_card():
    """«Alexa, salta la intro»: también cuando la tarjeta ya se fue; sin capítulos de intro, None."""
    chapters = [{"time": 0, "title": "Opening"}, {"time": 90, "title": "Part A"}]
    p, mpv = series_player(**{"time-pos": 20.0, "chapter-list": chapters, "chapter": 0})
    p.tick(p.segment, 0, False)
    p._hide_card()
    assert p.skip_intro() == "Saltar intro" and ("seek", 90.0, "absolute") in mpv.sent
    mpv.props["chapter"] = 1
    assert p.skip_intro() is None


def test_panels_subtitle_size_and_more():
    p, mpv = make_player()
    p.sources_provider = lambda meta: [{"id": 3, "label": "1080p · Al instante", "current": True},
                                       {"id": 7, "label": "4K · Torrentio", "current": False}]
    switched = []
    p.on_switch_source = lambda meta, sid, pos: switched.append((sid, pos))
    p.press("x")
    p.press("right")
    p.press("right")  # de «Subtítulos» a «Aa»: Cómo se ven (SI-A / PF-B), en la misma tarjeta
    assert p.menu.column.key == "look" and "Cómo se ven" in mpv.overlays[2]
    assert p.menu.column.chosen["label"] == "Normal"  # empieza en el tamaño puesto
    p.press("right")
    p.press("a")  # Tamaño: Normal -> Grande (se queda en el panel)
    assert p.sub_scale == 1.25 and p.menu is not None and ("set_property", "sub-scale", 1.25) in mpv.sent
    assert [c["current"] for c in p.menu.column.options[0]["cells"]] == [False, False, True, False]
    p.press("down")  # Tiempo (como el iPhone): Antes · A tiempo · Después, de medio segundo
    p.press("left")
    p.press("left")
    assert p.menu.column.chosen["label"] == "Antes"
    p.press("a")  # Antes: −0,5 s (se queda en el panel, en la misma casilla)
    assert p.sub_delay == -0.5 and ("set_property", "sub-delay", -0.5) in mpv.sent and p.menu is not None
    assert p.menu.column.chosen["label"] == "Antes" and p.menu.column.options[1]["cells"][1]["label"] == "−0,5 s"
    p.press("right")
    p.press("a")  # la de en medio vuelve a cero
    assert p.sub_delay == 0.0
    p.press("right")
    p.press("right")  # ya es la última opción: no se sale
    assert p.menu.column.key == "look"
    p.press("y")  # dentro de un panel, X y Y lo cierran (no saltan al otro)
    assert p.menu is None
    p.press("y")  # Y: Versión (y Reproducción)
    assert p.menu.kind == "more" and [c.key for c in p.menu.columns] == ["source", "playback"]
    assert "Versión" in mpv.overlays[2] and "Desde el principio" in mpv.overlays[2]
    p.press("down")
    p.press("a")
    import time
    for _ in range(50):
        if switched:
            break
        time.sleep(.01)
    assert switched == [(7, 600.0)]


def test_source_label_and_binge_group():
    from orbital.catalog import source_label
    src = streams.parse({"name": "Torrentio\n4k DV | HDR", "title": "Movie.2160p\n💾 20 GB 👤 50",
                         "behaviorHints": {"bingeGroup": "torrentio|4k"}}, "Torrentio", "u", 0)
    assert src.binge == "torrentio|4k"
    assert source_label(src) == "4K DV · Torrentio"


def test_credits_from_cinemeta():
    info = {"cast": ["A", "B"], "director": ["D"], "links": [{"name": "W", "category": "Writers"}], "released": "2014-11-05T00:00"}
    got = cinemeta.credits(info)
    assert got["cast"] == ["A", "B"] and got["directors"] == ["D"] and got["writers"] == ["W"]
    assert got["released"] == "2014-11-05"


def test_errors_in_plain_words():
    err = FileNotFoundError(2, "No such file", r"C:\Emus\Eden\eden.exe")
    assert humane_error(err) .startswith("No encuentro eden")
    assert "WinError" not in humane_error(OSError("[WinError 5] Acceso denegado"), "Hades")
    # JT-9 (C5): la TV ya dice «No pude abrir Hades»; el detalle no repite el título: da la causa útil.
    assert "Hades" not in humane_error(OSError("[WinError 5] Acceso denegado"), "Hades")
    assert humane_error(OSError("[WinError 2] x"), "Hades", "Steam") == "Revisa que Steam esté abierto y con tu sesión iniciada."
    assert humane_error(OSError("[Errno 2] x"), "Zelda", "Ryujinx") == "Ryujinx no arrancó. Revisa que siga instalado."


def test_hud_says_only_whats_left_and_forced_subtitles_option():
    from orbital import player_ui
    hud = player_ui.hud_ass(player_ui.Hud("X", position=600, duration=6000))
    assert "−1:30:00" in hud and "termina a las" not in hud
    cmd = player.build_command("mpv.exe", "u", "t", audio="es", subtitles="forced")
    assert "--subs-with-matching-audio=forced" in cmd and "--slang=es,spa,Spanish,es-419" in cmd
    assert "--sid=no" in player.build_command("mpv.exe", "u", "t", subtitles="")


def test_knows_how_it_ended_before_closing():
    p, mpv = series_player(**{"time-pos": 5990.0, "duration": 6000.0})
    p.tick(p.segment, 0, False)
    p.hide_hud()
    p.press("b")
    p._quit_hold, p.remote._repeats["b"] = 0.0, 9  # B mantenido hasta llenarse
    p.press("b")  # sale en los créditos
    assert ("quit",) in mpv.sent and p.last_end == {"title": "Interstellar", "finished": True, "kind": "series", "meta_id": "s"}  # con su IMDb: se ofrece calificarla


def test_the_end_says_which_episode_and_where_you_were():
    """FI-16/17 (24 nov 2026): el aviso al volver dice qué episodio terminaste y cuál sigue, o en qué minuto quedaste."""
    p, mpv = series_player(**{"time-pos": 5990.0, "duration": 6000.0})
    p.segment.meta.update(detail="T2 E7 · Defiant Jazz", next="E8")
    p.segment.position, p.segment.duration = 5990.0, 6000.0
    p._quit()
    assert p.last_end["episode"] == "T2 E7" and p.last_end["next"] == "E8" and "position" not in p.last_end
    p.segment.position = 2400.0  # sin terminar: el minuto y de cuánto
    p._quit()
    assert p.last_end["finished"] is False and (p.last_end["position"], p.last_end["duration"]) == (2400, 6000)


def test_more_lists_the_season_and_restarts():
    p, mpv = series_player(**{"time-pos": 600.0, "duration": 1300.0})
    jumped = []
    p.episodes_provider = lambda meta: [{"id": "s:1:1", "label": "E1 · Pilot", "current": True},
                                        {"id": "s:1:2", "label": "E2 · Diversity Day", "current": False}]
    p.on_play_episode = lambda meta, vid: jumped.append(vid)
    p.press("y")
    assert [c.key for c in p.menu.columns] == ["episodes", "playback"] and p.menu.index == 0
    assert "Viendo" in mpv.overlays[2]
    p.press("down")
    p.press("a")
    import time
    for _ in range(50):
        if jumped:
            break
        time.sleep(.01)
    assert jumped == ["s:1:2"] and p.menu is None
    p.press("y")
    p.press("right")
    p.press("a")  # Desde el principio
    assert ("seek", 0, "absolute") in mpv.sent


def test_episodes_mark_the_next_one_and_lb_rb_change_season():
    p, mpv = series_player(**{"time-pos": 600.0, "duration": 1300.0})
    p.current.meta["video_id"] = "s:1:2"
    p.episodes_provider = lambda meta: [
        {"id": "s:1:1", "label": "E1 · Pilot", "season": 1},
        {"id": "s:1:2", "label": "E2 · Diversity Day", "season": 1, "current": True},
        {"id": "s:2:1", "label": "E1 · The Dundies", "season": 2, "next": True},
        {"id": "s:2:2", "label": "E2 · Sexual Harassment", "season": 2}]
    p.press("y")
    _wait_for(lambda: p.menu is not None)
    column = p.menu.find("episodes")
    assert "Episodios · T1" in mpv.overlays[2] and "Viendo" in mpv.overlays[2]
    assert [o["label"] for o in column.options] == ["E1 · Pilot", "E2 · Diversity Day"] and column.index == 1
    assert "Temporada" in mpv.overlays[2]  # la pista LB RB «Temporada»
    p.press("rb")
    assert "Episodios · T2" in mpv.overlays[2] and "Siguiente" in mpv.overlays[2]
    assert column.options[0]["hint"] == "Siguiente" and column.options[0]["accent"]
    p.press("rb")  # no hay T3: se queda
    assert "Episodios · T2" in mpv.overlays[2]
    p.press("lb")
    assert "Episodios · T1" in mpv.overlays[2] and column.index == 1  # de vuelta, en el que ves


def test_episodes_change_season_with_the_finger():
    from orbital import player_ui

    p, mpv = series_player(**{"time-pos": 600.0, "duration": 1300.0})
    p.episodes_provider = lambda meta: [{"id": "s:1:1", "label": "E1 · Pilot", "season": 1, "current": True},
                                        {"id": "s:2:1", "label": "E1 · The Dundies", "season": 2, "next": True}]
    player_ui.set_touch(True)
    try:
        p.open_more()  # el botón «Episodios y versión» (press("y") volvería a los glifos del mando)
        later = next(t for t in player_ui.targets["panel"] if t[4] == "rb")
        p.tap(later[0] + 5, later[1] + 5)
        assert "Episodios · T2" in mpv.overlays[2]
    finally:
        player_ui.set_touch(False)


def _wait_for(ok, seconds: float = 1.0) -> None:
    import time
    end = time.monotonic() + seconds
    while not ok() and time.monotonic() < end:
        time.sleep(.01)


def test_player_ui_pieces():
    from orbital import player_ui as ui
    assert ui.seek_label(10) == "+10 s" and ui.seek_label(-60) == "−1 min" and ui.seek_label(30) == "+30 s"
    assert ui.wrap("uno dos tres cuatro", 30, 10_000, 1) == ["uno dos tres cuatro"]
    assert ui.wrap("palabra " * 40, 26, 300, 2)[-1].endswith("…")
    assert ui.fit("Un título larguísimo de verdad", 24, 120).endswith("…")
    hud = ui.Hud("X", position=2000, duration=6000, chapters=[0, 1800, 4000], chapter_titles=["Intro", "Chapter 2", "El final"])
    assert ui.chapter_at(hud) == "Capítulo 2"  # nombre genérico: solo el número
    assert ui.ring(0, 0, 10, 2, 0, ui.TEXT) == "" and "m " in ui.ring(0, 0, 10, 2, .5, ui.TEXT)
    assert "EN PAUSA" not in ui.hud_ass(ui.Hud("X", paused=True)) and "Seguir viendo" in ui.hud_ass(ui.Hud("X", paused=True))



def test_player_versions_are_language_and_quality_like_the_ficha():
    """Y › Versión: una fila por idioma y calidad (la mejor de cada una), tu idioma primero y la puesta marcada en su
    casilla; antes era la lista entera de fuentes (40+, casi iguales). Sin grabaciones de cine."""
    from types import SimpleNamespace

    from orbital import watch

    def src(i, langs, res="1080p", tags=()):
        s = streams.Source(index=i, addon="Torrentio", stream={}, transport_url="")
        s.audio_langs, s.resolution, s.cached, s.tags = langs, res, True, list(tags)
        s.languages = list(langs)
        return s

    found = [src(i, {"en": "original"}) for i in range(15)] + [src(15, {"en": "original"}, "4K"),
             src(20, {"es-419": "name"}), src(21, {"es-419": "name", "en": "name"}, "720p"), src(30, {"es-419": "name"}, "SD", ["CAM"])]
    fake = SimpleNamespace(asked_language=lambda meta: (streams.Preferences(audio="es", spanish="es-419"), "es"),
                           stream_sources=lambda kind, video, prefs: found, rd=SimpleNamespace(refused=lambda: set()))
    grid = watch.Watch._player_sources(fake, {"kind": "series", "meta_id": "tt1", "video_id": "tt1:1:1", "source": 14})
    assert [(r["label"], [c["label"] for c in r["cells"]]) for r in grid] == [("Latino", ["1080p", "720p"]),
                                                                           ("Inglés", ["4K", "1080p", "720p"])]
    assert [c["id"] for r in grid for c in r["cells"]] == [20, 21, 15, 0, 21]
    assert [(r["label"], c["label"]) for r in grid for c in r["cells"] if c["current"]] == [("Inglés", "1080p")]  # la 14 es de esa casilla
    assert grid[0]["cells"][0]["hint"] == "Al instante"
    # La lista de siempre (version_rows) sale de la misma cuadrícula.
    flat = watch.version_rows(found, streams.Preferences(audio="es", spanish="es-419"), 14)
    assert [o["label"] for o in flat] == ["Latino · 1080p", "Latino · 720p", "Inglés · 4K", "Inglés · 1080p", "Inglés · 720p"]


def test_player_version_grid_moves_by_language_and_quality():
    """Y › Versión en el reproductor, como la ficha: ↑ ↓ idioma, ◀ ▶ calidad (del borde, a la columna de al lado) y A
    cambia a esa casilla. Abre en la que ves."""
    import time
    p, mpv = series_player()
    grid = [{"label": "Latino", "cells": [{"id": 20, "label": "1080p", "hint": "Al instante", "size": "2.1 GB", "doubt": "", "current": False},
                                          {"id": 21, "label": "720p", "hint": "Hay que bajarla", "size": "", "doubt": "", "current": False}]},
            {"label": "Inglés", "cells": [{"id": 15, "label": "4K", "hint": "Al instante", "size": "", "doubt": "", "current": False},
                                          {"id": 0, "label": "1080p", "hint": "Al instante", "size": "", "doubt": "", "current": True}]}]
    p.sources_provider = lambda meta: grid
    p.episodes_provider = None
    switched = []
    p.on_switch_source = lambda meta, sid, pos: switched.append(sid)
    p.open_more()
    column = p.menu.find("source")
    assert column is not None and column.grid and (column.index, column.cell) == (1, 1)  # la que ves
    assert "Inglés · 1080p" in mpv.overlays[2] and "la que ves" in mpv.overlays[2]
    p.menu.col = p.menu.columns.index(column)
    p.press("left")
    assert column.cell == 0  # ◀: 4K
    p.press("up")
    assert column.index == 0 and column.chosen["id"] == 20  # ↑: Latino, en la misma calidad (la primera)
    p.press("right")
    p.press("right")  # ya era la última calidad de Latino: a Reproducción
    assert p.menu.column.key == "playback"
    p.press("left")  # de vuelta a la cuadrícula, en Latino · 720p
    p.press("a")
    deadline = time.monotonic() + 2
    while not switched and time.monotonic() < deadline:
        time.sleep(.01)
    assert switched == [21] and p.menu is None


def test_a_chosen_version_that_does_not_open_goes_back_to_the_one_playing():
    """Cambiar de versión a mano: si la elegida no abre, de vuelta a la que estabas viendo, en el mismo segundo (antes
    brincaba a otra fuente que no habías elegido). Y pasados 10 min (la lista caducó) se busca otra vez en vez de fallar."""
    from types import SimpleNamespace

    from orbital import watch

    def src(i):
        return streams.Source(index=i, addon="Torrentio", stream={"url": f"http://rd/{i}"}, transport_url="")

    found = {i: src(i) for i in (1, 2, 3)}
    loaded = []
    fake = SimpleNamespace(
        language_for=lambda meta_id: (streams.Preferences(), "es"),
        asked_language=lambda meta: (streams.Preferences(), "es"),
        streams=SimpleNamespace(get=lambda kind, video, prefs, index: None),  # la lista ya caducó
        stream_sources=lambda kind, video, prefs: list(found.values()),
        _load_in_player=lambda *a, **k: loaded.append((a[4].index, k)) or True,
        _remember_language=lambda *a: None, state=SimpleNamespace(set_pref=lambda *a: None))
    fake._source_by_index = lambda meta, index, prefs: watch.Watch._source_by_index(fake, meta, index, prefs)
    meta = {"kind": "movie", "meta_id": "tt1", "video_id": "tt1", "title": "Peli", "source": 1}
    assert watch.Watch._switch_source(fake, meta, 2, 600.0) is True
    assert loaded[-1][0] == 2 and loaded[-1][1]["back_to"] == 1 and loaded[-1][1]["start"] == 600.0
    failed = {**meta, "source": 2, "back_to": 1, "tried": [2]}
    assert watch.Watch._source_failed(fake, failed, 610.0, True) is True
    assert loaded[-1][0] == 1 and loaded[-1][1]["start"] == 610.0
    assert "sigues con la de antes" in loaded[-1][1]["message"]


def _wait_for(cond):
    import time
    for _ in range(100):
        if cond():
            return
        time.sleep(.01)


def test_more_panel_offers_the_iphone_only_when_one_is_connected():
    p, _ = series_player()
    p.on_send_iphone = lambda meta, action, position=None: "ok"
    labels = lambda: [o["label"] for c in p.menu.columns for o in c.options]  # noqa: E731
    p.open_more()  # sin iPhone conectado: nada del iPhone
    assert [c.key for c in p.menu.columns] == ["playback"] and labels() == ["Desde el principio"]
    p.iphone_provider = lambda: False
    p.open_more()
    assert not any("iPhone" in label for label in labels())
    p.iphone_provider = lambda: True
    p.open_more()
    # Dentro de Reproducción (como cuarta columna todo se cortaba).
    assert [c.key for c in p.menu.columns] == ["playback"]
    assert labels() == ["Desde el principio", "Seguir en el iPhone", "Enviar al iPhone", "Descargar en el iPhone"]


def test_more_panel_has_no_iphone_for_live_tv():
    p, _ = series_player()
    p.current.meta = {"kind": "tv", "live": True, "title": "Canal"}
    p.iphone_provider, p.on_send_iphone = (lambda: True), (lambda meta, action, position=None: "ok")
    p.open_more()
    assert not any("iPhone" in o["label"] for c in p.menu.columns for o in c.options)


def test_choosing_an_iphone_option_sends_the_episode_in_progress_and_says_so():
    p, mpv = series_player()
    sent = []
    p.iphone_provider = lambda: True
    p.on_send_iphone = lambda meta, action, position=None: sent.append((meta["video_id"], action)) or "Enviado al iPhone: listo"
    p.open_more()
    p.press("down")
    p.press("down")
    p.press("down")
    p.press("a")  # Reproducción › Descargar en el iPhone
    _wait_for(lambda: sent)
    assert sent == [("s:1:1", "download")] and p.menu is None
    _wait_for(lambda: "Enviado al iPhone" in str(mpv.overlays.get(p.TOAST)))
    assert "Enviado al iPhone" in str(mpv.overlays.get(p.TOAST))


def test_an_iphone_without_connection_says_it_in_words_not_with_an_error():
    p, mpv = series_player()
    p.iphone_provider = lambda: True

    def refuse(meta, action, position=None):
        raise ValueError("Conecta tu iPhone en Ajustes › Cuentas")

    p.on_send_iphone = refuse
    p.open_more()
    p.press("down")
    p.press("down")
    p.press("a")  # Reproducción › Enviar al iPhone
    _wait_for(lambda: "Conecta tu iPhone" in str(mpv.overlays.get(p.TOAST)))
    assert "Conecta tu iPhone" in str(mpv.overlays.get(p.TOAST))



def test_the_quit_ring_fills_smoothly_on_its_own_clock():
    """El anillo de «Salir» se redibuja solo (a 30 cuadros por segundo), no solo con cada repetición de B; al soltar
    se va y no sale."""
    import time
    p, mpv = make_player()
    drawn = []
    original = p._overlay
    p._overlay = lambda layer, ass: (drawn.append((layer, ass)) if layer == p.HOLD else None, original(layer, ass))[1]
    p.press("b")
    time.sleep(p.HOLD_SHOW_AFTER + .3)  # un toque no lo enseña; mantenido, sí
    rings = [a for layer, a in drawn if a]
    assert len(rings) >= 5  # varios cuadros sin que llegue otra repetición de B
    p.press("b-up")
    time.sleep(.1)
    assert mpv.overlays[6] is None and ("quit",) not in mpv.sent


def test_iphone_remote_in_the_player():
    """El control del iPhone con el video al frente: A pausa, ← → buscan y B sale sin mantener (primero quita lo que haya)."""
    p, mpv = make_player()
    p.phone_button("select")
    assert ("set_property", "pause", True) in mpv.sent
    p.phone_button("back")  # en pausa, con la barra: sale (en el teléfono no hay «mantener B»)
    assert ("quit",) in mpv.sent


def test_the_time_is_said_in_12_hours():
    from datetime import datetime

    from orbital.text import clock
    assert clock(datetime(2026, 10, 16, 23, 40)) == "11:40 p. m."
    assert clock(datetime(2026, 10, 16, 0, 5)) == "12:05 a. m."
    assert clock(datetime(2026, 10, 16, 9, 0)) == "9:00 a. m."




def test_a_30_second_filler_is_a_failed_source_not_the_end_of_the_episode():
    """Real-Debrid manda un video de ~30 s cuando aún no lo tiene: antes se veía, «terminaba» y saltaba al siguiente episodio.
    Ahora es una versión que falló: se prueba otra desde donde ibas."""
    p, mpv = series_player(**{"time-pos": 1.0, "duration": 30.0})
    tried = []
    p.on_failed = lambda meta, pos, alive: tried.append((pos, alive)) or True
    p.next_provider = lambda meta: {"label": "T2 E1", "title": "", "play": lambda: tried.append("siguiente")}
    segment = p.segment
    segment.start = 1594.0
    p.tick(segment, segment.loaded + 5, False)
    assert tried == [(1594.0, True)] and "Esa versión todavía no está en la nube" in mpv.overlays[3]
    p.hide_hud()


def test_next_episode_not_in_real_debrid_offers_to_request_it_instead_of_counting_down():
    """RD-4: el siguiente no arranca al instante. La tarjeta lo dice, A lo pide a Real-Debrid y te quedas en los créditos; al
    final sale (antes contaba hasta 0 y cargaba el video de aviso de 30 s)."""
    import time
    p, mpv = series_player(**{"time-pos": 5980.0, "duration": 6000.0})
    asked, played = [], []
    p.next_provider = lambda meta: {"label": "T2 E1", "title": "", "ready": False, "request": lambda: asked.append(1),
                                    "play": lambda: played.append(1)}
    segment = p.segment
    p.tick(segment, 0, False)
    segment.upnext, segment.upnext_requested = p.next_provider(segment.meta), True
    p.tick(segment, 1, False)
    card = mpv.overlays[4]
    assert "Todavía no está en la nube" in card and "Pedir a la nube" in card and segment.upnext_deadline is None
    p.press("a")
    for _ in range(100):
        if asked:
            break
        time.sleep(.01)
    assert asked == [1] and mpv.overlays[4] is None and not played
    p._at_end(segment)
    assert not played and ("quit",) in mpv.sent

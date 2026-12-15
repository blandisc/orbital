"""Buscar más subtítulos (28 nov 2026, fases 1–3): la lista completa para el iPhone, «Este no quedó», «Ajustar tiempo», el
mejor al empezar y los idiomas con variantes (es-419, spa, es-MX)."""

from fastapi.testclient import TestClient
from test_companion import _play_movie
from test_player import FakeMpv

from orbital import companion, player
from orbital.library import subtitles as subtitle_lib
from orbital.player_subs_more import candidate_id, missing_notice
from orbital.server import create_app, create_public_app

TRACKS = [
    {"id": 1, "type": "video"},
    {"id": 1, "type": "audio", "lang": "eng", "selected": True},
    {"id": 1, "type": "sub", "lang": "eng", "selected": True},
    {"id": 2, "type": "sub", "lang": "spa", "forced": True},
]
MINE = "Dune.2021.1080p.WEB-DL.DDP5.1-NTb"
OPTIONS = [
    {"url": "https://s/1", "lang": "spa", "release": "Dune.2021.BluRay-SPARKS", "downloads": 900},
    {"url": "https://s/2", "lang": "es-419", "release": "Dune.2021.WEB-DL-NTb", "downloads": 10},
    {"url": "https://s/3", "lang": "es-MX", "release": "Dune.2021.WEBRip-XYZ", "downloads": 5000, "exact": True},
    {"url": "https://s/4", "lang": "es", "release": "Dune.2021.BluRay.SDH-AAA", "downloads": 99999},
    {"url": "https://s/5", "lang": "eng", "release": "Dune.2021.WEB-DL-NTb", "downloads": 50},
    {"url": "https://s/6", "lang": "Spanish", "release": "Dune forced", "downloads": 1},
    {"url": "https://s/7", "lang": "spa", "release": "otra", "downloads": 3},
]


def make(options=OPTIONS, tracks=TRACKS, lang="es"):
    mpv = FakeMpv({"track-list": [dict(t) for t in tracks]})
    p = player.OrbitalPlayer(mpv=mpv)
    p.current = player.Playback("Dune", None, 0, {"meta_id": "tt1", "video_id": "tt1", "release": MINE})
    p.background = lambda work: work()
    p.auto_sync = lambda path: None
    p._subs_lang = lang
    searched = []
    p.subtitle_search = lambda meta, url: searched.append(1) or [dict(o) for o in options]
    fetched = []

    def fetch(url):
        fetched.append(url)
        return f"C:/tmp/{url.rsplit('/', 1)[1]}.srt"

    p.fetch_subtitle = fetch
    bad: list[str] = []
    p.bad_subtitles = lambda meta: list(bad)
    p.on_bad_subtitle = lambda meta, key: bad.append(key)
    return p, mpv, fetched, searched, bad


# --- idiomas y orden ------------------------------------------------------------------------------------------------------
def test_language_variants_are_the_same_language():
    for raw in ("es", "spa", "es-419", "es-MX", "es_ES", "Spanish", "latino", "spn", "ea"):
        assert subtitle_lib.same_language(raw, "es"), raw
        assert subtitle_lib.same_language("es", raw), raw
    assert not subtitle_lib.same_language("en", "es") and not subtitle_lib.same_language(None, "es")


def test_ranked_keeps_every_spanish_variant_and_puts_the_exact_copy_first():
    got = [o["url"] for o in subtitle_lib.ranked([dict(o) for o in OPTIONS], "es", MINE)]
    # exacta (huella) · hecho para tu copia (grupo y fuente) · los más bajados; sin sordos ni forzados.
    assert got == ["https://s/3", "https://s/2", "https://s/1", "https://s/7"]


def test_ranked_all_drops_nothing_and_marks_the_rest_as_more():
    got = subtitle_lib.ranked_all([dict(o) for o in OPTIONS], "es", MINE, {"https://s/7"})
    assert len(got) == len(OPTIONS)
    main = [o["url"] for o in got if not o["more"]]
    more = [o["url"] for o in got if o["more"]]
    assert main == ["https://s/3", "https://s/2", "https://s/1"]
    assert more[-1] == "https://s/5"  # otro idioma, al final
    assert set(more) == {"https://s/4", "https://s/6", "https://s/7", "https://s/5"}
    assert subtitle_lib.kinds({"release": "x SDH"}) == (True, False)
    assert subtitle_lib.kinds({"release": "Dune forced"}) == (False, True)
    assert subtitle_lib.kinds({"hearing_impaired": True}) == (True, False)


def test_auto_pick_is_exact_then_release_then_downloads_with_three_fallbacks():
    best, rest = subtitle_lib.auto_pick([dict(o) for o in OPTIONS], "es", MINE)
    assert best["url"] == "https://s/3" and [o["url"] for o in rest] == ["https://s/2", "https://s/1", "https://s/7"]
    best, rest = subtitle_lib.auto_pick([dict(o) for o in OPTIONS], "es", MINE, {"https://s/3"})
    assert best["url"] == "https://s/2"
    assert subtitle_lib.auto_pick([dict(o) for o in OPTIONS if o["lang"] == "eng"], "es", MINE) == (None, [])


def test_missing_notice_says_which_language_there_is():
    assert missing_notice(["en", "fr"], "es", False) == "No hay en español; hay en inglés"
    assert missing_notice(["fr"], "es", False) == "No hay en español; hay en francés"
    assert missing_notice([], "es", True) == "Sin internet: solo los subtítulos del video"
    assert missing_notice([], "es", False) == "No encontré subtítulos en español"


def test_finder_subtitles_take_spanish_variants(monkeypatch):
    from orbital.library import addons
    from orbital.library.streams import finder as finder_mod
    subs = [{"url": "https://a/1", "lang": "es-419"}, {"url": "https://a/2", "lang": "spa"},
            {"url": "https://a/3", "lang": "es-MX"}, {"url": "https://a/4", "lang": "eng"}]
    monkeypatch.setattr(addons, "fetch_json", lambda url, timeout: {"subtitles": subs})
    finder = finder_mod.StreamFinder.__new__(finder_mod.StreamFinder)
    finder.timeout = 1
    finder.addons = list
    finder.internet_subtitles = lambda: True
    assert finder.subtitles("movie", "tt1", "es") == ["https://a/1", "https://a/2", "https://a/3"]


# --- la lista para el iPhone ----------------------------------------------------------------------------------------------
def test_choices_list_video_and_internet_with_more_and_flags():
    p, _, fetched, searched, _ = make()
    got = p.subtitle_choices()
    assert got["language"] == "es" and got["language_name"] and got["notice"] is None and got["selected"] == "t:1"
    ids = [c["id"] for c in got["candidates"]]
    main = [c for c in got["candidates"] if not c["more"]]
    assert [c["id"] for c in main] == [candidate_id(u) for u in ("https://s/3", "https://s/2", "https://s/1", "https://s/7")]
    assert main[0]["exact"] and main[0]["badge"] == "Coincide con tu copia" and main[0]["downloads"] == 5000
    assert main[1]["badge"] == "Hecho para tu copia" and main[1]["release"] == "Dune.2021.WEB-DL-NTb"
    sdh = next(c for c in got["candidates"] if c["id"] == candidate_id("https://s/4"))
    assert sdh["sdh"] and sdh["more"]
    forced_track = next(c for c in got["candidates"] if c["id"] == "t:2")
    assert forced_track["forced"] and forced_track["more"] and forced_track["origin"] == "video"
    assert len(ids) == len(set(ids)) == 2 + len(OPTIONS)
    assert not fetched  # buscar no gasta cuota
    p.subtitle_choices()
    assert len(searched) == 1  # una búsqueda por video


def test_apply_downloads_only_the_chosen_one_and_remembers():
    p, mpv, fetched, _, _ = make()
    kept, langs = [], []
    p.on_sub_kept = kept.append
    p.on_language = lambda meta, kind, code: langs.append((kind, code))
    p._set_sub_delay(1.5)
    p.apply_subtitle_choice(candidate_id("https://s/2"))
    assert fetched == ["https://s/2"]
    assert ("sub-add", "C:/tmp/2.srt", "select", "Español", "es") in mpv.sent or any(
        s[:3] == ("sub-add", "C:/tmp/2.srt", "select") for s in mpv.sent)
    assert p.sub_delay == 0.0 and kept and langs == [("subtitles", "es")]
    p.apply_subtitle_choice("t:2")
    assert ("set_property", "sid", 2) in mpv.sent and fetched == ["https://s/2"]
    p.apply_subtitle_choice("no")
    assert ("set_property", "sid", "no") in mpv.sent
    try:
        p.apply_subtitle_choice("u:nada")
    except ValueError as exc:
        assert "ya no está" in str(exc)
    else:
        raise AssertionError("un id que no existe")


def test_reject_remembers_the_bad_one_and_puts_the_next():
    tracks = [{"id": 1, "type": "audio", "lang": "eng", "selected": True},
              {"id": 7, "type": "sub", "lang": "spa", "external": True, "external-filename": "C:/tmp/3.srt", "selected": True}]
    p, mpv, fetched, _, bad = make(tracks=tracks)
    p._sub_urls["C:/tmp/3.srt"] = "https://s/3"
    assert p.subtitle_choices()["selected"] == candidate_id("https://s/3")
    got = p.reject_subtitle()
    assert bad == ["https://s/3"] and fetched == ["https://s/2"]  # el siguiente: hecho para tu copia
    bad_one = next(c for c in got["candidates"] if c["id"] == candidate_id("https://s/3"))
    assert bad_one["bad"] and bad_one["more"]
    # Al volver a abrirlo, el que no quedó ya no sale primero (ni al empezar).
    q, *_ = make()
    q.bad_subtitles = lambda meta: list(bad)
    assert [c for c in q.subtitle_choices()["candidates"] if not c["more"]][0]["id"] == candidate_id("https://s/2")


def test_reject_without_a_subtitle_is_a_reason_in_words():
    p, *_ = make(tracks=[{"id": 1, "type": "audio", "lang": "eng", "selected": True}])
    try:
        p.reject_subtitle()
    except ValueError as exc:
        assert str(exc) == "No hay subtítulos puestos"
    else:
        raise AssertionError


# --- Ajustar tiempo ----------------------------------------------------------------------------------------------------------
def test_delay_moves_half_a_second_and_is_remembered():
    p, mpv, *_ = make()
    kept = []
    p.on_sub_kept = kept.append
    assert p.nudge_subtitle_delay(.5) == {"delay": .5, "delay_label": "0,5 s después"}
    assert p.nudge_subtitle_delay(-.5)["delay"] == 0.0
    assert p.nudge_subtitle_delay(-.5)["delay_label"] == "0,5 s antes"
    assert ("set_property", "sub-delay", -.5) in mpv.sent and p._keep_delay and len(kept) == 3
    assert p.current_subtitle()["delay"] == -.5  # se guarda con los subtítulos de este título («Continuar»)
    assert p.nudge_subtitle_delay(0)["delay"] == 0.0
    for _ in range(80):
        p.nudge_subtitle_delay(.5)
    assert p.sub_delay == 30.0


def test_tv_panel_has_the_iphone_names():
    p, mpv, *_ = make()
    p._fallback_subs = list
    p.open_tracks("sub")
    labels = [o["label"] for o in p.menu.find("sub").options]
    assert labels[0] == "Buscar más subtítulos" and "Este no quedó" in labels
    look = p.menu.find("look")  # «Cómo se ven» (PF-B): Tamaño, Tiempo y (RP-1 c) «Acomodar solo», los nombres del iPhone
    assert player.player_ui.TAB_NAMES["look"] == "Cómo se ven"
    assert [r["label"] for r in look.options] == ["Tamaño", "Tiempo", "Acomodar solo"]
    p.menu.col = p.menu.columns.index(look)
    look.index, look.cell = 1, 2  # Tiempo › «Después»
    p.press("a")
    assert p.sub_delay == .5


def test_tv_panel_reject_row_puts_the_next():
    tracks = [{"id": 1, "type": "audio", "lang": "eng", "selected": True},
              {"id": 7, "type": "sub", "lang": "spa", "external": True, "external-filename": "C:/tmp/3.srt", "selected": True}]
    p, mpv, fetched, _, bad = make(tracks=tracks)
    p._sub_urls["C:/tmp/3.srt"] = "https://s/3"
    p._fallback_subs = list
    p.open_tracks("sub")
    column = p.menu.find("sub")
    column.index = next(i for i, o in enumerate(column.options) if o["label"] == "Este no quedó")
    p.press("a")
    assert bad == ["https://s/3"] and fetched == ["https://s/2"] and p.menu is None


# --- el mejor al empezar ----------------------------------------------------------------------------------------------------
def test_auto_pick_at_start_puts_the_best_and_falls_back_if_it_does_not_download():
    p, mpv, fetched, _, _ = make(tracks=[{"id": 1, "type": "audio", "lang": "eng", "selected": True}])
    real = p.fetch_subtitle

    def flaky(url):
        if url == "https://s/3":
            raise OSError("no bajó")
        return real(url)

    p.fetch_subtitle = flaky
    p._ensure_subtitles("es", lambda: ["https://addon/1"])
    assert any(s[:2] == ("sub-add", "C:/tmp/2.srt") for s in mpv.sent)  # el de respaldo
    got = p.subtitle_choices()
    assert got["fallbacks"] == [candidate_id(u) for u in ("https://s/2", "https://s/1", "https://s/7")]
    assert got["notice"] is None


def test_auto_pick_says_when_there_is_nothing_in_your_language():
    p, mpv, fetched, _, _ = make(options=[o for o in OPTIONS if o["lang"] == "eng"],
                                 tracks=[{"id": 1, "type": "audio", "lang": "fre", "selected": True}])
    p._ensure_subtitles("es", list)
    assert not fetched and p.subtitle_notice() == "No hay en español; hay en inglés"
    assert p.subtitle_choices()["notice"] == "No hay en español; hay en inglés"
    p._fallback_subs = list
    p.open_tracks("sub")
    assert "No hay en español; hay en inglés" in [o["label"] for o in p.menu.find("sub").options]


# --- la API --------------------------------------------------------------------------------------------------------------------
def _public(library):
    main = create_app(library.config, library)
    return TestClient(create_public_app(library.config, main), base_url="https://legion.ts.net", client=("127.0.0.1", 2))


def test_subtitle_routes_need_something_playing_and_the_key(library):
    public = _public(library)
    assert public.get("/api/companion/subtitles").status_code == 401
    got = public.get("/api/companion/subtitles", headers={"Authorization": "Bearer secreto"})
    assert got.status_code == 409 and got.json()["detail"]
    got = public.post("/api/companion/subtitles", json={"action": "nada"}, headers={"Authorization": "Bearer secreto"})
    assert got.status_code == 409
    assert "subtitle_choices" in companion.CAPABILITIES


def test_subtitle_routes_list_apply_reject_and_delay(library):
    p, mpv = _play_movie(library)
    mpv.props["track-list"] = [dict(t) for t in TRACKS]
    p._subs_lang = "es"
    p.subtitle_search = lambda meta, url: [dict(o) for o in OPTIONS]
    p.fetch_subtitle = lambda url: f"C:/tmp/{url.rsplit('/', 1)[1]}.srt"
    p.auto_sync = lambda path: None
    public, auth = _public(library), {"Authorization": "Bearer secreto"}
    got = public.get("/api/companion/subtitles", headers=auth).json()
    assert got["candidates"][0]["id"] == candidate_id("https://s/3")
    got = public.post("/api/companion/subtitles", json={"action": "apply", "id": candidate_id("https://s/2")}, headers=auth)
    assert got.status_code == 200 and any(s[:2] == ("sub-add", "C:/tmp/2.srt") for s in mpv.sent)
    got = public.post("/api/companion/subtitles", json={"action": "delay", "delta": .5}, headers=auth).json()
    assert got["delay"] == .5 and got["delay_label"] == "0,5 s después"
    got = public.post("/api/companion/subtitles", json={"action": "apply"}, headers=auth)
    assert got.status_code == 409 and got.json()["detail"] == "Falta cuál subtítulo"
    got = public.post("/api/companion/subtitles", json={"action": "reject"}, headers=auth)
    assert got.status_code == 200  # la pista 1 (inglés, del video) no quedó: se pone la mejor en español
    assert library.watch.state.prefs("stremio:tt1").get("sub_bad") == ["t:en:"]

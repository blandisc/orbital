"""«Conectar iPhone»: el QR con la dirección del túnel y el token, y lo que el iPhone se lleva de la consola."""

from types import SimpleNamespace
from urllib.parse import parse_qs, urlsplit

import pytest
from fastapi.testclient import TestClient
from test_player import FakeMpv

from orbital import companion
from orbital import player as player_mod
from orbital.server import create_app, create_public_app


def config(token="secreto", ephemeral=False):
    return SimpleNamespace(server=SimpleNamespace(token=token, token_is_ephemeral=ephemeral))


def test_pair_link_carries_the_tunnel_and_a_code_never_the_token():
    info = companion.pair_info(config(), tailscale_url=lambda: "https://legion.tail1.ts.net", code="CODIGO", funnel_on=lambda: True)
    assert info["ready"] and info["host"] == "legion.tail1.ts.net"
    link = urlsplit(info["link"])
    assert (link.scheme, link.netloc) == ("orbital-ios", "pair")
    assert parse_qs(link.query) == {"v": ["2"], "u": ["https://legion.tail1.ts.net"], "c": ["CODIGO"]}  # K1-A


def test_pair_explains_what_is_missing():
    # TEC-3: Alexa ya no hace falta; el túnel sí, y abierto a internet (Funnel).
    assert companion.pair_info(config(ephemeral=True), tailscale_url=lambda: "https://x", funnel_on=lambda: True)["ready"]
    assert "Tailscale" in companion.pair_info(config(), tailscale_url=lambda: None)["reason"]
    assert "funnel --bg" in companion.pair_info(config(), tailscale_url=lambda: "https://x", funnel_on=lambda: False)["reason"]


def test_qr_is_an_svg_with_modules():
    svg = companion.qr_svg("orbital-ios://pair?u=https%3A%2F%2Fa&t=b")
    assert svg.startswith("<svg") and "<path" in svg and svg.count("h1v1h-1z") > 100


def test_qr_route_is_local_and_the_json_never_has_the_token(library, monkeypatch):
    library.config.server.token, library.config.server.token_is_ephemeral = "secreto", False
    monkeypatch.setattr(companion.alexa_setup, "tailscale_url", lambda: "https://legion.tail1.ts.net")
    main = create_app(library.config, library)
    with TestClient(main, base_url="http://127.0.0.1:8710", client=("127.0.0.1", 1)) as c:
        info = c.get("/api/companion/pair").json()
        assert info["ready"] and "secreto" not in str(info)
        svg = c.get("/api/companion/pair.svg")
        assert svg.headers["content-type"].startswith("image/svg+xml")
    # El QR no existe por el túnel: solo en la consola.
    with TestClient(create_public_app(library.config, main), client=("127.0.0.1", 2)) as c:
        assert c.get("/api/companion/pair.svg", headers={"Authorization": "Bearer secreto"}).status_code == 404


# --- «Viendo en la TV» (la tarjeta del iPhone) ------------------------------------------------

def _proc():
    return type("Proc", (), {"poll": lambda self: None, "wait": lambda self, timeout=None: None})()


def _play_movie(library):
    mpv = FakeMpv({"pause": False, "time-pos": 100.0, "duration": 6000.0, "mute": False})
    p = library.watch.player
    p.mpv = mpv
    p.current = player_mod.Playback("Interstellar", _proc(), 0, {})
    meta = {"kind": "movie", "meta_id": "tt1", "video_id": "tt1", "title": "Interstellar",
            "poster": "https://img/x.jpg", "detail": ""}
    p.segment = player_mod.Segment(meta, "Interstellar", "http://a", position=100.0, duration=6000.0, playing=True)
    library.launcher.track("media:player", "Interstellar", object(), runner="Reproductor")
    return p, mpv


def _play_episode(library):
    mpv = FakeMpv({"pause": False, "time-pos": 50.0, "duration": 1200.0, "mute": False})
    p = library.watch.player
    p.mpv = mpv
    p.current = player_mod.Playback("The Office", _proc(), 0, {})
    meta = {"kind": "series", "meta_id": "s1", "video_id": "s1:1:1", "title": "The Office",
            "detail": "T1 E1 · Pilot", "poster": None}
    p.segment = player_mod.Segment(meta, "The Office", "http://a", position=50.0, duration=1200.0, playing=True)
    library.launcher.track("media:player", "The Office", object(), runner="Reproductor")
    return p, mpv


def _play_channel(library):
    mpv = FakeMpv({"mute": False})
    p = library.watch.player
    p.mpv = mpv
    p.current = player_mod.Playback("Canal 2", _proc(), 0, {})
    meta = {"kind": "tv", "live": True, "channel_id": "c2", "title": "Canal 2", "number": 2,
            "category": "Noticias", "list": "todos"}
    p.segment = player_mod.Segment(meta, "Canal 2", "http://tv", live=True, playing=True)
    library.launcher.track("media:player", "Canal 2", object(), runner="Reproductor")
    return p, mpv


def test_now_playing_is_none_without_anything_open(library):
    assert companion.now_playing(library) is None


def test_now_playing_describes_a_movie(library):
    _play_movie(library)
    now = companion.now_playing(library)
    assert now["kind"] == "movie" and now["title"] == "Interstellar" and now["position"] == 100.0
    assert now["duration"] == 6000.0 and now["paused"] is False and now["live"] is False
    assert now["poster"] == "https://img/x.jpg"


def test_now_playing_formats_the_episode_label(library):
    _play_episode(library)
    assert companion.now_playing(library)["episode_label"] == "T1 · E1"
    assert companion.now_playing(library)["episode_title"] == "Pilot"  # el nombre del capítulo, en grande en el iPhone
    assert (companion.now_playing(library)["season"], companion.now_playing(library)["episode"]) == (1, 1)  # números para el iPhone


def test_now_playing_live_channel_has_no_progress(library):
    _play_channel(library)
    now = companion.now_playing(library)
    now.pop("tracks")
    assert now == {"kind": "tv", "live": True, "channel": "Canal 2", "title": "Canal 2", "number": 2,
                   "category": "Noticias", "paused": False, "muted": False, "logo": "/api/tv/logo?id=c2"}


def test_control_player_raises_without_anything_playing(library):
    with pytest.raises(companion.NothingPlaying):
        companion.control_player(library, "pause")


def test_control_player_toggle_pauses_and_resumes(library):
    p, mpv = _play_movie(library)
    now = companion.control_player(library, "toggle")
    assert now["paused"] is True and ("set_property", "pause", True) in mpv.sent
    now = companion.control_player(library, "toggle")
    assert now["paused"] is False


def test_control_player_skip_seeks(library):
    _play_movie(library)
    companion.control_player(library, "skip", 30)
    assert ("seek", 30.0, "relative") in library.watch.player.mpv.sent


def test_control_player_skip_live_is_rejected(library):
    _play_channel(library)
    with pytest.raises(ValueError):
        companion.control_player(library, "skip", 10)


def test_control_player_live_does_not_pause(library):
    _play_channel(library)
    with pytest.raises(ValueError):
        companion.control_player(library, "toggle")


def test_control_player_mute_toggles(library):
    p, mpv = _play_channel(library)
    now = companion.control_player(library, "mute")
    assert now["muted"] is True and ("set_property", "mute", True) in mpv.sent


def test_control_player_stop_closes_the_player(library):
    p, _ = _play_movie(library)
    assert companion.control_player(library, "stop") is None
    assert p._user_quit is True


def test_control_player_next_changes_the_episode(library):
    p, _ = _play_episode(library)
    calls = []
    p.on_episode = lambda meta, step: calls.append((meta["video_id"], step))
    companion.control_player(library, "next")
    assert calls == [("s1:1:1", 1)]


def test_control_player_previous_without_episodes_fails(library):
    _play_movie(library)
    with pytest.raises(ValueError):
        companion.control_player(library, "previous")


def test_control_player_next_channel_zaps(library, monkeypatch):
    _play_channel(library)
    calls = []
    monkeypatch.setattr(library.tv, "guide", lambda meta, category=None: {
        "category": "todos",
        "channels": [{"id": "c1", "current": False}, {"id": "c2", "current": True}, {"id": "c3", "current": False}]})
    monkeypatch.setattr(library.tv, "tune", lambda meta, cid, category=None: calls.append((cid, category)) or True)
    companion.control_player(library, "next")
    assert calls == [("c3", "todos")]
    companion.control_player(library, "previous")
    assert calls[-1] == ("c1", "todos")


def test_now_playing_lists_the_audio_and_subtitle_tracks(library):
    _play_movie(library)
    tracks = companion.now_playing(library)["tracks"]
    assert [(t["id"], t["lang"], t["selected"]) for t in tracks["audio"]] == [(1, "eng", True), (2, "spa", False)]
    assert tracks["subtitles"][0] == {"id": 1, "label": "Inglés", "lang": "eng", "selected": True}


def test_the_iphone_cycles_subtitles_through_none_and_picks_a_track(library):
    p, mpv = _play_movie(library)
    companion.control_player(library, "subtitles")  # inglés → español (forzados)
    assert ("set_property", "sid", 2) in mpv.sent
    companion.control_player(library, "audio", track=2)
    assert ("set_property", "aid", 2) in mpv.sent
    companion.control_player(library, "subtitles", track="no")
    assert ("set_property", "sid", "no") in mpv.sent
    with pytest.raises(ValueError):
        companion.control_player(library, "audio", track=9)


def test_live_tv_changes_channel_and_opens_the_guide_from_the_iphone(library, monkeypatch):
    p, _ = _play_channel(library)
    calls, guide = [], []
    monkeypatch.setattr(library.tv, "guide", lambda meta, category=None: {
        "category": "todos", "channels": [{"id": "c1", "current": False}, {"id": "c2", "current": True}]})
    monkeypatch.setattr(library.tv, "tune", lambda meta, cid, category=None: calls.append(cid) or True)
    monkeypatch.setattr(p, "open_channels", lambda category=None: guide.append(True))
    companion.control_player(library, "channel_up")
    companion.control_player(library, "guide")
    assert calls == ["c1"] and guide == [True]
    _play_movie(library)
    with pytest.raises(ValueError):
        companion.control_player(library, "channel_down")


def test_with_the_player_in_front_the_iphone_sees_the_player_legend(library):
    p, _ = _play_episode(library)
    p.on_episode = lambda meta, step: None
    shell = SimpleNamespace(win=SimpleNamespace(foreground=lambda: 99), is_orbital=lambda hwnd: False)
    ui = companion.ui_state(library, shell, {"screen": "home", "text_field": True, "legend": {"alt": "Buscar"}})
    assert ui["screen"] == "player" and ui["text_field"] is False
    assert ui["legend"]["alt"] == "Audio y subtítulos" and ui["legend"]["pageright"] == "Episodio siguiente"
    _play_channel(library)
    ui = companion.ui_state(library, shell, {"screen": "home"})
    assert ui["screen"] == "live" and ui["legend"]["up"] == "Canal siguiente"
    orbital_front = SimpleNamespace(win=SimpleNamespace(foreground=lambda: 1), is_orbital=lambda hwnd: True)
    assert companion.ui_state(library, orbital_front, {"screen": "home"}) == {"screen": "home"}


def test_a_video_holding_the_screen_owns_the_iphone_remote_too(library):
    """13 dic 2026: con el video a pantalla completa y el foco de Windows en Orbital (detrás), el mando ya era del video
    (shell.video_holds_screen) pero el iPhone no: sus teclas iban a la interfaz escondida (A le daba «Ver» a la ficha de
    atrás) y el control enseñaba la leyenda de la interfaz."""
    p, _ = _play_episode(library)
    p.on_episode = lambda meta, step: None
    pressed, events = [], []
    library.events.publish = events.append
    monkeypatch_button = p.phone_button
    p.phone_button = pressed.append
    holds = [True]
    shell = SimpleNamespace(win=SimpleNamespace(foreground=lambda: 1), is_orbital=lambda hwnd: True,
                            video_holds_screen=lambda: holds[0])
    assert companion.remote_input(library, shell, "select") == "player"
    assert pressed == ["select"] and events == []
    assert companion.ui_state(library, shell, {"screen": "home", "legend": {"select": "Ver"}})["screen"] == "player"
    holds[0] = False  # volviste a Orbital (Home): la interfaz es otra vez del iPhone
    assert companion.remote_input(library, shell, "select") == "ui"
    assert [e["action"] for e in events] == ["select"] and pressed == ["select"]
    assert companion.ui_state(library, shell, {"screen": "home"}) == {"screen": "home"}
    p.phone_button = monkeypatch_button


def test_home_from_the_iphone_brings_the_small_video_back(library):
    """Con el video en pequeño y Orbital al frente, Inicio del control del iPhone hace lo del mando: lo regresa a pantalla
    completa (antes iba a la interfaz y el video se quedaba en la esquina)."""
    p, _ = _play_episode(library)
    homes, events = [], []
    library.events.publish = events.append
    shell = SimpleNamespace(win=SimpleNamespace(foreground=lambda: 1), is_orbital=lambda hwnd: True, home=lambda: homes.append(True))
    p.pip = True
    assert companion.remote_input(library, shell, "home") == "player"
    assert homes == [True] and events == []
    p.pip = False
    assert companion.remote_input(library, shell, "home") == "ui"
    assert homes == [True] and [(e["type"], e["action"]) for e in events] == [("input", "home")]


def test_text_can_replace_the_whole_field(library):
    events = []
    library.events.publish = events.append
    companion.remote_text(library, "hola mundo", False, replace=True)
    assert events == [{"type": "text", "text": "hola mundo", "submit": False, "replace": True}]


def test_control_player_unknown_action_is_rejected(library):
    _play_movie(library)
    with pytest.raises(ValueError):
        companion.control_player(library, "dance")


# --- las rutas del puerto público (el iPhone, siempre con token) -----------------------------

def test_companion_now_requires_a_token(library):
    main = create_app(library.config, library)
    with TestClient(create_public_app(library.config, main)) as c:
        assert c.get("/api/companion/now").status_code == 401


def test_companion_now_is_null_without_anything_open(library, monkeypatch):
    # Orbital al frente: en la CI de Windows la ventana de enfrente es otra y contaría como "other" (CC, f51c956).
    monkeypatch.setattr(companion, "_front", lambda catalog, shell: "ui")
    main = create_app(library.config, library)
    with TestClient(create_public_app(library.config, main)) as c:
        r = c.get("/api/companion/now", headers={"Authorization": "Bearer secreto"})
        assert r.status_code == 200 and r.json() == {"playing": None, "inbox": [], "game": None, "ui": {"screen": "home", "text_field": False},
                                             "volume": {"level": r.json()["volume"]["level"], "muted": False, "extra_max": 200},
                                             "players": None, "rev": 0, "at": r.json()["at"]}


def test_companion_now_reports_whats_playing(library):
    _play_movie(library)
    main = create_app(library.config, library)
    with TestClient(create_public_app(library.config, main)) as c:
        r = c.get("/api/companion/now", headers={"Authorization": "Bearer secreto"})
        assert r.json()["playing"]["title"] == "Interstellar"


def test_companion_player_without_anything_playing_is_409_in_words(library):
    main = create_app(library.config, library)
    with TestClient(create_public_app(library.config, main)) as c:
        r = c.post("/api/companion/player", json={"action": "toggle"}, headers={"Authorization": "Bearer secreto"})
        assert r.status_code == 409 and "TV" in r.json()["detail"]


def test_companion_player_toggle_pauses_through_the_route(library):
    _play_movie(library)
    main = create_app(library.config, library)
    with TestClient(create_public_app(library.config, main)) as c:
        r = c.post("/api/companion/player", json={"action": "toggle"}, headers={"Authorization": "Bearer secreto"})
        assert r.status_code == 200 and r.json()["playing"]["paused"] is True


def test_the_iphone_turns_the_volume_up_or_down_and_sees_the_level(library):
    """El control del iPhone: subir/bajar (el volumen de Windows, como «silenciar»), con o sin algo en la TV; y
    «Viendo en la TV» dice el nivel para pintar la barra. (conftest: nunca el volumen de verdad.)"""
    main = create_app(library.config, library)
    auth = {"Authorization": "Bearer secreto"}
    with TestClient(create_public_app(library.config, main)) as c:
        start = c.get("/api/companion/now", headers=auth).json()["volume"]["level"]
        assert c.post("/api/companion/player", json={"action": "volume", "delta": 5}, headers=auth).status_code == 200
        assert c.get("/api/companion/now", headers=auth).json()["volume"]["level"] == min(100, start + 5)
        c.post("/api/companion/player", json={"action": "volume", "level": 40}, headers=auth)
        assert c.get("/api/companion/now", headers=auth).json()["volume"] == {"level": 40, "muted": False, "extra_max": 200}
        assert c.post("/api/companion/player", json={"action": "volume"}, headers=auth).status_code == 409  # ¿cuánto?
        assert c.post("/api/companion/player", json={"action": "mute"}, headers=auth).status_code == 200  # sin nada en la TV
        assert c.get("/api/companion/now", headers=auth).json()["volume"] == {"level": 40, "muted": True, "extra_max": 200}
        c.post("/api/companion/player", json={"action": "mute"}, headers=auth)
        assert c.get("/api/companion/now", headers=auth).json()["volume"]["muted"] is False


def test_with_a_video_the_iphone_also_sees_the_extra(library):
    """V4-A: con el reproductor abierto, «Viendo en la TV» dice el Extra (100 = sin Extra) para pintar la barra como la
    cápsula de la TV; sin video la llave no va (arriba: solo level y muted)."""
    p, _ = _play_movie(library)
    p.boost = 150
    main = create_app(library.config, library)
    with TestClient(create_public_app(library.config, main)) as c:
        volume = c.get("/api/companion/now", headers={"Authorization": "Bearer secreto"}).json()["volume"]
        assert volume["extra"] == 150 and set(volume) == {"level", "muted", "extra", "extra_max"}


def test_with_a_video_the_iphone_volume_follows_the_remote_order(library):
    """V5-B: con un video, el + del iPhone pasado el 100 de Windows sube el Extra y el − lo quita primero, como ▲ ▼ del
    mando (antes el iPhone topaba en 100 y al bajar movía Windows aunque hubiera Extra). La TV enseña la cápsula (V7-A)."""
    system = {"level": 95, "muted": False}

    def write(level=None, muted=None):
        if level is not None:
            system["level"] = level
        if muted is not None:
            system["muted"] = muted
        return dict(system)

    p, _ = _play_movie(library)
    p.system_volume = (lambda: dict(system), write)
    shown = []
    p._show_volume = lambda level, muted, touch=None: shown.append((level, touch))
    companion.control_player(library, "volume", delta=15)
    assert system["level"] == 100 and p.boost == 110
    companion.control_player(library, "volume", delta=-5)
    assert system["level"] == 100 and p.boost == 105  # primero se quita el Extra
    assert shown and all(touch is False for _, touch in shown)  # la cápsula, sin los botones del dedo


def test_the_iphone_gets_the_channel_logo(library):
    """«Viendo en la TV» de un canal: su logo, por el puerto del iPhone (también el de un canal de Orbital)."""
    main = create_app(library.config, library)
    with TestClient(create_public_app(library.config, main)) as c:
        r = c.get("/api/tv/logo", params={"id": "orbital:caricaturas"}, headers={"Authorization": "Bearer secreto"})
        assert r.status_code == 200 and r.headers["content-type"] == "image/png"
        assert c.get("/api/tv/logo", params={"id": "no-existe"}, headers={"Authorization": "Bearer secreto"}).status_code == 404


def test_companion_player_requires_a_token(library):
    _play_movie(library)
    main = create_app(library.config, library)
    with TestClient(create_public_app(library.config, main)) as c:
        assert c.post("/api/companion/player", json={"action": "toggle"}).status_code == 401



# --- la bandeja: lo que la TV le manda al iPhone ---------------------------------------------

class FakeWatch:
    """Lo mínimo que `send_to_phone` le pide al catálogo: la ficha y dónde guardar."""

    def __init__(self, state, details=None):
        self.state = state
        self.details = details or {}

    def title_details(self, kind, meta_id):
        return {"kind": kind, "title": "The Office", "poster": "http://p", **self.details}


OFFICE = {"seasons": [{"season": 1, "episodes": [{"id": "tt:1:1", "episode": 1}]},
                      {"season": 2, "episodes": [{"id": "tt:2:5", "episode": 5}, {"id": "tt:2:6", "episode": 6}]}],
          "resume": {"video_id": "tt:2:5"}}


@pytest.fixture(autouse=True)
def _forget_phone():
    companion.forget_phone()
    yield
    companion.forget_phone()


def _send(watch, action="download", kind="series", meta_id="tt", video_id=None, connected=lambda c: True):
    return companion.send_to_phone(watch, config(), action, kind, meta_id, video_id, connected=connected)


def test_send_queues_the_episode_that_follows_with_its_label():
    from orbital.state import State
    watch = FakeWatch(State(), OFFICE)
    item = _send(watch)
    assert (item["title"], item["episode_label"], item["video_id"], item["action"]) == ("The Office", "T2 · E5", "tt:2:5", "download")
    assert (item["season"], item["episode"]) == (2, 5)
    assert item["poster"] == "http://p" and item["id"] and item["at"]
    assert _send(watch, "open", video_id="tt:1:1")["episode_label"] == "T1 · E1"
    assert [i["action"] for i in watch.state.inbox()] == ["download", "open"]


def test_a_movie_uses_its_own_id_and_has_no_episode():
    from orbital.state import State
    item = _send(FakeWatch(State()), "open", kind="movie", meta_id="tt9")
    assert (item["video_id"], item["episode_label"]) == ("tt9", "")
    assert (item["season"], item["episode"]) == (None, None)


def test_the_same_title_and_action_pending_is_not_repeated_but_another_action_is():
    from orbital.state import State
    watch = FakeWatch(State(), OFFICE)
    first, again = _send(watch), _send(watch)
    assert first["id"] == again["id"] and len(watch.state.inbox()) == 1
    _send(watch, "open")
    assert len(watch.state.inbox()) == 2


def test_ack_removes_only_what_was_acted_on():
    from orbital.state import State
    watch = FakeWatch(State(), OFFICE)
    a, b = _send(watch), _send(watch, "open")
    assert companion.inbox_ack(watch.state, [a["id"], "no-existe"]) == 1
    assert [i["id"] for i in companion.inbox_pending(watch.state)] == [b["id"]]


def test_the_inbox_keeps_the_20_newest():
    from orbital.state import State
    watch = FakeWatch(State())
    for n in range(25):
        _send(watch, "open", kind="movie", meta_id=f"tt{n}")
    pending = watch.state.inbox()
    assert len(pending) == companion.INBOX_LIMIT == 20
    assert pending[0]["meta_id"] == "tt5" and pending[-1]["meta_id"] == "tt24"


def test_without_an_iphone_it_is_a_409_in_words_and_nothing_is_queued(library):
    library.config.server.token = ""
    main = create_app(library.config, library)
    with TestClient(main, base_url="http://127.0.0.1:8710", client=("127.0.0.1", 1)) as c:
        r = c.post("/api/companion/send", json={"action": "open", "kind": "movie", "meta_id": "tt1"})
        assert r.status_code == 409 and "Ajustes › Aparatos y voz" in r.json()["detail"]
    assert library.state.inbox() == []


def test_the_phone_check_is_remembered_so_the_menus_do_not_wait_on_tailscale():
    calls = []

    def tailscale():
        calls.append(1)
        return "https://legion.tail1.ts.net"

    clock = [100.0]
    assert companion.phone_ready(config(), tailscale, now=lambda: clock[0]) is True
    clock[0] += 30
    assert companion.phone_ready(config(), tailscale, now=lambda: clock[0]) is True and len(calls) == 1
    clock[0] += 40  # pasó el minuto: se vuelve a preguntar
    companion.phone_ready(config(), tailscale, now=lambda: clock[0])
    assert len(calls) == 2


def test_the_route_queues_and_the_iphone_gets_it_with_now_and_acks_it(library, monkeypatch):
    library.config.server.token, library.config.server.token_is_ephemeral = "secreto", False
    monkeypatch.setattr(companion.alexa_setup, "tailscale_url", lambda: "https://legion.tail1.ts.net")
    monkeypatch.setattr(type(library.watch), "title_details", lambda self, kind, meta_id: {
        "kind": kind, "title": "Dune", "poster": None, **({} if kind == "movie" else OFFICE)})
    main = create_app(library.config, library)
    auth = {"Authorization": "Bearer secreto"}
    with TestClient(main, base_url="http://127.0.0.1:8710", client=("127.0.0.1", 1)) as c:
        assert c.get("/api/companion/phone").json() == {"ready": True}
        r = c.post("/api/companion/send", json={"action": "download", "kind": "movie", "meta_id": "tt1"})
        assert r.status_code == 200 and r.json()["item"]["title"] == "Dune"
        assert c.post("/api/companion/send", json={"action": "bailar", "kind": "movie", "meta_id": "tt1"}).status_code == 409
    with TestClient(create_public_app(library.config, main), client=("127.0.0.1", 2)) as c:
        pending = c.get("/api/companion/now", headers=auth).json()["inbox"]
        assert [i["title"] for i in pending] == ["Dune"]
        assert c.post("/api/companion/inbox/ack", json={"ids": [pending[0]["id"]]}).status_code == 401
        assert c.post("/api/companion/inbox/ack", json={"ids": [pending[0]["id"]]}, headers=auth).json() == {"removed": 1}
        assert c.get("/api/companion/now", headers=auth).json()["inbox"] == []


def test_the_inbox_survives_a_restart(tmp_path):
    from orbital.state import State
    path = tmp_path / "state.json"
    watch = FakeWatch(State(path), OFFICE)
    kept = _send(watch)
    again = State(path)
    assert [i["id"] for i in again.inbox()] == [kept["id"]]
    again.inbox_ack([kept["id"]])
    assert State(path).inbox() == []


def test_keep_watching_on_the_iphone_carries_the_exact_second():
    """«Seguir en el iPhone»: el mismo pendiente que «Enviar» (el iPhone de hoy ya lo entiende) más `position`."""
    from orbital.state import State
    watch = FakeWatch(State(), OFFICE)
    item = companion.send_to_phone(watch, config(), "open", "series", "tt", "tt:2:5", connected=lambda c: True, position=845.37)
    assert item["action"] == "open" and item["position"] == 845.4
    assert "position" not in _send(watch, "open", video_id="tt:1:1")  # «Enviar» sigue igual: desde donde ibas


# --- modo acompañante de juegos ---------------------------------------------------------------------------------------
class _Shell:
    def __init__(self, paused=False):
        self.paused = {1} if paused else set()
        self.paused_since = __import__("time").monotonic() - 60 if paused else None
        self.sessions = type("S", (), {"game_idle_minutes": 30})()
        self.calls = []

    def resume(self):
        self.calls.append("resume")
        self.paused, self.paused_since = set(), None

    def home(self):
        self.calls.append("home")

    def stop_game(self):
        self.calls.append("close")


def _play_game(library):
    library.launcher.track("steam:1145360", "Hades", None, runner="Steam")


def test_the_iphone_sees_the_game_and_when_it_would_close_by_itself(library):
    from orbital import companion as comp

    assert comp.game_now(library, _Shell()) is None
    _play_game(library)
    game = comp.game_now(library, _Shell(paused=True))
    assert game["id"] == "steam:1145360" and game["title"] == "Hades" and game["system"] == "steam" and game["runner"] == "Steam"
    assert game["paused"] is True and game["closes_at"] > __import__("time").time() + 25 * 60  # 30 min, ya pasó 1
    assert comp.game_now(library, _Shell())["closes_at"] is None  # jugando no se cierra solo


def test_the_iphone_can_resume_go_home_or_close_the_game(library):
    from orbital import companion as comp

    shell = _Shell(paused=True)
    with pytest.raises(comp.NothingPlaying):
        comp.game_action(library, shell, "resume")
    _play_game(library)
    assert comp.game_action(library, shell, "resume")["paused"] is False
    comp.game_action(library, shell, "home")
    comp.game_action(library, shell, "close")
    assert shell.calls == ["resume", "home", "close"]
    with pytest.raises(ValueError):
        comp.game_action(library, shell, "formatear")


def test_console_state_and_closing_an_app_never_the_game(library, monkeypatch):
    from orbital import companion as comp
    from orbital import gamepad, health, memory, system

    apps = [memory.AppUsage("chrome.exe", "Chrome", 2355, closable=True), memory.AppUsage("steam.exe", "Steam", 900)]
    closed = []
    monkeypatch.setattr(memory, "usage", lambda limit=6, protect_pids=None: apps[:limit])
    monkeypatch.setattr(memory, "close", lambda exe, protect_pids=None: closed.append((exe, protect_pids)) or 2355)
    monkeypatch.setattr(health, "free_ram_mb", lambda: 6246)
    monkeypatch.setattr(system, "wifi", lambda: {"ssid": "Casa", "signal": 82, "other": 1})
    monkeypatch.setattr(gamepad, "connected_controllers", lambda: [{"kind": "legion", "battery": 2}, {"kind": "xbox", "battery": None}])
    _play_game(library)
    monkeypatch.setattr(library.launcher, "status", lambda: {"id": "steam:1145360", "title": "Hades", "managed": True, "pid": 4242})
    state = comp.console_state(library)
    assert state["power_mode"] == "balanced" and state["wifi"] == {"ssid": "Casa", "signal": 82}
    # Sin dato de la pila, None (antes «wired»: el iPhone pintaba el enchufe a un control que no dijo nada).
    assert state["controllers"] == [{"kind": "legion", "battery": "medium", "heard": None}, {"kind": "xbox", "battery": None, "heard": None}]
    assert state["memory"] == {"free_gb": 6.1, "apps": [{"name": "Chrome", "gb": 2.3, "closable": True},
                                                        {"name": "Steam", "gb": 0.9, "closable": False}]}
    assert comp.console_action(library, power_mode="performance")["power_mode"] == "performance"
    comp.console_action(library, close_app="Chrome")
    assert closed[0] == ("chrome.exe", {4242})  # con el juego protegido
    with pytest.raises(ValueError):
        comp.console_action(library, power_mode="turbo")
    with pytest.raises(LookupError):
        comp.console_action(library, close_app="Photoshop")


def test_a_closed_game_leaves_its_summary_for_the_iphone(library):
    from orbital import companion as comp

    assert comp.note_played(library.state, "steam:1145360", "Hades", 1800) is None  # sin iPhone conectado, nada
    library.state.set_setting("companion_seen", 1)
    first = comp.note_played(library.state, "steam:1145360", "Hades", 1800, total_seconds=172800, captures=2)
    assert {k: first[k] for k in ("action", "title", "seconds", "total_seconds", "captures", "crashed")} == \
        {"action": "played", "title": "Hades", "seconds": 1800, "total_seconds": 172800, "captures": 2, "crashed": False}
    __import__("time").sleep(1.05)
    second = comp.note_played(library.state, "steam:1145360", "Hades", 600)
    assert second["id"] != first["id"]  # dos sesiones, dos tarjetas (no se juntan como un pendiente repetido)


def test_the_public_port_serves_the_companion_with_the_token(library, monkeypatch):
    from orbital import gamepad, health, memory, system

    monkeypatch.setattr(memory, "usage", lambda limit=6, protect_pids=None: [])
    monkeypatch.setattr(health, "free_ram_mb", lambda: 4096)
    monkeypatch.setattr(system, "wifi", lambda: None)
    monkeypatch.setattr(gamepad, "connected_controllers", list)
    _play_game(library)
    main = create_app(library.config, library)
    auth = {"Authorization": "Bearer secreto"}
    with TestClient(create_public_app(library.config, main)) as c:
        assert c.get("/api/companion/console").status_code == 401
        assert c.get("/api/companion/now", headers=auth).json()["game"]["id"] == "steam:1145360"
        assert c.get("/api/companion/console", headers=auth).json()["memory"]["free_gb"] == 4.0
        assert c.post("/api/companion/console", json={"power_mode": "efficiency"}, headers=auth).json()["power_mode"] == "efficiency"
        assert c.post("/api/companion/console", json={"close_app": "Nada"}, headers=auth).status_code == 404
        assert c.post("/api/companion/game", json={"action": "formatear"}, headers=auth).status_code == 400
        assert c.get("/api/art/steam:1145360?kind=cover").status_code == 401  # el arte también pide el token


def test_the_iphone_gets_big_answers_compressed(library):
    """Por el túnel (datos móviles), lo grande viaja comprimido."""
    main = create_app(library.config, library)
    with TestClient(create_public_app(library.config, main), client=("127.0.0.1", 2)) as c:
        res = c.get("/api/foryou", headers={"Authorization": "Bearer secreto", "Accept-Encoding": "gzip"})
    assert res.status_code == 200 and len(res.content) > 1024
    assert res.headers.get("content-encoding") == "gzip"


def test_skip_and_seek_answer_with_the_new_minute(library):
    """±10 s y la barra del iPhone: la TV contesta con el punto nuevo, no con el de antes del salto (parecía no hacer nada)."""
    p, mpv = _play_movie(library)
    before = companion.now_playing(library)["position"]
    now = companion.control_player(library, "skip", 10)
    assert ("seek", 10.0, "relative") in mpv.sent and now["position"] == before + 10
    now = companion.control_player(library, "seek", 1234)
    assert ("seek", 1234.0, "absolute") in mpv.sent and now["position"] == 1234
    with pytest.raises(ValueError):
        companion.control_player(library, "seek")


def test_now_playing_never_sends_an_empty_poster_when_the_title_is_known(library):
    """13 nov 2026 (el iPhone pintaba «lo que suena» sin arte): lo descargado, lo de tu carpeta o un Cinemeta que no contestó
    al abrir no traen `poster`; va el de metahub por su IMDb."""
    p, _ = _play_movie(library)
    p.segment.meta.pop("poster", None)
    assert companion.now_playing(library)["poster"] == "https://images.metahub.space/poster/medium/tt1/img"

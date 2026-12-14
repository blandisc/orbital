import pytest
from fastapi.testclient import TestClient

from orbital.server import create_app, create_public_app

LOCAL = ("127.0.0.1", 5000)
REMOTE = ("203.0.113.9", 5000)


@pytest.fixture
def make_client(library):
    def make(client=LOCAL):
        return TestClient(create_app(library.config, library), base_url="http://127.0.0.1:8710", client=client)
    return make


@pytest.fixture
def public_foryou(library):
    """«Para ti» por el puerto público (el que usa el iPhone a través del túnel): siempre con token."""
    main = create_app(library.config, library)
    with TestClient(main, base_url="http://127.0.0.1:8710", client=("127.0.0.1", 1)):
        yield TestClient(create_public_app(library.config, main), base_url="https://legion.ts.net",
                          client=("127.0.0.1", 2))


def test_local_access_without_token(make_client):
    with make_client() as c:
        rows = c.get("/api/library").json()["rows"]
        assert rows[0]["title"] == "Steam"
        assert "argv" not in rows[0]["items"][0]  # no se exponen comandos
        assert c.get("/").status_code == 200
        assert c.get("/styles/main.css").headers["cache-control"] == "no-cache"


def test_remote_requires_token(make_client):
    with make_client(REMOTE) as c:
        assert c.get("/api/library").status_code == 401
        assert c.get("/api/library", headers={"Authorization": "Bearer nope"}).status_code == 401
        assert c.get("/api/library", headers={"Authorization": "Bearer secreto"}).status_code == 200


def test_tunnel_on_localhost_requires_token(make_client):
    # cloudflared conecta desde 127.0.0.1 pero añade cabeceras de reenvío.
    with make_client() as c:
        assert c.get("/api/library", headers={"CF-Connecting-IP": "1.2.3.4"}).status_code == 401


def test_foreign_origin_blocked(make_client):
    with make_client() as c:
        r = c.post("/api/launch", json={"id": "steam:367520"}, headers={"Origin": "https://evil.example"})
        assert r.status_code == 403


def test_launch_and_status(make_client, library):
    with make_client() as c:
        assert c.post("/api/launch", json={"id": "steam:367520"}).json()["title"] == "Hollow Knight"
        assert c.get("/api/status").json()["running"]["title"] == "Hollow Knight"
        assert c.post("/api/launch", json={"id": "nada"}).status_code == 404


def test_launching_search_does_not_close_the_running_game(make_client, library):
    """«Buscar» no se lanza: 422 con su mensaje (antes 500) y lo que estaba abierto sigue abierto."""
    with make_client() as c:
        c.post("/api/launch", json={"id": "steam:367520"})
        r = c.post("/api/launch", json={"id": "media:search"})
        assert r.status_code == 422 and "no tiene forma" in r.json()["detail"]
        assert c.get("/api/status").json()["running"]["title"] == "Hollow Knight"
        assert c.post("/api/art-replace", json={"id": "nada", "kind": "cover"}).status_code == 404


def test_voice_endpoint(make_client, library):
    with make_client(REMOTE) as c:
        r = c.post("/api/voice", json={"intent": "LaunchGameIntent", "slots": {"game": "hollow"}},
                   headers={"Authorization": "Bearer secreto"})
        assert r.json() == {"ok": True, "speech": "Abriendo Hollow Knight."}
        assert c.post("/api/voice", json={}, headers={"Authorization": "Bearer secreto"}).status_code == 422


def test_prefs_endpoint(make_client):
    with make_client() as c:
        r = c.post("/api/prefs", json={"id": "steam:367520", "favorite": True})
        assert r.json()["favorite"] is True
        assert c.get("/api/library").json()["rows"][0]["id"] == "favorites"
        c.post("/api/prefs", json={"id": "steam:367520", "hidden": True})
        assert c.get("/api/library").json()["hidden"] == 1
        assert c.post("/api/prefs/unhide-all").json() == {"restored": 1}
        assert c.post("/api/prefs", json={"id": "nada", "favorite": True}).status_code == 404


def test_system_and_alexa_indicator(make_client):
    with make_client(REMOTE) as c:
        auth = {"Authorization": "Bearer secreto"}
        assert c.get("/api/system", headers=auth).json()["alexa_last"] is None
        c.post("/api/voice", json={"text": "abre hades"}, headers=auth)
        assert c.get("/api/system", headers=auth).json()["alexa_last"] > 0


def test_system_says_which_players_are_connected(make_client, monkeypatch):
    """IN2-A: los focos de la barra. Sin nadie que lea los mandos (fuera de Windows, las pruebas), None: la barra no los
    enseña, en vez de decir «Sin controles». Con el lector, un renglón por jugador, en su orden, con su batería."""
    from orbital import gamepad
    from orbital.players import players

    with make_client(REMOTE) as c:
        auth = {"Authorization": "Bearer secreto"}
        monkeypatch.setattr(gamepad, "_watcher", None)
        monkeypatch.setattr(players, "watcher", None)
        assert c.get("/api/system", headers=auth).json()["players"] is None

        class Watcher:
            devices = {2: (0x045E, 0x028E), 0: (0x045E, 0x028E)}
            connected_at = {2: 1.0, 0: 2.0}

        monkeypatch.setattr(players, "watcher", Watcher())
        monkeypatch.setattr(players, "order", [])
        monkeypatch.setattr(gamepad, "_load_battery", lambda: (lambda slot: {2: "low", 0: "wired"}[slot]))
        short = lambda: [{k: p[k] for k in ("player", "battery")} for p in c.get("/api/system", headers=auth).json()["players"]]  # noqa: E731
        assert short() == [{"player": 1, "battery": "low"}, {"player": 2, "battery": "wired"}]
        # CC (13 dic 2026: «dice que están conectados y no»): de dónde sale cada uno y si ya mandó algo desde que llegó (un
        # receptor USB con su control apagado sigue en XInput y nunca manda nada).
        Watcher.heard = {2: 5.0}
        got = c.get("/api/system", headers=auth).json()["players"]
        assert [(p["source"], p["heard"], p["kind"]) for p in got] == [("xinput", True, "xbox"), ("xinput", False, "xbox")]

        # Los que XInput no ve (un PlayStation): también cuentan, después, sin batería. La central de la Legion Go (17EF:61ED),
        # que Windows siempre ve aunque no haya controles, no.
        Watcher.others = lambda self: [(0x054C, 0x09CC), (0x17EF, 0x61ED)]
        assert short() == [{"player": 1, "battery": "low"}, {"player": 2, "battery": "wired"}, {"player": 3, "battery": None}]
        assert c.get("/api/system", headers=auth).json()["players"][2]["source"] == "windows"
        monkeypatch.setattr(players, "order", [])
        Watcher.devices, Watcher.connected_at = {}, {}
        assert short() == [{"player": 1, "battery": None}]
        # Y Jugadores lo dice (la barra lo cuenta; la lista de jugadores, no). La central de la Legion, tampoco ahí.
        assert c.get("/api/players", headers=auth).json()["others"] == [{}]


def test_voice_status_says_where_the_last_order_came_from(make_client):
    """Ajustes › Voz › «Qué ha oído la consola»: por dónde llegó la última orden (Alexa, el iPhone y Siri, aquí) y las últimas
    con lo que se dijo y lo que se entendió. Sin eso, «la voz no funciona» no se podía ni ubicar."""
    with make_client(REMOTE) as c:
        auth = {"Authorization": "Bearer secreto"}
        before = c.get("/api/voice/status", headers=auth).json()
        assert before["sources"] == {"alexa": None, "iphone": None, "local": None} and before["recent"] == []
        c.post("/api/voice", json={"text": "abre hades"}, headers=auth)
        c.post("/api/voice", json={"text": "pon pausa", "source": "iphone"}, headers=auth)
        after = c.get("/api/voice/status", headers=auth).json()
        assert after["sources"]["alexa"] > 0 and after["sources"]["iphone"] > 0 and after["sources"]["local"] is None
        assert [e["source"] for e in after["recent"]] == ["iphone", "alexa"]  # la más reciente primero
        assert after["recent"][1]["text"] == "abre hades" and after["recent"][1]["understood"] == "LaunchGameIntent"
        assert "ok" in after["recent"][0] and after["recent"][0]["speech"]


def test_iphone_gets_the_hints_and_its_own_guide(make_client):
    """El iPhone recibe las tres frases del momento con cada respuesta (y por /api/voice/hints antes de hablar); si pregunta
    «¿qué puedo decir?», abre su guía y la tele no se abre sola. Alexa no recibe «hints»."""
    with make_client(REMOTE) as c:
        auth = {"Authorization": "Bearer secreto"}
        queue = c.app.state.bus.subscribe()

        def opened() -> bool:
            seen = []
            while not queue.empty():
                seen.append(queue.get_nowait())
            return any(e.get("type") == "open-guide" for e in seen)
        assert c.get("/api/voice/hints", headers=auth).json() == {"moment": "home", "hints": ["pon The Office", "sigue viendo", "qué sale hoy"]}
        phone = c.post("/api/voice", json={"text": "qué puedo decir", "source": "iphone"}, headers=auth).json()
        assert phone["guide"] is True and phone["hints"] == ["pon The Office", "sigue viendo", "qué sale hoy"]
        assert not opened()
        alexa = c.post("/api/voice", json={"text": "qué puedo decir"}, headers=auth).json()
        assert "hints" not in alexa and opened()


def test_closed_event_reaches_ui(make_client, library):
    with make_client() as c:
        app_bus = c.app.state.bus
        queue = app_bus.subscribe()
        library.sessions.launch("steam:367520")
        library.launcher.finish(60)
        event = c.portal.call(queue.get)
        while event["type"] == "status":  # el estado también llega por aquí
            event = c.portal.call(queue.get)
        assert event["type"] == "closed" and event["title"] == "Hollow Knight"


def test_status_is_pushed_when_something_opens(make_client, library):
    with make_client() as c:
        queue = c.app.state.bus.subscribe()
        library.sessions.launch("steam:367520")
        event = c.portal.call(queue.get)
        while event["type"] != "status" or not event["running"]:
            event = c.portal.call(queue.get)
        assert event["running"]["title"] == "Hollow Knight"
        library.launcher.finish(60)
        while event["type"] != "status" or event["running"]:
            event = c.portal.call(queue.get)
        assert event["running"] is None


def test_diagnostics(make_client, tmp_path):
    with make_client() as c:
        log = tmp_path / "orbital.log"
        log.write_text("INFO todo bien\nWARNING no pude abrir https://torrentio.example/clave-secreta/stream\n",
                       encoding="utf-8")
        c.app.state.deps.log_path = log
        data = c.get("/api/diagnostics").json()
        assert data["library"]["Steam"] >= 2 and "Buscar" not in data["library"] and data["running"] is None
        assert data["problems"] == ["WARNING no pude abrir https://torrentio.example/…"]  # sin la clave


def test_diagnostics_counts_only_games(make_client, monkeypatch):
    """Diagnóstico › Biblioteca: los videos de Seguir viendo y Películas y series no salen como «consolas» (su subtítulo,
    «T1 E1 · quedan 48 min», hacía un bloque ilegible en la tele)."""
    from types import SimpleNamespace as NS

    with make_client() as c:
        catalog = c.app.state.deps.catalog
        games = list(catalog.items())
        videos = [NS(category="continue", subtitle="T1 E1 · quedan 48 min", source="stremio"),
                  NS(category="movies", subtitle="Película · 2026", source="cinemeta"),
                  NS(category="series", subtitle="Serie · 2025", source="cinemeta"),
                  NS(category="stremio", subtitle="Película", source="stremio")]
        monkeypatch.setattr(catalog, "items", lambda: games + videos)
        data = c.get("/api/diagnostics").json()
        assert data["library"]["Steam"] >= 2
        assert not {v.subtitle for v in videos} & set(data["library"])


def test_ui_reload(make_client):
    with make_client() as c:
        assert c.post("/api/ui/reload").json() == {"ok": True}


def test_power_rejects_unknown_actions(make_client):
    with make_client() as c:
        assert c.post("/api/power", json={"action": "format-c"}).status_code == 400


def test_ui_reload_only_allows_known_views(make_client):
    with make_client() as c:
        assert c.post("/api/ui/reload", json={"view": {"buscar": "dune", "evil": "x"}}).json() == {"ok": True}


def test_setup_status_for_first_use(make_client):
    with make_client() as c:
        status = c.get("/api/setup").json()
        assert {"games", "steam", "emulators", "esde", "player", "alexa"} <= set(status) and "stremio" not in status
        assert c.post("/api/settings", json={"welcomed": True}).json()["welcomed"] is True


def test_errors_are_shown_once_a_minute_without_keys():
    import logging

    from orbital.api.live import ProblemNotifier

    seen = []
    handler = ProblemNotifier(seen.append)
    log = logging.getLogger("orbital.watch")
    log.addHandler(handler)
    try:
        log.error("No pude abrir https://torrentio.example/clave-secreta/stream")
        log.error("Otro error en el mismo minuto")
        logging.getLogger("uvicorn").error("ajeno")
    finally:
        log.removeHandler(handler)
    assert len(seen) == 1 and seen[0]["message"] == "Algo falló"
    assert "clave-secreta" not in seen[0]["detail"] and "Ajustes › Sistema › Diagnóstico" in seen[0]["detail"]


def test_auto_close_times_can_be_changed_from_orbital(make_client, library):
    from orbital.shell import ConsoleShell

    with make_client() as c:
        assert c.get("/api/settings").json()["game_idle_minutes"] == 60
        assert c.get("/api/settings").json()["tv"] == {"configured": False, "input": "hdmi1"}  # Ajustes › Tele y voz
        assert c.post("/api/settings", json={"game_idle_minutes": 120, "close_previous": False}).status_code == 200
        assert c.post("/api/settings", json={"game_idle_minutes": 7}).status_code == 422
    sessions = ConsoleShell(library).sessions
    assert sessions.game_idle_minutes == 120 and not sessions.close_previous
    assert sessions.video_idle_minutes == library.config.sessions.video_idle_minutes  # lo demás, de config.yaml


def test_title_language_goes_apart_from_the_app(make_client, library):
    """ID-A (Fernando, 22 nov): Ajustes › Idiomas › «Títulos y sinopsis» en español o en inglés, como el iPhone. Las fichas
    y las filas de «Para ti» lo leen al pedir; al cambiarlo, las filas guardadas se vuelven a pedir."""
    from orbital.library.localize import tmdb_language

    with make_client() as c:
        assert c.get("/api/settings").json()["title_language"] == "es"  # sin elegir: el de la app
        library.foryou.cache._put("trakt:lists", 0, ["guardada"])
        assert c.post("/api/settings", json={"title_language": "fr"}).status_code == 422
        assert c.post("/api/settings", json={"title_language": "en"}).json()["title_language"] == "en"
    assert library.watch.title_language() == "en"
    assert library.foryou.cache.peek("trakt:lists") is None
    assert library.watch.localizer.language() == "en" and tmdb_language("en") is None  # en inglés no se traduce
    assert library.foryou.tmdb.language == "en-US"


def test_tmdb_reads_its_language_when_it_asks():
    from orbital.library.tmdb import Tmdb

    chosen = ["es-MX"]
    tmdb = Tmdb("k", language=lambda: chosen[0])
    assert tmdb.language == "es-MX"
    chosen[0] = "en-US"
    assert tmdb.language == "en-US"
    assert Tmdb("k").language == "es-MX"


def test_folders_lists_each_emulator(make_client):
    with make_client() as c:
        snes = next(e for e in c.get("/api/folders").json()["emulators"] if e["name"] == "Super Nintendo")
    assert snes["games"] == 2 and len(snes["rom_dirs"]) == 1


# --------------------------------------------------------------------- «Para ti» por el puerto público (CEN-18)
def test_foryou_overview_by_tunnel_needs_a_token_and_has_no_games(public_foryou):
    assert public_foryou.get("/api/foryou").status_code == 401
    auth = {"Authorization": "Bearer secreto"}
    data = public_foryou.get("/api/foryou", headers=auth).json()
    assert "mygames" not in [row["id"] for row in data["lists"]]  # el fixture tiene Steam: sin token, ya se vería
    assert not any(row["id"].startswith("rawg:") for row in data["lists"])
    assert not any(item["kind"] == "game" for item in data["mosaic"])


def test_foryou_list_by_tunnel_needs_a_token_and_hides_game_lists(public_foryou):
    auth = {"Authorization": "Bearer secreto"}
    assert public_foryou.get("/api/foryou/list", params={"id": "mygames"}).status_code == 401
    assert public_foryou.get("/api/foryou/list", params={"id": "mygames"}, headers=auth).status_code == 404
    assert public_foryou.get("/api/foryou/list", params={"id": "rawg:new"}, headers=auth).status_code == 404
    ok = public_foryou.get("/api/foryou/list", params={"id": "cinemeta", "kind": "series"}, headers=auth)
    assert ok.status_code == 200 and "items" in ok.json()


def test_foryou_details_and_dismiss_by_tunnel_need_a_token_and_hide_games(public_foryou):
    auth = {"Authorization": "Bearer secreto"}
    assert public_foryou.get("/api/foryou/details", params={"key": "video:tt0386676"}).status_code == 401
    details = public_foryou.get("/api/foryou/details", params={"key": "video:tt0386676"}, headers=auth)
    assert details.status_code == 200
    assert public_foryou.get("/api/foryou/details", params={"key": "rawg:1"}, headers=auth).status_code == 404
    assert public_foryou.get("/api/foryou/details", params={"key": "game:367520"}, headers=auth).status_code == 404
    assert public_foryou.post("/api/foryou/dismiss", json={"key": "video:tt0386676"}).status_code == 401
    assert public_foryou.post("/api/foryou/dismiss", json={"key": "video:tt0386676"}, headers=auth).json() == {"ok": True}
    assert public_foryou.post("/api/foryou/dismiss", json={"key": "nope"}, headers=auth).status_code == 422


def test_the_interface_input_trace_lands_in_entrada_log(library, tmp_path):
    """Diagnóstico: lo que llega del mando a la interfaz y lo que se disparó, para encontrar toques repetidos."""
    import json as _json

    from fastapi.testclient import TestClient

    from orbital import input_log
    from orbital.server import create_app

    with TestClient(create_app(library.config, library), base_url="http://127.0.0.1:8710", client=("127.0.0.1", 5000)) as c:
        entries = [{"src": "pad", "i": 0, "pressed": [1], "focus": False}, {"src": "action", "from": "pad", "action": "back"}]
        assert c.post("/api/ui/trace", json={"entries": entries}).json() == {"ok": True}
    lines = [_json.loads(x) for x in input_log.default_path().read_text(encoding="utf-8").splitlines()]
    assert [x["src"] for x in lines] == ["pad", "action"] and lines[0]["from"] == "ui" and lines[0]["focus"] is False


def test_ui_says_whether_it_reads_the_controller_and_learns_if_the_server_sees_one(make_client):
    """Quieta, la interfaz suelta el mando del navegador y el primer botón le llega del servidor (shell.forward_to_ui)."""
    with make_client() as c:
        shell = c.app.state.shell
        assert c.post("/api/ui/pad", json={"listening": False}).json() == {"xinput": False, "others": False}  # sin mandos
        assert shell.ui_pad is False
        c.post("/api/ui/pad", json={"listening": True})
        assert shell.ui_pad is True


def test_a_controller_the_server_cannot_read_keeps_the_ui_reading_and_wakes_it(make_client):
    """Un mando de PlayStation no pasa por XInput: la interfaz quieta no debe soltar el suyo y, si ya lo soltó, el servidor
    la despierta (antes ese mando no hacía nada hasta tocar otra cosa)."""
    from orbital.gamepad import GamepadWatcher

    with make_client() as c:
        shell = c.app.state.shell
        watcher = GamepadWatcher(lambda event: None)
        watcher._joysticks = lambda: [(0x17EF, 0x61EB), (0x054C, 0x05C4)]  # Legion (XInput) + DualShock 4
        watcher.devices = {0: (0x17EF, 0x61EB)}
        shell.gamepad = watcher
        assert c.post("/api/ui/pad", json={"listening": False}).json()["others"] is True
        assert watcher.watch_others is True
        c.post("/api/ui/pad", json={"listening": True})
        assert watcher.watch_others is False
def test_diagnostics_groups_games_by_system_not_by_subtitle():
    """Steam partido en «Steam · Sin instalar» y «… · En GeForce NOW»; una app o la tarjeta de Buscar no son juegos."""
    from types import SimpleNamespace as NS

    from orbital.api.diagnostics import library_counts

    items = [NS(category="steam", subtitle="Steam", system=None, source="steam"),
             NS(category="steam", subtitle="Steam · Sin instalar · En GeForce NOW", system=None, source="steam"),
             NS(category="geforcenow", subtitle="GeForce NOW · Epic", system=None, source="geforcenow"),
             NS(category="emulators", subtitle="Nintendo Switch", system="switch", source="switch"),
             NS(category="emulators", subtitle="", system="gba", source="gba"),
             NS(category="apps", subtitle="Steam", system=None, source="steam"),
             NS(category="media", subtitle="Buscar", system=None, source="search")]
    assert library_counts(items) == {"Steam": 2, "GeForce NOW": 1, "Nintendo Switch": 1, "gba": 1}


def test_new_images_and_fonts_go_out_with_their_real_type(make_client):
    """Windows puede no conocer .webp (o decir cualquier cosa de .js): la interfaz los manda con su tipo de verdad."""
    import mimetypes

    from orbital.server import WEB_TYPES, register_web_types
    mimetypes.add_type("application/octet-stream", ".webp")  # como un registro de Windows que no sabe qué es
    mimetypes.add_type("text/plain", ".js")
    register_web_types()
    for ext, kind in WEB_TYPES.items():
        assert mimetypes.guess_type("x" + ext)[0] == kind
    c = make_client()
    assert c.get("/img/consoles/ps4.webp").headers["content-type"] == "image/webp"
    assert c.get("/js/main.js").headers["content-type"].startswith("text/javascript")

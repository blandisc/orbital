"""F1 · el contrato TV ↔ iPhone escrito con respuestas de verdad.

Cada caso llama, con datos de demostración, a una ruta del puerto público que usa la app compañera y guarda lo que
contestó en `tests/fixtures/contract/<nombre>.json` (petición, estado y respuesta). El lado Swift decodifica esos mismos
archivos: si la TV cambia la forma de una respuesta, esta prueba falla hasta que se regeneren a propósito con

    ORBITAL_UPDATE_CONTRACT=1 python -m pytest -q tests/test_contract_fixtures.py

y el cambio queda a la vista en el diff (y en el lado Swift, que también los lee). Lo que cambia en cada corrida (fechas,
ids, llaves, la versión de Orbital, rutas de la carpeta temporal) se normaliza para que el archivo sea estable.
"""

from __future__ import annotations

import json
import os
import re
from pathlib import Path

import pytest
from fastapi.testclient import TestClient
from starlette.requests import Request
from test_companion import _play_episode, _play_movie
from test_foryou import stremio_title

from orbital import companion, rd_requests
from orbital.library import realdebrid
from orbital.server import create_app, create_public_app

CONTRACT_DIR = Path(__file__).parent / "fixtures" / "contract"
UPDATE = os.environ.get("ORBITAL_UPDATE_CONTRACT") == "1"
TUNNEL = {"Authorization": "Bearer secreto"}

# Llaves cuyo valor cambia en cada corrida: se guardan como «<llave>» (si no son None).
VOLATILE = {"tv_id", "device_id", "version", "code", "expires", "expires_at", "started", "seen", "last_seen",
            "added", "at", "created", "updated", "updated_at", "paired", "paired_at", "since_ts", "time", "when",
            "ts", "saved_at", "fetched_at", "id_upgrade", "revision_at", "watched_at", "last_used", "rev_at"}
FIXED = {"days": 30}  # cuenta regresiva que cambia cada día
STAMP = re.compile(r"\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(\.\d+)?(Z|[+-]\d{2}:?\d{2})?")


class User:
    def __init__(self, token, opener=None):
        self.token = token

    def user(self):
        return {"id": 7, "username": "fer", "type": "premium", "expiration": "2099-11-21T18:00:00.000Z"}


def normalize(value, tmp: str, key: str = ""):
    if isinstance(value, dict):
        return {k: normalize(v, tmp, k) for k, v in sorted(value.items())}
    if isinstance(value, list):
        return [normalize(v, tmp) for v in value]
    if key in FIXED and value is not None:
        return FIXED[key]
    stable = (key == "version" and isinstance(value, int)) or (key == "code" and isinstance(value, str)
                                                               and re.fullmatch(r"[a-z_]+", value))
    if key in VOLATILE and value is not None and not isinstance(value, bool) and not stable:
        # «version» entera es de un formato (no la de Orbital); un «code» en minúsculas es un código de error, no uno
        # de emparejar.
        # Mismo tipo que el de verdad (el lado Swift decodifica estos archivos): texto «<llave>», números fijos.
        return f"<{key}>" if isinstance(value, str) else type(value)(1_700_000_000)
    if isinstance(value, str):
        value = value.replace(tmp, "<tmp>").replace(tmp.replace("\\", "/"), "<tmp>")
        value = re.sub(r"([?&])v=\d+", r"\1v=<mtime>", value)  # la fecha del archivo en las direcciones de arte
        return STAMP.sub("<fecha>", value)
    return value


@pytest.fixture
def apps(library, monkeypatch, tmp_path):
    from orbital import gamepad, health, memory, quick, system
    monkeypatch.setattr(quick, "battery", lambda: None)  # la CI de Windows podría tener una batería de verdad
    monkeypatch.setattr(rd_requests.RdRequests, "_torrentio_token", lambda self: "TORRENTIOKEY3F2A")
    monkeypatch.setattr(rd_requests.RdRequests, "watch", lambda self: None)
    monkeypatch.setattr(realdebrid, "RealDebrid", User)
    monkeypatch.setattr(companion.alexa_setup, "tailscale_url", lambda: "https://legion.ts.net")
    monkeypatch.setattr(memory, "usage", lambda limit=6, protect_pids=None: [])
    monkeypatch.setattr(health, "free_ram_mb", lambda: 4096)
    monkeypatch.setattr(system, "wifi", lambda: None)
    monkeypatch.setattr(gamepad, "connected_controllers", list)
    # Qué ventana está al frente depende del escritorio donde corre la prueba (en la CI de Windows es otra): fijo,
    # como en la TV de verdad, con el reproductor abierto él está al frente.
    monkeypatch.setattr(companion, "_front", lambda catalog, shell: "player" if (catalog.launcher.status() or {})
                        .get("id") == "media:player" else "ui")
    main = create_app(library.config, library)
    main.state.play_stremio = lambda body: {"ok": True}  # «Ver en la TV» sin abrir el reproductor de verdad
    main.state.bus.subscribe()  # la interfaz de la TV, conectada a los avisos (una tecla para ella llega: "ui", no "offline")
    local = TestClient(main, base_url="http://127.0.0.1:8710", client=("127.0.0.1", 1))
    public = TestClient(create_public_app(library.config, main), base_url="https://legion.ts.net", client=("127.0.0.1", 2))
    with local:
        yield local, public, main, library, str(tmp_path)


def pair(local, public, main, name="iPhone de Fernando", platform="iphone") -> dict:
    got = public.post("/api/devices/pair", json={"code": main.state.devices.code(), "name": name, "platform": platform})
    assert got.status_code == 200
    return got.json()


def check(name: str, record: dict, tmp: str) -> None:
    path = CONTRACT_DIR / f"{name}.json"
    text = json.dumps(record, ensure_ascii=False, indent=2, sort_keys=True) + "\n"  # la petición la escribe la prueba
    if UPDATE:
        CONTRACT_DIR.mkdir(parents=True, exist_ok=True)
        path.write_text(text, encoding="utf-8")
        return
    assert path.exists(), f"Falta {path.name}: corre ORBITAL_UPDATE_CONTRACT=1 python -m pytest {__file__}"
    saved = path.read_text(encoding="utf-8")
    assert json.loads(saved) == json.loads(text), (
        f"La respuesta de {record['request']['method']} {record['request']['path']} cambió de forma: si es a propósito, "
        f"regenera con ORBITAL_UPDATE_CONTRACT=1 y avisa al lado Swift (tests/fixtures/contract/{path.name})")


def call(client, name, method, path, tmp, headers=TUNNEL, params=None, body=None) -> dict:
    response = client.request(method, path, headers=headers, params=params, json=body)
    record = {"request": {"method": method, "path": path, **({"query": params} if params else {}),
                          **({"body": body} if body is not None else {})},
              "status": response.status_code, "response": normalize(response.json(), tmp)}
    check(name, record, tmp)
    return record["response"]


def flat_routes(routes, prefix: str = ""):
    """Las rutas de verdad, también las de un `include_router` (FastAPI 0.143 las guarda envueltas: las partidas)."""
    for route in routes:
        inner = getattr(route, "original_router", None)
        if inner is not None:
            yield from flat_routes(inner.routes, prefix + (getattr(route.include_context, "prefix", "") or ""))
        elif hasattr(route, "path"):
            yield prefix + route.path, getattr(route, "methods", ()) or ()


def test_every_capability_points_at_routes_that_exist(apps):
    _, public, *_ = apps
    routes = {(method, path) for path, methods in flat_routes(public.app.routes) for method in methods}
    for name, needed in companion.CAPABILITIES.items():
        assert re.fullmatch(r"[a-z_]+", name)
        for method, path in needed:
            assert (method, path) in routes, f"{name}: {method} {path} no existe en el puerto público"


def test_every_route_the_iphone_calls_exists_on_the_public_port(apps):
    """Regla (26 nov 2026): lo que el iPhone le pide a la TV existe en el puerto por el que le habla. «Cómo lo ves» pedía las
    versiones a una ruta que solo existía en el puerto local, y decía «No pude traer las versiones de tu TV» con la TV
    prendida. Se leen las llamadas de verdad del lado Swift (`send("api/…", method: "…")`)."""
    _, public, *_ = apps
    routes = {(method, re.sub(r"\{[^}]+\}", "{}", path)) for path, methods in flat_routes(public.app.routes)
              for method in methods}
    swift = Path(__file__).parents[1] / "ios" / "OrbitalCore" / "Sources"
    calls = {(m.group(2), "/" + re.sub(r"\\\([^)]*\)", "{}", m.group(1)))
             for f in swift.rglob("*.swift") for m in re.finditer(r'send\("(api/[^"]+)", method: "([A-Z]+)"', f.read_text(encoding="utf-8"))}
    assert len(calls) > 20, "se leyeron las llamadas del iPhone"
    missing = sorted(c for c in calls if c not in routes)
    assert not missing, f"El iPhone llama rutas que el puerto público no tiene: {missing}"


def test_ping_and_companion_say_the_contract_version_and_what_the_tv_can_do(apps):
    _, public, _, _, tmp = apps
    ping = call(public, "ping", "GET", "/api/ping", tmp)
    keys = call(public, "companion", "GET", "/api/companion", tmp)
    for got in (ping, keys):
        assert got["api"] == companion.API_VERSION == 1
        assert got["capabilities"] == sorted(companion.CAPABILITIES)
    assert ping["ok"] is True and ping["service"] == "orbital"  # lo de antes sigue igual (Alexa lo busca)
    assert keys["pairing"] == 2 and "tv_id" in keys


def test_now_playing_shapes(apps):
    _, public, _, library, tmp = apps
    call(public, "companion_now", "GET", "/api/companion/now", tmp)
    _play_movie(library)
    call(public, "companion_now_movie", "GET", "/api/companion/now", tmp)
    call(public, "companion_player_toggle", "POST", "/api/companion/player", tmp, body={"action": "toggle"})


def test_now_playing_an_episode(apps):
    _, public, _, library, tmp = apps
    _play_episode(library)
    call(public, "companion_now_episode", "GET", "/api/companion/now", tmp)


def test_player_without_anything_open_is_409_in_words(apps):
    _, public, _, _, tmp = apps
    got = call(public, "companion_player_409", "POST", "/api/companion/player", tmp, body={"action": "toggle"})
    assert "detail" in got


def test_subtitle_choices_shapes(apps):
    """Buscar más subtítulos (28 nov 2026): la lista, poner uno, «Ajustar tiempo» y «Este no quedó»."""
    from test_subtitles_more import OPTIONS, TRACKS

    _, public, _, library, tmp = apps
    call(public, "companion_subtitles_409", "GET", "/api/companion/subtitles", tmp)
    p, mpv = _play_movie(library)
    mpv.props["track-list"] = [dict(t) for t in TRACKS]
    p._subs_lang = "es"
    p.subtitle_search = lambda meta, url: [dict(o) for o in OPTIONS]
    p.fetch_subtitle = lambda url: f"C:/tmp/{url.rsplit('/', 1)[1]}.srt"
    p.auto_sync = lambda path: None
    _mpv_picks_subtitles(mpv)
    listing = call(public, "companion_subtitles", "GET", "/api/companion/subtitles", tmp)
    chosen = listing["candidates"][0]["id"]
    applied = call(public, "companion_subtitles_apply", "POST", "/api/companion/subtitles", tmp, body={"action": "apply", "id": chosen})
    assert applied["selected"] == chosen  # como en la TV de verdad: el que pusiste queda elegido
    call(public, "companion_subtitles_delay", "POST", "/api/companion/subtitles", tmp, body={"action": "delay", "delta": 0.5})
    rejected = call(public, "companion_subtitles_reject", "POST", "/api/companion/subtitles", tmp, body={"action": "reject"})
    assert rejected["selected"] != chosen  # «Este no quedó»: ya está puesto el siguiente


def _mpv_picks_subtitles(mpv) -> None:
    """Como mpv: `sid` elige esa pista y `sub-add … select` agrega una externa ya elegida (el mpv falso solo guardaba)."""
    plain = mpv.command

    def command(*args):
        plain(*args)
        subs = [t for t in mpv.props["track-list"] if t.get("type") == "sub"]
        if args[:2] == ("set_property", "sid"):
            for t in subs:
                t["selected"] = t["id"] == args[2]
        elif args and args[0] == "sub-add":
            for t in subs:
                t["selected"] = False
            new_id = max((t["id"] for t in subs), default=0) + 1
            mpv.props["track-list"].append({"id": new_id, "type": "sub", "external": True, "external-filename": args[1],
                                            "title": args[3] if len(args) > 3 else "", "lang": args[4] if len(args) > 4 else "",
                                            "selected": True})

    mpv.command = command


def test_subtitle_notice_and_no_more_shapes(apps):
    """El aviso «No hay en español; hay en inglés» y «Este no quedó» sin más en tu idioma (`message`)."""
    _, public, _, library, tmp = apps
    p, mpv = _play_movie(library)
    mpv.props["track-list"] = [{"id": 1, "type": "sub", "lang": "eng", "selected": False}]
    p._subs_lang = "es"
    p.subtitle_search = lambda meta, url: [{"url": "https://subs.example/en-1.srt", "lang": "en", "release": None,
                                            "downloads": 50}]
    p.fetch_subtitle = lambda url: f"C:/tmp/{url.rsplit('/', 1)[1]}.srt"
    p.auto_sync = lambda path: None
    _mpv_picks_subtitles(mpv)
    got = call(public, "companion_subtitles_notice", "GET", "/api/companion/subtitles", tmp)
    assert got["notice"] == "No hay en español; hay en inglés"
    call(public, "companion_subtitles_apply_video", "POST", "/api/companion/subtitles", tmp, body={"action": "apply", "id": "t:1"})
    last = call(public, "companion_subtitles_reject_no_more", "POST", "/api/companion/subtitles", tmp, body={"action": "reject"})
    assert last.get("message", "").startswith("No hay más en")
    # Sin internet (o el buscador no contestó): `offline` y el aviso dicen que solo quedan los del video.
    p.subtitle_search = lambda meta, url: None
    gone = call(public, "companion_subtitles_offline", "POST", "/api/companion/subtitles", tmp, body={"action": "search"})
    assert gone["offline"] is True


def test_remote_and_console_shapes(apps):
    _, public, _, _, tmp = apps
    one = call(public, "companion_input", "POST", "/api/companion/input", tmp,
               body={"action": "select", "seq": 1, "session": "s1"})
    assert one["applied_seq"] == 1 and one["applied"] == 1
    batch = call(public, "companion_input_batch", "POST", "/api/companion/input", tmp,
                 body={"actions": ["down", "down", "right"], "seq": 2, "session": "s1"})
    assert batch["targets"] == ["ui", "ui", "ui"] and batch["applied"] == 3
    again = call(public, "companion_input_repeated", "POST", "/api/companion/input", tmp,
                 body={"actions": ["down", "down", "right"], "seq": 2, "session": "s1"})
    assert again["repeated"] is True and again["applied"] == 0 and again["applied_seq"] == 2
    call(public, "companion_text", "POST", "/api/companion/text", tmp, body={"text": "hola", "submit": False})
    call(public, "companion_console", "GET", "/api/companion/console", tmp)
    call(public, "companion_game_409", "POST", "/api/companion/game", tmp, body={"action": "resume"})
    call(public, "companion_inbox_ack", "POST", "/api/companion/inbox/ack", tmp, body={"ids": ["nada"]})


def test_home_network_control_shapes(apps, monkeypatch):
    """CC · remote_lan: el pase de la red de casa (`/api/companion/lan`) y el control por ella (`/control/input`,
    `/control/now`)."""
    from orbital import home_lan

    local, public, main, _, tmp = apps
    monkeypatch.setattr(home_lan, "private_ipv4", lambda: "192.168.1.9")
    public.app.state.lan_port = 8712
    key = {"Authorization": f"Bearer {pair(local, public, main)['key']}"}
    response = public.get("/api/companion/lan", headers=key)
    info = response.json()
    secret = {"pass": "<pass>", "orbital": "<orbital>"}  # al azar en cada corrida
    check("companion_lan", {"request": {"method": "GET", "path": "/api/companion/lan"}, "status": response.status_code,
                            "response": normalize({**info, **secret}, tmp)}, tmp)
    lan = TestClient(home_lan.create_lan_app(public.app), base_url=info["base"], client=("192.168.1.30", 50000))
    passed = {info["header"]: info["pass"]}
    got = call(lan, "control_input", "POST", "/control/input", tmp, headers=passed,
               body={"actions": ["down", "left"], "seq": 1, "session": "s1"})
    assert got["ok"] is True and got["applied_seq"] == 1
    now = call(lan, "control_now", "GET", "/control/now", tmp, headers=passed, params={"since": -1, "wait": 1})
    assert "rev" in now and "ui" in now

    # La espera larga cuyo iPhone ya colgó: solo {"rev", "gone": true} (nadie la lee; el iPhone la ignora si le llega).
    async def hung_up(_request) -> bool:
        return True

    monkeypatch.setattr(Request, "is_disconnected", hung_up)
    gone = call(lan, "control_now_gone", "GET", "/control/now", tmp, headers=passed, params={"since": -1, "wait": 1})
    assert gone["gone"] is True and set(gone) == {"rev", "gone"}
    gone = call(public, "companion_now_gone", "GET", "/api/companion/now", tmp, headers=key, params={"since": -1, "wait": 1})
    assert gone["gone"] is True and set(gone) == {"rev", "gone"}


def test_sync_shapes(apps):
    _, public, _, _, tmp = apps
    call(public, "companion_choices", "POST", "/api/companion/choices", tmp,
         body={"since": 0, "changes": {"tt0386676": {"audio": "es", "base_rev": 0}}})
    call(public, "companion_resume", "POST", "/api/companion/resume", tmp,
         body={"changes": {}, "want": ["tt0386676"]})
    # La versión elegida a mano en el iPhone (`source_chosen`) se guarda y vuelve igual; un iPhone de antes no lo manda
    # y su versión vuelve como puesta por la app (false).
    track = {"off": False, "lang": "es", "title": "Latino", "url": ""}
    got = call(public, "companion_resume_source_chosen", "POST", "/api/companion/resume", tmp,
               body={"changes": {"tt0386676": {"video_id": "tt0386676:2:5", "source": "Torrentio|abc|3", "audio": track,
                                               "subtitle": {"off": True}, "at": 1_700_000_000, "source_chosen": True},
                                 "tt0903747": {"video_id": "tt0903747:1:1", "source": "Torrentio|def|0",
                                               "at": 1_700_000_000}},
                     "want": ["tt0386676", "tt0903747"]})
    assert got["resume"]["tt0386676"]["source_chosen"] is True
    assert got["resume"]["tt0903747"]["source_chosen"] is False
    # SA-2: el audio y los subtítulos que pusiste tú (`chosen`), también «apagados a mano» ({"off": true, "chosen": true}),
    # vuelven igual; lo que puso la regla (false) vuelve como de la regla, y lo que no trae la marca (un aparato de antes),
    # como false.
    got = call(public, "companion_resume_tracks_chosen", "POST", "/api/companion/resume", tmp,
               body={"changes": {"tt0096697": {"video_id": "tt0096697:7:17", "source": "Torrentio|ghi|1",
                                               "audio": {**track, "chosen": True}, "subtitle": {"off": True, "chosen": True},
                                               "at": 1_700_000_000},
                                 "tt1375666": {"video_id": "tt1375666", "source": "Torrentio|jkl|0",
                                               "audio": {"off": False, "lang": "en", "title": "", "url": ""},
                                               "subtitle": {"off": False, "lang": "es", "title": "", "url": "",
                                                            "chosen": False},
                                               "at": 1_700_000_000}},
                     "want": ["tt0096697", "tt1375666"]})
    simpsons, inception = got["resume"]["tt0096697"], got["resume"]["tt1375666"]
    assert simpsons["audio"]["chosen"] is True and simpsons["subtitle"] == {"off": True, "chosen": True}
    assert inception["subtitle"]["chosen"] is False and inception["audio"]["chosen"] is False


def test_foryou_shapes(apps):
    _, public, _, library, tmp = apps
    # Títulos de demostración (lo que Orbital ya trajo de Stremio y lo popular de Cinemeta) para que las listas y el
    # mosaico lleven ítems con su forma de verdad, no listas vacías.
    library.store.replace_source("stremio", [
        stremio_title("tt0903747", "Breaking Bad", continue_=True, video_id="tt0903747:2:6", last=5),
        stremio_title("tt1375666", "Inception", kind="movie", last=9)])
    library.store.replace_source("cinemeta", [stremio_title(f"tt{900 + i}", f"Popular {i}", kind=("movie", "series")[i % 2],
                                                            source="cinemeta") for i in range(4)])
    # El mosaico se acomoda por turno (motor fresco, 6 dic 2026): un reloj fijo para que la muestra no cambie con la hora.
    library.foryou.impressions.clock = lambda: 1_765_000_000.0
    library.foryou.impressions.utc_offset = lambda t: -6 * 3600.0
    call(public, "foryou", "GET", "/api/foryou", tmp)
    call(public, "foryou_list", "GET", "/api/foryou/list", tmp, params={"id": "cinemeta", "kind": "series"})
    call(public, "foryou_list_continue", "GET", "/api/foryou/list", tmp, params={"id": "continue"})
    call(public, "foryou_details", "GET", "/api/foryou/details", tmp, params={"key": "video:tt0386676"})
    call(public, "foryou_dismiss", "POST", "/api/foryou/dismiss", tmp, body={"key": "video:tt0386676"})


def test_platforms_shapes(apps):
    """FR-5 A: tus plataformas por el túnel (el iPhone las lee y las cambia; las mismas de Ajustes › Cuentas en la TV)."""
    _, public, _, _, tmp = apps
    empty = call(public, "foryou_platforms", "GET", "/api/foryou/platforms", tmp)
    assert empty["platforms"] == [] and {c["brand"] for c in empty["choices"]} >= {"netflix", "disney", "hbo", "prime"}
    saved = call(public, "foryou_platforms_put", "PUT", "/api/foryou/platforms", tmp, body={"platforms": ["hbo", "netflix"]})
    assert saved["platforms"] == ["netflix", "hbo"] and saved["fresh"] == ["netflix", "hbo"]
    assert public.put("/api/foryou/platforms", headers=TUNNEL, json={"platforms": ["mubi"]}).status_code == 422
    assert public.put("/api/foryou/platforms", json={"platforms": []}).status_code in (401, 403)


def test_voice_and_play_shapes(apps):
    _, public, _, _, tmp = apps
    call(public, "voice", "POST", "/api/voice", tmp, body={"text": "abre hades", "source": "iphone"})
    call(public, "voice_hints", "GET", "/api/voice/hints", tmp)
    call(public, "stremio_play", "POST", "/api/stremio/play", tmp,
         body={"kind": "series", "id": "tt0386676", "video_id": "tt0386676:2:5", "title": "The Office"})


def test_device_shapes(apps):
    local, public, main, _, tmp = apps
    paired = pair(local, public, main)
    record = {"request": {"method": "POST", "path": "/api/devices/pair",
                          "body": {"code": "<code>", "name": "iPhone de Fernando", "platform": "iphone"}},
              "status": 200, "response": normalize({**paired, "key": "<key>"}, tmp)}  # la llave nueva, al azar
    check("devices_pair", record, tmp)
    key = {"Authorization": f"Bearer {paired['key']}"}
    call(public, "devices", "GET", "/api/devices", tmp, headers=key)
    call(public, "realdebrid", "GET", "/api/realdebrid", tmp, headers=key)
    call(public, "realdebrid_requests", "GET", "/api/realdebrid/requests", tmp, headers=key)
    call(public, "addons", "GET", "/api/addons", tmp, headers=key)
    call(public, "devices_key_required", "GET", "/api/addons", tmp)  # el token del túnel ya no basta


def test_device_upgrade_shapes(apps):
    """CX8-A: un iPhone que aún usa el token de antes pide su llave; la TV pregunta y el iPhone consulta hasta el sí."""
    local, public, main, _, tmp = apps

    def record(name, method, path, response, shown_path=None, body=None, secret=()):
        data = response.json()
        data = {k: (f"<{k}>" if k in secret else v) for k, v in data.items()}
        check(name, {"request": {"method": method, "path": shown_path or path, **({"body": body} if body else {})},
                     "status": response.status_code, "response": normalize(data, tmp)}, tmp)
        return response

    ask = {"name": "iPhone de Fernando", "platform": "iphone"}
    asked = record("devices_upgrade", "POST", "/api/devices/upgrade",
                   public.post("/api/devices/upgrade", headers=TUNNEL, json=ask), body=ask, secret=("id",))
    ident = asked.json()["id"]
    shown = "/api/devices/upgrade/<id>"
    record("devices_upgrade_waiting", "GET", shown, public.get(f"/api/devices/upgrade/{ident}", headers=TUNNEL))
    assert local.post(f"/api/devices/upgrade/{ident}", json={"yes": True}).status_code == 200  # el sí en la TV
    record("devices_upgrade_ok", "GET", shown, public.get(f"/api/devices/upgrade/{ident}", headers=TUNNEL),
           secret=("key", "device_id"))
    record("devices_upgrade_gone", "GET", shown, public.get(f"/api/devices/upgrade/{ident}", headers=TUNNEL))  # una vez
    again = public.post("/api/devices/upgrade", headers=TUNNEL, json=ask).json()["id"]
    assert local.post(f"/api/devices/upgrade/{again}", json={"yes": False}).status_code == 200
    record("devices_upgrade_denied", "GET", shown, public.get(f"/api/devices/upgrade/{again}", headers=TUNNEL))


def test_art_shapes(apps):
    """El arte de un juego para el iPhone: la imagen tal cual (con su tipo y caché) o un 404 si no tiene."""
    _, public, _, library, tmp = apps
    item = library.get("steam:367520")
    assert item is not None
    png = Path(tmp) / "portada.png"
    png.write_bytes(b"\x89PNG\r\n\x1a\n" + b"\0" * 32)
    item.art_path = str(png)

    def record(name, path, params=None):
        got = public.get(path, headers=TUNNEL, params=params)
        is_json = got.headers.get("content-type", "").startswith("application/json")
        response = normalize(got.json(), tmp) if is_json else {
            "content_type": got.headers.get("content-type"), "cache_control": got.headers.get("cache-control"),
            "bytes": len(got.content)}
        check(name, {"request": {"method": "GET", "path": path, **({"query": params} if params else {})},
                     "status": got.status_code, "response": response}, tmp)

    record("art", "/api/art/steam:367520", {"kind": "cover"})
    record("art_missing", "/api/art/steam:367520", {"kind": "logo"})


def test_game_files_shapes(tmp_path, monkeypatch):
    """NB4 / fase 1: la lista de archivos de un juego que baja el iPhone, con el sha256 de cada uno y la huella del juego.
    Con su propia TV de prueba (la biblioteca común no trae juegos de GBA)."""
    from orbital.catalog import Catalog
    from orbital.config import parse_config
    from tests.conftest import FakeLauncher

    monkeypatch.setenv("ORBITAL_CONFIG", str(tmp_path / "config.yaml"))  # la libreta de huellas, aquí y no en la tuya
    roms = tmp_path / "gba"
    roms.mkdir()
    (roms / "Pokemon - Esmeralda (USA).gba").write_bytes(b"esmeralda" * 100)
    cfg = parse_config({"server": {"token": "secreto"}, "esde": {"enabled": False}, "detect": {"enabled": False},
                        "steam": {"path": str(tmp_path / "nada")},
                        "emulators": [{"id": "gba", "name": "Game Boy Advance", "executable": "mgba", "system": "gba",
                                       "args": ["-f", "{rom}"], "rom_dirs": [str(roms)], "extensions": ["gba"]}]})
    library = Catalog(cfg, FakeLauncher())
    library.refresh()
    monkeypatch.setattr(companion.alexa_setup, "tailscale_url", lambda: "https://legion.ts.net")
    main = create_app(cfg, library)
    local = TestClient(main, base_url="http://127.0.0.1:8710", client=("127.0.0.1", 1))
    public = TestClient(create_public_app(cfg, main), base_url="https://legion.ts.net", client=("127.0.0.1", 2))
    with local:
        key = {"Authorization": f"Bearer {pair(local, public, main)['key']}"}
        game_id = next(i.id for i in library.items() if i.category == "emulators")
        # Fase 4: el iPhone pide paquetes (un juego de un archivo no trae ninguno: `packs` vacío).
        response = public.get("/api/companion/games/files", headers=key, params={"id": game_id, "packs": "1"})
        body = json.loads(json.dumps(response.json()).replace(game_id, "emu:gba:<id>"))
        for f in body["files"]:
            f["mtime"] = 1_700_000_000  # la fecha del archivo cambia en cada corrida; la huella no la usa
        record = {"request": {"method": "GET", "path": "/api/companion/games/files", "query": {"id": "emu:gba:<id>", "packs": "1"}},
                  "status": response.status_code, "response": normalize(body, str(tmp_path))}
        check("companion_game_files", record, str(tmp_path))


def test_switch_prep_shapes(tmp_path, monkeypatch):
    """Switch sin emulador (14 dic 2026): lo que leen el iPhone y la Mac cuando el pedido lo hizo la TV (`asked_by: "tv"`)
    y cuando la Mac dice que un juego no se puede convertir (`no-convertible`, con su porqué en `detail`). Revisión del iPhone
    (14 dic 2026): la lista trae `now` (la hora de la TV) y cada pedido su `motivo`; la Mac manda `asked` y `motivo`, y un
    aviso de un pedido que ya es otro recibe 409."""
    from orbital import phone_games
    from orbital.catalog import Catalog
    from orbital.config import parse_config
    from tests.conftest import FakeLauncher
    monkeypatch.setenv("ORBITAL_CONFIG", str(tmp_path / "config.yaml"))
    monkeypatch.setattr(phone_games, "_ryujinx_roots", lambda item: [])  # no leer el Ryujinx de esta máquina
    roms = tmp_path / "switch"
    roms.mkdir()
    (roms / "Luigi's Mansion 3.nsp").write_bytes(b"nsp")
    cfg = parse_config({"server": {"token": "secreto"}, "esde": {"enabled": False}, "detect": {"enabled": False},
                        "steam": {"path": str(tmp_path / "nada")},
                        "emulators": [{"id": "switch", "name": "Nintendo Switch", "executable": "ryujinx", "system": "switch",
                                       "args": ["{rom}"], "rom_dirs": [str(roms)], "extensions": ["nsp"]}]})
    library = Catalog(cfg, FakeLauncher())
    library.refresh()
    monkeypatch.setattr(companion.alexa_setup, "tailscale_url", lambda: "https://legion.ts.net")
    main = create_app(cfg, library)
    local = TestClient(main, base_url="http://127.0.0.1:8710", client=("127.0.0.1", 1))
    public = TestClient(create_public_app(cfg, main), base_url="https://legion.ts.net", client=("127.0.0.1", 2))

    def shape(value, game_id):
        text = json.dumps(value).replace(game_id, "emu:switch:<id>")
        body = json.loads(text)
        if "now" in body:
            body["now"] = 1_700_000_000
        for entry in body.get("games", [body] if "id" in body else []):
            entry.update(asked=1_700_000_000, changed=1_700_000_000)
        return normalize(body, str(tmp_path))

    with local:
        phone = {"Authorization": f"Bearer {pair(local, public, main)['key']}"}
        mac = {"Authorization": f"Bearer {pair(local, public, main, 'Mac de Fernando', 'mac')['key']}"}
        game_id = next(i.id for i in library.items() if i.category == "emulators")
        assert local.post("/api/phone-games/prepare", json={"id": game_id}).status_code == 200  # «Bajar al iPhone» en la TV
        listed = public.get("/api/companion/games/prepare", headers=phone)
        check("companion_switch_prep", {"request": {"method": "GET", "path": "/api/companion/games/prepare"},
                                        "status": listed.status_code, "response": shape(listed.json(), game_id)}, str(tmp_path))
        asked = listed.json()["games"][0]["asked"]
        path = "/api/companion/games/prepare/state"

        def said(name, body):
            got = public.post(path, json=body, headers=mac)
            sent = {**body, "id": "emu:switch:<id>", **({"asked": 1_700_000_000} if "asked" in body else {})}
            check(name, {"request": {"method": "POST", "path": path, "body": sent}, "status": got.status_code,
                         "response": shape(got.json(), game_id)}, str(tmp_path))

        said("companion_switch_prep_state", {"id": game_id, "state": "convirtiendo", "progress": 0.4, "asked": asked})
        said("companion_switch_prep_stale", {"id": game_id, "state": "lista", "asked": asked - 60})
        said("companion_switch_prep_no_convertible",
             {"id": game_id, "state": "no-convertible", "detail": "Este juego usa algo que tu Mac aún no sabe convertir",
              "motivo": "no-convertible", "asked": asked})


def test_saves_honest_shapes(apps):
    """Partidas honestas (14 dic 2026): `updated` es la fecha del contenido con `origin` y `orphans`; al subir, `played_at`
    y la partida en blanco que no pisa una con avance (409 `reason` «blank», salvo `allow_blank`); regresar una anterior
    contesta su huella, fecha y origen. Contratos `saves_*`."""
    import io
    import zipfile

    from orbital.saves import SaveConfig, SaveStore

    local, public, main, _, tmp = apps
    gba = Path(tmp) / "gba"
    gba.mkdir()
    save = "Kirby & The Amazing Mirror (USA).sav"
    (gba / "Kirby & The Amazing Mirror (USA).gba").write_bytes(b"rom")
    (gba / save).write_bytes(b"tv" * 16)
    (gba / "Kirby & the Amazing Mirror.sav").write_bytes(b"otra" * 8)  # huérfana: mismo juego, otro nombre
    os.utime(gba / save, (1_700_000_000, 1_700_000_000))
    main.state.deps.extra["saves"] = SaveStore([SaveConfig(id="gba-kirby", name="Kirby & The Amazing Mirror",
                                                           root=str(gba), include=[save])], Path(tmp) / "partidas")
    key = {"Authorization": f"Bearer {pair(local, public, main)['key']}"}
    stamp = re.compile(r"\d{8}-\d{6}-")

    def zipped(data: bytes) -> bytes:
        buf = io.BytesIO()
        with zipfile.ZipFile(buf, "w") as z:
            z.writestr(save, data)
        return buf.getvalue()

    def record(name, method, path, response, params=None, body=None):
        got = json.loads(stamp.sub("<sello>-", json.dumps(response.json())))
        for entry in got.get("history", []):
            entry["saved"] = 1_700_000_000.0
        check(name, {"request": {"method": method, "path": path, **({"query": params} if params else {}),
                                 **({"body": body} if body is not None else {})},
                     "status": response.status_code, "response": normalize(got, tmp)}, tmp)
        return response.json()

    path = "/api/saves/gba-kirby"
    info = record("saves_info", "GET", path, public.get(path, headers=key))
    assert info["origin"] == "tv" and info["updated"] == 1_700_000_000 and info["blank"] is False
    assert [o["name"] for o in info["orphans"]] == ["Kirby & the Amazing Mirror.sav"]
    played = {"base": info["hash"], "played_at": 1_700_100_000}
    sent = public.put(f"{path}/bundle", params=played, content=zipped(b"ip" * 16), headers=key)
    up = record("saves_upload", "PUT", f"{path}/bundle", sent, params=played, body=f"<zip: {save}>")
    assert up["origin"] == "iphone" and up["updated"] == 1_700_100_000
    blank = {"base": up["hash"], "force": True}
    sent = public.put(f"{path}/bundle", params=blank, content=zipped(b"\xff" * 32), headers=key)
    refused = record("saves_upload_blank", "PUT", f"{path}/bundle", sent, params=blank, body=f"<zip: {save}, en blanco>")
    assert sent.status_code == 409 and refused["detail"]["reason"] == "blank"
    stale = {"base": "huella-vieja"}
    sent = public.put(f"{path}/bundle", params=stale, content=zipped(b"otra" * 8), headers=key)
    record("saves_upload_conflict", "PUT", f"{path}/bundle", sent, params=stale, body=f"<zip: {save}>")
    assert sent.status_code == 409
    after = record("saves_info_history", "GET", path, public.get(path, headers=key))
    back = {"name": after["history"][0]["name"]}
    sent = public.post(f"{path}/restore", json=back, headers=key)
    restored = record("saves_restore", "POST", f"{path}/restore", sent, body={"name": "<sello>-<huella>.zip"})
    assert restored["origin"] == "restore" and restored["updated"] == 1_700_000_000

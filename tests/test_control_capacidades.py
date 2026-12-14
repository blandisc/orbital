"""CC · el control del iPhone (Fernando, 13 dic 2026: «el control no refleja lo que está en la TV y a veces se atrasa»).

Lo que la TV le dio al iPhone para no adivinar: teclas en lote y sin repetir (`remote_batch`), una revisión de lo que se ve
(`remote_rev`), esperar a que cambie sin sondear (`remote_wait`), el control por la red de casa (`remote_lan`), la verdad de
lo que hay al frente (`remote_truth`) y los controles al momento (`players_live`)."""

from __future__ import annotations

import asyncio
import threading
import time
from types import SimpleNamespace
from unittest.mock import ANY

import pytest
from fastapi.testclient import TestClient

from orbital import companion, home_lan
from orbital.companion_live import MAX_WAITERS, SEQ_DEVICES, Live
from orbital.server import create_app, create_public_app

AUTH = {"Authorization": "Bearer secreto"}


@pytest.fixture
def tv(library, monkeypatch):
    main = create_app(library.config, library)
    local = TestClient(main, base_url="http://127.0.0.1:8710", client=("127.0.0.1", 1))
    public = TestClient(create_public_app(library.config, main), base_url="https://legion.ts.net", client=("127.0.0.1", 2))
    monkeypatch.setattr(companion, "_front", lambda catalog, shell: "ui")
    with local, public:
        yield SimpleNamespace(main=main, local=local, public=public, library=library)


def _ui_events(tv) -> list:
    events: list = []
    tv.library.events.subscribe(lambda e: events.append(e["action"]) if e.get("type") == "input" else None)
    return events


def test_the_tv_says_what_the_control_can_use(tv):
    caps = tv.public.get("/api/ping", headers=AUTH).json()["capabilities"]
    for name in ("remote_batch", "remote_rev", "remote_wait", "remote_lan", "remote_truth", "players_live"):
        assert name in caps


@pytest.mark.reloj
def test_keys_in_a_batch_go_in_order_and_a_retry_is_not_applied_twice(tv):
    tv.main.state.bus.subscribe()  # la interfaz de la TV, conectada
    sent = _ui_events(tv)
    headers = {**AUTH, "X-Orbital-Device-Id": "AAA-1"}
    got = tv.public.post("/api/companion/input", json={"actions": ["down", "down", "right"], "seq": 7}, headers=headers).json()
    assert got["ok"] is True and got["target"] == "ui" and got["applied_seq"] == 7 and got["applied"] == 3
    assert got["targets"] == ["ui", "ui", "ui"] and isinstance(got["ui_rev"], int)
    assert sent == ["down", "down", "right"]
    again = tv.public.post("/api/companion/input", json={"actions": ["down", "down", "right"], "seq": 7}, headers=headers).json()
    older = tv.public.post("/api/companion/input", json={"action": "select", "seq": 5}, headers=headers).json()
    assert again["repeated"] and again["applied"] == 0 and again["applied_seq"] == 7 and older["applied_seq"] == 7
    assert sent == ["down", "down", "right"], "un reintento no mueve dos veces"
    # Otro aparato (o otra sesión de la app) lleva su propia cuenta.
    other = tv.public.post("/api/companion/input", json={"action": "select", "seq": 1}, headers={**AUTH, "X-Orbital-Device-Id": "BBB-2"})
    fresh = tv.public.post("/api/companion/input", json={"action": "back", "seq": 1, "session": "s2"}, headers=headers)
    assert other.json()["applied"] == 1 and fresh.json()["applied"] == 1 and sent[-2:] == ["select", "back"]
    # Un botón que no existe no aplica nada del lote.
    assert tv.public.post("/api/companion/input", json={"actions": ["down", "boom"], "seq": 9}, headers=headers).status_code == 400
    assert tv.public.post("/api/companion/input", json={"actions": ["x"] * 21}, headers=headers).status_code == 422
    # Un iPhone de antes (una tecla, sin seq) sigue igual.
    assert tv.public.post("/api/companion/input", json={"action": "up"}, headers=AUTH).json()["ok"] is True


@pytest.mark.reloj
def test_input_tells_the_truth_about_where_the_key_went(tv, monkeypatch):
    sent = _ui_events(tv)
    got = tv.public.post("/api/companion/input", json={"action": "down"}, headers=AUTH).json()
    assert got["ok"] is False and got["target"] == "offline" and "no está conectada" in got["detail"]
    assert sent == [], "sin interfaz escuchando no se finge que llegó"
    tv.main.state.bus.subscribe()
    monkeypatch.setattr(companion, "_front", lambda catalog, shell: "other")
    got = tv.public.post("/api/companion/input", json={"action": "down"}, headers=AUTH).json()
    assert got == {**got, "ok": False, "target": "other"} and "otra ventana" in got["detail"] and sent == []
    homes = []
    monkeypatch.setattr(tv.main.state.shell, "home", lambda: homes.append(1))
    got = tv.public.post("/api/companion/input", json={"action": "home"}, headers=AUTH).json()
    assert got["ok"] is True and got["target"] == "ui" and homes == [1], "Inicio trae Orbital"
    monkeypatch.setattr(companion, "_front", lambda catalog, shell: "game")
    got = tv.public.post("/api/companion/input", json={"action": "select"}, headers=AUTH).json()
    assert got["ok"] is False and got["target"] == "game"


def test_another_window_or_a_game_in_front_is_what_the_control_sees(library):
    shell = SimpleNamespace(win=SimpleNamespace(foreground=lambda: 5), is_orbital=lambda hwnd: False)
    library.launcher.status = lambda: None
    assert companion._front(library, shell) == "other"
    ui = companion.ui_state(library, shell, {"screen": "home", "legend": {"select": "Ver"}, "focus": {"title": "x"}})
    assert ui["screen"] == "other" and ui["legend"] == {} and ui["focus"] is None
    library.launcher.status = lambda: {"id": "steam:1145360", "title": "Hades"}
    assert companion._front(library, shell) == "game"
    assert companion.ui_state(library, shell, {"screen": "games"})["screen"] == "game", "ya no repite la última pantalla"


def test_every_ui_report_is_a_new_revision_with_its_time(tv):
    first = tv.public.get("/api/companion/now", headers=AUTH).json()
    tv.local.post("/api/ui/state", json={"screen": "title"})
    second = tv.public.get("/api/companion/now", headers=AUTH).json()
    assert second["rev"] > first["rev"] and first["rev"] < second["ui"]["rev"] <= second["rev"] and second["ui"]["at"] > 0
    tv.local.post("/api/ui/state", json={"screen": "title", "focus": {"title": "Dune"}})  # solo cambió el foco
    assert tv.public.get("/api/companion/now", headers=AUTH).json()["rev"] > second["rev"]
    # Nada cambió: la misma revisión.
    assert tv.public.get("/api/companion/now", headers=AUTH).json()["rev"] == tv.public.get("/api/companion/now", headers=AUTH).json()["rev"]


@pytest.mark.reloj
def test_waiting_answers_as_soon_as_the_tv_changes(tv):
    rev = tv.public.get("/api/companion/now", headers=AUTH).json()["rev"]
    got: dict = {}

    def wait() -> None:
        started = time.monotonic()
        got["now"] = tv.public.get(f"/api/companion/now?since={rev}&wait=10", headers=AUTH).json()
        got["took"] = time.monotonic() - started

    waiter = threading.Thread(target=wait)
    waiter.start()
    time.sleep(.4)
    assert waiter.is_alive(), "sin cambios, espera"
    tv.local.post("/api/ui/state", json={"screen": "settings"})
    waiter.join(5)
    assert got["took"] < 3 and got["now"]["rev"] > rev and got["now"]["ui"]["screen"] == "settings"
    # Sin cambios, contesta al vencerse con la misma revisión.
    started = time.monotonic()
    same = tv.public.get(f"/api/companion/now?since={got['now']['rev']}&wait=1", headers=AUTH).json()
    assert 0.8 < time.monotonic() - started < 3 and same["rev"] == got["now"]["rev"]
    # Una revisión que la TV no conoce (se reinició): contesta ya.
    started = time.monotonic()
    tv.public.get("/api/companion/now?since=99999&wait=10", headers=AUTH)
    assert time.monotonic() - started < 1


@pytest.mark.reloj
def test_waiting_notices_what_the_interface_does_not_report(tv, monkeypatch):
    """El volumen (o lo que suena, o la ventana al frente) no lo reporta la interfaz: quien espera lo mira cada segundo."""
    from orbital.server import public as public_module

    level = {"level": 30, "muted": False}
    monkeypatch.setattr(public_module, "_volume", lambda: dict(level))
    rev = tv.public.get("/api/companion/now", headers=AUTH).json()["rev"]
    threading.Timer(.3, lambda: level.update(level=45)).start()
    started = time.monotonic()
    got = tv.public.get(f"/api/companion/now?since={rev}&wait=8", headers=AUTH).json()
    assert time.monotonic() - started < 4 and got["rev"] > rev and got["volume"]["level"] == 45


@pytest.mark.reloj
def test_waiting_does_not_hold_a_thread_from_the_keys(tv):
    """Diez iPhones esperando no le quitan sus hilos a las teclas (el carril del control tiene ocho)."""
    tv.main.state.bus.subscribe()
    rev = tv.public.get("/api/companion/now", headers=AUTH).json()["rev"]
    waiters = [threading.Thread(target=lambda: tv.public.get(f"/api/companion/now?since={rev}&wait=3", headers=AUTH))
               for _ in range(10)]
    for w in waiters:
        w.start()
    time.sleep(.3)
    started = time.monotonic()
    assert tv.public.post("/api/companion/input", json={"action": "down"}, headers=AUTH).json()["ok"] is True
    assert time.monotonic() - started < 1
    for w in waiters:
        w.join(10)


def test_live_wakes_waiters_from_another_loop_and_remembers_each_device():
    live = Live()
    applying = (3, "", False, "", True)  # C5: mientras se aplica, un reintento no dice «ok»
    assert live.claim("a", 3) is None and live.claim("a", 3) == applying and live.claim("a", 2) == applying
    live.applied("a", 3, "ui")
    assert live.claim("a", 3) == (3, "ui", True, "", False) and live.claim("a", 4) is None and live.claim("b", 1) is None

    async def wait() -> bool:
        return await live.wait(live.rev, 5)

    loop = asyncio.new_event_loop()
    try:
        threading.Timer(.2, live.bump).start()  # desde otro hilo (como el puerto local)
        started = time.monotonic()
        assert loop.run_until_complete(wait()) is True and time.monotonic() - started < 2
    finally:
        loop.close()
    assert live.observe({"x": 1}) == live.rev, "la primera lectura solo queda de referencia"
    before = live.rev
    assert live.observe({"x": 1}) == before and live.observe({"x": 2}) == before + 1


@pytest.mark.reloj
def test_a_retried_key_that_did_not_arrive_still_says_it_did_not(tv, monkeypatch):
    """Revisión del 14 dic 2026: si se pierde la respuesta a una tecla que no llegó (otra ventana al frente) y el iPhone
    reintenta con la misma `seq`, antes contestaba «ok». Ahora contesta lo mismo que la primera vez."""
    tv.main.state.bus.subscribe()
    sent = _ui_events(tv)
    monkeypatch.setattr(companion, "_front", lambda catalog, shell: "other")
    headers = {**AUTH, "X-Orbital-Device-Id": "CCC-3"}
    first = tv.public.post("/api/companion/input", json={"action": "down", "seq": 4}, headers=headers).json()
    again = tv.public.post("/api/companion/input", json={"action": "down", "seq": 4}, headers=headers).json()
    assert first["ok"] is False and first["target"] == "other"
    assert again["repeated"] and again["ok"] is False and again["target"] == "other" and again["applied"] == 0
    assert again["detail"] == first["detail"] and "otra ventana" in again["detail"] and sent == []
    monkeypatch.setattr(companion, "_front", lambda catalog, shell: "ui")
    fine = tv.public.post("/api/companion/input", json={"action": "down", "seq": 5}, headers=headers).json()
    repeat = tv.public.post("/api/companion/input", json={"action": "down", "seq": 5}, headers=headers).json()
    assert fine["ok"] is True and repeat == {"ok": True, "target": "ui", "applied_seq": 5, "ui_rev": ANY, "applied": 0,
                                             "repeated": True}
    assert sent == ["down"]


def test_a_retry_while_the_key_is_in_flight_or_failed_never_says_ok(tv, monkeypatch):
    """C5: un reintento mientras la primera aún se aplica contesta `pending` (no «ok»); si la primera falló con un 400,
    el reintento contesta que no llegó (antes quedaba como aplicada bien)."""
    headers = {**AUTH, "X-Orbital-Device-Id": "CCC-5"}
    calls = []

    def boom(catalog, shell, action, **kw):
        calls.append(action)
        if len(calls) == 1:  # a media tecla, llega el reintento
            again = tv.public.post("/api/companion/input", json={"action": "down", "seq": 7}, headers=headers).json()
            assert again["ok"] is False and again["pending"] is True and again["repeated"] and again["applied"] == 0
            assert again["detail"]
        raise ValueError("No se pudo")

    monkeypatch.setattr(companion, "_front", lambda catalog, shell: "ui")
    monkeypatch.setattr(companion, "remote_input", boom)
    first = tv.public.post("/api/companion/input", json={"action": "down", "seq": 7}, headers=headers)
    assert first.status_code == 400 and calls == ["down"]
    again = tv.public.post("/api/companion/input", json={"action": "down", "seq": 7}, headers=headers).json()
    assert again["ok"] is False and again["repeated"] and again["detail"] == "No se pudo" and "pending" not in again
    assert calls == ["down"], "el reintento no se vuelve a aplicar"


def test_a_device_still_typing_is_never_forgotten_for_newer_ones():
    """LRU: la memoria de `seq` olvida al que lleva más sin usarse, no al que llegó primero (antes, tras 64 sesiones
    nuevas se olvidaba una viva y su reintento se aplicaba dos veces)."""
    live = Live()
    assert live.claim("vivo", 1) is None
    for i in range(SEQ_DEVICES - 1):
        assert live.claim(f"viejo{i}", 1) is None
    assert live.claim("vivo", 2) is None, "sigue tecleando"
    for i in range(SEQ_DEVICES - 1):
        assert live.claim(f"nuevo{i}", 1) is None
    assert live.claim("vivo", 2) == (2, "", False, "", True), "su reintento no se aplica otra vez"
    assert live.claim("viejo0", 1) is None, "el que no se usó, se olvidó"


def test_a_wait_whose_iphone_hung_up_frees_its_place():
    """Starlette no cancela la espera cuando el iPhone cierra la conexión: quien espera lo mira cada segundo y se va."""
    live = Live()

    async def hung_up() -> bool:
        return True

    async def still_there() -> bool:
        return False

    async def run() -> tuple[list[bool], int, bool]:
        started = time.monotonic()
        gone = await asyncio.gather(*(live.wait(live.rev, 20, gone=hung_up) for _ in range(MAX_WAITERS + 8)))
        assert time.monotonic() - started < 3, "no esperan los 20 s"
        free = live.waiting
        asyncio.get_running_loop().call_later(.3, live.bump)
        return list(gone), free, await live.wait(live.rev, 5, gone=still_there)

    loop = asyncio.new_event_loop()
    try:
        gone, free, woke = loop.run_until_complete(run())
    finally:
        loop.close()
    assert gone == [False] * (MAX_WAITERS + 8) and free == 0
    assert woke is True, "el siguiente sí encuentra lugar y despierta con el cambio"


@pytest.mark.reloj
def test_the_now_route_stops_waiting_when_the_iphone_hangs_up(tv):
    """La misma espera de `/api/companion/now` y `/control/now` (la de la red de casa): un iPhone que colgó no la sostiene."""
    rev = tv.public.get("/api/companion/now", headers=AUTH).json()["rev"]
    live = tv.main.state.companion_live

    class Gone:
        async def is_disconnected(self) -> bool:
            return True

    async def run() -> tuple[dict, float, int]:
        started = time.monotonic()
        got = await tv.public.app.state.control_now(Gone(), rev, 20, "lan")
        return got, time.monotonic() - started, live.waiting

    loop = asyncio.new_event_loop()
    try:
        got, took, waiting = loop.run_until_complete(run())
    finally:
        loop.close()
    assert got["gone"] is True and took < 3 and waiting == 0


def test_the_state_key_ignores_what_changes_by_itself():
    base = {"playing": {"title": "Dune", "position": 10, "duration": 100, "paused": False}, "game": None,
            "ui": {"screen": "player", "rev": 3, "at": 1.0}, "volume": {"level": 5}, "players": [], "inbox": []}
    moved = {**base, "playing": {**base["playing"], "position": 11}, "ui": {**base["ui"], "rev": 4, "at": 2.0}}
    assert companion.state_key(base) == companion.state_key(moved)
    paused = {**base, "playing": {**base["playing"], "paused": True}}
    assert companion.state_key(base) != companion.state_key(paused)


@pytest.mark.reloj
def test_the_control_goes_over_the_home_network_with_a_device_pass(tv, monkeypatch):
    app = tv.public.app
    monkeypatch.setattr(home_lan, "private_ipv4", lambda: "192.168.1.9")
    got = tv.main.state.devices.pair(tv.main.state.devices.code(), "iPhone", "iphone")
    key = {"Authorization": f"Bearer {got['key']}"}
    assert tv.public.get("/api/companion/lan", headers=key).status_code == 404, "sin servidor de casa: por Funnel"
    assert tv.public.get("/api/companion", headers=key).json()["lan"] is None
    app.state.lan_port = 8712
    assert tv.public.get("/api/companion/lan", headers=AUTH).status_code == 401, "solo con la llave del aparato"
    info = tv.public.get("/api/companion/lan", headers=key).json()
    assert info["base"] == "http://192.168.1.9:8712" and info["header"] == "X-Orbital-Pass" and info["expires"] > time.time()
    assert tv.public.get("/api/companion", headers=key).json()["lan"]["orbital"] == info["orbital"]
    lan = TestClient(home_lan.create_lan_app(app), base_url=info["base"], client=("192.168.1.30", 50000))
    tv.main.state.bus.subscribe()
    sent = _ui_events(tv)
    passed = {"X-Orbital-Pass": info["pass"]}
    assert lan.get("/hola").json() == {"orbital": info["orbital"]}
    got = lan.post("/control/input", json={"actions": ["down", "left"], "seq": 1}, headers=passed).json()
    assert got["ok"] and got["applied_seq"] == 1 and sent == ["down", "left"]
    # El mismo aparato por Funnel con la misma seq: ya se aplicó.
    assert tv.public.post("/api/companion/input", json={"action": "down", "seq": 1}, headers=key).json()["repeated"]
    now = lan.get(f"/control/now?since={got['ui_rev'] - 1}&wait=5", headers=passed).json()
    assert "rev" in now and "ui" in now
    # Sin pase, con otro, con la llave por aquí, desde fuera o con el aparato quitado: no.
    assert lan.post("/control/input", json={"action": "down"}).status_code == 403
    assert lan.post("/control/input", json={"action": "down"}, headers={"X-Orbital-Pass": info["pass"] + "x"}).status_code == 403
    assert lan.post("/control/input", json={"action": "down"}, headers={**passed, **key}).status_code == 403
    outside = TestClient(home_lan.create_lan_app(app), base_url=info["base"], client=("8.8.8.8", 1))
    assert outside.get("/control/now", headers=passed).status_code == 403
    assert lan.post("/control/text", json={"text": "x"}, headers=passed).status_code == 404, "escribir, solo por Funnel"
    tv.main.state.devices.remove(got_id := tv.main.state.devices.listing()[0]["device_id"])
    assert got_id and lan.post("/control/input", json={"action": "down"}, headers=passed).status_code == 403
    assert sent == ["down", "left"]


def test_a_control_pass_never_opens_a_file_and_expires():
    clock = [1000.0]
    passes = home_lan.Passes(clock=lambda: clock[0])
    token = passes.issue_control("a" * 32, ttl=60)
    assert passes.control_device(token) == "a" * 32
    expires, mac = token.split(".")[1:]
    assert not passes.check("a" * 32, "", "", f"{expires}.{mac}"), "no vale como pase de archivo"
    clock[0] += 61
    assert passes.control_device(token) is None

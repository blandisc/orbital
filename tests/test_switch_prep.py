"""NS-1 (IN-A · LL-A · MC-A, 2 dic 2026): el iPhone pide «Preparar» un juego de Switch, la Mac lo convierte y dice cómo va.
La Mac se empareja solo para esto: fuera de bajar juegos y de esta lista, su llave no abre nada."""

from __future__ import annotations

import time

from fastapi.testclient import TestClient

from orbital import companion, switch_prep
from orbital.catalog import Catalog
from orbital.config import parse_config
from orbital.server import create_app, create_public_app
from tests.conftest import FakeLauncher


def _apps(tmp_path, monkeypatch):
    monkeypatch.setenv("ORBITAL_CONFIG", str(tmp_path / "config.yaml"))
    switch, gba = tmp_path / "switch", tmp_path / "gba"
    switch.mkdir()
    gba.mkdir()
    (switch / "Luigi's Mansion 3.nsp").write_bytes(b"nsp")
    (gba / "Pokemon - Esmeralda (USA).gba").write_bytes(b"gba")
    cfg = parse_config({"server": {"token": "secreto"}, "esde": {"enabled": False}, "detect": {"enabled": False},
                        "steam": {"path": str(tmp_path / "nada")},
                        "emulators": [
                            {"id": "switch", "name": "Nintendo Switch", "executable": "ryujinx", "args": ["{rom}"],
                             "rom_dirs": [str(switch)], "extensions": ["nsp"]},
                            {"id": "gba", "name": "Game Boy Advance", "executable": "mgba", "args": ["{rom}"],
                             "rom_dirs": [str(gba)], "extensions": ["gba"]}]})
    library = Catalog(cfg, FakeLauncher())
    library.refresh()
    monkeypatch.setattr(companion.alexa_setup, "tailscale_url", lambda: "https://legion.ts.net")
    main = create_app(cfg, library)
    local = TestClient(main, base_url="http://127.0.0.1:8710", client=("127.0.0.1", 1))
    public = TestClient(create_public_app(cfg, main), base_url="https://legion.ts.net", client=("127.0.0.1", 2))
    return main, local, public


def test_the_mac_pairs_only_to_prepare_games(tmp_path, monkeypatch):
    main, local, public = _apps(tmp_path, monkeypatch)
    with local:
        mac = {"Authorization": f"Bearer {main.state.devices.pair(main.state.devices.code(), 'Mac', 'mac')['key']}"}
        phone = {"Authorization": f"Bearer {main.state.devices.pair(main.state.devices.code(), 'iPhone', 'iphone')['key']}"}
        games = {g["title"]: g["id"] for g in public.get("/api/companion/games", headers=phone).json()["games"]}
        lm3, emerald = games["Luigi's Mansion 3"], games["Pokemon - Esmeralda"]

        # Lo único que abre su llave: bajar juegos y la lista de preparar.
        assert public.get("/api/ping", headers=mac).status_code == 200
        assert public.get(f"/api/companion/games/files?id={lm3}", headers=mac).status_code == 200
        assert public.get("/api/companion/games/prepare", headers=mac).status_code == 200
        for path in ("/api/companion/games", "/api/addons", "/api/devices", "/api/realdebrid", "/api/companion/games/lan"):
            assert public.get(path, headers=mac).status_code == 403, path

        # El iPhone pide; solo los de Switch; la Mac no pide.
        assert public.post("/api/companion/games/prepare", json={"id": emerald}, headers=phone).status_code == 409
        assert public.post("/api/companion/games/prepare", json={"id": lm3}, headers=mac).status_code == 403
        asked = public.post("/api/companion/games/prepare", json={"id": lm3}, headers=phone).json()
        assert (asked["state"], asked["phone"], asked["title"]) == ("pedido", "lm3", "Luigi's Mansion 3")

        # Solo la Mac dice cómo va; el iPhone lo lee.
        state = {"id": lm3, "state": "convirtiendo", "progress": 0.4}
        assert public.post("/api/companion/games/prepare/state", json=state, headers=phone).status_code == 403
        assert public.post("/api/companion/games/prepare/state", json={**state, "state": "a medias"},
                           headers=mac).status_code == 422
        assert public.post("/api/companion/games/prepare/state", json={**state, "id": emerald}, headers=mac).status_code == 404
        assert public.post("/api/companion/games/prepare/state", json=state, headers=mac).status_code == 200
        listed = public.get("/api/companion/games/prepare", headers=phone).json()["games"]
        assert [(g["id"], g["state"], g["progress"]) for g in listed] == [(lm3, "convirtiendo", 0.4)]

        # Pedirlo otra vez mientras va no lo reinicia; ya terminado, sí.
        assert public.post("/api/companion/games/prepare", json={"id": lm3}, headers=phone).json()["state"] == "convirtiendo"
        public.post("/api/companion/games/prepare/state", json={"id": lm3, "state": "error", "detail": "x"}, headers=mac)
        assert public.post("/api/companion/games/prepare", json={"id": lm3}, headers=phone).json()["state"] == "pedido"


def test_the_list_survives_a_restart_and_is_never_half_written(tmp_path):
    queue = switch_prep.Queue(tmp_path)
    queue.ask("emu:switch:1", "Mario Kart 8 Deluxe", "mk8")
    queue.report("emu:switch:1", "instalando", 7, "a" * 500)
    again = switch_prep.Queue(tmp_path).all()[0]
    assert (again["state"], again["progress"], len(again["detail"])) == ("instalando", 1.0, 200)
    (tmp_path / switch_prep.FILE).write_text("{roto")
    assert switch_prep.Queue(tmp_path).all() == []


def test_the_mac_gets_the_app_and_its_save_place_without_reading_the_game_list(tmp_path, monkeypatch):
    """La llave de la Mac no abre /api/companion/games: el pedido trae lo que necesita para armar la app (su id y su partida)."""
    main, local, public = _apps(tmp_path, monkeypatch)
    with local:
        mac = {"Authorization": f"Bearer {main.state.devices.pair(main.state.devices.code(), 'Mac', 'mac')['key']}"}
        phone = {"Authorization": f"Bearer {main.state.devices.pair(main.state.devices.code(), 'iPhone', 'iphone')['key']}"}
        rows = {g["title"]: g for g in public.get("/api/companion/games", headers=phone).json()["games"]}
        lm3 = rows["Luigi's Mansion 3"]
        public.post("/api/companion/games/prepare", json={"id": lm3["id"]}, headers=phone)
        entry = public.get("/api/companion/games/prepare", headers=mac).json()["games"][0]
        assert (entry["app"], entry["partida"]) == ("lm3", lm3.get("partida"))


def test_the_iphone_cancels_and_the_mac_finds_out(tmp_path, monkeypatch):
    main, local, public = _apps(tmp_path, monkeypatch)
    with local:
        mac = {"Authorization": f"Bearer {main.state.devices.pair(main.state.devices.code(), 'Mac', 'mac')['key']}"}
        phone = {"Authorization": f"Bearer {main.state.devices.pair(main.state.devices.code(), 'iPhone', 'iphone')['key']}"}
        lm3 = {g["title"]: g["id"] for g in public.get("/api/companion/games", headers=phone).json()["games"]}["Luigi's Mansion 3"]
        public.post("/api/companion/games/prepare", json={"id": lm3}, headers=phone)
        assert public.post("/api/companion/games/prepare/cancel", json={"id": lm3}, headers=mac).status_code == 403
        assert public.post("/api/companion/games/prepare/cancel", json={"id": lm3}, headers=phone).json() == {"canceled": True}
        assert public.get("/api/companion/games/prepare", headers=phone).json()["games"] == []
        # La Mac, a media conversión, se entera porque su siguiente aviso ya no encuentra el pedido.
        state = {"id": lm3, "state": "convirtiendo", "progress": 0.5}
        assert public.post("/api/companion/games/prepare/state", json=state, headers=mac).status_code == 404


def test_an_unknown_switch_game_gets_a_clean_app_id():
    assert switch_prep.app_id("Super Mario Bros. Wonder (USA) [v0]", None) == "super-mario-bros-wonder"
    assert switch_prep.app_id("Luigi's Mansion 3", "lm3") == "lm3"
    assert switch_prep.app_id("ポケモン", None) == "juego"


def _preparar():
    import importlib.util
    from pathlib import Path

    path = Path(__file__).parent.parent / "scripts" / "preparar_switch" / "preparar.py"
    spec = importlib.util.spec_from_file_location("preparar_switch", path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


class _Answer:
    """Lo que urlopen devuelve, armado con la respuesta de TestClient."""

    def __init__(self, response):
        self.status, self._body, self._at = response.status_code, response.content, 0

    def read(self, n=-1):
        chunk = self._body[self._at:] if n < 0 else self._body[self._at:self._at + n]
        self._at += len(chunk)
        return chunk

    def __enter__(self):
        return self

    def __exit__(self, *exc):
        return False


def test_the_mac_downloads_from_the_tv_resumes_and_stops_when_canceled(tmp_path, monkeypatch):
    import urllib.error

    prep = _preparar()
    main, local, public = _apps(tmp_path, monkeypatch)
    with local:
        key = main.state.devices.pair(main.state.devices.code(), "Mac", "mac")["key"]
        phone = {"Authorization": f"Bearer {main.state.devices.pair(main.state.devices.code(), 'iPhone', 'iphone')['key']}"}
        lm3 = {g["title"]: g["id"] for g in public.get("/api/companion/games", headers=phone).json()["games"]}["Luigi's Mansion 3"]
        public.post("/api/companion/games/prepare", json={"id": lm3}, headers=phone)

        def pedir(self, ruta, cuerpo=None, rango=0, tiempo=30):
            headers = {"Authorization": f"Bearer {self.llave}", **({"Range": f"bytes={rango}-"} if rango else {})}
            r = public.post(ruta, json=cuerpo, headers=headers) if cuerpo is not None else public.get(ruta, headers=headers)
            if r.status_code >= 400:
                raise urllib.error.HTTPError(ruta, r.status_code, r.text, {}, None)
            return _Answer(r)

        monkeypatch.setattr(prep.Tele, "pedir", pedir)
        tele = prep.Tele("https://legion.ts.net", key)
        pedido = tele.pedidos()[0]
        destino = tmp_path / "fuente"
        (destino).mkdir()
        (destino / "Luigi's Mansion 3.nsp").write_bytes(b"n")  # una bajada que se cortó: sigue desde ahí
        prep.bajar(tele, pedido, destino)
        assert (destino / "Luigi's Mansion 3.nsp").read_bytes() == b"nsp"
        assert tele.pedidos()[0]["state"] == "bajando"

        public.post("/api/companion/games/prepare/cancel", json={"id": lm3}, headers=phone)
        import pytest

        with pytest.raises(prep.Cancelado):
            tele.avisar(lm3, "convirtiendo")


def test_the_tv_tells_the_iphone_once_when_a_game_is_ready(tmp_path, monkeypatch):
    """NT-A: al quedar (o fallar) un juego, la TV manda un aviso de Apple al buzón del iPhone; uno por juego, nunca los pasos."""
    from orbital import game_alerts

    sent = []
    monkeypatch.setattr(game_alerts.GameAlerts, "game_finished_later", lambda self, entry: sent.append(dict(entry)))
    main, local, public = _apps(tmp_path, monkeypatch)
    with local:
        mac = {"Authorization": f"Bearer {main.state.devices.pair(main.state.devices.code(), 'Mac', 'mac')['key']}"}
        phone = {"Authorization": f"Bearer {main.state.devices.pair(main.state.devices.code(), 'iPhone', 'iphone')['key']}"}
        buzon = {"token": "ab" * 32, "language": "es-MX", "sandbox": False}
        assert public.post("/api/companion/alerts", json=buzon, headers=mac).status_code == 403
        assert public.post("/api/companion/alerts", json={**buzon, "token": "nope"}, headers=phone).status_code == 422
        assert public.post("/api/companion/alerts", json=buzon, headers=phone).json() == {"ready": False}  # sin llave de Apple
        lm3 = {g["title"]: g["id"] for g in public.get("/api/companion/games", headers=phone).json()["games"]}["Luigi's Mansion 3"]
        public.post("/api/companion/games/prepare", json={"id": lm3}, headers=phone)
        for state in ("bajando", "convirtiendo", "instalando", "lista", "lista"):
            public.post("/api/companion/games/prepare/state", json={"id": lm3, "state": state}, headers=mac)
        assert [e["state"] for e in sent] == ["lista"]


def test_the_alert_goes_to_apple_with_one_per_game(tmp_path):
    from orbital import game_alerts

    calls = []
    alerts = game_alerts.GameAlerts(tmp_path, send=lambda host, path, headers, body: calls.append((host, path, headers, body)) or (200, b""))
    entry = {"id": "emu:switch:1", "title": "Luigi's Mansion 3", "state": "lista"}
    assert not alerts.game_finished(entry)  # sin buzón ni llave, nada
    alerts.register("ab" * 32, "es-MX", True)
    monkey_key = (("KEY123", 12345))
    alerts.keys.key = lambda: monkey_key
    assert alerts.game_finished(entry)
    host, path, headers, body = calls[0]
    import json

    payload = json.loads(body)
    assert (host, path) == ("api.sandbox.push.apple.com", "/3/device/" + "ab" * 32)
    assert (headers["apns-topic"], headers["apns-push-type"], headers["apns-collapse-id"]) == ("mx.iracheta.orbital", "alert", "emu:switch:1")
    assert payload["game"] == entry["id"] and payload["aps"]["thread-id"] == "juegos"
    assert payload["aps"]["alert"] == {"title": entry["title"], "body": "Listo para jugar en tu iPhone sin la TV."}
    problem = {**entry, "state": "error", "detail": "Disk full."}
    assert alerts.body(problem, "en-US")["aps"]["alert"] == {
        "title": entry["title"], "body": "Couldn’t prepare the game. Disk full."}
    unsupported = {**entry, "state": "no-convertible", "title": ""}
    assert alerts.body(unsupported, "es")["aps"]["alert"] == {
        "title": "Juego", "body": "Este juego no se puede convertir."}
    assert not alerts.game_finished({**entry, "state": "instalando"})


def test_a_full_disk_says_so_instead_of_a_500(tmp_path, monkeypatch):
    """Si la TV no puede guardar el buzón (disco lleno), el iPhone recibe un 503 con un mensaje claro, no un 500."""
    from orbital import game_alerts

    def lleno(self, *args):
        raise OSError(28, "No space left on device")

    monkeypatch.setattr(game_alerts.GameAlerts, "register", lleno)
    main, local, public = _apps(tmp_path, monkeypatch)
    with local:
        phone = {"Authorization": f"Bearer {main.state.devices.pair(main.state.devices.code(), 'iPhone', 'iphone')['key']}"}
        r = public.post("/api/companion/alerts", json={"token": "ab" * 32, "language": "es", "sandbox": False}, headers=phone)
        assert r.status_code == 503
        assert "espacio" in r.json()["detail"]


def test_the_app_id_is_the_mirror_of_the_iphone():
    """La Mac instala `mx.iracheta.orbital.<app_id>` y el iPhone abre esa dirección (`GameEngine.switchScheme`): mismos
    casos que `SwitchPrepTests.testEachSwitchGameOpensTheAppYourMacBuilt` (11 dic 2026, Jamboree «no estaba»)."""
    cases = {"Super Mario Party Jamboree": "super-mario-party-jamboree",
             "Pokémon Escarlata (USA) [v0]": "pokemon-escarlata",
             "Luigi's Mansion 3": "luigi-s-mansion-3",
             "The Legend of Zelda: Tears of the Kingdom": "the-legend-of-zelda-tears-of-t"}
    for title, app in cases.items():
        assert switch_prep.app_id(title, None) == app, title
    assert switch_prep.app_id("Mario Party Superstars", "mps") == "mps"


def test_the_tv_asks_and_cancels_in_the_same_list_the_iphone_and_the_mac_read(tmp_path, monkeypatch):
    """Switch sin emulador desde la TV (14 dic 2026): «Bajar al iPhone» y «Cancelar el pedido» en el puerto de la consola,
    en la misma lista que lee el iPhone (y que la Mac va llenando)."""
    main, local, public = _apps(tmp_path, monkeypatch)
    with local:
        before = local.get("/api/phone-games/prepare").json()
        assert (before["games"], before["iphone"], before["mac"]) == ([], False, False)
        lm3 = next(i.id for i in main.state.catalog.items() if i.title == "Luigi's Mansion 3")
        emerald = next(i.id for i in main.state.catalog.items() if i.title.startswith("Pokemon"))
        assert before["switch"] == [lm3], "solo los de Switch se convierten en la Mac"

        mac = {"Authorization": f"Bearer {main.state.devices.pair(main.state.devices.code(), 'Mac', 'mac')['key']}"}
        phone = {"Authorization": f"Bearer {main.state.devices.pair(main.state.devices.code(), 'iPhone', 'iphone')['key']}"}
        assert local.post("/api/phone-games/prepare", json={"id": emerald}).status_code == 409
        asked = local.post("/api/phone-games/prepare", json={"id": lm3}).json()
        assert (asked["iphone"], asked["mac"]) == (True, True)
        assert [(g["id"], g["state"], g["asked_by"], g["app"]) for g in asked["games"]] == [(lm3, "pedido", "tv", "lm3")]
        # El iPhone lo ve; la Mac dice cómo va; la TV lo lee igual (y en Ajustes › Juegos en tu iPhone).
        assert public.get("/api/companion/games/prepare", headers=phone).json()["games"][0]["asked_by"] == "tv"
        public.post("/api/companion/games/prepare/state", json={"id": lm3, "state": "convirtiendo", "progress": 0.5}, headers=mac)
        row = next(g for g in local.get("/api/phone-games").json()["games"] if g["id"] == lm3)
        assert (row["switch"], row["prep"]["state"]) == (True, "convirtiendo")
        assert "prep" not in next(g for g in local.get("/api/phone-games").json()["games"] if g["id"] == emerald)

        # Cancelar: sale de la lista y la Mac lo nota en su siguiente aviso.
        assert local.post("/api/phone-games/prepare/cancel", json={"id": lm3}).json()["games"] == []
        assert public.post("/api/companion/games/prepare/state", json={"id": lm3, "state": "convirtiendo"},
                           headers=mac).status_code == 404
        # Lo que pide la TV no se puede pedir por el túnel sin llave (es del puerto de la consola).
        assert public.post("/api/phone-games/prepare", json={"id": lm3}).status_code in (401, 403, 404)


def test_the_mac_can_say_a_game_cannot_be_converted(tmp_path, monkeypatch):
    """«No se puede convertir» (propuesta de la TV): final como «error»; pedirlo otra vez vuelve a empezar."""
    main, local, public = _apps(tmp_path, monkeypatch)
    with local:
        mac = {"Authorization": f"Bearer {main.state.devices.pair(main.state.devices.code(), 'Mac', 'mac')['key']}"}
        lm3 = next(i.id for i in main.state.catalog.items() if i.title == "Luigi's Mansion 3")
        local.post("/api/phone-games/prepare", json={"id": lm3})
        said = public.post("/api/companion/games/prepare/state",
                           json={"id": lm3, "state": "no-convertible", "detail": "Usa una función que nxnative no tiene"},
                           headers=mac).json()
        assert (said["state"], said["detail"]) == ("no-convertible", "Usa una función que nxnative no tiene")
        again = local.post("/api/phone-games/prepare", json={"id": lm3}).json()["games"][0]
        assert again["state"] == "pedido"


def test_an_old_job_does_not_overwrite_the_new_request(tmp_path, monkeypatch, caplog):
    """Revisión del iPhone (14 dic 2026): cancelado y pedido otra vez, el trabajo viejo de la Mac (otro `asked`) recibe
    409 y no toca el pedido nuevo; `motivo` se guarda y se devuelve; una Mac de antes (sin `asked`) sigue entrando."""
    main, local, public = _apps(tmp_path, monkeypatch)
    with local:
        mac = {"Authorization": f"Bearer {main.state.devices.pair(main.state.devices.code(), 'Mac', 'mac')['key']}"}
        phone = {"Authorization": f"Bearer {main.state.devices.pair(main.state.devices.code(), 'iPhone', 'iphone')['key']}"}
        lm3 = next(i.id for i in main.state.catalog.items() if i.title == "Luigi's Mansion 3")
        old = public.post("/api/companion/games/prepare", json={"id": lm3}, headers=phone).json()["asked"]
        public.post("/api/companion/games/prepare/cancel", json={"id": lm3}, headers=phone)
        new = public.post("/api/companion/games/prepare", json={"id": lm3}, headers=phone).json()
        assert new["asked"] != old and new["motivo"] is None
        state = "/api/companion/games/prepare/state"
        stale = public.post(state, json={"id": lm3, "state": "error", "detail": "x", "motivo": "general", "asked": old},
                            headers=mac)
        assert stale.status_code == 409
        assert public.get("/api/companion/games/prepare", headers=phone).json()["games"][0]["state"] == "pedido"
        assert public.post(state, json={"id": lm3, "state": "bajando", "asked": "ayer"}, headers=mac).status_code == 422

        said = public.post(state, json={"id": lm3, "state": "error", "detail": "Falta Xcode en tu Mac: instálalo y ábrelo una vez",
                                        "motivo": "sin-xcode", "asked": new["asked"]}, headers=mac).json()
        assert (said["state"], said["motivo"]) == ("error", "sin-xcode")
        listed = public.get("/api/companion/games/prepare", headers=phone).json()
        assert listed["games"][0]["motivo"] == "sin-xcode"
        assert abs(listed["now"] - time.time()) < 60  # la hora de la TV, para medir «Tu Mac no contesta»

        # Ya final, un aviso que no es final (un latido atrasado) no lo regresa a «en camino».
        late = public.post(state, json={"id": lm3, "state": "convirtiendo", "progress": 0.9, "asked": new["asked"]},
                           headers=mac).json()
        assert (late["state"], late["motivo"]) == ("error", "sin-xcode")

        # Una Mac de antes no manda `asked`: se acepta sin revisar (y queda en la bitácora una vez).
        again = public.post("/api/companion/games/prepare", json={"id": lm3}, headers=phone).json()
        with caplog.at_level("INFO", logger="orbital.switch_prep"):
            assert public.post(state, json={"id": lm3, "state": "bajando", "progress": 0.1}, headers=mac).status_code == 200
            public.post(state, json={"id": lm3, "state": "bajando", "progress": 0.2}, headers=mac)
        assert sum("sin `asked`" in r.message for r in caplog.records) <= 1
        assert again["state"] == "pedido"


def test_the_mac_stops_an_old_job_on_409(tmp_path, monkeypatch):
    """El vigilante de la Mac (`preparar.py`) toma el 409 como «cancelado», igual que el 404."""
    import urllib.error

    import pytest

    prep = _preparar()

    def pedir(self, ruta, cuerpo=None, rango=0, tiempo=30):
        raise urllib.error.HTTPError(ruta, 409, "otro pedido", {}, None)

    monkeypatch.setattr(prep.Tele, "pedir", pedir)
    with pytest.raises(prep.Cancelado):
        prep.Tele("https://legion.ts.net", "llave").avisar("emu:switch:1", "convirtiendo", corrida=1.0)


def test_a_request_nobody_answers_expires(tmp_path, monkeypatch):
    """12b: en camino y 2 h sin aviso, o pedido y 7 días sin que la Mac lo tome: «error» con «Tu Mac no contestó» (motivo
    «sin-respuesta»). Si la Mac vuelve con ese mismo pedido, sigue; pedirlo otra vez empieza de nuevo."""
    clock = [1_000_000.0]
    monkeypatch.setattr(switch_prep.time, "time", lambda: clock[0])
    queue = switch_prep.Queue(tmp_path)
    working = queue.ask("emu:switch:1", "Mario Kart 8 Deluxe", "mk8")
    queue.ask("emu:switch:2", "Luigi's Mansion 3", "lm3")
    queue.report("emu:switch:1", "convirtiendo", 0.3, asked=working["asked"])

    clock[0] += switch_prep.STALE_WORKING - 1
    assert [e["state"] for e in queue.all()] == ["convirtiendo", "pedido"]
    clock[0] += 2
    rows = {e["id"]: e for e in queue.all()}
    assert (rows["emu:switch:1"]["state"], rows["emu:switch:1"]["detail"], rows["emu:switch:1"]["motivo"]) == (
        "error", "Tu Mac no contestó", "sin-respuesta")
    assert rows["emu:switch:2"]["state"] == "pedido"
    assert switch_prep.Queue(tmp_path).all()[0]["state"] == "error"  # quedó escrito

    # La Mac vuelve (se había dormido) con el mismo pedido: sigue donde iba.
    back = queue.report("emu:switch:1", "compilando", 0.6, asked=working["asked"])
    assert back is not None
    assert (back["state"], back["motivo"], back["detail"]) == ("compilando", None, None)

    clock[0] += switch_prep.STALE_ASKED
    rows = {e["id"]: e for e in queue.all()}
    assert rows["emu:switch:2"]["motivo"] == "sin-respuesta"
    assert queue.ask("emu:switch:2", "Luigi's Mansion 3", "lm3")["state"] == "pedido"


def test_a_list_from_before_has_no_motivo_but_says_so(tmp_path):
    import json

    (tmp_path / switch_prep.FILE).write_text(json.dumps({"emu:switch:1": {
        "id": "emu:switch:1", "title": "MK8", "state": "lista", "asked": 1.0, "changed": 2.0}}), encoding="utf-8")
    assert switch_prep.Queue(tmp_path).all()[0]["motivo"] is None

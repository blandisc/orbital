"""LN1-A: los juegos bajan al iPhone por la red de casa. Un servidor mínimo (solo archivos de juegos, con un pase por
archivo), la IPv4 privada de la ruta por defecto y la regla del firewall de `orbital tv red`."""

from __future__ import annotations

import hashlib

from orbital import home_lan
from tests.test_phone_game_packs import _server, untar


def test_only_a_home_ipv4_counts():
    for ok in ("192.168.1.20", "10.0.0.5", "172.16.3.4", "172.31.255.1"):
        assert home_lan.is_private_v4(ok), ok
    for no in ("100.101.102.103", "127.0.0.1", "169.254.1.1", "8.8.8.8", "172.32.0.1", "fe80::1", "", "nada"):
        assert not home_lan.is_private_v4(no), no


def test_the_address_is_the_one_of_the_default_route(monkeypatch):
    class Probe:
        def __init__(self, *_):
            pass

        def connect(self, target):
            assert target[0] == "192.0.2.1", "no sale ningún paquete a internet"

        def getsockname(self):
            return (self.address, 5000)

        def close(self):
            pass

    monkeypatch.setattr(home_lan.socket, "socket", Probe)
    Probe.address = "192.168.1.40"
    assert home_lan.private_ipv4() == "192.168.1.40"
    Probe.address = "100.88.1.2"  # la de Tailscale no sirve en la red de casa
    assert home_lan.private_ipv4() is None


def test_a_pass_opens_one_file_of_one_version_for_a_day():
    now = [1_000_000.0]
    passes = home_lan.Passes(secret=b"s" * 32, clock=lambda: now[0])
    token = passes.issue("emu:1", "a.bin", "v1")
    assert passes.check("emu:1", "a.bin", "v1", token)
    assert not passes.check("emu:1", "b.bin", "v1", token), "otro archivo"
    assert not passes.check("emu:1", "a.bin", "v2", token), "otra versión del juego"
    assert not passes.check("emu:2", "a.bin", "v1", token), "otro juego"
    assert not passes.check("emu:1", "a.bin", "v1", token[:-2] + "xx"), "alterado"
    expires, mac = token.split(".")
    assert not passes.check("emu:1", "a.bin", "v1", f"{int(expires) + 999}.{mac}"), "no se estira"
    assert not passes.check("emu:1", "a.bin", "v1", f"²{expires}.{mac}"), "un dígito raro no tumba al servidor"
    now[0] += home_lan.PASS_TTL + 1
    assert not passes.check("emu:1", "a.bin", "v1", token), "vencido"
    assert not home_lan.Passes().check("emu:1", "a.bin", "v1", token), "al reiniciar la TV se vencen todos"


def test_the_firewall_rule_works_on_any_wifi_but_only_from_your_subnet_and_for_orbital():
    cmd = home_lan.rule_command(8712, r"C:\orbital\.venv\Scripts\pythonw.exe")
    text = " ".join(cmd)
    for part in ("dir=in", "action=allow", "protocol=TCP", "localport=8712", "profile=private,public", "remoteip=localsubnet",
                 r"program=C:\orbital\.venv\Scripts\pythonw.exe"):
        assert part in cmd, part
    # Una wifi nueva Windows la marca Pública: la regla vale ahí también (10 dic 2026), pero nunca fuera de tu subred.
    assert "profile=any" not in text and "remoteip=any" not in text and "domain" not in text
    shown = f"Nombre de regla: {home_lan.RULE_NAME}\nPuerto local: 8712\nPrograma: C:\\orbital\\.venv\\Scripts\\pythonw.exe\n"
    assert home_lan.rule_matches(shown, 8712, r"C:\orbital\.venv\Scripts\pythonw.exe")
    assert not home_lan.rule_matches(shown, 8712, r"C:\otro\python.exe"), "otro Python: el aviso de Windows saldría en la tele"
    assert not home_lan.rule_matches("No rules match the specified criteria.", 8712, "x")


def test_it_serves_even_before_the_wifi_has_an_address(monkeypatch):
    """Si la Lenovo prende antes de tener wifi (o cambia de red), el servidor de casa igual arranca: la dirección se pide
    en cada bajada. Antes no arrancaba hasta reiniciar Orbital (10 dic 2026)."""
    assert not home_lan.should_serve(0)
    monkeypatch.setattr(home_lan, "network_category", lambda: None)
    monkeypatch.setattr(home_lan, "private_ipv4", lambda: None)
    monkeypatch.setattr(home_lan, "rule_ok", lambda port: True)
    assert home_lan.should_serve(8712)
    monkeypatch.setattr(home_lan, "rule_ok", lambda port: False)
    assert not home_lan.should_serve(8712), "sin la regla, Windows enseñaría su aviso en la tele"


def test_the_iphone_downloads_at_home_with_a_pass_and_never_its_key(tmp_path, monkeypatch):
    from fastapi.testclient import TestClient

    main, local, public, game = _server(tmp_path, monkeypatch)
    monkeypatch.setattr(home_lan, "private_ipv4", lambda: "192.168.1.9")
    app = public.app
    lan = TestClient(home_lan.create_lan_app(app), base_url="http://192.168.1.9:8712", client=("192.168.1.30", 50000))
    with local:
        got = main.state.devices.pair(main.state.devices.code(), "iPhone", "iphone")
        key = {"Authorization": f"Bearer {got['key']}"}
        off = public.get(f"/api/companion/games/lan?id={game.id}", headers=key)
        assert off.status_code == 404 and off.json()["code"] == "sin red de casa", "sin el servidor de casa: por Funnel"
        app.state.lan_port = 8712
        assert public.get(f"/api/companion/games/lan?id={game.id}").status_code == 401, "los pases, solo con la llave"
        info = public.get(f"/api/companion/games/lan?id={game.id}", headers=key).json()
        listing = public.get(f"/api/companion/games/files?id={game.id}&packs=1", headers=key).json()
        assert info["base"] == "http://192.168.1.9:8712" and info["version"] == listing["version"]
        assert lan.get("/hola").json() == {"orbital": info["orbital"]}
        pack = listing["packs"][0]
        packed = {m for p in listing["packs"] for m in p["files"]}
        assert set(info["passes"]) == {p["path"] for p in listing["packs"]} | {
            f["path"] for f in listing["files"] if f["path"] not in packed}, "un pase por lo que se baja, no por miles"

        def url(path: str, token: str | None = None, version: str | None = None) -> str:
            return (f"/archivo?id={game.id}&path={path}&v={version or info['version']}"
                    f"&pase={token or info['passes'][path]}")

        whole = lan.get(url(pack["path"]))
        assert whole.status_code == 200 and len(whole.content) == pack["size"]
        assert whole.headers["x-game-version"] == listing["version"]
        by_path = {f["path"]: f for f in listing["files"]}
        for path, content in untar(whole.content).items():
            assert hashlib.sha256(content).hexdigest() == by_path[path]["sha256"]
        part = lan.get(url(pack["path"]), headers={"Range": "bytes=700-", "If-Range": whole.headers["etag"]})
        assert part.status_code == 206 and part.content == whole.content[700:]
        funnel = public.get(f"/api/companion/games/file?id={game.id}&path={pack['path']}&packs=1", headers=key)
        assert funnel.headers["etag"] == whole.headers["etag"], "la misma ETag: se sigue de casa a Funnel y al revés"
        big = next(p for p in info["passes"] if p.endswith("lejos.bin"))  # suelto: su nombre no cabe en el tar
        big_funnel = public.get(f"/api/companion/games/file?id={game.id}&path={big}&packs=1", headers=key)
        assert lan.get(url(big)).content == big_funnel.content == b"lejos"
        assert "Halo 3/default.xex" not in info["passes"], "lo que va dentro de un paquete no trae pase propio"

        # Lo que no se vale.
        assert lan.get(url(big, token=info["passes"][pack["path"]])).status_code == 403, "el pase de otro archivo"
        assert lan.get(url(pack["path"], version="otra")).status_code == 403, "otra versión"
        assert lan.get(url(pack["path"]), headers=key).status_code == 404, "la llave del aparato no viaja por aquí"
        assert lan.post(url(pack["path"])).status_code in (404, 405), "solo GET"
        for path in ("/api/companion/games", "/api/status", "/api/saves/x", "/"):
            assert lan.get(path).status_code == 404, path
        outside = TestClient(home_lan.create_lan_app(app), base_url="http://192.168.1.9:8712", client=("8.8.8.8", 1))
        assert outside.get(url(pack["path"])).status_code == 404, "solo desde la red de casa"
        assert outside.get("/hola").status_code == 404

        # El juego cambió en la TV: el pase viejo ya no saca los bytes nuevos.
        first = next(p for p in (tmp_path / "x360").rglob("pieza000.bin"))
        first.write_bytes(b"otra cosa")
        assert lan.get(url(pack["path"])).status_code == 503


def test_the_rule_is_for_the_python_that_really_opens_the_port(monkeypatch, tmp_path):
    """En la tele, el pythonw del venv lanza un hijo con el Python base; el firewall filtra por ese hijo. Y `orbital tv red`
    se corre con python.exe desde una terminal, pero la regla es para el pythonw.exe que corre la tele."""
    base = tmp_path / "Python312"
    base.mkdir()
    (base / "python.exe").write_text("")
    (base / "pythonw.exe").write_text("")
    monkeypatch.setattr(home_lan.sys, "executable", str(tmp_path / ".venv" / "Scripts" / "python.exe"))
    monkeypatch.setattr(home_lan.sys, "_base_executable", str(base / "python.exe"), raising=False)
    assert home_lan.program() == str(base / "pythonw.exe")


def test_the_home_port_sends_a_lot_without_waiting_for_the_iphone():
    """Una bajada por la wifi va al ritmo de la wifi: el puerto de casa pide un búfer de envío grande (con el de Windows,
    64 KB, una sola bajada no pasaba de ~5,7 MB/s, 1 dic 2026)."""
    import socket
    import sys

    sock = home_lan.listening_socket(0, "127.0.0.1")
    try:
        assert sock.getsockname()[1] > 0
        if sys.platform == "win32":
            assert sock.getsockopt(socket.SOL_SOCKET, socket.SO_SNDBUF) >= home_lan.LAN_SEND_BUFFER
    finally:
        sock.close()

"""NS-1 (IN-A · LL-A · MC-A, 2 dic 2026): el iPhone pide «Preparar» un juego de Switch, la Mac lo convierte y dice cómo va.
La Mac se empareja solo para esto: fuera de bajar juegos y de esta lista, su llave no abre nada."""

from __future__ import annotations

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

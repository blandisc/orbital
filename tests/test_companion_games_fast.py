"""La lista de juegos del iPhone llega rápido y con su ficha (pulido de Juegos, 1 dic 2026).

Fernando, en el iPhone: las fichas salían «sin metadata» y, cuando llegaban, tardaban minutos. La lista esperaba a recorrer
las carpetas de cada juego (un juego de PS3: un minuto) cada vez que pasaba un minuto, y no traía de qué trata el juego ni
su año ni sus géneros aunque la TV los tenía. Regla: la lista de juegos del iPhone nunca espera a recorrer carpetas y trae
la misma ficha que la TV.
"""

from __future__ import annotations


def _public(tmp_path, monkeypatch):
    from fastapi.testclient import TestClient

    from orbital import companion
    from orbital.catalog import Catalog
    from orbital.config import parse_config
    from orbital.server import create_app, create_public_app
    from tests.conftest import FakeLauncher

    monkeypatch.setenv("ORBITAL_CONFIG", str(tmp_path / "config.yaml"))
    roms = tmp_path / "gba"
    roms.mkdir()
    (roms / "Pokemon - Esmeralda (USA).gba").write_bytes(b"e" * 1000)
    cfg = parse_config({"server": {"token": "secreto"}, "esde": {"enabled": False}, "detect": {"enabled": False},
                        "steam": {"path": str(tmp_path / "nada")},
                        "emulators": [{"id": "gba", "name": "Game Boy Advance", "executable": "mgba",
                                       "args": ["-f", "{rom}"], "rom_dirs": [str(roms)], "extensions": ["gba"]}]})
    library = Catalog(cfg, FakeLauncher())
    library.refresh()
    monkeypatch.setattr(companion.alexa_setup, "tailscale_url", lambda: "https://legion.ts.net")
    main = create_app(cfg, library)
    local = TestClient(main, base_url="http://127.0.0.1:8710", client=("127.0.0.1", 1))
    public = TestClient(create_public_app(cfg, main), base_url="https://legion.ts.net", client=("127.0.0.1", 2))
    return library, main, local, public


def test_the_list_brings_the_same_facts_as_the_tv(tmp_path, monkeypatch):
    library, main, local, public = _public(tmp_path, monkeypatch)
    with local:
        item = next(i for i in main.state.catalog.items() if i.category == "emulators")
        item.extra = {"description": "Una aventura en Hoenn.", "year": "2004", "genres": ["Rol"], "developer": "Game Freak",
                      "players": "1"}
        key = {"Authorization": f"Bearer {main.state.devices.pair(main.state.devices.code(), 'iPhone', 'iphone')['key']}"}
        game = public.get("/api/companion/games", headers=key).json()["games"][0]
    assert (game["description"], game["year"], game["genres"], game["developer"], game["players"]) == (
        "Una aventura en Hoenn.", "2004", ["Rol"], "Game Freak", "1")


def test_the_list_never_waits_to_walk_folders_again(tmp_path, monkeypatch):
    from orbital import phone_games
    from orbital.server import public as public_module

    library, main, local, public = _public(tmp_path, monkeypatch)
    with local:
        key = {"Authorization": f"Bearer {main.state.devices.pair(main.state.devices.code(), 'iPhone', 'iphone')['key']}"}
        first = public.get("/api/companion/games", headers=key).json()["games"][0]
        assert first["file"] is True
        # Pasó más de un minuto y recorrer la carpeta ahora tarda: la lista contesta con lo último que supo.
        walked: list[str] = []
        real = phone_games.game_files

        def slow(item, prepared=None):
            walked.append(item.id)
            return real(item, prepared)

        clock = public_module.time.monotonic
        monkeypatch.setattr(public_module.time, "monotonic", lambda: clock() + 120)
        monkeypatch.setattr(phone_games, "game_files", slow)
        threads = []
        real_thread = public_module.threading.Thread

        def held(*args, **kwargs):  # el recorrido va por detrás, nunca dentro de la respuesta
            t = real_thread(*args, **kwargs)
            threads.append(t)
            return t

        monkeypatch.setattr(public_module.threading, "Thread", held)
        again = public.get("/api/companion/games", headers=key).json()["games"][0]
        assert again["file"] is True and again["size"] == first["size"]
        assert len(threads) == 1, "el recorrido se pone al día por detrás"
        threads[0].join(5)
        assert walked == [first["id"]]

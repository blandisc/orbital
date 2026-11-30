"""NB4 paso 1: el iPhone baja de la TV los juegos que tienen app (por partes, solo con la llave del aparato)."""

from __future__ import annotations

import json
import re
from pathlib import Path

from orbital import phone_games
from orbital.library.models import LibraryItem, Runner

ROOT = Path(__file__).resolve().parents[1]
SWIFT = ROOT / "ios/OrbitalCore/Sources/OrbitalCore/GameEngines.swift"


def item(rom: Path, title: str = "Pokemon - Esmeralda (USA)", runner: str = "mgba") -> LibraryItem:
    return LibraryItem(id="emu:gba:1", title=title, category="emulators", source="gba",
                       runners=[Runner(runner, "mGBA", ["mgba.exe", "-f", str(rom)])])


def test_the_table_is_the_mirror_of_the_iphone():
    """Los ids y nombres de `PhoneGame.known` (Swift) y `PHONE_GAMES` (TV) son los mismos: si uno cambia, el otro también."""
    swift = SWIFT.read_text()
    known = swift.split("static let known")[1].split("]\n")[0]
    found = {m.group(1): tuple(re.findall(r'"([^"]+)"', m.group(2)))
             for m in re.finditer(r'PhoneGame\(id: "([^"]+)".*?names: \[([^\]]*)\]', known, re.S)}
    assert found == phone_games.PHONE_GAMES


def test_only_known_titles_match():
    assert phone_games.phone_id("Pokémon - Esmeralda (USA)") == "emerald"
    assert phone_games.phone_id("Star Wars Battlefront II") == "bf2"
    assert phone_games.phone_id("Luigi’s Mansion 3") == "lm3"
    assert phone_games.phone_id("Super Mario World") is None


def test_a_single_file_a_folder_and_a_xbox_package(tmp_path):
    rom = tmp_path / "esmeralda.gba"
    rom.write_bytes(b"x" * 10)
    files = phone_games.game_files(item(rom))
    assert [(f.path, f.size) for f in files] == [("esmeralda.gba", 10)]

    folder = tmp_path / "GOW3"
    (folder / "PS3_GAME" / "USRDIR").mkdir(parents=True)
    (folder / "PS3_GAME" / "USRDIR" / "EBOOT.BIN").write_bytes(b"e" * 3)
    (folder / "PS3_DISC.SFB").write_bytes(b"s")
    got = [f.path for f in phone_games.game_files(item(folder, "Pikmin"))]
    assert got == ["GOW3/PS3_DISC.SFB", "GOW3/PS3_GAME/USRDIR/EBOOT.BIN"]

    package = tmp_path / "4D5307E6"
    package.write_bytes(b"p")
    (tmp_path / "4D5307E6.data").mkdir()
    (tmp_path / "4D5307E6.data" / "Data0000").write_bytes(b"d" * 4)
    got = [f.path for f in phone_games.game_files(item(package, "Call of Duty: Black Ops II"))]
    assert got == ["4D5307E6", "4D5307E6.data/Data0000"]


def test_the_prepared_iphone_version_wins_and_raw_only_where_it_works(tmp_path):
    """God of War III en la TV es un port de PC y Mario Party un NSP: solo se mandan si alguien dejó su versión para
    iPhone ya preparada. Un GBA sirve tal cual."""
    nsp = tmp_path / "mps.nsp"
    nsp.write_bytes(b"n")
    assert phone_games.game_files(item(nsp, "Mario Party Superstars")) == []
    prepared = tmp_path / "juegos-iphone"
    (prepared / "mps" / "romfs").mkdir(parents=True)
    (prepared / "mps" / "romfs" / "data.bin").write_bytes(b"dd")
    (prepared / "mps" / "exefs.bin").write_bytes(b"e")
    got = [(f.path, f.size) for f in phone_games.game_files(item(nsp, "Mario Party Superstars"), prepared)]
    assert got == [("exefs.bin", 1), ("romfs/data.bin", 2)]
    exe = tmp_path / "gow3.exe"
    exe.write_bytes(b"")
    port = LibraryItem(id="emu:ps3:2", title="God of War III", category="emulators", source="ps3",
                       runners=[Runner("pc", "PC", [str(exe)])])
    (prepared / "gow3").mkdir()
    (prepared / "gow3" / "EBOOT.BIN").write_bytes(b"g")
    assert [f.path for f in phone_games.game_files(port, prepared)] == ["EBOOT.BIN"]


def test_the_version_changes_when_a_file_changes(tmp_path):
    rom = tmp_path / "esmeralda.gba"
    rom.write_bytes(b"x" * 10)
    before = phone_games.version(phone_games.game_files(item(rom)))
    rom.write_bytes(b"x" * 11)
    assert phone_games.version(phone_games.game_files(item(rom))) != before


def test_a_pc_port_has_nothing_to_download(tmp_path):
    exe = tmp_path / "gow3.exe"
    exe.write_bytes(b"")
    port = LibraryItem(id="emu:ps3:2", title="God of War III", category="emulators", source="ps3",
                       runners=[Runner("pc", "PC", [str(exe)])])
    assert phone_games.game_files(port) == []


def test_the_iphone_downloads_by_parts_only_with_its_key(tmp_path, monkeypatch):
    from fastapi.testclient import TestClient

    from orbital import companion
    from orbital.catalog import Catalog
    from orbital.config import parse_config
    from orbital.server import create_app, create_public_app
    from tests.conftest import FakeLauncher

    roms = tmp_path / "gba"
    roms.mkdir()
    data = bytes(range(256)) * 400  # 100 KB
    (roms / "Pokemon - Esmeralda (USA).gba").write_bytes(data)
    (roms / "Otro juego (USA).gba").write_bytes(b"o")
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
    with local:
        got = main.state.devices.pair(main.state.devices.code(), "iPhone", "iphone")
        key = {"Authorization": f"Bearer {got['key']}"}
        listed = public.get("/api/companion/games", headers=key).json()["games"]
        games = {g["title"]: g for g in listed}
        emerald, other = games["Pokemon - Esmeralda"], games["Otro juego"]
        assert (emerald["phone"], emerald["file"], emerald["size"]) == ("emerald", True, len(data))
        assert (other["phone"], other["file"], other["size"]) == (None, False, 0)

        assert public.get(f"/api/companion/games/files?id={emerald['id']}").status_code == 401
        assert public.get(f"/api/companion/games/files?id={emerald['id']}",
                          headers={"Authorization": "Bearer secreto"}).status_code == 401
        assert public.get(f"/api/companion/games/files?id={other['id']}", headers=key).status_code == 404  # no es del iPhone
        listing = public.get(f"/api/companion/games/files?id={emerald['id']}", headers=key).json()
        assert [f["path"] for f in listing["files"]] == ["Pokemon - Esmeralda (USA).gba"]
        assert str(tmp_path) not in json.dumps(listing)  # nunca la ruta de la TV

        url = f"/api/companion/games/file?id={emerald['id']}&path=Pokemon - Esmeralda (USA).gba"
        whole = public.get(url, headers={**key, "Accept-Encoding": "gzip"})
        assert whole.content == data and "gzip" not in whole.headers.get("content-encoding", "")
        assert whole.headers["x-game-version"] == listing["version"]
        part = public.get(url, headers={**key, "Range": "bytes=1000-1999"})
        assert part.status_code == 206 and part.content == data[1000:2000]
        assert public.get(f"/api/companion/games/file?id={emerald['id']}&path=../Otro juego (USA).gba",
                          headers=key).status_code == 404



def test_the_tv_lists_ready_games_first_and_says_how_to_prepare_the_rest(tmp_path):
    """Ajustes › Jugar › Juegos en tu iPhone: un GBA está listo; Mario Party sin preparar dice cómo; Pikmin repetido sale una vez."""
    gba = tmp_path / "e.gba"
    gba.write_bytes(b"x" * 10)
    nsp = tmp_path / "mps.nsp"
    nsp.write_bytes(b"n")
    other = LibraryItem(id="emu:x:9", title="Zelda", category="emulators", source="x",
                        runners=[Runner("mgba", "mGBA", ["mgba.exe", str(gba)])])
    rows = phone_games.summary([item(nsp, "Mario Party Superstars"), item(gba), item(gba), other], tmp_path / "juegos-iphone")
    assert [(r["phone"], r["state"], r["size"]) for r in rows] == [("emerald", "listo", 10), ("mps", "preparar", 0)]
    assert rows[1]["how"] == "Se convierte para nxnative"
    assert rows[0]["version"]

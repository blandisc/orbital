"""NB4 paso 1: el iPhone baja de la TV los juegos que tienen app (por partes, solo con la llave del aparato)."""

from __future__ import annotations

import dataclasses
import hashlib
import json
import os
import re
import struct
from pathlib import Path

import pytest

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
    engines = dict(re.findall(r'PhoneGame\(id: "([^"]+)", engine: \.(\w+)', known))
    swift_ids = dict(re.findall(r'static let (\w+) = GameEngine\(id: "([^"]+)"', swift))
    assert {k: swift_ids[v] for k, v in engines.items()} == phone_games.GAME_ENGINES


def test_the_console_rules_are_the_mirror_of_the_iphone():
    """Fase 1: por consola, no por juego. `GameEngine.consoles` (Swift) y `CONSOLES` (TV) mandan cada sistema a la misma app."""
    swift = SWIFT.read_text()
    table = swift.split("static let consoles")[1].split("]\n")[0]
    swift_ids = dict(re.findall(r'static let (\w+) = GameEngine\(id: "([^"]+)"', swift))
    found = {sys: swift_ids[eng] for sys, eng in re.findall(r'"([a-z0-9]+)": \.(\w+)', table)}
    assert found == {sys: c.engine for sys, c in phone_games.CONSOLES.items()}


def test_every_gba_game_goes_to_delta_without_being_listed(tmp_path):
    """IN3-A: tus 18 de GBA aparecen solos. Uno que nadie anotó se juega en Delta y se baja tal cual."""
    rom = tmp_path / "Kirby - Nightmare in Dream Land (USA).gba"
    rom.write_bytes(b"k" * 7)
    kirby = item(rom, "Kirby - Nightmare in Dream Land")
    assert phone_games.match(kirby) == phone_games.Match(None, "delta", "gba")
    assert [f.path for f in phone_games.game_files(kirby)] == [rom.name]
    ps2 = LibraryItem(id="emu:ps2:1", title="Ico", category="emulators", source="ps2", system="ps2",
                      runners=[Runner("pcsx2", "PCSX2", ["pcsx2.exe", str(rom)])])
    assert phone_games.match(ps2) is None  # sin app en el iPhone, se juega en la TV
    zipped = tmp_path / "Metroid Fusion.zip"
    zipped.write_bytes(b"z")
    assert phone_games.game_files(item(zipped, "Metroid Fusion")) == []  # Delta no lee el zip: no se manda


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
    """God of War III en la TV es un port de PC: solo se manda si alguien dejó su versión para iPhone ya preparada. Mario
    Party va dentro de su app (se instala desde la Mac): nunca se baja, aunque haya algo preparado. Un GBA sirve tal cual."""
    nsp = tmp_path / "mps.nsp"
    nsp.write_bytes(b"n")
    mps = LibraryItem(id="emu:switch:9", title="Mario Party Superstars", category="emulators", source="switch",
                      system="switch", runners=[Runner("ryujinx", "Ryujinx", ["ryujinx.exe", str(nsp)])])
    assert phone_games.game_files(mps) == []
    prepared = tmp_path / "juegos-iphone"
    (prepared / "mps" / "romfs").mkdir(parents=True)
    (prepared / "mps" / "exefs.bin").write_bytes(b"e")
    assert phone_games.game_files(mps, prepared) == []
    exe = tmp_path / "gow3.exe"
    exe.write_bytes(b"")
    port = LibraryItem(id="emu:ps3:2", title="God of War III", category="emulators", source="ps3",
                       runners=[Runner("pc", "PC", [str(exe)])])
    (prepared / "gow3").mkdir()
    (prepared / "gow3" / "EBOOT.BIN").write_bytes(b"g")
    assert [f.path for f in phone_games.game_files(port, prepared)] == ["EBOOT.BIN"]


def test_the_version_changes_when_a_file_changes(tmp_path):
    prints = phone_games.Fingerprints(tmp_path / "huellas.json")
    rom = tmp_path / "esmeralda.gba"
    rom.write_bytes(b"x" * 10)
    files = phone_games.game_files(item(rom))
    prints.ensure(files)
    before = prints.version(files)
    rom.write_bytes(b"y" * 10)  # mismo tamaño, otro contenido
    os.utime(rom, ns=(1, files[0].mtime + 5_000_000_000))
    files = phone_games.game_files(item(rom))
    prints.ensure(files)
    assert prints.version(files) != before


def test_only_the_date_changing_is_not_a_new_version(tmp_path):
    """Copiar el juego a otro disco o que lo toque un antivirus cambia la fecha: la huella no (el iPhone no vuelve a bajar)."""
    rom = tmp_path / "esmeralda.gba"
    rom.write_bytes(b"x" * 10)
    prints = phone_games.Fingerprints(tmp_path / "huellas.json")
    files = phone_games.game_files(item(rom))
    prints.ensure(files)
    before = prints.version(files)
    assert before
    os.utime(rom, ns=(1, files[0].mtime + 86_400_000_000_000))
    touched = phone_games.game_files(item(rom))
    assert touched[0].mtime != files[0].mtime
    assert prints.version(touched) is None  # la fecha cambió: hay que revisar el contenido otra vez…
    prints.ensure(touched)
    assert prints.version(touched) == before  # …y es el mismo juego
    again = phone_games.Fingerprints(tmp_path / "huellas.json")  # se guardó: no se recalcula al reiniciar la TV
    assert again.version(touched) == before


def test_big_games_are_fingerprinted_in_the_background(tmp_path, monkeypatch):
    monkeypatch.setattr(phone_games, "INLINE_BYTES", 4)
    rom = tmp_path / "grande.gba"
    rom.write_bytes(b"g" * 100)
    prints = phone_games.Fingerprints(None)
    files = phone_games.game_files(item(rom))
    ready, total = prints.ensure(files)
    assert total == 100 and ready <= total
    if prints.worker is not None:
        prints.worker.join(5)
    assert prints.ensure(files) == (100, 100)
    assert prints.version(files)


def test_what_is_hashed_right_away_adds_up_per_call(tmp_path, monkeypatch):
    """La primera vez, cientos de juegos chicos no se calculan todos en la petición: el tope suma por llamada."""
    monkeypatch.setattr(phone_games, "INLINE_BYTES", 150)
    games = []
    for n in range(3):
        rom = tmp_path / f"Juego {n} (USA).gba"
        rom.write_bytes(bytes([n]) * 100)
        games.append(dataclasses.replace(item(rom, f"Juego {n} (USA)"), id=f"emu:gba:{n}"))
    prints = phone_games.Fingerprints(None)
    monkeypatch.setattr(prints, "ensure", lambda files, inline_limit=150, real=prints.ensure: (
        calls.append(inline_limit), real(files, inline_limit=inline_limit))[1])
    calls: list[int] = []
    rows = phone_games.summary(games, None, prints)
    assert calls == [150, 0, 0], "solo el primero cabe en la petición; los demás, al hilo de fondo"
    if prints.worker is not None:
        prints.worker.join(5)
    assert {r["state"] for r in phone_games.summary(games, None, prints)} == {"listo"}
    assert len(rows) == 3


def test_a_file_the_tv_cannot_read_is_said_not_preparing_forever(tmp_path, monkeypatch):
    rom = tmp_path / "Pokemon - Esmeralda (USA).gba"
    rom.write_bytes(b"e" * 10)

    def broken(_path):
        raise PermissionError("sin permiso")

    monkeypatch.setattr(phone_games, "sha256_file", broken)
    prints = phone_games.Fingerprints(None)
    rows = phone_games.summary([item(rom)], None, prints)
    assert rows[0]["state"] == "preparar" and "No pude leer" in rows[0]["how"]
    monkeypatch.undo()
    prints.retry_failed()  # «Revisar ahora»
    assert phone_games.summary([item(rom)], None, prints)[0]["state"] == "listo"


def test_the_notebook_is_saved_whole_while_hashing(tmp_path):
    """La petición y el hilo de fondo guardan a la vez sin mezclar el archivo."""
    import threading

    prints = phone_games.Fingerprints(tmp_path / "huellas.json")
    for n in range(200):
        prints.known[f"/juego/{n}"] = {"size": n, "mtime": n, "sha256": "x" * 64}
    threads = [threading.Thread(target=prints.save) for _ in range(8)]
    for t in threads:
        t.start()
    for t in threads:
        t.join()
    assert len(json.loads((tmp_path / "huellas.json").read_text(encoding="utf-8"))) == 200


def test_too_many_files_is_said_not_sent_by_halves(tmp_path, monkeypatch):
    monkeypatch.setattr(phone_games, "MAX_FILES", 3)
    folder = tmp_path / "4D5307E6.data"
    folder.mkdir()
    for n in range(5):
        (folder / f"Data{n:04}").write_bytes(b"d")
    package = tmp_path / "4D5307E6"
    package.write_bytes(b"p")
    bo2 = item(package, "Call of Duty: Black Ops II")
    with pytest.raises(phone_games.TooManyFiles):
        phone_games.game_files(bo2)
    rows = phone_games.summary([bo2], None)
    assert rows[0]["state"] == "demasiados" and "3" in rows[0]["how"]


def _xiso(tmp_path: Path, title_id: int, base: int = 0) -> Path:
    """Un disco de Xbox de mentira con `default.xbe` en la raíz (lo mínimo que lee `_xiso_title_id`)."""
    disc = bytearray(base + 0x10000 + 4 * 2048)
    vd = base + 0x10000
    disc[vd:vd + 20] = b"MICROSOFT*XBOX*MEDIA"
    root_sector = (0x10000 + 2048) // 2048
    struct.pack_into("<II", disc, vd + 0x14, root_sector, 2048)
    table = base + root_sector * 2048
    xbe_sector = root_sector + 1
    name = b"default.xbe"
    # Un árbol de dos: «a.txt» a la raíz y «default.xbe» a su derecha.
    struct.pack_into("<HHIIBB", disc, table, 0, 5, 0, 1, 0, 5)
    disc[table + 14:table + 19] = b"a.txt"
    struct.pack_into("<HHIIBB", disc, table + 20, 0, 0, xbe_sector, 0x200, 0, len(name))
    disc[table + 34:table + 34 + len(name)] = name
    xbe = base + xbe_sector * 2048
    disc[xbe:xbe + 4] = b"XBEH"
    struct.pack_into("<I", disc, xbe + 0x104, 0x10000)
    struct.pack_into("<I", disc, xbe + 0x118, 0x10000 + 0x180)
    struct.pack_into("<I", disc, xbe + 0x180 + 8, title_id)
    path = tmp_path / "juego.iso"
    path.write_bytes(bytes(disc))
    return path


def test_direct_launch_hints(tmp_path):
    """Lo que DukeX, iCube y MeloNX necesitan para abrir directo en el juego (no en su lista)."""
    iso = _xiso(tmp_path, 0x4C410015)
    xbox = LibraryItem(id="emu:xbox:1", title="Star Wars Battlefront II", category="emulators", source="xbox",
                       system="xbox", runners=[Runner("xemu", "xemu", ["xemu.exe", "-dvd_path", str(iso)])])
    m = phone_games.match(xbox)
    assert m is not None and m.engine == "dukex" and phone_games.launch_hint(xbox, m) == "4C410015"
    gc = tmp_path / "pikmin.iso"
    gc.write_bytes(b"GPIE01" + b"\0" * 22 + b"\xc2\x33\x9f\x3d" + b"\0" * 100)
    pik = LibraryItem(id="emu:gc:1", title="Pikmin", category="emulators", source="gamecube",
                      runners=[Runner("dolphin", "Dolphin", ["dolphin.exe", "-e", str(gc)])])
    m = phone_games.match(pik)
    assert m is not None and phone_games.launch_hint(pik, m) == "GPIE01"
    nsp = tmp_path / "Mario Kart 8 Deluxe [0100152000022000][v0].nsp"
    nsp.write_bytes(b"n")
    mk8 = LibraryItem(id="emu:switch:1", title="Mario Kart 8 Deluxe", category="emulators", source="switch", system="switch",
                      runners=[Runner("ryujinx", "Ryujinx", ["ryujinx.exe", str(nsp)])])
    m = phone_games.match(mk8)
    assert m is not None and phone_games.launch_hint(mk8, m) == "0100152000022000"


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

    monkeypatch.setenv("ORBITAL_CONFIG", str(tmp_path / "config.yaml"))  # la libreta de huellas, aquí y no en la tuya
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
        # Por consola: otro juego de GBA también se baja, con Delta, aunque nadie lo haya anotado.
        assert (other["phone"], other["engine"], other["file"], other["size"]) == (None, "delta", True, 1)

        assert public.get(f"/api/companion/games/files?id={emerald['id']}").status_code == 401
        assert public.get(f"/api/companion/games/files?id={emerald['id']}",
                          headers={"Authorization": "Bearer secreto"}).status_code == 401
        listing = public.get(f"/api/companion/games/files?id={emerald['id']}", headers=key).json()
        assert [f["path"] for f in listing["files"]] == ["Pokemon - Esmeralda (USA).gba"]
        assert listing["files"][0]["sha256"] == hashlib.sha256(data).hexdigest()
        assert str(tmp_path) not in json.dumps(listing)  # nunca la ruta de la TV

        url = f"/api/companion/games/file?id={emerald['id']}&path=Pokemon - Esmeralda (USA).gba"
        whole = public.get(url, headers={**key, "Accept-Encoding": "gzip"})
        assert whole.content == data and "gzip" not in whole.headers.get("content-encoding", "")
        assert whole.headers["x-game-version"] == listing["version"]
        assert whole.headers["x-game-file-size"] == str(len(data))
        part = public.get(url, headers={**key, "Range": "bytes=1000-1999"})
        assert part.status_code == 206 and part.content == data[1000:2000]
        assert public.get(f"/api/companion/games/file?id={emerald['id']}&path=../Otro juego (USA).gba",
                          headers=key).status_code == 404

        # Cambió en la TV dentro del minuto en que la lista se guarda: nunca la huella vieja con los bytes nuevos.
        rom = roms / "Pokemon - Esmeralda (USA).gba"
        rom.write_bytes(bytes(reversed(data)))
        os.utime(rom, ns=(rom.stat().st_atime_ns, rom.stat().st_mtime_ns + 5_000_000_000))
        after = public.get(url, headers=key)
        assert after.status_code == 503 or after.headers["x-game-version"] != listing["version"]



def test_the_tv_lists_ready_games_first_and_says_how_to_prepare_the_rest(tmp_path):
    """Ajustes › Jugar › Juegos en tu iPhone: un GBA está listo; Mario Party sin preparar dice cómo; Pikmin repetido sale una vez."""
    gba = tmp_path / "e.gba"
    gba.write_bytes(b"x" * 10)
    nsp = tmp_path / "mps.nsp"
    nsp.write_bytes(b"n")
    other = LibraryItem(id="emu:x:9", title="Zelda", category="emulators", source="x",
                        runners=[Runner("mgba", "mGBA", ["mgba.exe", str(gba)])])
    rows = phone_games.summary([item(nsp, "Mario Party Superstars"), item(gba), item(gba), other], tmp_path / "juegos-iphone")
    assert [(r["phone"], r["state"], r["size"]) for r in rows] == [("emerald", "listo", 10), ("mps", "mac", 0)]
    assert rows[1]["how"] == "Va dentro de su app: se instala desde la Mac"
    assert rows[0]["version"]

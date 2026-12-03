"""Partidas entre la TV y el iPhone: viajan enteras, no se pisan si cambiaron las dos y la anterior se puede regresar."""

from __future__ import annotations

import io
import zipfile

import pytest

from orbital.config import parse_config
from orbital.saves import KEEP, SaveConfig, SaveError, SaveStore


def zipped(files: dict[str, bytes]) -> bytes:
    buf = io.BytesIO()
    with zipfile.ZipFile(buf, "w") as z:
        for name, data in files.items():
            z.writestr(name, data)
    return buf.getvalue()


def make(tmp_path, **slot):
    root = tmp_path / "emu"
    root.mkdir()
    store = SaveStore([SaveConfig(id="juego", root=str(root), **slot)], tmp_path / "partidas")
    return store, root


def test_only_the_save_travels_and_hash_follows_content(tmp_path):
    store, root = make(tmp_path, include=["Card A/01-GPIE-*.gci"])
    (root / "Card A").mkdir()
    (root / "Card A" / "01-GPIE-Pikmin.gci").write_bytes(b"pikmin")
    (root / "Card A" / "01-GZLE-Zelda.gci").write_bytes(b"otro juego")
    data, digest = store.bundle("juego")
    assert zipfile.ZipFile(io.BytesIO(data)).namelist() == ["Card A/01-GPIE-Pikmin.gci"]
    assert store.bundle("juego") == (data, digest)  # misma partida, mismo zip y misma huella
    (root / "Card A" / "01-GPIE-Pikmin.gci").write_bytes(b"pikmin con avance")
    assert store.info("juego")["hash"] != digest


def test_upload_from_last_known_state_replaces_and_keeps_the_previous(tmp_path):
    store, root = make(tmp_path)
    (root / "save.dat").write_bytes(b"tv")
    base = store.info("juego")["hash"]
    new = store.write("juego", zipped({"save.dat": b"iphone"}), base=base)
    assert (root / "save.dat").read_bytes() == b"iphone"
    assert new == store.info("juego")["hash"]
    history = store.history("juego")
    assert [h["hash"] for h in history] == [base]
    store.restore("juego", history[0]["name"])
    assert (root / "save.dat").read_bytes() == b"tv"


def test_both_changed_is_a_conflict_and_nothing_is_touched(tmp_path):
    store, root = make(tmp_path)
    (root / "save.dat").write_bytes(b"tv nueva")
    with pytest.raises(SaveError) as err:
        store.write("juego", zipped({"save.dat": b"iphone"}), base="huella-vieja")
    assert err.value.status == 409 and err.value.extra["hash"] == store.info("juego")["hash"]
    assert (root / "save.dat").read_bytes() == b"tv nueva"
    store.write("juego", zipped({"save.dat": b"iphone"}), base="huella-vieja", force=True)  # eligió la del iPhone
    assert (root / "save.dat").read_bytes() == b"iphone"


def test_first_save_needs_no_base_and_other_files_are_left_alone(tmp_path):
    store, root = make(tmp_path, include=["0/**"], mirror={"1": "0"})
    (root / ".lock").write_bytes(b"")
    store.write("juego", zipped({"0/hs_save_data": b"switch"}), base=None)
    assert (root / "0" / "hs_save_data").read_bytes() == b"switch"
    assert (root / "1" / "hs_save_data").read_bytes() == b"switch"  # Ryujinx: la misma en las dos
    assert (root / ".lock").exists()
    assert list(store.files(store.slots["juego"])) == ["0/hs_save_data"]


@pytest.mark.parametrize("name", ["../fuera.dat", "/etc/passwd", "C:/Windows/x", "a/../../b"])
def test_paths_outside_the_save_are_refused(tmp_path, name):
    store, root = make(tmp_path)
    with pytest.raises(SaveError) as err:
        store.write("juego", zipped({name: b"x"}), base=None)
    assert err.value.status == 422
    assert not (tmp_path / "fuera.dat").exists()


def test_files_outside_include_are_refused(tmp_path):
    store, _ = make(tmp_path, include=["*.gci"])
    with pytest.raises(SaveError):
        store.write("juego", zipped({"config.ini": b"x"}), base=None)


def test_keeps_only_the_last_ten(tmp_path):
    store, root = make(tmp_path)
    (root / "save.dat").write_bytes(b"0")
    for i in range(1, KEEP + 5):
        store.write("juego", zipped({"save.dat": str(i).encode()}), base=store.info("juego")["hash"])
    assert len(store.history("juego")) == KEEP


def test_unknown_slot_is_404(tmp_path):
    store, _ = make(tmp_path)
    with pytest.raises(SaveError) as err:
        store.info("otro")
    assert err.value.status == 404


def test_config_section():
    cfg = parse_config({"saves": [{"id": "pikmin", "name": "Pikmin", "root": "~/gc", "include": ["*.gci"]}]})
    assert cfg.saves[0].name == "Pikmin"
    with pytest.raises(ValueError):
        parse_config({"saves": [{"id": "Pikmin"}, {"id": "Pikmin"}]})


def test_the_iphone_reaches_saves_by_the_public_port_only_with_its_key(library, tmp_path, monkeypatch):
    """Los emuladores del iPhone hablan con el puerto público: con la llave del aparato bajan y suben partidas (también
    las grandes, como el disco de Xbox); con el token de Alexa o sin nada, no."""
    from fastapi.testclient import TestClient

    from orbital import companion
    from orbital.server import create_app, create_public_app

    monkeypatch.setattr(companion.alexa_setup, "tailscale_url", lambda: "https://legion.ts.net")
    root = tmp_path / "xemu"
    root.mkdir()
    (root / "xbox_hdd.qcow2").write_bytes(b"disco de la tv")
    library.config.saves = [SaveConfig(id="xbox-disco", root=str(root), include=["xbox_hdd.qcow2"])]
    library.config.server.token, library.config.server.token_is_ephemeral = "secreto", False
    main = create_app(library.config, library)
    local = TestClient(main, base_url="http://127.0.0.1:8710", client=("127.0.0.1", 1))
    public = TestClient(create_public_app(library.config, main), base_url="https://legion.ts.net", client=("127.0.0.1", 2))
    with local:
        got = main.state.devices.pair(main.state.devices.code(), "iPhone", "iphone")
        key = {"Authorization": f"Bearer {got['key']}"}
        assert public.get("/api/saves").status_code == 401
        assert public.get("/api/saves", headers={"Authorization": "Bearer secreto"}).status_code == 401
        info = public.get("/api/saves/xbox-disco", headers=key).json()
        bundle = public.get("/api/saves/xbox-disco/bundle", headers=key)
        assert bundle.headers["x-save-hash"] == info["hash"]
        big = b"x" * (6 * 1024 * 1024)
        sent = public.put(f"/api/saves/xbox-disco/bundle?base={info['hash']}", content=zipped({"xbox_hdd.qcow2": big}),
                          headers=key)
        assert sent.status_code == 200, sent.text
        assert (root / "xbox_hdd.qcow2").read_bytes() == big
        # Lo grande solo se acepta en partidas: el resto del puerto sigue con su tope.
        assert public.post("/api/voice", content=b"x" * (1024 * 1024), headers=key).status_code == 413
        # La lista de juegos del iPhone (UX1-B): también solo con la llave, y solo lo de emuladores.
        assert public.get("/api/companion/games", headers={"Authorization": "Bearer secreto"}).status_code == 401
        games = public.get("/api/companion/games", headers=key).json()["games"]
        emulated = {i.id for i in library.items() if i.category == "emulators"}
        assert games and {g["id"] for g in games} == emulated
        assert all({"title", "system", "last_played", "playtime", "favorite", "hero", "logo"} <= g.keys() for g in games)


def test_every_gba_game_brings_its_save_without_being_listed(tmp_path, monkeypatch):
    """2 dic 2026: Kirby no pasó al iPhone nuevo porque solo viajaban las partidas anotadas en `saves:`. Ahora, como las
    descargas, cada juego de GB, GBA y DS trae la suya: la que mGBA deja junto al ROM con su mismo nombre."""
    from fastapi.testclient import TestClient

    from orbital import companion, phone_games
    from orbital.catalog import Catalog
    from orbital.server import create_app, create_public_app
    from tests.conftest import FakeLauncher

    monkeypatch.setenv("ORBITAL_CONFIG", str(tmp_path / "config.yaml"))
    gba = tmp_path / "gba"
    gba.mkdir()
    (gba / "Kirby & The Amazing Mirror (USA).gba").write_bytes(b"rom")
    (gba / "Kirby & The Amazing Mirror (USA).sav").write_bytes(b"k" * 32)
    (gba / "Kirby & the Amazing Mirror.sav").write_bytes(b"otro")  # otro nombre: no es la de este ROM
    (gba / "Juego [!].gba").write_bytes(b"rom")  # corchetes en el nombre: no son un patrón
    (gba / "Juego [!].sav").write_bytes(b"j")
    cfg = parse_config({"server": {"token": "secreto"}, "esde": {"enabled": False}, "detect": {"enabled": False},
                        "steam": {"path": str(tmp_path / "nada")},
                        "saves": [{"id": "pikmin", "name": "Pikmin", "root": str(tmp_path / "gc")}],
                        "emulators": [{"id": "gba", "name": "Game Boy Advance", "executable": "mgba",
                                       "args": ["-f", "{rom}"], "rom_dirs": [str(gba)], "extensions": ["gba"]}]})
    library = Catalog(cfg, FakeLauncher())
    library.refresh()
    monkeypatch.setattr(companion.alexa_setup, "tailscale_url", lambda: "https://legion.ts.net")
    main = create_app(cfg, library)
    local = TestClient(main, base_url="http://127.0.0.1:8710", client=("127.0.0.1", 1))
    public = TestClient(create_public_app(cfg, main), base_url="https://legion.ts.net", client=("127.0.0.1", 2))
    with local:
        key = {"Authorization": f"Bearer {main.state.devices.pair(main.state.devices.code(), 'iPhone', 'iphone')['key']}"}
        games = {g["title"]: g for g in public.get("/api/companion/games", headers=key).json()["games"]}
        kirby = games["Kirby & The Amazing Mirror"]["partida"]
        assert kirby == "gba-kirby-the-amazing-mirror-usa"
        info = public.get(f"/api/saves/{kirby}", headers=key).json()
        assert (info["files"], info["size"]) == (1, 32)  # solo la de su nombre, no la otra
        bundle = public.get(f"/api/saves/{kirby}/bundle", headers=key)
        assert zipfile.ZipFile(io.BytesIO(bundle.content)).namelist() == ["Kirby & The Amazing Mirror (USA).sav"]
        assert public.get(f"/api/saves/{games['Juego']['partida']}", headers=key).json()["size"] == 1
        # Las anotadas siguen; un lugar que no existe sigue siendo 404.
        ids = {s["id"] for s in public.get("/api/saves", headers=key).json()["saves"]}
        assert {"pikmin", kirby} <= ids
        assert public.get("/api/saves/gba-no-existe", headers=key).status_code == 404
        # Subir del iPhone escribe junto al ROM, donde mGBA la busca.
        sent = public.put(f"/api/saves/{kirby}/bundle?base={info['hash']}", headers=key,
                          content=zipped({"Kirby & The Amazing Mirror (USA).sav": b"n" * 32}))
        assert sent.status_code == 200
        assert (gba / "Kirby & The Amazing Mirror (USA).sav").read_bytes() == b"n" * 32
    assert phone_games.PHONE_SAVES.keys() <= phone_games.PHONE_GAMES.keys()


def _imkvdb(entries: list[tuple[int, int, int]]) -> bytes:
    """Un índice de Ryujinx con (Program ID, tipo, número de partida) por entrada, como lo escribe LibHac."""
    import struct

    out = b"IMKV" + struct.pack("<II", 0, len(entries))
    for program, kind, save_id in entries:
        key = bytearray(0x40)
        struct.pack_into("<Q", key, 0, program)
        key[0x20] = kind
        value = bytearray(0x40)
        struct.pack_into("<Q", value, 0, save_id)
        out += b"IMEN" + struct.pack("<II", 0x40, 0x40) + bytes(key) + bytes(value)
    return out


def test_gamecube_and_switch_games_find_their_save_without_being_listed(tmp_path, monkeypatch):
    """Fer, 2 dic 2026: «que si mañana agregamos otros juegos funcione de manera automática». GameCube: los archivos de
    la tarjeta de Dolphin con el código del disco. Switch: la carpeta que el índice de Ryujinx le da a su Title ID."""
    from orbital import phone_games
    from orbital.library.models import LibraryItem, Runner

    # GameCube: Dolphin portátil, disco GPIE01 (Pikmin, USA) en .iso y uno europeo en .rvz.
    dolphin = tmp_path / "Dolphin-x64"
    card = dolphin / "User/GC/USA/Card A"
    card.mkdir(parents=True)
    (dolphin / "portable.txt").write_text("")
    (dolphin / "Dolphin.exe").write_bytes(b"")
    (card / "01-GPIE-Pikmin dataFile.gci").write_bytes(b"p" * 64)
    (card / "8P-GZLE-gczelda2.gci").write_bytes(b"z")  # otro juego: no viaja con Pikmin
    iso = tmp_path / "Pikmin.iso"
    iso.write_bytes(b"GPIE01" + b"\0" * 100)
    rvz = tmp_path / "Otro.rvz"
    rvz.write_bytes(b"RVZ\x01" + b"\0" * 0x54 + b"GXXP41" + b"\0" * 10)
    gc = LibraryItem(id="emu:gc:1", title="Pikmin", category="emulators", source="gc", system="gc",
                     runners=[Runner("dolphin", "Dolphin", [str(dolphin / "Dolphin.exe"), "-e", str(iso)])])
    assert phone_games.gc_game_id(iso) == "GPIE01" and phone_games.gc_game_id(rvz) == "GXXP41"

    # Switch: Ryujinx de AppData con su índice; el juego nuevo tiene el número 0x2a.
    appdata = tmp_path / "AppData"
    monkeypatch.setenv("APPDATA", str(appdata))
    ryu = appdata / "Ryujinx"
    (ryu / "bis/system/save/8000000000000000/0").mkdir(parents=True)
    (ryu / "bis/system/save/8000000000000000/0/imkvdb.arc").write_bytes(
        _imkvdb([(0x0100000000001000, 0, 0x5), (0x01006A800016E000, 3, 0x29), (0x01006A800016E000, 1, 0x2A)]))
    (ryu / "bis/user/save/000000000000002a/0").mkdir(parents=True)
    (ryu / "bis/user/save/000000000000002a/0/save.dat").write_bytes(b"s" * 10)
    (ryu / "bis/user/save/000000000000002a/1").mkdir()
    nsp = tmp_path / "Super Smash Bros. Ultimate [01006A800016E000].nsp"
    nsp.write_bytes(b"")
    switch = LibraryItem(id="emu:switch:1", title="Super Smash Bros. Ultimate", category="emulators", source="switch",
                         system="switch", runners=[Runner("ryujinx", "Ryujinx", [str(tmp_path / "Ryujinx.exe"), str(nsp)])])

    # Un .xci sin número en el nombre (su tabla va cifrada): el número sale de la ficha que Ryujinx guarda de cada juego.
    (ryu / "games/01007ef00011e000/gui").mkdir(parents=True)
    (ryu / "games/01007ef00011e000/gui/metadata.json").write_text('{"title": "The Legend of Zelda: Breath of the Wild"}')
    (ryu / "bis/user/save/0000000000000001/0").mkdir(parents=True)
    (ryu / "bis/user/save/0000000000000001/0/game_data.sav").write_bytes(b"z")
    (ryu / "bis/system/save/8000000000000000/0/imkvdb.arc").write_bytes(
        _imkvdb([(0x0100000000001000, 0, 0x5), (0x01006A800016E000, 3, 0x29), (0x01006A800016E000, 1, 0x2A),
                 (0x01007EF00011E000, 1, 0x1)]))
    xci = tmp_path / "The Legend of Zelda - Breath of the Wild.xci"
    xci.write_bytes(b"")
    zelda = LibraryItem(id="emu:switch:2", title="The Legend of Zelda - Breath of the Wild", category="emulators",
                        source="switch", system="switch",
                        runners=[Runner("ryujinx", "Ryujinx", [str(tmp_path / "Ryujinx.exe"), str(xci)])])

    slots = {s.id: s for s in phone_games.auto_saves([gc, switch, zelda])}
    assert set(slots) == {"gc-gpie01", "switch-01006a800016e000", "switch-01007ef00011e000"}
    store = SaveStore([], tmp_path / "anteriores", auto=lambda: list(slots.values()))
    pikmin = store.info("gc-gpie01")
    assert (pikmin["files"], pikmin["size"]) == (1, 64)  # solo la de Pikmin
    smash = store.info("switch-01006a800016e000")
    assert (smash["files"], smash["size"]) == (1, 10)  # la de la cuenta (tipo 1), sin el espejo «1»
    # Lo anotado en saves: gana; sin anotar, el iPhone usa el automático.
    assert phone_games.save_slot(switch, set()) == "switch-01006a800016e000"
    assert phone_games.save_slot(gc, {"pikmin"}) == "pikmin"
    assert phone_games.save_slot(gc, set()) == "gc-gpie01"


def test_a_wii_game_finds_its_save_in_dolphins_nand(tmp_path):
    """WarioWare: Smooth Moves (RODE01) no tenía lugar (3 dic 2026). Dolphin guarda cada juego de Wii en su NAND, en la
    carpeta de datos de su código: `Wii/title/00010000/<«RODE» en hex>/data`. Viaja todo lo de esa carpeta y nada más."""
    from orbital import phone_games
    from orbital.library.models import LibraryItem, Runner

    dolphin = tmp_path / "Dolphin-x64"
    (dolphin / "User/Wii/title/00010000/524f4445/data").mkdir(parents=True)
    (dolphin / "User/Wii/title/00010000/524f4445/data/save.bin").write_bytes(b"w" * 32)
    (dolphin / "User/Wii/title/00010000/524f4445/content").mkdir()  # lo del juego, no de la partida
    (dolphin / "User/Wii/title/00010000/524f4445/content/title.tmd").write_bytes(b"t")
    (dolphin / "User/Wii/title/00010000/53423445/data").mkdir(parents=True)  # otro juego
    (dolphin / "User/Wii/title/00010000/53423445/data/otro.bin").write_bytes(b"o")
    (dolphin / "portable.txt").write_text("")
    (dolphin / "Dolphin.exe").write_bytes(b"")
    wbfs = tmp_path / "WarioWare Smooth Moves.wbfs"
    wbfs.write_bytes(b"WBFS" + b"\0" * 0x1FC + b"RODE01" + b"\0" * 10)
    rvz = tmp_path / "Sin jugar.rvz"
    rvz.write_bytes(b"RVZ\x01" + b"\0" * 0x54 + b"RSBE01" + b"\0" * 10)
    def wii(item_id, rom):
        return LibraryItem(id=item_id, title=rom.stem, category="emulators", source="wii", system="wii",
                           runners=[Runner("dolphin", "Dolphin", [str(dolphin / "Dolphin.exe"), "-e", str(rom)])])

    assert phone_games.gc_game_id(wbfs) == "RODE01"
    slots = {s.id: s for s in phone_games.auto_saves([wii("emu:wii:1", wbfs), wii("emu:wii:2", rvz)])}
    assert set(slots) == {"wii-rode01"}  # el que nunca se jugó en la TV no tiene carpeta todavía
    store = SaveStore([], tmp_path / "anteriores", auto=lambda: list(slots.values()))
    info = store.info("wii-rode01")
    assert (info["files"], info["size"]) == (1, 32)

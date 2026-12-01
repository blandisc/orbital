"""Fase 4 del plan de juegos integrados: los archivos chicos de un juego con miles (God of War III, carpetas de PS3 o
Xbox 360) viajan juntos en paquetes sin comprimir, que se bajan por partes y se revisan con el sha256 de cada archivo."""

from __future__ import annotations

import hashlib
import io
import tarfile
from pathlib import Path

import pytest

from orbital import game_cloud, phone_games
from orbital.library.models import LibraryItem, Runner
from tests.test_game_cloud import FakeDrive, make, stored


def folder_game(tmp_path: Path, count: int = 80) -> LibraryItem:
    """Una carpeta de Xbox 360 con muchos archivos chicos, uno grande y uno de nombre larguísimo."""
    root = tmp_path / "Halo 3"
    for i in range(count):
        f = root / f"media/sub{i % 4}/pieza{i:03d}.bin"
        f.parent.mkdir(parents=True, exist_ok=True)
        f.write_bytes(bytes([i % 251]) * (i * 13 + 1))
    (root / "default.xex").write_bytes(b"X" * 2000)
    deep = root / ("d" * 120) / ("e" * 120) / "lejos.bin"
    deep.parent.mkdir(parents=True)
    deep.write_bytes(b"lejos")
    return LibraryItem(id="emu:x360:halo3", title="Halo 3", category="emulators", source="xbox360",
                       runners=[Runner("xenia", "Xenia", ["xenia.exe", str(root)])])


def untar(data: bytes) -> dict[str, bytes]:
    with tarfile.open(fileobj=io.BytesIO(data)) as tar:
        return {m.name: tar.extractfile(m).read() for m in tar.getmembers()}  # type: ignore[union-attr]


def test_small_files_go_in_packs_that_any_tar_opens(tmp_path, monkeypatch):
    monkeypatch.setattr(phone_games, "PACK_FILE_MAX", 1500)  # «default.xex» (2000) va solo
    monkeypatch.setattr(phone_games, "PACK_MAX", 40 * 1024)
    game = folder_game(tmp_path)
    files = phone_games.game_files(game)
    packs = phone_games.packs(files)
    assert len(packs) >= 2, "parte en varios paquetes"
    loose = {f.path for f in phone_games.loose(files, packs)}
    assert "Halo 3/default.xex" in loose, "lo grande va solo"
    assert any(p.endswith("lejos.bin") for p in loose), "un nombre que no cabe en el tar va solo"
    by_path = {f.path: f for f in files}
    seen: set[str] = set()
    for pack in packs:
        assert pack.path.startswith(f"{phone_games.PACK_DIR}/") and pack.size <= 40 * 1024
        data = phone_games.pack_bytes(pack)
        assert len(data) == pack.size
        inside = untar(data)
        assert list(inside) == [m.path for m in pack.members]
        for path, content in inside.items():
            assert content == by_path[path].source.read_bytes()
        seen |= set(inside)
    assert seen | loose == set(by_path), "nada se pierde ni se repite"
    assert not seen & loose
    # Siempre igual: los mismos archivos dan los mismos bytes (sin fecha ni dueño de la TV).
    assert phone_games.pack_bytes(phone_games.packs(phone_games.game_files(game))[0]) == phone_games.pack_bytes(packs[0])


def test_any_slice_of_a_pack_is_the_same_bytes(tmp_path):
    pack = phone_games.packs(phone_games.game_files(folder_game(tmp_path)))[0]
    whole = phone_games.pack_bytes(pack)
    for start, end in [(0, 1), (511, 513), (512, 9000), (len(whole) - 1030, len(whole)), (1234, len(whole))]:
        assert phone_games.pack_bytes(pack, start, end) == whole[start:end]


def test_a_game_with_few_files_goes_file_by_file(tmp_path):
    game = folder_game(tmp_path, count=10)
    assert phone_games.packs(phone_games.game_files(game)) == []
    prints = phone_games.Fingerprints(None)
    files = phone_games.game_files(game)
    prints.ensure(files)
    assert phone_games.game_version(prints, files, True) == prints.version(files), "sin paquetes, la huella de siempre"


def test_the_version_says_how_packs_are_made(tmp_path, monkeypatch):
    files = phone_games.game_files(folder_game(tmp_path))
    prints = phone_games.Fingerprints(None)
    prints.ensure(files)
    plain = phone_games.game_version(prints, files, False)
    packed = phone_games.game_version(prints, files, True)
    assert plain == prints.version(files) and packed and packed != plain
    monkeypatch.setattr(phone_games, "PACK_MAX", 64 * 1024)
    assert phone_games.game_version(prints, files, True) != packed, "otros paquetes: el iPhone no sigue uno a medias"


def _server(tmp_path: Path, monkeypatch):
    from fastapi.testclient import TestClient

    from orbital import companion
    from orbital.catalog import Catalog
    from orbital.config import parse_config
    from orbital.server import create_app, create_public_app
    from tests.conftest import FakeLauncher

    monkeypatch.setenv("ORBITAL_CONFIG", str(tmp_path / "config.yaml"))
    games = tmp_path / "x360"
    game = folder_game(games)
    cfg = parse_config({"server": {"token": "secreto"}, "esde": {"enabled": False}, "detect": {"enabled": False},
                        "steam": {"path": str(tmp_path / "nada")},
                        "emulators": [{"id": "x360", "name": "Xbox 360", "executable": "xenia", "system": "xbox360",
                                       "args": ["{rom}"], "rom_dirs": [str(games)], "extensions": ["xex"]}]})
    library = Catalog(cfg, FakeLauncher())
    library.refresh()
    monkeypatch.setattr(library, "items", lambda: [game])
    monkeypatch.setattr(companion.alexa_setup, "tailscale_url", lambda: "https://legion.ts.net")
    main = create_app(cfg, library)
    local = TestClient(main, base_url="http://127.0.0.1:8710", client=("127.0.0.1", 1))
    public = TestClient(create_public_app(cfg, main), base_url="https://legion.ts.net", client=("127.0.0.1", 2))
    return main, local, public, game


def test_the_iphone_gets_packs_by_parts_only_when_it_asks(tmp_path, monkeypatch):
    main, local, public, game = _server(tmp_path, monkeypatch)
    with local:
        got = main.state.devices.pair(main.state.devices.code(), "iPhone", "iphone")
        key = {"Authorization": f"Bearer {got['key']}"}
        old = public.get(f"/api/companion/games/files?id={game.id}", headers=key).json()
        assert "packs" not in old and len(old["files"]) == 82, "un iPhone de antes baja archivo por archivo, como hoy"
        new = public.get(f"/api/companion/games/files?id={game.id}&packs=1", headers=key).json()
        assert new["version"] != old["version"]
        pack = new["packs"][0]
        assert pack["path"] == "orbital-paquetes/001.tar" and len(pack["files"]) >= 80
        assert all(f["sha256"] for f in new["files"]), "cada archivo trae su sha256 para revisar lo que sale del paquete"
        url = f"/api/companion/games/file?id={game.id}&path={pack['path']}&packs=1"
        assert public.get(f"/api/companion/games/file?id={game.id}&path={pack['path']}", headers=key).status_code == 404
        assert public.get(url).status_code == 401, "solo con la llave del aparato"
        whole = public.get(url, headers={**key, "Accept-Encoding": "gzip"})
        assert whole.status_code == 200 and len(whole.content) == pack["size"]
        assert "gzip" not in whole.headers.get("content-encoding", "")
        assert whole.headers["x-game-version"] == new["version"] and whole.headers["etag"]
        by_path = {f["path"]: f for f in new["files"]}
        for path, content in untar(whole.content).items():
            assert hashlib.sha256(content).hexdigest() == by_path[path]["sha256"]
        # Se cortó a media bajada: iOS pide el resto con Range e If-Range y llega lo mismo.
        part = public.get(url, headers={**key, "Range": "bytes=1000-", "If-Range": whole.headers["etag"]})
        assert part.status_code == 206 and part.content == whole.content[1000:]
        assert part.headers["content-range"] == f"bytes 1000-{pack['size'] - 1}/{pack['size']}"
        other = public.get(url, headers={**key, "Range": "bytes=1000-", "If-Range": '"otro"'})
        assert other.status_code == 200 and other.content == whole.content, "si el paquete cambió, va entero"
        assert public.get(url, headers={**key, "Range": f"bytes={pack['size']}-"}).status_code == 416


@pytest.fixture
def small(monkeypatch):
    monkeypatch.setattr(game_cloud, "CHUNK", 4096)
    monkeypatch.setattr(game_cloud, "SIMPLE_MAX", 1024)


def test_onedrive_keeps_the_same_packs_and_not_thousands_of_files(tmp_path, small):
    drive = FakeDrive()
    game = folder_game(tmp_path)
    cloud = make(tmp_path, [game], drive)
    cloud.state["carry"][game.id] = {"title": game.title, "since": 0}
    assert cloud.step() is None
    up = stored(drive, game.id)
    files = phone_games.game_files(game)
    packs = phone_games.packs(files)
    assert set(up) == {p.path for p in packs} | {f.path for f in phone_games.loose(files, packs)}
    assert up[packs[0].path] == phone_games.pack_bytes(packs[0]), "el mismo paquete que baja de la TV"
    version = phone_games.game_version(cloud.prints, files, True)
    assert set(cloud.items_of(game.id, version)) == set(up)
    assert cloud.status(game.id)["total"] == sum(len(b) for b in up.values())
    # Cambia un archivo chico: solo sube otra vez su paquete.
    first = next(iter(packs[0].members)).source
    first.write_bytes(b"cambiado")
    before = drive.uploaded
    cloud.state["games"][game.id]["state"] = "en cola"
    assert cloud.step() is None
    newpack = phone_games.packs(phone_games.game_files(game))[0]
    assert drive.uploaded - before == newpack.size
    assert untar(stored(drive, game.id)[newpack.path])[newpack.members[0].path] == b"cambiado"

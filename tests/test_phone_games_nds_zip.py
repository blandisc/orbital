"""DS-Z: el .nds que viene dentro de un .zip viaja al iPhone (se saca una vez a `.orbital-nds/` junto al zip)."""

from __future__ import annotations

import hashlib
import os
import zipfile
from pathlib import Path

import pytest

from orbital import phone_games
from orbital.library.models import LibraryItem, Runner


@pytest.fixture(autouse=True)
def _fresh_state():
    phone_games._ZIP_INDEX.clear()
    phone_games._extract_failed.clear()
    phone_games._extract_queue.clear()
    yield
    worker = phone_games._extract_worker
    if worker is not None:
        worker.join(5)


def ds(rom: Path, title: str = "Mario Kart DS (USA)") -> LibraryItem:
    return LibraryItem(id=f"emu:nds:{rom.name}", title=title, category="emulators", source="nds", system="nds",
                       runners=[Runner("melonds", "melonDS", ["melonDS.exe", str(rom)])])


def make_zip(path: Path, members: dict[str, bytes]) -> Path:
    with zipfile.ZipFile(path, "w", zipfile.ZIP_DEFLATED) as archive:
        for name, data in members.items():
            archive.writestr(name, data)
    return path


def ready(files: list[phone_games.GameFile], prints: phone_games.Fingerprints) -> str | None:
    """Pide la huella hasta que la copia esté extraída (el hilo de fondo), como el iPhone que vuelve tras un 202."""
    for _ in range(2):
        prints.ensure(files)
        worker = phone_games._extract_worker
        if worker is not None:
            worker.join(5)
    prints.ensure(files)
    return prints.version(files)


def test_the_nds_inside_a_zip_goes_to_the_phone_as_an_nds(tmp_path):
    rom = b"NDS" * 1000
    zipped = make_zip(tmp_path / "Mario Kart DS (USA).zip", {"Mario Kart DS (USA).nds": rom, "readme.txt": b"hola"})
    item = ds(zipped)
    assert phone_games.match(item) == phone_games.Match(None, "delta", "nds")
    files = phone_games.game_files(item)
    assert [(f.path, f.size) for f in files] == [("Mario Kart DS (USA).nds", len(rom))]
    cache = tmp_path / ".orbital-nds" / "Mario Kart DS (USA).nds"
    assert files[0].source == cache and not cache.exists()  # la lista no extrae: solo lee el índice del zip
    prints = phone_games.Fingerprints()
    done, total = prints.ensure(files)  # el primer pedido de la huella la manda a extraer y dice «preparando»
    assert (done, prints.version(files) is None, total) == (0, True, len(rom))
    assert ready(files, prints) is not None
    assert cache.read_bytes() == rom
    assert prints.sha(files[0]) == hashlib.sha256(rom).hexdigest()
    assert cache.stat().st_mtime_ns == zipped.stat().st_mtime_ns  # la copia lleva la fecha del zip
    assert phone_games.game_files(item) == files  # la lista de después es la misma (el iPhone no ve un cambio)


def test_several_nds_the_largest_one_travels(tmp_path):
    zipped = make_zip(tmp_path / "Pack.zip", {"demo.nds": b"d" * 10, "sub/juego.NDS": b"j" * 500, "otro.nds": b"o" * 99})
    files = phone_games.game_files(ds(zipped))
    assert [(f.path, f.size) for f in files] == [("Pack.nds", 500)]
    assert phone_games.extract_nds(zipped).read_bytes() == b"j" * 500


def test_a_zip_without_nds_is_not_offered(tmp_path):
    zipped = make_zip(tmp_path / "Nada.zip", {"Nada.gba": b"g" * 10, "notas.txt": b"x"})
    assert phone_games.game_files(ds(zipped)) == []
    assert phone_games.extract_nds(zipped) is None
    broken = tmp_path / "Roto.zip"
    broken.write_bytes(b"esto no es un zip")
    assert phone_games.game_files(ds(broken)) == []
    assert not (tmp_path / ".orbital-nds").exists()


def test_with_both_nds_and_zip_the_game_goes_once(tmp_path):
    (tmp_path / "Tetris DS.nds").write_bytes(b"t" * 20)
    zipped = make_zip(tmp_path / "Tetris DS.zip", {"Tetris DS.nds": b"t" * 20})
    loose = ds(tmp_path / "Tetris DS.nds", "Tetris DS")
    assert [f.path for f in phone_games.game_files(loose)] == ["Tetris DS.nds"]
    assert phone_games.match(ds(zipped, "Tetris DS")) is None  # el zip ya no se ofrece: el mismo juego no sale dos veces
    assert phone_games.game_files(ds(zipped)) == []
    rows = phone_games.summary([loose, ds(zipped, "Tetris DS")], None)
    assert [r["id"] for r in rows] == [loose.id]  # un renglón en «Juegos en tu iPhone»


def test_a_changed_zip_is_extracted_again(tmp_path):
    zipped = make_zip(tmp_path / "Juego.zip", {"Juego.nds": b"1" * 100})
    item = ds(zipped)
    prints = phone_games.Fingerprints()
    first = phone_games.game_files(item)
    assert ready(first, prints) is not None
    make_zip(zipped, {"Juego.nds": b"2" * 150})
    stamp = zipped.stat().st_mtime_ns + 5_000_000_000
    os.utime(zipped, ns=(stamp, stamp))
    second = phone_games.game_files(item)
    assert second[0].size == 150 and not phone_games.nds_extracted(second[0])
    assert prints.sha(second[0]) is None and prints.version(second) is None  # la copia vieja no sale con la huella nueva
    assert ready(second, prints) is not None
    assert (tmp_path / ".orbital-nds" / "Juego.nds").read_bytes() == b"2" * 150


def test_the_cache_is_reused_while_the_zip_does_not_change(tmp_path, monkeypatch):
    zipped = make_zip(tmp_path / "Juego.zip", {"Juego.nds": b"n" * 64})
    target = phone_games.extract_nds(zipped)
    assert target is not None
    opened: list[str] = []
    real = zipfile.ZipFile.open

    def spy(self, name, *args, **kwargs):
        opened.append(str(name))
        return real(self, name, *args, **kwargs)

    monkeypatch.setattr(zipfile.ZipFile, "open", spy)
    assert phone_games.extract_nds(zipped) == target
    files = phone_games.game_files(ds(zipped))
    prints = phone_games.Fingerprints()
    assert prints.ensure(files) == (64, 64)  # lista sin extraer: la copia de antes sigue siendo la del zip
    assert opened == []


def test_a_zip_slip_name_only_writes_the_computed_copy(tmp_path):
    roms = tmp_path / "roms"
    roms.mkdir()
    zipped = make_zip(roms / "Malo.zip", {"../../fuera.nds": b"x" * 32})
    files = phone_games.game_files(ds(zipped))
    assert [f.path for f in files] == ["Malo.nds"]
    target = phone_games.extract_nds(zipped)
    assert target == roms / ".orbital-nds" / "Malo.nds" and target.read_bytes() == b"x" * 32
    assert not (tmp_path / "fuera.nds").exists() and not (tmp_path.parent / "fuera.nds").exists()
    assert sorted(p.name for p in (roms / ".orbital-nds").iterdir()) == ["Malo.nds"]  # sin «.part» a medias


def test_too_big_or_lying_zips_are_not_extracted(tmp_path, monkeypatch):
    zipped = make_zip(tmp_path / "Grande.zip", {"Grande.nds": b"g" * 2000})
    monkeypatch.setattr(phone_games, "NDS_ZIP_MAX", 1000)
    assert phone_games.game_files(ds(zipped)) == []  # más que un cartucho de DS: no se ofrece
    assert phone_games.extract_nds(zipped) is None
    assert not (tmp_path / ".orbital-nds").exists()


def test_a_failed_extraction_says_so_and_does_not_retry_the_same_zip(tmp_path, monkeypatch):
    zipped = make_zip(tmp_path / "Juego.zip", {"Juego.nds": b"n" * 64})
    files = phone_games.game_files(ds(zipped))

    def broken(*_a, **_k):
        raise OSError("disco lleno")

    monkeypatch.setattr(os, "replace", broken)
    assert phone_games.extract_nds(zipped) is None
    assert not list((tmp_path / ".orbital-nds").glob("*.part"))
    prints = phone_games.Fingerprints()
    prints.ensure(files)
    assert prints.unreadable(files)  # la TV dice «no pude leer», no se queda «preparando» para siempre
    monkeypatch.undo()
    prints.retry_failed()  # «Revisar ahora» lo vuelve a intentar
    assert ready(files, prints) is not None


def test_stale_copies_are_cleaned(tmp_path):
    keep = make_zip(tmp_path / "Queda.zip", {"Queda.nds": b"q" * 10})
    gone = make_zip(tmp_path / "Se va.zip", {"Se va.nds": b"s" * 10})
    shadow = make_zip(tmp_path / "Suelto.zip", {"Suelto.nds": b"z" * 10})
    for z in (keep, gone, shadow):
        assert phone_games.extract_nds(z) is not None
    cache = tmp_path / ".orbital-nds"
    (cache / ".Queda.nds.part").write_bytes(b"a medias")
    gone.unlink()
    (tmp_path / "Suelto.nds").write_bytes(b"z" * 10)
    phone_games.clean_nds_cache(cache)
    assert sorted(p.name for p in cache.iterdir()) == ["Queda.nds"]
    keep.unlink()
    phone_games.clean_nds_cache(cache)
    assert not cache.exists()  # vacía: se va también la carpeta


def test_the_save_stays_beside_the_zip_with_its_name(tmp_path):
    zipped = make_zip(tmp_path / "Pokemon Platino.zip", {"POKEMON_PL.nds": b"p" * 10})
    item = ds(zipped, "Pokemon Platino")
    assert phone_games.save_slot_id(item) == "nds-pokemon-platino"
    slot = phone_games._auto_save(item)
    assert slot is not None and slot.root == str(tmp_path) and slot.include == ["Pokemon Platino.sav"]
    assert [f.path for f in phone_games.game_files(item)] == ["Pokemon Platino.nds"]  # mismo nombre que su partida


def test_other_consoles_still_do_not_send_zips(tmp_path):
    zipped = make_zip(tmp_path / "Metroid Fusion.zip", {"Metroid Fusion.gba": b"m" * 10})
    gba = LibraryItem(id="emu:gba:1", title="Metroid Fusion", category="emulators", source="gba",
                      runners=[Runner("mgba", "mGBA", ["mgba.exe", "-f", str(zipped)])])
    assert phone_games.game_files(gba) == []


def test_the_library_does_not_list_the_hidden_copy(tmp_path):
    from orbital.config import EmulatorConfig
    from orbital.library import emulators
    from orbital.library_watch import folder_signature

    make_zip(tmp_path / "Juego.zip", {"Juego.nds": b"n" * 10})
    before = folder_signature([(tmp_path, True)])
    assert phone_games.extract_nds(tmp_path / "Juego.zip") is not None
    assert folder_signature([(tmp_path, True)]) == before  # el vigía no reescanea la biblioteca por la copia
    emu = EmulatorConfig(id="melonds", name="melonDS", executable="melonDS.exe", args=["{rom}"],
                         extensions=[".nds", ".zip"], rom_dirs=[str(tmp_path)], system="nds")
    assert [i.title for i in emulators.scan(emu)] == ["Juego"]

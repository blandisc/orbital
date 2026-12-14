"""Partidas honestas (14 dic 2026). Kirby & The Amazing Mirror: la TV anunció «12 dic 22:56» de unos bytes de hace un mes
(la fecha era la de la copia), una partida en blanco pisó la buena sin dejar rastro (la bitácora se borraba al arrancar)
y junto al ROM había otra `.sav` del mismo juego con otro nombre. Todo con carpetas temporales: nunca las de verdad."""

from __future__ import annotations

import io
import os
import time
import zipfile

import pytest

from orbital import saves
from orbital.saves import SaveConfig, SaveError, SaveStore, is_blank

SAVE = "Kirby & The Amazing Mirror (USA).sav"
OLD = 1_700_000_000.0  # 14 nov 2023: la fecha de juego de la partida de la TV


def zipped(files: dict[str, bytes]) -> bytes:
    buf = io.BytesIO()
    with zipfile.ZipFile(buf, "w") as z:
        for name, data in files.items():
            z.writestr(name, data)
    return buf.getvalue()


@pytest.fixture
def kirby(tmp_path):
    gba = tmp_path / "gba"
    gba.mkdir()
    (gba / "Kirby & The Amazing Mirror (USA).gba").write_bytes(b"rom")
    (gba / SAVE).write_bytes(b"k" * 32)
    os.utime(gba / SAVE, (OLD, OLD))
    store = SaveStore([SaveConfig(id="gba-kirby", name="Kirby", root=str(gba), include=[SAVE])], tmp_path / "partidas")
    return store, gba


def log_lines(store: SaveStore) -> list[str]:
    path = store.backups / saves.LOG_NAME
    return path.read_text(encoding="utf-8").splitlines() if path.exists() else []


# 1 · Bitácora propia ---------------------------------------------------------------------------------------------------

def test_every_write_and_refusal_lands_in_the_saves_log_with_who_and_hashes(kirby):
    store, _ = kirby
    tv = store.info("gba-kirby")["hash"]
    new = store.write("gba-kirby", zipped({SAVE: b"i" * 32}), base=tv, device="iPhone de Fer (iphone)",
                      played_at=OLD + 100)
    with pytest.raises(SaveError):
        store.write("gba-kirby", zipped({SAVE: b"x" * 32}), base="vieja", device="iPhone de Fer (iphone)")
    store.log("gba-kirby", "traer", "iPhone de Fer (iphone)", None, new, size=120)
    lines = log_lines(store)
    assert len(lines) == 3
    assert " · subir · iPhone de Fer (iphone) · " in lines[0] and f"{tv[:12]}→{new[:12]}" in lines[0]
    assert "force=no" in lines[0] and "32 B" in lines[0] and "origen=iphone" in lines[0]
    assert " · descartar · " in lines[1] and "motivo=conflicto" in lines[1]
    assert " · traer · " in lines[2] and "120 B" in lines[2]


def test_the_log_rotates_by_size_and_keeps_three_old_ones(kirby, monkeypatch):
    store, _ = kirby
    monkeypatch.setattr(saves, "LOG_MAX", 400)
    for i in range(40):
        store.log("gba-kirby", "traer", f"aparato {i}", None, "a" * 32, size=i)
    names = sorted(p.name for p in store.backups.glob("partidas.log*"))
    assert names == ["partidas.log", "partidas.log.1", "partidas.log.2", "partidas.log.3"]
    assert all(p.stat().st_size <= 400 for p in store.backups.glob("partidas.log*"))
    assert "aparato 39" in log_lines(store)[-1]


def test_the_device_name_cannot_break_the_log_line(kirby):
    store, _ = kirby
    store.log("gba-kirby", "traer", "iPhone\nfalso · subir", None, None)
    assert len(log_lines(store)) == 1


# 2 · Fechas honestas ---------------------------------------------------------------------------------------------------

def test_a_save_from_the_iphone_keeps_its_play_date_not_the_copy_date(kirby):
    store, gba = kirby
    info = store.info("gba-kirby")
    assert (info["updated"], info["origin"]) == (OLD, "tv")  # lo escribió mGBA: la fecha del archivo
    played = OLD + 86_400
    store.write("gba-kirby", zipped({SAVE: b"i" * 32}), base=info["hash"], played_at=played)
    after = store.info("gba-kirby")
    assert (after["updated"], after["origin"]) == (played, "iphone")
    assert (gba / SAVE).stat().st_mtime == pytest.approx(played)  # el archivo también: mGBA y el Explorador lo ven igual


def test_an_old_iphone_without_play_date_gets_the_arrival_time(kirby):
    store, _ = kirby
    before = time.time()
    store.write("gba-kirby", zipped({SAVE: b"i" * 32}), base=store.info("gba-kirby")["hash"])
    assert store.info("gba-kirby")["updated"] >= before - 1


@pytest.mark.parametrize("bogus", [10.0, time.time() + 86_400 * 30], ids=["1970", "futuro"])
def test_an_impossible_play_date_is_not_believed(kirby, bogus):
    store, _ = kirby
    before = time.time()
    store.write("gba-kirby", zipped({SAVE: b"i" * 32}), base=store.info("gba-kirby")["hash"], played_at=bogus)
    assert before - 1 <= store.info("gba-kirby")["updated"] <= time.time() + 1


def test_restoring_an_earlier_save_brings_back_its_own_date(kirby):
    store, gba = kirby
    tv = store.info("gba-kirby")["hash"]
    sent = store.write("gba-kirby", zipped({SAVE: b"i" * 32}), base=tv, played_at=OLD + 5_000)
    history = store.history("gba-kirby")
    assert [(h["hash"], h["updated"], h["origin"]) for h in history] == [(tv, OLD, "tv")]
    store.restore("gba-kirby", history[0]["name"], device="iPhone de Fer (iphone)")
    info = store.info("gba-kirby")
    assert (info["hash"], info["updated"], info["origin"]) == (tv, OLD, "restore")
    assert (gba / SAVE).stat().st_mtime == pytest.approx(OLD)
    assert " · restore · iPhone de Fer (iphone) · " in log_lines(store)[-1]
    # La que llegó del iPhone quedó guardada con su fecha y origen.
    assert {h["hash"]: (h["updated"], h["origin"]) for h in store.history("gba-kirby")}[sent] == (OLD + 5_000, "iphone")


def test_when_the_emulator_writes_again_the_file_date_is_the_truth(kirby):
    store, gba = kirby
    store.write("gba-kirby", zipped({SAVE: b"i" * 32}), base=store.info("gba-kirby")["hash"], played_at=OLD + 10)
    (gba / SAVE).write_bytes(b"m" * 32)  # mGBA guarda
    later = OLD + 999_999
    os.utime(gba / SAVE, (later, later))
    assert (store.info("gba-kirby")["updated"], store.info("gba-kirby")["origin"]) == (later, "tv")


def test_a_backup_from_before_the_index_uses_its_name_stamp(kirby):
    store, _ = kirby
    folder = store.backups / "gba-kirby"
    folder.mkdir(parents=True)
    (folder / "20261203-221500-abc.zip").write_bytes(zipped({SAVE: b"v" * 32}))
    entry = store.history("gba-kirby")[0]
    assert entry["origin"] is None
    assert entry["updated"] == time.mktime(time.strptime("20261203-221500", "%Y%m%d-%H%M%S"))


# 3 · Una partida en blanco no pisa una con avance ----------------------------------------------------------------------

@pytest.mark.parametrize("blank", [b"\x00" * 32_768, b"\xff" * 32_768, b"\x00\xff" * 16_384], ids=["ceros", "ff", "mezcla"])
def test_a_blank_save_never_replaces_one_with_progress_even_with_force(kirby, blank):
    store, gba = kirby
    tv = store.info("gba-kirby")["hash"]
    for force in (False, True):
        with pytest.raises(SaveError) as err:
            store.write("gba-kirby", zipped({SAVE: blank}), base=tv, force=force, device="iPhone de Fer (iphone)")
        assert err.value.status == 409 and err.value.extra == {"hash": tv, "reason": "blank"}
        assert "en blanco" in err.value.message
    assert (gba / SAVE).read_bytes() == b"k" * 32
    assert all("motivo=en blanco" in line for line in log_lines(store))


def test_a_blank_save_goes_in_only_when_the_device_confirms(kirby):
    store, gba = kirby
    store.write("gba-kirby", zipped({SAVE: b"\xff" * 64}), base=store.info("gba-kirby")["hash"], allow_blank=True)
    assert (gba / SAVE).read_bytes() == b"\xff" * 64
    assert store.info("gba-kirby")["blank"] is True
    assert "en_blanco=confirmada" in log_lines(store)[-1]
    assert store.history("gba-kirby")  # la de antes sigue para regresarla


def test_a_blank_save_over_nothing_or_over_blank_is_fine(kirby):
    store, gba = kirby
    (gba / SAVE).write_bytes(b"\x00" * 32)
    store.write("gba-kirby", zipped({SAVE: b"\xff" * 32}), base=store.info("gba-kirby")["hash"])
    (gba / SAVE).unlink()
    store.write("gba-kirby", zipped({SAVE: b"\x00" * 32}), base=None)
    assert (gba / SAVE).read_bytes() == b"\x00" * 32


def test_restoring_a_blank_backup_needs_the_same_confirmation(kirby):
    store, gba = kirby
    (gba / SAVE).write_bytes(b"\x00" * 32)
    store.write("gba-kirby", zipped({SAVE: b"k" * 32}), base=store.info("gba-kirby")["hash"])
    name = store.history("gba-kirby")[0]["name"]
    with pytest.raises(SaveError) as err:
        store.restore("gba-kirby", name)
    assert err.value.extra["reason"] == "blank"
    store.restore("gba-kirby", name, allow_blank=True)
    assert (gba / SAVE).read_bytes() == b"\x00" * 32


def test_is_blank():
    assert is_blank({"a": b"\x00\xff\x00", "b": b""}) and not is_blank({"a": b"\x00\x01"})


def test_a_blank_save_with_the_cartridge_clock_is_still_blank():
    """Pokémon de GBA y GBC y la DS (DeSmuME): el reloj va al final (16 bytes en GBA, 44 o 48 en GB/GBC, 122 en DS) y trae la hora aunque la
    partida esté vacía. Sin contar esa cola sigue en blanco; con avance antes de la cola, no (14 dic 2026)."""
    clock = bytes(range(1, 123))  # hasta la cola de DeSmuME (DS, 122 bytes)
    for size, tail in ((131072, 16), (32768, 44), (32768, 48), (8192, 16), (512 * 1024, 122), (8 * 1024 * 1024, 122)):
        assert is_blank({"p.sav": b"\xff" * size + clock[:tail]}), (size, tail)
        assert not is_blank({"p.sav": b"\xff" * (size - 1) + b"\x07" + clock[:tail]}), (size, tail)
    # Un tamaño que no es de partida con reloj: la cola cuenta como datos.
    assert not is_blank({"p.sav": b"\xff" * 1000 + b"\x07"})


# 4 · Huérfanas ---------------------------------------------------------------------------------------------------------

def test_an_orphan_save_of_the_same_game_is_reported_once_and_never_touched(kirby):
    store, gba = kirby
    orphan = gba / "Kirby & the Amazing Mirror.sav"
    orphan.write_bytes(b"otra" * 8)
    (gba / "Kirby & The Amazing Mirror (Europe).gba").write_bytes(b"rom")  # otra región con su ROM: tiene su lugar
    (gba / "Kirby & The Amazing Mirror (Europe).sav").write_bytes(b"e" * 32)
    (gba / "Metroid Fusion (USA).sav").write_bytes(b"m" * 32)  # otro juego
    first = store.info("gba-kirby")["orphans"]
    assert [(o["name"], o["size"]) for o in first] == [("Kirby & the Amazing Mirror.sav", 32)]
    store.info("gba-kirby")
    store.list()
    noted = [line for line in log_lines(store) if " · huérfana · " in line]
    assert len(noted) == 1 and "archivo=Kirby & the Amazing Mirror.sav" in noted[0]
    assert orphan.read_bytes() == b"otra" * 8  # ni se mueve ni se borra
    # Ni viaja con la partida ni la pisa una que llega.
    data, _ = store.bundle("gba-kirby")
    assert zipfile.ZipFile(io.BytesIO(data)).namelist() == [SAVE]
    store.write("gba-kirby", zipped({SAVE: b"i" * 32}), base=store.info("gba-kirby")["hash"])
    assert orphan.read_bytes() == b"otra" * 8


def test_slots_with_wildcards_have_no_orphans(tmp_path):
    card = tmp_path / "card"
    card.mkdir()
    (card / "01-GPIE-Pikmin.gci").write_bytes(b"p")
    store = SaveStore([SaveConfig(id="gc", root=str(card), include=["*-GPIE-*.gci"])], tmp_path / "partidas")
    assert store.info("gc")["orphans"] == []


def test_no_save_yet_still_finds_the_orphan_by_the_slot_name(tmp_path):
    gba = tmp_path / "gba"
    gba.mkdir()
    (gba / "kirby & the amazing mirror.SAV").write_bytes(b"x")
    store = SaveStore([SaveConfig(id="k", root=str(gba), include=[SAVE])], tmp_path / "partidas")
    info = store.info("k")
    assert (info["files"], info["updated"], info["origin"]) == (0, None, None)
    assert [o["name"] for o in info["orphans"]] == ["kirby & the amazing mirror.SAV"]


# Por la red: quién, traer y «se está jugando» también quedan -----------------------------------------------------------

def test_the_public_port_logs_who_took_and_who_sent(library, tmp_path, monkeypatch):
    from fastapi.testclient import TestClient

    from orbital import companion
    from orbital.server import create_app, create_public_app

    monkeypatch.setattr(companion.alexa_setup, "tailscale_url", lambda: "https://legion.ts.net")
    gba = tmp_path / "gba"
    gba.mkdir()
    (gba / SAVE).write_bytes(b"k" * 32)
    library.config.saves = [SaveConfig(id="gba-kirby", root=str(gba), include=[SAVE])]
    main = create_app(library.config, library)
    store = SaveStore(library.config.saves, tmp_path / "partidas")
    main.state.deps.extra["saves"] = store
    local = TestClient(main, base_url="http://127.0.0.1:8710", client=("127.0.0.1", 1))
    public = TestClient(create_public_app(library.config, main), base_url="https://legion.ts.net", client=("127.0.0.1", 2))
    with local:
        key = {"Authorization": f"Bearer {main.state.devices.pair(main.state.devices.code(), 'iPhone', 'iphone')['key']}"}
        info = public.get("/api/saves/gba-kirby", headers=key).json()
        assert public.get("/api/saves/gba-kirby/bundle", headers=key).status_code == 200
        sent = public.put("/api/saves/gba-kirby/bundle", headers=key, content=zipped({SAVE: b"\x00" * 32}),
                          params={"base": info["hash"]})
        assert sent.status_code == 409 and sent.json()["detail"]["reason"] == "blank"
        sent = public.put("/api/saves/gba-kirby/bundle", headers=key, content=zipped({SAVE: b"i" * 32}),
                          params={"base": info["hash"], "played_at": OLD})
        assert sent.json()["origin"] == "iphone" and sent.json()["updated"] == OLD
        monkeypatch.setattr(main.state.catalog.launcher, "status", lambda: {"title": "Kirby"})
        assert public.put("/api/saves/gba-kirby/bundle", headers=key, content=zipped({SAVE: b"j" * 32})).status_code == 423
    lines = log_lines(store)
    assert [line.split(" · ")[2] for line in lines] == ["traer", "descartar", "subir", "descartar"]
    assert all(" · iPhone (iphone) · " in line for line in lines)
    assert "motivo=se está jugando en la TV" in lines[-1]

"""Fase 8 del plan de juegos integrados: «Llevar conmigo» con OneDrive, contra un OneDrive falso (nunca el de Fernando)."""

from __future__ import annotations

import json
import os
import re
from pathlib import Path
from typing import Any
from urllib.parse import unquote

import pytest

from orbital import game_cloud, phone_games
from orbital.library.models import LibraryItem, Runner

GRAPH = game_cloud.GRAPH


class FakeDrive:
    """Lo justo de Microsoft Graph: la carpeta de la app, subidas por partes, listar, borrar y enlaces de bajada."""

    def __init__(self) -> None:
        self.files: dict[str, bytes] = {}  # ruta dentro de la carpeta de la app → bytes
        self.ids: dict[str, str] = {}  # ruta → id
        self.sessions: dict[str, dict] = {}
        self.calls: list[tuple[str, str]] = []
        self.uploaded = 0  # bytes recibidos (para ver que no empieza de cero)
        self.fail_after: int | None = None  # cortar la red tras N partes
        self.quota: int | None = None
        self.write = True
        self.n = 0

    def _id(self, path: str) -> str:
        self.n += 1
        self.ids[path] = f"id{self.n}"
        return self.ids[path]

    @staticmethod
    def ok(status: int, data: dict | None = None) -> tuple[int, dict, bytes]:
        return status, {}, json.dumps(data or {}).encode()

    def __call__(self, method: str, url: str, headers: dict, data: bytes | None):
        self.calls.append((method, url))
        if url.startswith("https://upload.fake/"):
            return self.chunk(method, url, headers, data)
        assert headers.get("Authorization") == "Bearer t", "Graph siempre con la llave"
        path = url[len(GRAPH):]
        if not self.write and method in ("PUT", "POST", "DELETE"):
            return self.ok(403, {"error": {"code": "accessDenied"}})
        if m := re.fullmatch(r"/me/drive/special/approot:/(.+):/content", path):
            if self.quota is not None and len(data or b"") > self.quota:
                return self.ok(507, {"error": {"code": "quotaLimitReached"}})
            rel = unquote(m.group(1))
            self.files[rel] = data or b""
            self.uploaded += len(data or b"")
            return self.ok(201, {"id": self._id(rel)})
        if m := re.fullmatch(r"/me/drive/special/approot:/(.+):/createUploadSession", path):
            self.n += 1
            url = f"https://upload.fake/s{self.n}"
            self.sessions[url] = {"path": unquote(m.group(1)), "data": b""}
            return self.ok(200, {"uploadUrl": url})
        if m := re.fullmatch(r"/me/drive/special/approot:/(.+):/children\?.*", path):
            folder = unquote(m.group(1)).rstrip("/") + "/"
            inside = [p for p in self.files if p.startswith(folder)]
            if not inside:
                return self.ok(404)
            names: dict[str, dict] = {}
            for p in inside:
                rest = p[len(folder):]
                head = rest.split("/")[0]
                names[head] = ({"name": head, "folder": {}} if "/" in rest
                               else {"name": head, "id": self.ids[p], "size": len(self.files[p]), "file": {}})
            return self.ok(200, {"value": list(names.values())})
        if m := re.fullmatch(r"/me/drive/special/approot:/(.+)", path):
            if method == "DELETE":
                folder = unquote(m.group(1)).rstrip("/") + "/"
                for p in [p for p in self.files if p.startswith(folder)]:
                    del self.files[p]
                return self.ok(204)
        if m := re.fullmatch(r"/me/drive/items/([^?]+)(\?.*)?", path):
            item = unquote(m.group(1))
            where = next((p for p, i in self.ids.items() if i == item and p in self.files), None)
            if where is None:
                return self.ok(404)
            if method == "DELETE":
                del self.files[where]
                return self.ok(204)
            return self.ok(200, {"id": item, "@microsoft.graph.downloadUrl": f"https://download.fake/{item}?tempauth=1"})
        return self.ok(400, {"error": {"code": "invalidRequest", "message": path}})

    def chunk(self, method, url, headers, data):
        session = self.sessions.get(url)
        if session is None:
            return self.ok(404)
        if method == "GET":
            return self.ok(200, {"nextExpectedRanges": [f"{len(session['data'])}-"]})
        if self.fail_after is not None:
            if self.fail_after == 0:
                raise ConnectionError("se cortó la red")
            self.fail_after -= 1
        start, end, total = map(int, re.fullmatch(r"bytes (\d+)-(\d+)/(\d+)", headers["Content-Range"]).groups())
        assert start == len(session["data"]) and len(data) == end - start + 1
        assert "Authorization" not in headers, "la dirección de la sesión ya trae su permiso"
        session["data"] += data
        self.uploaded += len(data)
        if len(session["data"]) < total:
            return self.ok(202, {"nextExpectedRanges": [f"{len(session['data'])}-"]})
        self.files[session["path"]] = session["data"]
        del self.sessions[url]
        return self.ok(201, {"id": self._id(session["path"])})


class Client:
    def __init__(self) -> None:
        self.can_write = True

    def _access(self) -> str:
        return "t"


@pytest.fixture
def small(monkeypatch):
    monkeypatch.setattr(game_cloud, "CHUNK", 8)  # partes chicas para ver la subida por partes
    monkeypatch.setattr(game_cloud, "SIMPLE_MAX", 10)


def gba(tmp_path: Path, name: str = "Pokemon - Esmeralda (USA)", data: bytes = b"e" * 30) -> LibraryItem:
    rom = tmp_path / f"{name}.gba"
    rom.write_bytes(data)
    return LibraryItem(id=f"emu:gba:{name}", title=name, category="emulators", source="gba",
                       runners=[Runner("mgba", "mGBA", ["mgba.exe", "-f", str(rom)])])


def xbox360(tmp_path: Path) -> LibraryItem:
    """Un paquete: el archivo grande y su carpeta «.data» con archivos chicos."""
    package = tmp_path / "4D5307E6"
    package.write_bytes(b"P" * 25)
    data = tmp_path / "4D5307E6.data"
    data.mkdir()
    (data / "Data0000").write_bytes(b"d0")
    (data / "Data0001").write_bytes(b"d1")
    return LibraryItem(id="emu:x360:bo2", title="Call of Duty: Black Ops II", category="emulators", source="xbox360",
                       runners=[Runner("xenia", "Xenia", ["xenia.exe", str(package)])])


def make(tmp_path: Path, items: list[LibraryItem], drive: FakeDrive, events: list | None = None) -> game_cloud.GameCloud:
    client: Any = Client()  # solo lo que usa la nube: la llave y si hay permiso
    return game_cloud.GameCloud(client, tmp_path / "nube.json", lambda: items, phone_games.Fingerprints(None),
                                send=drive, publish=(events.append if events is not None else None))


def stored(drive: FakeDrive, tv_id: str) -> dict[str, bytes]:
    folder = game_cloud.folder_of(tv_id) + "/"
    return {p[len(folder):]: b for p, b in drive.files.items() if p.startswith(folder)}


def test_carrying_a_game_uploads_it_by_parts_and_gives_the_iphone_its_ids(tmp_path, small):
    drive = FakeDrive()
    game = gba(tmp_path)
    cloud = make(tmp_path, [game], drive)
    cloud.state["carry"][game.id] = {"title": game.title, "since": 0}
    assert cloud.step() is None
    assert stored(drive, game.id) == {"Pokemon - Esmeralda (USA).gba": b"e" * 30}
    assert sum(1 for m, u in drive.calls if u.startswith("https://upload.fake/") and m == "PUT") == 4, "30 bytes en partes de 8"
    files = phone_games.game_files(game)
    version = cloud.prints.version(files)
    assert version and list(cloud.items_of(game.id, version)) == ["Pokemon - Esmeralda (USA).gba"]
    assert cloud.items_of(game.id, "otra") == {}, "otra versión: el iPhone no baja algo viejo"
    assert cloud.status(game.id) == {"carry": True, "state": "listo", "done": 30, "total": 30, "how": ""}
    item_id = cloud.items_of(game.id, version)["Pokemon - Esmeralda (USA).gba"]
    assert cloud.download_url(item_id).startswith("https://download.fake/")


def test_a_package_with_small_files_goes_whole(tmp_path, small):
    drive = FakeDrive()
    bo2 = xbox360(tmp_path)
    cloud = make(tmp_path, [bo2], drive)
    cloud.carry(bo2, True)
    cloud.worker and cloud.worker.join(5)
    assert stored(drive, bo2.id) == {"4D5307E6": b"P" * 25, "4D5307E6.data/Data0000": b"d0", "4D5307E6.data/Data0001": b"d1"}


def test_a_cut_resumes_where_it_was_even_after_a_restart(tmp_path, small):
    drive = FakeDrive()
    game = gba(tmp_path, data=bytes(range(40)))
    cloud = make(tmp_path, [game], drive)
    cloud.state["carry"][game.id] = {"title": game.title, "since": 0}
    drive.fail_after = 2  # dos partes y se va la red
    assert cloud.step() == game_cloud.RETRY_WAIT
    assert cloud.status(game.id)["state"] == "subiendo" and cloud.status(game.id)["done"] == 16
    cloud.save(force=True)
    drive.fail_after = None
    again = make(tmp_path, [game], drive)  # la TV se reinició
    assert again.step() is None
    assert stored(drive, game.id)["Pokemon - Esmeralda (USA).gba"] == bytes(range(40))
    assert drive.uploaded == 40, "siguió donde iba: nada se mandó dos veces"


def test_only_what_changed_goes_up_again_and_what_left_is_deleted(tmp_path, small):
    drive = FakeDrive()
    bo2 = xbox360(tmp_path)
    cloud = make(tmp_path, [bo2], drive)
    cloud.state["carry"][bo2.id] = {"title": bo2.title, "since": 0}
    cloud.step()
    before = drive.uploaded
    data = tmp_path / "4D5307E6.data"
    (data / "Data0001").write_bytes(b"D1")  # cambió
    (data / "Data0000").unlink()  # ya no está
    st = (data / "Data0001").stat()
    os.utime(data / "Data0001", ns=(st.st_atime_ns, st.st_mtime_ns + 5_000_000_000))
    assert cloud.step() is None
    assert stored(drive, bo2.id) == {"4D5307E6": b"P" * 25, "4D5307E6.data/Data0001": b"D1"}
    assert drive.uploaded - before == 2, "solo el archivo que cambió"


def test_without_permission_it_says_so_once_and_goes_on_after(tmp_path, small):
    drive = FakeDrive()
    events: list = []
    game = gba(tmp_path)
    cloud = make(tmp_path, [game], drive, events)
    cloud.client.can_write = False  # pyright: ignore[reportAttributeAccessIssue]
    cloud.state["carry"][game.id] = {"title": game.title, "since": 0}
    cloud.step()
    cloud.step()
    assert cloud.status(game.id)["state"] == "problema" and "Deja a Orbital guardar copias" in cloud.status(game.id)["how"]
    assert [e["code"] for e in events] == ["permiso"], "se avisa una vez, no cada hora"
    cloud.client.can_write = True  # pyright: ignore[reportAttributeAccessIssue]
    assert cloud.step() is None
    assert cloud.status(game.id)["state"] == "listo" and cloud.overview()["problem"] is None


def test_a_full_onedrive_is_said(tmp_path, small):
    drive = FakeDrive()
    drive.quota = 1
    events: list = []
    bo2 = xbox360(tmp_path)
    cloud = make(tmp_path, [bo2], drive, events)
    cloud.state["carry"][bo2.id] = {"title": bo2.title, "since": 0}
    cloud.step()
    assert events[0]["code"] == "lleno" and "lleno" in cloud.status(bo2.id)["how"]


def test_the_weekly_check_puts_back_what_went_missing_and_can_be_turned_off(tmp_path, small):
    drive = FakeDrive()
    now = [1_000_000.0]
    game = gba(tmp_path)
    cloud = make(tmp_path, [game], drive)
    cloud.clock = lambda: now[0]
    cloud.state["carry"][game.id] = {"title": game.title, "since": 0}
    cloud.step()
    folder = game_cloud.folder_of(game.id)
    del drive.files[f"{folder}/Pokemon - Esmeralda (USA).gba"]  # alguien lo borró de OneDrive
    now[0] += game_cloud.WEEK + 1
    cloud.set_weekly(False)
    cloud.step()
    assert stored(drive, game.id) == {}, "apagada: no revisa"
    cloud.set_weekly(True)
    cloud.step()  # revisa: falta → en cola
    cloud.step()  # y lo vuelve a subir
    assert stored(drive, game.id) == {"Pokemon - Esmeralda (USA).gba": b"e" * 30}
    assert cloud.state["checked_at"] == now[0]


def test_not_carrying_it_anymore_removes_it_from_onedrive_only(tmp_path, small):
    drive = FakeDrive()
    game = gba(tmp_path)
    cloud = make(tmp_path, [game], drive)
    cloud.state["carry"][game.id] = {"title": game.title, "since": 0}
    cloud.step()
    cloud.start = lambda: None  # type: ignore[method-assign]  # sin hilo: la prueba da las vueltas
    cloud.carry(game, False)
    cloud.step()
    assert stored(drive, game.id) == {}
    assert (tmp_path / "Pokemon - Esmeralda (USA).gba").exists(), "la copia de la TV no se toca"
    assert cloud.status(game.id)["carry"] is False, "lo que quitaste a mano no vuelve a subir solo"


def test_every_ready_game_goes_up_by_itself_once_there_is_permission(tmp_path, small):
    """JM1-A: todos los listos suben solos; lo que no tiene archivos no entra; sin permiso de escritura, nada."""
    drive = FakeDrive()
    ready = gba(tmp_path)
    empty = LibraryItem(id="emu:gba:nada", title="Sin archivo", category="emulators", source="gba",
                        runners=[Runner("mgba", "mGBA", ["mgba.exe", "-f", str(tmp_path / "no-existe.gba")])])
    cloud = make(tmp_path, [ready, empty], drive)
    cloud.client.can_write = False
    assert cloud.automatic is False
    cloud.step()
    assert cloud.state["carry"] == {} and drive.calls == [], "sin permiso no sube nada ni avisa"
    cloud.client.can_write = True
    cloud.step()
    assert set(cloud.state["carry"]) == {ready.id}
    assert stored(drive, ready.id) == {"Pokemon - Esmeralda (USA).gba": b"e" * 30}
    cloud.state["all"] = False
    assert cloud.automatic is False, "si se apaga, solo los marcados"


def test_the_iphone_carries_and_gets_cloud_links_with_its_key(tmp_path, monkeypatch, small):
    from fastapi.testclient import TestClient

    from orbital import companion
    from orbital.catalog import Catalog
    from orbital.config import parse_config
    from orbital.library import onedrive
    from orbital.server import create_app, create_public_app
    from tests.conftest import FakeLauncher

    monkeypatch.setenv("ORBITAL_CONFIG", str(tmp_path / "config.yaml"))
    drive = FakeDrive()
    monkeypatch.setattr(game_cloud, "urllib_send", lambda m, u, h, d, timeout=120: drive(m, u, h, d))
    monkeypatch.setattr(onedrive.OneDrive, "_access", lambda self: "t")
    monkeypatch.setattr(onedrive.OneDrive, "can_write", property(lambda self: True))
    roms = tmp_path / "gba"
    roms.mkdir()
    (roms / "Pokemon - Esmeralda (USA).gba").write_bytes(b"e" * 30)
    cfg = parse_config({"server": {"token": "secreto"}, "esde": {"enabled": False}, "detect": {"enabled": False},
                        "steam": {"path": str(tmp_path / "nada")},
                        "emulators": [{"id": "gba", "name": "Game Boy Advance", "executable": "mgba",
                                       "args": ["-f", "{rom}"], "rom_dirs": [str(roms)], "extensions": ["gba"]}]})
    library = Catalog(cfg, FakeLauncher())  # pyright: ignore[reportArgumentType]
    library.refresh()
    monkeypatch.setattr(companion.alexa_setup, "tailscale_url", lambda: "https://legion.ts.net")
    main = create_app(cfg, library)
    local = TestClient(main, base_url="http://127.0.0.1:8710", client=("127.0.0.1", 1))
    public = TestClient(create_public_app(cfg, main), base_url="https://legion.ts.net", client=("127.0.0.1", 2))
    with local:
        got = main.state.devices.pair(main.state.devices.code(), "iPhone", "iphone")
        key = {"Authorization": f"Bearer {got['key']}"}
        emerald = public.get("/api/companion/games", headers=key).json()["games"][0]
        assert "cloud" not in emerald
        assert public.post("/api/companion/games/carry", json={"id": emerald["id"], "carry": True}).status_code == 401
        assert public.post("/api/companion/games/carry", json={"id": emerald["id"], "carry": True}, headers=key).json()["carry"]
        cloud = game_cloud.for_catalog(tmp_path, library)
        cloud.worker and cloud.worker.join(5)
        assert public.get("/api/companion/games", headers=key).json()["games"][0]["cloud"]["state"] == "listo"
        listing = public.get(f"/api/companion/games/files?id={emerald['id']}", headers=key).json()
        assert listing["cloud"] is True and listing["files"][0]["onedrive"]
        path = listing["files"][0]["path"]
        url = public.get(f"/api/companion/games/cloud-url?id={emerald['id']}&path={path}", headers=key).json()["url"]
        assert url.startswith("https://download.fake/")
        assert public.get(f"/api/companion/games/cloud-url?id={emerald['id']}&path=otro.gba", headers=key).status_code == 404
        # La TV: «Juegos en tu iPhone» dice cómo va la nube y deja apagar la revisión semanal.
        tv = local.get("/api/phone-games", headers={"Authorization": "Bearer secreto"}).json()
        assert tv["games"][0]["cloud"]["state"] == "listo" and tv["cloud"]["weekly"] is True
        tv = local.post("/api/phone-games/weekly", json={"on": False}, headers={"Authorization": "Bearer secreto"}).json()
        assert tv["cloud"]["weekly"] is False


def test_the_write_permission_is_asked_and_remembered(tmp_path, monkeypatch):
    from orbital.library import onedrive

    class Creds(dict):
        def set(self, key, value):
            self[key] = value

    creds = Creds({onedrive.CLIENT_KEY: "app"})
    client = onedrive.OneDrive(creds)
    sent: list[dict] = []

    def fake(url, *, method="GET", form=None, **_kw):
        sent.append(form or {})
        if url.endswith("/devicecode"):
            return 200, {"device_code": "d", "user_code": "U", "interval": 1, "expires_in": 60}
        return 200, {"access_token": "a", "refresh_token": "r", "expires_in": 3600}

    monkeypatch.setattr(onedrive, "http_json", fake)
    code = client.device_code(write=True)
    assert "Files.ReadWrite.AppFolder" in sent[0]["scope"] and "Files.ReadWrite " not in sent[0]["scope"] + " "
    assert client.poll_device(code) == "linked" and client.can_write
    client.unlink()
    assert not client.can_write


def test_unchecking_and_checking_again_mid_upload_does_not_leave_it_ready_and_empty(tmp_path, small):
    """Revisión de la fase 8: quitarlo y volverlo a marcar a media subida no lo deja «listo» sin nada en la nube."""
    drive = FakeDrive()
    game = xbox360(tmp_path)
    cloud = make(tmp_path, [game], drive)
    cloud.start = lambda: None  # type: ignore[method-assign]
    cloud.carry(game, True)
    calls = {"n": 0}
    real = drive.__call__

    def flip(method, url, headers, data):
        calls["n"] += 1
        if calls["n"] == 2:  # a media subida: lo quitas y lo vuelves a marcar
            cloud.carry(game, False)
            cloud.carry(game, True)
        return real(method, url, headers, data)

    cloud.send = flip
    cloud.step()
    assert cloud.status(game.id)["state"] != "listo" or cloud.items_of(game.id, cloud.state["games"][game.id]["version"])
    cloud.send = drive
    cloud.step()
    status = cloud.status(game.id)
    version = cloud.state["games"][game.id]["version"]
    assert status["state"] == "listo" and len(cloud.items_of(game.id, version)) == 3, "se sube completo otra vez"


def test_a_file_onedrive_refuses_marks_that_game_and_the_others_go_on(tmp_path, small):
    drive = FakeDrive()
    bad, good = xbox360(tmp_path), gba(tmp_path)
    real = drive.__call__

    def refuse(method, url, headers, data):
        if "Data0000" in url:
            return 400, {}, json.dumps({"error": {"code": "invalidRequest"}}).encode()
        return real(method, url, headers, data)

    events: list = []
    cloud = make(tmp_path, [bad, good], drive, events)
    cloud.send = refuse
    cloud.step()
    assert cloud.status(bad.id)["state"] == "problema"
    assert cloud.status(good.id)["state"] == "listo", "un archivo rechazado no detiene a los demás juegos"
    assert events == [] or all(e["type"] != "game-cloud-problem" for e in events)


def test_the_worker_survives_an_unexpected_error(tmp_path, monkeypatch):
    cloud = make(tmp_path, [], FakeDrive())
    monkeypatch.setattr(game_cloud, "RETRY_WAIT", 0.01)
    seen = {"n": 0}

    def boom():
        seen["n"] += 1
        if seen["n"] == 1:
            raise RuntimeError("algo raro")
        cloud.state["all"] = False
        return None

    cloud.step = boom  # type: ignore[method-assign]
    cloud.run()
    assert seen["n"] == 2, "tras el error vuelve a intentar"


def test_retrying_a_game_with_a_problem_shows_it_back_in_line(tmp_path):
    """«Reintentar» se ve: el problema de ese juego se olvida y vuelve a «en cola» (antes seguía diciendo «problema»)."""
    game = gba(tmp_path)
    cloud = make(tmp_path, [game], FakeDrive())
    cloud.start = lambda: None  # sin el hilo: solo lo que contesta al tocar
    cloud.carry(game, True)
    cloud.state["games"][game.id]["problem"] = "ilegible"
    assert cloud.status(game.id)["state"] == "problema"
    assert cloud.carry(game, True)["state"] == "en cola"


def test_a_game_with_too_many_files_says_so_instead_of_staying_out(tmp_path, monkeypatch, small):
    """Un límite nunca recorta en silencio: con más de MAX_FILES archivos, el juego entra a OneDrive con su problema
    («Tiene demasiados archivos para subirlo») en vez de quedarse fuera sin que el iPhone lo sepa."""
    from tests.test_phone_game_packs import folder_game

    drive = FakeDrive()
    game = folder_game(tmp_path, count=5)
    monkeypatch.setattr(phone_games, "MAX_FILES", 2)
    cloud = make(tmp_path, [game], drive)
    cloud.step()
    assert game.id in cloud.state["carry"]
    assert cloud.state["games"][game.id]["state"] == "problema"
    assert cloud.state["games"][game.id]["problem"] == "demasiados"
    assert drive.uploaded == 0


def test_connecting_onedrive_with_permission_starts_uploading_without_restarting(tmp_path, small, monkeypatch):
    """1 dic 2026: la nube compartida se creó sin permiso (sin hilo); al conectar con escritura nada subía hasta reiniciar."""
    drive = FakeDrive()
    monkeypatch.setattr(game_cloud, "_shared", {})
    def without_permission(path: Path) -> game_cloud.GameCloud:
        made = make(tmp_path, [gba(tmp_path)], drive)
        made.client.can_write = False  # pyright: ignore[reportAttributeAccessIssue]
        return made
    cloud = game_cloud.shared(tmp_path, without_permission)
    started: list[str] = []
    monkeypatch.setattr(cloud, "start", lambda: started.append("start"))
    game_cloud.wake_shared()
    assert started == [], "sin permiso no hay nada que despertar"
    cloud.client.can_write = True  # pyright: ignore[reportAttributeAccessIssue]
    game_cloud.wake_shared()
    assert started == ["start"]

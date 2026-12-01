"""Regla «Un límite nunca recorta en silencio» (docs/sistema-de-diseno.md): cuando Orbital deja de leer algo porque llegó a
su tope, lo dice (en la tele o en el registro) y dice cuál; nunca se ve como si eso fuera todo."""

from __future__ import annotations

import logging
import re
from pathlib import Path

import pytest
from test_onedrive import FakeCinemeta, FakeClient, State

from orbital import library_watch, onedrive_library, phone_games
from orbital.library import onedrive

ROOT = Path(__file__).resolve().parents[1]

# Cada tope de «cuántos» en la TV y cómo se dice al llegar a él. Uno nuevo entra aquí con su prueba.
KNOWN = {
    "orbital/phone_games.py": "TooManyFiles: la TV dice «Demasiados archivos» y el iPhone «Tiene demasiados archivos»",
    "orbital/library_watch.py": "aviso en el registro, una vez por carpeta",
    "orbital/library/onedrive.py": "OneDriveLibrary.notice: «Solo leí los primeros 5 000 videos…» en Cuentas › OneDrive",
}


def test_every_count_limit_is_known_and_said():
    found = {p.relative_to(ROOT).as_posix() for p in (ROOT / "orbital").rglob("*.py")
             if re.search(r"^MAX_FILES\s*=", p.read_text(encoding="utf-8"), re.MULTILINE)}
    assert found == set(KNOWN), "un tope de archivos nuevo dice qué pasa al llegar a él (y entra a KNOWN con su prueba)"


def test_a_game_with_too_many_files_says_so_instead_of_going_half(tmp_path, monkeypatch):
    monkeypatch.setattr(phone_games, "MAX_FILES", 2)
    for n in range(4):
        (tmp_path / f"{n}.bin").write_bytes(b"x")
    with pytest.raises(phone_games.TooManyFiles, match="más de 2 archivos"):
        phone_games._walk(tmp_path, "")


def test_the_watcher_says_which_folder_it_stopped_watching(tmp_path, monkeypatch, caplog):
    monkeypatch.setattr(library_watch, "MAX_FILES", 3)
    monkeypatch.setattr(library_watch, "_CUT_SAID", set())
    for n in range(6):
        (tmp_path / f"{n}.iso").write_bytes(b"x")
    with caplog.at_level(logging.WARNING, logger="orbital.library_watch"):
        library_watch.folder_signature([(tmp_path, True)])
        library_watch.folder_signature([(tmp_path, True)])
    said = [r.getMessage() for r in caplog.records if str(tmp_path) in r.getMessage()]
    assert len(said) == 1 and "más de 3 archivos" in said[0], "se dice una vez, con la carpeta"


def test_a_onedrive_folder_over_the_limit_says_only_the_first_were_read(tmp_path, monkeypatch):
    class Cut(FakeClient):
        cut: str | None = None

        def videos(self, folder):
            found = super().videos(folder)
            self.cut = folder if len(found) >= onedrive.MAX_FILES else None
            return found
    client = Cut()
    client.can_write = False
    lib = onedrive_library.OneDriveLibrary(client, FakeCinemeta(), State(), tmp_path / "od.json")
    lib.state.data["onedrive_folder"] = "Películas"
    lib.scan()
    assert lib.status()["notice"] is None, "bajo el tope, nada que decir"
    monkeypatch.setattr(onedrive, "MAX_FILES", 3)
    lib.scan()
    assert lib.status()["notice"] == "Solo leí los primeros 3 videos de «Películas»"
    again = onedrive_library.OneDriveLibrary(client, FakeCinemeta(), State(), tmp_path / "od.json")
    assert again.status()["notice"] == lib.status()["notice"], "tras reiniciar la TV se sigue diciendo"
    assert "status.notice" in (ROOT / "orbital/web/js/core/menus-settings.js").read_text(encoding="utf-8"), "la tele lo muestra"


def test_a_huge_subfolder_is_said_even_with_few_videos(monkeypatch):
    """El tope cuenta todo lo de una carpeta (fotos, subcarpetas): una subcarpeta enorme se corta aunque haya pocos videos."""
    monkeypatch.setattr(onedrive, "MAX_FILES", 4)
    client = onedrive.OneDrive({})
    pages = {"Fotos": [[{"name": f"{n}.jpg", "file": {"mimeType": "x"}} for n in range(3)]] * 3}

    def get(url):
        folder = "Fotos" if "Fotos" in url else ""
        if not folder:
            return {"value": [{"name": "Fotos", "folder": {"childCount": 9}}, {"name": "Dune (2021).mkv", "id": "D", "file": {"mimeType": "x"}}]}
        page = int(url.rsplit("page=", 1)[1]) if "page=" in url else 0
        return {"value": pages["Fotos"][page], **({"@odata.nextLink": f"/Fotos?page={page + 1}"} if page < 2 else {})}
    monkeypatch.setattr(client, "_get", get)
    found = client.videos("")
    assert len(found) == 1 and client.cut == "Fotos"
    assert onedrive_library.cut_notice(client.cut, len(found)) == "«Fotos» tiene más de 4 archivos: solo leí los primeros"
    client.cut = None
    assert onedrive_library.cut_notice(client.cut, 1) is None

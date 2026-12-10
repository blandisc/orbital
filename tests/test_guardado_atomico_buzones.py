"""Los buzones de avisos del iPhone y la lista de juegos congelados se guardan de un jalón: un corte a la mitad (disco
lleno, apagón) deja el archivo anterior entero, no uno a medias que se lee como «sin buzón» o deja un juego trabado."""

from __future__ import annotations

import json
from pathlib import Path

import pytest

from orbital import game_alerts, island_push, shell

TOKEN_A = "ab" * 32
TOKEN_B = "cd" * 32




@pytest.mark.parametrize("hacer", [
    lambda folder: game_alerts.GameAlerts(folder, send=lambda *a: (None, b"")),
    lambda folder: island_push.IslandPush(folder, lambda: None, send=lambda *a: (None, b"")),
])
def test_buzon_sobrevive_un_corte(tmp_path, monkeypatch, hacer):
    buzon = hacer(tmp_path)
    monkeypatch.setattr(buzon, "start", lambda: None, raising=False)
    buzon.register(TOKEN_A, "es", False)
    write_text = Path.write_text
    monkeypatch.setattr(Path, "write_text", lambda self, data, *a, **k: (
        open(self, "w").write(data[: len(data) // 2]), (_ for _ in ()).throw(OSError("apagón"))))
    try:
        buzon.register(TOKEN_B, "es", False)
    except OSError:
        pass
    monkeypatch.setattr(Path, "write_text", write_text)
    assert buzon.registration() is not None, "el buzón quedó a medias"


def test_pausa_se_guarda_de_un_jalon(tmp_path, monkeypatch):
    archivo = tmp_path / "pausa.json"
    archivo.write_text(json.dumps([111]), encoding="utf-8")
    consola = shell.ConsoleShell.__new__(shell.ConsoleShell)
    consola.pause_file = archivo
    consola.paused = {111, 222}
    monkeypatch.setattr(Path, "write_text", lambda self, data, *a, **k: (
        open(self, "w").write(data[: len(data) // 2]), (_ for _ in ()).throw(OSError("apagón"))))
    consola._save_paused()
    assert json.loads(archivo.read_text(encoding="utf-8")) == [111, 222]

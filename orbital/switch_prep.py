"""La lista de juegos de Switch que la Mac prepara como su propia app de iPhone (NS-1; IN-A · LL-A · MC-A, 2 dic 2026).

El iPhone pide «Preparar» un juego; la TV lo anota aquí. La Mac (emparejada solo para esto, `devices.MAC_PATHS`) lee la
lista, baja el juego de la TV, lo convierte con nxnative, lo instala por wifi y va diciendo cómo va. El iPhone lee la misma
lista para enseñar «Preparando en la Mac», «Instalando» o lo que falló. Vive en un JSON junto a config.yaml; la TV no
convierte nada (solo una Mac arma apps de iPhone). Plan: docs/producto/emulacion-iphone/switch-preparado/plan.md.
"""

from __future__ import annotations

import json
import os
import re
import threading
import time
from pathlib import Path

FILE = "preparar-switch.json"
# Lo que la Mac puede decir, en orden. «lista» y «error» son finales: pedir otra vez vuelve a «pedido».
STATES = ("pedido", "bajando", "convirtiendo", "compilando", "instalando", "lista", "error")
FINAL = ("lista", "error")


def app_id(title: str, phone: str | None) -> str:
    """El id de la app de un juego: el del iPhone si es conocido (lm3, mk8); si no, su nombre en minúsculas y guiones."""
    if phone:
        return phone
    import unicodedata

    plain = unicodedata.normalize("NFKD", title).encode("ascii", "ignore").decode().lower()
    plain = re.sub(r"\([^)]*\)|\[[^]]*\]", " ", plain)  # sin región ni versión: «(USA)», «[v0]»
    slug = re.sub(r"[^a-z0-9]+", "-", plain).strip("-")[:30].strip("-")
    return slug or "juego"


class Queue:
    def __init__(self, folder: Path) -> None:
        self.path = folder / FILE
        self.lock = threading.Lock()

    def _read(self) -> dict[str, dict]:
        try:
            data = json.loads(self.path.read_text(encoding="utf-8"))
        except (OSError, ValueError):
            return {}
        return data if isinstance(data, dict) else {}

    def _write(self, data: dict[str, dict]) -> None:
        tmp = self.path.with_suffix(".tmp")
        tmp.write_text(json.dumps(data, ensure_ascii=False, indent=1), encoding="utf-8")
        os.replace(tmp, self.path)  # nunca a medias

    def all(self) -> list[dict]:
        with self.lock:
            return sorted(self._read().values(), key=lambda e: e.get("asked", 0))

    def ask(self, game_id: str, title: str, phone: str | None, app: str | None = None,
            partida: str | None = None) -> dict:
        """Pedir otra vez un juego que está en camino no lo reinicia; uno terminado o fallido vuelve a empezar. `app`: el id
        de su app en el iPhone (`mx.iracheta.orbital.<app>`); `partida`: su lugar de partida en la TV. La Mac los necesita
        para armarla y su llave no abre la lista de juegos (MC-A)."""
        with self.lock:
            data = self._read()
            entry = data.get(game_id)
            if entry is None or entry.get("state") in FINAL:
                entry = data[game_id] = {"id": game_id, "title": title, "phone": phone, "app": app or app_id(title, phone),
                                         "partida": partida, "state": "pedido",
                                         "progress": None, "detail": None, "asked": time.time(), "changed": time.time()}
                self._write(data)
            return entry

    def report(self, game_id: str, state: str, progress: float | None = None, detail: str | None = None) -> dict | None:
        if state not in STATES:
            raise ValueError(state)
        with self.lock:
            data = self._read()
            entry = data.get(game_id)
            if entry is None:
                return None
            entry.update(state=state, changed=time.time(),
                         progress=None if progress is None else max(0.0, min(1.0, float(progress))),
                         detail=(detail or None) and str(detail)[:200])
            self._write(data)
            return entry

    def forget(self, game_id: str) -> bool:
        with self.lock:
            data = self._read()
            if data.pop(game_id, None) is None:
                return False
            self._write(data)
            return True

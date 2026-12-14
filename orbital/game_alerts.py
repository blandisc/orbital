"""NT-A (Fernando, 3 dic 2026): la TV le avisa al iPhone cuando un juego de Switch que tu Mac preparaba ya está en él (o no
se pudo), aunque Orbital esté cerrada y el iPhone bloqueado.

Usa lo de la isla «Viendo en la TV» (`island_push`): la misma llave de Apple en la carpeta de config.yaml y el mismo envío
a Apple, sin servidores de fuera. El iPhone le da a la TV su buzón de avisos (`POST /api/companion/alerts`) cuando le diste
permiso de notificaciones. Uno por juego (apns-collapse-id = el juego): solo «listo» o «no se pudo», nunca los pasos.
Sin llave o sin buzón no pasa nada: el aviso sale al abrir Orbital (AV-A).
"""

from __future__ import annotations

import json
import logging
import threading
from collections.abc import Callable
from pathlib import Path

from . import island_push
from .atomic import atomic_write

log = logging.getLogger(__name__)

TOPIC = "mx.iracheta.orbital"  # el bundle de la app: avisos normales (no la isla)
FILE = "avisos-iphone.json"
TEXTS = {  # como el aviso del iPhone de un juego que terminó de bajar (GameReady): «<juego> ya está en tu iPhone»
    "es": {"lista": ("{title} ya está en tu iPhone", "Toca para jugar, sin la TV."),
           "error": ("No se pudo preparar {title}", "{detail}"),
           "no-convertible": ("{title} no se puede convertir", "{detail}")},
    "en": {"lista": ("{title} is on your iPhone", "Tap to play, no TV needed."),
           "error": ("Couldn't prepare {title}", "{detail}"),
           "no-convertible": ("{title} can't be converted", "{detail}")},
}


class GameAlerts:
    def __init__(self, folder: Path, send: Callable[[str, str, dict[str, str], bytes], tuple[int | None, bytes]] =
                 island_push.http2_post) -> None:
        self.file = folder / FILE
        # La llave y la firma, las de la isla (misma carpeta, mismo equipo de Apple).
        self.keys = island_push.IslandPush(folder, lambda: None, send=send)
        self.send = send
        self._lock = threading.Lock()

    def register(self, token: str, language: str, sandbox: bool) -> None:
        if not token or len(token) > 400 or any(c not in "0123456789abcdef" for c in token):
            raise ValueError("Buzón inválido")
        with self._lock:
            atomic_write(self.file, json.dumps({"token": token, "language": language[:12] or "es", "sandbox": bool(sandbox)}))

    def registration(self) -> dict | None:
        try:
            data = json.loads(self.file.read_text("utf-8"))
        except (OSError, ValueError):
            return None
        return data if isinstance(data, dict) and data.get("token") else None

    def ready(self) -> bool:
        return self.keys.key() is not None

    def body(self, entry: dict, language: str) -> dict:
        texts = TEXTS.get(language[:2], TEXTS["es"])[entry["state"]]
        detail = entry.get("detail") or ("No se pudo terminar en tu Mac" if language[:2] != "en" else "Your Mac couldn't finish it")
        title = entry.get("title") or ""
        return {"aps": {"alert": {"title": texts[0].format(title=title), "body": texts[1].format(title=title, detail=detail)},
                        "sound": "default", "thread-id": "juegos"},
                "game": entry["id"]}

    def game_finished(self, entry: dict) -> bool:
        """Avisa un juego que quedó («lista»), falló («error») o no se puede convertir. True si Apple lo aceptó."""
        if entry.get("state") not in ("lista", "error", "no-convertible"):
            return False
        reg, key = self.registration(), self.keys.key()
        if reg is None or key is None:
            return False
        headers = {"authorization": f"bearer {self.keys._token(*key)}", "apns-topic": TOPIC, "apns-push-type": "alert",
                   "apns-priority": "10", "apns-collapse-id": str(entry["id"])[:64], "content-type": "application/json"}
        try:
            status, reply = self.send(island_push.HOSTS[bool(reg.get("sandbox"))], f"/3/device/{reg['token']}", headers,
                                      json.dumps(self.body(entry, reg.get("language") or "es"), separators=(",", ":")).encode())
        except OSError as error:
            log.info("Aviso de juego sin mandar: %s", error)
            return False
        if status != 200:
            log.info("Apple no aceptó el aviso de juego (%s): %s", status, reply[:200])
            if status == 410 or b"BadDeviceToken" in reply:  # el iPhone ya no tiene ese buzón: hasta que dé otro
                self.file.unlink(missing_ok=True)
            elif status == 403:
                self.keys._jwt = None
            return False
        return True

    def game_finished_later(self, entry: dict) -> None:
        """Sin hacer esperar a la Mac: el aviso va en su propio hilo."""
        threading.Thread(target=self.game_finished, args=(dict(entry),), name="game-alert", daemon=True).start()

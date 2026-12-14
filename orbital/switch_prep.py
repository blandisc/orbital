"""La lista de juegos de Switch que la Mac prepara como su propia app de iPhone (NS-1; IN-A · LL-A · MC-A, 2 dic 2026).

El iPhone pide «Bajar al iPhone» un juego (y desde el 14 dic 2026 también la TV, en Opciones del juego y en Ajustes ›
Juegos en tu iPhone); la TV lo anota aquí. La Mac (emparejada solo para esto, `devices.MAC_PATHS`) lee la
lista, baja el juego de la TV, lo convierte con nxnative, lo instala por wifi y va diciendo cómo va. El iPhone lee la misma
lista para enseñar «Preparando en la Mac», «Instalando» o lo que falló. Vive en un JSON junto a config.yaml; la TV no
convierte nada (solo una Mac arma apps de iPhone). Plan: docs/producto/emulacion-iphone/switch-preparado/plan.md.
"""

from __future__ import annotations

import json
import logging
import re
import threading
import time
from pathlib import Path

from .atomic import atomic_write_text

log = logging.getLogger(__name__)

FILE = "preparar-switch.json"
# Lo que la Mac puede decir, en orden. «lista», «error» y «no-convertible» son finales: pedir otra vez vuelve a «pedido».
# «no-convertible» (14 dic 2026, propuesto por la TV; debe coincidir con el iPhone): la Mac sabe que ese juego no se puede
# convertir en app (no un fallo de esta vez); `detail` dice por qué. Las palabras: «No se puede convertir».
STATES = ("pedido", "bajando", "convirtiendo", "compilando", "instalando", "lista", "error", "no-convertible")
FINAL = ("lista", "error", "no-convertible")
# Quién lo pidió: el iPhone (desde Juegos) o la TV (Opciones del juego o Ajustes › Juegos en tu iPhone).
ASKED_BY = ("iphone", "tv")
# Un pedido que nadie toca no se queda para siempre (12b, 14 dic 2026). La Mac da un latido cada 30 s mientras baja,
# convierte, compila o espera turno, y lo más largo que espera callada es la instalación (15 min): 2 h sin aviso en un
# pedido en camino es que se apagó o se murió a la mitad. Un «pedido» que la Mac nunca tomó espera más (está apagada o
# de viaje y sigue sola al volver): 7 días. Al vencer pasa a «error» con `motivo` «sin-respuesta»; si la Mac vuelve y
# avisa de ese mismo pedido (mismo `asked`), sigue como si nada.
STALE_WORKING = 2 * 3600
STALE_ASKED = 7 * 24 * 3600
SILENT = "sin-respuesta"
SILENT_DETAIL = "Tu Mac no contestó"


class Stale(Exception):
    """El aviso es de un pedido que ya no es el de ahora (lo cancelaron y lo volvieron a pedir): la ruta contesta 409."""

def app_id(title: str, phone: str | None) -> str:
    """El id de la app de un juego: el del iPhone si es conocido (lm3, mk8); si no, su nombre en minúsculas y guiones."""
    if phone:
        return phone
    import unicodedata

    plain = unicodedata.normalize("NFKD", title).encode("ascii", "ignore").decode().lower()
    plain = re.sub(r"\([^)]*\)|\[[^]]*\]", " ", plain)  # sin región ni versión: «(USA)», «[v0]»
    slug = re.sub(r"[^a-z0-9]+", "-", plain).strip("-")[:30].strip("-")
    return slug or "juego"


def same_asked(have: object, said: object) -> bool:
    """¿Es el mismo pedido? `asked` es la hora en que se pidió (segundos con decimales); viaja por JSON a la Mac y de
    regreso, así que se compara con un milisegundo de holgura."""
    try:
        return abs(float(have) - float(said)) < 1e-3  # type: ignore[arg-type]
    except (TypeError, ValueError):
        return False


_unchecked: set[str] = set()  # los pedidos de los que una Mac de antes ya avisó sin `asked` (se anota una vez)
_queues: dict[Path, Queue] = {}
_queues_lock = threading.Lock()


def queue_for(folder: Path) -> Queue:
    """Una sola lista por carpeta: el puerto de la TV y el del iPhone comparten el candado (los dos la escriben)."""
    key = Path(folder).resolve()
    with _queues_lock:
        if key not in _queues:
            _queues[key] = Queue(key)
        return _queues[key]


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
        # Escritura atómica de Orbital (temporal único, reemplazo con reintentos y flush a disco): un `.tmp` fijo con
        # os.replace fallaba en Windows si otro proceso tenía el archivo abierto y podía quedar vacío tras un apagón.
        atomic_write_text(self.path, json.dumps(data, ensure_ascii=False, indent=1))

    def all(self) -> list[dict]:
        with self.lock:
            data = self._read()
            if self._expire(data, time.time()):
                self._write(data)
            for entry in data.values():
                entry.setdefault("motivo", None)  # una lista de antes del 14 dic 2026 no lo traía
            return sorted(data.values(), key=lambda e: e.get("asked", 0))

    def ask(self, game_id: str, title: str, phone: str | None, app: str | None = None,
            partida: str | None = None, by: str = "iphone") -> dict:
        """Pedir otra vez un juego que está en camino no lo reinicia; uno terminado o fallido vuelve a empezar. `app`: el id
        de su app en el iPhone (`mx.iracheta.orbital.<app>`); `partida`: su lugar de partida en la TV. La Mac los necesita
        para armarla y su llave no abre la lista de juegos (MC-A). `by`: quién lo pidió («iphone» o «tv»)."""
        with self.lock:
            data = self._read()
            expired = self._expire(data, time.time())
            entry = data.get(game_id)
            if entry is None or entry.get("state") in FINAL:
                entry = data[game_id] = {"id": game_id, "title": title, "phone": phone, "app": app or app_id(title, phone),
                                         "partida": partida, "state": "pedido", "asked_by": by if by in ASKED_BY else "iphone",
                                         "progress": None, "detail": None, "motivo": None, "asked": time.time(),
                                         "changed": time.time()}
            elif not expired:
                return entry
            self._write(data)
            return entry

    def report(self, game_id: str, state: str, progress: float | None = None, detail: str | None = None,
               motivo: str | None = None, asked: float | None = None) -> dict | None:
        """Lo que dice la Mac. `asked` es el del pedido que está armando: si no es el de ahora, `Stale` (un trabajo viejo no
        pisa el pedido nuevo). Sin `asked` (una Mac de antes) se acepta y queda en la bitácora. Un aviso que no es final no
        toca un pedido ya terminado (salvo uno que venció por silencio: la Mac volvió). `motivo`: qué tipo de falla."""
        if state not in STATES:
            raise ValueError(state)
        with self.lock:
            data = self._read()
            entry = data.get(game_id)
            if entry is None:
                return None
            if asked is None:
                if game_id not in _unchecked:
                    _unchecked.add(game_id)
                    log.info("La Mac avisa de %s sin `asked` (una versión de antes): se acepta sin revisar", game_id)
            elif not same_asked(entry.get("asked"), asked):
                raise Stale(game_id)
            expired = self._expire(data, time.time())
            if (entry.get("state") in FINAL and state not in FINAL
                    and not (entry.get("motivo") == SILENT and asked is not None)):
                if expired:
                    self._write(data)
                return entry
            entry.update(state=state, changed=time.time(),
                         progress=None if progress is None else max(0.0, min(1.0, float(progress))),
                         detail=(detail or None) and str(detail)[:200],
                         motivo=(motivo or None) and str(motivo)[:40])
            self._write(data)
            return entry

    @staticmethod
    def _expire(data: dict[str, dict], now: float) -> bool:
        """12b: lo que lleva demasiado sin aviso pasa a «error» («Tu Mac no contestó»). True si cambió algo."""
        changed = False
        for entry in data.values():
            state = entry.get("state")
            if state in FINAL or state not in STATES:
                continue
            quiet = now - float(entry.get("changed") or entry.get("asked") or now)
            if quiet > (STALE_ASKED if state == "pedido" else STALE_WORKING):
                entry.update(state="error", progress=None, detail=SILENT_DETAIL, motivo=SILENT, changed=now)
                changed = True
        return changed

    def forget(self, game_id: str) -> bool:
        with self.lock:
            data = self._read()
            if data.pop(game_id, None) is None:
                return False
            self._write(data)
            return True

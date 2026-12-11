"""Las impresiones (F0 del motor fresco, Fernando, 6 dic 2026; FR-1 B: la memoria la lleva la TV): qué se te mostró de verdad
en cada entrada (el mosaico de Para ti, la banda «Para esta noche», la saga, el momento, «Porque viste» y la puerta de
«Decide por mí»), para que el motor no repita de más y para medirlo.

Un archivo propio en la carpeta de la caché (`impresiones.json`), nunca dentro de state.json:

    {"v": 1,
     "ids":   {imdb: [primera, última, veces, abierto, previa]},   # segundos; `previa`: la última antes de este turno
     "opens": {entrada: {día: [imdb, …]}},                          # lo que abrió cada entrada cada día (Jaccard)
     "seeds": {imdb: día},                                          # «Porque viste»: qué semilla se usó qué día
     "lots":  {id: segundos}}                                       # lotes ya mezclados (el iPhone sin conexión)

La llave de cada título es `motor.title_id`: su IMDb («tt…»; también llega como «video:tt…»). Respaldo, sin IMDb: la clave
tal cual («game:12»), la misma en el mosaico, la banda, lo visto y lo descartado.

El iPhone sin conexión junta lo que mostró y lo manda después en lote (`merge`): cada lote con su id y su momento; uno que ya
llegó no cuenta dos veces (idempotente) y uno viejo no reacomoda lo de este turno.

Con tope (`MAX_IDS` títulos, `MAX_AGE` días) y escrito agrupado: un cambio programa una sola escritura a los `SAVE_DELAY` s
(como Cache.SAVE_DELAY); en reposo no queda ningún hilo. La interfaz junta lo mostrado y lo manda de vez en cuando (no en
cada tecla).
"""

from __future__ import annotations

import json
import logging
import re
import threading
import time
from collections.abc import Callable, Iterable, Mapping
from pathlib import Path

from ..atomic import atomic_write
from . import motor

log = logging.getLogger("orbital.foryou")

ENTRIES = ("mosaic", "band", "saga", "moment", "because", "decide", "lists")
MAX_IDS = 2000
MAX_AGE = 30 * motor.DAY
OPEN_DAYS = 8  # lo que abrió cada entrada: los últimos 8 días (Jaccard de hoy contra ayer y la semana)
OPEN_MAX = 30  # títulos de una apertura
SEED_DAYS = 14
SAVE_DELAY = 5.0
MAX_LOTS = 500  # lotes recordados (idempotencia), a lo más 30 días
_IMDB = re.compile(r"tt[0-9]{1,12}")
_RAW_ID = re.compile(r"[a-z]{1,12}:[A-Za-z0-9_.:-]{1,80}")  # el respaldo sin IMDb: una clave («game:12»)


def _offset(t: float) -> float:
    from datetime import datetime

    delta = datetime.fromtimestamp(t).astimezone().utcoffset()
    return delta.total_seconds() if delta else 0.0


# Una ausencia así de larga empieza otra racha (`primera`): lo mismo que descansa una saga (`entries.SAGA_REST`).
STREAK_GAP = 7 * 86400


class Impressions:
    def __init__(self, path: Path | None = None, clock: Callable[[], float] = time.time,
                 utc_offset: Callable[[float], float] = _offset) -> None:
        self.path = path
        self.clock = clock
        self.utc_offset = utc_offset
        self._lock = threading.Lock()
        self._timer: threading.Timer | None = None
        self.ids: dict[str, list] = {}
        self.opens: dict[str, dict[str, list[str]]] = {}
        self.seeds: dict[str, int] = {}
        self.lots: dict[str, float] = {}
        if path is not None:
            self._load()

    # ------------------------------------------------------------ leer y guardar
    def _load(self) -> None:
        try:
            raw = json.loads(self.path.read_text(encoding="utf-8")) if self.path and self.path.exists() else {}
        except (OSError, ValueError) as exc:
            log.info("Impresiones: no pude leer %s: %s", self.path, exc)
            raw = {}
        if not isinstance(raw, dict):
            return
        self.ids = {k: v for k, v in (raw.get("ids") or {}).items()
                    if isinstance(v, list) and len(v) >= 4 and all(isinstance(x, (int, float)) for x in v)}
        self.opens = {e: {d: [str(i) for i in ids][:OPEN_MAX] for d, ids in (days or {}).items() if isinstance(ids, list)}
                      for e, days in (raw.get("opens") or {}).items() if e in ENTRIES and isinstance(days, dict)}
        self.seeds = {k: int(v) for k, v in (raw.get("seeds") or {}).items() if isinstance(v, (int, float))}
        self.lots = {str(k): float(v) for k, v in (raw.get("lots") or {}).items() if isinstance(v, (int, float))}
        self._trim(self.clock())

    def _trim(self, now: float) -> None:
        """Con self._lock (o al cargar): sin lo de hace más de 30 días y a lo más MAX_IDS (se olvidan los más viejos)."""
        self.ids = {k: v for k, v in self.ids.items() if now - v[1] <= MAX_AGE}
        if len(self.ids) > MAX_IDS:
            keep = sorted(self.ids.items(), key=lambda kv: kv[1][1])[-MAX_IDS:]
            self.ids = dict(keep)
        today = motor.day_number(now, self.utc_offset(now))
        for entry, days in self.opens.items():
            self.opens[entry] = {d: ids for d, ids in days.items() if d.lstrip("-").isdigit() and today - int(d) < OPEN_DAYS}
        self.seeds = {k: d for k, d in self.seeds.items() if today - d < SEED_DAYS}
        self.lots = dict(sorted(((k, at) for k, at in self.lots.items() if now - at <= MAX_AGE), key=lambda kv: kv[1])[-MAX_LOTS:])

    def _schedule(self) -> None:
        """Con self._lock: una sola escritura dentro de SAVE_DELAY s, junte lo que junte."""
        if self.path is None or self._timer is not None:
            return
        self._timer = threading.Timer(SAVE_DELAY, self.save)
        self._timer.daemon = True
        self._timer.name = "impresiones-guardar"
        self._timer.start()

    def save(self) -> None:
        with self._lock:
            self._timer = None
            if self.path is None:
                return
            data = json.dumps({"v": 1, "ids": self.ids, "opens": self.opens, "seeds": self.seeds, "lots": self.lots},
                              separators=(",", ":"))
        try:
            self.path.parent.mkdir(parents=True, exist_ok=True)
            atomic_write(self.path, data, durable=False)  # se rehace sola: sin fsync
        except OSError as exc:
            log.warning("Impresiones: no pude guardar: %s", exc)

    # ------------------------------------------------------------ anotar
    def note(self, shown: Mapping[str, Iterable[str]] | None = None, opens: Mapping[str, Iterable[str]] | None = None,
             opened: Iterable[str] = (), at: float | None = None) -> int:
        """Lo que la interfaz juntó: `shown` {entrada: [imdb]} (lo que estuvo en pantalla), `opens` {entrada: [imdb]} (con lo
        que abrió; solo cuenta la primera del día) y `opened` (lo que abriste). `at`: cuándo pasó (un lote que llega tarde;
        sin él, ahora). Devuelve cuántos títulos se anotaron."""
        now = self.clock()
        at = now if at is None else min(max(float(at), now - MAX_AGE), now)
        turn_start = motor.turn_of(now, self.utc_offset)["start"]  # el cansancio se mide contra el turno de ahora
        day = str(motor.day_number(at, self.utc_offset))
        count = 0
        with self._lock:
            for entry, ids in (shown or {}).items():
                if entry not in ENTRIES:
                    continue
                for imdb in _clean(ids):
                    self._show(imdb, at, turn_start)
                    count += 1
            for entry, ids in (opens or {}).items():
                found = _clean(ids)[:OPEN_MAX]
                if entry in ENTRIES and found:
                    self.opens.setdefault(entry, {}).setdefault(day, found)
            for imdb in _clean(opened):
                record = self.ids.get(imdb) or self._show(imdb, at, turn_start)
                record[3] += 1
            if count or opens or opened:
                self._trim(now)
                self._schedule()
        return count

    def merge(self, lot: str, at: float, shown: Mapping[str, Iterable[str]] | None = None,
              opens: Mapping[str, Iterable[str]] | None = None, opened: Iterable[str] = ()) -> bool:
        """Un lote que el iPhone juntó sin conexión (FR-1 B): `lot` es su id (el mismo si lo reintenta) y `at`, cuándo se
        mostró. Idempotente: un lote que ya llegó no se vuelve a contar. Devuelve si se mezcló (False: ya estaba)."""
        lot = str(lot)[:80]
        with self._lock:
            if not lot or lot in self.lots:
                return False
            self.lots[lot] = min(float(at), self.clock())
            self._schedule()
        self.note(shown, opens, opened, at=at)
        return True

    def _show(self, imdb: str, at: float, turn_start: float) -> list:
        """Anota una vez en pantalla en el momento `at` (`turn_start`: el principio del turno de ahora). `previa` es la
        última vez antes de este turno, así lo que se muestra dentro del turno no reacomoda nada; un lote viejo que llega
        tarde solo puede mover lo de antes del turno, nunca lo de este."""
        record = self.ids.get(imdb)
        if record is None:
            record = self.ids[imdb] = [at, at, 1, 0, 0]
            return record
        if len(record) < 5:
            record += [0] * (5 - len(record))
        # `primera` es el principio de la racha: si vuelve a salir tras `STREAK_GAP` sin salir, empieza otra (11 dic 2026:
        # la saga que regresaba tras descansar se cansaba en un turno porque contaba desde la primera vez del mes).
        record[0] = at if at - record[1] >= STREAK_GAP else min(record[0], at)
        if at >= turn_start:  # en este turno
            if record[1] < turn_start:  # la primera vez en este turno: la de antes queda como `previa`
                record[4] = record[1]
            record[1] = max(record[1], at)
        elif record[1] < turn_start:  # antes de este turno, y lo último también
            record[1] = max(record[1], at)
        else:  # antes de este turno, pero lo último ya es de este: solo puede mover `previa`
            record[4] = max(record[4], at)
        record[2] += 1
        return record

    def use_seed(self, imdb: str, day: int) -> None:
        with self._lock:
            if self.seeds.get(imdb) != day:
                self.seeds[imdb] = day
                self._schedule()

    # ------------------------------------------------------------ leer para el motor
    def seeds_used(self) -> dict[str, int]:
        with self._lock:
            return dict(self.seeds)

    def record(self, imdb: str) -> list | None:
        """El registro de un título ([primera, última, veces, abierto, previa]) o None si nunca salió."""
        with self._lock:
            found = self.ids.get(imdb)
            return list(found) if found else None

    def fatigue(self, turn_start: float) -> dict[str, int]:
        with self._lock:
            return motor.fatigue_map(self.ids, turn_start)

    def snapshot(self) -> dict:
        with self._lock:
            return {"ids": {k: list(v) for k, v in self.ids.items()}, "opens": {e: dict(d) for e, d in self.opens.items()},
                    "seeds": dict(self.seeds)}


def _clean(ids: Iterable[str]) -> list[str]:
    """Cada id con la llave del motor (`motor.title_id`: «video:tt1» → «tt1»; sin IMDb, una clave que parezca clave)."""
    out: list[str] = []
    for raw in ids or ():
        key = motor.title_id(str(raw))
        if (_IMDB.fullmatch(key) or _RAW_ID.fullmatch(key)) and key not in out:
            out.append(key)
    return out[:200]


def metrics(data: dict, now: float, utc_offset: float, *, pool: set[str], popular: set[str]) -> dict:
    """F0: lo que se mide del motor, de las impresiones. Por entrada, la repetición de hoy contra el día anterior que haya
    (Jaccard de lo que abrió); la cobertura a 7 días (de lo que el motor puede ofrecer, `pool`, cuánto se mostró) y qué parte
    de lo mostrado esos 7 días fue de lo popular (Tops y tendencias)."""
    today = motor.day_number(now, utc_offset)
    repeat: dict[str, float | None] = {}
    for entry in ENTRIES:
        days = data.get("opens", {}).get(entry) or {}
        known = sorted((int(d) for d in days), reverse=True)
        if len(known) >= 2 and known[0] == today:
            a, b = set(days[str(known[0])]), set(days[str(known[1])])
            repeat[entry] = round(len(a & b) / len(a | b), 3) if a | b else None
        else:
            repeat[entry] = None
    week = {k for k, v in data.get("ids", {}).items() if now - v[1] <= 7 * motor.DAY}
    return {"repeat": repeat, "coverage_7d": round(len(week & pool) / len(pool), 3) if pool else None,
            "popular_share_7d": round(len(week & popular) / len(week), 3) if week else None,
            "shown_7d": len(week), "pool": len(pool)}

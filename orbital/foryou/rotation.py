"""La rotación de Descubre y de los momentos del Inicio (LR-A y ME-A, Fernando, 7 dic 2026), con el motor compartido: la
misma cuenta en la TV (aquí), en el iPhone (`Motor+Rotation.swift` de OrbitalCore) y en la batería común
`tests/fixtures/motor/rotacion.json`.

* Descubre: de las listas que rotan (Sight & Sound, Las de los directores, …), `LISTS_PER_TURN` por turno (mañana 5–12, tarde
  12–19, noche 19–5; `motor.turn_of`). Sin memoria, una rueda: cada ronda un revuelto (`fnv_order(ronda, id)`) que se corta
  en tajadas de dos, y la primera tajada de una ronda nunca trae una de la última tajada de la anterior. Con memoria (los
  registros [primera, última, veces, abierto, previa] de cada lista), la que se mostró y no abriste se cansa y baja
  (`list_fatigue`), y nunca sale la misma del turno anterior.
* Momentos: entre los que tienen con qué armarse (`eligible_moments`), uno por turno, el mismo orden de rueda, sin repetir
  uno que salió en las últimas dos semanas (`MOMENT_REST`) mientras haya otro, y nunca el del turno anterior.

Todo orden desempata al último por el lugar original (Swift no garantiza un orden estable).
"""

from __future__ import annotations

from collections.abc import Iterable, Mapping, Sequence

from ..decide import fnv_order
from . import motor

LISTS_PER_TURN = 2
MOMENT_REST = 14 * motor.DAY  # «sin repetirse en 2 semanas»
DIRECTOR_MIN = 2  # «Más de <director>»: solo si viste al menos dos suyas
MOMENTS = ("disney-childhood", "director", "sight-sound", "decade", "cahiers-sunday")  # el orden de la tabla


# ---------------------------------------------------------------- la rueda (sin memoria)
def round_order(ids: Sequence[str], n: int) -> list[str]:
    return [i for _, _, i in sorted((fnv_order(n, i), k, i) for k, i in enumerate(ids))]


def turn_slice(ids: Sequence[str], turn: int, count: int) -> list[str]:
    """Las `count` del turno en la rueda. Cada ronda (`len // count` turnos) es un revuelto; su primera tajada cambia las que
    salieron en la última tajada de la ronda anterior por las primeras libres de la segunda (con tres tajadas o más, así la
    última tajada nunca cambia y la cuenta no depende de rondas de más atrás)."""
    ids = list(ids)
    if count <= 0:
        return []
    if len(ids) <= count:
        return ids
    k = len(ids) // count
    r, s = divmod(turn, k)
    order = round_order(ids, r)
    if k >= 3:
        before = set(round_order(ids, r - 1)[(k - 1) * count:k * count])
        for j in range(count):
            if order[j] in before:
                m = next(m for m in range(count, 2 * count) if order[m] not in before)
                order[j], order[m] = order[m], order[j]
    return order[s * count:(s + 1) * count]


def _rank(ids: Sequence[str], turn: int, count: int) -> dict[str, int]:
    """El lugar de cada una en la rueda desde este turno (las de este turno, luego las del siguiente…)."""
    out: dict[str, int] = {}
    k = max(1, len(ids) // max(1, count))
    for j in range(k + 1):
        for i in turn_slice(ids, turn + j, count):
            out.setdefault(i, len(out))
    for i in ids:
        out.setdefault(i, len(out))
    return out


# ---------------------------------------------------------------- la memoria
def shown_before(record: Sequence[float] | None, turn_start: float) -> float:
    """Cuándo se mostró por última vez antes de este turno (lo de este turno cuenta con su vez anterior, `previa`)."""
    if not record or len(record) < 2:
        return 0.0
    if record[1] < turn_start:
        return float(record[1])
    return float(record[4]) if len(record) > 4 else 0.0


def list_fatigue(records: Mapping[str, Sequence[float]], turn_start: float) -> dict[str, int]:
    """«La que no abres baja»: el cansancio del motor (`motor.fatigue_level`), salvo las que abriste (`abierto`, cuántas
    veces; el registro se olvida a los 30 días)."""
    out = {}
    for k, r in records.items():
        if len(r) > 3 and r[3] > 0:
            continue
        level = motor.fatigue_level(list(r), turn_start)
        if level:
            out[k] = level
    return out


def _previous(ids: Sequence[str], records: Mapping[str, Sequence[float]], turn_start: float, previous_start: float) -> set[str]:
    return {i for i in ids if previous_start <= shown_before(records.get(i), turn_start) < turn_start}


# ---------------------------------------------------------------- Descubre (LR-A)
def pick_lists(ids: Sequence[str], turn: int, turn_start: float, previous_start: float,
               records: Mapping[str, Sequence[float]] | None = None, count: int = LISTS_PER_TURN,
               filled: Iterable[str] | None = None) -> list[str]:
    """Las listas del turno: nunca una del turno anterior (la de la rueda y la que de verdad se mostró), lo menos cansado
    primero y luego el lugar en la rueda. Sin memoria, la tajada de la rueda tal cual. Con `filled` (las que sí traen algo
    sin ver), se recorre ese orden hasta juntar `count` que traigan algo: una que llegó vacía cede su lugar a la siguiente
    (Fer, 8 dic 2026)."""
    ids = list(dict.fromkeys(ids))
    keep = None if filled is None else set(filled)
    if len(ids) <= count:
        return [i for i in ids if keep is None or i in keep]
    records = records or {}
    prev = set(turn_slice(ids, turn - 1, count)) | _previous(ids, records, turn_start, previous_start)
    fatigue = list_fatigue(records, turn_start)
    rank = _rank(ids, turn, count)
    keyed = sorted((i in prev, fatigue.get(i, 0), rank[i], n, i) for n, i in enumerate(ids))
    return [k[-1] for k in keyed if keep is None or k[-1] in keep][:count]


# ---------------------------------------------------------------- los momentos (ME-A)
def pick_moment(candidates: Sequence[str], turn: int, turn_start: float, previous_start: float,
                records: Mapping[str, Sequence[float]] | None = None, filled: Iterable[str] | None = None) -> str | None:
    """El momento del turno entre los que se pueden armar: nunca el del turno anterior; luego, el que no salió en dos
    semanas; si todos salieron, el que lleva más tiempo sin salir; luego el lugar en la rueda. Con `filled` (los que traen
    algo que mostrar), el primero de ese orden que trae algo: uno vacío cede su lugar al siguiente."""
    ids = list(dict.fromkeys(candidates))
    keep = None if filled is None else set(filled)
    if not ids or (keep is not None and not keep & set(ids)):
        return None
    records = records or {}
    prev = set(turn_slice(ids, turn - 1, 1)) | _previous(ids, records, turn_start, previous_start)
    rank = _rank(ids, turn, 1)

    def key(n: int, i: str) -> tuple:
        last = shown_before(records.get(i), turn_start)
        recent = last >= turn_start - MOMENT_REST and last > 0
        return (i in prev, recent, last if recent else 0.0, rank[i], n)

    return min(((key(n, i), i) for n, i in enumerate(ids) if keep is None or i in keep))[1]


def sunday_afternoon(turn: Mapping) -> bool:
    """«Domingo de clásico»: el turno de la tarde de un domingo (el día del motor 0 fue jueves 1 ene 1970)."""
    return (int(turn["day"]) + 4) % 7 == 0 and turn["slot"] == "tarde"


def decade_of(birth_year) -> int | None:
    """«Lo que veías a los 15»: la década de cuando tenías 15 (1985 → 2000). None sin año (el ajuste es opcional)."""
    if not isinstance(birth_year, int) or isinstance(birth_year, bool) or not 1900 <= birth_year <= 2100:
        return None
    return (birth_year + 15) // 10 * 10


def decade_label(decade: int) -> str:
    """«Los 80», «Los 90», «Los 2000», «Los 2010»."""
    return f"Los {decade % 100:02d}" if decade < 2000 else f"Los {decade}"


def director_of(watched: Iterable[Mapping]) -> dict | None:
    """«Porque te gustó X · Más de <director>»: el director que más se repite en lo que viste (lo más reciente primero; un
    empate lo gana el de lo más reciente), si viste al menos `DIRECTOR_MIN` suyas. X es la más reciente de él."""
    count: dict[str, int] = {}
    first: dict[str, tuple[int, str]] = {}
    for n, w in enumerate(watched):
        for d in dict.fromkeys(w.get("directors") or []):
            if not d:
                continue
            count[d] = count.get(d, 0) + 1
            first.setdefault(d, (n, str(w.get("title") or "")))
    if not count:
        return None
    best = min(count, key=lambda d: (-count[d], first[d][0], d))
    if count[best] < DIRECTOR_MIN:
        return None
    return {"director": best, "because": first[best][1], "seen": count[best]}


def eligible_moments(*, director: bool = False, sight_sound_left: int = 0, decade: bool = False, cahiers: bool = False,
                     turn: Mapping | None = None, extra: Sequence[str] = ()) -> list[str]:
    """Los momentos que se pueden armar ahora, en el orden de la tabla. Disney, siempre. `extra` (MO-A dinámico, 7 dic 2026):
    los que arma la TV con TMDB y tu Trakt (estudio × década, colecciones, género × década, «Hace N años») y ya alcanzan,
    después de los de la tabla, sin repetir; vacío, lo de siempre."""
    out = ["disney-childhood"]
    if director:
        out.append("director")
    if sight_sound_left > 0:
        out.append("sight-sound")
    if decade:
        out.append("decade")
    if cahiers and turn is not None and sunday_afternoon(turn):
        out.append("cahiers-sunday")
    return out + [i for i in dict.fromkeys(extra) if i not in out]


# ---------------------------------------------------------------- Explorar (OE-A, NS-A; Fernando, 8 dic 2026)
ENTRY_COUNT = 6  # «unas 6 sin ver» en cada entrada de lista
SEASON_PER_TURN = 1  # la entrada de temporada del turno (Navidad en Springfield, Las 100 de Navidad, otra que se arma sola)
TODAY_PER_TURN = 2  # «Para hoy»: dos recetas de ánimo por turno
SECTIONS = ("season", "saga", "today", "discover", "moment", "collections")  # OE-A, el orden de Explorar


def rank_season(ids: Sequence[str], turn: int, turn_start: float, previous_start: float,
                records: Mapping[str, Sequence[float]] | None = None) -> list[str]:
    """Las de temporada que tocan hoy, en el orden en que les toca salir este turno (la primera es la del turno): rotan como
    Descubre (`pick_lists`), nunca primero la del turno anterior si hay otra. Lo que de verdad se mostró manda sobre la tajada
    de la rueda: con dos de temporada, sumar las dos las empataría y saldría la misma."""
    ids = list(dict.fromkeys(ids))
    if len(ids) <= 1:
        return ids
    records = records or {}
    prev = _previous(ids, records, turn_start, previous_start) or set(turn_slice(ids, turn - 1, SEASON_PER_TURN))
    fatigue = list_fatigue(records, turn_start)
    rank = _rank(ids, turn, SEASON_PER_TURN)
    keyed = sorted((i in prev, fatigue.get(i, 0), rank[i], n, i) for n, i in enumerate(ids))
    return [k[-1] for k in keyed]


def pick_season(ids: Sequence[str], turn: int, turn_start: float, previous_start: float,
                records: Mapping[str, Sequence[float]] | None = None, filled: Iterable[str] | None = None) -> list[str]:
    """La entrada de temporada del turno, una a la vez: ninguna es fija. Con `filled` (las que sí traen algo sin ver), sale la
    primera de `rank_season` que trae algo: si la del turno llegó vacía, entra la siguiente, y nunca queda sin ninguna mientras
    alguna traiga algo (Fer, 8 dic 2026: en diciembre no salía ninguna de Navidad)."""
    ranked = rank_season(ids, turn, turn_start, previous_start, records)
    if filled is not None:
        keep = set(filled)
        ranked = [i for i in ranked if i in keep]
    return ranked[:SEASON_PER_TURN]


def explore_picks(entries: Sequence[Sequence], watched: Iterable[str], turn: int, fatigue: Mapping[str, int],
                  count: int = ENTRY_COUNT) -> list[list[str]]:
    """«Nunca la misma película dos veces en Explorar»: las entradas ([id, [títulos]]) se arman de arriba abajo; cada una
    elige `count` sin ver con el motor (`motor.band_items`: cansancio y revuelto del turno) entre las que ninguna entrada de
    arriba enseñó. La primera que enseña una película se la queda."""
    seen = {motor.title_id(w) for w in watched}
    taken: set[str] = set()
    out = []
    for _, items in entries:
        first: dict[str, str] = {}
        for key in items:
            identity = motor.title_id(key)
            if identity and identity not in seen and identity not in taken:
                first.setdefault(identity, key)
        fits = [{"key": k} for k in first.values()]
        picked = [i["key"] for i in motor.band_items(fits, (), turn, dict(fatigue), count)]
        taken.update(motor.title_id(k) for k in picked)
        out.append(picked)
    return out

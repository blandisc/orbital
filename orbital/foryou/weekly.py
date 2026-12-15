"""«Esta semana» (Fernando, 23 nov 2026, ED-B y ED-C): la tabla `listas/explorar.json` del repositorio, la misma que lee el
iPhone (`ExploreTable` en OrbitalCore). Las listas con fechas salen en su temporada y van primero; las demás rotan por turno (LR-A).

En la TV salen en Colecciones (☰), junto a Criterion y el Top 250. Un capítulo (los especiales de Los Simpson) abre la ficha
de su serie en ese capítulo, como en el iPhone.
"""

from __future__ import annotations

import json
import re
import time
from datetime import date
from pathlib import Path

from . import motor, rotation

TABLE_URL = "https://raw.githubusercontent.com/blandisc/orbital/main/listas/explorar.json"
TABLE_TTL = 86400  # s: la tabla se vuelve a pedir una vez al día (como el iPhone)
LOCAL_TABLE = Path(__file__).resolve().parents[2] / "listas" / "explorar.json"  # sin red: la que trae esta copia de Orbital

_EPISODE = re.compile(r"tt\d+:\d+:\d+")


def _month_day(text: str | None) -> tuple[int, int] | None:
    parts = str(text or "").split("-")
    if len(parts) != 2 or not all(p.isdigit() for p in parts):
        return None
    month, day = int(parts[0]), int(parts[1])
    return (month, day) if 1 <= month <= 12 and 1 <= day <= 31 else None


def dated(entry: dict) -> bool:
    return _month_day(entry.get("from")) is not None and _month_day(entry.get("to")) is not None


def in_season(entry: dict, today: date) -> bool:
    start, end = _month_day(entry.get("from")), _month_day(entry.get("to"))
    if start is None or end is None:
        return False
    now = (today.month, today.day)
    return start <= now <= end if start <= end else (now >= start or now <= end)


def this_week(table: dict, today: date, turn: dict | None = None, records: dict | None = None) -> list[dict]:
    """Las de este turno (LR-A, 7 dic 2026): las de temporada que van hoy y luego `rotate` de las demás con el motor
    (`rotation.pick_lists`: por turno, nunca la misma del turno anterior; con `records`, la que se mostró y no abriste baja).
    `turn`: {number, start, previous_start} (`turn_now`); sin él, el de ahora en la zona de la TV."""
    lists = [e for e in table.get("lists") or [] if isinstance(e, dict) and e.get("id")]
    turn = turn or turn_now()
    seasonal = season(table, today, turn, records)
    wheel = [e for e in lists if not dated(e)]
    rotate = int(table.get("rotate") or 0)
    if not wheel or rotate <= 0:
        return seasonal
    picked = rotation.pick_lists([e["id"] for e in wheel], turn["number"], turn["start"], turn["previous_start"], records,
                                 count=rotate)
    by_id = {e["id"]: e for e in wheel}
    return seasonal + [by_id[i] for i in picked]


def season(table: dict, today: date, turn: dict, records: dict | None = None) -> list[dict]:
    """Temporada (NS-A, 8 dic 2026: «ninguna entrada estática»): todas las de fechas que van hoy, en el orden en que les toca
    salir este turno (`rotation.rank_season`). Sale una: la primera que trae algo sin ver (`rotation.pick_season` con
    `filled`, en Explorar), así una que llegó vacía no deja Explorar sin temporada. La misma cuenta que el iPhone
    (`ExploreTable.season`)."""
    lists = [e for e in table.get("lists") or [] if isinstance(e, dict) and e.get("id") and dated(e) and in_season(e, today)]
    ranked = rotation.rank_season([e["id"] for e in lists], turn["number"], turn["start"], turn["previous_start"], records)
    by_id = {e["id"]: e for e in lists}
    return [by_id[i] for i in ranked]


TODAY_PREFIX = "hoy-"  # el id de una receta como lista, como el iPhone (`ExploreRecipe.list`)
MOOD_PREFIX = "animo-"


def recipe_list(recipe: dict) -> dict:
    """Una receta como lista: su nombre es el porqué y su «de qué se trata», qué es (LN-A, como el iPhone)."""
    return {"id": TODAY_PREFIX + recipe["id"], "eyebrow": recipe.get("title") or "", "title": recipe.get("about") or "",
            "source": "", "art": recipe.get("art"), "filter": recipe.get("filter") or {}}


def mood_lists(table: dict) -> list[dict]:
    """Todas las recetas de ánimo («animo-…») como listas, en el orden de la tabla."""
    return [recipe_list(r) for r in table.get("recipes") or [] if isinstance(r, dict) and str(r.get("id", "")).startswith(MOOD_PREFIX)]


def rotate(table: dict) -> int:
    """Cuántas de Descubre salen por turno."""
    return int(table.get("rotate") or 0)


def today_recipes(table: dict, turn: dict, records: dict | None = None) -> list[dict]:
    """«Para hoy» (OE-A, 8 dic 2026): las recetas de ánimo («animo-…»), dos por turno con el motor (`rotation.pick_lists`),
    nunca una del turno anterior. La misma cuenta que el iPhone (`ExploreTable.recipesThisTurn`)."""
    moods = [recipe_list(r) for r in table.get("recipes") or [] if isinstance(r, dict) and str(r.get("id", "")).startswith(MOOD_PREFIX)]
    picked = rotation.pick_lists([m["id"] for m in moods], turn["number"], turn["start"], turn["previous_start"], records,
                                 count=rotation.TODAY_PER_TURN)
    by_id = {m["id"]: m for m in moods}
    return [by_id[i] for i in picked]


def section_of(entry: dict) -> str:
    """Dónde va una entrada en Explorar (OE-A): «season», «today» o «discover»."""
    if dated(entry):
        return "season"
    return "today" if str(entry.get("id", "")).startswith(TODAY_PREFIX) else "discover"


def turn_now(now: float | None = None) -> dict:
    """El turno de ahora en la zona de la TV, con el principio del anterior (lo que pide `rotation`)."""
    from .impressions import _offset

    t = time.time() if now is None else now
    found = motor.turn_of(t, _offset)
    return {**found, "previous_start": motor.turn_of(found["start"] - 1, _offset)["start"]}


def everything(table: dict) -> list[dict]:
    """Todas las listas que rotan, en el orden de la tabla (para abrir cualquiera por su id)."""
    return [e for e in table.get("lists") or [] if isinstance(e, dict) and e.get("id") and not dated(e)]


def words(entry: dict) -> dict:
    """LN-A: el porqué (turquesa), qué es y la fuente (dato gris). Una receta («Para reírte a carcajadas · Comedia pura, sin
    dramas») igual: su nombre es el porqué y su «de qué se trata», qué es."""
    if entry.get("eyebrow"):
        return {"eyebrow": entry["eyebrow"], "title": entry.get("title") or entry["id"], "source": entry.get("source") or ""}
    return {"eyebrow": "", "title": entry.get("title") or entry["id"], "source": entry.get("about") or ""}


def written(entry: dict) -> list[dict]:
    """Los títulos escritos en la tabla. Un capítulo va con su id completo («tt0096697:7:11») y kind «episode»."""
    out = []
    for e in entry.get("items") or []:
        if not isinstance(e, dict) or not e.get("id"):
            continue
        kind = "episode" if _EPISODE.fullmatch(str(e["id"])) else (e.get("kind") or "movie")
        out.append({"imdb": e["id"], "kind": kind, "title": e.get("title") or "", "year": e.get("year")})
    return out


def episode(imdb: str) -> tuple[str, int, int] | None:
    """«tt0096697:7:11» → (serie, temporada, capítulo); None si es una película o una serie."""
    if not _EPISODE.fullmatch(str(imdb or "")):
        return None
    show, season, number = imdb.split(":")
    return show, int(season), int(number)


# Los íconos de Temporadas y Géneros (web/img/collections; los mismos que `DS.Collections.artSlugs` del iPhone, en su orden).
ART_SLUGS = ("accion", "animacion", "aventura", "ciencia-ficcion", "comedia", "crimen", "documental", "drama", "familia",
             "fantasia", "halloween", "misterio", "muertos", "navidad", "romance", "sanvalentin", "suspenso", "terror", "verano")


def art(entry: dict) -> str:
    """El ícono y el color de una lista (Fernando, 23 nov 2026: «se ven todos grises»): el que dice la tabla o, sin él, uno
    fijo según su id, con la misma cuenta que `DS.Collections.art` del iPhone (así sale igual en las dos)."""
    slug = entry.get("art")
    if slug in ART_SLUGS:
        return slug
    n = 0
    for ch in str(entry.get("id") or ""):
        n = (n * 31 + ord(ch)) & 0xFFFF
    return ART_SLUGS[n % len(ART_SLUGS)]


def local_table() -> dict:
    try:
        return json.loads(LOCAL_TABLE.read_text(encoding="utf-8"))
    except (OSError, ValueError):
        return {}

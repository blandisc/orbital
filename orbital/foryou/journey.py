"""M1: selección editorial y conexiones sobre las obras del perfil. Sin consultas adicionales."""

from __future__ import annotations

import json
import re
from datetime import date
from functools import cache

from ..decide import fnv_order
from ..shared import design_file
from .discovery import discover
from .motor import title_id


@cache
def labels() -> list[dict]:
    try:
        return json.loads(design_file("caminos.json").read_text(encoding="utf-8"))
    except (OSError, ValueError):
        return []


def catalog(items: list[dict], blocked: set[str]) -> tuple[dict, dict, dict]:
    names = {t["id"]: t["es"] for t in labels()}
    by_id: dict[str, list[str]] = {}
    for t in labels():
        for key in t["ids"]:
            by_id.setdefault(key, []).append(t["id"])
    pool: dict[str, dict] = {}
    topics: dict[str, list[str]] = {}
    invalid = {title_id(k) for k in blocked}
    current = date.today().year
    for i in items:
        key = title_id(i)
        if not re.fullmatch(r"tt[0-9]{1,12}", key) or i.get("kind") not in ("movie", "series"):
            continue
        year = str(i.get("year") or "")[:4]
        if i.get("episode") or i.get("next") or (year.isdecimal() and int(year) > current):
            invalid.add(key)
            continue
        if not (i.get("hero") and i.get("image") and i.get("title")):
            continue
        if pool.setdefault(key, i)["kind"] != i["kind"]:
            invalid.add(key)
        tags = set(by_id.get(key, []))
        tags.update("genre:" + str(g).lower().replace(" ", "-") for g in i.get("genres") or [])
        if year.isdecimal() and int(year) >= 1888:
            decade = int(year) // 10 * 10
            names[f"decade:{decade}"] = f"La década de {decade}"
            tags.add(f"decade:{decade}")
        topics[key] = sorted(set(topics.get(key, [])) | (tags & names.keys()))
    for key in invalid:
        pool.pop(key, None)
        topics.pop(key, None)
    return pool, topics, names


def program(items: list[dict], *, turn: int, blocked: set[str], preferred: set[str], avoid: set[str],
            fatigue: dict[str, int], ranked: set[str], limit: int) -> dict | None:
    pool, topics, names = catalog(items, blocked)
    groups: dict[str, list[str]] = {}
    for key, tags in topics.items():
        for tag in tags:
            groups.setdefault(tag, []).append(key)

    def priority(t: str) -> tuple:
        return (2 if t.startswith("decade:") else 1 if t.startswith("genre:") else 0, fnv_order(turn, t), t)

    possible = [t for t, ids in groups.items() if len(ids) >= 3]
    if not possible:
        return None
    tag = min(possible, key=priority)
    remaining = groups[tag]
    picks: list[dict] = []

    def decade(i: dict) -> str:
        return str(i.get("year") or "")[:3]

    def score(key: str) -> tuple:
        i = pool[key]
        contrast = all(x["kind"] != i["kind"] for x in picks) or (
            bool(decade(i)) and all(decade(x) != decade(i) for x in picks))
        match = key in preferred if not picks else key not in ranked if len(picks) == 1 else contrast
        return key in avoid, not match, fatigue.get(key, 0), fnv_order(turn, key), key

    while remaining and len(picks) < limit:
        key = min(remaining, key=score)
        picks.append(pool[key])
        remaining.remove(key)
    return {"mood": {"id": tag, "label": names[tag]}, "items": picks}


def routes(mosaic: list[dict], turn: int, fatigue: dict, *, blocked: set[str] | None = None) -> dict:
    """Las opciones solo señalan referencias del propio muro. No copiar fichas ni cambiar su orden."""
    pool, topics, names = catalog(mosaic, blocked or set())
    result = {}
    for key, tags in topics.items():
        if not tags:
            continue
        candidates = [pool[k] for k, other in topics.items() if not set(tags).isdisjoint(other)]
        choices = discover(candidates, topics, turn=turn, anchor=key, fatigue=fatigue)
        if choices:
            result[key] = [{"id": c.imdb, "why": names[c.topic]} for c in choices if c.topic]
    return result

"""Explorar X1. Sobre sugerencias ya autorizadas y estrenadas, sin red ni escritura de preferencias.

Misma selección que Motor+Discovery.swift. Los temas son claves editoriales verificadas por IMDb,
nunca texto deducido de la sinopsis. No confundir presencia en una lista con disponibilidad.
"""
from __future__ import annotations

from collections import Counter
from collections.abc import Iterable, Mapping, Sequence
from dataclasses import dataclass

from ..decide import fnv_order
from .motor import _IMDB, title_id


@dataclass(frozen=True)
class Choice:
    imdb: str
    topic: str | None


def collection_topics(collections: Mapping[str, Iterable[str]]) -> dict[str, list[str]]:
    """Solo pertenencias por IMDb. Una colección no concede permiso para abrir sus obras."""
    result: dict[str, list[str]] = {}
    for topic, members in sorted(collections.items()):
        if not topic or isinstance(members, str):
            continue
        for key in dict.fromkeys(members):
            if _IMDB.fullmatch(key):
                result.setdefault(key, []).append(topic)
    return result


def discover(
    items: Iterable[dict], topics: Mapping[str, Sequence[str]], *, turn: int,
    anchor: str | None = None, context: str | None = None, intent: str | None = None, kind: str | None = None,
    exclude: Iterable[str] = (), affinity: Iterable[str] = (), fatigue: Mapping[str, int] | None = None,
    max_minutes: int | None = None, provider: str | None = None,
    confirmed: Mapping[str, Sequence[str]] | None = None,
) -> list[Choice]:
    """Sin origen: una propuesta. Con origen: hasta dos obras, cada una por un motivo diferente.

    'context' prioriza un camino verificable desde la ficha. 'intent' restringe todos los destinos.
    'exclude' reúne vistos, descartes, ruta y «hoy no». 'confirmed' solo admite datos vigentes
    en la región. Duración de película o episodio, nunca de la serie completa.
    """
    def values(seq: Sequence[str]) -> Sequence[str]:
        return seq if isinstance(seq, (list, tuple)) else ()

    origin = title_id(anchor) if anchor is not None else None
    if origin is not None and not _IMDB.fullmatch(origin):
        return []
    blocked = {title_id(k) for k in exclude}
    preferred = {title_id(k) for k in affinity}
    tired: dict[str, int] = {}
    for key, level in (fatigue or {}).items():
        key = title_id(key)
        tired[key] = max(tired.get(key, 0), min(2, level))
    # Si dos fuentes discrepan sobre tipo o duración, no prometer que cumple el filtro.
    formats: dict[str, set[str]] = {}
    durations: dict[str, set[int]] = {}
    for item in items:
        key, media = title_id(item), item.get("kind")
        if not _IMDB.fullmatch(key) or key in blocked or key == origin or media not in ("movie", "series"):
            continue
        aliases = {title_id(str(item.get(field) or "")) for field in ("meta_id", "imdb", "key")}
        if any(alias != key and _IMDB.fullmatch(alias) for alias in aliases):
            continue
        formats.setdefault(key, set()).add(media)
        minutes = item.get("runtime")
        if type(minutes) is int and minutes > 0:
            durations.setdefault(key, set()).add(minutes)

    def eligible(key: str) -> bool:
        if len(formats[key]) != 1 or (kind is not None and kind not in formats[key]):
            return False
        if provider is not None and (not provider or provider not in values((confirmed or {}).get(key, ()))):
            return False
        if max_minutes is not None and (not durations.get(key) or max(durations[key]) > max_minutes):
            return False
        return intent is None or (bool(intent) and intent in values(topics.get(key, ())))

    def rank(key: str) -> tuple[int, bool, int, str]:
        return tired.get(key, 0), key not in preferred, fnv_order(turn, key), key

    ids = sorted(filter(eligible, formats), key=rank)
    if origin is None:
        if not ids:
            return []
        # A igual exposición y afinidad preferimos una puerta que lleve a otra obra.
        links = Counter(t for k in ids for t in set(values(topics.get(k, ()))) if t)
        def opening(key: str) -> tuple[int, bool, bool, int, str]:
            level, cold, tie, name = rank(key)
            connected = any(links[t] > 1 for t in values(topics.get(key, ())))
            return level, cold, not connected, tie, name
        return [Choice(min(ids, key=opening), intent)]
    # Dos finalistas por tema y formato bastan: la otra rama solo puede ocupar una obra.
    branches: list[list[Choice]] = []
    for topic in dict.fromkeys(values(topics.get(origin, ()))):
        if not topic:
            continue
        options = []
        counts = {"movie": 0, "series": 0}
        for key in ids:
            media = next(iter(formats[key]))
            if counts[media] < 2 and topic in values(topics.get(key, ())):
                counts[media] += 1
                options.append(Choice(key, topic))
                if len(options) == 4:
                    break
        if options:
            branches.append(options)
    # La entrada solo determina la primera rama cuando hay un destino que realmente la comparte.
    active = next((row for row in branches if row[0].topic == context), None)
    if active:
        branches = [active, *(row for row in branches if row is not active)]
    pairs = ((a, b) for n, left in enumerate(branches) if not active or n == 0
             for right in branches[n + 1:]
             for a in left for b in right if a.imdb != b.imdb)
    # El orden editorial del origen desempata pares con el mismo coste.
    def cost(pair: tuple[Choice, Choice]) -> tuple[int, int, int]:
        a, b = pair
        return (tired.get(a.imdb, 0) + tired.get(b.imdb, 0), int(a.imdb not in preferred) + int(b.imdb not in preferred),
                int(formats[a.imdb] == formats[b.imdb]))

    best = min(pairs, key=cost, default=None)
    if best:
        return list(best)
    if active:
        return [active[0]]
    return [min((row[0] for row in branches), key=lambda c: rank(c.imdb))] if branches else []

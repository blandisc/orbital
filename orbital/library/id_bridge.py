"""M5 (como el iPhone, `IDBridge`): los ids de anime y de otras bases («kitsu:», «tmdb:») al de IMDb, que es el que entienden
Trakt y casi todos los complementos. Un título de una lista de anime ya se podía abrir (su complemento da la ficha); faltaba
buscar sus versiones en los complementos que solo saben de IMDb y avisarle a Trakt.

- «tmdb:603» (película) → «tt0133093»; «tmdb:1399:1:2» (episodio) → «tt0944947:1:2». Con TMDB.
- «kitsu:1376» → el de IMDb que da arm.haglund.dev (la tabla pública de ids de anime), o el de TMDB y de ahí IMDb.
  Un episodio de anime («kitsu:1376:5») va numerado de corrido, sin temporada: ese no se traduce (Torrentio ya lo entiende
  tal cual; Trakt no).

Lo traducido se recuerda (`known`, sin red): así Trakt lo usa al ver sin volver a preguntar.
"""

from __future__ import annotations

import logging
import re
import threading
from collections.abc import Callable
from urllib.parse import quote

from ..net import NET_FAILURES, http_json

log = logging.getLogger(__name__)

ARM_BASE = "https://arm.haglund.dev/api/v2/ids"
PREFIXES = ("kitsu", "tmdb")

_memo: dict[str, str] = {}
_lock = threading.Lock()


def is_foreign(video_id: str) -> bool:
    """Un id que no es de IMDb pero se puede traducir."""
    return _split(video_id) is not None


def _split(video_id: str) -> tuple[str, str, list[str]] | None:
    parts = str(video_id or "").split(":")
    if len(parts) < 2 or parts[0] not in PREFIXES or not parts[1].isdigit():
        return None
    return parts[0], parts[1], parts[2:]


def _build(imdb: str, prefix: str, rest: list[str], kind: str) -> str | None:
    if not rest:
        return imdb
    if prefix != "tmdb" or kind != "series" or len(rest) != 2 or not all(p.isdigit() for p in rest):
        return None
    return ":".join([imdb, *rest])


def remember(meta_id: str, imdb: str) -> None:
    with _lock:
        _memo[meta_id] = imdb


def known(video_id: str, kind: str) -> str | None:
    """El id del video con el de IMDb, con lo ya traducido (sin red). None si no se sabe o no se puede."""
    parts = _split(video_id)
    if parts is None:
        return None
    with _lock:
        imdb = _memo.get(f"{parts[0]}:{parts[1]}")
    return _build(imdb, parts[0], parts[2], kind) if imdb else None


def translate(video_id: str, kind: str, imdb_of: Callable[[str, int], str | None] | None,
              fetch: Callable[[str], dict] | None = None) -> str | None:
    """El id del video con el de IMDb; pregunta si hace falta. `imdb_of(kind, tmdb_id)` es el de TMDB (None sin clave).
    None si no se puede (sin red, sin clave, un episodio de anime numerado de corrido)."""
    parts = _split(video_id)
    if parts is None:
        return None
    prefix, number, rest = parts
    if prefix == "kitsu" and kind == "series" and rest:
        return None  # de corrido: sin temporada
    if (done := known(video_id, kind)) is not None:
        return done
    imdb: str | None = None
    try:
        if prefix == "tmdb":
            imdb = imdb_of(kind, int(number)) if imdb_of else None
        else:
            data = (fetch or _fetch)(f"{ARM_BASE}?source=kitsu&id={quote(number)}")
            found = data.get("imdb") if isinstance(data, dict) else None
            if isinstance(found, str) and re.fullmatch(r"tt\d+", found):
                imdb = found
            elif isinstance(data, dict) and isinstance(data.get("themoviedb"), int) and imdb_of:
                imdb = imdb_of(kind, data["themoviedb"])
    except (*NET_FAILURES, ValueError, KeyError) as exc:
        log.info("No pude traducir %s a IMDb: %s", video_id, exc)
        return None
    if not imdb or not re.fullmatch(r"tt\d+", imdb):
        return None
    remember(f"{prefix}:{number}", imdb)
    return _build(imdb, prefix, rest, kind)


def _fetch(url: str) -> dict:
    status, data = http_json(url, timeout=8)
    return data if status == 200 and isinstance(data, dict) else {}

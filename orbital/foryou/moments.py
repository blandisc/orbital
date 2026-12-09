"""Los momentos del Inicio que arma la TV con TMDB y tu Trakt (MO-A dinámico, Fernando, 7 dic 2026), como momentos más de
la tabla de ME-A: cuál sale en cada turno lo elige `rotation.pick_moment` (la misma cuenta que el iPhone) en `entries.moment`.

  * estudio × década (discover de TMDB): Walt Disney Animation, Pixar, Studio Ghibli, DreamWorks Animation, Amblin y A24;
  * las colecciones de tu historial que no son una saga a medias (a la que le faltan 1 o 2: esa es la saga del Inicio);
  * el género × década que más ves;
  * «Hace N años, por estas fechas»: lo que TMDB recomienda para lo que viste esa semana hace N años;
  * «Porque te gustó X · Más de <director>» (el `director` de la tabla, con `rotation.director_of`: 2 o más vistas).

Ligereza (docs/metricas.md): armar los posibles pide red, así que va en el calentamiento de Para ti (`_Home.warm`, nunca con
un juego abierto) y se guarda 24 h en la caché, servido aunque esté vencido (se renueva detrás, sin hilos en reposo). Elegir
el del turno es puro y O(n) sobre lo guardado (`turn_moments`). Cada título lleva su IMDb (una llamada por título, guardada
30 días): solo los `TOP` más votados de cada momento y solo los que tienen póster y fondo.
"""

from __future__ import annotations

import logging
import re
import threading
from collections import Counter
from datetime import date, datetime

from ..library import tmdb as tmdb_api
from . import motor, pools, rotation
from .base import POSTER_TTL, SERVICE_ERRORS, SLOW_TTL

log = logging.getLogger("orbital.foryou")

KEY = "moments:v1"  # {moments: [{id, eyebrow, title, titles: [{imdb, title, year, image, hero}]}]}
TOP = 16  # de cada momento, los más votados que se guardan (con su IMDb)
LINKS_RECENT = 150  # de tus películas vistas, las últimas que se revisan (director y colección; guardado 30 días)
GENRES_TOP = 5  # los cinco género × década que más ves
GENRE_MIN = 3  # …con 3 o más vistas
AGO_WINDOW = 7  # «Hace N años, por estas fechas»: vista a 7 días de hoy (en otro año)
AGO_MAX = 3
CLASSIC_AGE = 20  # una década que acabó hace 20 años o más: «Los clásicos de…»; si no, «Lo mejor de…»

# (id de TMDB, nombre, desde qué década). Walt Disney Animation Studios es el 6125 (el 2 es Walt Disney Pictures: también
# las de actores y las de Pixar).
STUDIOS = ((6125, "Disney", 1930), (3, "Pixar", 1990), (10342, "Studio Ghibli", 1980), (521, "DreamWorks", 1990),
           (56, "Amblin", 1980), (41077, "A24", 2010))
# Los géneros de Trakt («science-fiction») con su género de película de TMDB y su nombre (tmdb.GENRES).
TRAKT_GENRES = {"action": "accion", "adventure": "aventura", "animation": "animacion", "comedy": "comedia", "crime": "crimen",
                "documentary": "documental", "drama": "drama", "family": "familia", "fantasy": "fantasia", "horror": "terror",
                "mystery": "misterio", "romance": "romance", "science-fiction": "ciencia-ficcion", "thriller": "suspenso"}

_building = threading.Lock()


# ---------------------------------------------------------------- los nombres
def span(years: list[int]) -> str:
    """«1989–1999» (un solo año si todas son del mismo), como `momentSpan` de core/moments.js."""
    a, b = min(years), max(years)
    return str(a) if a == b else f"{a}–{b}"


def collection_name(name: str) -> str:
    """«James Bond - Colección», «Colección Harry Potter», «Toy Story: colección», «Road House (Remake) Collection» → «James
    Bond», «Harry Potter», «Toy Story», «Road House (Remake)» (TMDB a veces no la tiene en español)."""
    clean = re.sub(r"(?i)\s*[-:–(]?\s*(colecci[oó]n|collection)\)?\s*$", "", name.strip())
    clean = re.sub(r"(?i)^colecci[oó]n\s*(de\s+)?", "", clean).strip(" -:–")
    return clean or name.strip()


def studio_names(studio: str, decade: int, this_year: int) -> tuple[str, str]:
    """(eyebrow, título) de estudio × década: «Una década · Los clásicos de Pixar» (los años los dice el rango)."""
    old = decade + 9 <= this_year - CLASSIC_AGE
    return "Una década", f"Los clásicos de {studio}" if old else f"Lo mejor de {studio}"


def plural(n: int, one: str, many: str) -> str:
    return one if n == 1 else many


# ---------------------------------------------------------------- armar los posibles (con red; en el calentamiento)
def build(foryou) -> dict:
    """Los momentos posibles, con TMDB y tu Trakt. Una parte que falla no tumba a las otras; si no salió ninguno y hubo
    errores de red, se lanza el error (la caché se queda con lo de antes)."""
    tmdb = foryou.tmdb
    if not tmdb.configured:
        return {"moments": []}
    errors: list[Exception] = []
    raw: list[dict] = []  # [{id, eyebrow, title, rows: [movie_rows de TMDB]}]
    this_year = date.today().year

    def guard(what: str, call, default):
        try:
            return call()
        except SERVICE_ERRORS as exc:
            errors.append(exc)
            log.info("Momentos: %s no respondió: %s", what, exc)
            return default

    for company, name, first in STUDIOS:
        rows = guard(name, lambda c=company: foryou.cache.get(f"moments:studio:{c}", SLOW_TTL, lambda: tmdb.company_movies(c)), [])
        for decade in range(first, this_year + 1, 10):
            found = [r for r in rows if decade <= r["year"] <= decade + 9]
            eyebrow, title = studio_names(name, decade, this_year)
            raw.append({"id": f"studio-{company}-{decade}", "eyebrow": eyebrow, "title": title, "rows": found})

    history = guard("Trakt", lambda: _history(foryou), [])
    if history:
        raw += _from_history(foryou, history, guard, this_year)

    moments = [m for m in (_resolve(foryou, r, guard) for r in raw) if m]
    if not moments and errors:
        raise errors[0]
    return {"moments": moments}


def _history(foryou) -> list[dict]:
    if not foryou.trakt.linked:
        return []
    return foryou.cache.get("moments:watched", SLOW_TTL, foryou.trakt.watched_movies_full)


def _from_history(foryou, history: list[dict], guard, this_year: int) -> list[dict]:
    tmdb = foryou.tmdb
    out: list[dict] = []
    recent = history[:LINKS_RECENT]

    def links(movie: dict) -> dict:
        return guard(movie["title"], lambda: foryou.cache.get(f"moments:links:{movie['tmdb']}", POSTER_TTL,
                                                             lambda: tmdb.movie_links(movie["tmdb"])), {}) or {}

    found = pools.WARM.map(links, recent, at_most=2)
    # «Porque te gustó X · Más de <director>» (el `director` de ME-A, `rotation.director_of`: el que más se repite en lo
    # visto, lo más reciente primero, con 2 o más). Uno solo, como en el iPhone.
    ids: dict[str, int] = {}
    seen_rows = []
    for movie, got in zip(recent, found, strict=True):
        for d in got.get("directors") or []:
            ids.setdefault(d["name"], d["id"])
        seen_rows.append({"title": movie["title"], "directors": [d["name"] for d in got.get("directors") or []]})
    pick = rotation.director_of(seen_rows)
    if pick and pick["director"] in ids:
        person = ids[pick["director"]]
        rows = guard(pick["director"], lambda: foryou.cache.get(f"moments:director:{person}", SLOW_TTL,
                                                                lambda: tmdb.director_movies(person)), [])
        out.append({"id": "director", "eyebrow": f"Porque te gustó {pick['because']}", "title": f"Más de {pick['director']}",
                    "rows": rows})
    # Las colecciones de lo que viste que no son la saga del Inicio (a la que le faltan 1 o 2).
    collections = {}
    for got in found:
        if got.get("collection"):
            collections[got["collection"]["id"]] = got["collection"]["name"]
    seen_tmdb = {m["tmdb"] for m in history}
    for cid, name in collections.items():
        rows = guard(name, lambda c=cid: foryou.cache.get(f"moments:collection:{c}", SLOW_TTL, lambda: tmdb.collection_movies(c)), [])
        seen = sum(1 for r in rows if r["tmdb_id"] in seen_tmdb)
        if len(rows) - seen in (1, 2):  # la saga a medias: ya es «Para terminar la saga»
            continue
        out.append({"id": f"collection-{cid}", "eyebrow": f"Viste {seen} de {len(rows)}",
                    "title": f"La colección de {collection_name(name)}", "rows": rows})
    # El género × década que más ves.
    combos: Counter = Counter()
    for m in history:
        if m.get("year"):
            for g in m.get("genres") or []:
                if g in TRAKT_GENRES:
                    combos[(TRAKT_GENRES[g], m["year"] // 10 * 10)] += 1
    for (slug, decade), count in combos.most_common(GENRES_TOP):
        if count < GENRE_MIN:
            break
        genre = tmdb_api.GENRE_BY_SLUG[slug]
        rows = guard(genre.title, lambda g=genre, d=decade: foryou.cache.get(
            f"moments:genre:{g.movie}:{d}", SLOW_TTL, lambda: tmdb.genre_movies(g.movie, d, d + 9)), [])
        out.append({"id": f"genre-{genre.movie}-{decade}", "eyebrow": "Lo que más ves", "title": genre.title, "rows": rows})
    # «Hace N años, por estas fechas»: lo que viste esta semana en otro año.
    today = date.today()
    ago = []
    for m in history:
        when = datetime.fromtimestamp(m["last"]).date()
        years = today.year - when.year
        if years < 1 or (when.month, when.day) == (2, 29):
            continue
        if abs((when.replace(year=today.year) - today).days) <= AGO_WINDOW:
            ago.append((years, m))
    for years, m in ago[:AGO_MAX]:
        rows = guard(m["title"], lambda m=m: foryou.cache.get(f"moments:recs:{m['tmdb']}", SLOW_TTL,
                                                             lambda: tmdb.recommended_movies(m["tmdb"])), [])
        out.append({"id": f"ago-{m['tmdb']}", "eyebrow": f"Hace {years} {plural(years, 'año', 'años')}, por estas fechas",
                    "title": f"Si te gustó {m['title']}", "rows": rows})
    return out


def _resolve(foryou, moment: dict, guard) -> dict | None:
    """Los `TOP` más votados con póster y fondo, cada uno con su IMDb. None si no llegan a `MOMENT_MIN` (no alcanza ni
    sin haber visto ninguna)."""
    rows = sorted((r for r in moment["rows"] if r.get("poster") and r.get("backdrop")), key=lambda r: -r["votes"])[:TOP]
    if len(rows) < motor.MOMENT_MIN:
        return None

    def imdb(row: dict) -> str:
        return guard(row["title"], lambda: foryou.cache.get(f"tmdb-imdb:movie:{row['tmdb_id']}", POSTER_TTL,
                                                           lambda: foryou.tmdb.imdb_of("movie", row["tmdb_id"])), None) or ""

    ids = pools.WARM.map(imdb, rows, at_most=2)
    titles = [{"imdb": i, "title": r["title"], "year": r["year"], "image": r["poster"], "hero": r["backdrop"]}
              for r, i in zip(rows, ids, strict=True) if i]
    if len(titles) < motor.MOMENT_MIN:
        return None
    return {"id": moment["id"], "eyebrow": moment["eyebrow"], "title": moment["title"], "titles": titles}


def refresh(foryou, busy=None) -> None:
    """Renueva los posibles si vencieron (o nunca se armaron), en este hilo. Nunca con un juego abierto; uno a la vez."""
    if (busy and busy()) or not _building.acquire(blocking=False):
        return
    try:
        data = foryou.cache.get(KEY, SLOW_TTL, lambda: build(foryou))
        if not (busy and busy()):
            warm_posters(foryou, data)
    except SERVICE_ERRORS as exc:
        log.info("Momentos: no pude armarlos: %s", exc)
    finally:
        _building.release()


# Fer, 8 dic 2026 («que los pósters se carguen más rápido, sobre todo ahí»): el mosaico ya dejaba sus pósters bajados y
# reducidos al arrancar, los momentos no: cada póster de Amblin o Disney se bajaba hasta que lo veías. Ahora se bajan
# detrás, una vez (quedan en disco: los días siguientes no se pide nada). Los primeros de cada momento, que son los que salen.
WARM_PER_MOMENT = 12
WARM_TOTAL = 400


def warm_items(data: dict) -> list[dict]:
    """Los pósters por calentar: los primeros `WARM_PER_MOMENT` de cada momento, sin repetir, hasta `WARM_TOTAL`. La misma
    dirección que pide la interfaz (`momentItems` de entradas.js)."""
    seen: set[str] = set()
    out: list[dict] = []
    for m in data.get("moments") or []:
        for t in m.get("titles", [])[:WARM_PER_MOMENT]:
            imdb = t.get("imdb") if isinstance(t, dict) else None
            if imdb and imdb not in seen:
                seen.add(imdb)
                out.append({"meta_id": imdb, "image": f"https://images.metahub.space/poster/medium/{imdb}/img"})
    return out[:WARM_TOTAL]


def warm_posters(foryou, data: dict) -> int:
    items = warm_items(data)
    return foryou.prefetch_art(items, limit=len(items)) if items and hasattr(foryou, "prefetch_art") else 0


def refresh_later(foryou, busy=None) -> None:
    """Desde una petición: si vencieron, se renuevan en un hilo que se acaba al terminar (ninguno en reposo)."""
    if foryou.cache.fresh(KEY, SLOW_TTL) or _building.locked() or (busy and busy()):
        return
    threading.Thread(target=refresh, args=(foryou, busy), daemon=True, name="momentos").start()


# ---------------------------------------------------------------- los del turno (puro, sobre lo guardado)
def turn_moments(foryou, turn: dict, watched: set[str]) -> dict[str, dict]:
    """{id: momento} de los posibles ya armados que alcanzan (`motor.moment_fits`), en la forma de `entries.moment` ({id,
    eyebrow, heading, titles: [[imdb, nombre, año]]}): sus títulos sin lo visto, por `band_items` (cansancio y FR-5 A) y por
    año. De la caché: no pide nada."""
    data = foryou.cache.peek(KEY) or {}
    found: dict[str, dict] = {}
    fatigue = foryou.impressions.fatigue(turn["start"])
    away = foryou.platforms_away()
    for m in data.get("moments") or []:
        if not motor.moment_fits(m["titles"], watched):
            continue
        titles = motor.moment_items(m["titles"], watched, turn["number"], fatigue, away)
        found[m["id"]] = {"id": m["id"], "eyebrow": m["eyebrow"], "heading": m["title"],
                          "titles": [[t["imdb"], t["title"], t["year"]] for t in titles]}
    return found

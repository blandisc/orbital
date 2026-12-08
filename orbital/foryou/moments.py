"""Los momentos del Inicio, dinámicos (MO-A, Fernando, 7 dic 2026: «que roten con el motor, uno por turno»).

Antes había uno solo escrito a mano («Tu infancia · Los clásicos de Disney»). Ahora el motor arma los posibles con TMDB y tu
Trakt, sin listas escritas a mano, y cada turno (mañana, tarde y noche) elige uno (`motor.pick_moment`):

  * estudio × década (discover de TMDB): Walt Disney Animation, Pixar, Studio Ghibli, DreamWorks Animation, Amblin y A24;
  * los directores de tu Trakt con 3 o más vistas («Lo que te falta de…»);
  * las colecciones de tu historial que no son una saga a medias (a la que le faltan 1 o 2: esa es la saga del Inicio);
  * el género × década que más ves;
  * «Hace N años, por estas fechas»: lo que TMDB recomienda para lo que viste esa semana hace N años.

«Tu infancia» necesita tu año de nacimiento y Orbital no lo tiene (ni Trakt ni Ajustes lo guardan): no se inventa. Queda solo
en el respaldo de siempre (`FALLBACK`, el mismo de `tests/fixtures/momentos/momentos.json`), que sale sin red o sin TMDB.

Ligereza (docs/metricas.md): armar los posibles pide red, así que va en el calentamiento de Para ti (`_Home.warm`, nunca con
un juego abierto) y se guarda 24 h en la caché, servido aunque esté vencido (se renueva detrás, sin hilos en reposo). Elegir
el del turno es puro y O(n) sobre lo guardado (`moment_now`). Cada título lleva su IMDb (una llamada por título, guardada 30
días): solo los `TOP` más votados de cada momento y solo los que tienen póster y fondo.
"""

from __future__ import annotations

import logging
import re
import threading
from collections import Counter
from datetime import date, datetime

from ..library import tmdb as tmdb_api
from . import motor, pools
from .base import POSTER_TTL, SERVICE_ERRORS, SLOW_TTL
from .items import video_item

log = logging.getLogger("orbital.foryou")

KEY = "moments:v1"  # {moments: [{id, eyebrow, title, titles: [{imdb, title, year, image, hero}]}]}
TOP = 16  # de cada momento, los más votados que se guardan (con su IMDb)
LINKS_RECENT = 150  # de tus películas vistas, las últimas que se revisan (director y colección; guardado 30 días)
DIRECTOR_MIN = 3  # «Lo que te falta de…»: con 3 o más vistas
GENRES_TOP = 5  # los cinco género × década que más ves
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

# El de siempre (MO-A, 3 dic 2026): sin red, sin TMDB o sin ninguno que alcance. El mismo de core/moments.js, del iPhone
# (`Moment.all`) y de tests/fixtures/momentos/momentos.json (tests/test_moments.py lo cuida).
FALLBACK = {"id": motor.MOMENT_FALLBACK, "eyebrow": "Tu infancia", "heading": "Los clásicos de Disney", "titles": [
    ["tt0097757", "La sirenita", 1989], ["tt0101414", "La bella y la bestia", 1991], ["tt0103639", "Aladdín", 1992],
    ["tt0110357", "El rey león", 1994], ["tt0114709", "Toy Story", 1995], ["tt0114148", "Pocahontas", 1995],
    ["tt0116583", "El jorobado de Notre Dame", 1996], ["tt0119282", "Hércules", 1997], ["tt0120762", "Mulán", 1998],
    ["tt0120855", "Tarzán", 1999]]}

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
    # Los directores con 3 o más vistas: «Lo que te falta de…».
    directors: Counter = Counter()
    names: dict[int, str] = {}
    for got in found:
        for d in got.get("directors") or []:
            directors[d["id"]] += 1
            names[d["id"]] = d["name"]
    for person, count in directors.most_common():
        if count < DIRECTOR_MIN:
            break
        rows = guard(names[person], lambda p=person: foryou.cache.get(f"moments:director:{p}", SLOW_TTL,
                                                                       lambda: tmdb.director_movies(p)), [])
        out.append({"id": f"director-{person}", "eyebrow": f"Viste {count} de sus películas",
                    "title": f"Lo que te falta de {names[person]}", "rows": rows})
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
        if count < DIRECTOR_MIN:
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
        foryou.cache.get(KEY, SLOW_TTL, lambda: build(foryou))
    except SERVICE_ERRORS as exc:
        log.info("Momentos: no pude armarlos: %s", exc)
    finally:
        _building.release()


def refresh_later(foryou, busy=None) -> None:
    """Desde una petición: si vencieron, se renuevan en un hilo que se acaba al terminar (ninguno en reposo)."""
    if foryou.cache.fresh(KEY, SLOW_TTL) or _building.locked() or (busy and busy()):
        return
    threading.Thread(target=refresh, args=(foryou, busy), daemon=True, name="momentos").start()


# ---------------------------------------------------------------- el del turno (puro, sobre lo guardado)
def moment_now(foryou, turn: dict) -> dict:
    """El momento del turno para `motor.moment` de GET /api/foryou: {id, eyebrow, title, span, years, items}. Sin ninguno
    que alcance, el de siempre (`FALLBACK`)."""
    data = foryou.cache.peek(KEY) or {}
    watched = foryou._watched_known()
    fitting = [m for m in data.get("moments") or [] if motor.moment_fits(m["titles"], watched)]
    used = foryou.impressions.moments_used(turn["start"])
    picked = motor.pick_moment([m["id"] for m in fitting], turn["number"], used)
    moment = next((m for m in fitting if m["id"] == picked), None)
    if moment is None:
        return fallback()
    fatigue = foryou.impressions.fatigue(turn["start"])
    titles = motor.moment_items(moment["titles"], watched, turn["number"], fatigue, foryou.platforms_away())
    items = [video_item({"imdb": t["imdb"], "kind": "movie", "title": t["title"], "year": t["year"]}, moment["eyebrow"],
                        poster=t["image"], wide=t["hero"]) for t in titles]
    years = [t["year"] for t in titles]
    return {"id": moment["id"], "eyebrow": moment["eyebrow"], "title": moment["title"], "span": span(years),
            "years": [min(years), max(years)], "items": items}


def fallback() -> dict:
    """El de siempre, en la forma de `motor.moment` (su arte, el de metahub, como hoy)."""
    titles = FALLBACK["titles"]
    years = [y for _, _, y in titles]
    items = [video_item({"imdb": imdb, "kind": "movie", "title": name, "year": year}, FALLBACK["eyebrow"])
             for imdb, name, year in titles]
    return {"id": FALLBACK["id"], "eyebrow": FALLBACK["eyebrow"], "title": FALLBACK["heading"], "span": span(years),
            "years": [min(years), max(years)], "items": items, "fallback": True}

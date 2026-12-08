"""«¿Qué vemos?», como el iPhone (DecideModel), con lo que ya trae Para ti.

¿Qué vemos?: tres propuestas de tus sugerencias que no hayas visto ni apartado hoy, que quepan en el tiempo que tienes
(la hora lo propone: muy noche, poco; viernes en la noche y el fin de semana, dos horas o más) y en el ánimo o los géneros
que elijas. Lo que no trae su género o duración se le pregunta a Cinemeta (se recuerda).
"""

from __future__ import annotations

import random
import re
from collections.abc import Callable
from datetime import datetime

TIMES = ("short", "hour", "long")
MOODS = {
    "light": {"comedy", "animation", "family", "adventure", "musical"},
    "intense": {"thriller", "action", "horror", "crime", "war"},
    "think": {"drama", "documentary", "sci-fi", "mystery", "history", "biography"},
    "together": {"romance", "comedy", "fantasy", "music"},
}
TRIO = 3
SKIP_HOURS = 24


def context_time(now: datetime) -> str:
    """El tiempo según la hora (como el iPhone): muy noche, poco; viernes en la noche y el fin de semana, mucho."""
    if now.hour >= 23 or now.hour < 5:
        return "short"
    if now.weekday() >= 5 or (now.weekday() == 4 and now.hour >= 18):
        return "long"
    return "hour"


def normalized(genre: str) -> str:
    """«Science Fiction», «science-fiction» y «Sci-Fi» son el mismo."""
    g = str(genre).strip().lower().replace("-", " ")
    return "sci-fi" if g in ("science fiction", "sci fi") else g


def fits(minutes: int | None, time: str) -> bool:
    """¿Cabe en el tiempo que tienes? (una serie cuenta por episodio). Sin dato: no para «30 min»."""
    if not minutes or minutes <= 0:
        return time != "short"
    return minutes <= 35 if time == "short" else minutes <= 75 if time == "hour" else True


def matches(genres: list[str], mood: str | None, picked: set[str]) -> bool:
    found = {normalized(g) for g in genres}
    if picked:
        return bool(found & picked)
    if mood in MOODS:
        return bool(found & MOODS[mood])
    return True


def fnv_order(day: int, imdb: str) -> int:
    """El orden revuelto del mazo «¿Qué vemos hoy?», el mismo que el iPhone (MatchDeckModel.hash: FNV-1a de «día:imdb» con su
    mezcla final): el mismo orden si vuelves a abrirlo hoy, y otro mañana."""
    x = 14_695_981_039_346_656_037
    for byte in f"{day}:{imdb}".encode():
        x = ((x ^ byte) * 1_099_511_628_211) & 0xFFFF_FFFF_FFFF_FFFF
    x ^= x >> 33
    x = (x * 0xFF51_AFD7_ED55_8CCD) & 0xFFFF_FFFF_FFFF_FFFF
    x ^= x >> 33
    return x


def runtime_minutes(text) -> int | None:
    """«2h 49min», «169 min», «45» → minutos (None si no se entiende)."""
    if isinstance(text, (int, float)):
        return int(text) or None
    s = str(text or "").lower()
    hours = re.search(r"(\d+)\s*h", s)
    mins = re.search(r"(\d+)\s*m", s)
    if hours or mins:
        return (int(hours[1]) * 60 if hours else 0) + (int(mins[1]) if mins else 0) or None
    bare = re.fullmatch(r"\s*(\d+)\s*", s)
    return int(bare[1]) or None if bare else None


# Una serie dice lo que dura un episodio, nunca toda (docs/ios-interfaz.md; el iPhone, `CinemetaParsing.episodeMinutes`, c49df3ef):
# Cinemeta manda en `runtime` la serie completa en algunas miniseries («Orgullo y prejuicio», 327 min).
SERIES_RUNTIME_MAX = 150


def episode_minutes(runtime, videos=None, *, series: bool = True) -> int | None:
    """Lo que dura un episodio. Más de `SERIES_RUNTIME_MAX` en una serie es la serie completa: se reparte entre sus episodios
    sin los especiales (temporada > 0; 327 / 6 = 54); si no se sabe cuántos son, no hay duración. Una película, tal cual."""
    minutes = runtime_minutes(runtime)
    if not series or not minutes or minutes <= SERIES_RUNTIME_MAX:
        return minutes
    episodes = sum(1 for v in videos or [] if isinstance(v, dict) and isinstance(v.get("season"), int) and v["season"] > 0)
    return round(minutes / episodes) if episodes else None


# «Qué tan buena» de Decide por mí (Fernando, 3 dic 2026: como el iPhone; DecideModel.ratingSteps · letterboxdSteps).
RATING_STEPS = (6.0, 7.0, 8.0)  # IMDb
LETTERBOXD_STEPS = (3.0, 3.5, 4.0)  # estrellas de Letterboxd, solo películas
FAMES = ("gems", "classics", "niche", "blockbusters")
# Según quién (DecideModel.RatingSource): con que cumpla una basta; de entrada IMDb y Trakt, como el iPhone.
RATING_SOURCES = frozenset({"imdb", "trakt", "tmdb"})
DEFAULT_SOURCES = frozenset({"imdb", "trakt"})
# Qué tan rápido (3 dic 2026: la primera búsqueda con Letterboxd o Fama tardaba ~40 s). Se revisan de 12 en 12; con 12 que
# cumplen ya hay de dónde elegir tres (y «Otras tres»); a los 6 s (el `budget` del iPhone) se contesta con lo que hay.
QUALITY_MAX = 60
QUALITY_CHUNK = 12
QUALITY_ENOUGH = 12
QUALITY_BUDGET = 6.0
QUALITY_TOTAL = 8.0  # con la reserva: si juntarla tardó, a la calidad le queda menos (al menos 2 s)
QUALITY_TTL = 30 * 24 * 3600  # Letterboxd, un mes; los votos de TMDB, la cuarta parte


def sources(raw: str) -> frozenset[str]:
    """«imdb,tmdb» → las fuentes conocidas; vacío o nada conocido, las de entrada (IMDb y Trakt)."""
    picked = frozenset(s for s in str(raw or "").split(",") if s in RATING_SOURCES)
    return picked or DEFAULT_SOURCES


def fame_matches(fame: str | None, average: float | None, votes: int | None, series: bool) -> bool:
    """¿Es de este «Qué tan conocida»? Los mismos rangos que el iPhone (`AdvancedFilter.Fame.matches`): la calificación y los
    votos de TMDB. Sin fama elegida, siempre; sin datos, no."""
    if fame not in FAMES:
        return True
    if average is None or votes is None:
        return False

    def floor(movie: int, tv: int) -> int:
        return tv if series else movie

    if fame == "gems":
        return average >= 7.2 and floor(300, 200) <= votes <= 3000
    if fame == "classics":
        return average >= 7.5 and votes >= floor(3000, 800)
    if fame == "niche":
        return average >= 6.5 and floor(50, 30) <= votes <= 500
    return votes >= floor(3000, 1000)


def step(raw, steps: tuple[float, ...]) -> float | None:
    """Un mínimo de la lista (lo que llega en la consulta); otro valor, sin mínimo."""
    try:
        value = float(raw)
    except (TypeError, ValueError):
        return None
    return value if value in steps else None


def choose(pool: list[dict], *, time: str, mood: str | None = None, kind: str | None = None, genres: set[str] | None = None,
           exclude: set[str] | frozenset[str] = frozenset(), details: dict[str, dict] | None = None, rng: random.Random | None = None,
           count: int = TRIO, arrange: Callable[[list[dict]], list[dict]] | None = None, closest: bool = True) -> list[dict]:
    """Las que caben, al azar (lo que sigues primero). Si faltan y `closest`, las más cercanas del ánimo pedido; sin `closest`
    (el tiempo lo elegiste tú), solo las que caben.
    `arrange` reacomoda lo que cabe antes de elegir (FR-5 A: `motor.platforms_first`, lo de fuera de tus plataformas baja)."""
    rng = rng or random.Random()
    details = details or {}
    genres = {normalized(g) for g in genres or ()}
    seen: set[str] = set()
    candidates = []
    for item in pool:
        imdb = item.get("meta_id")
        if not imdb or imdb in seen or imdb in exclude or item.get("kind") not in ("movie", "series"):
            continue
        if kind and item["kind"] != kind:
            continue
        seen.add(imdb)
        candidates.append(item)
    following = [i for i in candidates if i.get("episode")]
    rest = [i for i in candidates if not i.get("episode")]
    rng.shuffle(following)
    rng.shuffle(rest)
    return pick(following + rest, time=time, mood=mood, genres=genres, details=details, count=count, arrange=arrange,
                closest=closest)


def count_fitting(pool: list[dict], *, time: str | None, mood: str | None = None, genres: set[str] | None = None,
                  exclude: set[str] | frozenset[str] = frozenset(), details: dict[str, dict] | None = None) -> int:
    """Cuántas cumplirían (las mismas reglas que `choose`): del ánimo o los géneros y, con `time`, que quepan; sin `time`
    («Cualquier duración»), todas. Para «Nada con…» (DF, Fernando, 7 dic 2026, como `DecideModel.relaxations` del iPhone):
    cuántas abre quitar un filtro, con lo que ya hay (sin pedir nada nuevo)."""
    details = details or {}
    genres = {normalized(g) for g in genres or ()}
    seen: set[str] = set()
    n = 0
    for item in pool:
        imdb = item.get("meta_id")
        if not imdb or imdb in seen or imdb in exclude or item.get("kind") not in ("movie", "series"):
            continue
        seen.add(imdb)
        d = details.get(imdb, {})
        if not matches(item.get("genres") or d.get("genres") or [], mood, genres):
            continue
        if time is None or fits(item.get("runtime") or d.get("minutes"), time):
            n += 1
    return n


def relaxations(pool: list[dict], *, time: str, chosen: bool, mood: str | None, genres: set[str] | None,
                exclude: set[str] | frozenset[str], details: dict[str, dict] | None) -> list[dict]:
    """Nada cumple: qué filtro quitar (u otro tiempo) y con cuántas quedarías; los dos que más abren (como el iPhone). Solo lo
    que se puede contar con lo que ya hay: el tiempo y el ánimo (el tipo y «Qué tan buena» pedirían red nueva)."""
    out = []
    if chosen:
        for t in (*TIMES, "any"):
            if t != time:
                out.append({"what": "time", "value": t, "count": count_fitting(pool, time=None if t == "any" else t, mood=mood,
                                                                              genres=genres, exclude=exclude, details=details)})
    if mood:
        out.append({"what": "mood", "value": "", "count": count_fitting(pool, time=time if chosen else None, mood=None, genres=genres,
                                                                        exclude=exclude, details=details)})
    return sorted((r for r in out if r["count"] > 0), key=lambda r: -r["count"])[:2]


def pick(order: list[dict], *, time: str, mood: str | None = None, genres: set[str] | None = None,
         details: dict[str, dict] | None = None, count: int = TRIO,
         arrange: Callable[[list[dict]], list[dict]] | None = None, closest: bool = True) -> list[dict]:
    """De un revuelto ya hecho: las del ánimo que caben en el tiempo, reacomodadas por `arrange`, y si faltan, las más
    cercanas. `arrange` va DESPUÉS del tiempo (FR-5 A, 7 dic 2026, con el iPhone): antes iba sobre todo el revuelto y lo de
    fuera de tus plataformas sin duración (los Tops no la traen) siempre «cabía» y quedaba adelante de lo tuyo que no cabía,
    así que casi no bajaba. Igual en el iPhone (`plataformas-banda.json`, casos «decide-time»)."""
    details = details or {}
    fitting, near = [], []
    for item in order:
        d = details.get(item["meta_id"], {})
        if not matches(item.get("genres") or d.get("genres") or [], mood, genres or set()):
            continue
        (fitting if fits(item.get("runtime") or d.get("minutes"), time) else near).append(item)
    if time == "long":
        # LG-A (Fernando, 7 dic 2026): «Sin prisa» no filtra, pero lo más largo va primero (orden estable; sin duración, al
        # final). Las series cuentan por episodio. Antes de `arrange`, que solo baja lo de fuera de tus plataformas.
        fitting.sort(key=lambda i: -(i.get("runtime") or details.get(i["meta_id"], {}).get("minutes") or 0))
    picked = (arrange(fitting) if arrange else fitting)[:count]
    if not closest:  # DT-A (Fernando, 7 dic 2026, como el iPhone): elegiste el tiempo; lo que no cabe no se propone
        return picked
    # Las que no caben, de la más corta a la más larga (sin duración, al final): antes salían al azar y con «media hora»
    # aparecían películas de casi dos horas mientras el texto decía que cabían (regresión S2, 2026-10-30). También pasan por
    # `arrange` (con «Cualquier duración» la hora solo ordena y casi todo cae aquí); el orden por duración es estable.
    near = arrange(near) if arrange else near
    near.sort(key=lambda i: i.get("runtime") or details.get(i["meta_id"], {}).get("minutes") or 10_000)
    return (picked + near)[:count]



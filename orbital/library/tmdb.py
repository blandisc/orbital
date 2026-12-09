"""TMDB (themoviedb.org): lo más popular en cada plataforma de tu país y sinopsis en español.

  GET /watch/providers/{movie|tv}?watch_region=MX            -> plataformas (id, nombre, logo)
  GET /discover/{movie|tv}?with_watch_providers=…&watch_region=MX&sort_by=popularity.desc
  GET /{movie|tv}/{id}?append_to_response=external_ids       -> id de IMDb, duración, temporadas
  GET /find/{imdb}?external_source=imdb_id                   -> la ficha en español de algo de Trakt

Es «lo más popular disponible en Netflix» (popularidad de TMDB), no el Top 10 oficial de Netflix.
La clave puede ser la «API Key» (v3) o el «Read Access Token» (v4, empieza con eyJ).
"""

from __future__ import annotations

import logging
import re
from collections.abc import Callable
from datetime import date
from typing import NamedTuple
from urllib.parse import urlencode

from ..net import NET_FAILURES, http_json

log = logging.getLogger(__name__)

def _positive(value) -> int | None:
    """Un entero mayor que cero (lo demás de la API: None)."""
    return value if isinstance(value, int) and value > 0 else None


API = "https://api.themoviedb.org/3"
IMAGES = "https://image.tmdb.org/t/p"
# El fondo grande (la ficha, el destacado, «Para esta noche»): el original (TMDB no tiene w1920 para fondos; w1280 se veía
# blando en la tele de 1920). Orbital lo reduce al ancho en que se ve (`/api/img`, core/images.js · sized).
BACKDROP = "original"
KINDS = {"movie": "movie", "series": "tv"}
# Cómo se llama cada plataforma en TMDB (cambian de nombre: «HBO Max» → «Max» → «HBO Max»).
# Los estudios de «Estudios» (su id en TMDB), los mismos que el iPhone (Tmdb.studios).
STUDIOS = [(41077, "A24"), (3, "Pixar"), (10342, "Studio Ghibli"), (420, "Marvel Studios"), (1, "Lucasfilm"),
           (3172, "Blumhouse"), (521, "DreamWorks Animation"), (90733, "NEON")]


class Genre(NamedTuple):
    """Un género de «Lo mejor del género»: id de película y, si TMDB tiene un género de serie que corresponde, el de serie.

    Acción y aventura en series es uno solo (10759): lo usa Acción. Ciencia ficción y fantasía en series es uno (10765):
    lo usan las dos. Terror, romance, suspenso y aventura no tienen género de serie propio."""

    slug: str
    title: str
    movie: int
    tv: int | None


GENRES = (
    Genre("accion", "Acción", 28, 10759),
    Genre("aventura", "Aventura", 12, None),
    Genre("animacion", "Animación", 16, 16),
    Genre("comedia", "Comedia", 35, 35),
    Genre("crimen", "Crimen", 80, 80),
    Genre("documental", "Documental", 99, 99),
    Genre("drama", "Drama", 18, 18),
    Genre("familia", "Familia", 10751, 10751),
    Genre("fantasia", "Fantasía", 14, 10765),
    Genre("terror", "Terror", 27, None),
    Genre("misterio", "Misterio", 9648, 9648),
    Genre("romance", "Romance", 10749, None),
    Genre("ciencia-ficcion", "Ciencia ficción", 878, 10765),
    Genre("suspenso", "Suspenso", 53, None),
)
GENRE_BY_SLUG = {g.slug: g for g in GENRES}
# Primero con bastantes votos; si no llegan a 10, se baja el piso. Luego popularidad del año y, al final, el año anterior.
GENRE_VOTE_FLOORS = (150, 50)


class Season(NamedTuple):
    """Una temporada de «Temporadas». `queries` se resuelven en TMDB (/search/keyword); las fechas no se enciman
    (las mismas del boceto del iPhone) y Navidad cruza el año."""

    slug: str
    title: str
    queries: tuple[str, ...]
    start: tuple[int, int]  # mes, día
    end: tuple[int, int]
    blurb: str


SEASONS = (
    Season("halloween", "Halloween", ("halloween",), (9, 25), (10, 31), "Sustos, brujas y calabazas"),
    Season("muertos", "Día de Muertos", ("day of the dead", "dia de los muertos"), (11, 1), (11, 10),
           "Para recordar a los que se fueron"),
    Season("navidad", "Navidad", ("christmas",), (11, 25), (1, 6), "Para ver en familia"),
    Season("sanvalentin", "San Valentín", ("valentine's day",), (1, 25), (2, 14), "Para ver en pareja"),
    Season("verano", "Verano", ("summer",), (6, 1), (8, 31), "Sol, playa y vacaciones"),
)
SEASON_BY_SLUG = {s.slug: s for s in SEASONS}
SEASON_VOTE_FLOORS = (50, 10)


def _day_of_year(month: int, day: int) -> int:
    """Día del año en uno no bisiesto (el 29 de febrero cuenta como 28: ninguna temporada depende de él)."""
    before = (0, 31, 59, 90, 120, 151, 181, 212, 243, 273, 304, 334)
    return before[max(0, min(11, month - 1))] + min(day, 28 if month == 2 else 31)


def _in_season(start: tuple[int, int], end: tuple[int, int], day: tuple[int, int]) -> bool:
    if start <= end:
        return start <= day <= end
    return day >= start or day <= end  # cruza el año (Navidad)


def _days_until(start: tuple[int, int], day: tuple[int, int]) -> int:
    begin, today = _day_of_year(*start), _day_of_year(*day)
    return begin - today if begin >= today else begin + 365 - today


def ordered_seasons(today: date, seasons: tuple[Season, ...] = SEASONS) -> list[Season]:
    """La que va hoy primero (o, entre temporadas, la siguiente en llegar) y el resto en el orden en que llegan."""
    day = (today.month, today.day)
    ranked = sorted(enumerate(seasons), key=lambda pair: (
        0 if _in_season(pair[1].start, pair[1].end, day) else _days_until(pair[1].start, day), pair[0]))
    return [season for _, season in ranked]


def season_days(season: Season, today: date) -> int:
    """Cuántos días faltan para que empiece (0: ya va)."""
    day = (today.month, today.day)
    return 0 if _in_season(season.start, season.end, day) else _days_until(season.start, day)


def season_when(days: int) -> str:
    """Cuánto falta, como la línea de tiempo de «Próximas temporadas» del iPhone (SeasonTimelineStop): «ya es temporada»,
    «mañana», «en 24 días» o, desde 45 días, «en 4 meses»."""
    if days <= 0:
        return "Ya es temporada"
    if days <= 1:
        return "Mañana"
    if days < 45:
        return f"En {days} días"
    months = round(days / 30)
    return "En 1 mes" if months == 1 else f"En {months} meses"

PLATFORMS = {
    "netflix": ("Netflix", ("netflix",)),
    "disney": ("Disney+", ("disney plus", "disney+")),
    "hbo": ("HBO Max", ("hbo max", "max")),
    "paramount": ("Paramount+", ("paramount plus", "paramount+")),  # como el iPhone (alias por nombre, no ids fijos)
}


class TmdbError(Exception):
    pass


class TmdbKeyError(TmdbError):
    """TMDB no aceptó la clave (no es la red)."""


def image(path, size: str = "w500") -> str | None:
    return f"{IMAGES}/{size}{path}" if isinstance(path, str) and path.startswith("/") else None


def _textless(raw: dict, group: str) -> str | None:
    """La ruta de la imagen sin texto mejor votada de `images.<group>` (de `append_to_response=images`), o None."""
    rows = (raw.get("images") or {}).get(group) if isinstance(raw.get("images"), dict) else None
    rows = [r for r in rows or [] if isinstance(r, dict) and r.get("file_path") and r.get("iso_639_1") is None]
    best = max(rows, key=lambda r: (float(r.get("vote_average") or 0), int(r.get("vote_count") or 0)), default=None)
    return best["file_path"] if best else None


def local_logo(raw: dict, language: str) -> str | None:
    """El logo de TMDB en el idioma que se enseña (`images.logos` con `iso_639_1` igual), o uno sin texto (sin idioma), el
    mejor votado; None si no hay. Va en lugar del nombre en letra cuando el de metahub (en inglés) no dice tu nombre (7 dic
    2026: «El Señor de los Anillos», el anime). Como `Tmdb.localLogo` del iPhone."""
    base = str(language or "").split("-")[0].lower()
    rows = (raw.get("images") or {}).get("logos") if isinstance(raw.get("images"), dict) else None
    rows = [r for r in rows or [] if isinstance(r, dict) and str(r.get("file_path") or "").startswith("/")]
    for lang in (base, None):
        found = [r for r in rows if (str(r.get("iso_639_1")).lower() if r.get("iso_639_1") else None) == lang]
        if found:
            best = max(found, key=lambda r: (float(r.get("vote_average") or 0), int(r.get("vote_count") or 0)))
            return image(best["file_path"], "w500")
    return None


def _year(text) -> int | None:
    return int(text[:4]) if isinstance(text, str) and text[:4].isdigit() else None


def english_title(raw: dict) -> str | None:
    """El título original si está hecho en inglés (lo que dice el logo de metahub); None si es de otro idioma. Como
    `Tmdb.englishTitle` del iPhone."""
    if str(raw.get("original_language") or "").lower() != "en":
        return None
    return str(raw.get("original_title") or raw.get("original_name") or "").strip() or None


def movie_rows(rows) -> list[dict]:
    """Películas de TMDB (discover, créditos, colecciones, recomendaciones) → {tmdb_id, title, year, poster, backdrop,
    votes}, sin repetir y sin las que no tienen nombre ni año."""
    out, seen = [], set()
    for r in rows or []:
        if not isinstance(r, dict) or not isinstance(r.get("id"), int) or r["id"] in seen:
            continue
        title = str(r.get("title") or "").strip()
        year = _year(r.get("release_date"))
        if not title or not year:
            continue
        seen.add(r["id"])
        out.append({"tmdb_id": r["id"], "title": title, "year": year, "poster": image(r.get("poster_path"), "w342"),
                    "backdrop": image(r.get("backdrop_path"), BACKDROP), "votes": int(r.get("vote_count") or 0)})
    return out


def match_platforms(rows) -> dict[str, dict]:
    """De la lista de plataformas de TMDB: Netflix, Disney+ y HBO Max (por nombre exacto, sin acentos ni mayúsculas)."""
    found: dict[str, dict] = {}
    for row in rows if isinstance(rows, list) else []:
        if not isinstance(row, dict) or not isinstance(row.get("provider_id"), int):
            continue
        name = str(row.get("provider_name") or "").strip().lower()
        for brand, (_, names) in PLATFORMS.items():
            if brand not in found and name in names:
                found[brand] = {"id": row["provider_id"], "logo": image(row.get("logo_path"), "w154")}
    return found


MONTHS = ["enero", "febrero", "marzo", "abril", "mayo", "junio", "julio", "agosto", "septiembre", "octubre", "noviembre", "diciembre"]
ROLE_NAMES = {"Creator": "Creación", "Director": "Dirección", "Screenplay": "Guion", "Writer": "Guion", "Novel": "Novela"}

# Lo que hizo alguien en la filmografía de una persona: TMDB lo da en inglés aunque se le pida en español («Producer»,
# «Thanks», «Self»). Los cargos de siempre por su nombre; los demás, por su departamento.
CREW_JOBS = {
    **ROLE_NAMES, "Producer": "Producción", "Executive Producer": "Producción ejecutiva", "Co-Producer": "Coproducción",
    "Associate Producer": "Producción asociada", "Co-Executive Producer": "Coproducción ejecutiva",
    "Consulting Producer": "Producción consultora", "Creative Producer": "Producción creativa", "Story": "Historia",
    "Teleplay": "Guion", "Characters": "Personajes", "Author": "Autoría", "Editor": "Edición",
    "Director of Photography": "Fotografía", "Original Music Composer": "Música", "Music": "Música", "Casting": "Casting",
    "Production Design": "Diseño de producción", "Costume Design": "Vestuario", "Thanks": "Agradecimientos",
    "Second Unit Director": "Dirección de segunda unidad", "Assistant Director": "Asistencia de dirección",
    "Animation": "Animación", "Stunts": "Dobles de riesgo", "Visual Effects": "Efectos visuales", "Sound": "Sonido",
}
DEPARTMENTS = {
    "Production": "Producción", "Writing": "Guion", "Directing": "Dirección", "Editing": "Edición", "Camera": "Fotografía",
    "Sound": "Sonido", "Art": "Arte", "Costume & Make-Up": "Vestuario y maquillaje", "Visual Effects": "Efectos visuales",
    "Lighting": "Iluminación", "Crew": "Equipo", "Acting": "Actuación",
}
_SELF = {"self", "himself", "herself", "themselves", "themself", "yo mismo", "él mismo", "ella misma"}


def role_es(credit: dict, cast: bool) -> str | None:
    """El papel o el cargo de alguien en un título, en español: «Producción», «Agradecimientos», «Como sí mismo», «Bart (voz)»."""
    if cast:
        role = str(credit.get("character") or "").strip()
        if not role:
            return None
        bare = re.sub(r"\s*\((voice|uncredited|archive footage)\)", "", role, flags=re.I).strip()
        if bare.lower() in _SELF or bare.lower().startswith(("self ", "himself ", "herself ")):
            return "Como sí mismo"
        return (role.replace("(voice)", "(voz)").replace("(uncredited)", "(sin crédito)")
                .replace("(archive footage)", "(material de archivo)"))
    job = str(credit.get("job") or "").strip()
    return CREW_JOBS.get(job) or DEPARTMENTS.get(str(credit.get("department") or "")) or job or None


def born_text(birthday, deathday=None) -> str | None:
    """«12 de marzo de 1971» (y «† 2016» si murió); None si TMDB no lo sabe."""
    def day(value):
        m = re.fullmatch(r"(\d{4})-(\d{2})-(\d{2})", str(value or ""))
        return (int(m[1]), int(m[2]), int(m[3])) if m and 1 <= int(m[2]) <= 12 else None
    born = day(birthday)
    if not born:
        return None
    text = f"{born[2]} de {MONTHS[born[1] - 1]} de {born[0]}"
    died = day(deathday)
    return f"{text} · † {died[0]}" if died else text


def credit_people(raw: dict) -> list[dict]:
    """Las caras de la ficha (como el iPhone): quien la creó o dirigió y escribió (hasta 6), luego el reparto (hasta 20).
    Cada una: {id, name, role, photo}; el papel en español («Dirección») o el personaje."""
    credits = raw.get("credits") if isinstance(raw.get("credits"), dict) else {}
    people: list[dict] = []
    seen: set[int] = set()

    def add(c, role):
        if isinstance(c, dict) and isinstance(c.get("id"), int) and c.get("name") and c["id"] not in seen:
            seen.add(c["id"])
            people.append({"id": c["id"], "name": str(c["name"]).strip(), "role": role, "photo": image(c.get("profile_path"), "w185")})

    for c in raw.get("created_by") or []:
        add(c, ROLE_NAMES["Creator"])
    for job in ("Director", "Screenplay", "Writer", "Novel"):
        for c in credits.get("crew") or []:
            if isinstance(c, dict) and c.get("job") == job and len(people) < 6:
                add(c, ROLE_NAMES[job])
    for c in (credits.get("cast") or [])[:20]:
        add(c, str(c.get("character") or "").strip() if isinstance(c, dict) else "")
    return people


def pick_trailer(videos: list, language: str) -> str | None:
    """De los videos de TMDB, el de YouTube en `language`: el tráiler oficial y, si no hay, el avance."""
    mine = [v for v in videos if isinstance(v, dict) and v.get("site") == "YouTube" and v.get("key")
            and str(v.get("iso_639_1") or "").lower() == language]
    for wanted in ("Trailer", "Teaser"):
        hit = next((v for v in mine if v.get("type") == wanted), None)
        if hit:
            return str(hit["key"])
    return None


class Tmdb:
    def __init__(self, key: str, language: str | Callable[[], str] = "es-MX", timeout: float = 10) -> None:
        self.key = key
        self._language = language  # ID-A: «Títulos y sinopsis» de Ajustes › Idiomas (una función: se lee al pedir)
        self.timeout = timeout

    @property
    def language(self) -> str:
        return self._language() if callable(self._language) else self._language

    @language.setter
    def language(self, value: str | Callable[[], str]) -> None:
        self._language = value

    @property
    def configured(self) -> bool:
        return bool(self.key)

    def _get(self, path: str, **params):
        headers = {}
        if self.key.startswith("eyJ"):  # «Read Access Token» (v4)
            headers["Authorization"] = f"Bearer {self.key}"
        else:
            params["api_key"] = self.key
        params.setdefault("language", self.language)
        try:
            status, data = http_json(f"{API}{path}?{urlencode(params)}", headers=headers, timeout=self.timeout)
        except NET_FAILURES as exc:
            raise TmdbError(f"No pude conectar con TMDB: {exc}") from exc
        if status == 401:
            raise TmdbKeyError("TMDB no aceptó la clave. Revísala en Ajustes › Fuentes y claves.")
        if status != 200 or not isinstance(data, dict):
            raise TmdbError(f"TMDB respondió HTTP {status}")
        return data

    def platforms(self, region: str) -> dict[str, dict]:
        rows = []
        for kind in ("movie", "tv"):
            rows += self._get(f"/watch/providers/{kind}", watch_region=region).get("results") or []
        return match_platforms(rows)

    def discover(self, kind: str, provider_id: int, region: str) -> list[dict]:
        data = self._get(f"/discover/{KINDS[kind]}", with_watch_providers=provider_id, watch_region=region,
                         sort_by="popularity.desc", with_watch_monetization_types="flatrate", page=1)
        return [r for r in data.get("results") or [] if isinstance(r, dict) and isinstance(r.get("id"), int)]

    def fresh(self, kind: str, provider_id: int, region: str, today: str, since_series: str, since_movies: str) -> list[dict]:
        """Lo nuevo en una plataforma, con las reglas del iPhone: series con episodios en las dos últimas semanas; películas
        estrenadas en los últimos tres meses que ya están ahí (TMDB no dice cuándo llegó algo: esto es lo más cercano)."""
        dates = ({"air_date.gte": since_series, "air_date.lte": today} if kind == "series"
                 else {"primary_release_date.gte": since_movies, "primary_release_date.lte": today, "vote_count.gte": 10})
        data = self._get(f"/discover/{KINDS[kind]}", with_watch_providers=provider_id, watch_region=region,
                         with_watch_monetization_types="flatrate", sort_by="popularity.desc", page=1, **dates)
        return [r for r in data.get("results") or [] if isinstance(r, dict) and isinstance(r.get("id"), int)]

    def studio(self, company_id: int, kind: str = "movie") -> list[dict]:
        """Lo más popular de un estudio (A24, Pixar, Ghibli…), con al menos 50 votos, como el iPhone."""
        data = self._get(f"/discover/{KINDS[kind]}", with_companies=int(company_id), sort_by="popularity.desc",
                         **{"vote_count.gte": 50}, page=1)
        return [r for r in data.get("results") or [] if isinstance(r, dict) and isinstance(r.get("id"), int)]

    def discover_page(self, kind: str, **params) -> tuple[list[dict], int]:
        """Una página de /discover y cuántos hay en total (el filtro avanzado: «Ver 340 títulos»)."""
        data = self._get(f"/discover/{KINDS[kind]}", page=1, **params)
        rows = [r for r in data.get("results") or [] if isinstance(r, dict) and isinstance(r.get("id"), int)]
        total = data.get("total_results")
        return rows, total if isinstance(total, int) else len(rows)

    def _discover(self, kind: str, **params) -> list[dict]:
        data = self._get(f"/discover/{KINDS[kind]}", page=1, **params)
        return [r for r in data.get("results") or [] if isinstance(r, dict) and isinstance(r.get("id"), int)]

    def _genre_rows(self, movie_genre: int | None, tv_genre: int | None, year: int, sort: str, floor: int) -> list[dict]:
        """Películas y series de un género en un año, juntas, de mejor a peor según `sort`."""
        extra = {"sort_by": sort, **({"vote_count.gte": floor} if floor else {})}
        found: list[dict] = []
        # Nunca lo que aún no se estrena (como el iPhone y el filtro avanzado): con pocos votos, el paso por popularidad traía
        # los estrenos de diciembre que todavía no salen.
        today = date.today().isoformat()
        if movie_genre:
            for row in self._discover("movie", with_genres=int(movie_genre), primary_release_year=int(year),
                                      **{"primary_release_date.lte": today}, **extra):
                found.append({"kind": "movie", "id": row["id"], "vote_average": float(row.get("vote_average") or 0),
                              "popularity": float(row.get("popularity") or 0)})
        if tv_genre:
            for row in self._discover("series", with_genres=int(tv_genre), first_air_date_year=int(year),
                                      **{"first_air_date.lte": today}, **extra):
                found.append({"kind": "series", "id": row["id"], "vote_average": float(row.get("vote_average") or 0),
                              "popularity": float(row.get("popularity") or 0)})
        seen: set[tuple[str, int]] = set()
        out = []
        for row in found:
            key = (row["kind"], row["id"])
            if key not in seen:
                seen.add(key)
                out.append(row)
        if sort.startswith("vote"):
            out.sort(key=lambda r: (-r["vote_average"], -r["popularity"], r["kind"], r["id"]))
        else:
            out.sort(key=lambda r: (-r["popularity"], -r["vote_average"], r["kind"], r["id"]))
        return out

    def genre_top(self, movie_genre: int | None, tv_genre: int | None, year: int) -> dict:
        """El Top del género en `year`. {rows, year, basis}: basis es votes, popular, previous o previous-popular.

        Pide nota con un piso de votos; si no hay 10, baja el piso, luego lo más popular de ese año y, al final, el año
        anterior. `year` del resultado es el año de verdad (puede ser el anterior)."""
        for floor in GENRE_VOTE_FLOORS:
            rows = self._genre_rows(movie_genre, tv_genre, year, "vote_average.desc", floor)
            if len(rows) >= 10:
                return {"rows": rows[:20], "year": year, "basis": "votes"}
        rows = self._genre_rows(movie_genre, tv_genre, year, "popularity.desc", 0)
        if len(rows) >= 10:
            return {"rows": rows[:20], "year": year, "basis": "popular"}
        previous = year - 1
        rows = self._genre_rows(movie_genre, tv_genre, previous, "vote_average.desc", GENRE_VOTE_FLOORS[-1])
        if len(rows) >= 10:
            return {"rows": rows[:20], "year": previous, "basis": "previous"}
        rows = self._genre_rows(movie_genre, tv_genre, previous, "popularity.desc", 0)
        return {"rows": rows[:20], "year": previous, "basis": "previous-popular"}

    def keyword_id(self, queries: tuple[str, ...]) -> int | None:
        """El id de una palabra clave de TMDB. Se busca en inglés (los nombres canónicos están en inglés) y gana el
        nombre exacto; si no hay, el primer resultado. None si ninguna consulta trae nada."""
        for query in queries:
            data = self._get("/search/keyword", query=query, language="en-US")
            results = [r for r in data.get("results") or [] if isinstance(r, dict) and isinstance(r.get("id"), int) and r.get("name")]
            exact = [r for r in results if str(r["name"]).casefold() == query.casefold()]
            pick = (exact or results or [None])[0]
            if pick:
                return int(pick["id"])
        return None

    def season_titles(self, keyword_id: int) -> list[dict]:
        """Películas y series con esa palabra clave, lo más popular primero (es-MX: lo pone `_get`). Si con el piso de
        votos no hay 10, lo baja y al final quita el piso."""
        floors = (*SEASON_VOTE_FLOORS, 0)
        rows: list[dict] = []
        for floor in floors:
            extra = {"with_keywords": int(keyword_id), "sort_by": "popularity.desc", **({"vote_count.gte": floor} if floor else {})}
            found = []
            for kind in ("movie", "series"):
                released = {"primary_release_date.lte" if kind == "movie" else "first_air_date.lte": date.today().isoformat()}
                for row in self._discover(kind, **extra, **released):  # nunca lo que aún no se estrena
                    found.append({"kind": kind, "id": row["id"], "vote_average": float(row.get("vote_average") or 0),
                                  "popularity": float(row.get("popularity") or 0)})
            seen: set[tuple[str, int]] = set()
            rows = []
            for row in found:
                key = (row["kind"], row["id"])
                if key not in seen:
                    seen.add(key)
                    rows.append(row)
            rows.sort(key=lambda r: (-r["popularity"], -r["vote_average"], r["kind"], r["id"]))
            if len(rows) >= 10 or floor == 0:
                return rows[:20]
        return rows[:20]

    def company_logo(self, company_id: int) -> str | None:
        """El logo de un estudio (PNG transparente de TMDB), para Películas y series › Estudios."""
        raw = self._get(f"/company/{int(company_id)}")
        return image(raw.get("logo_path"), "w300") if isinstance(raw, dict) else None

    def details(self, kind: str, tmdb_id: int) -> dict:
        """Lo que hace falta para la ficha, en español; con su id de IMDb (None si TMDB no lo tiene). El fondo, el mejor sin
        texto (TMDB marca sin idioma los que no traen el título impreso; encima ya va el logo), pedido en la misma consulta;
        si no hay, el de siempre."""
        # Las imágenes en tu idioma y las sin texto: el fondo usa las sin texto; el logo, el de tu idioma (o sin texto).
        language = self.language
        raw = self._get(f"/{KINDS[kind]}/{int(tmdb_id)}", append_to_response="external_ids,images",
                        include_image_language=f"{language.split('-')[0].lower()},null")
        external = raw.get("external_ids") if isinstance(raw.get("external_ids"), dict) else {}
        imdb = raw.get("imdb_id") or external.get("imdb_id")
        return {
            "kind": kind, "tmdb_id": raw.get("id"),
            "imdb": imdb if isinstance(imdb, str) and imdb.startswith("tt") else None,
            "title": str(raw.get("title") or raw.get("name") or "").strip(),
            # Su nombre en inglés si está hecho en inglés: lo que dice el logo de metahub (`title` ya viene en español).
            "english_title": english_title(raw),
            # Su logo en tu idioma (o sin texto): va cuando el de metahub, en inglés, no dice el nombre que se enseña.
            "local_logo": local_logo(raw, language),
            "year": _year(raw.get("release_date") or raw.get("first_air_date")),
            "overview": str(raw.get("overview") or "").strip(),
            # En una serie, lo que dura el capítulo (TMDB casi nunca llena `episode_run_time`: el último capítulo lo dice).
            "runtime": _positive(raw.get("runtime")) if kind != "series" else _positive(
                next(iter(raw.get("episode_run_time") or []), None) or (raw.get("last_episode_to_air") or {}).get("runtime")),
            "seasons": raw.get("number_of_seasons") if isinstance(raw.get("number_of_seasons"), int) else None,
            "episodes": raw.get("number_of_episodes") if isinstance(raw.get("number_of_episodes"), int) else None,
            "poster": image(raw.get("poster_path")), "backdrop": image(_textless(raw, "backdrops") or raw.get("backdrop_path"), BACKDROP),
            # La calificación de TMDB (0–10), para la ficha («TMDB 84 %», como el iPhone); None sin votos.
            "rating": round(float(raw["vote_average"]), 1) if isinstance(raw.get("vote_average"), (int, float))
            and raw.get("vote_average") and (raw.get("vote_count") or 0) > 0 else None,
        }

    def extras(self, kind: str, tmdb_id: int, region: str = "MX") -> dict:
        """Lo de la ficha del iPhone que Cinemeta no trae: la frase de la película, la clasificación (la de México y la de
        EE. UU., crudas: `certification.resolve` elige) y quién la hizo («Creada por» en series; «Dirección» y «Guion» en películas)."""
        extra = "credits,content_ratings" if kind == "series" else "credits,release_dates"
        raw = self._get(f"/{KINDS[kind]}/{int(tmdb_id)}", append_to_response=extra)
        crew = (raw.get("credits") or {}).get("crew") or [] if isinstance(raw.get("credits"), dict) else []
        names = lambda jobs: list(dict.fromkeys(p.get("name") for p in crew if isinstance(p, dict) and p.get("job") in jobs and p.get("name")))  # noqa: E731
        creators = [c.get("name") for c in raw.get("created_by") or [] if isinstance(c, dict) and c.get("name")]
        cast = [c.get("name") for c in ((raw.get("credits") or {}).get("cast") or [])[:3] if isinstance(c, dict) and c.get("name")]
        people = credit_people(raw)
        # La clasificación cruda de México y de EE. UU. (las únicas dos que se usan): cuál se muestra lo decide el idioma
        # de las fichas en `certification.resolve` (design/clasificaciones.json), después de la caché.
        ratings: dict[str, str | None] = {"MX": None, "US": None}
        if kind == "series":
            rows = (raw.get("content_ratings") or {}).get("results") or []
            by = {r.get("iso_3166_1"): r.get("rating") for r in rows if isinstance(r, dict) and r.get("rating")}
            ratings = {country: by.get(country) for country in ratings}
        else:
            rows = (raw.get("release_dates") or {}).get("results") or []
            for country in ratings:
                hit = next((r for r in rows if isinstance(r, dict) and r.get("iso_3166_1") == country), None)
                ratings[country] = next((d.get("certification") for d in (hit or {}).get("release_dates") or [] if d.get("certification")), None)
        # «Los datos de la ficha», como el iPhone: el estreno (o el primer episodio), los idiomas, el estudio (o la cadena) y
        # la saga a la que pertenece una película.
        companies = raw.get("networks") if kind == "series" else raw.get("production_companies")
        studios = list(dict.fromkeys(str(c["name"]).strip() for c in companies or [] if isinstance(c, dict) and c.get("name")))[:3]
        spoken = raw.get("spoken_languages") or []
        languages = [s.get("iso_639_1") for s in spoken if isinstance(s, dict) and s.get("iso_639_1")] or \
            [code for code in raw.get("languages") or [] if isinstance(code, str)]
        saga = raw.get("belongs_to_collection")
        return {"tagline": str(raw.get("tagline") or "").strip() or None, "ratings": ratings,
                "directors": creators or names({"Director"}), "writers": [] if kind == "series" else names({"Screenplay", "Writer"}),
                "cast": cast, "people": people,
                "release": str(raw.get("first_air_date" if kind == "series" else "release_date") or "")[:10] or None,
                "languages": list(dict.fromkeys(languages))[:4], "studios": studios,
                "collection": {"id": saga["id"], "name": str(saga.get("name") or "").strip()}
                if isinstance(saga, dict) and isinstance(saga.get("id"), int) else None}

    def trailer(self, kind: str, tmdb_id: int, language: str) -> str | None:
        """El tráiler de YouTube en tu idioma (`language`: «es»), o None si TMDB no tiene uno en él. Primero el oficial
        («Trailer»), luego el avance («Teaser»), aunque TMDB mande antes otro (como `Tmdb.parseExtras` del iPhone)."""
        lang = str(language or "").split("-")[0].lower()
        if not lang:
            return None
        raw = self._get(f"/{KINDS[kind]}/{int(tmdb_id)}/videos", language=lang, include_video_language=lang)
        return pick_trailer(raw.get("results") or [], lang)

    def collection_parts(self, collection_id: int) -> list[dict]:
        """Las películas de una saga, en el orden en que salieron: [{kind, id}] (las que aún no tienen fecha, al final)."""
        raw = self._get(f"/collection/{int(collection_id)}")
        parts = [p for p in raw.get("parts") or [] if isinstance(p, dict) and isinstance(p.get("id"), int)]
        parts.sort(key=lambda p: str(p.get("release_date") or "9999"))
        return [{"kind": "movie", "id": p["id"], "release": str(p.get("release_date") or "")[:10] or None} for p in parts]

    def upcoming(self, region: str) -> list[dict]:
        """Los estrenos de cine de tu país (EN5 «Llega pronto», como `Tmdb.upcomingMovies` del iPhone): {tmdb_id, title,
        release, poster, backdrop}, en el orden de TMDB."""
        raw = self._get("/movie/upcoming", region=region, page=1)
        out = []
        for row in raw.get("results") or []:
            if not isinstance(row, dict) or not isinstance(row.get("id"), int):
                continue
            title = str(row.get("title") or row.get("name") or "").strip()
            release = str(row.get("release_date") or "")[:10]
            if title and release:
                out.append({"tmdb_id": row["id"], "title": title, "release": release,
                            "poster": image(row.get("poster_path"), "w342"), "backdrop": image(row.get("backdrop_path"), BACKDROP)})
        return out

    def person(self, person_id: int) -> dict:
        """Una persona (al elegir su cara en la ficha), como el iPhone: foto, de dónde es, su biografía (en español; si
        TMDB no la tiene, en inglés) y lo que ha hecho, lo más conocido primero, sin repetir y solo con póster."""
        raw = self._get(f"/person/{int(person_id)}", append_to_response="combined_credits")
        bio = str(raw.get("biography") or "").strip()
        if not bio:
            bio = str(self._get(f"/person/{int(person_id)}", language="en-US").get("biography") or "").strip()
        credits = raw.get("combined_credits") if isinstance(raw.get("combined_credits"), dict) else {}
        rows = [(c, role_es(c, True)) for c in credits.get("cast") or [] if isinstance(c, dict)]
        rows += [(c, role_es(c, False)) for c in credits.get("crew") or [] if isinstance(c, dict)]
        rows.sort(key=lambda pair: -float(pair[0].get("popularity") or 0))
        found, seen = [], set()
        for c, role in rows:
            kind = {"movie": "movie", "tv": "series"}.get(str(c.get("media_type")))
            name = str(c.get("title") or c.get("name") or "").strip()
            poster = image(c.get("poster_path"), "w342")
            if not kind or not name or not poster or not isinstance(c.get("id"), int) or (kind, c["id"]) in seen:
                continue
            seen.add((kind, c["id"]))
            found.append({"tmdb_id": c["id"], "kind": kind, "title": name, "poster": poster,
                          "year": _year(c.get("release_date") or c.get("first_air_date")),
                          "role": str(role or "").strip() or None})
        return {"id": raw.get("id"), "name": str(raw.get("name") or "").strip(), "photo": image(raw.get("profile_path"), "h632"),
                "biography": bio, "born": born_text(raw.get("birthday"), raw.get("deathday")),
                "place": str(raw.get("place_of_birth") or "").strip() or None, "credits": found[:40]}

    def collection_of(self, imdb: str) -> dict | None:
        """La saga de una película («Dune: colección»): {id, name}; None si no es de ninguna."""
        found = self.find_id(imdb, "movie")
        if not found:
            return None
        part = self._get(f"/movie/{int(found)}").get("belongs_to_collection")
        if not isinstance(part, dict) or not isinstance(part.get("id"), int):
            return None
        return {"id": part["id"], "name": str(part.get("name") or "").strip()}

    # --- los momentos del Inicio (MO-A dinámico): películas sueltas con su arte, sin pedir su ficha una por una ---------
    def company_movies(self, company_id: int, pages: int = 3) -> list[dict]:
        """Las películas de un estudio, las más votadas primero (hasta `pages` páginas de 20; ya estrenadas)."""
        rows: list[dict] = []
        for page in range(1, pages + 1):
            data = self._get("/discover/movie", with_companies=int(company_id), sort_by="vote_count.desc", page=page,
                             **{"vote_count.gte": 30, "primary_release_date.lte": date.today().isoformat()})
            found = data.get("results") or []
            rows += found
            if page >= int(data.get("total_pages") or 1) or not found:
                break
        return movie_rows(rows)

    def genre_movies(self, genre_id: int, first_year: int, last_year: int) -> list[dict]:
        """Las más votadas de un género entre dos años (una página de 20)."""
        data = self._get("/discover/movie", with_genres=int(genre_id), sort_by="vote_count.desc", page=1,
                         **{"vote_count.gte": 200, "primary_release_date.gte": f"{int(first_year)}-01-01",
                            "primary_release_date.lte": min(f"{int(last_year)}-12-31", date.today().isoformat())})
        return movie_rows(data.get("results") or [])

    def movie_links(self, tmdb_id: int) -> dict:
        """De una película que viste: quién la dirigió y de qué colección es. {directors: [{id, name}], collection}."""
        raw = self._get(f"/movie/{int(tmdb_id)}", append_to_response="credits")
        crew = (raw.get("credits") or {}).get("crew") if isinstance(raw.get("credits"), dict) else None
        directors = [{"id": c["id"], "name": str(c.get("name") or "").strip()} for c in crew or []
                     if isinstance(c, dict) and c.get("job") == "Director" and isinstance(c.get("id"), int) and c.get("name")]
        part = raw.get("belongs_to_collection")
        collection = ({"id": part["id"], "name": str(part.get("name") or "").strip()}
                      if isinstance(part, dict) and isinstance(part.get("id"), int) else None)
        return {"directors": directors, "collection": collection}

    def director_movies(self, person_id: int) -> list[dict]:
        """Las películas que dirigió una persona (ya estrenadas)."""
        raw = self._get(f"/person/{int(person_id)}/movie_credits")
        today = date.today().isoformat()
        return movie_rows([c for c in raw.get("crew") or [] if isinstance(c, dict) and c.get("job") == "Director"
                           and str(c.get("release_date") or "9999") <= today])

    def collection_movies(self, collection_id: int) -> list[dict]:
        """Las películas de una colección (ya estrenadas), con su arte."""
        raw = self._get(f"/collection/{int(collection_id)}")
        today = date.today().isoformat()
        return movie_rows([p for p in raw.get("parts") or [] if isinstance(p, dict) and str(p.get("release_date") or "9999") <= today])

    def recommended_movies(self, tmdb_id: int) -> list[dict]:
        """Lo que TMDB recomienda para quien vio esa película (una página)."""
        return movie_rows(self._get(f"/movie/{int(tmdb_id)}/recommendations", page=1).get("results") or [])

    def imdb_of(self, kind: str, tmdb_id: int) -> str | None:
        """El IMDb de un título de TMDB (para abrir su ficha desde la filmografía de una persona)."""
        raw = self._get(f"/{KINDS[kind]}/{int(tmdb_id)}/external_ids")
        imdb = raw.get("imdb_id")
        return imdb if isinstance(imdb, str) and imdb.startswith("tt") else None

    def images(self, kind: str, tmdb_id: int, limit: int = 18) -> dict[str, list[str]]:
        """Los pósters y fondos de un título (para «Cambiar el arte»). Pósters: primero en español, luego inglés y sin texto.
        Fondos: primero los sin texto (TMDB los marca sin idioma): las apps ya ponen el logo encima y un fondo con el título
        impreso lo repetía."""
        raw = self._get(f"/{KINDS[kind]}/{int(tmdb_id)}/images", include_image_language="es,en,null", language="es")

        def pick(rows, size, order):
            rows = [r for r in rows or [] if isinstance(r, dict) and r.get("file_path")]
            rows.sort(key=lambda r: (order.get(r.get("iso_639_1"), 3), -float(r.get("vote_average") or 0)))
            return [url for r in rows[:limit] if (url := image(r["file_path"], size))]

        return {"posters": pick(raw.get("posters"), "w500", {"es": 0, "en": 1, None: 2}),
                "backgrounds": pick(raw.get("backdrops"), BACKDROP, {None: 0, "es": 1, "en": 2})}

    def original(self, imdb: str, kind: str) -> dict:
        """El idioma original de un título y sus nombres, para saber en qué idioma viene una fuente que no lo dice:
        {"original": "en" | "ja" | "es-ES" | "es-419"…, "titles": [...]}. El español, con su país (Roma es mexicana;
        La casa de papel, española)."""
        data = self._get(f"/find/{imdb}", external_source="imdb_id")
        rows = data.get("movie_results" if kind == "movie" else "tv_results") or []
        row = rows[0] if isinstance(rows, list) and rows and isinstance(rows[0], dict) else {}
        lang = str(row.get("original_language") or "").lower()
        titles = [str(row.get(k) or "").strip() for k in ("title", "original_title", "name", "original_name")]
        if lang == "es":
            countries = row.get("origin_country") or []
            if not countries and kind == "movie" and _positive(row.get("id")):
                countries = self._get(f"/movie/{int(row['id'])}").get("origin_country") or []
            countries = [c for c in countries if isinstance(c, str)]
            lang = "es-ES" if countries[:1] == ["ES"] else "es-419" if countries else "es"
        lang = {"xx": "", "cn": "zh"}.get(lang, lang)  # «xx»: sin idioma (mudas, música); «cn»: cantonés
        return {"original": lang or None, "titles": list(dict.fromkeys(t for t in titles if t))}

    def poster(self, imdb: str) -> str | None:
        """El póster de un título de IMDb (película o serie), None si TMDB no lo tiene. El de metahub a veces es de otro
        título (Fernando, 8 nov: «Star Wars: Clone Wars» de 2003 salía con el de un programa coreano)."""
        data = self._get(f"/find/{imdb}", external_source="imdb_id")
        for group in ("tv_results", "movie_results"):
            rows = data.get(group) or []
            if isinstance(rows, list) and rows and isinstance(rows[0], dict) and (url := image(rows[0].get("poster_path"))):
                return url
        return None

    def find_id(self, imdb: str, kind: str) -> int | None:
        """El id de TMDB de un título de IMDb (None si TMDB no lo tiene)."""
        data = self._get(f"/find/{imdb}", external_source="imdb_id")
        rows = data.get("movie_results" if kind == "movie" else "tv_results") or []
        first = rows[0] if isinstance(rows, list) and rows and isinstance(rows[0], dict) else None
        return _positive(first.get("id")) if first else None

    def translation(self, kind: str, tmdb_id: int, language: str, episodes: bool = False) -> dict:
        """Título, sinopsis, géneros y (en series) los episodios en ese idioma: {(temporada, episodio): {…}}."""
        raw = self._get(f"/{KINDS[kind]}/{int(tmdb_id)}", language=language)
        # Una película en el idioma de la app: su título original (TMDB no la traduce a su propio idioma y con es-MX daba el
        # inglés: «Even the Wind Is Afraid» en vez de «El viento tiene miedo»).
        native = str(raw.get("original_language") or "").lower() == language.split("-")[0].lower()
        title = raw.get("original_title") or raw.get("original_name") if native else None
        found = {"title": str(title or raw.get("title") or raw.get("name") or "").strip(), "native": native,
                 "overview": str(raw.get("overview") or "").strip(),
                 "genres": [g["name"] for g in raw.get("genres") or [] if isinstance(g, dict) and isinstance(g.get("name"), str)][:3],
                 "episodes": {}}
        numbers = [s.get("season_number") for s in raw.get("seasons") or [] if isinstance(s, dict)]
        numbers = [n for n in numbers if isinstance(n, int) and n >= 0]
        for start in range(0, len(numbers) if episodes and kind == "series" else 0, 20):  # TMDB: 20 por consulta
            batch = numbers[start:start + 20]
            data = self._get(f"/tv/{int(tmdb_id)}", language=language,
                             append_to_response=",".join(f"season/{n}" for n in batch))
            for n in batch:
                season = data.get(f"season/{n}") if isinstance(data.get(f"season/{n}"), dict) else {}
                for ep in season.get("episodes") or []:
                    if isinstance(ep, dict) and isinstance(ep.get("episode_number"), int):
                        found["episodes"][(n, ep["episode_number"])] = {
                            "name": str(ep.get("name") or "").strip(), "overview": str(ep.get("overview") or "").strip()}
        return found

    def search(self, kind: str, title: str, year: int | None = None) -> dict | None:
        """Busca un título por nombre (y año, si se tiene) y devuelve su ficha completa, con su id de
        IMDb. Para charts.py: ahí solo hay título, no id de TMDB."""
        params: dict[str, object] = {"query": title}
        if year:
            params["year" if kind == "movie" else "first_air_date_year"] = year
        data = self._get(f"/search/{KINDS[kind]}", **params)
        results = [r for r in data.get("results") or [] if isinstance(r, dict) and isinstance(r.get("id"), int)]
        return self.details(kind, results[0]["id"]) if results else None

    def stats(self, imdb: str, kind: str) -> dict | None:
        """La calificación y los votos de TMDB de un título de IMDb ({average, votes}; None si TMDB no lo tiene): lo que
        decide «Qué tan conocida» en Decide por mí, como el iPhone."""
        data = self._get(f"/find/{imdb}", external_source="imdb_id")
        rows = data.get("movie_results" if kind == "movie" else "tv_results") or []
        first = rows[0] if isinstance(rows, list) and rows and isinstance(rows[0], dict) else None
        if not first:
            return None
        average, votes = first.get("vote_average"), first.get("vote_count")
        return {"average": float(average) if isinstance(average, (int, float)) else None,
                "votes": int(votes) if isinstance(votes, int) else None}

    def find(self, imdb: str, kind: str) -> dict | None:
        """La ficha en español de un título de IMDb (lo de Trakt llega con sinopsis en inglés)."""
        data = self._get(f"/find/{imdb}", external_source="imdb_id")
        rows = data.get("movie_results" if kind == "movie" else "tv_results") or []
        first = rows[0] if rows and isinstance(rows[0], dict) and isinstance(rows[0].get("id"), int) else None
        return self.details(kind, first["id"]) if first else None

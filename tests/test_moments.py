"""Los momentos del Inicio que arma la TV (MO-A dinámico, 7 dic 2026): qué arma con TMDB y Trakt, sus nombres y cómo entran a
ME-A (`entries.moment`, GET /api/foryou/moment). La rotación (`rotation.pick_moment`) y el filtro y los títulos
(`motor.moment_fits`, `moment_items`) van en la batería común, tests/fixtures/motor/momento.json (tests/test_rotation.py)."""

from __future__ import annotations

from datetime import date, datetime

from test_foryou import make_foryou  # noqa: F401  (fixture)

from orbital.foryou import entries, moments, motor, rotation
from orbital.foryou.impressions import Impressions

T0 = 1_765_000_000.0
MX = -6 * 3600.0


def row(n: int, year: int, votes: int = 500, art: bool = True) -> dict:
    return {"tmdb_id": n, "title": f"Película {n}", "year": year, "votes": votes,
            "poster": f"https://image.tmdb.org/t/p/w342/p{n}.jpg" if art else None,
            "backdrop": f"https://image.tmdb.org/t/p/original/b{n}.jpg" if art else None}


class FakeTmdb:
    configured = True

    def __init__(self, fail: bool = False) -> None:
        self.fail = fail
        self.calls: list[str] = []

    def _call(self, what: str) -> None:
        self.calls.append(what)
        if self.fail:
            from orbital.library.tmdb import TmdbError
            raise TmdbError("sin red")

    def company_movies(self, company_id, pages=3):
        self._call(f"company:{company_id}")
        if company_id == 3:  # Pixar: 7 en los dos mil, 3 en los noventa
            return [row(300 + n, 2001 + n) for n in range(7)] + [row(390 + n, 1995 + n) for n in range(3)]
        return []

    def movie_links(self, tmdb_id):
        self._call(f"links:{tmdb_id}")
        return {"directors": [{"id": 525, "name": "Christopher Nolan"}] if tmdb_id < 4 else [],
                "collection": {"id": 10, "name": "James Bond - Colección"} if tmdb_id == 5 else None}

    def director_movies(self, person_id):
        self._call(f"director:{person_id}")
        return [row(500 + n, 1998 + 2 * n) for n in range(10)]

    def collection_movies(self, collection_id):
        self._call(f"collection:{collection_id}")
        return [row(5, 1962)] + [row(600 + n, 1963 + n) for n in range(9)]

    def genre_movies(self, genre_id, first, last):
        self._call(f"genre:{genre_id}:{first}")
        return [row(700 + n, first + n) for n in range(8)]

    def recommended_movies(self, tmdb_id):
        self._call(f"recs:{tmdb_id}")
        return [row(800 + n, 2010 + n) for n in range(8)]

    def imdb_of(self, kind, tmdb_id):
        return f"tt{1000000 + tmdb_id}"


class FakeTrakt:
    linked = True

    def __init__(self, history):
        self.history = history

    def watched_movies_full(self):
        return self.history


def history() -> list[dict]:
    now = datetime.now().timestamp()
    rows = [{"imdb": f"tt{1000000 + n}", "tmdb": n, "title": f"Vista {n}", "year": 1995, "genres": ["science-fiction"],
             "last": now - n * 86400} for n in range(1, 6)]
    rows.append({"imdb": "tt2000000", "tmdb": 900, "title": "Interstellar", "year": 2014, "genres": ["drama"],
                 "last": datetime(date.today().year - 5, date.today().month, min(date.today().day, 28)).timestamp()})
    return rows


def test_names_read_well_and_say_nothing_twice():
    assert moments.collection_name("James Bond - Colección") == "James Bond"
    assert moments.collection_name("Colección Harry Potter") == "Harry Potter"
    assert moments.collection_name("Toy Story: colección") == "Toy Story"
    assert moments.collection_name("Shrek (Colección)") == "Shrek"
    assert moments.collection_name("Minions  - Colección") == "Minions"
    assert moments.collection_name("Road House (Remake) Collection") == "Road House (Remake)"
    assert moments.studio_names("Pixar", 1990, 2026) == ("Una década", "Los clásicos de Pixar")
    assert moments.studio_names("Pixar", 2000, 2026) == ("Una década", "Lo mejor de Pixar")
    assert moments.studio_names("A24", 2010, 2026) == ("Una década", "Lo mejor de A24")
    assert moments.span([1999, 1989, 1995]) == "1989–1999" and moments.span([2001, 2001]) == "2001"


def test_build_makes_the_candidates_without_hand_written_lists(make_foryou):  # noqa: F811
    fy = make_foryou(trakt_keys=False)
    fy.tmdb, fy.trakt = FakeTmdb(), FakeTrakt(history())
    built = moments.build(fy)["moments"]
    by_id = {m["id"]: m for m in built}
    # Estudio × década: los dos mil de Pixar alcanzan (7 con arte); los noventa (3), no.
    assert "studio-3-2000" in by_id and "studio-3-1990" not in by_id
    assert (by_id["studio-3-2000"]["eyebrow"], by_id["studio-3-2000"]["title"]) == ("Una década", "Lo mejor de Pixar")
    # «Porque te gustó X · Más de <director>» (el `director` de ME-A: el que más se repite, X la más reciente suya), tu
    # colección (no es una saga a medias: le faltan 9) y el género × década que más ves.
    assert (by_id["director"]["eyebrow"], by_id["director"]["title"]) == ("Porque te gustó Vista 1", "Más de Christopher Nolan")
    assert (by_id["collection-10"]["eyebrow"], by_id["collection-10"]["title"]) == ("Viste 1 de 10", "La colección de James Bond")
    assert (by_id["genre-878-1990"]["eyebrow"], by_id["genre-878-1990"]["title"]) == ("Lo que más ves", "Ciencia ficción")
    # «Hace 5 años, por estas fechas»: lo que va con lo que viste esta semana hace cinco años.
    assert (by_id["ago-900"]["eyebrow"], by_id["ago-900"]["title"]) == ("Hace 5 años, por estas fechas", "Si te gustó Interstellar")
    # Cada título con su IMDb, su póster y su fondo.
    assert all(t["imdb"].startswith("tt") and t["image"] and t["hero"] for m in built for t in m["titles"])


def test_a_saga_half_watched_is_not_a_moment(make_foryou):  # noqa: F811
    """A la que le faltan 1 o 2 ya es «Para terminar la saga»: no sale también como momento."""
    fy = make_foryou(trakt_keys=False)
    tmdb = FakeTmdb()
    tmdb.collection_movies = lambda cid: [row(5, 1962)] + [row(600 + n, 1963 + n) for n in range(2)]
    fy.tmdb, fy.trakt = tmdb, FakeTrakt(history())
    assert not [m for m in moments.build(fy)["moments"] if m["id"].startswith("collection-")]


def test_without_network_nothing_is_kept_and_the_moment_is_the_table_one(make_foryou):  # noqa: F811
    fy = make_foryou(trakt_keys=False)
    fy.tmdb = FakeTmdb(fail=True)
    moments.refresh(fy)
    assert fy.cache.peek(moments.KEY) is None
    fy.impressions = Impressions(clock=lambda: T0, utc_offset=lambda t: MX)
    assert moments.turn_moments(fy, motor.turn_of(T0, MX), set()) == {}


def test_a_game_open_never_builds_them(make_foryou):  # noqa: F811
    fy = make_foryou(trakt_keys=False)
    fy.tmdb = FakeTmdb()
    moments.refresh(fy, busy=lambda: True)
    moments.refresh_later(fy, busy=lambda: True)
    assert fy.tmdb.calls == []


def test_they_enter_me_a_as_more_moments_of_the_table(make_foryou):  # noqa: F811
    """GET /api/foryou/moment (entries.moment): los que la TV armó y alcanzan son candidatos de `rotation.pick_moment`, en la
    forma de ME-A ({id, eyebrow, heading, titles: [[imdb, nombre, año]]}), sin lo visto y por año; lo que salió en el turno
    anterior no repite."""
    fy = make_foryou(trakt_keys=False)
    fy.tmdb, fy.trakt = FakeTmdb(), FakeTrakt(history())
    fy.impressions = Impressions(clock=lambda: T0, utc_offset=lambda t: MX)
    fy.cache.put(moments.KEY, moments.build(fy))
    turn = {**motor.turn_of(T0, MX), "previous_start": motor.turn_of(motor.turn_of(T0, MX)["start"] - 1, MX)["start"]}
    built = moments.turn_moments(fy, turn, {"tt1000500", "tt1000501"})  # dos de Nolan ya vistas
    assert {"studio-3-2000", "director", "collection-10", "genre-878-1990", "ago-900"} <= set(built)
    nolan = built["director"]
    assert set(nolan) == {"id", "eyebrow", "heading", "titles"} and nolan["heading"] == "Más de Christopher Nolan"
    years = [t[2] for t in nolan["titles"]]
    assert years == sorted(years) and not {"tt1000500", "tt1000501"} & {t[0] for t in nolan["titles"]}
    fy.trakt.linked = False  # entries.moment: sin Trakt no pide lo visto (aquí, nada de red)
    found = entries.moment(fy, turn)
    candidates = rotation.eligible_moments(director=True, turn=turn, extra=[i for i in moments.turn_moments(fy, turn, set())
                                                                             if i != "director"])
    assert found["id"] == rotation.pick_moment(candidates, turn["number"], turn["start"], turn["previous_start"])
    # Se mostró en el turno anterior: este turno sale otro.
    fy.impressions.note({"moment": [f"momento:{found['id']}"]}, at=turn["start"] - 60)
    assert entries.moment(fy, turn)["id"] != found["id"]


def test_moment_posters_are_warmed_behind_like_the_mosaic():
    """Fer, 8 dic 2026: los pósters de los momentos (Amblin, Disney…) quedan bajados antes de verlos, con la misma dirección que
    pide la interfaz, sin repetir y con tope."""
    data = {"moments": [{"titles": [{"imdb": f"tt{i}"} for i in range(30)]}, {"titles": [{"imdb": "tt1"}, {"imdb": "tt99"}]}]}
    found = moments.warm_items(data)
    ids = [i["meta_id"] for i in found]
    assert ids == [f"tt{i}" for i in range(moments.WARM_PER_MOMENT)] + ["tt99"]
    assert found[0]["image"] == "https://images.metahub.space/poster/medium/tt0/img"  # entradas.js · momentItems

    class Fake:
        asked: list = []

        def prefetch_art(self, items, limit):
            self.asked = items
            return len(items)

    fake = Fake()
    assert moments.warm_posters(fake, data) == len(found) and fake.asked == found


def test_each_row_warms_its_first_posters(monkeypatch):
    """Fer, 8 dic 2026: los pósters de cualquier fila se bajan y reducen al ancho de la tarjeta antes de llegar a la pantalla."""
    from orbital import remote_art
    from orbital.foryou.base import POSTER_CARD_PX
    from orbital.foryou.titles import _Titles

    asked = []
    monkeypatch.setattr(remote_art, "sized", lambda url, width: asked.append((url, width)) or "ok")

    class Fake:
        def poster_source(self, url):
            return url

    urls = ["https://images.metahub.space/poster/medium/tt1/img", "https://ejemplo.invalido/x.jpg"]
    assert _Titles._warm_posters(Fake(), urls) == 1  # solo lo de un sitio permitido
    assert asked == [(urls[0], POSTER_CARD_PX)]

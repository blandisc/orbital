"""Las entradas con datos nuevos (EN5 «Llega pronto» y EN6 «Para terminar la saga»), con un doble de la fachada ForYou."""

from __future__ import annotations

from datetime import date, timedelta
from types import SimpleNamespace

from orbital.foryou import entries
from orbital.foryou.impressions import Impressions
from orbital.foryou.shelves import coming_item


class State:
    def __init__(self) -> None:
        self.data: dict = {}

    def settings(self) -> dict:
        return dict(self.data)

    def set_setting(self, key, value) -> None:
        if value is None:
            self.data.pop(key, None)
        else:
            self.data[key] = value


class Cache:
    def get(self, key, ttl, load, stale=False):
        return load()


def movie(tmdb_id, imdb, title, year, runtime=120):
    return {"kind": "movie", "tmdb_id": tmdb_id, "imdb": imdb, "title": title, "year": year, "runtime": runtime,
            "poster": f"p{tmdb_id}", "backdrop": f"b{tmdb_id}"}


class Tmdb:
    configured = True

    def __init__(self, upcoming=(), sagas=None, parts=None, films=None) -> None:
        self._upcoming, self.sagas, self.parts, self.films = list(upcoming), sagas or {}, parts or {}, films or {}

    def upcoming(self, region):
        return self._upcoming

    def collection_of(self, imdb):
        return self.sagas.get(imdb)

    def collection_parts(self, saga_id):
        return self.parts[saga_id]

    def details(self, kind, tmdb_id):
        return self.films[tmdb_id]

    def imdb_of(self, kind, tmdb_id):
        return {3: "tt0000003"}.get(tmdb_id)


def fake(tmdb, recent=(), watched=(), linked=True):
    return SimpleNamespace(tmdb=tmdb, cache=Cache(), region="MX", services=SimpleNamespace(state=State()),
                           trakt=SimpleNamespace(linked=linked), _recent_seeds=lambda: list(recent), watched_ids=lambda: list(watched))


TODAY = date(2026, 12, 3)


def test_coming_soon_keeps_what_has_not_come_out_nearest_first_with_days_and_reminders():
    f = fake(Tmdb(upcoming=[
        {"tmdb_id": 2, "title": "Lejana", "release": "2027-01-20", "poster": "p2", "backdrop": None},
        {"tmdb_id": 1, "title": "Ya salió", "release": "2026-12-03", "poster": "p1", "backdrop": None},
        {"tmdb_id": 3, "title": "Pronto", "release": "2026-12-05", "poster": "p3", "backdrop": "b3"},
    ]))
    entries.remind(f, 3, "Pronto", "2026-12-05", True)
    items = entries.coming_soon(f, TODAY)["items"]
    assert [(i["title"], i["days"], i["reminded"]) for i in items] == [("Pronto", 2, True), ("Lejana", 48, False)]
    # EN5 (3 dic 2026): con su IMDb, A abre su ficha; sin él, nada que abrir.
    assert [i["imdb"] for i in items] == ["tt0000003", None]


def test_coming_soon_without_tmdb_is_empty():
    tmdb = Tmdb()
    tmdb.configured = False
    assert entries.coming_soon(fake(tmdb), TODAY) == {"items": []}


def test_a_reminder_is_told_once_on_its_day_and_forgotten_after():
    f = fake(Tmdb())
    entries.remind(f, 7, "Dune 3", "2026-12-03", True)
    entries.remind(f, 8, "Vieja", "2026-12-01", True)
    assert [r["title"] for r in entries.remind_due(f, TODAY)] == ["Dune 3"]
    assert entries.remind_due(f, TODAY) == []  # ya se dijo
    assert [r["tmdb_id"] for r in f.services.state.data[entries.REMINDERS]] == [7]  # la que ya pasó se olvidó
    entries.remind(f, 7, "Dune 3", "2026-12-03", False)
    assert entries.REMINDERS not in f.services.state.data


def test_coming_item_is_a_card_that_does_not_open_a_title():
    item = coming_item({"tmdb_id": 5, "title": "X", "release": "2026-12-10", "poster": "p", "backdrop": "b", "days": 7, "reminded": False})
    assert item["key"] == "coming:5" and "meta_id" not in item and item["days"] == 7


SAGA = {"id": 10, "name": "Dune: colección"}


def saga_tmdb(released=("2021-09-15", "2024-02-28", "2026-11-18")):
    films = {1: movie(1, "tt1", "Dune", 2021, 155), 2: movie(2, "tt2", "Dune: Parte dos", 2024, 166), 3: movie(3, "tt3", "Dune: Mesías", 2026, 150)}
    parts = [{"kind": "movie", "id": i + 1, "release": r} for i, r in enumerate(released)]
    return Tmdb(sagas={"tt1": SAGA}, parts={10: parts}, films=films)


def test_saga_shows_the_next_one_when_one_or_two_are_missing():
    out = entries.saga(fake(saga_tmdb(), recent=[{"kind": "movie", "imdb": "tt1", "title": "Dune"}]), TODAY)
    assert out is not None
    assert (out["name"], out["seen"], out["total"]) == ("Dune: colección", 1, 3)
    assert out["next"]["imdb"] == "tt2" and out["next"]["runtime"] == 166
    assert [p["seen"] for p in out["parts"]] == [True, False, False]


def test_saga_skips_one_that_is_complete_or_has_nothing_seen():
    done = fake(saga_tmdb(), recent=[{"kind": "movie", "imdb": "tt1", "title": "Dune"}], watched=["tt2", "tt3"])
    assert entries.saga(done, TODAY) is None
    assert entries.saga(fake(saga_tmdb(), recent=[{"kind": "series", "imdb": "tt1", "title": "Dune"}]), TODAY) is None


def test_saga_counts_only_what_is_already_released():
    later = saga_tmdb(released=("2021-09-15", "2024-02-28", "2027-12-18"))
    out = entries.saga(fake(later, recent=[{"kind": "movie", "imdb": "tt1", "title": "Dune"}]), TODAY)
    assert out is not None
    assert out["total"] == 2 and out["next"]["imdb"] == "tt2"


def test_saga_needs_what_you_watched():
    assert entries.saga(fake(saga_tmdb(), recent=[]), TODAY) is None


def test_band_takes_any_started_saga_and_prefers_another_than_home():
    """EN8 (BA-T2, VS-A): la banda cuenta por saga y acepta una a la que le falten varias."""
    tmdb = saga_tmdb()
    f = fake(tmdb, recent=[{"kind": "movie", "imdb": "tt1", "title": "Dune"}])
    band = entries.saga(f, TODAY, missing=None)
    assert band is not None and band["seen"] == 1
    assert entries.saga(f, TODAY, missing=None, skip=10) is None  # la única es la del Inicio
    assert entries.saga(f, TODAY, missing=(5,)) is None



def test_coming_item_with_imdb_opens_its_title():
    item = coming_item({"tmdb_id": 5, "title": "X", "release": "2026-12-10", "poster": "p", "backdrop": "b", "days": 7,
                        "reminded": False, "imdb": "tt1"})
    assert item["meta_id"] == "tt1"


class Peek:
    """Una caché de la que solo se lee lo que ya hay (`peek`)."""

    def __init__(self, data: dict) -> None:
        self.data = data

    def peek(self, key):
        return self.data.get(key)


class Tonight:
    """La fachada que necesita «Para esta noche»: sus listas, el mosaico, el turno, lo que ya viste y las impresiones."""

    def __init__(self, lists: dict, mosaic=(), watched=(), turn: int = 60000, away=(), cache=None) -> None:
        self.cache, self.region = cache or Peek({}), "MX"
        self.lists, self._mosaic, self._watched, self._away = lists, list(mosaic), set(watched), set(away)
        self.impressions = Impressions()
        self._turn = {"number": turn, "start": 0.0, "day": turn // 3, "slot": "noche"}

    def list_items(self, list_id, kind=None):
        return list(self.lists.get((list_id, kind), []))

    def mosaic(self):
        return list(self._mosaic)

    def turn(self):
        return self._turn

    def _watched_known(self, raw=None):
        return self._watched

    def platforms_away(self):
        return self._away


def trend(n, kind="movie", genres=("drama",), runtime=120):
    return {"key": f"video:tt{kind}{n}", "meta_id": f"tt{9000 + n}{'1' if kind == 'series' else '0'}", "kind": kind,
            "title": f"T{n}", "hero": f"h{n}", "genres": list(genres), "runtime": runtime}


def keys(items):
    return [i["key"] for i in items]


def test_tonight_skips_what_other_rows_show_and_changes_mood_by_turn():
    """EN8 (PV-A) con el motor fresco (FR-3 B): sin lo que ya sale en otra fila, el ánimo del turno (nunca el mismo que el turno
    anterior si hay otro), siempre llena."""
    comedies = [trend(i, genres=("Comedy",)) for i in range(5)]
    horror = [trend(10 + i, genres=("Horror",)) for i in range(5)]
    shown = trend(99, genres=("Comedy",))
    f = Tonight({("trend", "movie"): [shown, *comedies, *horror]}, mosaic=[shown])
    out = entries.tonight(f)
    assert out["mood"]["id"] in ("laugh", "scare")
    mine = comedies if out["mood"]["id"] == "laugh" else horror
    assert sorted(keys(out["items"])) == sorted(keys(mine))
    assert shown not in out["items"] and len(out["items"]) == entries.BAND_COUNT
    after = entries.tonight(Tonight(f.lists, mosaic=[shown], turn=60001))
    assert after["mood"]["id"] != out["mood"]["id"]  # el turno siguiente, el otro ánimo


def test_tonight_lowers_what_is_only_outside_your_platforms_and_keeps_the_mood():
    """FR-5 A en la banda (como el iPhone): lo de fuera de tus plataformas baja antes de cortar a cinco (a lo más uno de cada
    tres lugares), sin cambiar el ánimo; sin plataformas, la banda de siempre."""
    comedies = [trend(i, genres=("Comedy",)) for i in range(8)]
    horror = [trend(10 + i, genres=("Horror",)) for i in range(5)]
    lists = {("trend", "movie"): [*comedies, *horror]}
    before = entries.tonight(Tonight(lists))
    mine = comedies if before["mood"]["id"] == "laugh" else horror
    away = {x["meta_id"] for x in before["items"][:3]}
    after = entries.tonight(Tonight(lists, away=away))
    assert after["mood"] == before["mood"]  # el ánimo no mira plataformas
    assert len(after["items"]) == entries.BAND_COUNT and {x["key"] for x in after["items"]} <= {x["key"] for x in mine}
    assert sum(1 for x in after["items"] if x["meta_id"] in away) < 3
    assert entries.tonight(Tonight(lists, away=set())) == before


def test_tonight_is_always_full_and_moodless_when_none_has_enough():
    items = [trend(i) for i in range(3)]
    f = Tonight({("trend", "movie"): items, ("recs", "movie"): items[:2]})
    out = entries.tonight(f)
    assert out["mood"] is None
    assert keys(out["items"])[0] == items[2]["key"] and sorted(keys(out["items"])[1:]) == sorted(keys(items[:2]))  # lo repetido, al final


def test_tonight_respects_decide_skip_in_journey_and_fallback():
    rows = [dict(trend(n), image="i", year=2001) for n in range(4)]
    for count in (4, 3):
        f = Tonight({("trend", "movie"): rows[:count]})
        state = SimpleNamespace(dismissed=set, skipped=lambda seconds: {rows[0]["meta_id"]})
        f.services = SimpleNamespace(state=state)
        assert set(keys(entries.tonight(f)["items"])) == set(keys(rows[1:count]))


def test_tonight_leaves_out_what_you_watched():
    """FR-6 A (Fernando, 6 dic 2026): lo que ya viste no sale en la banda."""
    items = [trend(i) for i in range(6)]
    out = entries.tonight(Tonight({("trend", "movie"): items}, watched=[items[0]["meta_id"], items[3]["meta_id"]]))
    assert items[0]["key"] not in keys(out["items"]) and items[3]["key"] not in keys(out["items"])
    assert len(out["items"]) == 4


def test_tonight_rotates_inside_the_mood_with_what_was_shown():
    """La banda no toma siempre los primeros cinco: lo que se te mostró el turno anterior pasa atrás (cansancio)."""
    comedies = [trend(i, genres=("Comedy",)) for i in range(10)]
    f = Tonight({("trend", "movie"): comedies})
    first = entries.tonight(f)
    f.impressions.ids = {i["meta_id"]: [1.0, 1.0, 1, 0, 0] for i in first["items"]}
    f._turn = {**f._turn, "number": f._turn["number"] + 1, "start": 3600.0}
    second = entries.tonight(f)
    assert not set(keys(first["items"])) & set(keys(second["items"]))


def test_a_mood_never_carries_filler():
    """4 dic 2026: con tres de miedo, «De miedo» salía con una comedia navideña de relleno. Ahora un ánimo sale solo con cinco
    de los suyos (los repetidos de otra fila cuentan, al final); si no, no hay ánimo y la banda es «Lo que todos están viendo»."""
    horror = [trend(i, genres=("Horror",)) for i in range(3)]
    other = [trend(10 + i, genres=("Comedy", "Family")) for i in range(1)] + [trend(20 + i) for i in range(3)]
    out = entries.tonight(Tonight({("trend", "movie"): [*horror, *other]}))
    assert out["mood"] is None and len(out["items"]) == entries.BAND_COUNT
    seen_elsewhere = [trend(30 + i, genres=("Horror",)) for i in range(2)]
    f = Tonight({("trend", "movie"): [*horror, *other, *seen_elsewhere], ("recs", "movie"): seen_elsewhere})
    out = entries.tonight(f)
    assert out["mood"]["label"] == "De miedo"
    assert sorted(keys(out["items"])[:3]) == sorted(keys(horror)) and sorted(keys(out["items"])[3:]) == sorted(keys(seen_elsewhere))


def test_short_mood_is_movies_under_ninety_minutes():
    shorts = [trend(i, runtime=85) for i in range(5)] + [trend(9, kind="series", runtime=30)]
    out = entries.tonight(Tonight({("trend", "movie"): shorts}))
    assert out["mood"]["label"] == "Cortas, de menos de hora y media"


def test_what_is_not_out_yet_only_goes_in_coming_soon():
    """Fer, 8 dic 2026: Endgame (vuelve a cines, está en «Llega pronto») salía en «Para esta noche». Lo que no ha salido
    (en los próximos estrenos o con fecha después de hoy) solo va en «Llega pronto»."""
    items = [trend(i) for i in range(7)]
    future = {**items[1], "released": "2999-01-01"}
    cache = Peek({"tmdb:upcoming:MX": [{"tmdb_id": 299534, "release": "2999-01-01"}],
                  "tmdb:imdb:movie:299534": items[0]["meta_id"]})
    out = entries.tonight(Tonight({("trend", "movie"): [items[0], future, *items[2:]]}, cache=cache))
    assert items[0]["key"] not in keys(out["items"]) and future["key"] not in keys(out["items"])
    assert len(out["items"]) == entries.BAND_COUNT


def test_saga_tires_after_days_on_screen_and_comes_back_after_a_rest():
    """Fer, 8 dic 2026 («ya van varios días con la entrada de Beetlejuice»): la saga cuya siguiente lleva 3 días en pantalla
    sin abrirse deja su lugar; regresa tras 7 días sin salir; si la abriste, se queda."""
    day = 86400.0
    clock = {"now": 100 * day}
    f = fake(saga_tmdb(), recent=[{"kind": "movie", "imdb": "tt1", "title": "Dune"}])
    f.impressions = Impressions(clock=lambda: clock["now"])
    f.impressions.note({"saga": ["tt2"]}, at=96 * day)
    f.impressions.note({"saga": ["tt2"]}, at=99.5 * day)
    assert entries.saga(f, TODAY) is None  # cansada: la fila no sale (no hay otra saga empezada)
    clock["now"] = 107 * day
    assert entries.saga(f, TODAY)["next"]["imdb"] == "tt2"  # descansó: regresa
    clock["now"] = 100 * day
    f.impressions.note(opened=["tt2"], at=99.6 * day)
    assert entries.saga(f, TODAY)["next"]["imdb"] == "tt2"  # la abriste: se queda


def test_saga_waits_for_the_release_day_not_the_year():
    """11 dic 2026: la que falta y sale en unos días (este mismo año) aún no es «la que sigue»; va en «Llega pronto»."""
    soon = saga_tmdb(released=("2021-09-15", "2024-02-28", str(TODAY + timedelta(days=7))))
    out = entries.saga(fake(soon, recent=[{"kind": "movie", "imdb": "tt1", "title": "Dune"}], watched=["tt2"]), TODAY)
    assert out is None  # vistas 1 y 2; la 3 no ha salido: no falta ninguna estrenada


def test_saga_back_from_rest_lasts_its_days_again():
    """11 dic 2026: la saga que regresa tras descansar vuelve a durar sus días (la racha empieza otra vez)."""
    day = 86400.0
    clock = {"now": 100 * day}
    f = fake(saga_tmdb(), recent=[{"kind": "movie", "imdb": "tt1", "title": "Dune"}])
    f.impressions = Impressions(clock=lambda: clock["now"])
    f.impressions.note({"saga": ["tt2"]}, at=96 * day)
    f.impressions.note({"saga": ["tt2"]}, at=99.5 * day)
    clock["now"] = 107 * day
    f.impressions.note({"saga": ["tt2"]})  # regresó y salió
    clock["now"] = 107.4 * day
    assert entries.saga(f, TODAY)["next"]["imdb"] == "tt2"  # el turno siguiente sigue ahí

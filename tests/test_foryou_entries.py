"""Las entradas con datos nuevos (EN5 «Llega pronto» y EN6 «Para terminar la saga»), con un doble de la fachada ForYou."""

from __future__ import annotations

from datetime import date
from types import SimpleNamespace

from orbital.foryou import entries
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


def saga_tmdb(released=("2021-09-15", "2024-02-28", "2026-12-18")):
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

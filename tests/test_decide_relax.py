"""«Decide por mí» sin nada que quepa (DF, Fernando, 7 dic 2026, como `DecideModel.relaxations` del iPhone) y la duración de
una serie (un episodio, nunca toda)."""

from orbital import decide
from orbital.library import cinemeta


def _pool():
    long_movies = [{"meta_id": f"tt{n}", "kind": "movie", "runtime": 120, "genres": ["Drama"]} for n in range(5)]
    hour = [{"meta_id": f"tt1{n}", "kind": "movie", "runtime": 70, "genres": ["Comedy"]} for n in range(3)]
    return long_movies + hour


def test_nothing_fits_offers_the_two_relaxations_that_open_the_most():
    pool = _pool()
    assert decide.pick(pool, time="short", closest=False) == []
    got = decide.relaxations(pool, time="short", chosen=True, mood=None, genres=None, exclude=set(), details={})
    assert got == [{"what": "time", "value": "long", "count": 8}, {"what": "time", "value": "any", "count": 8}]
    # Con ánimo: quitarlo también cuenta (con el mismo tiempo).
    got = decide.relaxations(pool, time="hour", chosen=True, mood="intense", genres=None, exclude=set(), details={})
    assert got == [{"what": "mood", "value": "", "count": 3}]  # ni drama ni comedia son «Intenso»: solo quitarlo abre
    assert all(r["count"] > 0 for r in got) and len(got) <= 2


def test_relaxations_only_count_what_is_not_excluded():
    pool = _pool()
    got = decide.relaxations(pool, time="short", chosen=True, mood=None, genres=None, exclude={"tt0", "tt1"}, details={})
    assert got[0]["count"] == 6


def test_a_series_says_what_one_episode_lasts():
    six = [{"season": 1, "episode": e} for e in range(1, 7)] + [{"season": 0, "episode": 1}]
    assert decide.episode_minutes("327 min", six) == 54  # «Orgullo y prejuicio»
    assert decide.episode_minutes("400 min", []) is None  # no se sabe entre cuántos
    assert decide.episode_minutes("45 min", six) == 45
    assert decide.episode_minutes("2h 49min", [], series=False) == 169
    meta = {"type": "series", "runtime": "327 min", "videos": six}
    assert cinemeta.describe_meta(meta)["runtime"] == "54 min"
    assert cinemeta.describe_meta({"type": "series", "runtime": "400 min"})["runtime"] == ""
    assert cinemeta.describe_meta({"type": "movie", "runtime": "169 min"})["runtime"] == "169 min"

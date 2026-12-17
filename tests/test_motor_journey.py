from pathlib import Path

from orbital.foryou import journey
from orbital.shared import design_file


def item(imdb, year=2000, kind="movie"):
    return dict(meta_id=imdb, kind=kind, title=imdb, year=year, hero="h", image="i")


def test_iphone_and_tv_share_the_same_editorial_evidence():
    phone = Path(__file__).resolve().parents[1] / "ios/App/Resources/caminos.json"
    assert phone.read_bytes() == design_file("caminos.json").read_bytes()
    assert len({t["id"] for t in journey.labels()}) == len(journey.labels())
    assert all(t["es"] and t["en"] for t in journey.labels())


def test_editorial_choice_and_branches_are_evidence_based():
    rows = [item("tt2543164"), item("tt0118884"), item("tt6803046"), item("tt5753856", kind="series")]
    args = dict(turn=4, blocked=set(), preferred={"tt2543164"}, avoid=set(), fatigue={}, ranked={"tt0118884"}, limit=5)
    got = journey.program(rows, **args)
    assert got and got["mood"]["id"] == "Señales"
    assert got["items"] == [rows[0], rows[2], rows[1]]
    assert journey.program(list(reversed(rows)), **args) == got
    paths = journey.routes(rows, 4, {})["tt2543164"]
    assert len({p["why"] for p in paths}) == len({p["id"] for p in paths}) == 2
    assert all(p["id"] != "tt2543164" for p in paths)


def test_routes_respect_not_today_for_origins_and_destinations():
    rows = [item("tt2543164"), item("tt0118884"), item("tt6803046")]
    paths = journey.routes(rows, 4, {}, blocked={"video:tt0118884"})
    assert "tt0118884" not in paths
    assert [p["id"] for p in paths["tt2543164"]] == ["tt6803046"]


def test_no_padding_with_watched_games_future_or_repeats():
    rows = [item("tt1"), item("tt1"), item("tt2"), item("tt3", year=2999), item("tt4", kind="game"), item("tt5")]
    pool, _, _ = journey.catalog(rows, {"video:tt2"})
    assert set(pool) == {"tt1", "tt5"}
    assert not journey.program(rows, turn=3, blocked={"video:tt2"}, preferred=set(), avoid=set(), fatigue={}, ranked=set(), limit=5)

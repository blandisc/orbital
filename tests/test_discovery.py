"""X1: mismo contrato de selección que MotorDiscoveryTests.swift."""
import json
from itertools import product
from pathlib import Path

from test_foryou import make_foryou  # noqa: F401

from orbital.foryou import discovery, home, motor, rotation

DATA = json.loads((Path(__file__).parent / "fixtures/motor/caminos.json").read_text(encoding="utf-8"))


def test_shared_routes():
    for case in DATA["cases"]:
        query = {"turn": 1, "topics": DATA["topics"], **case["input"]}
        for items in (DATA["items"], reversed(DATA["items"])):
            got = discovery.discover(items, **query)
            assert [[c.imdb, c.topic or ""] for c in got] == case["expected"], case["name"]


def test_all_two_topic_assignments():
    # Oráculo independiente: toda combinación de dos temas repartidos sobre tres destinos.
    items = [{"key": f"tt{i}", "kind": "movie"} for i in range(3)]
    for rows in product([[], ["a"], ["b"], ["a", "b"]], repeat=3):
        topics = {item["key"]: row for item, row in zip(items, rows, strict=True)}
        topics["tt9"] = ["a", "b"]
        got = discovery.discover(items, topics, turn=1, anchor="tt9")
        pair = any("a" in a and "b" in b and i != j for i, a in enumerate(rows) for j, b in enumerate(rows))
        assert len(got) == (2 if pair else int(any(rows)))
        assert len({c.imdb for c in got}) == len({c.topic for c in got}) == len(got)
        assert all(c.topic in topics[c.imdb] for c in got)


def test_conflicts_and_unknown_evidence():
    rows = [{"key": "tt1", "runtime": t, "kind": "movie"} for t in (80, 120)]
    assert not discovery.discover(rows, {}, turn=0, max_minutes=90)
    assert not discovery.discover([*rows, {"key": "tt1", "kind": "series"}], {}, turn=0)
    assert not discovery.discover([{"key": "tt1", "meta_id": "tt2", "kind": "movie"}], {}, turn=0)
    assert not discovery.discover(rows, {}, turn=0, provider="net", confirmed={"tt1": "netflix"})


def test_aliases_are_removed_before_limits():
    keys = ["video:tt1", "movie:tt1", "tt2"]
    assert rotation.explore_picks([("first", keys)], [], 1, {"tt2": 2}) == [["video:tt1", "tt2"]]
    batches = [{"items": [{"key": k} for k in keys]}]
    result = motor.arrange_mosaic(batches, [], turn=1, fatigue={"tt2": 2}, per_source=2)
    assert [x["key"] for x in result] == ["video:tt1", "tt2"]


def test_discovery_cannot_bypass_top_limit():
    rows = [{"key": f"video:tt{n}"} for n in range(192)]
    batches = [{"items": rows[n:n+16], "top": n < 64} for n in range(0, len(rows), 16)]
    out = motor.arrange_mosaic(batches, [], turn=1, fatigue={}, discovery=rows[:64])
    assert len({motor.title_id(i) for i in out}) == len(out) == 96
    assert sum(i in rows[:64] for i in out) == 28


def test_preview_uses_the_filtered_mosaic(make_foryou):  # noqa: F811
    fy = make_foryou(trakt_keys=False)
    rows = [{"key": f"video:tt{i}", "meta_id": f"tt{i}", "kind": "movie", "title": str(i)} for i in range(1, 6)]
    fy.cache.put(home.MOSAIC_KEY, {"batches": [{"source": "recs", "items": rows, "top": False}],
                                   "games": [], "watched": ["tt2"]})
    before = fy.mosaic()
    choices = fy.discovery_choices(DATA["topics"], anchor="tt0", exclude=("video:tt4",))
    assert {c.imdb for c in choices} == {"tt1", "tt3"}
    assert fy.mosaic() == before


def test_pilot_routes_only_use_shared_topics_and_can_end():
    rows = json.loads((Path(__file__).parent / "fixtures/motor/recorrido-piloto.json").read_text(encoding="utf-8"))
    topics = {item["key"]: item["topics"] for item in rows}
    kinds = {item["key"]: item["kind"] for item in rows}
    for origin, tags in topics.items():
        for kind in (None, "movie", "series"):
            for turn in (1, 2, 3):
                choices = discovery.discover(rows, topics, turn=turn, kind=kind, anchor=origin)
                assert len(choices) == 2 if kind is None else len(choices) <= 2
                for choice in choices:
                    assert choice.topic in tags and choice.topic in topics[choice.imdb]
                    assert choice.imdb != origin and (kind is None or kinds[choice.imdb] == kind)
    assert not discovery.discover(rows, topics, turn=1, anchor=rows[0]["key"], exclude=topics)


def test_collection_context_uses_real_awards_and_filtered_candidates(make_foryou):  # noqa: F811
    fy = make_foryou(trakt_keys=False)
    rows = [{"key": f"video:{i}", "kind": "movie", "title": i} for i in ("tt28607951", "tt2543164", "tt30144839")]
    fy.cache.put(home.MOSAIC_KEY, {"batches": [{"source": "recs", "items": rows, "top": False}],
                                   "games": [], "watched": ["tt30144839"]})
    lists = {"canon:test": ["tt15398776", "tt2543164", "tt28607951:1:2", "tt9999"]}
    choices = fy.collection_choices("tt15398776", "award:oscar", lists)
    assert [(c.imdb, c.topic) for c in choices] == [("tt28607951", "award:oscar"), ("tt2543164", "canon:test")]
    assert fy.collection_choices("tt15398776", "canon:test", lists) == choices[::-1]
    assert "tt28607951:1:2" not in discovery.collection_topics(lists)

"""Descubre y los momentos del Inicio (LR-A, ME-A, 7 dic 2026) con la batería común del motor (`tests/fixtures/motor/
descubre.json` y `momento.json`): la misma que corre el iPhone (MotorFixtureTests en OrbitalCore). Lo esperado se llena con
ORBITAL_UPDATE_MOTOR=1 (las entradas, `python scripts/motor_fixtures.py`)."""

from __future__ import annotations

import json
import os
from pathlib import Path

from orbital.foryou import motor, rotation, weekly

FIXTURES = Path(__file__).parent / "fixtures" / "motor"
UPDATE = os.environ.get("ORBITAL_UPDATE_MOTOR") == "1"
TABLE = Path(__file__).parents[1] / "listas" / "explorar.json"


def _load(name: str) -> dict:
    return json.loads((FIXTURES / f"{name}.json").read_text(encoding="utf-8"))


def _save(name: str, data: dict) -> None:
    (FIXTURES / f"{name}.json").write_text(json.dumps(data, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")


def _lists(i: dict):
    t = i["turn"]
    return rotation.pick_lists(i["ids"], t["number"], t["start"], t["previous_start"], i.get("records"))


def _moment(i: dict):
    fn = i.get("fn", "pick_moment")
    if fn == "director_of":
        return rotation.director_of(i["watched"])
    if fn == "decade_of":
        d = rotation.decade_of(i["birth_year"])
        return None if d is None else {"decade": d, "label": rotation.decade_label(d)}
    if fn == "sunday_afternoon":
        return rotation.sunday_afternoon(i["turn"])
    if fn == "eligible_moments":
        return rotation.eligible_moments(director=i["director"], sight_sound_left=i["sight_sound_left"], decade=i["decade"],
                                         cahiers=i["cahiers"], turn=i["turn"], extra=i.get("extra") or ())
    if fn == "moment_fits":  # MO-A dinámico: los momentos que arma la TV
        return motor.moment_fits(i["titles"], i["watched"])
    if fn == "moment_items":
        fatigue = motor.fatigue_map(i["impressions"], i["turn"]["start"])
        return [t["imdb"] for t in motor.moment_items(i["titles"], i["watched"], i["turn"]["number"], fatigue)]
    t = i["turn"]
    return rotation.pick_moment(i["candidates"], t["number"], t["start"], t["previous_start"], i.get("records"))


def _check(name: str, run) -> None:
    data = _load(name)
    for case in data["cases"]:
        got = run(case["input"])
        if UPDATE:
            case["expected"] = got
        else:
            assert got == case["expected"], case["name"]
    if UPDATE:
        _save(name, data)


def test_discover_fixture():
    _check("descubre", _lists)


def test_moment_fixture():
    _check("momento", _moment)


def test_discover_never_repeats_the_previous_turn_and_all_pass():
    ids = [f"l{n}" for n in range(8)]
    seen = set()
    for turn in range(62000, 62400):
        now, before = rotation.turn_slice(ids, turn, 2), rotation.turn_slice(ids, turn - 1, 2)
        assert len(now) == 2 and not set(now) & set(before)
        seen |= set(now)
    assert seen == set(ids)
    for turn in range(62000, 62100):
        assert rotation.pick_lists(ids, turn, 0, 0) == rotation.turn_slice(ids, turn, 2)


def test_moment_never_repeats_the_previous_turn():
    ids = ["a", "b", "c", "d"]
    for turn in range(62000, 62300):
        assert rotation.pick_moment(ids, turn, 0, 0) != rotation.pick_moment(ids, turn - 1, 0, 0)


def test_the_table_names_lr_and_ln():
    """LN-A: cada lista que rota lleva su porqué (`eyebrow`), qué es (`title`) y su fuente (`source`)."""
    table = json.loads(TABLE.read_text(encoding="utf-8"))
    wheel = [e for e in table["lists"] if not weekly.dated(e)]
    assert table["rotate"] == rotation.LISTS_PER_TURN
    assert [e["id"] for e in wheel] == ["sight-sound", "sight-sound-directores", "tspdt-1000", "tspdt-siglo-xxi",
                                        "letterboxd-250", "cahiers", "1001-peliculas", "afi-100"]
    named = {e["id"]: (e["eyebrow"], e["title"], e["source"]) for e in wheel}
    assert named["sight-sound"] == ("Las que nunca fallan", "Las mejores de la historia", "Sight & Sound, 1639 críticos")
    assert named["afi-100"] == ("Lo mejor de Hollywood", "Las 100 clásicas de Estados Unidos", "AFI, 2007")
    for e in wheel:
        assert e["en"].get("eyebrow"), e["id"]


class _Stub:
    """Lo mínimo de `ForYou` que pide `entries.moment` (sin red)."""

    def __init__(self, lists: dict, birth_year=None, ids=None):
        self._lists, self.ids = lists, ids or {}
        self.trakt = type("T", (), {"linked": False})()
        self.services = type("S", (), {"state": type("St", (), {"settings": lambda _s: {"birth_year": birth_year}})()})()
        self.impressions = type("I", (), {"snapshot": lambda _s: {"ids": self.ids}, "fatigue": lambda _s, _t: {}})()
        # MO-A dinámico: sin momentos armados por la TV (la caché vacía y al día: no se arma nada aquí).
        self.cache = type("C", (), {"peek": lambda _s, _k: None, "fresh": lambda _s, _k, _t: True})()
        self._busy = None

    def platforms_away(self):
        return set()

    def watched_ids(self):
        return []

    def _canon(self, list_id):
        return self._lists.get(list_id, [])


def test_tv_moment_rotates_between_what_it_can_build():
    """ME-A en la TV: Disney sin datos; con Sight & Sound y tu año, el del turno sale de `pick_moment` con lo que se arma."""
    from orbital.foryou import entries

    sight = [{"imdb": f"tt{n}", "title": f"S{n}", "year": 1950 + n} for n in range(12)]
    old = [{"imdb": f"tt9{n}", "title": f"M{n}", "year": 1998} for n in range(3)]
    turn = {"number": 62378, "start": 1796518800.0, "previous_start": 1796493600.0, "ends": 1796554800.0, "day": 20792, "slot": "noche"}
    assert entries.moment(_Stub({}), turn)["id"] == "disney-childhood"
    got = entries.moment(_Stub({"sight-sound": sight, "1001-peliculas": old}, birth_year=1984), turn)
    want = rotation.pick_moment(["disney-childhood", "sight-sound", "decade"], turn["number"], turn["start"], turn["previous_start"])
    assert got["id"] == want
    if want == "sight-sound":
        assert (got["eyebrow"], got.get("progress"), len(got["titles"])) == ("Las que nunca fallan", None, 10)  # OE-A: sin conteo
    if want == "decade":
        assert (got["eyebrow"], got["heading"]) == ("Lo que veías a los 15", "Los 90")


def _explore(i: dict):
    t = i["turn"]
    if i["fn"] == "pick_season":
        return rotation.pick_season(i["ids"], t["number"], t["start"], t["previous_start"], i.get("records"), i.get("filled"))
    if i["fn"] == "pick_lists":
        return rotation.pick_lists(i["ids"], t["number"], t["start"], t["previous_start"], i.get("records"), i["count"], i.get("filled"))
    return rotation.explore_picks(i["entries"], i["watched"], t["number"], {})


def test_explore_fixture():
    """OE-A: Explorar nunca repite una película (`explorar-sin-repetir.json`, la misma batería que el iPhone y node)."""
    _check("explorar-sin-repetir", _explore)
    for case in _load("explorar-sin-repetir")["cases"]:
        got = case["expected"]
        if case["input"]["fn"] == "explore_picks":
            flat = [k for row in got for k in row]
            assert len(flat) == len(set(flat)), case["name"]
            assert not set(flat) & set(case["input"]["watched"]), case["name"]
            assert all(len(row) <= rotation.ENTRY_COUNT for row in got)


def test_season_never_repeats_the_previous_turn():
    ids = ["simpsons-navidad", "navidad-100", "temporada:navidad"]
    for turn in range(62000, 62300):
        assert rotation.pick_season(ids, turn, 0, 0) != rotation.pick_season(ids, turn - 1, 0, 0)


def test_season_follows_what_was_really_shown():
    """Con dos de temporada, la que de verdad salió el turno anterior no repite (antes la tajada de la rueda y lo mostrado
    sumaban las dos y salía la misma)."""
    ids = ["simpsons-navidad", "navidad-100"]
    for turn in range(62000, 62100):
        start, prev_start = turn * 1000.0, (turn - 1) * 1000.0
        shown = rotation.pick_season(ids, turn - 1, prev_start, prev_start - 1000)[0]
        assert rotation.pick_season(ids, turn, start, prev_start, {shown: [prev_start + 1, prev_start + 1, 1, 0, 0]}) != [shown]


def test_pick_moment_skips_one_left_empty():
    """El momento de Explorar: si al del turno no le queda nada (lo enseñan las entradas de arriba), entra otro."""
    ids = ["disney-childhood", "sight-sound", "decade"]
    first = rotation.pick_moment(ids, 62382, 0, 0)
    other = rotation.pick_moment(ids, 62382, 0, 0, filled=[i for i in ids if i != first])
    assert other and other != first
    assert rotation.pick_moment(ids, 62382, 0, 0, filled=[]) is None


def test_explore_moment_never_falls_on_disney_when_another_has_titles():
    """11 dic 2026: Explorar solo pinta momentos con títulos; Disney (sin títulos) nunca le gana el turno a uno que sí trae."""
    from orbital.foryou import entries

    sight = [{"imdb": f"tt{n}", "title": f"S{n}", "year": 1950 + n} for n in range(12)]
    for number in range(62378, 62378 + 12):
        turn = {"number": number, "start": 1796518800.0 + (number - 62378) * 28800, "previous_start": 1796493600.0,
                "ends": 1796554800.0, "day": 20792, "slot": "noche"}
        assert entries.moment(_Stub({"sight-sound": sight}), turn, taken=set())["id"] == "sight-sound"

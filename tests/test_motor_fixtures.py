"""La batería compartida del motor fresco (M-A, Fernando, 3 dic 2026: «el motor en dos copias, Swift y Python, con una sola
batería de casos que corren las dos»). Cada archivo de `tests/fixtures/motor/` trae sus casos: la entrada (el pool, lo que
ya viste, las impresiones y el turno) y lo que cada entrada debe abrir. La copia Swift del iPhone corre los mismos JSON.

Lo que entra: `motor.py` puro (turn_of, day_number, pick_seed, pick_mood, band_items, arrange_mosaic). Qué ánimos alcanzan y
el filtro del arte de la banda (entries.tonight) son de la TV, distintos a propósito: `tests/test_motor_tonight.py`. El
formato (bytes del hash, segundos, desfase, desempates, igualdad exacta) va en el `about` de cada JSON.

Regenerar (solo si el cambio es a propósito, y avisando al lado Swift): `python scripts/motor_fixtures.py` (las entradas) y
ORBITAL_UPDATE_MOTOR=1 pytest tests/test_motor_fixtures.py (lo esperado).
"""

from __future__ import annotations

import json
import os
from pathlib import Path

import pytest

from orbital import decide as decide_api
from orbital.foryou import motor

FIXTURES = Path(__file__).parent / "fixtures" / "motor"
UPDATE = os.environ.get("ORBITAL_UPDATE_MOTOR") == "1"


def load(name: str, folder: Path = FIXTURES) -> dict:
    return json.loads((folder / f"{name}.json").read_text(encoding="utf-8"))


def save(name: str, data: dict, folder: Path = FIXTURES) -> None:
    (folder / f"{name}.json").write_text(json.dumps(data, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")


def zone_of(zone: dict):
    """La zona del caso: {id, changes: [[desde, desfase], …]} → el desfase que rige en cada instante."""
    changes = zone["changes"]
    return lambda t: float(next((off for since, off in reversed(changes) if t >= since), changes[0][1]))


def run_cases(name: str, solve, folder: Path = FIXTURES) -> None:
    data = load(name, folder)
    for case in data["cases"]:
        got = solve(case["input"])
        if UPDATE:
            case["expected"] = got
        else:
            assert got == case["expected"], f"{name} · {case['name']}"
    if UPDATE:
        save(name, data, folder)


# ---------------------------------------------------------------- el número de día y el turno
def test_turn_and_day_number():
    def solve(i):
        zone = zone_of(i["zone"])
        assert zone(i["t"]) == i["utc_offset"]  # utc_offset es el desfase en ese t
        turn = motor.turn_of(i["t"], zone)
        return {"day_number": motor.day_number(i["t"], i["utc_offset"]), "turn_day": turn["day"], "slot": turn["slot"],
                "turn": turn["number"], "turn_start": turn["start"], "turn_ends": turn["ends"]}
    run_cases("turno", solve)


def test_every_turn_in_the_fixtures_is_a_real_turn():
    """Cada `turn` {number, start} de los JSON es un turno de verdad (sale de turn_of en México), no dos números sueltos."""
    for name in ("banda", "mosaico"):
        for case in load(name)["cases"]:
            turn = case["input"].get("turn")
            if turn:
                found = motor.turn_of(turn["start"], -6 * 3600.0)
                assert (found["number"], found["start"]) == (turn["number"], turn["start"]), f"{name} · {case['name']}"


# ---------------------------------------------------------------- «Porque viste»: la semilla del día
def test_because_seed():
    def solve(i):
        related = set(i["with_related"])
        seed = motor.pick_seed(i["seeds"], i["day"], i["used"], has_related=lambda s: s["imdb"] in related)
        return {"seed": seed["imdb"] if seed else None}
    run_cases("semilla", solve)


# ---------------------------------------------------------------- la banda «Para esta noche» (la parte compartida)
def test_band():
    def solve(i):
        if "moods" in i:  # el ánimo de cada turno
            return {"moods": [motor.pick_mood(i["moods"], n) for n in i["turns"]]}
        fatigue = motor.fatigue_map(i["impressions"], i["turn"]["start"])
        return {"items": [x["key"] for x in motor.band_items(i["fits"], i["taken"], i["turn"]["number"], fatigue, i["count"])]}
    run_cases("banda", solve)


def test_the_mood_never_repeats_the_previous_turn():
    for case in load("banda")["cases"]:
        moods = (case["expected"] or {}).get("moods") or []
        if len(set(case["input"].get("moods") or [])) > 1:
            assert all(a != b for a, b in zip(moods, moods[1:], strict=False)), case["name"]


# ---------------------------------------------------------------- el mosaico de Para ti
def test_mosaic():
    def solve(i):
        fatigue = motor.fatigue_map(i["impressions"], i["turn"]["start"])
        out = motor.arrange_mosaic(i["batches"], i["games"], turn=i["turn"]["number"], fatigue=fatigue, watched=i["watched"],
                                   hidden=i["hidden"], discovery=i["discovery"], size=i["size"], per_source=i["per_source"])
        return {"keys": [x["key"] for x in out]}
    run_cases("mosaico", solve)


@pytest.mark.parametrize("case", load("mosaico")["cases"], ids=lambda c: c["name"])
def test_mosaic_cases_keep_the_rules(case):
    """Lo que Fernando decidió, comprobado en cada caso (no solo «igual a la vez pasada»): sin lo visto ni lo descartado,
    Tops a lo más el 30 % de los videos (si hay de lo tuyo) y el descubrimiento en uno de cada cinco."""
    i, keys = case["input"], case["expected"]["keys"]
    by_key = {x["key"]: (b["top"], x) for b in i["batches"] for x in b["items"]}
    fresh = {x["key"] for x in i["discovery"]}
    videos = [k for k in keys if k in by_key or k in fresh]
    assert not {by_key[k][1].get("meta_id") for k in videos if k in by_key} & set(i["watched"])
    assert not set(keys) & set(i["hidden"])
    assert len(keys) == len(set(keys))
    tops = sum(1 for k in videos if k in by_key and by_key[k][0] and k not in fresh)
    mine = sum(min(len(b["items"]), i["per_source"]) for b in i["batches"] if not b["top"]) + len(i["discovery"])
    if mine * 10 >= (10 - motor.TOP_TENTHS) * len(videos):  # con suficiente de lo tuyo; si no, el tope cede (sin Trakt)
        assert tops * 10 <= motor.TOP_TENTHS * len(videos) + 10
    if fresh:
        slots = videos[motor.DISCOVERY_EVERY - 1::motor.DISCOVERY_EVERY]
        assert sum(1 for k in slots if k in fresh) >= min(len(slots), len(fresh)) - 1


# ---------------------------------------------------------------- tus plataformas (FR-5 A)
def _platforms_solve(i):
    fatigue = motor.fatigue_map(i["impressions"], i["turn"]["start"])
    out = motor.arrange_mosaic(i["batches"], i["games"], turn=i["turn"]["number"], fatigue=fatigue, watched=i["watched"],
                               hidden=i["hidden"], discovery=i["discovery"], size=i["size"], per_source=i["per_source"],
                               platforms=i["platforms"])
    away = motor.away_from(motor.known_platforms(i["batches"], i["discovery"]), i["platforms"],
                           keep=[x for b in i["batches"] if not b["top"] for x in b["items"]])
    return {"keys": [x["key"] for x in out], "away": sorted(away)}


def test_platforms():
    run_cases("plataformas", _platforms_solve)


def test_without_platforms_the_mosaic_is_the_same_as_today():
    """Sin plataformas marcadas, el mosaico es el de siempre: el mismo que sin el parámetro."""
    for case in load("plataformas")["cases"]:
        i = case["input"]
        if i["platforms"]:
            continue
        fatigue = motor.fatigue_map(i["impressions"], i["turn"]["start"])
        before = motor.arrange_mosaic(i["batches"], i["games"], turn=i["turn"]["number"], fatigue=fatigue, watched=i["watched"],
                                      hidden=i["hidden"], discovery=i["discovery"], size=i["size"], per_source=i["per_source"])
        assert case["expected"]["keys"] == [x["key"] for x in before] and case["expected"]["away"] == []


@pytest.mark.parametrize("case", load("plataformas")["cases"], ids=lambda c: c["name"])
def test_platforms_cases_keep_the_rules(case):
    """Lo de fuera baja sin desaparecer, lo tuyo nunca es de fuera y las reglas del mosaico siguen (Tops ≤ 30 %)."""
    i, keys, away = case["input"], case["expected"]["keys"], set(case["expected"]["away"])
    mine = {motor.title_id(x) for b in i["batches"] if not b["top"] for x in b["items"]}
    assert not away & mine
    if not i["platforms"]:
        assert not away
        return
    without = motor.arrange_mosaic(i["batches"], i["games"], turn=i["turn"]["number"], fatigue={}, watched=i["watched"],
                                   hidden=i["hidden"], discovery=i["discovery"], size=i["size"], per_source=i["per_source"])
    placed = lambda ks: [n for n, k in enumerate(ks) if motor.title_id({"key": k}) in away]  # noqa: E731
    shown, before = placed(keys), placed([x["key"] for x in without])
    assert len(shown) <= len(before), "lo de fuera no sale más que antes"
    for size in range(1, len(keys) + 1):  # y nunca sube: en cualquier principio del mosaico hay lo mismo de fuera o menos
        assert sum(1 for n in shown if n < size) <= sum(1 for n in before if n < size), size
    if before:
        assert shown, "baja sin desaparecer"


def _platforms_band_solve(i):
    """FR-5 A en la banda «Para esta noche» y en «Decide por mí» (`plataformas-banda.json`, lo escribió primero el iPhone):
    `away` sale de las listas (sin descubrimiento) y baja con `platforms_first` el revuelto de Decide o la banda antes de
    cortar. `away` ordenada por bytes (como el `sorted` de Swift sobre UTF-8)."""
    away = motor.away_in(i["batches"], i["platforms"])
    ordered = sorted(away, key=lambda k: k.encode("utf-8"))
    if i["kind"] == "decide":
        return {"order": [x["key"] for x in motor.platforms_first([{"key": k} for k in i["order"]], away)], "away": ordered}
    if i["kind"] == "decide-time":  # lo que cabe primero; después, lo de fuera baja (7 dic 2026)
        items = [{"key": k, "meta_id": k.removeprefix("video:"), "runtime": i["minutes"][k]} for k in i["order"]]
        got = decide_api.pick(items, time=i["time"], count=i["count"], arrange=lambda order: motor.platforms_first(order, away))
        return {"picks": [x["key"] for x in got], "away": ordered}
    fatigue = motor.fatigue_map(i.get("impressions") or {}, i["turn"]["start"])
    got = motor.band_items(i["fits"], i["taken"], i["turn"]["number"], fatigue, i["count"], away=away)
    return {"items": [x["key"] for x in got], "away": ordered}


def test_platforms_band_and_decide():
    assert len(load("plataformas-banda")["cases"]) == 11
    run_cases("plataformas-banda", _platforms_band_solve)


def test_without_platforms_the_band_and_decide_are_the_same_as_today():
    """Sin plataformas marcadas, la banda es `band_items` sin `away` y Decide, el revuelto tal cual."""
    for case in load("plataformas-banda")["cases"]:
        i = case["input"]
        if i["platforms"]:
            continue
        assert case["expected"]["away"] == []
        if i["kind"] == "decide":
            assert case["expected"]["order"] == i["order"]
        elif i["kind"] == "band":
            fatigue = motor.fatigue_map(i.get("impressions") or {}, i["turn"]["start"])
            got = motor.band_items(i["fits"], i["taken"], i["turn"]["number"], fatigue, i["count"])
            assert case["expected"]["items"] == [x["key"] for x in got]


def test_platforms_first_never_moves_what_is_outside_ahead():
    """Lo de fuera raro se queda donde estaba (no se promueve a uno de cada tres); donde casi todo es de fuera, a lo más uno
    de cada tres lugares."""
    items = [{"key": f"video:tt{n}"} for n in range(12)]
    order = lambda away: [i["key"][8:] for i in motor.platforms_first(items, away)]  # noqa: E731
    assert order({"tt10"}) == ["0", "1", "2", "3", "4", "5", "6", "7", "8", "9", "11", "10"]  # raro: se queda o baja
    assert order({"tt0"}) == ["1", "2", "0", "3", "4", "5", "6", "7", "8", "9", "10", "11"]  # el primero: baja al tercer lugar
    assert order({f"tt{n}" for n in range(0, 12, 2)}) == ["1", "3", "0", "5", "7", "2", "9", "11", "4", "6", "8", "10"]
    assert order({f"tt{n}" for n in range(10)}) == ["10", "11", "0", "1", "2", "3", "4", "5", "6", "7", "8", "9"]
    assert motor.platforms_first(items, set()) is items


# ---------------------------------------------------------------- el momento del Inicio (MO-A dinámico)
def _moment_solve(i):
    if i["kind"] == "pick":
        used, got = dict(i["used"]), []
        for turn in i["turns"]:
            picked = motor.pick_moment(i["ids"], turn, used)
            got.append(picked or motor.MOMENT_FALLBACK)
            if i.get("simulate") and picked:
                used[picked] = turn
        return {"moments": got}
    if i["kind"] == "fits":
        return {"fits": motor.moment_fits(i["titles"], i["watched"])}
    zone = zone_of(i["zone"])
    used = motor.moments_used(i["impressions"], i["turn"]["start"], zone)
    if i["kind"] == "used":
        return {"used": used}
    fitting = [m for m in i["moments"] if motor.moment_fits(m["titles"], i["watched"])]
    picked = motor.pick_moment([m["id"] for m in fitting], i["turn"]["number"], used)
    moment = next((m for m in fitting if m["id"] == picked), None)
    if moment is None:
        return {"moment": motor.MOMENT_FALLBACK, "items": []}
    fatigue = motor.fatigue_map(i["impressions"], i["turn"]["start"])
    items = motor.moment_items(moment["titles"], i["watched"], i["turn"]["number"], fatigue)
    return {"moment": picked, "items": [t["imdb"] for t in items]}


def test_moment():
    run_cases("momento", _moment_solve)


@pytest.mark.parametrize("case", [c for c in load("momento")["cases"] if c["input"].get("simulate")], ids=lambda c: c["name"])
def test_moment_never_repeats_the_previous_turn_nor_within_14_days(case):
    """Lo que Fernando pidió, comprobado: nunca el del turno anterior y, con suficientes, ninguno repetido en 14 días."""
    got, ids = case["expected"]["moments"], case["input"]["ids"]
    assert all(a != b for a, b in zip(got, got[1:], strict=False))
    if len(ids) >= len(got):
        assert len(set(got)) == len(got)
    else:  # con pocos: todos salen antes de repetir uno
        assert set(got[:len(ids)]) == set(ids)


def test_moment_fixture_turns_are_real_turns():
    for case in load("momento")["cases"]:
        turn = case["input"].get("turn")
        if turn:
            found = motor.turn_of(turn["start"], -6 * 3600.0)
            assert (found["number"], found["start"]) == (turn["number"], turn["start"]), case["name"]

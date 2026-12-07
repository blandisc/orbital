"""La batería compartida del motor fresco (M-A, Fernando, 3 dic 2026: «el motor en dos copias, Swift y Python, con una sola
batería de casos que corren las dos»). Cada archivo de `tests/fixtures/motor/` trae sus casos: la entrada (el pool, lo que
ya viste, las impresiones y el turno) y lo que cada entrada debe abrir. La copia Swift del iPhone corre los mismos JSON.

Regenerar (solo si el cambio es a propósito, y avisando al lado Swift): ORBITAL_UPDATE_MOTOR=1 pytest tests/test_motor_fixtures.py
"""

from __future__ import annotations

import json
import os
from pathlib import Path

import pytest

from orbital.foryou import entries, motor
from orbital.foryou.impressions import Impressions

FIXTURES = Path(__file__).parent / "fixtures" / "motor"
UPDATE = os.environ.get("ORBITAL_UPDATE_MOTOR") == "1"


def load(name: str) -> dict:
    return json.loads((FIXTURES / f"{name}.json").read_text(encoding="utf-8"))


def save(name: str, data: dict) -> None:
    (FIXTURES / f"{name}.json").write_text(json.dumps(data, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")


def run_cases(name: str, solve) -> None:
    data = load(name)
    for case in data["cases"]:
        got = solve(case["input"])
        if UPDATE:
            case["expected"] = got
        else:
            assert got == case["expected"], f"{name} · {case['name']}"
    if UPDATE:
        save(name, data)


# ---------------------------------------------------------------- el número de día y el turno
def test_turn_and_day_number():
    def solve(i):
        turn = motor.turn_of(i["t"], i["utc_offset"])
        return {"day_number": motor.day_number(i["t"], i["utc_offset"]), "turn_day": turn["day"], "slot": turn["slot"],
                "turn": turn["number"], "turn_start": turn["start"]}
    run_cases("turno", solve)


# ---------------------------------------------------------------- «Porque viste»: la semilla del día
def test_because_seed():
    def solve(i):
        related = set(i["with_related"])
        seed = motor.pick_seed(i["seeds"], i["day"], i["used"], has_related=lambda s: s["imdb"] in related)
        return {"seed": seed["imdb"] if seed else None}
    run_cases("semilla", solve)


# ---------------------------------------------------------------- la banda «Para esta noche»
class Band:
    """La fachada que `entries.tonight` necesita, armada con la entrada del caso."""

    def __init__(self, i: dict) -> None:
        self.i = i
        self.impressions = Impressions()
        self.impressions.ids = {k: list(v) for k, v in i["impressions"].items()}

    def list_items(self, list_id, kind=None):
        """«trend»: las tendencias del caso; «recs»: lo que ya sale en otra fila; las demás, vacías."""
        found = {"trend": self.i["trend"], "recs": self.i["elsewhere"]}.get(list_id, [])
        return [x for x in found if x["kind"] == kind]

    def mosaic(self):
        return self.i["mosaic"]

    def turn(self):
        return self.i["turn"]

    def _watched_known(self, raw=None):
        return set(self.i["watched"])


def test_band():
    def solve(i):
        out = entries.tonight(Band(i))
        return {"mood": out["mood"]["id"] if out["mood"] else None, "items": [x["key"] for x in out["items"]]}
    run_cases("banda", solve)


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
    if mine >= (1 - motor.TOP_SHARE) * len(videos):  # con suficiente de lo tuyo; si no, el tope cede (sin Trakt)
        assert tops <= motor.TOP_SHARE * len(videos) + 1
    if fresh:
        slots = videos[motor.DISCOVERY_EVERY - 1::motor.DISCOVERY_EVERY]
        assert sum(1 for k in slots if k in fresh) >= min(len(slots), len(fresh)) - 1

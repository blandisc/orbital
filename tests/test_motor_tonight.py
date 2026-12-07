"""La banda «Para esta noche» completa de la TV (`entries.tonight`): qué ánimos alcanzan (MOODS, MOOD_MINIMUM), cuántos lleva
(BAND_COUNT), qué se evita de otras filas (BAND_AVOID) y el filtro del arte (hero). Distinto a propósito: no es parte de la
batería compartida con el iPhone (`tests/fixtures/motor/banda.json` prueba solo `pick_mood` y `band_items`, que sí son
iguales en las dos); el iPhone arma su banda con sus propias reglas de pantalla.

Regenerar: `python scripts/motor_fixtures.py` y ORBITAL_UPDATE_MOTOR=1 pytest tests/test_motor_tonight.py
"""

from __future__ import annotations

from pathlib import Path

from test_motor_fixtures import run_cases

from orbital.foryou import entries
from orbital.foryou.impressions import Impressions

FIXTURES = Path(__file__).parent / "fixtures" / "motor-tv"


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

    def platforms_away(self):
        return set()  # sin plataformas: la banda de siempre (FR-5 A va en plataformas-banda.json)


def test_tonight_on_the_tv():
    def solve(i):
        out = entries.tonight(Band(i))
        return {"mood": out["mood"]["id"] if out["mood"] else None, "items": [x["key"] for x in out["items"]]}
    run_cases("tonight", solve, FIXTURES)

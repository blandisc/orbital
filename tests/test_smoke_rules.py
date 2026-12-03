"""Reglas de las pruebas de humo que se revisan sin abrir un navegador (corren en la CI de Linux y en la Mac)."""

from __future__ import annotations

import re
from pathlib import Path

SMOKE = Path(__file__).parent / "smoke"


def test_intercepted_responses_are_fetched_with_retry():
    """Una prueba que intercepta una respuesta la pide con fetch_retry, nunca con route.fetch() suelto: el servidor de
    demostración a veces corta una conexión y una sola falla tumbaba la CI (3 dic 2026, dos veces en un día)."""
    loose = []
    for path in SMOKE.glob("*.py"):
        for n, line in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
            if re.search(r"\broute\.fetch\(", line) and "return route.fetch()" not in line and '"""' not in line:
                loose.append(f"{path.name}:{n}")
    assert not loose, f"usa fetch_retry(route) en vez de route.fetch(): {loose}"

"""Cada app de consola junta con la TV solo la partida de su propio juego (regla en parches/README.md, 2 dic 2026)."""

import re
from pathlib import Path

DOCS = Path(__file__).resolve().parents[1] / "docs" / "producto" / "emulacion-iphone"


def _lugares_de_la_tv() -> set[str]:
    texto = (DOCS / "partidas-mecanismo.md").read_text(encoding="utf-8")
    return set(re.findall(r"^\s*- id: ([a-z0-9-]+)", texto, re.M))


def _puente_nxnative() -> str:
    parche = (DOCS / "parches" / "nxnative.patch").read_text(encoding="utf-8")
    inicio = parche.index("+++ b/dm/ios/Sources/OrbitalPartidasPuente.swift")
    fin = parche.find("diff --git", inicio)
    return parche[inicio:] if fin < 0 else parche[inicio:fin]


def test_nxnative_elige_el_lugar_por_app() -> None:
    puente = _puente_nxnative()
    assert not re.search(r'Partida\(id:\s*"', puente), "el lugar no puede ir fijo: sale de la app que corre"
    lugares = dict(re.findall(r'^\+\s*"(mx\.iracheta\.orbital\.[a-z0-9]+)":\s*"([a-z0-9-]+)"', puente, re.M))
    assert lugares, "falta la tabla de lugares por bundle id"
    assert len(set(lugares.values())) == len(lugares), "dos apps no pueden compartir lugar"
    faltan = set(lugares.values()) - _lugares_de_la_tv()
    assert not faltan, f"lugares que la TV no tiene: {faltan}"

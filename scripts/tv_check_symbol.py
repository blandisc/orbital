#!/usr/bin/env python3
"""Arma el símbolo «la TV con palomita» (tu partida al día con la TV, JP-1A, 15 dic 2026) como plantilla de SF Symbols.

SF Symbols no trae una pantalla con palomita (solo la cajita de Apple TV, que no es la TV de Orbital). Como la dona
(scripts/donut_symbol.py), toma la hoja y las medidas de la marca (scripts/orbital_symbol.py): las 27 variantes (9 grosores ×
S, M y L) con los mismos puntos en todas. Dibujo: la pantalla con esquinas redondas, su pie y la palomita adentro; el
trazo crece con el grosor, como `tv` del sistema.

Uso: python3 scripts/tv_check_symbol.py  (escribe el .svg en el catálogo de la app)
"""
from __future__ import annotations

import math
from pathlib import Path

import orbital_symbol as base

ROOT = Path(__file__).resolve().parent.parent
TARGET = ROOT / "ios/App/Resources/Assets.xcassets/tv.checkmark.symbolset/tv.checkmark.svg"

# En la caja de 32: la pantalla (izquierda, arriba, derecha, abajo y radio de sus esquinas), el pie y la palomita.
SCREEN = (2.5, 5.0, 29.5, 23.0, 3.6)
STAND = ((10.5, 27.5), (21.5, 27.5))
CHECK = ((11.0, 14.6), (14.4, 18.0), (21.0, 11.2))
CORNER = 8   # puntos por esquina
# Grosor del trazo (pantalla y pie, palomita) del más delgado al más grueso.
THIN, REGULAR, BLACK = (0.9, 1.0), (2.1, 2.3), (3.2, 3.4)


def weight(i: int) -> tuple[float, ...]:
    a, b, t = (THIN, REGULAR, i / 3) if i <= 3 else (REGULAR, BLACK, (i - 3) / 5)
    return tuple(x + (y - x) * t for x, y in zip(a, b, strict=True))


WEIGHTS = {f"{name}-{scale}": weight(i) for i, name in enumerate(base.WEIGHT_NAMES) for scale in "SML"}


def rounded(left: float, top: float, right: float, bottom: float, r: float) -> list[tuple[float, float]]:
    """Un rectángulo de esquinas redondas, en el sentido de las agujas."""
    centers = [(right - r, top + r, -90), (right - r, bottom - r, 0), (left + r, bottom - r, 90), (left + r, top + r, 180)]
    points = []
    for cx, cy, start in centers:
        for k in range(CORNER + 1):
            a = math.radians(start + 90 * k / CORNER)
            points.append((cx + r * math.cos(a), cy + r * math.sin(a)))
    return points


def frame(width: float) -> list[list[tuple[float, float]]]:
    left, top, right, bottom, r = SCREEN
    h = width / 2
    outer = rounded(left - h, top - h, right + h, bottom + h, r + h)
    inner = rounded(left + h, top + h, right - h, bottom - h, max(r - h, 0.3))
    return [base.oriented(outer, True), base.oriented(inner, False)]


def stroke(p: tuple[float, float], q: tuple[float, float], width: float) -> list[tuple[float, float]]:
    """Un trazo recto con puntas redondas."""
    t = math.atan2(q[1] - p[1], q[0] - p[0])
    half = width / 2
    points = []
    for (cx, cy), start in ((q, t - math.pi / 2), (p, t + math.pi / 2)):
        points += [(cx + half * math.cos(start + math.pi * k / base.CAP), cy + half * math.sin(start + math.pi * k / base.CAP))
                   for k in range(base.CAP + 1)]
    return base.oriented(points, True)


def glyph(name: str) -> tuple[str, float, float]:
    line, check = WEIGHTS[name]
    column, row = base.COLUMN[name], name.split("-")[1]
    shapes = frame(line) + [stroke(*STAND, line), stroke(CHECK[0], CHECK[1], check), stroke(CHECK[1], CHECK[2], check)]
    d = " ".join(base.path(p, column, row) for p in shapes)
    xs = [base.to_sheet(x, y, column, row)[0] for x, y in shapes[0]]
    return d, min(xs), max(xs)


if __name__ == "__main__":
    base.glyph = glyph
    base.UNITS = 118.0   # del alto de `tv` del sistema junto a la letra
    base.WEIGHTS = WEIGHTS
    text = base.template().replace("La marca de Orbital (planeta, anillo y luna). Generado por scripts/orbital_symbol.py",
                                   "La TV con palomita. Generado por scripts/tv_check_symbol.py").replace(" " + base.SIGNATURE, "")
    TARGET.parent.mkdir(parents=True, exist_ok=True)
    TARGET.write_text(text)
    (TARGET.parent / "Contents.json").write_text((ROOT / "ios/App/Resources/Assets.xcassets/simpsons.donut.symbolset/Contents.json")
                                                 .read_text().replace("simpsons.donut.svg", "tv.checkmark.svg"))
    print("Escrito", TARGET.relative_to(ROOT))

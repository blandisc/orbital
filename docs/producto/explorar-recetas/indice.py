"""Índice candidato para el teléfono. Solo lectura, no concede permisos de reproducción."""

from __future__ import annotations

import gzip
import json
import re
from collections import defaultdict
from pathlib import Path

HERE = Path(__file__).resolve().parent
CATEGORIES = {"emmy": "Outstanding Drama Series", "ariel": "Película"}
IMDB = re.compile(r"tt[0-9]{7,12}")


def index_awards(records: dict, local: list[dict]) -> dict[str, list[str]]:
    # Las dos fuentes sin IMDb solo se enriquecen en la categoría verificada de la app.
    # Una colisión de título en la misma ceremonia se queda sin resolver.
    known: dict[tuple, set[str]] = defaultdict(set)
    for prize in local:
        key = prize["id"]
        if key in CATEGORIES:
            for winner in prize["winners"]:
                known[key, winner["award_year"], CATEGORIES[key], winner["title"].casefold()].add(winner["imdb"])
    result: dict[str, dict[str, None]] = defaultdict(dict)
    for prize, rows in records.items():
        for year, category, title, _, raw, number in rows:
            imdb = raw.strip()
            if not imdb:
                options = known.get((prize, year, category, title.casefold()), set())
                if len(options) == 1:
                    imdb = next(iter(options))
            if not IMDB.fullmatch(imdb):
                continue
            # La fecha es de entrega. No corresponde al estreno. En 1930 hubo dos ceremonias.
            if category:
                result[f"category:{prize}:{category}"][imdb] = None
            result[f"edition:{prize}:{year}:{number}"][imdb] = None
    return {key: list(ids) for key, ids in sorted(result.items())}


def load_index() -> dict[str, list[str]]:
    with gzip.open(HERE / "premios.json.gz") as archive:
        records = json.load(archive)
    local = json.loads((HERE.parents[2] / "design/awards.json").read_text(encoding="utf-8"))
    return index_awards(records, local["awards"])


if __name__ == "__main__":
    print(json.dumps(load_index(), ensure_ascii=False, separators=(",", ":")))

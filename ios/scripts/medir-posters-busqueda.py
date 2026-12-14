"""medir-posters-busqueda.py — cuánto tardan en verse los pósters de Buscar y de Búsqueda avanzada en el simulador, con la red
de verdad (Cinemeta y TMDB; sin `-demo`), para comparar dos compilaciones (14 dic 2026).

Necesita una compilación Debug con dos ganchos locales que no se suben (ver «Cómo se midió» en el informe):
  - `-medir-search q`: 4 s después de abrir Buscar pone `q` de golpe (como la última letra) y anota `medir.go`.
  - `-medir-filter comedia|rating`: abre el cajón con Comedia (y «Mejor calificadas»), espera 2.5 s, lo cierra, anota
    `medir.tap` y 0.9 s después abre los resultados (en el simulador lento, cerrar y abrir a la vez a veces no abría nada;
    aun así a veces no abren: esas corridas salen con `"valido": false` y no cuentan).
  - `tag.n1` … `tag.n12` junto a `tag.image6` en `RemoteImage.seen` (cada celda que se pinta, hasta la 12.ª).

    python3 ios/scripts/medir-posters-busqueda.py <udid> <etiqueta> <Orbital.app> [--rondas 3] [--capturas DIR]

En frío: se borran `Library/Caches` (imágenes, búsquedas guardadas) y `tmp` antes de abrir. En caché: se vuelve a abrir la
app (proceso nuevo) sin borrar nada. Lee `tmp/orbital-perf.log` del contenedor: `search.grid.image6/12` (desde que cambia
el texto) y `filter.grid.image6/12` (desde que aparece la pantalla de resultados), y las líneas ORBITAL-WAIT (lo que esperó
cada imagen en pantalla) pedidas después del toque. Imprime una línea JSON por corrida.

Antes de medir, quita a mano la bienvenida y los avisos de la app en ese simulador: si la bienvenida queda encima, los tiempos
salen más bajos de lo real (lo de abajo se pinta sin verse). Medición del 14 dic 2026: búsqueda ya guardada de ~0.9–1.1 s
a ~0.15–0.19 s; en frío sin cambio claro (~0.9–1.3 s), porque ahí manda la red (Cinemeta, TMDB) y no la imagen.
"""

from __future__ import annotations

import argparse
import json
import re
import shutil
import statistics
import subprocess
import time
from pathlib import Path

BUNDLE = "mx.iracheta.orbital"
CASES = [
    ("superman", ["-medir-search", "superman"], "search"),
    ("star wars", ["-medir-search", "star wars"], "search"),
    ("spider", ["-medir-search", "spider"], "search"),
    ("comedia", ["-medir-filter", "comedia"], "filter"),
    ("comedia + mejor calificadas", ["-medir-filter", "rating"], "filter"),
]


def sh(*args: str) -> str:
    return subprocess.run(args, capture_output=True, text=True, timeout=120).stdout.strip()


def container(udid: str) -> Path:
    return Path(sh("xcrun", "simctl", "get_app_container", udid, BUNDLE, "data"))


def clear(path: Path) -> None:
    if not path.exists():
        return
    for child in path.iterdir():
        if child.is_dir() and not child.is_symlink():
            shutil.rmtree(child, ignore_errors=True)
        else:
            child.unlink(missing_ok=True)


def ensure(udid: str, app: str) -> None:
    """Otra sesión puede instalar su propia Orbital en el mismo simulador: si la instalada no trae los ganchos, se reinstala."""
    installed = Path(sh("xcrun", "simctl", "get_app_container", udid, BUNDLE) or "/nonexistent")
    dylib = installed / "Orbital.debug.dylib"
    if not dylib.exists() or b"medir.tap" not in dylib.read_bytes():
        sh("xcrun", "simctl", "install", udid, app)


def one(udid: str, args: list[str], scope: str, cold: bool, shot: Path | None, wait_s: float) -> dict:
    sh("xcrun", "simctl", "terminate", udid, BUNDLE)
    time.sleep(1.0)
    data = container(udid)
    if cold:
        clear(data / "Library" / "Caches")
        clear(data / "tmp")
    else:
        for name in ("orbital-perf.log", "orbital-net.log"):
            (data / "tmp" / name).unlink(missing_ok=True)
    log = data / "tmp" / "orbital-perf.log"
    sh("xcrun", "simctl", "launch", udid, BUNDLE, "-perf", "-demo-mute", "-start-tab", "2", *args)
    trigger = "medir.go" if scope == "search" else "medir.tap"
    start = time.time()
    shot_done = shot is None
    seen_trigger_at = None
    while time.time() - start < 45 + wait_s:
        text = log.read_text() if log.exists() else ""
        if seen_trigger_at is None and f"ORBITAL-PERF {trigger} " in text:
            seen_trigger_at = time.time()
        if seen_trigger_at and not shot_done and time.time() - seen_trigger_at >= 1.0:
            sh("xcrun", "simctl", "io", udid, "screenshot", "--display=1", str(shot))
            shot_done = True
        if seen_trigger_at and time.time() - seen_trigger_at > wait_s:
            break
        if seen_trigger_at and f"{scope}.grid.n12 " in text and shot_done and time.time() - seen_trigger_at > 3:
            break
        time.sleep(0.05)
    text = log.read_text() if log.exists() else ""
    marks: dict[str, int] = {}
    waits: list[tuple[int, int, str]] = []
    for line in text.splitlines():
        if m := re.match(r"ORBITAL-PERF (\S+) (-?\d+)$", line):
            marks[m.group(1)] = int(m.group(2))
        elif m := re.match(r"ORBITAL-WAIT (-?\d+) (\d+) (\S*)$", line):
            waits.append((int(m.group(1)), int(m.group(2)), m.group(3)))
    go = marks.get(trigger)
    after = [(a, w, h) for a, w, h in waits if go is not None and a >= go - 50]
    return {
        "valido": go is not None and f"{scope}.grid.image6" in marks,
        "first": marks.get(f"{scope}.grid.image"),
        "six": marks.get(f"{scope}.grid.image6"),
        "twelve": marks.get(f"{scope}.grid.n12"),
        # Lo que se ve en pantalla: cuántas celdas de la cuadrícula llegaron a pintarse (hasta 12) y cuándo la última.
        "visible_n": max([int(k.rsplit(".n", 1)[1]) for k in marks if k.startswith(f"{scope}.grid.n")] or [0]),
        "visible": max([v for k, v in marks.items() if k.startswith(f"{scope}.grid.n")] or [None], key=lambda x: x or 0),
        "wait_median": statistics.median([w for _, w, _ in after]) if after else None,
        "wait_n": len(after),
        "hosts": sorted({h for _, _, h in after}),
        "failed": text.count("image.failed"),
    }


def main() -> None:
    p = argparse.ArgumentParser()
    p.add_argument("udid")
    p.add_argument("label")
    p.add_argument("app")
    p.add_argument("--rondas", type=int, default=3)
    p.add_argument("--capturas", type=Path)
    p.add_argument("--casos", default="")
    p.add_argument("--espera", type=float, default=15.0)
    a = p.parse_args()
    sh("xcrun", "simctl", "install", a.udid, a.app)
    wanted = [c for c in CASES if not a.casos or c[0] in a.casos.split(",")]
    for name, args, scope in wanted:
        for r in range(a.rondas):
            for cold in (True, False):
                shot = None
                if a.capturas and r == 0:
                    a.capturas.mkdir(parents=True, exist_ok=True)
                    slug = name.replace(" ", "-").replace("+", "")
                    shot = a.capturas / f"{a.label}-{slug.replace('--', '-')}-{'frio' if cold else 'cache'}-1s.png"
                ensure(a.udid, a.app)
                res = one(a.udid, args, scope, cold, shot, a.espera)
                print(json.dumps({"version": a.label, "caso": name, "estado": "frio" if cold else "cache", "ronda": r + 1, **res}), flush=True)
    sh("xcrun", "simctl", "terminate", a.udid, BUNDLE)


if __name__ == "__main__":
    main()

"""Una TV de prueba con un juego del iPhone para JuegoBajadaTests (ios/Engines/OrbitalPartidas), NB4 paso 1.

    python tests/serve_phone_game.py [puerto] [MB] [paquetes]

Arma en una carpeta temporal un «Pokemon - Esmeralda.gba» de MB megas (50 por omisión), empareja un aparato y escribe en
una línea las variables que pide la prueba de Swift. Corre el puerto público hasta Ctrl-C y luego borra la carpeta.
Con «paquetes» (fase 4) el juego es una carpeta de Xbox 360 con 3 000 archivos chicos y uno de MB megas: viaja en
paquetes.
"""

from __future__ import annotations

import shutil
import sys
import tempfile
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
sys.path.insert(0, str(Path(__file__).resolve().parent))


def main() -> None:
    import uvicorn
    from conftest import FakeLauncher

    from orbital.catalog import Catalog
    from orbital.config import parse_config
    from orbital.server import create_app, create_public_app

    port = int(sys.argv[1]) if len(sys.argv) > 1 else 8799
    megas = int(sys.argv[2]) if len(sys.argv) > 2 else 50
    tmp = Path(tempfile.mkdtemp(prefix="orbital-juego-"))
    try:
        roms = tmp / "gba"
        roms.mkdir()
        with open(roms / "Pokemon - Esmeralda (USA).gba", "wb") as f:
            for i in range(megas):
                f.write(bytes([i % 256]) * (1024 * 1024))
        cfg = parse_config({"server": {"token": "secreto"}, "esde": {"enabled": False}, "detect": {"enabled": False},
                            "steam": {"path": str(tmp / "nada")},
                            "emulators": [{"id": "gba", "name": "Game Boy Advance", "executable": "mgba",
                                           "args": ["-f", "{rom}"], "rom_dirs": [str(roms)], "extensions": ["gba"]}]})
        cfg.source = tmp / "config.yaml"
        library = Catalog(cfg, FakeLauncher())
        library.refresh()
        if len(sys.argv) > 3 and sys.argv[3] == "paquetes":
            from orbital.library.models import LibraryItem, Runner

            folder = tmp / "x360" / "Halo 3"
            for i in range(3000):
                piece = folder / f"media/sub{i % 30}/pieza{i:04d}.bin"
                piece.parent.mkdir(parents=True, exist_ok=True)
                piece.write_bytes(bytes([i % 251]) * (i % 40 * 512 + 7))
            with open(folder / "default.xex", "wb") as f:
                for i in range(megas):
                    f.write(bytes([i % 256]) * (1024 * 1024))
            halo = LibraryItem(id="emu:x360:halo3", title="Halo 3", category="emulators", source="xbox360",
                               runners=[Runner("xenia", "Xenia", ["xenia.exe", str(folder)])])
            library.items = lambda: [halo]  # type: ignore[method-assign]
        main_app = create_app(cfg, library)
        got = main_app.state.devices.pair(main_app.state.devices.code(), "iPhone", "iphone")
        game = next(i for i in library.items() if i.category == "emulators")
        print(f"ORBITAL_JUEGOS_TV=http://127.0.0.1:{port} ORBITAL_JUEGOS_KEY={got['key']} ORBITAL_JUEGOS_ID={game.id}", flush=True)
        uvicorn.run(create_public_app(cfg, main_app), host="127.0.0.1", port=port, log_level="warning")
    finally:
        shutil.rmtree(tmp, ignore_errors=True)


if __name__ == "__main__":
    main()

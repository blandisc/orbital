"""Los juegos que el iPhone puede bajar de la TV (NB4 paso 1, 30 nov 2026).

Solo los que ya tienen app en el iPhone (`PhoneGame.known` en `ios/OrbitalCore/.../GameEngines.swift`; esta tabla es su
espejo y `tests/test_phone_games.py` cuida que digan lo mismo). Un juego es uno o varios archivos: el iPhone baja cada uno
por partes (HTTP Range) y sabe si cambió por la huella de la lista (nombre, tamaño y fecha de cada archivo; el sha256 de
51 GB tardaría minutos). Nunca se manda la ruta de la TV: solo la ruta relativa dentro del juego.
"""

from __future__ import annotations

import hashlib
from dataclasses import dataclass
from pathlib import Path

from .library.models import LibraryItem

# id del iPhone → cómo se llama en la TV (pedazos, sin mayúsculas ni acentos). Igual que `PhoneGame.known`.
PHONE_GAMES: dict[str, tuple[str, ...]] = {
    "bf2": ("battlefront ii", "battlefront 2"),
    "pikmin": ("pikmin",),
    "gow3": ("god of war iii", "god of war 3"),
    "mps": ("mario party superstars",),
    "mk8": ("mario kart 8",),
    "lm3": ("luigi's mansion 3", "luigis mansion 3"),
    "bo2": ("black ops ii", "black ops 2"),
    "emerald": ("esmeralda", "emerald"),
}

# Los que la app del iPhone lee tal como los tiene la TV (GBA, GameCube, Xbox, Xbox 360). Los demás necesitan su «versión
# para iPhone» ya preparada (God of War III con la herramienta de Olympus, Mario Party Superstars convertido para nxnative):
# se deja una vez en `<carpeta de config>/juegos-iphone/<id>/` y la TV manda esa. Si está, se manda esa en todos los casos.
RAW_OK = frozenset({"emerald", "pikmin", "bf2", "bo2"})
PREPARED_DIR = "juegos-iphone"

MAX_FILES = 20_000  # una carpeta de Xbox 360 trae cientos; más que esto no es un juego


def _plain(text: str) -> str:
    import unicodedata

    folded = unicodedata.normalize("NFKD", text.replace("’", "'")).encode("ascii", "ignore").decode()
    return folded.lower()


def phone_id(title: str) -> str | None:
    """El juego del iPhone que corresponde a este nombre de la TV («Pikmin (USA)» → pikmin)."""
    plain = _plain(title)
    return next((gid for gid, names in PHONE_GAMES.items() if any(n in plain for n in names)), None)


@dataclass(frozen=True)
class GameFile:
    path: str  # relativa al juego, con «/»
    size: int
    mtime: int
    source: Path


def _rom(item: LibraryItem) -> Path | None:
    """El archivo o carpeta del juego: el último argumento del emulador que existe en disco (no el programa)."""
    runner = item.runner()
    if runner is None or runner.id == "pc":  # un port de PC no es un archivo que el iPhone pueda abrir
        return None
    for arg in reversed(runner.argv[1:]):
        if not arg or arg.startswith("-"):
            continue
        path = Path(arg)
        try:
            if path.exists():
                return path
        except OSError:
            continue
    return None


def _walk(folder: Path, prefix: str) -> list[tuple[str, Path]]:
    out: list[tuple[str, Path]] = []
    for path in sorted(folder.rglob("*")):
        if len(out) > MAX_FILES:
            break
        if path.is_file():
            out.append((f"{prefix}{path.relative_to(folder).as_posix()}", path))
    return out


def game_files(item: LibraryItem, prepared: Path | None = None) -> list[GameFile]:
    """Lo que hay que bajar. Primero la versión para iPhone ya preparada (`prepared/<id>/`, entera); si no hay y la app
    del iPhone lee el archivo de la TV tal cual (`RAW_OK`): un archivo suelto (ISO, GBA), una carpeta entera o un paquete
    de Xbox 360 (el archivo más su carpeta «.data» de al lado). Si no, nada: no se manda algo que el iPhone no puede abrir."""
    phone = phone_id(item.title)
    ready = prepared / phone if prepared and phone else None
    if ready is not None and ready.is_dir():
        return _stat(_walk(ready, ""))
    rom = _rom(item) if phone in RAW_OK else None
    if rom is None:
        return []
    found: list[tuple[str, Path]]
    if rom.is_dir():
        found = _walk(rom, f"{rom.name}/")
    else:
        found = [(rom.name, rom)]
        data = rom.with_name(f"{rom.name}.data")
        if data.is_dir():
            found += _walk(data, f"{data.name}/")
    return _stat(found)


def _stat(found: list[tuple[str, Path]]) -> list[GameFile]:
    files: list[GameFile] = []
    for rel, path in found[:MAX_FILES]:
        try:
            st = path.stat()
        except OSError:
            continue
        files.append(GameFile(rel, st.st_size, int(st.st_mtime), path))
    return files


def version(files: list[GameFile]) -> str:
    """La huella del juego: cambia si se agrega, quita, crece o se reescribe un archivo."""
    digest = hashlib.sha256()
    for f in files:
        digest.update(f"{f.path}\0{f.size}\0{f.mtime}\n".encode())
    return digest.hexdigest()[:32]


def find(files: list[GameFile], path: str) -> GameFile | None:
    """Solo un archivo de la lista: nada de «../» ni rutas de la TV."""
    return next((f for f in files if f.path == path), None)


# Qué app del iPhone abre cada juego y si hace falta prepararlo (Ajustes › Jugar › Juegos en tu iPhone).
NEEDS_PREP = {"gow3": "Se prepara con Olympus", "mps": "Se convierte para nxnative", "mk8": "Se prepara para MeloNX",
              "lm3": "Se prepara para MeloNX"}


def summary(items: list[LibraryItem], prepared: Path | None) -> list[dict]:
    """Un renglón por juego del iPhone que hay en la TV: si está listo para bajar, cuánto pesa y su huella. Los que la
    TV no tiene no salen. Lo que falta preparar dice cómo (no se esconde)."""
    rows: list[dict] = []
    seen: set[str] = set()
    for item in items:
        phone = phone_id(item.title)
        if phone is None or phone in seen:
            continue
        seen.add(phone)
        files = game_files(item, prepared)
        ready_dir = prepared is not None and (prepared / phone).is_dir()
        state = "listo" if files else "preparar"
        rows.append({"id": item.id, "phone": phone, "title": item.title, "state": state,
                     "prepared": ready_dir, "size": sum(f.size for f in files), "files": len(files),
                     "version": version(files) if files else "", "how": "" if files else NEEDS_PREP.get(phone, "")})
    rows.sort(key=lambda r: (r["state"] != "listo", r["title"].lower()))
    return rows

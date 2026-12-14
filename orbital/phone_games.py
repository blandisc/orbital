"""Los juegos que el iPhone puede bajar de la TV (NB4, plan de juegos integrados fase 1, 30 nov 2026).

**Por consola, no por juego** (IN3-A): todo lo de Game Boy Advance va a Delta, todo lo de GameCube a iCube, lo de Xbox a
DukeX, lo de Xbox 360 a XeniOS y lo de Switch a MeloNX. Así cada juego que copias a la TV aparece solo en el iPhone, con
su tamaño, y se baja solo el que tocas. Unos pocos juegos tienen además su propia app o sus reglas (`PHONE_GAMES`: God of
War III con Olympus; los de Switch con su app que arma la Mac). Las dos tablas son el espejo de `GameEngine.consoles` y
`PhoneGame.known` en `ios/OrbitalCore/.../GameEngines.swift`; `tests/test_phone_games.py` falla si no dicen lo mismo.

Un juego es uno o varios archivos: el iPhone baja cada uno por partes (HTTP Range) y sabe si cambió por la **huella**: el
sha256 de cada archivo, calculado una vez y guardado (`Fingerprints`). Copiar el juego a otro disco o que un antivirus lo
toque cambia la fecha, no la huella: el iPhone no vuelve a bajar 51 GB por eso. Nunca se manda la ruta de la TV: solo la
ruta relativa dentro del juego.
"""

from __future__ import annotations

import hashlib
import json
import logging
import os
import re
import struct
import threading
import time
import zipfile
from collections import OrderedDict
from collections.abc import Callable
from dataclasses import dataclass
from pathlib import Path

from .library.models import LibraryItem

log = logging.getLogger(__name__)


@dataclass(frozen=True)
class Console:
    """Una consola con app en el iPhone: qué app la abre y qué archivos de la TV lee esa app tal cual."""

    engine: str
    extensions: frozenset[str]


# sistema de la TV (`config.yaml › emulators › system`, como ES-DE) → la app del iPhone. Espejo de `GameEngine.consoles`.
CONSOLES: dict[str, Console] = {
    "gba": Console("delta", frozenset({".gba"})),
    "gb": Console("delta", frozenset({".gb"})),
    "gbc": Console("delta", frozenset({".gbc"})),
    "nds": Console("delta", frozenset({".nds"})),
    "gc": Console("icube", frozenset({".iso", ".gcm", ".rvz", ".ciso", ".gcz"})),
    "wii": Console("icube", frozenset({".iso", ".rvz", ".wbfs", ".ciso", ".gcz"})),
    "xbox": Console("dukex", frozenset({".iso", ".xiso"})),
    "xbox360": Console("xenios", frozenset({".iso", ".xex", ""})),  # "" = un paquete GOD (archivo sin extensión + .data)
    "switch": Console("nx", frozenset({".nsp", ".xci"})),
}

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

# La app de cada juego conocido (espejo del `engine:` de `PhoneGame.known`).
GAME_ENGINES: dict[str, str] = {"bf2": "dukex", "pikmin": "icube", "gow3": "olympus", "mps": "nx-mps", "mk8": "nx-mk8",
                                "lm3": "nx-lm3", "bo2": "xenios", "emerald": "delta"}

# Los que necesitan su «versión para iPhone» ya preparada en `<carpeta de config>/juegos-iphone/<id>/` (God of War III
# con la herramienta de Olympus). Si está, se manda esa. Si no, la TV dice cómo prepararlo.
NEEDS_PREP = {"gow3": "Se prepara con Olympus"}
# Los que van dentro de su propia app y se instalan desde la Mac a mano: nunca «Bajar». Vacío desde el 11 dic 2026: Mario
# Party Superstars tenía su app armada a mano, se borró del iPhone y la Mac ya no tenía con qué rearmarla; quedaba sin
# camino (la pantalla de carga decía «Bajar al iPhone» y ese botón no salía). Ahora es un Switch más: lo arma tu Mac.
FROM_MAC: dict[str, str] = {}
PREPARED_DIR = "juegos-iphone"


def is_switch(engine: str | None) -> bool:
    """Un juego de Switch: cada uno es su propia app que la Mac arma (`nx`, o `nx-<juego>` si ya tiene la suya, como el iPhone)."""
    return engine == "nx" or (engine or "").startswith("nx-")

MAX_FILES = 20_000  # God of War III trae ~7 800; más que esto no es un juego


class TooManyFiles(Exception):
    """El juego trae más archivos de los que el iPhone baja uno por uno: se dice, no se manda a medias."""


def _plain(text: str) -> str:
    import unicodedata

    folded = unicodedata.normalize("NFKD", text.replace("’", "'")).encode("ascii", "ignore").decode()
    return folded.lower()


def phone_id(title: str) -> str | None:
    """El juego conocido del iPhone que corresponde a este nombre de la TV («Pikmin (USA)» → pikmin)."""
    plain = _plain(title)
    return next((gid for gid, names in PHONE_GAMES.items() if any(n in plain for n in names)), None)


_SOURCE_SYSTEM = {"gamecube": "gc", "switch-eden": "switch", "switch-citron": "switch", "switch-sudachi": "switch"}


def system(item: LibraryItem) -> str:
    """El sistema del juego (gba, gc, switch…): el de su emulador; si no lo dice, el id del emulador («esde-gc» → gc)."""
    raw = (item.system or item.source or "").lower()
    raw = raw.removeprefix("esde-")
    return _SOURCE_SYSTEM.get(raw, raw)


@dataclass(frozen=True)
class Match:
    """Cómo se juega un juego de la TV en el iPhone. `phone`: el id conocido (con partida propia) o None."""

    phone: str | None
    engine: str
    console: str


def match(item: LibraryItem) -> Match | None:
    """El juego conocido manda (su app y su partida); si no, la regla de su consola. None: no se juega en el iPhone."""
    if item.category != "emulators":
        return None
    sys = system(item)
    if sys == "nds" and _zip_beside_nds(item):
        return None  # «X.zip» junto a «X.nds»: el iPhone baja el .nds; el mismo juego no va dos veces (DS-Z)
    known = phone_id(item.title)
    if known is not None:
        return Match(known, GAME_ENGINES[known], sys)
    console = CONSOLES.get(sys)
    return Match(None, console.engine, sys) if console else None


@dataclass(frozen=True)
class GameFile:
    path: str  # relativa al juego, con «/»
    size: int
    mtime: int
    source: Path
    origin: Path | None = None  # DS-Z: el .zip de la TV del que sale `source` (la copia ya extraída, o por extraer)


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
        if path.is_file():
            out.append((f"{prefix}{path.relative_to(folder).as_posix()}", path))
            if len(out) > MAX_FILES:
                raise TooManyFiles(f"Tiene más de {MAX_FILES:,} archivos".replace(",", " "))
    return out


def _raw_ok(m: Match, rom: Path) -> bool:
    """La app del iPhone lee este archivo de la TV tal cual (por su consola y su extensión)."""
    if m.phone in NEEDS_PREP or m.phone in FROM_MAC:
        return False
    extensions = set().union(*(c.extensions for c in CONSOLES.values()
                               if c.engine == m.engine or (is_switch(c.engine) and is_switch(m.engine))))
    if not extensions:
        return False
    if rom.is_dir():
        return m.engine in {"xenios", "icube"}  # una carpeta de Xbox 360 o un juego extraído de GameCube
    return rom.suffix.lower() in extensions


def game_files(item: LibraryItem, prepared: Path | None = None) -> list[GameFile]:
    """Lo que hay que bajar. Primero la versión para iPhone ya preparada (`prepared/<id>/`, entera); si no hay y la app
    del iPhone lee el archivo de la TV tal cual: un archivo suelto (ISO, GBA), una carpeta entera o un paquete de Xbox 360
    (el archivo más su carpeta «.data» de al lado). Si no, nada: no se manda algo que el iPhone no puede abrir.
    `TooManyFiles` si el juego trae más de `MAX_FILES`."""
    m = match(item)
    if m is None or m.phone in FROM_MAC:
        return []
    ready = prepared / m.phone if prepared and m.phone else None
    if ready is not None and ready.is_dir():
        return _stat(_walk(ready, ""))
    rom = _rom(item)
    if rom is not None and m.console == "nds" and rom.suffix.lower() == ".zip" and rom.is_file():
        return _zipped_nds(rom)
    if rom is None or not _raw_ok(m, rom):
        return []
    found: list[tuple[str, Path]]
    if rom.is_dir():
        found = _walk(rom, f"{rom.name}/")
    else:
        found = [(rom.name, rom)]
        data = rom.with_name(f"{rom.name}.data")
        if data.is_dir():
            found += _walk(data, f"{data.name}/")
        if is_switch(m.engine) and SWITCH_EXTRAS:
            found += switch_extras(item, rom)
    return _stat(found)


# --- Switch: la actualización y lo descargable (fase 7) ---------------------------------------------------------------
# En la TV viven aparte del juego: junto a él con otro número ([0100…800] la actualización) o donde Ryujinx guarda lo que
# instalaste (`games/<id>/updates.json` y `dlc.json`, que apuntan al archivo). Eden los mete a su memoria interna en
# pedazos que MeloNX no lee: ahí se pide dejarla junto al juego. Viajan en `updates/` y `dlc/` dentro del juego.

_SWITCH_VERSION = re.compile(r"\[v(\d+)\]", re.IGNORECASE)


def switch_ids(base: str) -> tuple[str, str]:
    """(el número de la actualización, el principio del de lo descargable) de un juego de Switch."""
    number = int(base, 16)
    update = f"{(number & ~0xFFF) | 0x800:016x}"
    dlc = f"{(number & ~0xFFF) + 0x1000:016x}"[:-3]
    return update, dlc


def _ryujinx_roots(item: LibraryItem) -> list[Path]:
    """Las carpetas de Ryujinx de este juego: la portátil junto a cada Ryujinx que lo abre y la de AppData."""
    roots: list[Path] = []
    for runner in item.runners:
        exe = Path(runner.argv[0]) if runner.argv else None
        if exe is not None and exe.is_absolute() and "ryujinx" in exe.name.lower():
            roots.append(exe.parent / "portable")
    appdata = os.environ.get("APPDATA")
    if appdata:
        roots.append(Path(appdata) / "Ryujinx")
    return roots


def _read_json(path: Path) -> object:
    try:
        return json.loads(path.read_text(encoding="utf-8"))
    except (OSError, ValueError):
        return None


def _newest(paths: list[Path]) -> Path | None:
    """La actualización más nueva: la de mayor [v…] en el nombre; si no lo dice, la más reciente."""
    def key(p: Path) -> tuple[int, float]:
        found = _SWITCH_VERSION.search(p.name)
        try:
            when = p.stat().st_mtime
        except OSError:
            when = 0.0
        return (int(found.group(1)) if found else -1, when)
    return max(paths, key=key) if paths else None


_NSP_CACHE: dict[str, tuple[int, list[tuple[str, Path]]]] = {}


def _switch_files_in(folder: Path) -> list[tuple[str, Path]]:
    """(Title ID, archivo) de los .nsp con número en una carpeta: se lee una vez mientras la carpeta no cambie (una carpeta
    con cientos de juegos no se recorre otra vez por cada juego)."""
    try:
        stamp = folder.stat().st_mtime_ns
    except OSError:
        return []
    key = str(folder)
    cached = _NSP_CACHE.get(key)
    if cached and cached[0] == stamp:
        return cached[1]
    found: list[tuple[str, Path]] = []
    try:
        with os.scandir(folder) as entries:
            for entry in entries:
                if not entry.name.lower().endswith(".nsp"):
                    continue
                number = _SWITCH_ID.search(entry.name)
                if number and entry.is_file():
                    found.append((number.group(1).lower(), Path(entry.path)))
    except OSError:
        return []
    _NSP_CACHE[key] = (stamp, found)
    return found


# Fase 7: la actualización y los extras viajan con el juego porque MeloNX ya los instala (`updates/`, `dlc/`, 1 dic 2026).
# Encenderlo cambia una vez la huella de cada juego de Switch que tenga extras: el iPhone lo ve como «cambió» y lo baja otra
# vez con su actualización. Apagado, el juego viaja solo (por si una versión de MeloNX deja de leerlos).
SWITCH_EXTRAS = True


def extras_of(files: list[GameFile]) -> dict:
    """Lo que viaja con un juego de Switch, como lo dicen la TV y el iPhone: el nombre de su actualización («» si no
    lleva) y cuántos extras."""
    return {"update": next((f.path.removeprefix("updates/") for f in files if f.path.startswith("updates/")), ""),
            "dlc": sum(1 for f in files if f.path.startswith("dlc/"))}


def switch_title_id(rom: Path) -> str | None:
    """El Title ID de un juego de Switch: el del nombre (`[0100…]`) o, si no lo trae (`Luigi's Mansion 3.nsp`), el de su
    boleto (`<rights id>.tik`) en la tabla del .nsp, que se lee sin llaves. None si no se sabe."""
    found = _SWITCH_ID.search(rom.name)
    if found:
        return found.group(1).lower()
    if rom.suffix.lower() != ".nsp":
        return None
    try:
        stamp = rom.stat().st_mtime_ns
    except OSError:
        return None
    cached = _PFS0_CACHE.get(str(rom))
    if cached and cached[0] == stamp:
        return cached[1]
    tid = _pfs0_title_id(rom)
    _PFS0_CACHE[str(rom)] = (stamp, tid)
    return tid


_PFS0_CACHE: dict[str, tuple[int, str | None]] = {}
_RIGHTS_TICKET = re.compile(r"^(01[0-9a-f]{14})[0-9a-f]{16}\.tik$")


def _pfs0_title_id(rom: Path) -> str | None:
    """Lee los nombres de la tabla PFS0 de un .nsp (cabecera, entradas de 0x18 y nombres): el boleto se llama como su
    rights id, cuyos primeros 16 dígitos son el Title ID. Si trae varios (el juego con su actualización), el del juego."""
    try:
        with rom.open("rb") as fh:
            head = fh.read(0x10)
            if len(head) < 0x10 or head[:4] != b"PFS0":
                return None
            count, names_size = struct.unpack_from("<II", head, 4)
            if not 0 < count <= 4096 or not 0 < names_size <= 1 << 20:
                return None
            table = fh.read(count * 0x18 + names_size)
    except OSError:
        return None
    if len(table) < count * 0x18 + names_size:
        return None
    names = table[count * 0x18:]
    ids: list[str] = []
    for i in range(count):
        at, = struct.unpack_from("<I", table, i * 0x18 + 0x10)
        if at >= len(names):
            continue
        end = names.find(b"\0", at)
        name = names[at:end if end >= 0 else len(names)].decode("ascii", "ignore").lower()
        found = _RIGHTS_TICKET.match(name)
        if found:
            ids.append(found.group(1))
    if not ids:
        return None
    bases = [t for t in ids if t.endswith("000")]
    return bases[0] if bases else f"{int(ids[0], 16) & ~0x1FFF:016x}"  # como Ryujinx: la de un extra (…7001) también da …6000


def switch_extras(item: LibraryItem, rom: Path) -> list[tuple[str, Path]]:
    """La actualización (una, la elegida en Ryujinx o la más nueva) y lo descargable de un juego de Switch. El Title ID,
    como el de su partida: del nombre o del .nsp y, si no (un .xci sin número en el nombre), de la ficha de Ryujinx."""
    base = switch_title_id(rom) or ryujinx_tid_by_name(item)
    if base is None:
        return []
    update_id, dlc_prefix = switch_ids(base)
    update: Path | None = None
    decided = False  # Ryujinx ya dijo cuál (o «ninguna»): manda sobre lo que haya junto al juego
    dlc: dict[str, Path] = {}
    for root in _ryujinx_roots(item):
        folder = root / "games" / base
        if not (folder / "updates.json").is_file() and not (folder / "dlc.json").is_file():
            continue
        chosen = _read_json(folder / "updates.json")
        if isinstance(chosen, dict) and "selected" in chosen:
            decided = True
            path = Path(str(chosen.get("selected") or ""))
            if chosen.get("selected") and path.is_file():
                update = path
        listed = _read_json(folder / "dlc.json")
        for entry in listed if isinstance(listed, list) else []:
            if not isinstance(entry, dict) or not entry.get("path"):
                continue
            ncas = entry.get("dlc_nca_list") or []
            if ncas and not any(isinstance(n, dict) and n.get("is_enabled", True) for n in ncas):
                continue
            path = Path(str(entry["path"]))
            if path.is_file():
                dlc.setdefault(path.name.lower(), path)
        break  # la primera Ryujinx que conoce el juego (la portátil antes que la de AppData): no se mezclan dos
    beside: list[Path] = []
    for number, path in _switch_files_in(rom.parent):
        if path == rom:
            continue
        if number == update_id:
            beside.append(path)
        elif number.startswith(dlc_prefix):
            dlc.setdefault(path.name.lower(), path)
    if not decided:
        update = _newest(beside)
    out = [(f"updates/{update.name}", update)] if update else []
    out += [(f"dlc/{path.name}", path) for _, path in sorted(dlc.items())]
    return out


def _stat(found: list[tuple[str, Path]]) -> list[GameFile]:
    files: list[GameFile] = []
    for rel, path in found:
        try:
            st = path.stat()
        except OSError:
            continue
        files.append(GameFile(rel, st.st_size, st.st_mtime_ns, path))
    return files


def find(files: list[GameFile], path: str) -> GameFile | None:
    """Solo un archivo de la lista: nada de «../» ni rutas de la TV."""
    return next((f for f in files if f.path == path), None)


# --- DS-Z: el .nds que viene dentro de un .zip (14 dic 2026) -----------------------------------------------------------
# melonDS abre en la TV un juego de DS comprimido en .zip; Delta, en el iPhone, quiere el .nds. Se saca una vez a una
# copia en la caché de Orbital (`%LOCALAPPDATA%\orbital\nds\<huella de la ruta del zip>.nds`; C6: antes iba junto al
# zip, en `.orbital-nds/`, y una carpeta de ROMs puede sincronizarse con la nube: 512 MB subiendo por una copia) y se
# reusa mientras el zip tenga el mismo tamaño y fecha (la copia lleva la fecha del zip). Si el zip cambia, se vuelve a
# sacar; lo que ya no tiene su zip se borra (`indice.json` dice de qué zip es cada copia). Nunca en la petición: la lista
# del iPhone solo lee el índice del zip; la primera vez que se pide la huella (al bajarlo, en Ajustes o para OneDrive) se
# saca en un hilo aparte, con prioridad baja (CPU y disco) y nunca con un juego o un video abierto (espera a que se
# cierre); mientras, la TV dice «preparando» como con un juego grande. La partida no cambia: junto al zip con su nombre
# (`<nombre del zip>.sav`, `save_slot_id`, la regla de siempre), y el .nds del iPhone se llama igual que ella.

LEGACY_NDS_DIR = ".orbital-nds"  # donde vivía la copia antes (junto al zip): se borra al sacarla de nuevo a la caché
NDS_ZIP_MAX = 512 * 1024 * 1024  # el cartucho de DS más grande pesa 512 MB: más que eso no es un juego de DS
NDS_CACHE_ROOT: Path | None = None  # None: %LOCALAPPDATA%\orbital\nds (las pruebas ponen una carpeta suya)
NDS_INDEX = "indice.json"
ZIP_INDEX_MAX = 256  # índices de zip recordados (LRU): una biblioteca enorme no crece la memoria sin fin
BUSY_RECHECK = 15.0  # s: con un juego o video abierto, cada cuánto se vuelve a mirar si ya se cerró


@dataclass(frozen=True)
class ZippedNds:
    member: str  # el nombre dentro del zip (solo para leerlo; nunca se usa para escribir)
    size: int


_ZIP_INDEX: OrderedDict[str, tuple[tuple[int, int], ZippedNds | None]] = OrderedDict()  # el último usado, al final
_zip_index_lock = threading.Lock()
_extract_lock = threading.Lock()
_extract_queue: dict[str, Path] = {}  # en orden: el zip sigue aquí mientras se extrae (no se pide dos veces)
_extract_failed: dict[str, tuple[int, int]] = {}  # zip → (tamaño, fecha) con que falló: no se reintenta igual
_extract_worker: threading.Thread | None = None


def _never_busy() -> bool:
    return False


_busy: Callable[[], bool] = _never_busy  # ¿hay un juego o un video abierto? (`set_busy`)


def set_busy(busy: Callable[[], bool]) -> None:
    """Quién dice si hay un juego o un video abierto (el servidor: `launcher.status() is not None`). Mientras, no se
    extrae: 512 MB de disco y CPU le quitarían fluidez."""
    global _busy
    _busy = busy


def _is_busy() -> bool:
    try:
        return bool(_busy())
    except Exception:  # noqa: BLE001 - si no se puede saber, se extrae (como antes)
        return False


def _wait_until_free() -> None:
    while _is_busy():
        time.sleep(BUSY_RECHECK)


def _background_priority() -> None:
    """El hilo que extrae, en segundo plano de verdad (Windows): CPU y disco bajos (THREAD_MODE_BACKGROUND_BEGIN); si no
    se deja, al menos CPU por debajo de lo normal. En otro sistema no hace nada. El hilo es solo de esto y se acaba al
    vaciarse la fila: no hace falta devolverle la prioridad."""
    if os.name != "nt":
        return
    try:
        import ctypes

        kernel32 = ctypes.windll.kernel32  # type: ignore[attr-defined]
        me = kernel32.GetCurrentThread()
        if not kernel32.SetThreadPriority(me, 0x00010000):  # THREAD_MODE_BACKGROUND_BEGIN
            kernel32.SetThreadPriority(me, -1)  # THREAD_PRIORITY_BELOW_NORMAL
    except (OSError, AttributeError):
        pass


def _stamp(path: Path) -> tuple[int, int] | None:
    try:
        st = path.stat()
    except OSError:
        return None
    return st.st_size, st.st_mtime_ns


def nds_in_zip(zip_path: Path) -> ZippedNds | None:
    """El .nds de un zip (el más grande si trae varios) leyendo solo su índice; None si no trae ninguno o es demasiado."""
    stamp = _stamp(zip_path)
    if stamp is None:
        return None
    key = str(zip_path)
    with _zip_index_lock:
        cached = _ZIP_INDEX.get(key)
        if cached and cached[0] == stamp:
            _ZIP_INDEX.move_to_end(key)
            return cached[1]
    found: ZippedNds | None = None
    try:
        with zipfile.ZipFile(zip_path) as archive:
            roms = [i for i in archive.infolist() if not i.is_dir() and i.filename.lower().endswith(".nds")]
        best = max(roms, key=lambda i: i.file_size, default=None)
        if best is not None and 0 < best.file_size <= NDS_ZIP_MAX:
            found = ZippedNds(best.filename, best.file_size)
    except (OSError, zipfile.BadZipFile, ValueError) as exc:
        log.info("No pude leer el índice de %s: %s", zip_path.name, exc)
    with _zip_index_lock:
        _ZIP_INDEX[key] = (stamp, found)
        _ZIP_INDEX.move_to_end(key)
        while len(_ZIP_INDEX) > ZIP_INDEX_MAX:
            _ZIP_INDEX.popitem(last=False)  # el que lleva más sin usarse
    return found


def nds_cache_root() -> Path:
    if NDS_CACHE_ROOT is not None:
        return NDS_CACHE_ROOT
    return Path(os.environ.get("LOCALAPPDATA") or Path.home()) / "orbital" / "nds"


def _zip_key(zip_path: Path) -> str:
    return hashlib.sha256(os.path.normcase(os.path.abspath(zip_path)).encode("utf-8")).hexdigest()[:24]


def nds_cache(zip_path: Path) -> Path:
    """Dónde vive la copia extraída: el nombre sale de la ruta del zip, nunca de lo que dice adentro (nada de «../»)."""
    return nds_cache_root() / f"{_zip_key(zip_path)}.nds"


def _zip_beside_nds(item: LibraryItem) -> bool:
    rom = _rom(item)
    return rom is not None and rom.suffix.lower() == ".zip" and rom.with_suffix(".nds").is_file()


def _zipped_nds(zip_path: Path) -> list[GameFile]:
    """El .nds de un zip como un archivo más del juego, con el tamaño de adentro y la fecha del zip."""
    found = nds_in_zip(zip_path)
    stamp = _stamp(zip_path)
    if found is None or stamp is None or zip_path.with_suffix(".nds").is_file():
        return []
    return [GameFile(f"{zip_path.stem}.nds", found.size, stamp[1], nds_cache(zip_path), origin=zip_path)]


def nds_extracted(f: GameFile) -> bool:
    """La copia extraída está y es la del zip de ahora (mismo tamaño que adentro, misma fecha que el zip)."""
    return _stamp(f.source) == (f.size, f.mtime)


def nds_extract_failed(zip_path: Path) -> bool:
    stamp = _stamp(zip_path)
    with _extract_lock:
        return _extract_failed.get(str(zip_path)) == stamp


def nds_extract_later(zip_path: Path) -> None:
    """Lo pide al hilo que extrae (uno a la vez: cien zips no abren cien hilos)."""
    global _extract_worker
    with _extract_lock:
        _extract_queue.setdefault(str(zip_path), zip_path)
        if _extract_worker is None or not _extract_worker.is_alive():
            _extract_worker = threading.Thread(target=_extract_work, name="orbital-ds-zip", daemon=True)
            _extract_worker.start()


def _extract_work() -> None:
    global _extract_worker
    _background_priority()
    while True:
        _wait_until_free()  # C6: con un juego o un video abierto, espera (el iPhone sigue viendo «preparando»)
        with _extract_lock:
            if not _extract_queue:
                _extract_worker = None
                return
            key, zip_path = next(iter(_extract_queue.items()))
        try:
            extract_nds(zip_path)
        except Exception:  # el hilo no se cae: el siguiente zip de la fila también espera
            log.exception("No pude sacar el .nds de %s", zip_path.name)
        finally:
            with _extract_lock:
                _extract_queue.pop(key, None)


def _read_index(root: Path) -> dict[str, str]:
    try:
        got = json.loads((root / NDS_INDEX).read_text(encoding="utf-8"))
    except (OSError, ValueError):
        return {}
    if not isinstance(got, dict):
        return {}
    return {k: v for k, v in got.items() if isinstance(k, str) and isinstance(v, str)}


def _write_index(root: Path, index: dict[str, str]) -> None:
    path = root / NDS_INDEX
    try:
        if not index:
            path.unlink(missing_ok=True)
            return
        tmp = path.with_suffix(".tmp")
        tmp.write_text(json.dumps(index, ensure_ascii=False, sort_keys=True), encoding="utf-8")
        tmp.replace(path)
    except OSError as exc:
        log.warning("No pude guardar el índice de las copias de DS: %s", exc)


def _remember(zip_path: Path) -> None:
    root = nds_cache_root()
    with _extract_lock:
        index = _read_index(root)
        index[_zip_key(zip_path)] = str(zip_path)
        _write_index(root, index)


def _drop_legacy(zip_path: Path) -> None:
    """La copia de antes, junto al zip (`.orbital-nds/<nombre>.nds`): ya no hace falta (y la carpeta, si quedó vacía)."""
    legacy = zip_path.parent / LEGACY_NDS_DIR
    if not legacy.is_dir():
        return
    for name in (f"{zip_path.stem}.nds", f".{zip_path.stem}.nds.part"):
        try:
            (legacy / name).unlink(missing_ok=True)
        except OSError:
            pass
    try:
        legacy.rmdir()  # solo si quedó vacía
    except OSError:
        pass


def extract_nds(zip_path: Path) -> Path | None:
    """Saca el .nds del zip a su copia (primero a un «.part» y luego se renombra: nunca queda uno a medias con el nombre
    bueno). Devuelve la copia, o None si no se pudo (se anota para no reintentar con el mismo zip). Si a medias se abre
    un juego o un video, se detiene hasta que se cierre."""
    found = nds_in_zip(zip_path)
    stamp = _stamp(zip_path)
    if found is None or stamp is None:
        return None
    target = nds_cache(zip_path)
    if _stamp(target) == (found.size, stamp[1]):
        return target
    part = target.with_name(f".{target.name}.part")
    try:
        target.parent.mkdir(parents=True, exist_ok=True)
        written = 0
        with zipfile.ZipFile(zip_path) as archive, archive.open(found.member) as src, part.open("wb") as out:
            while chunk := src.read(_CHUNK):
                written += len(chunk)
                if written > found.size or written > NDS_ZIP_MAX:
                    raise ValueError("trae más de lo que dice su índice")
                out.write(chunk)
                _wait_until_free()
        if written != found.size:
            raise ValueError("trae menos de lo que dice su índice")
        if _stamp(zip_path) != stamp:
            raise OSError("el zip cambió mientras se extraía")
        os.utime(part, ns=(stamp[1], stamp[1]))
        os.replace(part, target)
    except (OSError, ValueError, RuntimeError, NotImplementedError, zipfile.BadZipFile, EOFError) as exc:
        log.warning("No pude sacar el .nds de %s: %s", zip_path.name, exc)
        part.unlink(missing_ok=True)
        with _extract_lock:
            _extract_failed[str(zip_path)] = stamp
        return None
    _remember(zip_path)
    _drop_legacy(zip_path)
    clean_nds_cache()
    return target


def _stale_copy(key: str, zip_text: str | None) -> bool:
    if not zip_text:
        return True  # no sale en el índice: no se sabe de qué zip es
    zip_path = Path(zip_text)
    if zip_path.is_file():
        return zip_path.with_suffix(".nds").is_file()  # ya tiene su .nds suelto al lado: el iPhone baja ese
    return zip_path.parent.is_dir()  # la carpeta está y el zip no: se borró (un disco desconectado no cuenta)


def clean_nds_cache(root: Path | None = None) -> None:
    """Borra de la caché lo que ya no tiene su zip (o ya tiene su .nds suelto al lado), lo que no sale en el índice y lo
    que quedó a medias. Un zip en un disco desconectado (su carpeta no está) no cuenta como borrado: su copia se queda."""
    root = root or nds_cache_root()
    try:
        inside = list(os.scandir(root))
    except OSError:
        return
    with _extract_lock:
        busy = {_zip_key(Path(z)) for z in _extract_queue}
        index = _read_index(root)
        keep: dict[str, str] = {}
        for entry in inside:
            name = entry.name.lower()
            if name.endswith(".nds.part"):
                stale = name[1:-len(".nds.part")] not in busy
            elif name.endswith(".nds"):
                key = name[:-4]
                stale = _stale_copy(key, index.get(key))
                if not stale:
                    keep[key] = index[key]
            else:
                continue
            if stale:
                try:
                    os.remove(entry.path)
                except OSError:
                    pass
        if keep != index:
            _write_index(root, keep)
    try:
        root.rmdir()  # solo si quedó vacía
    except OSError:
        pass

# --- Paquetes de archivos chicos (fase 4, 1 dic 2026) -------------------------------------------------------------------
# God of War III trae ~7 800 archivos y una carpeta de PS3 o Xbox 360, miles. Por Funnel cada petición cuesta casi un
# segundo aunque el archivo pese 2 KB: los chicos viajan juntos en paquetes. Un paquete es un tar sin comprimir (ustar)
# que la TV arma al vuelo de los archivos de siempre: no ocupa disco en la TV, se baja por partes (Range) como cualquier
# archivo y el iPhone lo abre en la carpeta del juego revisando el sha256 de cada archivo de adentro. Solo se usan si el
# iPhone los pide (`?packs=1`): las versiones de antes siguen bajando archivo por archivo.

PACK_DIR = "orbital-paquetes"
PACK_FILE_MAX = 16 * 1024 * 1024  # un archivo de menos de esto va en paquete; más pesado, solo (la petición ya no pesa)
PACK_MAX = 128 * 1024 * 1024  # lo que pesa un paquete como mucho (el iPhone lo abre en menos de un segundo)
PACK_MIN_FILES = 64  # un juego con menos archivos va archivo por archivo
PACK_FORMAT = "tar1"  # si cambia cómo se arman, cambia la huella del juego y el iPhone pide la lista otra vez
_BLOCK = 512


@dataclass(frozen=True)
class Pack:
    path: str  # «orbital-paquetes/001.tar»: nunca se escribe así en el iPhone, solo es su nombre para pedirlo
    members: tuple[GameFile, ...]
    size: int  # lo que pesa el tar entero (encabezados y relleno incluidos)


def _tar_name(path: str) -> tuple[bytes, bytes] | None:
    """El nombre en el encabezado ustar: hasta 100 bytes, o un prefijo de hasta 155 cortado en una «/». None si no cabe
    (ese archivo va solo, fuera de los paquetes)."""
    raw = path.encode("utf-8")
    if len(raw) <= 100:
        return b"", raw
    for cut in range(len(raw) - 1, 0, -1):
        if raw[cut:cut + 1] == b"/" and cut <= 155 and len(raw) - cut - 1 <= 100:
            return raw[:cut], raw[cut + 1:]
    return None


def tar_header(path: str, size: int) -> bytes:
    """Un encabezado ustar fijo: sin fecha, dueño ni permisos de la TV (el mismo archivo da siempre el mismo paquete)."""
    split = _tar_name(path)
    if split is None:
        raise ValueError(f"Nombre largo para un paquete: {path}")
    prefix, name = split
    head = bytearray(_BLOCK)

    def put(at: int, width: int, value: bytes) -> None:
        head[at:at + len(value[:width])] = value[:width]

    put(0, 100, name)
    put(100, 8, b"0000644\0")
    put(108, 8, b"0000000\0")
    put(116, 8, b"0000000\0")
    put(124, 12, f"{size:011o}\0".encode())
    put(136, 12, b"00000000000\0")
    put(148, 8, b"        ")
    head[156] = ord("0")
    put(257, 6, b"ustar\0")
    put(263, 2, b"00")
    put(345, 155, prefix)
    put(148, 8, f"{sum(head):06o}\0 ".encode())
    return bytes(head)


def _padded(size: int) -> int:
    return (size + _BLOCK - 1) // _BLOCK * _BLOCK


def packs(files: list[GameFile]) -> list[Pack]:
    """Los paquetes de un juego (en el orden de la lista, siempre los mismos para los mismos archivos)."""
    small = [f for f in files if f.size < PACK_FILE_MAX and _tar_name(f.path) is not None]
    if len(files) < PACK_MIN_FILES or len(small) < 2:
        return []
    out: list[Pack] = []
    group: list[GameFile] = []
    size = 0

    def close() -> None:
        if group:
            out.append(Pack(f"{PACK_DIR}/{len(out) + 1:03d}.tar", tuple(group), size + 2 * _BLOCK))

    for f in small:
        piece = _BLOCK + _padded(f.size)
        if group and size + piece + 2 * _BLOCK > PACK_MAX:
            close()
            group, size = [], 0
        group.append(f)
        size += piece
    close()
    return out


def loose(files: list[GameFile], game_packs: list[Pack]) -> list[GameFile]:
    """Los archivos que van solos (no están en ningún paquete)."""
    packed = {m.path for p in game_packs for m in p.members}
    return [f for f in files if f.path not in packed]


def find_pack(game_packs: list[Pack], path: str) -> Pack | None:
    return next((p for p in game_packs if p.path == path), None)


def pack_digest(pack: Pack, prints: Fingerprints) -> str | None:
    """La huella de un paquete: la de lo que lleva adentro (ruta, tamaño y sha256 de cada archivo). No se lee el tar: el
    iPhone revisa cada archivo de adentro al abrirlo."""
    digest = hashlib.sha256(PACK_FORMAT.encode())
    for f in pack.members:
        sha = prints.sha(f)
        if sha is None:
            return None
        digest.update(f"{f.path}\0{f.size}\0{sha}\n".encode())
    return digest.hexdigest()


def game_version(prints: Fingerprints, files: list[GameFile], with_packs: bool) -> str | None:
    """La huella del juego. Con paquetes, también dice cómo se armaron: si la TV los arma distinto, el iPhone no sigue un
    paquete a medias con otro contenido. Sin paquetes es la de siempre."""
    version = prints.version(files)
    if version is None or not with_packs or not packs(files):
        return version
    return hashlib.sha256(f"{version}\0{PACK_FORMAT}\0{PACK_FILE_MAX}\0{PACK_MAX}".encode()).hexdigest()[:32]


def _segments(pack: Pack) -> list[tuple[int, int, bytes | GameFile]]:
    """(inicio, largo, encabezado o archivo) de cada pedazo del tar; el relleno a 512 y el final son ceros."""
    out: list[tuple[int, int, bytes | GameFile]] = []
    at = 0
    for f in pack.members:
        out.append((at, _BLOCK, tar_header(f.path, f.size)))
        at += _BLOCK
        out.append((at, f.size, f))
        at += _padded(f.size)
    return out


def read_pack(pack: Pack, start: int, end: int, chunk: int = 4 * 1024 * 1024):
    """Los bytes [start, end) del paquete, por pedazos. Si un archivo cambió de tamaño mientras se arma, OSError: el iPhone
    lo nota por el tamaño o el sha256 y pide la lista otra vez."""
    pos = start
    for seg_start, length, what in _segments(pack):
        seg_end = seg_start + (length if isinstance(what, bytes) else _padded(length))
        if seg_end <= pos or pos >= end:
            continue
        if isinstance(what, bytes):
            take = what[pos - seg_start:min(end, seg_end) - seg_start]
            pos += len(take)
            yield take
            continue
        data_end = seg_start + length
        if pos < data_end:
            with what.source.open("rb") as fh:
                fh.seek(pos - seg_start)
                while pos < min(end, data_end):
                    piece = fh.read(min(chunk, min(end, data_end) - pos))
                    if not piece:
                        raise OSError(f"{what.path} se acortó mientras se armaba el paquete")
                    pos += len(piece)
                    yield piece
        if pos < min(end, seg_end):  # relleno a 512
            pad = min(end, seg_end) - pos
            pos += pad
            yield bytes(pad)
    if pos < end:  # los dos bloques en ceros del final
        yield bytes(end - pos)


def pack_bytes(pack: Pack, start: int = 0, end: int | None = None) -> bytes:
    return b"".join(read_pack(pack, start, pack.size if end is None else end))


@dataclass(frozen=True)
class Unit:
    """Lo que se baja o se sube de una vez: un archivo suelto o un paquete. Lo usa la copia en OneDrive (`game_cloud`)."""

    path: str
    size: int
    sha256: str
    file: GameFile | None = None
    pack: Pack | None = None

    def read(self, start: int, end: int) -> bytes:
        if self.pack is not None:
            return pack_bytes(self.pack, start, end)
        assert self.file is not None
        with self.file.source.open("rb") as fh:
            fh.seek(start)
            return fh.read(end - start)


def units(files: list[GameFile], prints: Fingerprints) -> list[Unit]:
    """Los paquetes y los archivos sueltos de un juego, con su huella (vacía si falta calcularla)."""
    game_packs = packs(files)
    out = [Unit(p.path, p.size, pack_digest(p, prints) or "", pack=p) for p in game_packs]
    out += [Unit(f.path, f.size, prints.sha(f) or "", file=f) for f in loose(files, game_packs)]
    return out


# --- La huella: sha256 por archivo, una vez ----------------------------------------------------------------------------

_CHUNK = 4 * 1024 * 1024
INLINE_BYTES = 256 * 1024 * 1024  # menos que esto se calcula en el momento (por petición, sumando juegos); más, en segundo plano
SAVE_EVERY = 10.0  # segundos entre guardados de la libreta mientras el hilo de fondo calcula


def sha256_file(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as fh:
        while chunk := fh.read(_CHUNK):
            digest.update(chunk)
    return digest.hexdigest()


class Fingerprints:
    """El sha256 de cada archivo de juego, guardado en un JSON junto a config.yaml (`huellas-juegos.json`).

    Se reusa mientras el archivo tenga el mismo tamaño y fecha. Si la fecha cambió (una copia, un antivirus) se vuelve a
    calcular, pero la huella del juego solo cambia si cambió el contenido. Los juegos grandes se calculan en un hilo
    aparte: mientras, la TV contesta «preparando» con cuánto lleva."""

    def __init__(self, path: Path | None = None):
        self.path = path
        self.lock = threading.Lock()
        self.save_lock = threading.Lock()  # la petición y el hilo de fondo no escriben el archivo a la vez
        self.saved_at = 0.0
        self.known: dict[str, dict] = {}
        self.failed: dict[str, tuple[int, int]] = {}  # lo que no se pudo leer (tamaño, fecha): no se reintenta igual
        self.pending: dict[str, GameFile] = {}
        self.done_bytes = 0
        self.worker: threading.Thread | None = None
        if path is not None:
            try:
                self.known = json.loads(path.read_text(encoding="utf-8"))
            except (OSError, ValueError):
                self.known = {}

    @staticmethod
    def _key(f: GameFile) -> str:
        return str(f.source)

    def sha(self, f: GameFile) -> str | None:
        if f.origin is not None and not nds_extracted(f):
            return None  # DS-Z: sin su copia extraída al día no hay qué mandar, aunque se sepa la huella de antes
        with self.lock:
            hit = self.known.get(self._key(f))
        if hit and hit.get("size") == f.size and hit.get("mtime") == f.mtime:
            return hit.get("sha256")
        return None

    def _store(self, f: GameFile, sha: str) -> None:
        with self.lock:
            self.known[self._key(f)] = {"size": f.size, "mtime": f.mtime, "sha256": sha}

    def save(self) -> None:
        if self.path is None:
            return
        with self.save_lock:
            with self.lock:
                snapshot = dict(self.known)
            text = json.dumps(snapshot, ensure_ascii=False)
            try:
                self.path.parent.mkdir(parents=True, exist_ok=True)
                tmp = self.path.with_suffix(".tmp")
                tmp.write_text(text, encoding="utf-8")
                tmp.replace(self.path)
                self.saved_at = time.monotonic()
            except OSError as exc:
                log.warning("No se pudo guardar la huella de los juegos: %s", exc)

    def _failed(self, f: GameFile) -> bool:
        with self.lock:
            return self.failed.get(self._key(f)) == (f.size, f.mtime)

    def _fail(self, f: GameFile, exc: OSError) -> None:
        log.warning("Huella de %s: %s", f.path, exc)
        with self.lock:
            self.failed[self._key(f)] = (f.size, f.mtime)

    def unreadable(self, files: list[GameFile]) -> bool:
        """Algún archivo no se pudo leer (disco desconectado, sin permiso): se dice, no se queda «preparando»."""
        return any(self._failed(f) for f in files)

    def retry_failed(self) -> None:
        with self.lock:
            self.failed.clear()
        with _extract_lock:
            _extract_failed.clear()

    def missing_bytes(self, files: list[GameFile]) -> int:
        return sum(f.size for f in files if self.sha(f) is None and not self._failed(f))

    def ensure(self, files: list[GameFile], inline_limit: int = INLINE_BYTES) -> tuple[int, int]:
        """Que cada archivo tenga su sha256. Lo chico (hasta `inline_limit`), ya; lo grande, en segundo plano. Devuelve
        (bytes listos, total)."""
        # DS-Z: el .nds de un .zip se extrae en su propio hilo; mientras, el juego está «preparando» como con la huella.
        waiting = {f.source for f in files if f.origin is not None and not nds_extracted(f)}
        for f in files:
            if f.origin is not None and f.source in waiting and not self._failed(f):
                if nds_extract_failed(f.origin):
                    self._fail(f, OSError(f"No se pudo sacar el .nds de {f.origin.name}"))
                else:
                    nds_extract_later(f.origin)
        missing = [f for f in files if self.sha(f) is None and not self._failed(f) and f.source not in waiting]
        total = sum(f.size for f in files)
        if not missing:
            return sum(f.size for f in files if self.sha(f) is not None), total
        if sum(f.size for f in missing) <= inline_limit:
            for f in missing:
                try:
                    self._store(f, sha256_file(f.source))
                except OSError as exc:
                    self._fail(f, exc)
            self.save()
            return sum(f.size for f in files if self.sha(f) is not None), total
        with self.lock:
            for f in missing:
                self.pending.setdefault(self._key(f), f)
            if self.worker is None or not self.worker.is_alive():
                self.worker = threading.Thread(target=self._work, name="huellas-juegos", daemon=True)
                self.worker.start()
        ready = sum(f.size for f in files if self.sha(f) is not None)
        return ready, total

    def _work(self) -> None:
        while True:
            with self.lock:
                if not self.pending:
                    self.worker = None
                    return
                key, f = next(iter(self.pending.items()))
            try:
                if self.sha(f) is None:
                    self._store(f, sha256_file(f.source))
            except OSError as exc:
                self._fail(f, exc)
            with self.lock:
                self.pending.pop(key, None)
                last = not self.pending
            # Guardar cada 10 s y al final: con miles de archivos (God of War III, 7 800) no se reescribe el JSON por cada uno.
            if last or time.monotonic() - self.saved_at > SAVE_EVERY:
                self.save()

    def version(self, files: list[GameFile]) -> str | None:
        """La huella del juego: cambia si se agrega, quita, renombra o cambia el contenido de un archivo. Solo la fecha,
        no. None mientras falte calcular algún archivo."""
        digest = hashlib.sha256()
        for f in files:
            sha = self.sha(f)
            if sha is None:
                return None
            digest.update(f"{f.path}\0{f.size}\0{sha}\n".encode())
        return digest.hexdigest()[:32]


_shared: dict[Path, Fingerprints] = {}
_shared_lock = threading.Lock()


def fingerprints(config_dir: Path) -> Fingerprints:
    """Una sola libreta de huellas por carpeta de config: la usan el puerto del iPhone y Ajustes de la TV."""
    path = config_dir / "huellas-juegos.json"
    with _shared_lock:
        if path not in _shared:
            _shared[path] = Fingerprints(path)
        return _shared[path]


# --- Abrir directo en el juego ------------------------------------------------------------------------------------------

_SWITCH_ID = re.compile(r"\[(01[0-9a-fA-F]{14})\]")
_XISO_MAGIC = b"MICROSOFT*XBOX*MEDIA"
_XISO_OFFSETS = (0, 0x18300000, 0x0FD90000, 0x02080000)  # una imagen limpia y las de redump (XGD1, XGD2, XGD3)


def _gamecube_id(rom: Path) -> str | None:
    """Las 6 letras al principio de un disco de GameCube o Wii (GPIE01 = Pikmin): iCube abre directo con ellas."""
    if rom.suffix.lower() not in {".iso", ".gcm"}:
        return None
    try:
        with rom.open("rb") as fh:
            head = fh.read(0x20)
    except OSError:
        return None
    if len(head) < 0x20:
        return None
    magic_gc, magic_wii = head[0x1C:0x20], head[0x18:0x1C]
    if magic_gc != b"\xc2\x33\x9f\x3d" and magic_wii != b"\x5d\x1c\x9e\xa3":
        return None
    gid = head[:6].decode("ascii", "ignore")
    return gid if re.fullmatch(r"[A-Z0-9]{6}", gid) else None


def _xiso_title_id(rom: Path) -> str | None:
    """El Title ID de un juego de Xbox (el que DukeX usa en `dukex://launch?titleid=`), leído de `default.xbe`."""
    try:
        with rom.open("rb") as fh:
            for base in _XISO_OFFSETS:
                fh.seek(base + 0x10000)
                head = fh.read(0x20)
                if head[:20] != _XISO_MAGIC:
                    continue
                root_sector, root_size = struct.unpack_from("<II", head, 0x14)
                if not 0 < root_size <= 1 << 20:
                    return None
                fh.seek(base + root_sector * 2048)
                table = fh.read(root_size)
                entry = _xiso_find(table, b"default.xbe")
                if entry is None:
                    return None
                fh.seek(base + entry * 2048)
                xbe = fh.read(0x1000)
                if xbe[:4] != b"XBEH":
                    return None
                image_base, = struct.unpack_from("<I", xbe, 0x104)
                cert_addr, = struct.unpack_from("<I", xbe, 0x118)
                offset = cert_addr - image_base
                if offset < 0:
                    return None
                if offset + 12 > len(xbe):
                    fh.seek(base + entry * 2048 + offset)
                    cert = fh.read(12)
                    offset, xbe = 0, cert
                title_id, = struct.unpack_from("<I", xbe, offset + 8)
                return f"{title_id:08X}"
    except (OSError, struct.error):
        return None
    return None


def _xiso_find(table: bytes, name: bytes) -> int | None:
    """Busca un archivo en la raíz de un disco de Xbox (un árbol binario de entradas): su primer sector."""
    seen: set[int] = set()
    stack = [0]
    while stack:
        at = stack.pop()
        if at in seen or at + 14 > len(table):
            continue
        seen.add(at)
        left, right, sector, _size, _attr, length = struct.unpack_from("<HHIIBB", table, at)
        if left == 0xFFFF:
            continue
        if table[at + 14:at + 14 + length].lower() == name:
            return sector
        stack += [o * 4 for o in (left, right) if o]
    return None


def launch_hint(item: LibraryItem, m: Match) -> str | None:
    """Lo que la app del iPhone necesita para abrir directo en este juego: el id del disco (iCube), el Title ID (DukeX,
    MeloNX). None: la app abre en su lista."""
    rom = _rom(item)
    if rom is None or rom.is_dir():
        return None
    if m.engine == "icube":
        return _gamecube_id(rom)
    if m.engine == "dukex":
        return _xiso_title_id(rom)
    if is_switch(m.engine):
        return switch_title_id(rom)
    return None


# --- Ajustes › Jugar › Juegos en tu iPhone ------------------------------------------------------------------------------


def summary(items: list[LibraryItem], prepared: Path | None, prints: Fingerprints | None = None) -> list[dict]:
    """Un renglón por juego de la TV que se juega en el iPhone: si está listo para bajar, cuánto pesa y su huella. Lo que
    falta preparar dice cómo; lo que no se puede, por qué (no se esconde)."""
    prints = prints or Fingerprints()
    rows: list[dict] = []
    seen: set[str] = set()
    budget = INLINE_BYTES
    for item in items:
        m = match(item)
        if m is None:
            continue
        key = m.phone or item.id
        if key in seen:
            continue
        seen.add(key)
        problem, how = "", ""
        try:
            files = game_files(item, prepared)
        except TooManyFiles as exc:
            files, problem, how = [], "demasiados", f"{exc}: júntalos en un paquete o prepáralo en «juegos-iphone»"
        if not files and not problem:
            problem = "mac" if m.phone in FROM_MAC else "preparar"
            how = FROM_MAC.get(m.phone or "") or NEEDS_PREP.get(m.phone or "") or "La app del iPhone no lee este archivo"
        if files:
            # Lo que se calcula en el momento suma por llamada: la primera vez, cientos de juegos chicos no detienen la TV.
            missing = prints.missing_bytes(files)
            inline = budget if missing <= budget else 0
            ready, total = prints.ensure(files, inline_limit=inline)
            budget -= missing if inline else 0
        else:
            ready, total = 0, 0
        if files and prints.unreadable(files):
            problem, how = "preparar", "No pude leer un archivo en la TV: revisa el disco y toca «Revisar ahora»"
        state = problem or ("listo" if ready >= total else "huella")
        rows.append({"id": item.id, "phone": m.phone, "engine": m.engine, "title": item.title, "state": state,
                     "prepared": bool(prepared and m.phone and (prepared / m.phone).is_dir()),
                     "size": total, "files": len(files), "version": prints.version(files) or "" if files else "",
                     **extras_of(files),
                     "how": how})
    order = {"listo": 0, "huella": 1}
    rows.sort(key=lambda r: (order.get(r["state"], 2), r["title"].lower()))
    return rows


# Partidas por consola (2 dic 2026): como las descargas (IN3-A), cada juego de Game Boy, GBA y DS trae su partida sin que
# nadie la anote en config.yaml. mGBA (y melonDS) la guardan junto al juego con el mismo nombre y `.sav`; Delta usa el mismo
# formato. Antes solo pasaban los 8 juegos de `saves:` y Kirby se quedó sin su partida en el iPhone nuevo.
SAVE_NEXT_TO_ROM = frozenset({"gba", "gb", "gbc", "nds"})


def save_slot_id(item: LibraryItem) -> str | None:
    """El lugar automático de la partida de un juego, o None si su consola no guarda junto al juego."""
    rom = _rom(item)
    if system(item) not in SAVE_NEXT_TO_ROM or rom is None or not rom.is_file():
        return None
    slug = re.sub(r"[^a-z0-9]+", "-", _plain(rom.stem)).strip("-")[:60]
    return f"{system(item)}-{slug}" if slug else None


def _auto_save(item: LibraryItem):
    """El lugar automático de la partida de un juego (`SaveConfig`), según su consola; None si no se sabe dónde guarda.

    - GB, GBC, GBA, DS: `<nombre del ROM>.sav` junto al ROM (mGBA, melonDS).
    - GameCube: en la tarjeta de memoria de Dolphin (carpeta GCI), los archivos con el código del disco (`01-GPIE-…`).
    - Wii: en la NAND de Dolphin, la carpeta de datos de su código (`Wii/title/00010000/<hex>/data`), si ya se jugó en la TV.
    - Switch: la carpeta de Ryujinx que su índice (`imkvdb.arc`) da a ese Title ID, con «1» como espejo de «0».
    """
    import glob

    from .saves import SaveConfig

    rom = _rom(item)
    if rom is None or not rom.is_file():
        return None
    sys_ = system(item)
    slot_id = save_slot_id(item)
    if sys_ in SAVE_NEXT_TO_ROM and slot_id:
        return SaveConfig(id=slot_id, name=item.title, root=str(rom.parent), include=[glob.escape(rom.stem) + ".sav"])
    if sys_ == "gc":
        game = gc_game_id(rom)
        card = _dolphin_card(item, game) if game else None
        if game and card is not None:
            return SaveConfig(id=f"gc-{game.lower()}", name=item.title, root=str(card),
                              include=[f"*-{glob.escape(game[:4])}-*.gci"])
    if sys_ == "wii":
        game = gc_game_id(rom)
        user = _dolphin_user(item) if game else None
        if game and user is not None:
            # Dolphin guarda cada juego de Wii en su NAND: `Wii/title/00010000/<código de 4 letras en hex>/data`.
            folder = user / "Wii" / "title" / "00010000" / game[:4].encode().hex() / "data"
            if folder.is_dir():
                return SaveConfig(id=f"wii-{game.lower()}", name=item.title, root=str(folder), include=["**"])
    if sys_ == "switch":
        tid = switch_title_id(rom) or ryujinx_tid_by_name(item)
        folder = _ryujinx_save(item, tid) if tid else None
        if folder is not None:
            return SaveConfig(id=f"switch-{tid}", name=item.title, root=str(folder), include=["0/**"], mirror={"1": "0"})
    return None


def auto_saves(items) -> list:
    """Los lugares automáticos de los juegos de la biblioteca (`SaveConfig`): uno por juego cuya consola sabe dónde guarda.
    Así un juego nuevo trae su partida sin anotarlo en `saves:` (Fer, 2 dic 2026: «que no esté hecho a la medida»)."""
    out, seen = [], set()
    for item in items:
        if item.category != "emulators":
            continue
        slot = _auto_save(item)
        if slot is None or slot.id in seen:
            continue
        seen.add(slot.id)
        out.append(slot)
    return out


# GameCube: el código del disco (6 letras: juego, región, editor) está al principio de la imagen; en .ciso después de su
# tabla de bloques (0x8000) y en .rvz/.wia en la copia de la cabecera del disco (0x58). .gcz va comprimido: no se sabe.
_GC_ID = re.compile(rb"^[A-Z0-9]{6}$")
_GC_REGION = {"E": "USA", "J": "JAP"}  # lo demás (P, D, F, S, I…) es EUR, como en Dolphin


def gc_game_id(rom: Path) -> str | None:
    try:
        with rom.open("rb") as fh:
            head = fh.read(4)
            suffix = rom.suffix.lower()
            offset = (0x58 if head in (b"RVZ\x01", b"WIA\x01") else 0x8000 if suffix == ".ciso" else
                      0x200 if suffix == ".wbfs" else 0 if suffix in (".iso", ".gcm") else None)
            if offset is None:
                return None
            fh.seek(offset)
            game = fh.read(6)
    except OSError:
        return None
    return game.decode() if _GC_ID.match(game) else None


def _dolphin_users(item: LibraryItem) -> list[Path]:
    """Las carpetas de usuario de Dolphin posibles: la del Dolphin portátil que abre el juego (con `portable.txt`) y la de
    AppData."""
    users = []
    for runner in item.runners:
        exe = Path(runner.argv[0]) if runner.argv else None
        if exe is not None and exe.is_absolute() and "dolphin" in exe.name.lower() and (exe.parent / "portable.txt").exists():
            users.append(exe.parent / "User")
    appdata = os.environ.get("APPDATA")
    if appdata:
        users.append(Path(appdata) / "Dolphin Emulator")
    return users


def _dolphin_card(item: LibraryItem, game: str) -> Path | None:
    """La carpeta de la tarjeta A de Dolphin para la región del juego. None si ninguna existe."""
    region = _GC_REGION.get(game[3], "EUR")
    return next((u / "GC" / region / "Card A" for u in _dolphin_users(item) if (u / "GC").is_dir()), None)


def _dolphin_user(item: LibraryItem) -> Path | None:
    """La carpeta de usuario de Dolphin que tiene la NAND de Wii. None si ninguna."""
    return next((u for u in _dolphin_users(item) if (u / "Wii").is_dir()), None)


def _ryujinx_save(item: LibraryItem, tid: str) -> Path | None:
    """La carpeta de la partida de un juego en Ryujinx: su índice dice qué número de partida tiene cada Title ID (cambia
    de una instalación a otra: en la Lenovo Mario Kart 8 es «…0e» y Luigi's Mansion 3 «…07»)."""
    for root in _ryujinx_roots(item):
        save_id = ryujinx_save_id(root / "bis/system/save/8000000000000000/0/imkvdb.arc", tid)
        if save_id is not None:
            folder = root / "bis/user/save" / f"{save_id:016x}"
            if folder.is_dir():
                return folder
    return None


def _name_key(text: str) -> str:
    return re.sub(r"[^a-z0-9]+", "", _plain(text))


def ryujinx_tid_by_name(item: LibraryItem) -> str | None:
    """El Title ID de un juego que no lo trae en el nombre ni se lee sin llaves (un .xci: su tabla va cifrada): el de la
    ficha que Ryujinx guarda de cada juego que abrió (`games/<Title ID>/gui/metadata.json`, «title»), si el nombre
    coincide sin contar signos («Super Smash Bros. Ultimate» = «Super Smash Bros Ultimate.xci»)."""
    wanted = {_name_key(item.title)}
    rom = _rom(item)
    if rom is not None:
        wanted.add(_name_key(rom.stem))
    for root in _ryujinx_roots(item):
        games = root / "games"
        try:
            entries = list(games.iterdir())
        except OSError:
            continue
        for entry in entries:
            if not re.fullmatch(r"[0-9a-fA-F]{16}", entry.name):
                continue
            meta = _read_json(entry / "gui/metadata.json")
            title = meta.get("title") if isinstance(meta, dict) else None
            if isinstance(title, str) and _name_key(title) in wanted:
                return entry.name.lower()
    return None


def ryujinx_save_id(index: Path, tid: str) -> int | None:
    """Lee `imkvdb.arc` («IMKV», y por entrada «IMEN», tamaño de llave y de valor, llave, valor). La llave empieza con el
    Program ID y en 0x20 trae el tipo (1 = de la cuenta); el valor empieza con el número de la partida."""
    try:
        data = index.read_bytes()
        program = int(tid, 16)
    except (OSError, ValueError):
        return None
    if data[:4] != b"IMKV" or len(data) < 12:
        return None
    (count,) = struct.unpack_from("<I", data, 8)
    pos, device = 12, None
    for _ in range(min(count, 100_000)):
        if data[pos:pos + 4] != b"IMEN" or pos + 12 > len(data):
            return None
        key_size, value_size = struct.unpack_from("<II", data, pos + 4)
        key, value = data[pos + 12:pos + 12 + key_size], data[pos + 12 + key_size:pos + 12 + key_size + value_size]
        pos += 12 + key_size + value_size
        if len(key) < 0x21 or len(value) < 8 or struct.unpack_from("<Q", key, 0)[0] != program:
            continue
        save_id, kind = struct.unpack_from("<Q", value, 0)[0], key[0x20]
        if kind == 1:
            return save_id
        if kind == 3:
            device = save_id
    return device


def save_slot(item: LibraryItem, configured: set[str]) -> str | None:
    """La partida que el iPhone usa para este juego: la anotada en `saves:` si la TV la tiene, si no la automática."""
    m = match(item)
    known = PHONE_SAVES.get(m.phone or "") if m else None
    if known and known in configured:
        return known
    slot = _auto_save(item)
    return slot.id if slot else None


# id del iPhone → su lugar de partida (espejo de `partida:` en `PhoneGame.known`).
PHONE_SAVES = {"bf2": "xbox-disco", "pikmin": "pikmin", "gow3": "god-of-war-3", "mps": "mario-party-superstars",
               "mk8": "mario-kart-8", "lm3": "luigis-mansion-3", "emerald": "pokemon-esmeralda"}

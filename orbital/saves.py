"""Partidas que van y vienen entre la TV y el iPhone (plan SV1-A / SV2-A, 30 nov 2026).

Cada partida es un «lugar» de `config.yaml` (sección `saves`): una carpeta de la TV y qué archivos de adentro son la
partida. La partida viaja entera, como un zip, nunca a medias. Antes de escribir una que llega del iPhone se guarda la
de la TV (las últimas `KEEP`), para poder regresarla.

Se compara por huella del contenido, no por reloj: el iPhone manda la huella que tenía la última vez que se juntaron
(`base`). Si la TV ya no tiene esa huella, cambiaron las dos y la TV no pisa nada: contesta «conflicto» y el iPhone
pregunta cuál quedarse (E4-A).

Partidas honestas (14 dic 2026, Kirby: la TV dijo «12 dic 22:56» de unos bytes de hace un mes, y una partida en blanco
pisó la buena sin dejar rastro):

- Bitácora propia (`partidas.log` junto a las anteriores; rota por tamaño): cuándo, quién, qué (subir, traer, restore,
  descartar), huella vieja→nueva, `force` y tamaño. Nunca llaves.
- Fecha del contenido, no del archivo: cada lugar guarda `indice.json` con `{huella: {date, origin}}`. Lo que llega del
  iPhone trae su fecha de juego (`played_at`; sin ella, la hora en que llegó) y se le pone al archivo con `os.utime`; al
  regresar una anterior vuelve con su fecha. Lo que el emulador de la TV escribe solo no está en el índice: su fecha es la
  del archivo (`origin` «tv»).
- Una partida en blanco (solo 0x00/0xFF) no pisa una con datos sin `allow_blank` (409, `reason` «blank»).
- Partidas huérfanas: otra del mismo juego junto al ROM con otro nombre (sin región, otras mayúsculas). Se avisa
  (`orphans` y una vez en la bitácora); nunca se mueve ni se borra.
"""

from __future__ import annotations

import contextlib
import fnmatch
import hashlib
import io
import json
import os
import re
import shutil
import threading
import time
import unicodedata
import zipfile
from dataclasses import dataclass, field
from pathlib import Path, PurePosixPath

from .atomic import atomic_write

KEEP = 10  # S2-A: las 10 anteriores
MAX_BUNDLE = 512 * 1024 * 1024  # una partida no pesa más que esto (el disco de Xbox va completo: hoy 5 MB)
LOG_NAME = "partidas.log"
LOG_MAX = 1024 * 1024  # la bitácora rota al pasar de 1 MB y guarda 3 viejas (partidas.log.1 … .3)
LOG_KEEP = 3
INDEX_NAME = "indice.json"
INDEX_KEEP = 64  # huellas que recuerda cada lugar (las 10 anteriores y lo que pasó en medio, de sobra)
ORPHANS_NAME = "huerfanas.json"
EARLIEST = 946684800.0  # 1 ene 2000: una fecha de juego anterior es un reloj roto, no una partida
FUTURE_SLACK = 300.0  # relojes que se adelantan un poco: hasta 5 min se toma como «ahora»


@dataclass
class SaveConfig:
    """Un lugar de partidas en la TV.

    `root`: la carpeta (acepta %APPDATA% y ~). `include`: patrones relativos a `root` («*» no cruza carpetas, «**» sí);
    vacío = todo lo de adentro. `mirror`: carpetas de adentro que se escriben igual que otra al llegar una partida
    (Ryujinx guarda la misma en «0» y «1»: `{"1": "0"}`).
    """

    id: str
    name: str = ""
    root: str = ""
    include: list[str] = field(default_factory=list)
    mirror: dict[str, str] = field(default_factory=dict)


class SaveError(Exception):
    def __init__(self, status: int, message: str, **extra):
        super().__init__(message)
        self.status, self.message, self.extra = status, message, extra


def _match(rel: str, patterns: list[str]) -> bool:
    if not patterns:
        return True
    for pattern in patterns:
        if "**" in pattern:
            if fnmatch.fnmatchcase(rel, pattern.replace("**/", "*").replace("**", "*")):
                return True
        elif len(PurePosixPath(rel).parts) == len(PurePosixPath(pattern).parts) and fnmatch.fnmatchcase(rel, pattern):
            return True
    return False


# El reloj del cartucho (Pokémon de GBA y GBC) va al final de la partida y trae la hora aunque la partida esté vacía: 16 bytes
# en GBA, 44 o 48 en GB/GBC, y la cola de 122 bytes de DeSmuME en DS (14 dic 2026, revisión del iPhone; la misma tabla que
# `PartidaDeOtraApp.tamanos`): cola → tamaños de la partida sin ella.
_KB = 1024
_GB_SIZES = frozenset({512, 2 * _KB, 8 * _KB, 32 * _KB, 64 * _KB, 128 * _KB})
CLOCK_TAILS: dict[int, frozenset[int]] = {
    16: _GB_SIZES, 44: _GB_SIZES, 48: _GB_SIZES,
    122: frozenset({512, 8 * _KB, 32 * _KB, 64 * _KB, 256 * _KB, 512 * _KB, 1024 * _KB, 2048 * _KB, 4096 * _KB, 8192 * _KB}),
}


def _without_clock(data: bytes) -> bytes:
    """La partida sin la cola del reloj, si su tamaño es el de una partida con reloj; si no, tal cual."""
    for tail, sizes in CLOCK_TAILS.items():
        if len(data) - tail in sizes:
            return data[:-tail]
    return data


def is_blank(items: dict[str, bytes]) -> bool:
    """Una partida en blanco: todos sus bytes son 0x00 o 0xFF (la memoria de un cartucho recién borrado), sin contar el reloj
    del cartucho al final."""
    return all(not _without_clock(data).strip(b"\x00\xff") for data in items.values())


def _game_key(stem: str) -> str:
    """El nombre del juego sin región ni etiquetas, sin acentos ni mayúsculas: «Kirby & The Amazing Mirror (USA)» y
    «Kirby & the Amazing Mirror» son el mismo juego."""
    stem = re.sub(r"\([^)]*\)|\[[^\]]*\]", " ", stem)
    plain = unicodedata.normalize("NFKD", stem).encode("ascii", "ignore").decode().lower()
    return " ".join(re.findall(r"[a-z0-9]+", plain))


def _literal(pattern: str) -> str | None:
    """El nombre de archivo de un patrón sin comodines (lo escapado con `glob.escape`), o None si tiene comodines o
    carpetas: solo así se sabe qué nombre tiene la partida y cuál sería otra del mismo juego."""
    if "/" in pattern or re.search(r"[*?\[\]]", re.sub(r"\[(.)\]", "", pattern)):
        return None
    return re.sub(r"\[(.)\]", r"\1", pattern)


def _short(digest: str | None) -> str:
    return digest[:12] if digest else "—"


def _when(stamp: float | None) -> str:
    return time.strftime("%Y-%m-%d %H:%M:%S", time.localtime(stamp)) if stamp else "—"


def _clean(text: str) -> str:
    """Un texto de afuera (el nombre del aparato) en una sola línea corta de la bitácora."""
    return re.sub(r"[\x00-\x1f\x7f]+", " ", text).strip()[:80] or "?"


def _safe_rel(name: str) -> str:
    """Una ruta de adentro del zip: relativa, sin «..», sin unidad. Si no, fuera."""
    name = name.replace("\\", "/")
    path = PurePosixPath(name)
    if not name or name.startswith("/") or ":" in name or any(p in ("", ".", "..") for p in path.parts):
        raise SaveError(422, f"Ruta no válida en la partida: {name!r}")
    return str(path)


class SaveStore:
    """Las partidas de la TV. `backups`: donde viven las anteriores (una carpeta por lugar), el índice de fechas de cada
    lugar y la bitácora `partidas.log`."""

    def __init__(self, slots: list[SaveConfig], backups: Path, expand=lambda p: p, auto=None):
        self.slots = {s.id: s for s in slots}
        self.backups = backups
        self.expand = expand
        self.auto = auto  # () -> list[SaveConfig]: los lugares por consola (`phone_games.auto_saves`); `saves:` gana
        self._lock = threading.RLock()

    def _all(self) -> dict[str, SaveConfig]:
        found = {s.id: s for s in (self.auto() if self.auto else [])}
        return {**found, **self.slots}

    def _slot(self, slot_id: str) -> SaveConfig:
        slot = self.slots.get(slot_id) or self._all().get(slot_id)
        if slot is None:
            raise SaveError(404, "Esa partida no está en la TV")
        return slot

    def _root(self, slot: SaveConfig) -> Path:
        return Path(self.expand(slot.root))

    def files(self, slot: SaveConfig) -> dict[str, Path]:
        """Los archivos que son la partida, por su ruta relativa (con «/»), sin los espejos."""
        root = self._root(slot)
        if not root.is_dir():
            return {}
        mirrors = set(slot.mirror)
        out: dict[str, Path] = {}
        for path in sorted(root.rglob("*")):
            if not path.is_file():
                continue
            rel = path.relative_to(root).as_posix()
            if rel.split("/", 1)[0] in mirrors or rel.endswith(".lock"):
                continue
            if _match(rel, slot.include):
                out[rel] = path
        return out

    @staticmethod
    def _hash(items: dict[str, bytes]) -> str:
        digest = hashlib.sha256()
        for rel in sorted(items):
            digest.update(rel.encode() + b"\0" + hashlib.sha256(items[rel]).digest())
        return digest.hexdigest()[:32] if items else ""

    def _read(self, slot: SaveConfig) -> dict[str, bytes]:
        return {rel: path.read_bytes() for rel, path in self.files(slot).items()}

    # --- La bitácora ---------------------------------------------------------------------------------------------------

    def log(self, slot_id: str, action: str, device: str, old: str | None = None, new: str | None = None, *,
            force: bool = False, size: int | None = None, **extra) -> None:
        """Una línea en `partidas.log`: cuándo, qué lugar, qué pasó, quién, huella vieja→nueva, `force`, tamaño y lo
        demás que se diga (`motivo`, `fecha`, `origen`). Si el disco no deja, la partida sigue: la bitácora no estorba."""
        parts = [_when(time.time()), _clean(slot_id), action, _clean(device), f"{_short(old)}→{_short(new)}",
                 f"force={'sí' if force else 'no'}", f"{size} B" if size is not None else "— B"]
        parts += [f"{key}={_clean(str(value))}" for key, value in extra.items() if value is not None]
        line = " · ".join(parts) + "\n"
        path = self.backups / LOG_NAME
        with self._lock, contextlib.suppress(OSError):
            path.parent.mkdir(parents=True, exist_ok=True)
            if path.is_file() and path.stat().st_size + len(line) > LOG_MAX:
                for i in range(LOG_KEEP - 1, 0, -1):
                    older = path.with_name(f"{LOG_NAME}.{i}")
                    if older.exists():
                        os.replace(older, path.with_name(f"{LOG_NAME}.{i + 1}"))
                os.replace(path, path.with_name(f"{LOG_NAME}.1"))
            with path.open("a", encoding="utf-8") as out:
                out.write(line)

    # --- Fechas del contenido ------------------------------------------------------------------------------------------

    def _index_path(self, slot: SaveConfig) -> Path:
        return self.backups / slot.id / INDEX_NAME

    def _index(self, slot: SaveConfig) -> dict[str, dict]:
        try:
            data = json.loads(self._index_path(slot).read_text(encoding="utf-8"))
        except (OSError, ValueError):
            return {}
        return {k: v for k, v in data.items() if isinstance(v, dict) and isinstance(v.get("date"), (int, float))} \
            if isinstance(data, dict) else {}

    def _remember(self, slot: SaveConfig, digest: str, date: float, origin: str) -> None:
        """Anota de qué fecha y de dónde es un contenido. Se queda con las `INDEX_KEEP` más recientes."""
        if not digest:
            return
        with self._lock:
            index = self._index(slot)
            index[digest] = {"date": date, "origin": origin, "noted": time.time()}
            keep = sorted(index, key=lambda k: index[k].get("noted") or 0)[-INDEX_KEEP:]
            with contextlib.suppress(OSError):
                atomic_write(self._index_path(slot), json.dumps({k: index[k] for k in keep}, ensure_ascii=False,
                                                                indent=1))

    def _content(self, slot: SaveConfig, digest: str, paths: dict[str, Path]) -> tuple[float | None, str | None]:
        """La fecha y el origen del contenido de ahora: los del índice si se conoce la huella; si no, los escribió el
        emulador de la TV y la verdad es la fecha del archivo."""
        if not paths:
            return None, None
        known = self._index(slot).get(digest)
        if known:
            return float(known["date"]), str(known.get("origin") or "tv")
        return max(p.stat().st_mtime for p in paths.values()), "tv"

    # --- Huérfanas -----------------------------------------------------------------------------------------------------

    def orphans(self, slot: SaveConfig) -> list[dict]:
        """Otras partidas del mismo juego junto a la suya con otro nombre («Kirby & the Amazing Mirror.sav» junto a
        «Kirby & The Amazing Mirror (USA).sav»). Solo para lugares de archivos con nombre fijo (las de junto al ROM).
        No se tocan: se dicen, para que tú decidas."""
        names = [_literal(p) for p in slot.include]
        if not names or any(n is None for n in names):
            return []
        own = {n for n in names if n}
        keys = {(_game_key(Path(n).stem), Path(n).suffix.lower()) for n in own}
        root = self._root(slot)
        out = []
        try:
            entries = list(os.scandir(root))
        except OSError:
            return []
        # La de otro ROM que sí está (otra región del mismo juego, con su propio lugar) no es huérfana.
        stems: dict[str, set[str]] = {}
        for entry in entries:
            stems.setdefault(Path(entry.name).stem, set()).add(Path(entry.name).suffix.lower())
        for entry in entries:
            if entry.name in own or not entry.is_file():
                continue
            if stems.get(Path(entry.name).stem, set()) - {Path(entry.name).suffix.lower()}:
                continue
            key = (_game_key(Path(entry.name).stem), Path(entry.name).suffix.lower())
            if key[0] and key in keys:
                stat = entry.stat()
                out.append({"name": entry.name, "size": stat.st_size, "updated": stat.st_mtime})
        out.sort(key=lambda o: o["name"])
        if out:
            self._note_orphans(slot, out)
        return out

    def _note_orphans(self, slot: SaveConfig, found: list[dict]) -> None:
        """Cada huérfana entra una sola vez a la bitácora (otra vez solo si cambia de tamaño)."""
        path = self.backups / ORPHANS_NAME
        with self._lock:
            try:
                seen = set(json.loads(path.read_text(encoding="utf-8")))
            except (OSError, ValueError, TypeError):
                seen = set()
            new = [o for o in found if f"{slot.id}/{o['name']}/{o['size']}" not in seen]
            if not new:
                return
            for orphan in new:
                self.log(slot.id, "huérfana", "la TV", size=orphan["size"], archivo=orphan["name"],
                         fecha=_when(orphan["updated"]))
                seen.add(f"{slot.id}/{orphan['name']}/{orphan['size']}")
            with contextlib.suppress(OSError):
                atomic_write(path, json.dumps(sorted(seen), ensure_ascii=False, indent=1))

    # --- Lo que se publica ---------------------------------------------------------------------------------------------

    def info(self, slot_id: str) -> dict:
        """`updated`: la fecha del contenido (la de juego si llegó del iPhone, la original si se regresó una anterior, la
        del archivo si la escribió el emulador). `origin`: «tv», «iphone» o «restore» (None sin partida). `orphans`:
        otras del mismo juego con otro nombre."""
        slot = self._slot(slot_id)
        paths = self.files(slot)
        items = {rel: path.read_bytes() for rel, path in paths.items()}
        digest = self._hash(items)
        updated, origin = self._content(slot, digest, paths)
        return {"id": slot.id, "name": slot.name or slot.id, "hash": digest, "updated": updated, "origin": origin,
                "size": sum(len(b) for b in items.values()), "files": len(items), "blank": bool(items) and is_blank(items),
                "orphans": self.orphans(slot)}

    def list(self) -> list[dict]:
        return [self.info(slot_id) for slot_id in self._all()]

    @staticmethod
    def _zip(items: dict[str, bytes]) -> bytes:
        buf = io.BytesIO()
        with zipfile.ZipFile(buf, "w", zipfile.ZIP_STORED) as z:  # sin comprimir: el iPhone lo lee sin librerías
            for rel in sorted(items):
                info = zipfile.ZipInfo(rel, date_time=(1980, 1, 1, 0, 0, 0))  # misma partida, mismo zip
                info.compress_type = zipfile.ZIP_STORED
                z.writestr(info, items[rel])
        return buf.getvalue()

    def bundle(self, slot_id: str) -> tuple[bytes, str]:
        items = self._read(self._slot(slot_id))
        return self._zip(items), self._hash(items)

    @staticmethod
    def _unzip(data: bytes, slot: SaveConfig) -> dict[str, bytes]:
        if len(data) > MAX_BUNDLE:
            raise SaveError(413, "La partida pesa demasiado")
        try:
            with zipfile.ZipFile(io.BytesIO(data)) as z:
                items: dict[str, bytes] = {}
                total = 0
                for info in z.infolist():
                    if info.is_dir():
                        continue
                    rel = _safe_rel(info.filename)
                    if not _match(rel, slot.include) or rel.split("/", 1)[0] in slot.mirror:
                        raise SaveError(422, f"Ese archivo no es parte de la partida: {rel}")
                    total += info.file_size
                    if total > MAX_BUNDLE:
                        raise SaveError(413, "La partida pesa demasiado")
                    items[rel] = z.read(info)
        except zipfile.BadZipFile as exc:
            raise SaveError(422, "La partida llegó dañada") from exc
        if not items:
            raise SaveError(422, "La partida llegó vacía")
        return items

    def _backup(self, slot: SaveConfig, items: dict[str, bytes], digest: str) -> None:
        folder = self.backups / slot.id
        folder.mkdir(parents=True, exist_ok=True)
        if any(p.name.endswith(f"-{digest}.zip") for p in folder.glob("*.zip")):
            return
        stamp = time.strftime("%Y%m%d-%H%M%S")
        (folder / f"{stamp}-{digest}.zip").write_bytes(self._zip(items))
        for old in sorted(folder.glob("*.zip"))[:-KEEP]:
            old.unlink(missing_ok=True)

    @staticmethod
    def _backup_time(path: Path) -> float:
        """Cuándo se guardó una anterior: el sello de su nombre (`20261203-221500-…`), o la fecha del archivo."""
        try:
            return time.mktime(time.strptime(path.name[:15], "%Y%m%d-%H%M%S"))
        except ValueError:
            return path.stat().st_mtime

    def history(self, slot_id: str) -> list[dict]:
        """Las anteriores, la más nueva primero. `saved`: cuándo se apartó; `updated`: de cuándo es su contenido (si no
        se sabe, `saved`); `origin`: de dónde venía (None si no se sabe: una de antes del 14 dic)."""
        slot = self._slot(slot_id)
        folder = self.backups / slot.id
        index = self._index(slot)
        out = []
        for path in sorted(folder.glob("*.zip"), reverse=True) if folder.is_dir() else []:
            stamp, _, digest = path.stem.rpartition("-")
            known = index.get(digest) or {}
            saved = path.stat().st_mtime
            out.append({"name": path.name, "hash": digest, "saved": saved,
                        "updated": float(known["date"]) if known else self._backup_time(path),
                        "origin": known.get("origin")})
        return out

    @staticmethod
    def _played(played_at: float | None, now: float) -> float:
        """La fecha de juego que manda el aparato, si es creíble; si no (o no la manda: un iPhone de antes), ahora."""
        if played_at is None or not EARLIEST <= played_at <= now + FUTURE_SLACK:
            return now
        return min(played_at, now)

    def write(self, slot_id: str, data: bytes, base: str | None, force: bool = False, *, device: str = "la TV",
              played_at: float | None = None, allow_blank: bool = False, origin: str = "iphone",
              action: str = "subir") -> str:
        """Pone en la TV la partida que llega. `base`: la huella que el iPhone tenía de la TV la última vez.

        `played_at`: de cuándo es (segundos; la última vez que se jugó en el aparato): queda como fecha de los archivos y
        en el índice. `allow_blank`: el aparato confirmó que de verdad quiere poner una partida en blanco sobre una con
        datos (sin eso, 409 `reason` «blank», también con `force`)."""
        slot = self._slot(slot_id)
        incoming = self._unzip(data, slot)
        with self._lock:
            current = self._read(slot)
            current_hash = self._hash(current)
            new_hash = self._hash(incoming)
            size = sum(len(b) for b in incoming.values())
            if new_hash == current_hash:
                self.log(slot.id, action, device, current_hash, new_hash, force=force, size=size, motivo="sin cambios")
                return current_hash
            if is_blank(incoming) and current and not is_blank(current) and not allow_blank:
                self.log(slot.id, "descartar", device, current_hash, new_hash, force=force, size=size, motivo="en blanco")
                raise SaveError(409, "La partida que llegó está en blanco y la de la TV tiene avance: no la cambié. "
                                "Si de verdad quieres empezar de cero, confírmalo.", hash=current_hash, reason="blank")
            if not force and current and (base or "") != current_hash:
                self.log(slot.id, "descartar", device, current_hash, new_hash, force=force, size=size, motivo="conflicto",
                         base=_short(base))
                raise SaveError(409, "La partida cambió en la TV y en el iPhone", hash=current_hash, reason="conflict")
            now = time.time()
            date = self._played(played_at, now)
            if current:
                paths = self.files(slot)
                cur_date, cur_origin = self._content(slot, current_hash, paths)
                if current_hash not in self._index(slot):
                    self._remember(slot, current_hash, cur_date or now, cur_origin or "tv")
                self._backup(slot, current, current_hash)
            root = self._root(slot)
            stage = root.parent / f".{root.name}.orbital-nueva"
            shutil.rmtree(stage, ignore_errors=True)
            for rel, content in incoming.items():
                target = stage / rel
                target.parent.mkdir(parents=True, exist_ok=True)
                target.write_bytes(content)
            # Lo de antes que ya no viene se quita; lo que no es partida (otros juegos, configuración) no se toca.
            for rel, path in self.files(slot).items():
                if rel not in incoming:
                    path.unlink(missing_ok=True)
            for rel in incoming:
                destinations = [rel] + [f"{mirror}/{rel.split('/', 1)[1]}" for mirror, source in slot.mirror.items()
                                        if rel.split("/", 1)[0] == source and "/" in rel]
                for dest in destinations:
                    target = root / dest
                    target.parent.mkdir(parents=True, exist_ok=True)
                    shutil.copyfile(stage / rel, target)
                    os.utime(target, (date, date))  # la fecha del contenido, no la de esta copia
            shutil.rmtree(stage, ignore_errors=True)
            self._remember(slot, new_hash, date, origin)
            self.log(slot.id, action, device, current_hash, new_hash, force=force, size=size, fecha=_when(date),
                     origen=origin, **({"en_blanco": "confirmada"} if is_blank(incoming) and allow_blank else {}))
            return new_hash

    def restore(self, slot_id: str, name: str, *, device: str = "la TV", allow_blank: bool = False) -> str:
        """Regresa una anterior (la de ahora también queda guardada), con la fecha que tenía su contenido."""
        slot = self._slot(slot_id)
        path = self.backups / slot.id / name
        if "/" in name or "\\" in name or not path.is_file():
            raise SaveError(404, "Esa partida anterior ya no está")
        digest = path.stem.rpartition("-")[2]
        known = self._index(slot).get(digest)
        date = float(known["date"]) if known else self._backup_time(path)
        return self.write(slot_id, path.read_bytes(), base=None, force=True, device=device, played_at=date,
                          allow_blank=allow_blank, origin="restore", action="restore")

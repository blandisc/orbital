"""Partidas que van y vienen entre la TV y el iPhone (plan SV1-A / SV2-A, 30 nov 2026).

Cada partida es un «lugar» de `config.yaml` (sección `saves`): una carpeta de la TV y qué archivos de adentro son la
partida. La partida viaja entera, como un zip, nunca a medias. Antes de escribir una que llega del iPhone se guarda la
de la TV (las últimas `KEEP`), para poder regresarla.

Se compara por huella del contenido, no por reloj: el iPhone manda la huella que tenía la última vez que se juntaron
(`base`). Si la TV ya no tiene esa huella, cambiaron las dos y la TV no pisa nada: contesta «conflicto» y el iPhone
pregunta cuál quedarse (E4-A).
"""

from __future__ import annotations

import fnmatch
import hashlib
import io
import shutil
import threading
import time
import zipfile
from dataclasses import dataclass, field
from pathlib import Path, PurePosixPath

KEEP = 10  # S2-A: las 10 anteriores
MAX_BUNDLE = 512 * 1024 * 1024  # una partida no pesa más que esto (el disco de Xbox va completo: hoy 5 MB)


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


def _safe_rel(name: str) -> str:
    """Una ruta de adentro del zip: relativa, sin «..», sin unidad. Si no, fuera."""
    name = name.replace("\\", "/")
    path = PurePosixPath(name)
    if not name or name.startswith("/") or ":" in name or any(p in ("", ".", "..") for p in path.parts):
        raise SaveError(422, f"Ruta no válida en la partida: {name!r}")
    return str(path)


class SaveStore:
    """Las partidas de la TV. `backups`: donde viven las anteriores (una carpeta por lugar)."""

    def __init__(self, slots: list[SaveConfig], backups: Path, expand=lambda p: p, auto=None):
        self.slots = {s.id: s for s in slots}
        self.backups = backups
        self.expand = expand
        self.auto = auto  # () -> list[SaveConfig]: los lugares por consola (`phone_games.auto_saves`); `saves:` gana
        self._lock = threading.Lock()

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

    def info(self, slot_id: str) -> dict:
        slot = self._slot(slot_id)
        items = self._read(slot)
        paths = self.files(slot)
        updated = max((p.stat().st_mtime for p in paths.values()), default=None)
        return {"id": slot.id, "name": slot.name or slot.id, "hash": self._hash(items), "updated": updated,
                "size": sum(len(b) for b in items.values()), "files": len(items)}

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

    def history(self, slot_id: str) -> list[dict]:
        slot = self._slot(slot_id)
        folder = self.backups / slot.id
        out = []
        for path in sorted(folder.glob("*.zip"), reverse=True) if folder.is_dir() else []:
            stamp, _, digest = path.stem.rpartition("-")
            out.append({"name": path.name, "hash": digest, "saved": path.stat().st_mtime})
        return out

    def write(self, slot_id: str, data: bytes, base: str | None, force: bool = False) -> str:
        """Pone en la TV la partida que llega. `base`: la huella que el iPhone tenía de la TV la última vez."""
        slot = self._slot(slot_id)
        incoming = self._unzip(data, slot)
        with self._lock:
            current = self._read(slot)
            current_hash = self._hash(current)
            new_hash = self._hash(incoming)
            if new_hash == current_hash:
                return current_hash
            if not force and current and (base or "") != current_hash:
                raise SaveError(409, "La partida cambió en la TV y en el iPhone", hash=current_hash)
            if current:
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
            shutil.rmtree(stage, ignore_errors=True)
            return new_hash

    def restore(self, slot_id: str, name: str) -> str:
        """Regresa una anterior (la de ahora también queda guardada)."""
        slot = self._slot(slot_id)
        path = self.backups / slot.id / name
        if "/" in name or "\\" in name or not path.is_file():
            raise SaveError(404, "Esa partida anterior ya no está")
        return self.write(slot_id, path.read_bytes(), base=None, force=True)

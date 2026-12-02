"""Tus videos de OneDrive dentro de Orbital: los de la carpeta que eliges en Ajustes, reconocidos por su nombre y con su
ficha (Cinemeta). Salen en Películas y series («En tu OneDrive») y, si un título está ahí, «Tu OneDrive» es su fuente
recomendada: se ve directo en el reproductor de Orbital (sin Real-Debrid). Ver library/onedrive.py."""

from __future__ import annotations

import json
import logging
import threading
import time
from pathlib import Path

from .atomic import atomic_write
from .library import cinemeta, onedrive, streams
from .net import NET_FAILURES

log = logging.getLogger(__name__)

FOLDER_KEY = "onedrive_folder"
RES_RANK = {"4K": 4, "1440p": 3, "1080p": 2, "720p": 1}
AUDIO_WORDS = (("Atmos", ("atmos",)), ("7.1", ("7.1", "7 1ch")), ("5.1", ("5.1", "ddp5", "dd5", "6ch")))
LANG_WORDS = {"es": ("spanish", "español", "espanol", "latino", "castellano", "spa", "lat"), "en": ("english", "eng")}


def describe_file(name: str) -> dict:
    """Lo que dice el nombre de un archivo: resolución, HDR, audio e idiomas («Versiones en tu carpeta»)."""
    import re as _re

    low = name.lower()
    words = set(_re.split(r"[^a-z0-9.]+", low))
    resolution = next((r for r, keys in (("4K", ("2160", "4k", "uhd")), ("1440p", ("1440",)), ("1080p", ("1080",)), ("720p", ("720",)))
                       if any(k in low for k in keys)), "")
    hdr = [t for t, keys in (("DV", ("dovi", ".dv.", " dv ", "dolby.vision")), ("HDR", ("hdr",))) if any(k in low for k in keys)]
    audio = next((a for a, keys in AUDIO_WORDS if any(k in low for k in keys)), "")
    languages = [code for code, keys in LANG_WORDS.items() if words & set(keys) or any(k in low for k in keys if len(k) > 3)]
    return {"resolution": resolution, "hdr": hdr, "audio": audio, "languages": languages}


RESCAN_EVERY = 6 * 3600  # s: lo nuevo que subas aparece solo
INDEX = 9_000  # el número de fuente de «Tu OneDrive» (las de los complementos van de 0 en adelante)
ADDON = "Tu OneDrive"


def _norm(text: str) -> str:
    import re
    import unicodedata
    text = unicodedata.normalize("NFKD", text).encode("ascii", "ignore").decode().lower()
    return re.sub(r"[^a-z0-9]+", " ", text).strip()


def cut_notice(cut: str | None, found: int) -> str | None:
    """Lo que dice Cuentas › OneDrive cuando la lectura se detuvo en el tope: qué carpeta y cuánto se leyó."""
    if cut is None:
        return None
    limit = f"{onedrive.MAX_FILES:,}".replace(",", " ")
    where = cut or "tu OneDrive"
    if found >= onedrive.MAX_FILES:
        return f"Solo leí los primeros {limit} videos de «{where}»"
    return f"«{where}» tiene más de {limit} archivos: solo leí los primeros"


class OneDriveLibrary:
    def __init__(self, client: onedrive.OneDrive, cinemeta_client, state, cache: Path | None = None, publish=None) -> None:
        self.client = client
        self.cinemeta = cinemeta_client
        self.state = state
        self.cache = cache  # onedrive-library.json: lo encontrado y qué título es cada nombre (no se vuelve a buscar)
        self.publish = publish or (lambda event: None)
        self.files: list[dict] = []
        self.matches: dict[str, dict | None] = {}  # "movie|dune part two|2024" -> {"imdb", "title", "year"} o None
        self.scanned_at = 0.0
        self.scanning = False
        self.error: str | None = None
        self.notice: str | None = None  # lo que hay que saber aunque no falle (la carpeta pasa del límite)
        self._lock = threading.Lock()
        self._load()

    # --- estado ------------------------------------------------------------------------------------
    @property
    def folder(self) -> str:
        return str(self.state.settings().get(FOLDER_KEY) or "")

    def set_folder(self, path: str) -> None:
        path = "/".join(p for p in str(path or "").replace("\\", "/").split("/") if p and p not in (".", ".."))
        self.state.set_setting(FOLDER_KEY, path)
        self.files, self.scanned_at = [], 0.0
        self.scan_soon()

    def status(self) -> dict:
        titles = {(f["kind"], f.get("imdb")) for f in self.files if f.get("imdb")}
        return {"configured": self.client.configured, "linked": self.client.linked, "write": self.client.can_write,
                "folder": self.folder,
                "videos": len(self.files), "titles": len(titles), "scanning": self.scanning, "error": self.error,
                "notice": self.notice}

    def _load(self) -> None:
        if not self.cache or not self.cache.exists():
            return
        try:
            raw = json.loads(self.cache.read_text(encoding="utf-8"))
        except (OSError, ValueError):
            return
        self.files = [f for f in raw.get("files") or [] if isinstance(f, dict)]
        self.matches = raw.get("matches") or {}
        self.scanned_at = float(raw.get("scanned_at") or 0)
        self.notice = raw.get("notice") if isinstance(raw.get("notice"), str) else None   # sigue dicho tras reiniciar

    def _save(self) -> None:
        if not self.cache:
            return
        try:
            self.cache.parent.mkdir(parents=True, exist_ok=True)
            data = {"files": self.files, "matches": self.matches, "scanned_at": self.scanned_at, "notice": self.notice}
            atomic_write(self.cache, json.dumps(data, ensure_ascii=False))
        except OSError as exc:
            log.info("OneDrive: no pude guardar lo encontrado: %s", exc)

    # --- buscar ------------------------------------------------------------------------------------
    def scan_soon(self) -> None:
        if self.scanning or not self.client.linked or not self.folder:
            return
        threading.Thread(target=self.scan, daemon=True, name="onedrive-scan").start()

    def maybe_rescan(self) -> None:
        if time.time() - self.scanned_at > RESCAN_EVERY:
            self.scan_soon()

    def scan(self) -> int:
        """Lee la carpeta elegida y reconoce cada video (una búsqueda por título distinto; lo ya reconocido no se repite)."""
        if not self.client.linked or not self.folder:
            return 0
        with self._lock:
            if self.scanning:
                return 0
            self.scanning = True
        try:
            found = self.client.videos(self.folder)
            for f in found:
                key = f"{f['kind']}|{_norm(f['title'])}|{f.get('year') or ''}"
                if key not in self.matches:
                    self.matches[key] = self._match(f["kind"], f["title"], f.get("year"))
                hit = self.matches.get(key)
                if hit:
                    f.update(imdb=hit["imdb"], show_title=hit["title"], show_year=hit.get("year"))
            self.files, self.scanned_at, self.error = found, time.time(), None
            # Un límite nunca recorta en silencio: si se llegó al tope, la tele dice que solo se leyeron los primeros.
            self.notice = cut_notice(getattr(self.client, "cut", None), len(found))
            self._save()
            log.info("OneDrive: %d videos en «%s» (%d reconocidos)", len(found), self.folder, sum(1 for f in found if f.get("imdb")))
            self.publish({"type": "onedrive-changed"})
            return len(found)
        except onedrive.OneDriveError as exc:
            self.error = str(exc)
            log.info("OneDrive: no pude leer la carpeta: %s", exc)
            return 0
        finally:
            self.scanning = False

    def _match(self, kind: str, title: str, year: int | None) -> dict | None:
        """La ficha de ese nombre: la que tenga el mismo año (±1) o, si no hay año, la primera."""
        try:
            results = self.cinemeta.search(kind, title)
        except cinemeta.CinemetaError:
            return None
        def year_of(m: dict) -> int | None:
            text = str(m.get("releaseInfo") or m.get("year") or "")[:4]
            return int(text) if text.isdigit() else None
        if year:  # con año, solo la de ese año (otra con el mismo nombre sería otra película)
            pick = next((m for m in results if (y := year_of(m)) and abs(y - year) <= 1), None)
        else:
            pick = results[0] if results else None
        if not pick or not str(pick.get("id", "")).startswith("tt"):
            return None
        return {"imdb": pick["id"], "title": pick.get("name") or title, "year": year_of(pick)}

    # --- para la tele ------------------------------------------------------------------------------
    def titles(self) -> list[dict]:
        """Lo de OneDrive como entradas de Para ti (una por película o serie): la fila «En tu OneDrive»."""
        seen: dict[tuple[str, str], dict] = {}
        for f in self.files:
            if f.get("imdb") and (f["kind"], f["imdb"]) not in seen:
                seen[(f["kind"], f["imdb"])] = {"kind": f["kind"], "imdb": f["imdb"], "title": f.get("show_title") or f["title"],
                                                "year": f.get("show_year") or f.get("year")}
        return list(seen.values())

    def library(self) -> dict:
        """Mi media (como el iPhone): cada película o serie una vez, lo más reciente primero (cuándo lo subiste), con
        cuántos archivos tiene; y lo que no se reconoció («Sin ficha»), que se puede ver tal cual."""
        titles: dict[tuple[str, str], dict] = {}
        unmatched = []
        for f in self.files:
            if not f.get("imdb"):
                unmatched.append({"id": f["id"], "name": f["name"], "path": f.get("path") or f["name"], "size": f.get("size") or 0,
                                  "added": f.get("added"), "kind": f["kind"], "title": f["title"], "year": f.get("year")})
                continue
            key = (f["kind"], f["imdb"])
            t = titles.setdefault(key, {"kind": f["kind"], "imdb": f["imdb"], "title": f.get("show_title") or f["title"],
                                        "year": f.get("show_year") or f.get("year"), "added": None, "files": 0, "episodes": set()})
            t["files"] += 1
            if f.get("added") and (t["added"] is None or f["added"] > t["added"]):
                t["added"] = f["added"]
            if f["kind"] == "series" and f.get("season") is not None and f.get("episode") is not None:
                t["episodes"].add((f["season"], f["episode"]))
        out = [{**t, "episodes": len(t["episodes"])} for t in titles.values()]
        out.sort(key=lambda t: -(t["added"] or 0))
        unmatched.sort(key=lambda f: -(f["added"] or 0))
        return {"titles": out, "unmatched": unmatched, "folder": self.folder, "scanned_at": self.scanned_at or None,
                "scanning": self.scanning, "error": self.error}

    def file_url(self, file_id: str) -> str | None:
        """La dirección temporal de un archivo de tu OneDrive (uno «Sin ficha» o de Ver carpetas, para verlo tal cual)."""
        return self.client.stream_url(file_id) if self.client.linked else None

    def versions(self, kind: str, video_id: str) -> list[dict]:
        """Las versiones de ese título (película) o episodio («tt123:1:3») en tu carpeta, la mejor primero: más resolución
        (4K > 1440p > 1080p > 720p) y, entre iguales, la más grande. Como «Versiones en tu carpeta» del iPhone."""
        parts = str(video_id).split(":")
        found = []
        for f in self.files:
            if f.get("imdb") != parts[0] or f["kind"] != kind:
                continue
            if kind == "movie" or (len(parts) == 3 and f.get("season") == int(parts[1]) and f.get("episode") == int(parts[2])):
                found.append({**f, **describe_file(f["name"])})
        return sorted(found, key=lambda f: (-RES_RANK.get(f["resolution"], 0), -(f.get("size") or 0)))

    def file_for(self, kind: str, video_id: str) -> dict | None:
        """El mejor archivo de ese título o episodio (None si no está en tu carpeta)."""
        found = self.versions(kind, video_id)
        return found[0] if found else None

    def have(self, kind: str, imdb: str) -> list[str]:
        """Los videos de ese título que están en tu carpeta («tt123» o «tt123:1:3»): los episodios que faltan se marcan."""
        out = []
        for f in self.files:
            if f.get("imdb") == imdb and f["kind"] == kind:
                vid = imdb if kind == "movie" else f"{imdb}:{f.get('season')}:{f.get('episode')}"
                if vid not in out:
                    out.append(vid)
        return out

    def source(self, kind: str, video_id: str, file_id: str | None = None) -> streams.Source | None:
        """Tu copia como fuente: la mejor versión, o la que elegiste (`file_id`)."""
        found = self.versions(kind, video_id) if self.client.linked else []
        f = next((v for v in found if v["id"] == file_id), None) if file_id else (found[0] if found else None)
        if not f:
            return None
        return streams.Source(index=INDEX, addon=ADDON, stream={"onedrive": f["id"]}, transport_url="", resolution=f["resolution"],
                              hdr=f["hdr"], size=int(f.get("size") or 0), cached=True, release=f["name"], score=10_000,
                              languages=f["languages"])

    # --- corregir ficha y carpetas (como el iPhone) ------------------------------------------------------------------
    @staticmethod
    def key_of(f: dict) -> str:
        return f"{f['kind']}|{_norm(f['title'])}|{f.get('year') or ''}"

    def fix(self, *, kind: str, imdb: str, name: str, year: int | None = None, file_id: str | None = None,
            current: str | None = None) -> int:
        """«Corregir ficha»: esos archivos son este título. Se guarda por el nombre (kind|título|año), así vale para todos los
        archivos que se llaman igual y para las siguientes revisiones. `file_id` (uno «Sin ficha») o `current` (el IMDb que
        tenía mal). Devuelve cuántos archivos cambiaron."""
        if kind not in ("movie", "series") or not str(imdb).startswith("tt"):
            raise ValueError("Ficha inválida")
        keys = {self.key_of(f) for f in self.files if (file_id and f["id"] == file_id) or (current and f.get("imdb") == current)}
        if not keys:
            raise ValueError("No encontré esos archivos en tu carpeta")
        hit = {"imdb": imdb, "title": name, "year": year, "fixed": True}
        changed = 0
        for key in keys:
            self.matches[key] = hit
        for f in self.files:
            if self.key_of(f) in keys:
                f.update(imdb=imdb, show_title=name, show_year=year, kind=kind if f["kind"] == kind else f["kind"])
                changed += 1
        self._save()
        self.publish({"type": "onedrive-changed"})
        return changed

    def listing(self, path: str = "") -> dict:
        """Ver carpetas: lo que hay en una carpeta de tu OneDrive tal cual (carpetas y videos), para abrir uno aunque no
        tenga ficha. Empieza en tu carpeta de películas."""
        path = "/".join(p for p in str(path or self.folder).replace("\\", "/").split("/") if p and p not in (".", ".."))
        rows = self.client.children(path)
        folders = [{"name": r["name"], "path": f"{path}/{r['name']}".strip("/"), "count": (r.get("folder") or {}).get("childCount", 0)}
                   for r in rows if r.get("folder") and r.get("name")]
        videos = [{"id": r["id"], "name": r["name"], "size": r.get("size") or 0} for r in rows
                  if r.get("file") is not None and r.get("name") and onedrive.parse_name(r["name"])]
        return {"path": path, "folders": sorted(folders, key=lambda f: f["name"].lower()),
                "videos": sorted(videos, key=lambda v: v["name"].lower())}

    def stream_url(self, source: streams.Source) -> str | None:
        item = source.stream.get("onedrive") if source and isinstance(source.stream, dict) else None
        return self.client.stream_url(item) if item else None


class Linker:
    """Conectar OneDrive con un código (como Trakt): se pide, se muestra en la tele y se espera en segundo plano a que lo
    escribas en microsoft.com/link. Avisa con «onedrive-linked» o «onedrive-link-failed»."""

    def __init__(self, library: OneDriveLibrary, sleep=time.sleep) -> None:
        self.library = library
        self.sleep = sleep
        self._code: onedrive.DeviceCode | None = None
        self._lock = threading.Lock()

    def start(self, write: bool = False) -> dict:
        """`write`: también el permiso de guardar copias de tus juegos en la carpeta de Orbital («Llevar conmigo»)."""
        code = self.library.client.device_code(write=write)
        with self._lock:
            self._code = code
        threading.Thread(target=self.wait, args=(code,), daemon=True, name="onedrive-link").start()
        return code.public()

    def cancel(self) -> None:
        with self._lock:
            self._code = None

    def wait(self, code) -> str:
        interval = max(1.0, code.interval)
        while time.time() < code.expires_at:
            self.sleep(interval)
            with self._lock:
                if self._code is not code:
                    return "cancelled"
            try:
                result = self.library.client.poll_device(code)
            except (onedrive.OneDriveError, *NET_FAILURES, ValueError, TypeError):  # sin red o una respuesta rara: se vuelve a preguntar
                continue
            if result == "slow":
                interval += 5
            elif result == "linked":
                with self._lock:
                    self._code = None
                self.library.publish({"type": "onedrive-linked", "write": self.library.client.can_write})
                self.library.scan_soon()
                from orbital import game_cloud  # aquí: la nube de juegos importa la biblioteca de OneDrive
                game_cloud.wake_shared()  # con permiso nuevo, los juegos empiezan a subir sin reiniciar la TV
                return result
            elif result != "pending":
                break
        with self._lock:
            if self._code is code:
                self._code = None
        self.library.publish({"type": "onedrive-link-failed", "message": "El código caducó. Pide otro para conectar OneDrive."})
        return "expired"

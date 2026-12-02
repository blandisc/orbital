"""Plan de juegos integrados, fase 8: «Llevar conmigo» con OneDrive.

  · Todos los juegos listos para el iPhone suben solos (JM1-A, 30 nov 2026) en cuanto das el permiso; «Dejar de llevar»
    quita uno (y ya no vuelve a subir solo) y «Llevar conmigo» lo regresa. La TV sube cada uno una vez a la carpeta propia
    de Orbital en tu OneDrive (`Aplicaciones/<app>/juegos/<juego>/`): con el permiso Files.ReadWrite.AppFolder no puede ver
    ni tocar nada más de tu OneDrive.
  · Por partes (sesiones de subida de OneDrive): un corte o un reinicio de la TV sigue donde iba, no empieza de cero.
    Lo chico (hasta 4 MB) va de una vez.
  · Solo sube lo que cambió: cada archivo con su sha256 (la huella de phone_games.py). Lo que ya no está en el juego se
    borra de la nube.
  · Fuera de casa el iPhone lo baja de ahí: la TV le da enlaces temporales de Microsoft (~1 h) y, con la TV apagada, el
    iPhone los pide con su propia sesión de OneDrive.
  · Cada semana la TV revisa que lo subido siga completo (se puede apagar) y solo avisa si necesitas hacer algo: dar el
    permiso, volver a conectar OneDrive o hacer espacio.

Nunca se prueba con el OneDrive de Fernando: las pruebas usan un OneDrive falso (tests/test_game_cloud.py).
"""

from __future__ import annotations

import hashlib
import json
import logging
import re
import threading
import time
import urllib.error
import urllib.request
from collections.abc import Callable
from pathlib import Path
from typing import NoReturn
from urllib.parse import quote

from . import phone_games
from .library import onedrive
from .library.models import LibraryItem

log = logging.getLogger(__name__)

GRAPH = onedrive.GRAPH
CHUNK = 320 * 1024 * 32  # 10 MiB: OneDrive pide partes múltiplos de 320 KiB
SIMPLE_MAX = 4 * 1024 * 1024  # hasta aquí, una sola petición
WEEK = 7 * 24 * 3600
STATE_FILE = "nube-juegos.json"
SAVE_EVERY = 10.0
RETRY_WAIT = 300.0  # sin red o con OneDrive caído: se vuelve a intentar en 5 min

# (método, url, encabezados, cuerpo) -> (código HTTP, encabezados, cuerpo). Las pruebas lo cambian por un OneDrive falso.
Send = Callable[[str, str, dict, "bytes | None"], tuple[int, dict, bytes]]

PROBLEMS = {
    "permiso": "Deja a Orbital guardar copias en tu OneDrive: Ajustes › Cuentas › OneDrive",
    "sesion": "Vuelve a conectar OneDrive en Ajustes › Cuentas",
    "lleno": "Tu OneDrive está lleno: haz espacio o quita la copia de otro juego",
    "demasiados": "Tiene demasiados archivos para subirlo",
    "ilegible": "No pude leer un archivo en la TV: revisa el disco",
    "falta": "Este juego ya no está en la TV",
    "rechazo": "OneDrive no aceptó un archivo de este juego; los demás siguen",
}
# Problemas de un solo juego: se anotan en ese juego y la TV sigue con los demás (no se avisan como los de la cuenta).
PER_GAME = {"demasiados", "ilegible", "falta", "rechazo"}


def urllib_send(method: str, url: str, headers: dict, data: bytes | None, timeout: float = 120) -> tuple[int, dict, bytes]:
    req = urllib.request.Request(url, data=data, method=method, headers={"User-Agent": "Orbital", **headers})
    try:
        with urllib.request.urlopen(req, timeout=timeout) as res:  # noqa: S310 (solo Microsoft)
            return res.status, dict(res.headers), res.read()
    except urllib.error.HTTPError as exc:
        return exc.code, dict(exc.headers or {}), exc.read() or b""


class CloudProblem(Exception):
    """Algo que solo tú puedes resolver (`code` en PROBLEMS) o la red (`code` = "red", se reintenta solo)."""

    def __init__(self, code: str, detail: str = "") -> None:
        super().__init__(detail or PROBLEMS.get(code, code))
        self.code = code


def folder_of(tv_id: str) -> str:
    """La carpeta de un juego en la nube: legible y sin choques («emu:gba:1» → «emu-gba-1-3f2a9c»)."""
    slug = re.sub(r"[^A-Za-z0-9]+", "-", tv_id).strip("-")[:60] or "juego"
    return f"juegos/{slug}-{hashlib.sha1(tv_id.encode()).hexdigest()[:6]}"


class GameCloud:
    def __init__(self, client: onedrive.OneDrive, path: Path | None, items: Callable[[], list[LibraryItem]],
                 prints: phone_games.Fingerprints, prepared: Path | None = None, send: Send | None = None,
                 clock: Callable[[], float] = time.time, publish: Callable[[dict], None] | None = None) -> None:
        self.client = client
        self.path = path
        self.items = items
        self.prints = prints
        self.prepared = prepared
        self.send: Send = send or (lambda method, url, headers, data: urllib_send(method, url, headers, data))
        self.clock = clock
        self.publish = publish or (lambda _event: None)
        self.lock = threading.RLock()
        self.wake = threading.Event()
        self.worker: threading.Thread | None = None
        self.saved_at = 0.0
        # «all»: todos los listos suben solos (JM1-A); «skip»: los que quitaste a mano y ya no suben solos.
        self.state: dict = {"carry": {}, "games": {}, "remove": [], "session": None, "checked_at": 0.0, "weekly": True,
                            "problem": None, "all": True, "skip": {}}
        if path is not None:
            try:
                raw = json.loads(path.read_text(encoding="utf-8"))
                if isinstance(raw, dict):
                    self.state.update({k: raw[k] for k in self.state if k in raw})
            except (OSError, ValueError):
                pass

    # --- lo que pide la TV o el iPhone -----------------------------------------------------------------------------
    def carry(self, item: LibraryItem, on: bool) -> dict:
        """«Guardar copia en tu OneDrive»: marcar sube el juego; desmarcar lo borra de la nube (la copia de la TV no se
        toca). Marcar otra vez es «Reintentar»: el problema de ese juego se olvida y vuelve a la fila, para que se vea."""
        with self.lock:
            if on:
                self.state["skip"].pop(item.id, None)
                self.state["carry"][item.id] = {"title": item.title, "since": self.clock()}
                game = self.state["games"].setdefault(item.id, {"version": "", "files": {}, "done": 0, "total": 0})
                game.pop("problem", None)
                if game.get("state") != "listo":
                    game["state"] = "en cola"
            else:
                self.state["carry"].pop(item.id, None)
                self.state["skip"][item.id] = self.clock()
                if self.state["games"].pop(item.id, None) is not None:
                    self.state["remove"].append(folder_of(item.id))
            self.save(force=True)
        self.start()
        return self.status(item.id)

    def set_weekly(self, on: bool) -> None:
        with self.lock:
            self.state["weekly"] = bool(on)
            self.save(force=True)

    def status(self, tv_id: str) -> dict:
        """{"carry", "state": None | "en cola" | "subiendo" | "listo" | "problema", "done", "total", "how"}."""
        with self.lock:
            carried = tv_id in self.state["carry"]
            game = self.state["games"].get(tv_id) or {}
            problem = game.get("problem") or (self.state["problem"] if carried and game.get("state") != "listo" else None)
            state = "problema" if problem else game.get("state") if carried else None
            return {"carry": carried, "state": state, "done": int(game.get("done") or 0),
                    "total": int(game.get("total") or 0), "how": PROBLEMS.get(problem or "", "") if problem else ""}

    def overview(self) -> dict:
        with self.lock:
            return {"weekly": bool(self.state["weekly"]), "checked_at": self.state["checked_at"],
                    "problem": self.state["problem"], "how": PROBLEMS.get(self.state["problem"] or "", ""),
                    "games": {tv_id: self.status(tv_id) for tv_id in self.state["carry"]}}

    def items_of(self, tv_id: str, version: str) -> dict[str, str]:
        """{ruta: id de OneDrive} de un juego ya subido en esa versión (vacío si no está completo o es otra versión)."""
        with self.lock:
            game = self.state["games"].get(tv_id) or {}
            if tv_id not in self.state["carry"] or game.get("state") != "listo" or game.get("version") != version:
                return {}
            return {path: f["id"] for path, f in (game.get("files") or {}).items() if f.get("id")}

    def download_url(self, item_id: str) -> str:
        """Un enlace temporal de Microsoft (~1 h, por partes con Range) para que el iPhone baje un archivo de la nube."""
        data = self._graph("GET", f"/me/drive/items/{quote(item_id, safe='')}?$select=id,@microsoft.graph.downloadUrl")
        url = data.get("@microsoft.graph.downloadUrl") if isinstance(data, dict) else None
        if not url:
            raise CloudProblem("red", "OneDrive no dio el enlace")
        return str(url)

    # --- el hilo que sube -------------------------------------------------------------------------------------------
    def start(self) -> None:
        with self.lock:
            if self.worker is None or not self.worker.is_alive():
                self.worker = threading.Thread(target=self.run, name="nube-juegos", daemon=True)
                self.worker.start()
        self.wake.set()

    def run(self) -> None:
        while True:
            self.wake.clear()
            try:
                wait = self.step()
            except Exception:  # noqa: BLE001 — el hilo no se muere en silencio: lo anota y vuelve a intentar
                log.exception("Nube de juegos: falló una vuelta")
                wait = RETRY_WAIT
            if wait is None:
                with self.lock:
                    if not self.state["carry"] and not self.state["remove"] and not self.automatic:
                        self.worker = None
                        return
                wait = 3600.0
            self.wake.wait(wait)

    def step(self) -> float | None:
        """Una vuelta: borrar lo quitado, subir lo pendiente y la revisión semanal. Devuelve cuánto esperar (None: nada
        pendiente, se duerme hasta la próxima hora)."""
        try:
            self._removals()
            self._enroll()
            pending = self._pending()
            for tv_id in pending:
                try:
                    self.sync(tv_id)
                except CloudProblem as exc:
                    if exc.code not in PER_GAME:
                        raise
                    log.info("Nube de juegos: %s: %s", tv_id, exc)
                    self._set(tv_id, state="problema", problem=exc.code)
            if self._due():
                self.check()
            with self.lock:
                if self.state["problem"]:
                    self.state["problem"] = None
                    self.save(force=True)
                preparing = any(g.get("state") == "preparando" for g in self.state["games"].values())
            return 30.0 if preparing else None
        except CloudProblem as exc:
            return self._problem(exc)

    def _problem(self, exc: CloudProblem) -> float:
        if exc.code == "red":
            log.info("Nube de juegos: %s", exc)
            return RETRY_WAIT
        with self.lock:
            new = self.state["problem"] != exc.code
            self.state["problem"] = exc.code
            self.save(force=True)
        if new:  # solo se avisa una vez por problema
            self.publish({"type": "game-cloud-problem", "code": exc.code, "message": PROBLEMS.get(exc.code, str(exc))})
        return 3600.0

    @property
    def automatic(self) -> bool:
        """Todos suben solos (JM1-A) y hay permiso de escritura: el hilo sigue despierto para los juegos nuevos."""
        return bool(self.state["all"] and getattr(self.client, "can_write", False))

    def _enroll(self) -> None:
        """JM1-A: cada juego listo para el iPhone entra a «Llevar conmigo», salvo los que quitaste a mano. Los que todavía
        no tienen archivos (falta prepararlos o se instalan desde la Mac) no entran: no hay nada que subir."""
        if not self.automatic:
            return
        with self.lock:
            known = set(self.state["carry"]) | set(self.state["skip"])
        added = False
        for item in self.items():
            if item.id in known or phone_games.match(item) is None:
                continue
            try:
                if not phone_games.game_files(item, self.prepared):
                    continue
            except phone_games.TooManyFiles:
                pass  # entra igual: `sync` lo marca «demasiados» y el iPhone lo dice (un límite no recorta en silencio)
            with self.lock:
                self.state["carry"][item.id] = {"title": item.title, "since": self.clock(), "auto": True}
                game = self.state["games"].setdefault(item.id, {"version": "", "files": {}, "done": 0, "total": 0})
                game["state"] = "en cola"
            added = True
        if added:
            with self.lock:
                self.save(force=True)

    def _due(self) -> bool:
        with self.lock:
            return bool(self.state["weekly"] and self.state["carry"] and self.clock() - float(self.state["checked_at"] or 0) > WEEK)

    def _removals(self) -> None:
        while True:
            with self.lock:
                if not self.state["remove"]:
                    return
                folder = self.state["remove"][0]
            status, _ = self._graph_raw("DELETE", f"/me/drive/special/approot:/{quote(folder)}")
            if status not in (200, 204, 404):
                raise CloudProblem("red", f"OneDrive respondió {status} al borrar")
            with self.lock:
                self.state["remove"].pop(0)
                self.save(force=True)

    def _item(self, tv_id: str) -> LibraryItem | None:
        return next((i for i in self.items() if i.id == tv_id), None)

    def _pending(self) -> list[str]:
        # Lo de los archivos (revisar la carpeta, la huella) va fuera del candado: las listas del iPhone no esperan.
        with self.lock:
            carried = [(tv_id, (self.state["games"].get(tv_id) or {}).get("state")) for tv_id in self.state["carry"]]
        return [tv_id for tv_id, state in carried if state != "listo" or self._changed(tv_id)]

    def _changed(self, tv_id: str) -> bool:
        """El juego cambió en la TV desde que se subió (cambió su huella, o se está volviendo a calcular)."""
        item = self._item(tv_id)
        if item is None:
            return False
        try:
            files = phone_games.game_files(item, self.prepared)
        except phone_games.TooManyFiles:
            return True
        if not files:
            return False
        self.prints.ensure(files)  # si cambió la fecha, se vuelve a calcular (lo grande, en su hilo)
        version = phone_games.game_version(self.prints, files, True)
        return version != (self.state["games"].get(tv_id) or {}).get("version")  # None: se está calculando → sync espera

    def _same(self, tv_id: str, game: dict, mark: dict | None) -> bool:
        """Sigue siendo la misma marca y la misma entrada que se empezó a subir (no se quitó ni se volvió a marcar)."""
        with self.lock:
            return self.state["carry"].get(tv_id) is mark and mark is not None and self.state["games"].get(tv_id) is game

    def _set(self, tv_id: str, **values) -> None:
        with self.lock:
            game = self.state["games"].setdefault(tv_id, {"version": "", "files": {}, "done": 0, "total": 0})
            game.update(values)
            self.save(force=values.get("state") in ("listo", "problema"))

    def sync(self, tv_id: str) -> None:
        item = self._item(tv_id)
        if item is None:
            return self._set(tv_id, state="problema", problem="falta")
        try:
            files = phone_games.game_files(item, self.prepared)
        except phone_games.TooManyFiles:
            return self._set(tv_id, state="problema", problem="demasiados")
        if not files:
            return self._set(tv_id, state="problema", problem="falta")
        self.prints.ensure(files)
        if self.prints.unreadable(files):
            return self._set(tv_id, state="problema", problem="ilegible")
        version = phone_games.game_version(self.prints, files, True)
        if version is None:  # la TV todavía calcula la huella: se vuelve en 30 s
            return self._set(tv_id, state="preparando", problem=None)
        if not self.client.can_write:
            raise CloudProblem("permiso")
        folder = folder_of(tv_id)
        with self.lock:
            game = self.state["games"].setdefault(tv_id, {"version": "", "files": {}, "done": 0, "total": 0})
            old = dict(game.get("files") or {})
            mark = self.state["carry"].get(tv_id)
        # Fase 4: los archivos chicos de un juego con muchos suben juntos en paquetes (el mismo tar que baja el iPhone).
        units = phone_games.units(files, self.prints)
        total = sum(u.size for u in units)
        same = {u.path for u in units if (o := old.get(u.path)) and o.get("id") and o.get("size") == u.size
                and o.get("sha256") == u.sha256}
        done = sum(u.size for u in units if u.path in same)
        self._set(tv_id, state="subiendo", problem=None, total=total, done=done)
        for u in units:
            if u.path in same:
                continue
            if not self._same(tv_id, game, mark):  # lo quitaste (o lo quitaste y volviste a marcar) a media subida
                return None
            item_id = self.upload(tv_id, folder, u, u.sha256, done)
            done += u.size
            with self.lock:
                game["files"][u.path] = {"size": u.size, "sha256": u.sha256, "id": item_id}
                game["done"] = done
                self.save()
        keep = {u.path for u in units}
        for path in [p for p in old if p not in keep]:  # lo que ya no está en el juego
            gone = old[path].get("id")
            if gone:
                status, _ = self._graph_raw("DELETE", f"/me/drive/items/{quote(gone, safe='')}")
                if status not in (200, 204, 404):
                    raise CloudProblem("red", f"OneDrive respondió {status} al borrar")
            with self.lock:
                game["files"].pop(path, None)
        with self.lock:
            if not self._same(tv_id, game, mark):
                return None
            game.update(state="listo", version=version, done=total, uploaded_at=self.clock(), problem=None)
            self.save(force=True)
        self.publish({"type": "game-cloud-changed", "id": tv_id})
        return None

    # --- subir un archivo -------------------------------------------------------------------------------------------
    def upload(self, tv_id: str, folder: str, f: phone_games.Unit, sha: str, before: int, restarts: int = 0) -> str:
        target = f"/me/drive/special/approot:/{quote(folder + '/' + f.path)}"
        if f.size <= SIMPLE_MAX:
            data = self._read(f, 0, f.size)
            status, body = self._graph_raw("PUT", f"{target}:/content", data, {"Content-Type": "application/octet-stream"})
            return self._item_id(status, body)
        key = {"tv": tv_id, "path": f.path, "size": f.size, "sha256": sha}
        with self.lock:
            session = self.state["session"]
        url: str | None = None
        offset = 0
        if isinstance(session, dict) and all(session.get(k) == v for k, v in key.items()) and session.get("url"):
            resumed = self._next_offset(str(session["url"]))  # la TV se reinició a media subida: sigue donde iba
            if resumed is not None:
                url, offset = str(session["url"]), resumed
        if url is None:
            status, body = self._graph_raw("POST", f"{target}:/createUploadSession",
                                           json.dumps({"item": {"@microsoft.graph.conflictBehavior": "replace"}}).encode(),
                                           {"Content-Type": "application/json"})
            created = self._json(body)
            if status not in (200, 201) or not created.get("uploadUrl"):
                self._raise(status, body)
            url, offset = str(created["uploadUrl"]), 0
            with self.lock:
                self.state["session"] = {**key, "url": url}
                self.save(force=True)
        while True:
            end = min(offset + CHUNK, f.size) - 1
            data = self._read(f, offset, end + 1)
            # La dirección de la sesión ya trae su permiso: no se manda la llave de OneDrive.
            status, headers, body = self._send("PUT", url, {"Content-Range": f"bytes {offset}-{end}/{f.size}",
                                                            "Content-Length": str(len(data))}, data)
            if status in (200, 201):
                with self.lock:
                    self.state["session"] = None
                    self.save(force=True)
                return self._item_id(status, body)
            if status == 202:
                nxt = self._ranges(self._json(body))
                offset = nxt if nxt is not None else end + 1
                self._progress(tv_id, before + offset)
                continue
            if status in (404, 410) and restarts < 2:  # la sesión caducó (duran días): una nueva, desde el principio
                with self.lock:
                    self.state["session"] = None
                return self.upload(tv_id, folder, f, sha, before, restarts + 1)
            if status == 416:
                nxt = self._next_offset(url)
                if nxt is not None:
                    offset = nxt
                    continue
            self._raise(status, body)

    def _progress(self, tv_id: str, done: int) -> None:
        with self.lock:
            game = self.state["games"].get(tv_id)
            if game is not None:
                game["done"] = done
            self.save()

    def _next_offset(self, url: str) -> int | None:
        status, _headers, body = self._send("GET", url, {}, None)
        if status != 200:
            return None
        return self._ranges(self._json(body))

    @staticmethod
    def _ranges(data: dict) -> int | None:
        ranges = data.get("nextExpectedRanges") or []
        try:
            return int(str(ranges[0]).split("-")[0]) if ranges else None
        except ValueError:
            return None

    @staticmethod
    def _read(f: phone_games.Unit, start: int, end: int) -> bytes:
        try:
            return f.read(start, end)
        except OSError as exc:
            raise CloudProblem("ilegible", str(exc)) from exc

    # --- revisión semanal -------------------------------------------------------------------------------------------
    def check(self) -> None:
        """Lo subido sigue ahí y completo. Lo que falta o cambió se vuelve a subir solo; no avisa si no hace falta."""
        with self.lock:
            ready = [tv_id for tv_id in self.state["carry"] if (self.state["games"].get(tv_id) or {}).get("state") == "listo"]
        for tv_id in ready:
            remote = self._remote(folder_of(tv_id))
            with self.lock:
                game = self.state["games"].get(tv_id)
                if game is None or tv_id not in self.state["carry"]:  # lo quitaste mientras se revisaba
                    continue
                broken = [p for p, f in game["files"].items() if remote.get(p) != (f.get("id"), f.get("size"))]
                for path in broken:
                    game["files"].pop(path, None)
                if broken:
                    game["state"] = "en cola"
                    log.info("Nube de juegos: %s perdió %d archivos; se vuelven a subir", tv_id, len(broken))
        with self.lock:
            self.state["checked_at"] = self.clock()
            self.save(force=True)
            again = any((self.state["games"].get(t) or {}).get("state") == "en cola" for t in ready)
        if again:
            self.wake.set()

    def _remote(self, folder: str) -> dict[str, tuple[str, int]]:
        found: dict[str, tuple[str, int]] = {}
        todo = [""]
        while todo:
            sub = todo.pop()
            path = f"{folder}/{sub}".rstrip("/")
            url: str | None = f"/me/drive/special/approot:/{quote(path)}:/children?$select=id,name,size,folder,file&$top=200"
            while url:
                status, body = self._graph_raw("GET", url)
                if status == 404:
                    break
                data = self._json(body)
                if status != 200:
                    self._raise(status, body)
                for child in data.get("value") or []:
                    rel = f"{sub}/{child.get('name')}".strip("/")
                    if child.get("folder") is not None:
                        todo.append(rel)
                    else:
                        found[rel] = (str(child.get("id")), int(child.get("size") or 0))
                url = data.get("@odata.nextLink")
        return found

    # --- Microsoft Graph --------------------------------------------------------------------------------------------
    def _send(self, method: str, url: str, headers: dict, data: bytes | None) -> tuple[int, dict, bytes]:
        try:
            return self.send(method, url, headers, data)
        except (OSError, TimeoutError) as exc:
            raise CloudProblem("red", str(exc)) from exc

    def _graph_raw(self, method: str, path: str, data: bytes | None = None, headers: dict | None = None) -> tuple[int, bytes]:
        try:
            token = self.client._access()
        except onedrive.OneDriveAuthError as exc:
            raise CloudProblem("sesion") from exc
        except onedrive.OneDriveError as exc:
            raise CloudProblem("red", str(exc)) from exc
        url = path if path.startswith("http") else f"{GRAPH}{path}"
        status, _headers, body = self._send(method, url, {"Authorization": f"Bearer {token}", **(headers or {})}, data)
        if status in (401, 403, 507):
            self._raise(status, body)
        return status, body

    def _graph(self, method: str, path: str) -> dict:
        status, body = self._graph_raw(method, path)
        if status != 200:
            self._raise(status, body)
        return self._json(body)

    @staticmethod
    def _json(body: bytes) -> dict:
        try:
            data = json.loads(body.decode("utf-8")) if body else {}
        except ValueError:
            return {}
        return data if isinstance(data, dict) else {}

    def _item_id(self, status: int, body: bytes) -> str:
        data = self._json(body)
        if status not in (200, 201) or not data.get("id"):
            self._raise(status, body)
        return str(data["id"])

    def _raise(self, status: int, body: bytes) -> NoReturn:
        code = str((self._json(body).get("error") or {}).get("code") or "")
        if status == 401:
            raise CloudProblem("sesion")
        if status == 403:
            raise CloudProblem("permiso")
        if status == 507 or code == "quotaLimitReached":
            raise CloudProblem("lleno")
        if 400 <= status < 500 and status not in (404, 408, 409, 416, 429):
            raise CloudProblem("rechazo", f"OneDrive respondió {status} {code}".strip())
        raise CloudProblem("red", f"OneDrive respondió {status} {code}".strip())

    # --- guardar ----------------------------------------------------------------------------------------------------
    def save(self, force: bool = False) -> None:
        if self.path is None:
            return
        with self.lock:
            if not force and time.monotonic() - self.saved_at < SAVE_EVERY:
                return
            text = json.dumps(self.state, ensure_ascii=False)
            try:
                self.path.parent.mkdir(parents=True, exist_ok=True)
                tmp = self.path.with_suffix(".tmp")
                tmp.write_text(text, encoding="utf-8")
                tmp.replace(self.path)
                self.saved_at = time.monotonic()
            except OSError as exc:
                log.warning("No se pudo guardar la nube de juegos: %s", exc)


_shared: dict[Path, GameCloud] = {}
_shared_lock = threading.Lock()


def shared(config_dir: Path, make: Callable[[Path], GameCloud]) -> GameCloud:
    """Una sola nube por carpeta de config: la usan el puerto del iPhone y Ajustes de la TV. Si había algo marcado, el hilo
    arranca solo (sigue la subida que iba al reiniciar la TV)."""
    path = config_dir / STATE_FILE
    with _shared_lock:
        if path not in _shared:
            cloud = _shared[path] = make(path)
            if cloud.state["carry"] or cloud.state["remove"] or cloud.automatic:
                cloud.start()
        return _shared[path]


def wake_shared() -> None:
    """Al conectar OneDrive con permiso de escritura (o al cambiar algo que lo haga «automático»): la nube compartida que
    se creó antes, sin permiso, no tenía hilo. Sin esto nada subía hasta reiniciar la TV (1 dic 2026)."""
    with _shared_lock:
        clouds = list(_shared.values())
    for cloud in clouds:
        if cloud.state["carry"] or cloud.state["remove"] or cloud.automatic:
            cloud.start()


def for_catalog(config_dir: Path, catalog) -> GameCloud:
    """La nube de juegos de esta TV: la sesión de OneDrive de Ajustes › Cuentas, sus juegos de emulador y sus huellas."""
    return shared(config_dir, lambda path: GameCloud(
        catalog.onedrive.client, path, lambda: [i for i in catalog.items() if i.category == "emulators"],
        phone_games.fingerprints(config_dir), config_dir / phone_games.PREPARED_DIR, publish=catalog.notify))

"""Abrir y cerrar juegos y apps, qué está abierto, saltar entre ventanas y apagar/suspender."""

from __future__ import annotations

import logging
import threading
import time
from pathlib import Path

from fastapi import APIRouter, HTTPException
from pydantic import BaseModel

from .. import memory, system
from ..sessions import NotLaunchable
from .deps import Deps

log = logging.getLogger(__name__)


class LaunchRequest(BaseModel):
    id: str
    runner: str | None = None
    keep: bool = False  # abrir sin cerrar lo que estaba abierto
    # «Abrir otra vez» tras «No encuentro la ventana de…»: se cierra la copia sin ventana y se abre una nueva.
    again: bool = False


# Lo abierto hace menos que esto aún puede estar arrancando sin ventana (la pantalla de carga lo cubre): no es «perdido».
STILL_OPENING = 20.0  # s
GONE_WAIT = 5.0  # s que «Abrir otra vez» espera a que la copia sin ventana termine de cerrarse


class ArtRequest(BaseModel):
    shown: bool


def humane_error(exc: Exception, what: str = "", runner: str = "") -> str:
    """Errores de Windows/Python en palabras de persona (lo técnico se queda en el log).

    El aviso de la TV ya dice «No pude abrir <juego>»: aquí va la causa útil, no el título otra vez (C5, JT-9). `runner` es con
    qué se abre (Steam, un emulador) cuando se sabe."""
    if isinstance(exc, FileNotFoundError):
        name = Path(exc.filename).stem if getattr(exc, "filename", None) else (what or "el programa")
        return f"No encuentro {name}. ¿Lo moviste o lo desinstalaste? Actualiza la biblioteca desde el menú (☰)."
    if isinstance(exc, PermissionError):
        return f"Windows no me deja abrir {what or 'esto'}. Prueba abrirlo una vez desde el escritorio."
    text = str(exc)
    if "WinError" in text or "Errno" in text:
        if runner == "Steam":
            return "Revisa que Steam esté abierto y con tu sesión iniciada."
        return f"{runner or 'El programa'} no arrancó. Revisa que siga instalado."
    return text


def runner_name(item, runner_id: str | None) -> str:
    """Con qué se abre un juego, para decirlo en el error: «Steam» o el nombre del emulador ("" si no se sabe)."""
    if item is None:
        return ""
    if item.source == "steam" or item.category == "steam":
        return "Steam"
    wanted = runner_id or item.default_runner
    for runner in item.runners or []:
        if runner.id == wanted:
            return runner.name
    return item.runners[0].name if item.runners else ""


def router(d: Deps) -> APIRouter:
    r = APIRouter()
    catalog, shell = d.catalog, d.shell

    @r.post("/api/launch")
    def launch(body: LaunchRequest) -> dict:
        running = catalog.launcher.status()
        if running and running["id"] == body.id and not body.runner:
            if body.again:
                catalog.launcher.stop(force=True)  # la copia sin ventana se cierra antes de abrir otra
                deadline = time.monotonic() + GONE_WAIT
                while catalog.launcher.status() is not None and time.monotonic() < deadline:
                    time.sleep(.1)
            elif shell.resume():
                return {"ok": True, "resumed": True}
            elif time.time() - float(running.get("started") or 0) > STILL_OPENING and catalog.launcher.status():
                # Sigue abierto pero sin ventana (escondida o perdida): antes se contestaba ok y no pasaba nada en pantalla.
                log.warning("%s sigue abierto pero no encuentro su ventana", running["title"])
                raise HTTPException(409, {"code": "no_window", "id": running["id"], "title": running["title"],
                                          "message": f"No encuentro la ventana de {running['title']}"})
        catalog.wait_ready()  # recién arrancado: que termine el escaneo (sabe qué emuladores hay)
        try:
            item = catalog.sessions.launch(body.id, body.runner, keep=body.keep)
        except KeyError:
            raise HTTPException(404, "Ese juego ya no está en tu biblioteca")
        except NotLaunchable as exc:
            raise HTTPException(422, str(exc))
        except (OSError, RuntimeError, ValueError) as exc:
            log.warning("No se pudo abrir %s: %s", body.id, exc)
            found = catalog.get(body.id)
            raise HTTPException(500, humane_error(exc, found.title if found else "", runner_name(found, body.runner)))
        # `reveal`: la pantalla de carga espera el evento launch-ready (el juego ya está listo).
        return {"ok": True, "title": item.title, "reveal": catalog.revealing}

    @r.get("/api/before-play/{item_id:path}")
    def before_play(item_id: str) -> dict:
        """«Antes de jugar»: con poca memoria y un juego pesado, qué programas conviene cerrar (vacío si nada)."""
        import os

        item = catalog.get(item_id)
        room = memory.before_play(item.system if item else None, protect_pids={os.getpid(), os.getppid()})
        return room or {}

    @r.post("/api/launch/art")
    def launch_art(body: ArtRequest) -> dict:
        """La pantalla de carga avisa de su arte (viene en camino / ya se ve): la salida espera a que se vea."""
        catalog.sessions.art(body.shown)
        return {"ok": True}

    @r.post("/api/launch/reveal")
    def launch_reveal() -> dict:
        """B en la pantalla de carga: mostrar ya el juego (o lo que haya)."""
        catalog.sessions.reveal_now()
        return {"ok": True}

    @r.get("/api/status")
    def status() -> dict:
        return d.status()

    @r.post("/api/stop")
    def stop(body: dict | None = None) -> dict:
        # B en la pantalla de carga («cancelled»): lo que cancelaste no cuenta como jugado.
        if body and body.get("cancelled") is True:
            catalog.sessions.forget_launch()
        # También cierra un emulador abierto desde ES-DE si se pidió con Select+Start.
        return {"stopped": shell.stop_game()}

    @r.get("/api/windows")
    def open_windows() -> dict:
        """Ventanas abiertas (como Alt+Tab), para saltar entre ellas con el mando."""
        return {"windows": shell.open_windows()}

    @r.post("/api/windows/focus")
    def focus_window(body: dict) -> dict:
        window = body.get("id")
        if not isinstance(window, int) or isinstance(window, bool):
            raise HTTPException(422, "Falta la ventana")
        if not shell.focus_window(window):
            raise HTTPException(404, "Esa ventana ya no está abierta")
        return {"ok": True}

    @r.post("/api/power")
    def power(body: dict) -> dict:
        action = body.get("action")
        if action not in system.POWER_ACTIONS:
            raise HTTPException(400, "Acción desconocida")
        # Un instante después, para que la respuesta llegue a la interfaz.
        threading.Timer(0.6, system.power, args=(action,)).start()
        return {"ok": True}

    return r

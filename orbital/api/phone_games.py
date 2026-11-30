"""Ajustes › Jugar › Juegos en tu iPhone (NB4): qué juegos puede bajar el iPhone y cuáles falta preparar."""

from __future__ import annotations

import threading
import time

from fastapi import APIRouter
from fastapi.concurrency import run_in_threadpool

from .. import phone_games
from .deps import Deps


def router(d: Deps) -> APIRouter:
    r = APIRouter()
    lock = threading.Lock()
    last: dict = {"at": 0.0, "games": []}

    def prepared_dir():
        from ..config import default_config_path

        return (d.config.source or default_config_path()).parent / phone_games.PREPARED_DIR

    def check(force: bool) -> dict:
        with lock:
            if force or not last["at"] or time.time() - last["at"] > 300:
                items = [i for i in d.catalog.items() if i.category == "emulators"]
                last["games"] = phone_games.summary(items, prepared_dir())
                last["at"] = time.time()
            return {"games": last["games"], "checked": last["at"]}

    @r.get("/api/phone-games")
    async def phone_games_status(force: bool = False) -> dict:
        return await run_in_threadpool(check, force)

    return r

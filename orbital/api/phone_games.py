"""Ajustes › Jugar › Juegos en tu iPhone (NB4): qué juegos puede bajar el iPhone y cuáles falta preparar."""

from __future__ import annotations

import threading
import time

from fastapi import APIRouter, HTTPException
from fastapi.concurrency import run_in_threadpool
from pydantic import BaseModel, Field

from .. import game_cloud, phone_games
from .deps import Deps


class CarryRequest(BaseModel):
    id: str = Field(max_length=200)
    carry: bool


class WeeklyRequest(BaseModel):
    on: bool


def router(d: Deps) -> APIRouter:
    r = APIRouter()
    lock = threading.Lock()
    last: dict = {"at": 0.0, "games": []}

    def config_dir():
        from ..config import default_config_path

        return (d.config.source or default_config_path()).parent

    def prepared_dir():
        return config_dir() / phone_games.PREPARED_DIR

    def check(force: bool) -> dict:
        with lock:
            computing = any(g["state"] == "huella" for g in last["games"])
            if force or computing or not last["at"] or time.time() - last["at"] > 300:
                items = [i for i in d.catalog.items() if i.category == "emulators"]
                prints = phone_games.fingerprints(config_dir())
                if force:
                    prints.retry_failed()  # «Revisar ahora»: lo que no se pudo leer se intenta otra vez
                last["games"] = phone_games.summary(items, prepared_dir(), prints)
                last["at"] = time.time()
            nube = cloud()
            games = [{**g, "cloud": nube.status(g["id"])} for g in last["games"]]
            client = d.catalog.onedrive.client
            return {"games": games, "checked": last["at"],
                    "cloud": {**nube.overview(), "linked": client.linked, "write": client.can_write}}

    def cloud() -> game_cloud.GameCloud:
        return game_cloud.for_catalog(config_dir(), d.catalog)

    @r.post("/api/phone-games/carry")
    async def carry(body: CarryRequest) -> dict:
        """Fase 8, «Llevar conmigo» desde la TV: sube el juego a tu OneDrive o lo quita de ahí."""
        item = next((i for i in d.catalog.items() if i.id == body.id and i.category == "emulators"), None)
        if item is None or phone_games.match(item) is None:
            raise HTTPException(404, "Ese juego no se juega en el iPhone")
        await run_in_threadpool(cloud().carry, item, body.carry)
        return await run_in_threadpool(check, False)

    @r.post("/api/phone-games/weekly")
    async def weekly(body: WeeklyRequest) -> dict:
        """Revisar cada semana lo subido (se puede apagar)."""
        await run_in_threadpool(cloud().set_weekly, body.on)
        return await run_in_threadpool(check, False)

    @r.get("/api/phone-games")
    async def phone_games_status(force: bool = False) -> dict:
        return await run_in_threadpool(check, force)

    return r

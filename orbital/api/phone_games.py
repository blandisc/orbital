"""Ajustes › Jugar › Juegos en tu iPhone (NB4): qué juegos puede bajar el iPhone y cuáles falta preparar.

Switch sin emulador (14 dic 2026): un juego de Switch no se baja tal cual, tu Mac lo convierte en su propia app y la instala
en tu iPhone. La TV también lo pide («Bajar al iPhone») y lo cancela («Cancelar el pedido»), en la misma lista que el
iPhone y la Mac (`switch_prep`, `/api/companion/games/prepare`)."""

from __future__ import annotations

import threading
import time

from fastapi import APIRouter, HTTPException
from fastapi.concurrency import run_in_threadpool
from pydantic import BaseModel, Field

from .. import game_cloud, phone_games, switch_prep
from .deps import Deps


class CarryRequest(BaseModel):
    id: str = Field(max_length=200)
    carry: bool


class WeeklyRequest(BaseModel):
    on: bool


class PrepareRequest(BaseModel):
    id: str = Field(max_length=200)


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
            preps = {e["id"]: e for e in queue().all()}
            games = [{**g, "cloud": nube.status(g["id"]),
                      **({"switch": True, "prep": preps.get(g["id"])} if phone_games.is_switch(g["engine"]) else {})}
                     for g in last["games"]]
            client = d.catalog.onedrive.client
            return {"games": games, "checked": last["at"], **paired(),
                    "cloud": {**nube.overview(), "linked": client.linked, "write": client.can_write}}

    def queue() -> switch_prep.Queue:
        return switch_prep.queue_for(config_dir())

    def paired() -> dict:
        """Si hay un iPhone (o iPad) y una Mac emparejados: sin Mac, el pedido espera; sin iPhone, no hay a dónde."""
        registry = d.extra.get("devices")
        kinds = {x["platform"] for x in registry.listing()} if registry is not None else set()
        return {"iphone": bool(kinds & {"iphone", "ipad"}), "mac": "mac" in kinds}

    def switch_item(game_id: str):
        item = next((i for i in d.catalog.items() if i.id == game_id and i.category == "emulators"), None)
        m = phone_games.match(item) if item is not None else None
        if item is None or m is None or m.console != "switch":
            raise HTTPException(409, "Solo los juegos de Switch se convierten en tu Mac")
        return item

    def switch_status() -> dict:
        """Los juegos de Switch de la TV que tu Mac puede convertir (`switch`) y lo pedido (`games`, la misma lista que lee
        el iPhone en `/api/companion/games/prepare`)."""
        ids = [i.id for i in d.catalog.items()
               if i.category == "emulators" and (m := phone_games.match(i)) is not None and m.console == "switch"]
        return {"games": queue().all(), "switch": ids, **paired()}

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

    @r.get("/api/phone-games/prepare")
    async def prepare_status() -> dict:
        return await run_in_threadpool(switch_status)

    @r.post("/api/phone-games/prepare")
    async def prepare(body: PrepareRequest) -> dict:
        """«Bajar al iPhone» de un juego de Switch desde la TV: lo anota para tu Mac, como cuando lo pide el iPhone. Pedir
        otra vez uno en camino no lo reinicia; uno terminado o fallido vuelve a empezar."""
        def ask() -> dict:
            item = switch_item(body.id)
            partida = phone_games.save_slot(item, {slot.id for slot in d.config.saves})
            queue().ask(item.id, item.title, phone_games.phone_id(item.title), partida=partida, by="tv")
            return switch_status()
        return await run_in_threadpool(ask)

    @r.post("/api/phone-games/prepare/cancel")
    async def prepare_cancel(body: PrepareRequest) -> dict:
        """«Cancelar el pedido»: sale de la lista; la Mac lo nota en su siguiente aviso (404) y deja de armarlo."""
        def cancel() -> dict:
            queue().forget(body.id)
            return switch_status()
        return await run_in_threadpool(cancel)

    @r.get("/api/phone-games")
    async def phone_games_status(force: bool = False) -> dict:
        return await run_in_threadpool(check, force)

    return r

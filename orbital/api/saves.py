"""Partidas para el iPhone: la lista, bajar una, mandar una y regresar una anterior (ver `orbital/saves.py`)."""

from __future__ import annotations

import logging
from pathlib import Path

from fastapi import APIRouter, HTTPException, Request
from fastapi.concurrency import run_in_threadpool
from fastapi.responses import Response

from ..config import default_config_path, expand
from ..saves import SaveError, SaveStore
from .deps import Deps

log = logging.getLogger(__name__)


def store_for(d: Deps) -> SaveStore:
    store = d.extra.get("saves")
    if store is None:
        folder = (d.config.source or default_config_path()).parent / "partidas"
        from .. import phone_games

        store = d.extra["saves"] = SaveStore(d.config.saves, folder, expand,
                                             auto=lambda: phone_games.auto_saves(d.catalog.items()))
    return store


def router(d: Deps) -> APIRouter:
    r = APIRouter()

    def who(request: Request) -> str:
        """Quién pide la partida, para la bitácora: el nombre del aparato o «la TV» (2 dic: no quedaba rastro)."""
        device = getattr(request.state, "device", None)
        return f"{device.get('name')} ({device.get('platform')})" if device else "la TV"

    def fail(exc: SaveError) -> HTTPException:
        return HTTPException(exc.status, {"detail": exc.message, **exc.extra} if exc.extra else exc.message)

    def busy() -> None:
        """Con un juego abierto en la TV no se escribe ninguna partida: el emulador la pisaría al cerrar (P26)."""
        running = d.catalog.launcher.status()
        if running is not None:
            raise HTTPException(423, {"detail": "Se está jugando en la TV", "title": running.get("title")})

    @r.get("/api/saves")
    async def saves_list() -> dict:
        return {"saves": await run_in_threadpool(store_for(d).list)}

    @r.get("/api/saves/{slot_id}")
    async def save_info(slot_id: str) -> dict:
        try:
            info = await run_in_threadpool(store_for(d).info, slot_id)
            info["history"] = await run_in_threadpool(store_for(d).history, slot_id)
            return info
        except SaveError as exc:
            raise fail(exc) from exc

    @r.get("/api/saves/{slot_id}/bundle")
    async def save_bundle(slot_id: str, request: Request) -> Response:
        try:
            data, digest = await run_in_threadpool(store_for(d).bundle, slot_id)
        except SaveError as exc:
            log.info("partida %s: %s la pidió, %s", slot_id, who(request), exc.status)
            raise fail(exc) from exc
        log.info("partida %s: %s se llevó %s (%d B)", slot_id, who(request), digest[:8], len(data))
        return Response(data, media_type="application/zip", headers={"X-Save-Hash": digest, "Cache-Control": "no-store"})

    @r.put("/api/saves/{slot_id}/bundle")
    async def save_upload(slot_id: str, request: Request, base: str = "", force: bool = False) -> dict:
        busy()
        data = await request.body()
        try:
            digest = await run_in_threadpool(store_for(d).write, slot_id, data, base or None, force)
        except SaveError as exc:
            log.info("partida %s: %s mandó una, %s", slot_id, who(request), exc.status)
            raise fail(exc) from exc
        log.info("partida %s: %s dejó %s (%d B, force=%s)", slot_id, who(request), digest[:8], len(data), force)
        return {"hash": digest}

    @r.post("/api/saves/{slot_id}/restore")
    async def save_restore(slot_id: str, body: dict, request: Request) -> dict:
        busy()
        name = Path(str(body.get("name") or "")).name
        log.info("partida %s: %s regresó %s", slot_id, who(request), name)
        try:
            return {"hash": await run_in_threadpool(store_for(d).restore, slot_id, name)}
        except SaveError as exc:
            raise fail(exc) from exc

    return r

"""Partidas para el iPhone: la lista, bajar una, mandar una y regresar una anterior (ver `orbital/saves.py`)."""

from __future__ import annotations

from pathlib import Path

from fastapi import APIRouter, HTTPException, Request
from fastapi.concurrency import run_in_threadpool
from fastapi.responses import Response

from ..config import default_config_path, expand
from ..saves import SaveError, SaveStore
from .deps import Deps


def store_for(d: Deps) -> SaveStore:
    store = d.extra.get("saves")
    if store is None:
        folder = (d.config.source or default_config_path()).parent / "partidas"
        store = d.extra["saves"] = SaveStore(d.config.saves, folder, expand)
    return store


def router(d: Deps) -> APIRouter:
    r = APIRouter()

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
    async def save_bundle(slot_id: str) -> Response:
        try:
            data, digest = await run_in_threadpool(store_for(d).bundle, slot_id)
        except SaveError as exc:
            raise fail(exc) from exc
        return Response(data, media_type="application/zip", headers={"X-Save-Hash": digest, "Cache-Control": "no-store"})

    @r.put("/api/saves/{slot_id}/bundle")
    async def save_upload(slot_id: str, request: Request, base: str = "", force: bool = False) -> dict:
        busy()
        data = await request.body()
        try:
            digest = await run_in_threadpool(store_for(d).write, slot_id, data, base or None, force)
        except SaveError as exc:
            raise fail(exc) from exc
        return {"hash": digest}

    @r.post("/api/saves/{slot_id}/restore")
    async def save_restore(slot_id: str, body: dict) -> dict:
        busy()
        name = Path(str(body.get("name") or "")).name
        try:
            return {"hash": await run_in_threadpool(store_for(d).restore, slot_id, name)}
        except SaveError as exc:
            raise fail(exc) from exc

    return r

"""Las rutas lentas (listas y fichas) hacen fila aparte.

FastAPI corre cada ruta normal (`def`, no `async def`) en un hilo del mismo grupo de 40. Si 60 listas de «Para ti»
tardaban, ocupaban los 40 y `/api/status` (lo que el mando y el iPhone preguntan a cada rato) esperaba detrás de ellas.
Con `@slow`, esas rutas usan su propio tope (`SLOW_LIMIT` a la vez): las demás siempre encuentran lugar.

El control del iPhone tiene su propio carril (`@remote`, 13 dic 2026: «últimamente me está fallando mucho el control»): una
tecla y «qué hay en la TV» no esperan detrás de nada. Medido en el demo con 60 peticiones lentas en el puerto público (listas
de «Para ti» de 2 s, como cuando TMDB o Trakt tardan): una tecla del iPhone llegaba a la interfaz en 1,2 s (mediana) y
hasta 1,5 s, justo lo que el iPhone espera antes de tirarla (`keyFreshness`); `/api/companion/now`, hasta 1,8 s.

Quién es dueño de qué: `_limiters` (un tope por bucle de eventos y por carril: el servidor tiene uno; las pruebas, uno por
cliente) se llena bajo `_lock`.
"""

from __future__ import annotations

import asyncio
import functools
import inspect
import threading
import typing
import weakref
from collections.abc import Callable
from typing import Any, Literal, TypeVar

import anyio
import anyio.to_thread

SLOW_LIMIT = 16  # listas y fichas a la vez; el resto espera su turno sin quitarle hilos a las demás rutas
REMOTE_LIMIT = 8  # el control del iPhone: cada una tarda milisegundos; ocho a la vez sobran (el iPhone las manda en fila)

F = TypeVar("F", bound=Callable[..., Any])
Lane = Literal["slow", "remote"]  # C15 (ronda 2): un carril que no existe es un error de tipos, no un KeyError

_lock = threading.Lock()
_limiters: weakref.WeakKeyDictionary[asyncio.AbstractEventLoop, dict[Lane, anyio.CapacityLimiter]] = weakref.WeakKeyDictionary()
_LIMITS: dict[Lane, int] = {"slow": SLOW_LIMIT, "remote": REMOTE_LIMIT}


def limiter(lane: Lane = "slow") -> anyio.CapacityLimiter:
    """El tope de un carril (`slow` o `remote`) en el bucle que corre (se llama desde dentro de él)."""
    loop = asyncio.get_running_loop()
    with _lock:
        lanes = _limiters.setdefault(loop, {})
        found = lanes.get(lane)
        if found is None:
            found = lanes[lane] = anyio.CapacityLimiter(_LIMITS[lane])
        return found


def slow(fn: F) -> F:
    """Corre la ruta en un hilo, como siempre, pero con el tope de las rutas lentas. La firma (parámetros y respuesta)
    queda igual: FastAPI la lee de la función original, ya con los tipos resueltos."""
    return _in_lane(fn, "slow")


def remote(fn: F) -> F:
    """El carril del control del iPhone: un hilo propio aunque los 40 de siempre estén ocupados (anyio crea el hilo; el
    tope de 40 es solo del carril de siempre)."""
    return _in_lane(fn, "remote")


async def in_lane(fn: Callable[..., Any], *args: Any, lane: Lane = "remote") -> Any:
    """Corre `fn(*args)` en un hilo del carril (`remote` o `slow`), desde una ruta `async` (la espera larga del control
    del iPhone espera en el bucle y solo toma hilo para leer la TV)."""
    return await anyio.to_thread.run_sync(functools.partial(fn, *args), limiter=limiter(lane))


def _in_lane(fn: F, lane: Lane) -> F:
    hints = typing.get_type_hints(fn)
    sig = inspect.signature(fn)
    sig = sig.replace(parameters=[p.replace(annotation=hints.get(p.name, p.annotation)) for p in sig.parameters.values()],
                      return_annotation=hints.get("return", sig.return_annotation))

    @functools.wraps(fn)
    async def run(*args: Any, **kwargs: Any) -> Any:
        return await anyio.to_thread.run_sync(functools.partial(fn, *args, **kwargs), limiter=limiter(lane))

    del run.__wrapped__  # FastAPI lee la firma de aquí abajo (con los tipos ya resueltos), no de la original
    run.__signature__ = sig  # type: ignore[attr-defined]
    run.__annotations__ = dict(hints)
    return typing.cast(F, run)

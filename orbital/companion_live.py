"""CC · El control del iPhone al día sin preguntar a cada rato (Fernando, 13 dic 2026: «el control no refleja lo que está
en la TV y a veces se atrasa»).

Antes el iPhone preguntaba `/api/companion/now` cada 5 s y, tras una tecla, adivinaba cuándo volver a preguntar: veía la
pantalla de antes o pedía de más. Ahora:

- **Una revisión (`rev`)**: sube con cada cosa que cambia lo que el control enseña: un reporte de la interfaz (pantalla,
  foco, leyenda; `POST /api/ui/state`), lo que suena, el juego, el volumen, los controles o lo que está al frente.
- **Esperar sin hilo**: `GET /api/companion/now?since=<rev>&wait=20` espera en el bucle de eventos (un futuro, no un hilo
  dormido) y contesta en cuanto `rev` cambia, o al vencerse. Mientras alguien espera, una vez por segundo se mira lo que
  la interfaz no reporta (lo que suena, el volumen, la ventana al frente); si cambió, otra revisión.
- **Teclas sin repetir**: cada aparato manda `seq` creciente; una petición repetida (el iPhone reintenta porque no le
  llegó la respuesta) o atrasada no se aplica dos veces.

Quién es dueño de qué: todo lo de `Live` se toca bajo `_lock` (lo usan el puerto local, el público, el de la red de casa y
los hilos de las rutas). Los que esperan son `(bucle, futuro)`: se despiertan con `call_soon_threadsafe`, desde cualquier
hilo o bucle.
"""

from __future__ import annotations

import asyncio
import json
import threading
import time
from collections.abc import Awaitable, Callable

SAMPLE_EVERY = 1.0  # s: mientras alguien espera, cada cuánto se mira lo que la interfaz no reporta
WAIT_MAX = 25.0  # s: lo más que se deja esperar una petición (Funnel y iOS aguantan más; así nunca se corta a medias)
MAX_WAITERS = 32  # más que esto esperando a la vez: se contesta al momento (nunca se acumulan conexiones abiertas)
SEQ_DEVICES = 64  # aparatos recordados con su última tecla


def _settle(fut: asyncio.Future) -> None:
    if not fut.done():
        fut.set_result(None)


class Live:
    """La revisión del estado que enseña el control, quién espera a que cambie y la última tecla de cada aparato."""

    def __init__(self, clock: Callable[[], float] = time.time) -> None:
        self._lock = threading.Lock()
        self.clock = clock
        self.rev = 0
        self.at = clock()  # cuándo cambió por última vez (hora de la TV, en segundos)
        self._seen: str | None = None  # lo último que se leyó de la TV (ver `observe`)
        self._waiters: list[tuple[asyncio.AbstractEventLoop, asyncio.Future]] = []
        self._sampled_at = float("-inf")
        self._seqs: dict[str, tuple[int, str]] = {}  # aparato -> (última seq aplicada, a dónde fue)

    # --- la revisión -------------------------------------------------------------------------------------------------
    def bump(self) -> int:
        """Algo cambió: otra revisión, y despierta a todos los que esperan."""
        with self._lock:
            self.rev += 1
            self.at = self.clock()
            rev, waiters, self._waiters = self.rev, self._waiters, []
        for loop, fut in waiters:
            try:
                loop.call_soon_threadsafe(_settle, fut)
            except RuntimeError:  # ese bucle ya se cerró (la prueba terminó, o el servidor se apaga)
                pass
        return rev

    def observe(self, key: object) -> int:
        """Lo que se acaba de leer de la TV (sin lo que cambia solo, como el minuto del video). Si es distinto de lo último
        visto, otra revisión. La primera lectura solo queda de referencia."""
        text = json.dumps(key, sort_keys=True, ensure_ascii=False, default=str)
        with self._lock:
            if text == self._seen:
                return self.rev
            first = self._seen is None
            self._seen = text
            if first:
                return self.rev
        return self.bump()

    @property
    def waiting(self) -> int:
        with self._lock:
            return len(self._waiters)

    def _sample_due(self) -> bool:
        now = time.monotonic()
        with self._lock:
            if now - self._sampled_at < SAMPLE_EVERY * .8:
                return False  # otro que espera ya miró hace un momento
            self._sampled_at = now
            return True

    def _drop(self, fut: asyncio.Future) -> None:
        with self._lock:
            self._waiters = [w for w in self._waiters if w[1] is not fut]

    async def wait(self, since: int, timeout: float, sample: Callable[[], Awaitable[object]] | None = None) -> bool:
        """Espera (en el bucle, sin hilo) a que `rev` deje de ser `since`. True si cambió; False si se venció. `sample`
        mira lo que nadie reporta (lo corre uno solo de los que esperan, una vez por segundo)."""
        loop = asyncio.get_running_loop()
        end = loop.time() + max(0.0, min(float(timeout), WAIT_MAX))
        while True:
            with self._lock:
                if self.rev != since:
                    return True
                if len(self._waiters) >= MAX_WAITERS:
                    return False
                fut = loop.create_future()
                self._waiters.append((loop, fut))
            left = end - loop.time()
            if left <= 0:
                self._drop(fut)
                return False
            try:
                await asyncio.wait_for(fut, min(left, SAMPLE_EVERY))
            except TimeoutError:
                pass
            finally:
                self._drop(fut)
            if sample is not None and self.rev == since and self._sample_due():
                await sample()

    # --- las teclas de cada aparato ----------------------------------------------------------------------------------
    def claim(self, device: str, seq: int) -> tuple[int, str] | None:
        """¿Es nueva esta tecla? None si sí (queda como la última de ese aparato); si no, (la última aplicada, a dónde
        fue): una repetida o atrasada no se vuelve a aplicar."""
        with self._lock:
            last = self._seqs.get(device)
            if last is not None and seq <= last[0]:
                return last
            self._seqs[device] = (seq, "")
            if len(self._seqs) > SEQ_DEVICES:
                del self._seqs[next(iter(self._seqs))]  # el más viejo
            return None

    def applied(self, device: str, seq: int, target: str) -> None:
        with self._lock:
            if self._seqs.get(device, (None,))[0] == seq:
                self._seqs[device] = (seq, target)

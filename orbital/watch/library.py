"""Tu biblioteca: Cinemeta, Trakt y Seguir viendo."""

from __future__ import annotations

import json
import logging
import threading
import time
from concurrent.futures import ThreadPoolExecutor

from ..atomic import atomic_write
from ..library import cinemeta
from ..library import trakt as trakt_api
from ..library.models import LibraryItem
from .base import NOT_LINKED, _Base
from .items import enrich_watch_item

log = logging.getLogger("orbital.watch")  # el mismo nombre de siempre: los avisos y la bitácora no cambian


_CACHE_LOCK = threading.Lock()


RETRY_SECONDS = 1.5  # Cinemeta: espera antes del segundo intento
# «Quitada de Seguir viendo · Deshacer»: Trakt borra tu avance hasta que el aviso se fue (el aviso dura 8 s, UNDO_MS de
# main.js; un poco más por si el «Deshacer» llega tarde por la red).
DISMISS_UNDO_SECONDS = 10.0


class _Library(_Base):
    """Tu biblioteca: Cinemeta, Trakt y Seguir viendo."""

    # --- Lo tuyo de videos tal como se vio la última vez (Trakt) ---------------------------------------------------------
    # Arranque en frío (27 nov 2026): con Trakt al mando lo que estás viendo vivía solo en memoria, y al
    # reiniciar «A continuación» salía con 5 tarjetas (los juegos) y se llenaba hasta que Trakt contestaba (de 10 a 37 s,
    # medido). Ahora lo último que se publicó se guarda y el escaneo lo incluye: sale desde el primer segundo y Trakt lo pone al
    # día cuando contesta.
    def _load_videos_cache(self) -> list[LibraryItem]:
        if not self._videos_cache:
            return []
        try:
            return [LibraryItem.from_dict(d) for d in json.loads(self._videos_cache.read_text(encoding="utf-8"))]
        except (OSError, ValueError, TypeError, AttributeError, KeyError):
            return []

    def _put_videos(self, items: list[LibraryItem]) -> None:
        """Pone lo tuyo de videos en la biblioteca y lo guarda para el próximo arranque."""
        self.store.replace_source("stremio", items)
        self.videos = items
        if not self._videos_cache:
            return
        try:
            with _CACHE_LOCK:
                if items:
                    self._videos_cache.parent.mkdir(parents=True, exist_ok=True)
                    atomic_write(self._videos_cache, json.dumps([i.to_dict() for i in items], ensure_ascii=False), encoding="utf-8")
                else:
                    self._videos_cache.unlink(missing_ok=True)  # sin cuentas (o sin nada): el próximo arranque tampoco enseña nada viejo
        except OSError:
            log.warning("No pude guardar lo tuyo de videos en caché", exc_info=True)

    def _enrich(self, items: list[LibraryItem]) -> None:
        wanted = [i for i in items if i.extra.get("kind") in ("movie", "series")]

        def meta(item: LibraryItem):
            # Con ~200 títulos a la vez alguno falla por un instante: un segundo intento antes de rendirse.
            for attempt in range(2):
                try:
                    return item, self.cinemeta.meta(item.extra["kind"], item.extra["meta_id"])
                except cinemeta.CinemetaError:
                    if attempt == 0:
                        time.sleep(RETRY_SECONDS)
            return item, None

        with ThreadPoolExecutor(max_workers=6) as pool:
            for item, info in pool.map(meta, wanted):
                if info:
                    try:
                        enrich_watch_item(item, info)
                    except (TypeError, ValueError, AttributeError) as exc:  # una ficha rara no tumba al resto
                        log.warning("Cinemeta: ficha rara de %s (%s)", item.title, exc)

    def dismiss_continue(self, meta_id: str, later: bool = False) -> None:
        """"Quitar de Seguir viendo": borra tu avance en Trakt (desaparece también en el iPhone). Con `later` (el aviso
        «Quitada de Seguir viendo · Deshacer», 16 nov 2026, como el iPhone) sale ya de Seguir viendo, pero Trakt lo borra
        hasta que el aviso se fue (`undo_dismiss`)."""
        if self.trakt_library.client() is None and self.trakt_library.local is None:
            raise LookupError(NOT_LINKED)
        self._dismiss_due(meta_id)  # otro «Quitar» del mismo título que seguía esperando: ya va
        before = self.state.prefs(f"stremio:{meta_id}").get("dismissed")
        # Una serie al día en Trakt no tiene avance que borrar: la consola recuerda cuándo la quitaste.
        self.state.set_pref(f"stremio:{meta_id}", "dismissed", time.time())
        if later:
            timer = threading.Timer(DISMISS_UNDO_SECONDS, self._dismiss_due, args=(meta_id,))
            timer.daemon = True
            self._dismissing[meta_id] = (timer, before)
            timer.start()
            self._publish_videos()  # fuera de Seguir viendo ya, sin esperar a Trakt
        else:
            self._forget_progress(meta_id)
            self._publish_videos()
        self.events.publish({"type": "library-changed"})

    def undo_dismiss(self, meta_id: str) -> None:  # con o sin Trakt: lo de la TV vuelve igual
        """«Deshacer» del aviso: vuelve a Seguir viendo como estaba (Trakt nunca supo). LookupError si ya se borró."""
        pending = self._dismissing.pop(meta_id, None)  # atómico: o lo toma el temporizador o el «Deshacer», nunca los dos
        if pending is None:
            raise LookupError("Ya lo quité de Trakt")
        timer, before = pending
        timer.cancel()
        self.state.set_pref(f"stremio:{meta_id}", "dismissed", before)
        self._publish_videos()
        self.events.publish({"type": "library-changed"})

    def _dismiss_due(self, meta_id: str) -> None:
        """El aviso ya se fue: ahora sí se borra tu avance en Trakt."""
        pending = self._dismissing.pop(meta_id, None)
        if pending is None:
            return
        pending[0].cancel()
        try:
            self._forget_progress(meta_id)
        except trakt_api.TraktError as exc:
            log.warning("No pude borrar tu avance de %s en Trakt: %s", meta_id, exc)

    def _forget_progress(self, meta_id: str) -> None:
        """Lo que se borra de verdad: lo de un canal a medias y tu avance en Trakt."""
        if self.trakt_library.channel is not None:
            self.trakt_library.channel.dismiss(meta_id)  # V2: lo de un canal a medias tampoco se retoma
        trakt = self.trakt_library.client()
        if trakt is not None:
            playback, _, _, _ = self.trakt_library.snapshot()
            for row in playback:
                if row["meta_id"] == meta_id and row.get("id") is not None:
                    trakt.remove_playback(row["id"])
            self.trakt_library.forget("paused")
            self.refresh_trakt()

    def refresh_cinemeta(self, background: bool = False) -> bool:
        """Películas y series populares (Cinemeta, el catálogo público; no necesita cuenta)."""
        if not self.config.stremio.enabled:
            return False
        if background:
            threading.Thread(target=self.refresh_cinemeta, daemon=True).start()
            return True
        try:
            items = [*cinemeta.catalog_items("movie", self.localizer.catalog("movie", self.cinemeta.catalog("movie"))),
                     *cinemeta.catalog_items("series", self.localizer.catalog("series", self.cinemeta.catalog("series")))]
        except cinemeta.CinemetaError as exc:
            log.warning("Populares de Cinemeta: %s", exc)
            return False
        self.store.replace_source("cinemeta", items)
        self.cinemeta_items = items
        self.events.publish({"type": "library-changed"})
        return True

    def refresh_if_stale(self) -> None:
        if self.trakt_library.stale():
            self.refresh_trakt(background=True)

    def _trakt_saved(self) -> None:
        """Trakt guardó dónde ibas o que ya lo viste: Seguir viendo se vuelve a armar con eso (por detrás)."""
        self.trakt_library.forget("paused")
        self.trakt_library.forget("watched")
        self.refresh_trakt(background=True)

    def refresh_trakt(self, background: bool = False, force: bool = False) -> bool:
        """Pregunta a Trakt si cambió algo (lo que viste o guardaste en el iPhone) y, si sí, vuelve a armar Seguir viendo y
        Mi lista. En segundo plano no bloquea a quien llama."""
        if not self.config.stremio.enabled:
            return False
        if background:
            threading.Thread(target=self.refresh_trakt, kwargs={"force": force}, daemon=True, name="trakt-sync").start()
            return True
        if not self._trakt_busy.acquire(blocking=False):
            return False
        try:
            if not self.trakt_library.refresh(force=force):
                return False
            self._publish_videos()
        finally:
            self._trakt_busy.release()
        return True

    def _publish_videos(self) -> None:
        """Vuelve a poner la biblioteca de videos (Trakt) y avisa a la pantalla."""
        merged = self.trakt_library.merged([])
        # Lo que viene de Trakt aún no tiene sinopsis ni nombre del episodio: Cinemeta (con caché) antes de mostrarlo.
        self._enrich([i for i in merged if i.extra.get("from_trakt") and not i.extra.get("episode_title")
                      and (i.category == "continue" or not i.extra.get("description"))])
        with self._publish_lock:
            self._put_videos(merged)
        self.events.publish({"type": "library-changed"})

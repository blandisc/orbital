"""El avance: dónde te quedaste, las elecciones que se recuerdan y guardar el progreso."""

from __future__ import annotations

import logging
import threading
import time

from ..library import cinemeta
from ..library import subtitles as subtitle_lib
from ..local_library import DONE, next_episode
from ..scrobble import not_the_video
from .sources import _Sources

log = logging.getLogger("orbital.watch")  # el mismo nombre de siempre: los avisos y la bitácora no cambian


class _Progress(_Sources):
    """El avance: dónde te quedaste, las elecciones que se recuerdan y guardar el progreso."""

    def _player_finished(self, meta: dict, position: float, duration: float, watched: float) -> None:
        self._save_progress(meta, position, duration, watched, refresh=True)
        if not self.trakt_library.active:  # sin Trakt nadie más avisa: Seguir viendo se arma con lo de la TV
            threading.Thread(target=self._publish_videos, daemon=True, name="lo-de-la-tv").start()
        # V2: terminaste desde la ficha el episodio que dejaste a medias en un canal: Seguir viendo vuelve a tu orden.
        store = self.trakt_library.channel
        imdb, video = meta.get("meta_id"), meta.get("video_id")
        if store is not None and imdb and video and store.owns(imdb, video) and (meta.get("finished") or (duration and position >= duration * .9)):
            store.finished(imdb, video, time.time(), self.trakt_library.your_next(imdb))

    def _subtitle_search(self, meta: dict, url: str | None) -> list[dict] | None:
        """Los subtítulos de internet de lo que ves (todos los idiomas), con la huella del archivo si el servidor la da (dos
        pedidos de 64 KB): los de tu copia exacta salen primero. None si nadie contestó."""
        kind = "series" if meta.get("kind") == "series" else "movie"
        if not meta.get("video_id"):
            return None
        cache = self.__dict__.setdefault("_fingerprints", {})
        if url and url not in cache:
            cache[url] = subtitle_lib.remote_fingerprint(url)
        return self.streams.subtitle_options(kind, meta["video_id"], cache.get(url) if url else None)

    def _remember_sub_release(self, meta: dict, release: str | None) -> None:
        """«Este va bien» en una serie: la copia de ese subtítulo («…-NTb»). En los siguientes episodios, los subtítulos
        del mismo grupo van primero."""
        if meta.get("meta_id") and release:
            self.state.set_pref(f"stremio:{meta['meta_id']}", "sub_release", release)

    BAD_SUBS_KEPT = 50  # «Este no quedó» de un título: los últimos (una serie junta los de todos sus episodios)

    def _bad_subtitles(self, meta: dict) -> list[str]:
        """Los subtítulos que dijiste «Este no quedó» en este título (su dirección, o «t:idioma:nombre» del video)."""
        if not meta.get("meta_id"):
            return []
        saved = self.state.prefs(f"stremio:{meta['meta_id']}").get("sub_bad")
        return [k for k in saved if isinstance(k, str)] if isinstance(saved, list) else []

    def _remember_bad_subtitle(self, meta: dict, key: str) -> None:
        if meta.get("meta_id") and key:
            kept = [k for k in self._bad_subtitles(meta) if k != key] + [key]
            self.state.set_pref(f"stremio:{meta['meta_id']}", "sub_bad", kept[-self.BAD_SUBS_KEPT:])

    def _safe_remember(self, meta: dict) -> None:
        try:
            self._remember_choice(meta)
        except Exception:  # noqa: BLE001 - recordar la fuente nunca tumba el guardado del avance
            log.exception("No pude recordar la fuente y los subtítulos")

    def resume_choice(self, meta_id: str, video_id: str) -> dict | None:
        """Con qué fuente y qué subtítulos dejaste ese video (para «Continuar»), o None."""
        saved = self.state.prefs(f"stremio:{meta_id}").get("resume")
        return saved if isinstance(saved, dict) and saved.get("video_id") == video_id else None

    def _remember_choice(self, meta: dict) -> None:
        """Junto a «dónde ibas»: la fuente (su huella) y la pista de subtítulos que tenías."""
        if not meta.get("meta_id") or not meta.get("video_id") or meta.get("live"):
            return
        choice = {"video_id": meta["video_id"], "source": meta.get("source_key"), "sub": self.player.current_subtitle(),
                  "audio": self.player.current_audio(),
                  # La versión la elegiste tú (no la app): «Continuar» aquí y en el iPhone, iPad o Mac la respeta.
                  "source_chosen": bool(meta.get("source_chosen") and meta.get("source_key"))}
        saved = self.state.prefs(f"stremio:{meta['meta_id']}").get("resume") or {}
        now = time.time()
        # Con su hora: en «Continuar» gana lo último que viste, aquí o en el iPhone, iPad o Mac (`apply_resume`). La hora se
        # renueva aunque no cambies nada (a lo más una vez por minuto): lo último visto aquí sigue siendo lo más reciente.
        if choice != {k: v for k, v in saved.items() if k != "at"} or now - float(saved.get("at") or 0) >= 50:
            self.state.set_pref(f"stremio:{meta['meta_id']}", "resume", {**choice, "at": now})

    def apply_resume(self, meta_id: str, choice: dict) -> bool:
        """Lo que tenías puesto en otro aparato (iPhone, iPad, Mac) al guardar tu avance: se queda si es más reciente que lo
        de aquí, para que «Continuar» en la TV siga con esa fuente, ese audio y esos subtítulos. False si lo de aquí es más nuevo."""
        saved = self.state.prefs(f"stremio:{meta_id}").get("resume") or {}
        if float(saved.get("at") or 0) >= float(choice.get("at") or 0):
            return False
        self.state.set_pref(f"stremio:{meta_id}", "resume", choice)
        return True

    def resumes_for(self, meta_ids: list[str]) -> dict:
        """«Continuar» en otro aparato: lo que recuerda la TV de cada título (fuente, audio, subtítulos y su hora)."""
        out = {}
        for meta_id in meta_ids:
            saved = self.state.prefs(f"stremio:{meta_id}").get("resume")
            if isinstance(saved, dict) and saved.get("video_id"):
                out[meta_id] = saved
        return out

    def _save_progress(self, meta: dict, position: float, duration: float, watched: float, refresh: bool) -> None:
        """Lo que la consola recuerda de lo que viste (con qué versión y subtítulos lo dejaste, para «Continuar»). Dónde
        te quedaste lo guarda Trakt (scrobble.py). Se llama cada minuto, al pausar y al terminar."""
        if not_the_video(meta, duration):  # un relleno de 30 s no «termina» una película de dos horas
            log.info("No guardo avance de %s: el video dura %d s (no es el título)", meta.get("video_id"), duration)
            return
        if position >= 60:
            self._safe_remember(meta)
        self._save_locally(meta, position, duration)

    def _save_locally(self, meta: dict, position: float, duration: float) -> None:
        """Dónde ibas y lo que viste también quedan en la TV (con o sin Trakt, 3 dic 2026). Sin Trakt, se sube al conectarlo."""
        local = self.trakt_library.local
        kind, imdb = meta.get("kind"), meta.get("meta_id")
        video = str(meta.get("video_id") or imdb or "")
        if local is None or kind not in ("movie", "series") or not isinstance(imdb, str) or not imdb.startswith("tt")                 or meta.get("clip"):
            return
        following = None
        if kind == "series" and duration and position >= duration * DONE:
            try:
                following = next_episode(self.cinemeta.meta(kind, imdb), video)
            except cinemeta.CinemetaError:
                following = None
        try:
            local.progress(kind, imdb, video, position, duration, synced=self.trakt_library.active,
                           title=str(meta.get("title") or ""), following=following)
        except Exception:  # noqa: BLE001 - guardar aquí nunca tumba el reproductor
            log.exception("No pude guardar en la TV dónde ibas")

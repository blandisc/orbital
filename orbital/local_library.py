"""Lo tuyo de videos guardado en la TV (como `LocalLibrary.swift` del iPhone): Mi lista, dónde ibas y lo que viste.

Fernando, 3 dic 2026: «que la tele también lo guarde. También Trakt. O sea, que sean los dos». La TV guarda siempre aquí
(en el estado de Orbital) y, con Trakt conectado, también allá. Sin Trakt todo funciona con esto; con Trakt se junta con lo de
Trakt sin repetidos (un título es uno solo, por su IMDb) y lo que hiciste sin Trakt se sube cuando lo conectas
(`pending_uploads`, por la cola de Trakt), como el iPhone: «lo que este aparato aún no le manda, manda».

Un título: {"kind", "title", "in_list", "listed_at", "video_id", "position", "duration", "at", "next_up", "seen": {video: cuándo},
"up": {"list": bool, "progress": bool, "seen": [video, …]}}. `up` es lo que Trakt aún no sabe (hecho sin Trakt).
"""

from __future__ import annotations

import threading
import time
from collections.abc import Callable
from dataclasses import replace

from .library.models import LibraryItem

KEY = "local_library"
DONE = .9  # visto: el 90 % (como el reproductor le dice a Trakt)
MIN_POSITION = 60  # s: menos que esto no es «a medias» (abriste y cerraste)


def next_episode(info: dict | None, video_id: str) -> str | None:
    """El episodio que sigue a `video_id` en la ficha de Cinemeta (sin especiales), o None si era el último."""
    videos = [v for v in (info or {}).get("videos") or [] if isinstance(v, dict) and v.get("id")
              and isinstance(v.get("season"), int) and isinstance(v.get("episode"), int) and v["season"] > 0]
    videos.sort(key=lambda v: (v["season"], v["episode"]))
    ids = [v["id"] for v in videos]
    if video_id in ids and ids.index(video_id) + 1 < len(ids):
        return ids[ids.index(video_id) + 1]
    return None


class LocalLibrary:
    """`load()`/`save(data)`: {IMDb: título} en el estado de Orbital."""

    def __init__(self, load: Callable[[], dict | None], save: Callable[[dict], None], clock: Callable[[], float] = time.time) -> None:
        self.load, self.save, self.clock = load, save, clock
        self._lock = threading.Lock()

    def data(self) -> dict[str, dict]:
        raw = self.load() or {}
        return {k: dict(v) for k, v in raw.items() if isinstance(v, dict) and k.startswith("tt")}

    def entry(self, imdb: str) -> dict | None:
        return self.data().get(imdb)

    def _change(self, imdb: str, kind: str, title: str, change: Callable[[dict], None]) -> dict:
        with self._lock:
            d = self.data()
            e = d.get(imdb) or {"kind": kind, "title": title, "in_list": False, "seen": {}, "up": {}}
            e["seen"], e["up"] = dict(e.get("seen") or {}), dict(e.get("up") or {})
            if title and not e.get("title"):
                e["title"] = title
            change(e)
            d[imdb] = e
            self.save(d)
            return e

    # --- lo que cambias en la TV ----------------------------------------------------------------------------------------
    def set_listed(self, kind: str, imdb: str, add: bool, *, synced: bool, title: str = "") -> None:
        """Mi lista: poner o quitar. `synced`: Trakt ya lo sabe (se mandó); si no, se sube al conectar."""
        def change(e: dict) -> None:
            if bool(e.get("in_list")) != add:
                e["listed_at"] = self.clock() if add else None
            e["in_list"] = add
            if synced:
                e["up"].pop("list", None)
            else:
                e["up"]["list"] = True
        self._change(imdb, kind, title, change)

    def progress(self, kind: str, imdb: str, video_id: str, position: float, duration: float, *, synced: bool,
                 title: str = "", following: str | None = None) -> bool:
        """Dónde ibas (cada minuto, al pausar y al terminar). Terminado (90 %): queda visto y Seguir viendo pasa a
        `following` (el episodio que sigue) o sale. Devuelve si quedó visto."""
        done = bool(duration) and position >= duration * DONE
        if not done and position < MIN_POSITION:
            return False
        at = self.clock()

        def change(e: dict) -> None:
            e["at"] = at
            if done:
                e["seen"][video_id] = at
                if not synced:
                    e["up"]["seen"] = sorted({*(e["up"].get("seen") or []), video_id})
                e.update(video_id=following, position=0, duration=0, next_up=following is not None)
                e["up"].pop("progress", None)
            else:
                e.update(video_id=video_id, position=position, duration=duration, next_up=False)
                if synced:
                    e["up"].pop("progress", None)
                else:
                    e["up"]["progress"] = True
        self._change(imdb, kind, title, change)
        return done

    def watched(self, imdb: str) -> set[str]:
        return set((self.entry(imdb) or {}).get("seen") or {})

    def mirror_watchlist(self, rows: list[dict]) -> None:
        """Lo que dice Mi lista de Trakt también queda en la TV (si desconectas, sigue ahí). Lo que la TV aún no le manda,
        manda."""
        listed = {r["imdb"]: r for r in rows}
        with self._lock:
            d = self.data()
            changed = False
            for imdb, e in d.items():
                if (e.get("up") or {}).get("list"):
                    continue
                want = imdb in listed
                if bool(e.get("in_list")) != want:
                    e["in_list"], e["listed_at"] = want, (listed[imdb].get("listed_at") or self.clock()) if want else None
                    changed = True
            for imdb, r in listed.items():
                if imdb not in d:
                    d[imdb] = {"kind": r["kind"], "title": r.get("title") or "", "in_list": True,
                               "listed_at": r.get("listed_at") or self.clock(), "seen": {}, "up": {}}
                    changed = True
            if changed:
                self.save(d)

    # --- subir a Trakt lo hecho sin Trakt ---------------------------------------------------------------------------------
    def pending_uploads(self) -> list[dict]:
        """Lo que Trakt aún no sabe, como elementos de la cola de Trakt (`trakt_outbox.py`)."""
        from . import trakt_outbox
        from .library import trakt as trakt_api

        out: list[dict] = []
        for imdb, e in self.data().items():
            up, kind = e.get("up") or {}, e.get("kind") or "movie"
            if up.get("list"):
                out.append({"target": trakt_outbox.WATCHLIST, "imdb": imdb, "kind": kind, "add": bool(e.get("in_list"))})
            for video in up.get("seen") or []:
                target = trakt_api.scrobble_target(kind, imdb, video)
                at = float((e.get("seen") or {}).get(video) or e.get("at") or self.clock())
                if target is not None:
                    key = trakt_api.playback_key(kind, imdb, video) or imdb
                    out.append({"target": trakt_outbox.HISTORY, "imdb": f"{key}@{at:.0f}", "kind": kind, "add": True,
                                "video": target, "at": at})
            if up.get("progress") and e.get("video_id") and e.get("duration"):
                target = trakt_api.scrobble_target(kind, imdb, e["video_id"])
                if target is not None:
                    out.append({"target": trakt_outbox.PROGRESS, "imdb": trakt_api.playback_key(kind, imdb, e["video_id"]) or imdb,
                                "kind": kind, "add": True, "video": target,
                                "progress": round(100 * float(e["position"]) / float(e["duration"]), 2), "at": e.get("at")})
        return out

    def mark_uploaded(self) -> None:
        with self._lock:
            d = self.data()
            for e in d.values():
                e["up"] = {}
            self.save(d)

    # --- lo que se ve ---------------------------------------------------------------------------------------------------
    def overlay(self, items: list[LibraryItem], *, trakt: bool, dismissed: Callable[[str], float | None]) -> list[LibraryItem]:
        """Junta lo de la TV con `items` (lo de Trakt, o nada sin Trakt), sin repetidos. Seguir viendo: gana lo más nuevo por
        título. Mi lista: sin Trakt, lo de la TV; con Trakt, lo de Trakt salvo lo que la TV aún no le manda."""
        from .trakt_sync import continue_item, list_item

        out = [replace(i, extra=dict(i.extra)) for i in items]
        where = {i.extra.get("meta_id"): n for n, i in enumerate(out) if i.extra.get("meta_id")}
        gone: set[str] = set()
        for imdb, e in self.data().items():
            kind = e.get("kind") or "movie"
            n = where.get(imdb)
            at = float(e.get("at") or 0)
            if e.get("video_id") and at > (dismissed(imdb) or 0):
                base = out[n] if n is not None else None
                if base is None or base.category != "continue" or (base.last_watched or 0) < at:
                    duration = float(e.get("duration") or 0)
                    percent = None if e.get("next_up") or not duration else min(99.0, 100 * float(e.get("position") or 0) / duration)
                    item = continue_item(base, kind=kind, meta_id=imdb, video_id=e["video_id"], title=e.get("title") or imdb,
                                         when=at, percent=percent, runtime=duration or None)
                    item.extra["from_tv"] = True
                    if n is None:
                        where[imdb] = n = len(out)
                        out.append(item)
                    else:
                        out[n] = item
            mine = not trakt or (e.get("up") or {}).get("list")
            if not mine:
                continue
            if e.get("in_list"):
                if n is None:
                    where[imdb] = len(out)
                    out.append(list_item({"kind": kind, "imdb": imdb, "title": e.get("title") or imdb,
                                          "listed_at": e.get("listed_at") or 0.0}))
                else:
                    out[n].extra.update(in_library=True, listed_at=e.get("listed_at") or 0.0)
            elif n is not None:
                out[n].extra["in_library"] = False
                gone.add(imdb)
        # Lo que solo estaba por Mi lista y ya salió de ella (aquí, sin que Trakt lo sepa aún) no se queda.
        return [i for i in out if i.extra.get("meta_id") not in gone or i.category == "continue"]

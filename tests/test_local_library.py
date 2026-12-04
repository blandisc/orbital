"""Lo tuyo guardado en la TV y también en Trakt (Fernando, 3 dic 2026: «que sean los dos»)."""

from __future__ import annotations

from orbital import trakt_outbox
from orbital.library.models import LibraryItem
from orbital.local_library import LocalLibrary, next_episode
from orbital.trakt_sync import TraktLibrary


class Box:
    def __init__(self) -> None:
        self.value: dict | None = None

    def load(self):
        return self.value

    def save(self, value):
        self.value = value


class Clock:
    def __init__(self, now: float = 1000.0) -> None:
        self.now = now

    def __call__(self) -> float:
        return self.now


def make(now: float = 1000.0) -> tuple[LocalLibrary, Clock]:
    box, clock = Box(), Clock(now)
    return LocalLibrary(box.load, box.save, clock), clock


class FakeOutbox:
    def __init__(self) -> None:
        self.items: list[dict] = []
        self.kicked = 0

    def enqueue(self, item: dict) -> None:
        self.items.append(item)

    def kick(self, t) -> bool:
        self.kicked += 1
        return True


class Linked:
    linked = True

    def __init__(self) -> None:
        self.watch_rows: list[dict] = []

    def last_activities(self):
        return {"paused": "1", "watched": "1", "watchlist": "1", "hidden": "1"}

    def playback_rows(self):
        return []

    def watched_movies(self):
        return {}

    def recent_shows(self, n):
        return []

    def hidden_shows(self):
        return set()

    def watchlist_rows(self):
        return self.watch_rows


def ids(items: list[LibraryItem], category: str | None = None, listed: bool | None = None) -> list[str]:
    return [i.extra["meta_id"] for i in items if (category is None or i.category == category)
            and (listed is None or bool(i.extra.get("in_library")) == listed)]


def test_without_trakt_my_list_progress_and_seen_live_on_the_tv():
    local, clock = make()
    lib = TraktLibrary()  # sin Trakt
    lib.local = local
    local.set_listed("movie", "tt1", True, synced=False, title="Uno")
    local.progress("movie", "tt2", "tt2", 600, 6000, synced=False, title="Dos")
    out = lib.merged([])
    assert ids(out, listed=True) == ["tt1"]
    assert ids(out, "continue") == ["tt2"] and out[1].progress == .1
    assert lib.in_watchlist("tt1") is True and lib.in_watchlist("tt9") is False
    clock.now += 10
    assert local.progress("movie", "tt2", "tt2", 5800, 6000, synced=False) is True  # terminada: vista y fuera de Seguir viendo
    assert ids(lib.merged([]), "continue") == [] and local.watched("tt2") == {"tt2"}
    local.set_listed("movie", "tt1", False, synced=False)
    assert ids(lib.merged([]), listed=True) == []


def test_a_finished_episode_moves_on_to_the_next_one():
    info = {"videos": [{"id": "tt5:1:2", "season": 1, "episode": 2}, {"id": "tt5:0:1", "season": 0, "episode": 1},
                       {"id": "tt5:1:1", "season": 1, "episode": 1}, {"id": "tt5:2:1", "season": 2, "episode": 1}]}
    assert next_episode(info, "tt5:1:1") == "tt5:1:2" and next_episode(info, "tt5:1:2") == "tt5:2:1"
    assert next_episode(info, "tt5:2:1") is None
    local, _ = make()
    local.progress("series", "tt5", "tt5:1:1", 2700, 2800, synced=False, following="tt5:1:2")
    lib = TraktLibrary()
    lib.local = local
    row = lib.merged([])[0]
    assert row.category == "continue" and row.extra["video_id"] == "tt5:1:2" and row.subtitle == "Sigue: T1 E2"


def test_short_peeks_are_not_progress():
    local, _ = make()
    assert local.progress("movie", "tt1", "tt1", 30, 6000, synced=False) is False
    assert local.data() == {}


def test_dismissed_stays_out_until_you_watch_again():
    local, clock = make()
    gone: dict[str, float] = {}
    lib = TraktLibrary()
    lib.local = local
    lib.dismissed = gone.get
    local.progress("movie", "tt1", "tt1", 600, 6000, synced=False)
    gone["tt1"] = clock.now + 1  # «Quitar de Seguir viendo»
    assert ids(lib.merged([]), "continue") == []
    del gone["tt1"]  # «Deshacer»
    assert ids(lib.merged([]), "continue") == ["tt1"]


def test_with_trakt_both_sources_join_without_duplicates():
    local, clock = make(5000)
    t = Linked()
    t.watch_rows = [{"kind": "movie", "imdb": "tt1", "title": "Uno", "listed_at": 10.0},
                    {"kind": "movie", "imdb": "tt3", "title": "Tres", "listed_at": 20.0}]
    lib = TraktLibrary(lambda: t, clock)
    lib.local = local
    lib.outbox = FakeOutbox()
    local.set_listed("movie", "tt1", True, synced=True)
    lib.refresh(force=True)
    out = lib.merged([])
    assert sorted(ids(out, listed=True)) == ["tt1", "tt3"] and len(out) == 2  # tt1 una sola vez
    assert local.entry("tt3")["in_list"] is True  # lo de Trakt también queda en la TV


def test_what_you_did_without_trakt_is_uploaded_when_you_connect():
    local, clock = make(5000)
    local.set_listed("movie", "tt1", True, synced=False)
    local.progress("movie", "tt2", "tt2", 600, 6000, synced=False)
    local.progress("series", "tt5", "tt5:1:1", 2700, 2800, synced=False, following="tt5:1:2")
    t = Linked()
    lib = TraktLibrary(lambda: t, clock)
    lib.local = local
    box = lib.outbox = FakeOutbox()
    lib.refresh(force=True)
    targets = sorted((i["target"], i["imdb"].split("@")[0]) for i in box.items)
    assert targets == [(trakt_outbox.HISTORY, "tt5:1:1"), (trakt_outbox.PROGRESS, "tt2"), (trakt_outbox.WATCHLIST, "tt1")]
    assert box.kicked == 1 and local.pending_uploads() == []
    # Mientras Trakt no lo tenga en su lista, lo de la TV no se pierde: ya subió, y Trakt manda desde la próxima lectura.
    t.watch_rows = [{"kind": "movie", "imdb": "tt1", "title": "Uno", "listed_at": 1.0}]
    lib.refresh(force=True)
    assert ids(lib.merged([]), listed=True) == ["tt1"]
    lib.refresh(force=True)
    assert box.kicked == 1  # nada más que subir


def test_a_pending_removal_wins_over_trakt():
    local, clock = make()
    t = Linked()
    t.watch_rows = [{"kind": "movie", "imdb": "tt1", "title": "Uno", "listed_at": 1.0}]
    lib = TraktLibrary(lambda: t, clock)
    lib.local = local
    lib.refresh(force=True)  # sin cola: lo pendiente se queda en la TV
    local.set_listed("movie", "tt1", False, synced=False)
    assert lib.in_watchlist("tt1") is False and ids(lib.merged([]), listed=True) == []


def test_without_trakt_the_tv_saves_my_list_and_dismiss_undo_works(tmp_path):
    from conftest import FakeLauncher

    from orbital.catalog import Catalog
    from orbital.config import parse_config
    from orbital.credentials import Credentials

    cfg = parse_config({"steam": {"enabled": False}, "esde": {"enabled": False}, "detect": {"enabled": False}})
    cat = Catalog(cfg, FakeLauncher(), credentials=Credentials(tmp_path / "secrets.json"))
    w = cat.watch
    w._enrich = lambda items: None  # sin red
    w.set_in_library("movie", "tt0111161", True)
    assert w.trakt_library.in_watchlist("tt0111161") is True
    assert any(i.extra.get("meta_id") == "tt0111161" and i.extra.get("in_library") for i in w.videos)
    w._save_locally({"kind": "movie", "meta_id": "tt0068646", "video_id": "tt0068646", "title": "El padrino"}, 900, 9000)
    w._publish_videos()
    assert [i.extra["meta_id"] for i in w.videos if i.category == "continue"] == ["tt0068646"]
    w.dismiss_continue("tt0068646", later=True)
    assert not [i for i in w.videos if i.category == "continue"]
    w.undo_dismiss("tt0068646")
    assert [i.extra["meta_id"] for i in w.videos if i.category == "continue"] == ["tt0068646"]

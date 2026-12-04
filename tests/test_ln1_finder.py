"""LN1 en la TV (como el iPhone, `StreamFinder+Ask`): el complemento lento no se pierde (se suma en cuanto llega y lo dice
«No contestó a tiempo» con «Reintentar»), y puros torrents de un complemento que lleva tu nube no son «no hay»."""

import threading

from orbital.library import addons, streams
from orbital.library.streams import finder as finder_mod

FAST = addons.parse_manifest({"name": "Rápido", "resources": ["stream"]}, "https://fast/manifest.json")
SLOW = addons.parse_manifest({"name": "Torrentio", "resources": ["stream"]}, "https://slow/realdebrid=ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789ABCDEFGHIJKLMNOP/manifest.json")


def test_the_slow_addon_is_said_and_added_when_it_arrives(monkeypatch):
    release = threading.Event()
    arrived = threading.Event()

    def get_json(self, addon, path):
        if addon is SLOW:
            release.wait(5)
            return {"streams": [{"name": "Torrentio\n1080p", "title": "Tarde 1080p", "url": "https://cdn/tarde.mkv"}]}
        return {"streams": [{"name": "Rápido\n720p", "title": "Ya 720p", "url": "https://cdn/ya.mkv"}]}

    monkeypatch.setattr(finder_mod, "FIND_DEADLINE", 0.2)
    monkeypatch.setattr(streams.StreamFinder, "addons", lambda self: [FAST, SLOW])
    monkeypatch.setattr(streams.StreamFinder, "_get_json", get_json)
    finder = streams.StreamFinder(None)
    late = []
    finder.on_late = lambda kind, video_id, name: (late.append(name), arrived.set())
    prefs = streams.Preferences()
    first = finder.find("movie", "tt1", prefs)
    assert [s.addon for s in first] == ["Rápido"] and finder.quiet["movie:tt1"] == ["Torrentio"]
    release.set()
    assert arrived.wait(5) and late == ["Torrentio"]
    again = finder.find("movie", "tt1", prefs)  # lo que llegó tarde ya está, sin esperar otra vez
    assert {s.addon for s in again} == {"Rápido", "Torrentio"} and finder.quiet["movie:tt1"] == []


def test_only_torrents_from_an_addon_with_your_cloud_is_asked_again(monkeypatch):
    rearmed = []

    class Registry:
        health = addons.Health()

        def addons(self):
            return [SLOW]

        def forget(self):
            rearmed.append(True)

    monkeypatch.setattr(streams.StreamFinder, "_get_json", lambda self, a, p: {"streams": [{"name": "T", "infoHash": "a" * 40}]})
    finder = streams.StreamFinder(Registry())
    assert finder.find("movie", "tt2", streams.Preferences()) == []
    assert rearmed  # se rearmó la dirección con tu clave
    assert not finder._cache  # no se recuerda como «no hay»: la próxima vez se pregunta otra vez


def test_retry_forgets_and_asks_everyone(monkeypatch):
    finder = streams.StreamFinder(None)
    monkeypatch.setattr(streams.StreamFinder, "addons", lambda self: [SLOW])
    finder.quiet["movie:tt3"] = ["Torrentio"]
    finder._cache["movie:tt3:x"] = (0, [])
    finder.retry("movie", "tt3")
    assert "movie:tt3" not in finder.quiet and not finder._cache

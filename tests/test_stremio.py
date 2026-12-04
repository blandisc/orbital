import os
import time

import pytest
from conftest import FakeLauncher

from orbital.catalog import STREMIO_KEY, Catalog
from orbital.config import parse_config
from orbital.credentials import Credentials
from orbital.library import addons, cinemeta, stremio_api
from orbital.voice import VoiceController

# Formato real de LibraryItem (stremio-core/src/types/library/library_item.rs)
LIBRARY = [
    {"_id": "tt0944947", "name": "Game of Thrones", "type": "series", "poster": "https://p/got.jpg",
     "removed": False, "temp": False,
     "state": {"timeOffset": 1200000, "duration": 3600000, "video_id": "tt0944947:3:9",
               "lastWatched": "2026-10-08T20:00:00Z", "timeWatched": 0, "flaggedWatched": 0, "timesWatched": 0}},
    {"_id": "tt0816692", "name": "Interstellar", "type": "movie", "poster": "https://p/int.jpg",
     "removed": False, "temp": False,
     "state": {"timeOffset": 5400000, "duration": 10140000, "video_id": "tt0816692",
               "lastWatched": "2026-10-07T21:00:00Z"}},
    {"_id": "tt0386676", "name": "The Office", "type": "series", "removed": False, "temp": False,
     "state": {"timeOffset": 0, "duration": 0, "lastWatched": "2026-01-01T00:00:00Z"}},
    {"_id": "tt0111161", "name": "Borrada", "type": "movie", "removed": True, "temp": False,
     "state": {"timeOffset": 100, "duration": 1000}},
    {"_id": "kitsu:1", "name": "Anime temporal", "type": "series", "removed": True, "temp": True,
     "state": {"timeOffset": 10, "duration": 100, "video_id": "kitsu:1:7", "lastWatched": "2026-10-01T00:00:00Z"}},
    {"_id": "local:x", "name": "Otro", "type": "other", "removed": False, "temp": False, "state": {"timeOffset": 5}},
]


class FakeStremio:
    def __init__(self, items=LIBRARY):
        self.items = items
        self.fail = False
        self.calls = 0

    def library(self, auth_key):
        self.calls += 1
        if self.fail or auth_key != "clave-buena":
            raise stremio_api.StremioError("Session not found")
        return self.items

    def login(self, email, password):
        return "clave-buena"

    def library_item(self, auth_key, item_id):
        return next((i for i in self.items if i["_id"] == item_id), None)

    def save_library_item(self, auth_key, item):
        self.saved = getattr(self, "saved", []) + [item]


def test_parse_library_follows_stremio_rules():
    items = stremio_api.parse_library(LIBRARY)
    assert [w.name for w in items] == ["Game of Thrones", "Interstellar", "Anime temporal", "The Office", "Otro"]
    got, interstellar, anime, office, other = items
    assert got.in_continue and got.episode == (3, 9) and got.progress == pytest.approx(1 / 3)
    assert got.deep_link == "stremio:///detail/series/tt0944947/tt0944947:3:9?autoPlay=true"
    assert got.background == "https://images.metahub.space/background/medium/tt0944947/img"
    assert interstellar.deep_link == "stremio:///detail/movie/tt0816692/tt0816692?autoPlay=true" and interstellar.episode == (None, None)
    assert anime.in_continue and anime.episode == (None, 7) and anime.background is None
    assert not office.in_continue and not other.in_continue  # sin progreso / tipo "other"


@pytest.fixture
def linked(tmp_path):
    cfg = parse_config({"steam": {"enabled": False}, "esde": {"enabled": False}, "detect": {"enabled": False},
                        "stremio": {"executable": "stremio-test"}})
    creds = Credentials(tmp_path / "secrets.json")
    fake = FakeStremio()
    cat = Catalog(cfg, FakeLauncher(), credentials=creds, stremio_client=fake)
    cat.watch.link_stremio("clave-buena")
    # 4 nov: las fuentes salen de tu lista (no de la cuenta de Stremio): con tu clave de Real-Debrid, el Torrentio de Orbital.
    cat.watch.credentials.set("realdebrid_token", "KEY")
    cat.refresh()
    for _ in range(50):  # refresh() relanza la descarga en segundo plano
        if fake.calls >= 3:
            break
        time.sleep(0.02)
    # Que termine del todo (también su aviso library-changed) antes de que la prueba escuche eventos.
    if cat.watch._stremio_busy.acquire(timeout=5):
        cat.watch._stremio_busy.release()
    time.sleep(0.05)
    return cat


def test_link_stores_key_privately(tmp_path):
    cfg = parse_config({"detect": {"enabled": False}})
    creds = Credentials(tmp_path / "secrets.json")
    cat = Catalog(cfg, FakeLauncher(), credentials=creds, stremio_client=FakeStremio())
    with pytest.raises(stremio_api.StremioError):
        cat.watch.link_stremio("clave-mala")
    assert not cat.stremio_linked
    cat.watch.link_stremio("clave-buena")
    assert Credentials(tmp_path / "secrets.json").get(STREMIO_KEY) == "clave-buena"
    if os.name != "nt":
        assert oct((tmp_path / "secrets.json").stat().st_mode & 0o777) == "0o600"
    cat.watch.unlink_stremio()
    assert not cat.stremio_linked and cat.stremio_library() == []


def test_continue_row(linked):
    rows = {r["id"]: r for r in linked.grouped()}
    row = rows["continue"]
    assert row["title"] == "Seguir viendo"
    assert [i["title"] for i in row["items"]] == ["Game of Thrones", "Interstellar", "Anime temporal"]
    got = row["items"][0]
    assert got["subtitle"] == "T3 E9 · quedan 40 min" and got["progress"] == pytest.approx(1 / 3)
    assert got["hero"].startswith("https://images.metahub.space") and got["last_played"] > 0
    # The Office está en tu biblioteca sin avance: solo en "Mi lista", no en Seguir viendo.
    assert [r for r, row in rows.items() if "The Office" in [i["title"] for i in row["items"]]] == ["mylist"]
    assert "recent" not in rows  # abrir algo de Stremio no ensucia "Jugado recientemente"
    linked.sessions.launch("stremio:tt0816692")
    # Con Stremio instalado se le pasa el enlace como argumento; sin él, se abre el URI.
    assert sent(linked) == "stremio:///detail/movie/tt0816692/tt0816692?autoPlay=true"
    assert "recent" not in {r["id"] for r in linked.grouped()}


def test_failure_keeps_last_list_and_notifies_changes(linked):
    events = []
    linked.listeners.append(events.append)
    linked.stremio_client.fail = True
    assert linked.watch.refresh_stremio() is False and linked.stremio_error == "Session not found"
    assert len(linked.grouped_items("continue")) == 3
    linked.stremio_client.fail = False
    linked.stremio_client.items = LIBRARY[:1]
    assert linked.watch.refresh_stremio() is True
    assert events == [{"type": "library-changed"}]
    assert [i.title for i in linked.grouped_items("continue")] == ["Game of Thrones"]


def sent(catalog) -> str:
    """Último enlace que se mandó a Stremio: como argumento del ejecutable o como URI."""
    ran = [argv[-1] for argv in catalog.launcher.ran if argv and str(argv[-1]).startswith("stremio:")]
    return ran[-1] if ran else catalog.launcher.opened[-1]


def test_voice_continue_and_search(linked):
    voice = VoiceController(linked)
    r = voice.handle_text("sigue viendo")
    assert r.ok and r.speech == "Continuando Game of Thrones, T3 E9."
    assert sent(linked).endswith("tt0944947:3:9?autoPlay=true")
    assert voice.handle_text("continua interstellar").speech == "Continuando Interstellar, Película."
    # Buscar algo que ya está en tu biblioteca lo abre (una serie sin episodio pendiente: sus episodios).
    office = voice.handle_text("busca the office en stremio")
    assert office.speech == "Abriendo The Office. Elige el episodio."
    # Sin recargar la interfaz: se abre la vista y se ve qué entendió Alexa.
    assert office.events == [{"type": "open-view", "view": {"serie": "tt0386676"}, "message": "Abriendo The Office"}]
    # Sin coincidencia exacta: la búsqueda de Orbital ya escrita, para elegir con el mando.
    result = voice.handle_text("busca dune en stremio")
    assert result.speech == "Buscando dune. Elige con el control."
    assert result.events == [{"type": "open-view", "view": {"buscar": "dune"}, "message": "Buscando «dune»"}]
    # "abre X" sirve también para series, pero los juegos tienen prioridad.
    assert voice.handle_text("abre the office").speech == "Abriendo The Office. Elige el episodio."


def test_voice_without_stremio_account(library):
    assert "Ajustes" in VoiceController(library).handle_text("sigue viendo").speech


def test_voice_launch_with_runner(tmp_path):
    from test_esde import GAMELIST  # noqa: F401  (misma estructura de ES-DE)

    from orbital.library.models import LibraryItem, Runner
    cfg = parse_config({"detect": {"enabled": False}, "steam": {"enabled": False}, "esde": {"enabled": False}})
    cat = Catalog(cfg, FakeLauncher())
    zelda = LibraryItem(id="emu:switch:1", title="The Legend of Zelda: Tears of the Kingdom", category="emulators",
                        source="switch", runners=[Runner("switch", "Ryujinx", ["ryujinx", "z"]),
                                                  Runner("switch-eden", "Eden", ["eden", "z"])],
                        default_runner="switch")
    cat.store.replace([zelda])
    voice = VoiceController(cat)
    assert voice.handle_text("abre zelda con eden").speech == f"Abriendo {zelda.title} con eden."
    assert cat.launcher.ran[-1][0] == "eden"
    assert voice.handle_text("abre zelda").speech == f"Abriendo {zelda.title}."
    assert cat.launcher.ran[-1][0] == "ryujinx"
    assert not voice.handle_text("abre zelda con dolphin").ok


def test_cinemeta_search_keeps_relevance_and_promotes_exact():
    from orbital.library import cinemeta

    # "ofice": Cinemeta ya pone The Office primero; "Oficer" empieza igual pero no debe ganarle.
    series = [{"id": "tt3", "name": "The Office", "releaseInfo": "2005"}, {"id": "tt9", "name": "Oficer"},
              {"id": "tt3", "name": "The Office"}]
    movies = [{"id": "tt1", "name": "Bad Day at the Office"}]
    results = cinemeta.search_results("ofice", movies, series)
    assert [r["title"] for r in results] == ["The Office", "Bad Day at the Office", "Oficer"]  # sin duplicados
    exact = cinemeta.search_results("oficer", movies, series)
    assert exact[0]["title"] == "Oficer"  # coincidencia exacta: primero
    office = results[0]
    assert office["kind"] == "series" and office["meta_id"] == "tt3" and office["subtitle"] == "Serie · 2005"



def test_leading_article_still_counts_as_exact():
    from orbital.library import cinemeta

    series = [{"id": "tt0386676", "name": "The Office"}, {"id": "tt9", "name": "Office"}]
    movies = [{"id": "tt2", "name": "Office Space"}]
    for query in ("office", "the office"):
        assert cinemeta.search_results(query, movies, series)[0]["meta_id"] == "tt0386676"  # el orden de Cinemeta manda


def test_accents_and_signs_still_count_as_exact():
    """«amelie» es Amélie y «wall-e» es WALL·E (30 nov 2026, igual que en el iPhone)."""
    from orbital.library import cinemeta

    assert cinemeta.relevance("amelie", "Amélie") == 3
    assert cinemeta.relevance("wall-e", "WALL·E") == 3
    movies = [{"id": "tt1", "name": "Amelie rennt"}, {"id": "tt0211915", "name": "Amélie"}]
    assert cinemeta.search_results("amelie", movies, [])[0]["meta_id"] == "tt0211915"

def test_seasons_put_specials_last_and_play_links():
    from orbital.library import cinemeta

    meta = {"videos": [
        {"id": "tt3:2:1", "season": 2, "episode": 1, "name": "B"},
        {"id": "tt3:0:1", "season": 0, "episode": 1, "name": "Especial"},
        {"id": "tt3:1:2", "season": 1, "episode": 2, "name": "A2"},
        {"id": "tt3:1:1", "season": 1, "episode": 1, "name": "A1"},
    ]}
    s = cinemeta.seasons(meta)
    assert [x["label"] for x in s] == ["Temporada 1", "Temporada 2", "Especiales"]
    assert [e["title"] for e in s[0]["episodes"]] == ["A1", "A2"]
    assert cinemeta.play_link("series", "tt3", "tt3:1:2") == "stremio:///detail/series/tt3/tt3:1:2?autoPlay=true"
    assert cinemeta.play_link("movie", "tt1") == "stremio:///detail/movie/tt1/tt1?autoPlay=true"


def test_voice_exact_title_plays_movie_or_opens_episodes(linked, monkeypatch):
    from orbital.library import cinemeta

    catalog = {"movie": [{"id": "tt15239678", "name": "Dune: Part Two"}],
               "series": [{"id": "tt0386676", "name": "The Office", "releaseInfo": "2005"}]}
    monkeypatch.setattr(cinemeta.Cinemeta, "search", lambda self, kind, q: catalog[kind])
    voice = VoiceController(linked)
    assert voice.handle_text("busca dune part two en stremio").speech == "Poniendo Dune: Part Two."
    assert sent(linked) == "stremio:///detail/movie/tt15239678/tt15239678?autoPlay=true"
    # "abre X" que no es juego ni está en tu biblioteca: si es una serie, sus episodios en Orbital.
    linked.watch.unlink_stremio()
    result = voice.handle_text("abre the office")
    assert result.speech == "Abriendo The Office. Elige el episodio."
    assert result.events == [{"type": "open-view", "view": {"serie": "tt0386676"}, "message": "Abriendo The Office"}]


def test_sources_and_play_chosen_source_opens_player(linked, monkeypatch):
    from fastapi.testclient import TestClient

    from orbital.library import streams
    from orbital.server import create_app

    raw = [{"name": "[RD+] Torrentio\n1080p", "title": "Show.S01E01.1080p.WEB\n👤 50 💾 1.2 GB ⚙️ X",
            "url": "https://torrentio/resolve/realdebrid/SECRETKEY/abc"}]
    monkeypatch.setattr(streams.StreamFinder, "addons",
                        lambda self: [addons.parse_manifest({"name": "Torrentio RD", "resources": ["stream"], "types": ["series"]}, "https://torrentio/manifest.json")])
    monkeypatch.setattr(streams.StreamFinder, "_fetch", lambda self, addon, kind, vid: raw)
    with TestClient(create_app(linked.config, linked), base_url="http://127.0.0.1:8710", client=("127.0.0.1", 1)) as c:
        data = c.get("/api/stremio/sources", params={"kind": "series", "id": "tt1", "video": "tt1:1:1"}).json()
        assert data["sources"][0]["resolution"] == "1080p" and "SECRETKEY" not in str(data)  # nada de claves
        assert c.post("/api/stremio/play", json={"kind": "series", "id": "tt1", "video_id": "tt1:1:1",
                                                 "source": data["sources"][0]["id"], "title": "Show"}).json() == {"ok": True, "reveal": False}
    assert sent(linked).startswith("stremio:///player/")  # directo al reproductor, sin la lista de Stremio


def test_chosen_source_plays_in_orbital_player_from_where_you_left(linked, monkeypatch):
    from orbital import player
    from orbital.library import streams

    raw = [{"name": "[RD+] Torrentio\n1080p", "title": "Interstellar.2014.1080p\n👤 50 💾 9 GB",
            "url": "https://torrentio/resolve/realdebrid/SECRETKEY/abc"}]
    monkeypatch.setattr(streams.StreamFinder, "addons",
                        lambda self: [addons.parse_manifest({"name": "Torrentio RD", "resources": ["stream"]}, "https://torrentio/manifest.json")])
    monkeypatch.setattr(streams.StreamFinder, "_fetch", lambda self, addon, kind, vid: raw)
    monkeypatch.setattr(player, "find_mpv", lambda: "C:/mpv/mpv.exe")
    played = []

    class FakePlayer:
        def starting(self, video_id, source_key=None):
            return False

        def showing(self, video_id, source_key=None):
            return False

        def play(self, run, exe, url, title, meta, started=None, **options):
            played.append((exe, url, title, meta, options))
            process = run([exe, url])
            if started:
                started(process)
            return process

    linked.player = FakePlayer()
    src = linked.watch.stream_sources("movie", "tt0816692")[0]
    assert linked.watch.play_source("movie", "tt0816692", "tt0816692", src.index, "Interstellar") == "orbital"
    exe, url, title, meta, options = played[0]
    assert url.endswith("SECRETKEY/abc") and meta["video_id"] == "tt0816692"
    assert options["start"] == 5400 and options["audio"] == "en" and options["subtitles"] == "en"
    assert linked.launcher.current["id"] == "media:player" and linked.launcher.current["runner"] == "Reproductor"
    # Configurado para usar el reproductor de Stremio: como antes.
    linked.config.stremio.player = "stremio"
    linked.watch.play_source("movie", "tt0816692", "tt0816692", src.index, "Interstellar")
    assert sent(linked).startswith("stremio:///player/")


def test_player_saves_progress_to_stremio(linked):
    linked.watch._player_finished({"kind": "movie", "meta_id": "tt0816692", "video_id": "tt0816692", "title": "Interstellar"},
                            position=6000, duration=10140, watched=600)
    saved = linked.stremio_client.saved[-1]
    assert saved["_id"] == "tt0816692" and saved["state"]["timeOffset"] == 6_000_000
    assert saved["poster"] == "https://p/int.jpg"  # el resto del item, tal cual
    linked.watch._player_finished({"kind": "movie", "meta_id": "tt0816692", "video_id": "tt0816692", "title": "x"},
                            position=30, duration=10140, watched=5)
    assert len(linked.stremio_client.saved) == 1  # abrir y cerrar sin ver nada no toca tu biblioteca


def test_continue_cards_say_what_is_left_and_skip_what_you_barely_opened():
    from orbital.catalog import enrich_watch_item, stremio_item, time_left
    from orbital.library.stremio_api import Watchable, dismissed

    def w(**kw):
        base = dict(id="tt1", type="series", name="The Simpsons", poster=None, video_id="tt1:8:23", time_offset=732_000,
                    duration=1_368_000, last_watched=0, in_continue=True)
        return Watchable(**{**base, **kw})

    item = stremio_item(w())
    assert item.subtitle == "T8 E23 · quedan 10 min" and item.category == "continue"
    assert item.extra["left"] == 636  # para «termina a las…» en Inicio
    assert stremio_item(w(time_offset=1, duration=0)).subtitle == "Sigue: T8 E23"  # el siguiente, listo
    assert stremio_item(w(time_offset=1, duration=0)).extra["left"] is None
    assert stremio_item(w(type="movie", video_id="tt1", time_offset=20_000, duration=6_000_000)).category == "stremio"  # 0,3 %
    assert time_left(6000) == "quedan 1 h 40 min" and time_left(30) == ""
    enrich_watch_item(item, {"description": "Springfield.", "imdbRating": "8.6",
                             "videos": [{"id": "tt1:8:23", "season": 8, "episode": 23, "name": "Homer's Enemy"}]})
    assert item.extra["description"] == "Springfield." and item.extra["eyebrow"] == "Serie · T8 E23 · Homer's Enemy"
    gone = dismissed({"_id": "tt1", "state": {"timeOffset": 732_000, "video_id": "tt1:8:23"}}, 0)
    assert gone["state"]["timeOffset"] == 0 and gone["state"]["video_id"] == "tt1:8:23"


def test_watched_episodes_like_stremio():
    from orbital.library.stremio_api import encode_watched, parse_watched, with_progress
    ids = [f"tt1:1:{n}" for n in range(1, 11)]
    stored = encode_watched({"tt1:1:2", "tt1:1:3", "tt1:1:7"}, ids)
    assert stored.startswith("tt1:1:7:7:")  # ancla = el último visto, largo = su posición + 1
    assert parse_watched(stored, ids) == {"tt1:1:2", "tt1:1:3", "tt1:1:7"}
    # El catálogo creció por delante (se agregaron especiales): el ancla realinea.
    assert parse_watched(stored, ["tt1:0:1", "tt1:0:2", *ids]) == {"tt1:1:2", "tt1:1:3", "tt1:1:7"}
    assert parse_watched("basura", ids) == set() and parse_watched(None, ids) == set()
    # Terminar un episodio en Orbital lo marca como visto (antes solo se guardaba la posición).
    item = with_progress({"_id": "tt1", "state": {"watched": stored, "video_id": "tt1:1:8"}}, meta_id="tt1", kind="series",
                         name="X", poster=None, video_id="tt1:1:8", position=1300, duration=1320, watched=1300,
                         next_video="tt1:1:9", now=0, video_ids=ids)
    assert parse_watched(item["state"]["watched"], ids) == {"tt1:1:2", "tt1:1:3", "tt1:1:7", "tt1:1:8"}


def test_voice_asks_which_when_two_share_the_name(linked, monkeypatch):
    from orbital.library import cinemeta
    catalog = {"movie": [{"id": "tt1160419", "name": "Dune", "releaseInfo": "2021"},
                         {"id": "tt0087182", "name": "Dune", "releaseInfo": "1984"}], "series": []}
    monkeypatch.setattr(cinemeta.Cinemeta, "search", lambda self, kind, q: catalog[kind])
    result = VoiceController(linked).handle_text("busca dune en stremio")
    assert result.speech.startswith("Encontré varias: Dune, película de 2021; Dune, película de 1984")
    event = result.events[0]
    assert event["type"] == "choose" and [o["meta_id"] for o in event["options"]] == ["tt1160419", "tt0087182"]
    # El iPhone recibe la misma lista para tocar (sin buscar el control).
    assert [c["meta_id"] for c in result.as_dict()["choices"]] == ["tt1160419", "tt0087182"]


def test_voice_latest_episode(linked, monkeypatch):
    """«Pon el último episodio de X»: el más reciente que ya salió (no uno anunciado para el futuro)."""
    from orbital.library import cinemeta
    monkeypatch.setattr(cinemeta.Cinemeta, "search", lambda self, kind, q: [{"id": "tt1", "name": "Serie"}])
    videos = [{"id": "tt1:1:1", "season": 1, "episode": 1, "released": "2020-01-01"},
              {"id": "tt1:2:3", "season": 2, "episode": 3, "released": "2021-01-01"},
              {"id": "tt1:2:4", "season": 2, "episode": 4, "released": "2999-01-01"}]
    monkeypatch.setattr(cinemeta.Cinemeta, "meta", lambda self, kind, meta_id, **kw: {"name": "Serie", "videos": videos})
    played = []
    monkeypatch.setattr(linked.watch, "play_title", lambda *a, **kw: played.append(a[2]))
    assert VoiceController(linked).handle_text("pon el último episodio de serie").speech == "Poniendo Serie, temporada 2, episodio 3."
    assert played == ["tt1:2:3"]


def test_my_list_and_trailer_helpers():
    from orbital.catalog import trailer_id
    from orbital.library.stremio_api import library_toggled
    added = library_toggled(None, meta_id="tt1", kind="movie", name="Dune", poster=None, add=True, now=0)
    assert added["removed"] is False and added["temp"] is False and added["state"] == {}
    gone = library_toggled({**added, "state": {"timeOffset": 600}}, meta_id="tt1", kind="movie", name="Dune",
                           poster=None, add=False, now=0)
    assert gone["removed"] is True and gone["state"] == {"timeOffset": 600}  # el avance no se toca
    assert trailer_id({"trailerStreams": [{"ytId": "abc"}]}) == "abc"
    assert trailer_id({"trailers": [{"source": "xyz", "type": "Trailer"}]}) == "xyz"
    assert trailer_id({}) is None


def test_continue_is_ready_at_startup_from_the_last_download(tmp_path, monkeypatch):
    """Al arrancar, Seguir viendo sale de la última descarga guardada: no se reacomoda segundos después."""
    monkeypatch.setenv("LOCALAPPDATA", str(tmp_path))
    cfg = parse_config({"steam": {"enabled": False}, "esde": {"enabled": False}, "detect": {"enabled": False},
                        "stremio": {"executable": "stremio-test"}}, source=tmp_path / "config.yaml")
    creds = Credentials(tmp_path / "secrets.json")
    first = Catalog(cfg, FakeLauncher(), credentials=creds, stremio_client=FakeStremio())
    first.watch.link_stremio("clave-buena")
    offline = FakeStremio()
    offline.fail = True  # el segundo arranque aún no descarga nada
    again = Catalog(cfg, FakeLauncher(), credentials=creds, stremio_client=offline)
    again.refresh()
    assert [i.title for i in again.grouped_items("continue")] == ["Game of Thrones", "Interstellar", "Anime temporal"]
    again.watch.unlink_stremio()
    assert not (tmp_path / "orbital" / "cache" / "stremio-library.json").exists()


def test_whats_on_is_ready_at_startup_without_waiting_for_trakt(tmp_path, monkeypatch):
    """Arranque en frío (27 nov 2026): con Trakt al mando no hay copia de Stremio, y lo que estás viendo vivía solo en memoria
    («A continuación» salía con 5 tarjetas hasta que Trakt contestaba, 10–37 s). Lo último que se publicó se guarda y el
    escaneo del siguiente arranque ya lo trae, aunque todavía no conteste nadie."""
    monkeypatch.setenv("LOCALAPPDATA", str(tmp_path))
    cfg = parse_config({"steam": {"enabled": False}, "esde": {"enabled": False}, "detect": {"enabled": False},
                        "stremio": {"executable": "stremio-test"}}, source=tmp_path / "config.yaml")
    creds = Credentials(tmp_path / "secrets.json")
    first = Catalog(cfg, FakeLauncher(), credentials=creds, stremio_client=FakeStremio())
    first.watch.link_stremio("clave-buena")
    cache = tmp_path / "orbital" / "cache"
    assert (cache / "videos-library.json").exists()
    (cache / "stremio-library.json").unlink()  # como con Trakt al mando: no hay copia de Stremio
    offline = FakeStremio()
    offline.fail = True  # y nadie contesta todavía
    again = Catalog(cfg, FakeLauncher(), credentials=creds, stremio_client=offline)
    assert again.watch.stremio_items == []
    again.refresh()
    assert [i.title for i in again.grouped_items("continue")] == ["Game of Thrones", "Interstellar", "Anime temporal"]
    again.watch.unlink_stremio()  # sin cuentas: el próximo arranque no enseña nada viejo
    assert not (cache / "videos-library.json").exists()


def test_missing_title_is_404_not_a_network_error(make_client, library, monkeypatch):
    """La interfaz distingue «no existe» (404) de «sin conexión» (502)."""
    from orbital.library import cinemeta

    def missing(*args):
        raise cinemeta.TitleNotFound("Título no encontrado")

    monkeypatch.setattr(library.cinemeta, "meta", missing)
    with make_client() as c:
        assert c.get("/api/stremio/episodes/tt0").status_code == 404
        assert c.get("/api/stremio/title/series/tt0").status_code == 404

    def offline(*args):
        raise cinemeta.CinemetaError("timeout")

    monkeypatch.setattr(library.cinemeta, "meta", offline)
    with make_client() as c:
        answer = c.get("/api/stremio/episodes/tt0")
        assert answer.status_code == 502 and "conexión" in answer.json()["detail"]


def test_own_addons_are_saved_encrypted_and_never_shown_whole(library, monkeypatch):
    from orbital.library import addons as addons_mod

    url = "https://mi-complemento.example/clave=SECRETO/manifest.json"
    monkeypatch.setattr(addons_mod, "fetch_json", lambda u, timeout=0: {"name": "Torrentio RD", "resources": ["stream"]})
    assert library.watch.add_addon("stremio://mi-complemento.example/clave=SECRETO/manifest.json").name == "Torrentio RD"
    assert library.credentials.get("stremio_addons") == [url]  # en secrets.json (cifrado en Windows), no en config.yaml
    assert library.watch.has_addons and "mi-complemento.example" in str([a.url for a in library.watch.addons.addons()])  # va a tu lista
    with pytest.raises(ValueError):
        library.watch.add_addon("C:/addon")
    assert library.watch.remove_addon(1) == "mi-complemento.example" and not library.watch.has_addons


def test_voice_puts_any_title_even_said_in_spanish(linked, monkeypatch):
    """«pon El viaje de Chihiro»: Cinemeta lo guarda como «Spirited Away»; TMDB en español lo reconoce y se pone (antes:
    «No encontré El viaje de Chihiro en tu biblioteca»). Un nombre casi igual también; uno que no se parece, no."""
    from orbital.library import cinemeta

    catalog = {"movie": [{"id": "tt0245429", "name": "Spirited Away"}], "series": []}
    monkeypatch.setattr(cinemeta.Cinemeta, "search", lambda self, kind, q: catalog[kind])
    tmdb = linked.foryou.tmdb
    monkeypatch.setattr(type(tmdb), "configured", property(lambda self: True))
    monkeypatch.setattr(tmdb, "search", lambda kind, title, year=None:
                        {"imdb": "tt0245429", "title": "El viaje de Chihiro"} if kind == "movie" else None)
    voice = VoiceController(linked)
    assert voice.handle_text("pon el viaje de chihiro").speech == "Poniendo El viaje de Chihiro."
    assert sent(linked) == "stremio:///detail/movie/tt0245429/tt0245429?autoPlay=true"
    monkeypatch.setattr(type(tmdb), "configured", property(lambda self: False))
    assert voice.handle_text("pon spirited awey").speech == "Poniendo Spirited Away."  # casi igual en Cinemeta
    result = voice.handle_text("abre hollow night")  # un juego mal dicho no pone una película cualquiera
    assert not result.ok and "en tu biblioteca" not in result.speech


def test_voice_end_to_end_as_people_say_it(linked, monkeypatch):
    """De la frase a lo que pasa: Siri con su «dile a Orbital que… por favor», la pista de tipo, y un juego que no está."""
    from orbital.library import cinemeta

    catalog = {"movie": [{"id": "tt0245429", "name": "Spirited Away"}],
               "series": [{"id": "tt0386676", "name": "The Office", "releaseInfo": "2005"}]}
    monkeypatch.setattr(cinemeta.Cinemeta, "search", lambda self, kind, q: catalog[kind])
    tmdb = linked.foryou.tmdb
    monkeypatch.setattr(type(tmdb), "configured", property(lambda self: True))
    monkeypatch.setattr(tmdb, "search", lambda kind, title, year=None:
                        {"imdb": "tt0245429", "title": "El viaje de Chihiro"} if kind == "movie" and "chihiro" in title else None)
    voice = VoiceController(linked)
    result = voice.handle_text("Dile a Orbital que ponga la película El viaje de Chihiro, por favor.")
    assert result.speech == "Poniendo El viaje de Chihiro." and result.as_dict()["intent"] == "LaunchGameIntent"
    assert result.as_dict()["heard"] == "ponga la pelicula el viaje de chihiro"
    linked.watch.unlink_stremio()
    assert voice.handle_text("pon la serie the office").speech == "Abriendo The Office. Elige el episodio."
    assert voice.handle_text("abre el juego dune").speech == "No encontré el juego dune."
    lost = voice.handle_text("blablá")
    assert not lost.ok and "«blabla»" in lost.speech and lost.as_dict()["heard"] == "blabla"


def test_genre_shelves_come_from_the_catalog(make_client, library, monkeypatch):
    monkeypatch.setattr(library.cinemeta, "genre", lambda kind, genre: [{"id": "tt0000001", "name": "Scream", "type": "movie", "poster": "https://images.metahub.space/poster/medium/tt0000001/img"}])
    c = make_client()
    items = c.get("/api/stremio/genre", params={"kind": "movie", "genre": "Horror"}).json()["items"]
    assert items[0]["id"] == "cinemeta:movie:tt0000001" and items[0]["title"] == "Scream"
    assert c.get("/api/stremio/genre", params={"kind": "movie", "genre": "Lo que sea"}).status_code == 400


def test_search_retries_cinemeta_and_then_falls_back_to_trakt(linked, monkeypatch):
    """Un «HTTP 550» pasajero de Cinemeta: se intenta otra vez y, si sigue, se busca en Trakt (sin sesión), como el iPhone."""
    from fastapi.testclient import TestClient

    from orbital.library import cinemeta as cinemeta_mod
    from orbital.server import create_app

    calls = []

    def flaky(self, kind, query):
        calls.append(kind)
        raise cinemeta_mod.CinemetaError("HTTP Error 550")

    monkeypatch.setattr(cinemeta_mod.Cinemeta, "search", flaky)

    class FakeTrakt:
        configured = True

        def search(self, kind, query):
            return [{"imdb": "tt0386676", "title": "The Office", "year": 2005, "genres": ["Comedy"], "overview": ""}] \
                if kind == "series" else []

    monkeypatch.setattr(linked.foryou, "trakt", FakeTrakt())
    with TestClient(create_app(linked.config, linked), base_url="http://127.0.0.1:8710", client=("127.0.0.1", 1)) as c:
        data = c.get("/api/stremio/search", params={"q": "office"}).json()
    assert calls.count("series") == 2 and calls.count("movie") == 2  # una vez más antes de rendirse
    assert [r["title"] for r in data["results"]] == ["The Office"]
    assert "metahub.space/poster" in data["results"][0]["image"]


def test_an_episode_counts_as_seen_only_in_its_last_stretch():
    from orbital.library.stremio_api import finished, resume_seconds, with_progress
    # Los Simpson (22 min): a 2 min del final (91 %) es la escena final, no los créditos.
    assert not finished(1200, 1320, "series") and finished(1255, 1320, "series")  # el último minuto (66 s)
    assert not finished(3400, 3600, "series") and finished(3515, 3600, "series")  # un episodio de una hora: 90 s
    assert finished(9200, 10140, "movie") and not finished(9000, 10140, "movie")  # películas: 90 %, como Stremio
    assert not finished(100, 0, "series")
    item = with_progress(None, meta_id="tt1", kind="series", name="X", poster=None, video_id="tt1:38:4", position=1200,
                         duration=1320, watched=1200, next_video=None, now=0)
    assert item["state"]["timeOffset"] == 1_200_000  # sigue en Seguir viendo, y se retoma ahí
    assert resume_seconds(item, "tt1:38:4") == 1200


def test_a_series_you_caught_up_with_comes_back_when_the_new_episode_airs(tmp_path, monkeypatch):
    from datetime import UTC, datetime

    from orbital.library import cinemeta
    from orbital.library.stremio_api import encode_watched

    now = time.time()

    def iso(t):
        return datetime.fromtimestamp(t, UTC).strftime("%Y-%m-%dT%H:%M:%S.000Z")

    def show(meta_id, e5_at):
        return {"id": meta_id, "name": meta_id, "videos": [
            {"id": f"{meta_id}:38:{n}", "season": 38, "episode": n, "name": f"E{n}", "released": iso(at)}
            for n, at in ((3, now - 20 * 86400), (4, now - 5 * 86400), (5, e5_at))]}

    metas = {"tt1": show("tt1", now - 86400), "tt2": show("tt2", now + 5 * 86400), "tt3": show("tt3", now - 86400)}

    def done(meta_id, watched=True):  # terminaste el E4 hace 3 días (ibas al día)
        ids = [v["id"] for v in metas[meta_id]["videos"]]
        return {"_id": meta_id, "name": meta_id, "type": "series", "removed": False, "temp": True,
                "state": {"timeOffset": 0, "duration": 0, "video_id": f"{meta_id}:38:4", "lastWatched": iso(now - 3 * 86400),
                          "watched": encode_watched({f"{meta_id}:38:4"} if watched else {f"{meta_id}:38:3"}, ids)}}

    monkeypatch.setattr(cinemeta.Cinemeta, "meta", lambda self, kind, meta_id, localized=True: metas[meta_id])
    fake = FakeStremio([done("tt1"), done("tt2"), done("tt3", watched=False)])
    cfg = parse_config({"steam": {"enabled": False}, "esde": {"enabled": False}, "detect": {"enabled": False},
                        "stremio": {"executable": "stremio-test"}})
    cat = Catalog(cfg, FakeLauncher(), credentials=Credentials(tmp_path / "s.json"), stremio_client=fake)
    cat.watch.link_stremio("clave-buena")
    assert cat.watch.refresh_stremio()
    row = {r["id"]: r for r in cat.grouped()}["continue"]["items"]
    # tt1 vuelve con su E5 (ya salió); tt2 aún no (sale en 5 días); tt3 lo dejaste a medias (lo quitaste): no vuelve.
    assert [(i["title"], i["subtitle"]) for i in row] == [("tt1", "Nuevo: T38 E5")]
    back = next(i for i in cat.stremio_library() if i.id == "stremio:tt1")
    assert back.extra["video_id"] == "tt1:38:5" and back.extra["new_episode"]
    # «Quitar de Seguir viendo»: apunta al E5 para que no vuelva otra vez.
    cat.watch.dismiss_continue("tt1")
    assert fake.saved[-1]["state"]["video_id"] == "tt1:38:5" and fake.saved[-1]["state"]["timeOffset"] == 0


def test_a_meta_missing_everywhere_is_not_asked_again_but_a_network_error_is():
    """Una ficha que no existe (404 en todas las fuentes) se recuerda: antes cada GET de la biblioteca volvía a buscar los
    títulos de un complemento ajeno a Cinemeta varias veces por segundo. Un error de red sí se vuelve a intentar."""
    import pytest

    from orbital.library import cinemeta

    calls = []
    client = cinemeta.Cinemeta()

    def get(path, base=None):
        calls.append(path)
        raise cinemeta.CinemetaError("No pude leer el catálogo de Stremio: HTTP Error 404: Not Found" if "beeg" in path
                                     else "No pude leer el catálogo de Stremio: The read operation timed out")

    client._get = get
    for _ in range(3):
        with pytest.raises(cinemeta.CinemetaError):
            client.meta("movie", "beeg:1631656671")
    assert len(calls) == 1  # la primera vez se pregunta; las demás, no
    for _ in range(2):
        with pytest.raises(cinemeta.CinemetaError):
            client.meta("movie", "tt3089630")
    assert len(calls) == 3  # sin conexión: se vuelve a intentar


def test_play_without_title_says_what_is_playing_not_stremio(linked, monkeypatch):
    """La voz o un atajo piden sin título: la barra de arriba y «Volver a…» dicen el nombre de lo que suena."""
    from fastapi.testclient import TestClient

    from orbital.api.media import content_title
    from orbital.library import cinemeta
    from orbital.server import create_app

    monkeypatch.setattr(cinemeta.Cinemeta, "meta", lambda self, kind, meta_id, localized=True: {"name": "Interstellar"})
    with TestClient(create_app(linked.config, linked), base_url="http://127.0.0.1:8710", client=("127.0.0.1", 1)) as c:
        assert c.post("/api/stremio/play", json={"kind": "movie", "id": "tt0816692"}).json() == {"ok": True}
    assert linked.launcher.status()["title"] == "Interstellar"

    def offline(self, kind, meta_id, localized=True):
        raise cinemeta.CinemetaError("sin red")

    monkeypatch.setattr(cinemeta.Cinemeta, "meta", offline)
    assert content_title(linked, "movie", "tt0816692") == "la película"
    assert content_title(linked, "series", "tt0386676") == "la serie"


def test_play_does_not_wait_for_the_title_card_and_names_it_when_it_arrives(linked, monkeypatch):
    """Revisión del 11 nov 2026: sin título (la voz, un atajo), /play esperaba la ficha de Cinemeta antes de abrir nada.
    Ahora abre al momento como «la película» y, cuando llega la ficha, la barra ya dice el nombre."""
    import threading

    from fastapi.testclient import TestClient

    from orbital.library import cinemeta
    from orbital.server import create_app

    card = threading.Event()  # Cinemeta no contesta hasta que la prueba lo diga

    def slow(self, kind, meta_id, localized=True):
        card.wait(10)
        return {"name": "Interstellar"}

    monkeypatch.setattr(cinemeta.Cinemeta, "meta", slow)
    with TestClient(create_app(linked.config, linked), base_url="http://127.0.0.1:8710", client=("127.0.0.1", 1)) as c:
        assert c.post("/api/stremio/play", json={"kind": "movie", "id": "tt0816692"}).json() == {"ok": True}
        assert not card.is_set()  # contestó sin la ficha: si la esperara, esta línea llegaría hasta los 10 s
        assert linked.launcher.status()["title"] == "la película"  # mientras tanto
        card.set()
        deadline = time.monotonic() + 5
        while linked.launcher.status()["title"] != "Interstellar" and time.monotonic() < deadline:
            time.sleep(0.01)
        assert linked.launcher.status()["title"] == "Interstellar"


def test_a_late_title_card_never_renames_what_you_opened_after():
    from types import SimpleNamespace

    from orbital.api.media import retitle

    class Launcher:
        def __init__(self):
            self.current = SimpleNamespace(title="la película", item_id="media:player")

        def status(self):
            return {"id": self.current.item_id, "title": self.current.title}

        def retitle(self, old, new):
            if self.current.title == old:
                self.current.title = new

    other = SimpleNamespace(title="la película", meta={"meta_id": "tt0133093", "title": "la película"})
    catalog = SimpleNamespace(watch=SimpleNamespace(player=SimpleNamespace(current=other, segment=other, playing=True)),
                              launcher=Launcher())
    retitle(catalog, "tt0816692", "la película", "Interstellar")  # llegó la ficha del de antes
    assert other.title == "la película" and catalog.launcher.current.title == "la película"
    retitle(catalog, "tt0133093", "la película", "Matrix")
    assert other.title == "Matrix" and other.meta["title"] == "Matrix" and catalog.launcher.current.title == "Matrix"


def test_best_result_is_the_better_known_when_a_movie_and_a_series_share_the_name():
    """S1-A (16 nov 2026): «matrix» daba la serie de 1993 por ir primero; gana la más conocida (popularidad de su ficha)."""
    from orbital.library import cinemeta

    series = [{"id": "tt0106062", "name": "Matrix", "releaseInfo": "1993"}, {"id": "tt5", "name": "Matrix Reloaded Show"}]
    movies = [{"id": "tt0133093", "name": "The Matrix", "releaseInfo": "1999"}, {"id": "tt0234215", "name": "The Matrix Reloaded"}]
    assert cinemeta.exact_ties("matrix", movies, series) == [("movie", "tt0133093"), ("series", "tt0106062")]
    assert cinemeta.search_results("matrix", movies, series)[0]["meta_id"] == "tt0106062"  # sin dato: el orden de antes

    class Fichas:
        asked: list = []

        def meta(self, kind, meta_id, localized=True):
            self.asked.append((kind, meta_id, localized))
            return {"tt0133093": {"popularity": 0.9}, "tt0106062": {"popularities": {"stremio": 0.01}}}[meta_id]

    ranked = cinemeta.tie_popularity(Fichas(), "matrix", movies, series)
    assert ranked == {"tt0133093": 0.9, "tt0106062": 0.01}
    results = cinemeta.search_results("matrix", movies, series, popularity=ranked)
    assert [r["meta_id"] for r in results[:2]] == ["tt0133093", "tt0106062"]
    # Sin empate (solo una exacta) no se piden fichas.
    assert cinemeta.tie_popularity(Fichas(), "matrix reloaded", movies, series) == {}


def test_best_result_keeps_cinemetas_order_when_the_cards_are_slow_or_missing():
    import time

    from orbital.library import cinemeta

    series = [{"id": "s1", "name": "Dune"}]
    movies = [{"id": "m1", "name": "Dune"}]

    class Lenta:
        def meta(self, kind, meta_id, localized=True):
            if meta_id == "m1":
                time.sleep(1)
                return {"popularity": 5}
            raise cinemeta.CinemetaError("Título no encontrado")

    assert cinemeta.tie_popularity(Lenta(), "dune", movies, series, limit=.1) == {}
    assert cinemeta.search_results("dune", movies, series, popularity={})[0]["meta_id"] == "s1"


def test_search_orders_by_fame():
    """Parecido × fama (26 nov 2026), igual que el iPhone (`testSearchPutsWhatPeopleWatchFirst`)."""
    movies = [{"id": "tt4154796", "name": "Avengers: Endgame"}, {"id": "tt4154756", "name": "Avengers: Infinity War"},
              {"id": "tt0848228", "name": "The Avengers"}]
    series = [{"id": "tt2455546", "name": "Avengers Assemble"}, {"id": "tt0054518", "name": "The Avengers"}]
    fame = {"tt4154796": 193, "tt4154756": 138, "tt0848228": 118, "tt2455546": 3, "tt0054518": 3}
    got = [r["meta_id"] for r in cinemeta.search_results("avengers", movies, series, fame=fame)]
    assert got == ["tt0848228", "tt4154796", "tt4154756", "tt0054518", "tt2455546"]
    old = cinemeta.fame({"imdbRating": "8.3", "popularities": {"moviedb": 45.8, "trakt": 3, "stremio": 1.527}})
    movie = cinemeta.fame({"imdbRating": "8.0", "popularities": {"moviedb": 45.8, "trakt": 118, "stremio": 1.526}})
    assert movie > old  # la serie de 1961 ya no empata con la película de 2012
    assert cinemeta.fame({"imdbRating": "8.0"}) is None
    shrek = cinemeta.fame({"imdbRating": "7.9", "popularities": {"moviedb": 24.1, "trakt": 50}})
    forever = cinemeta.fame({"imdbRating": "6.4", "popularities": {"moviedb": 12.4, "trakt": 225}})
    assert shrek > forever  # lo de moda no gana a lo conocido
    assert cinemeta.relevance("dune", "Dune: Part Two") == 2
    more = movies + [{"id": "tt1", "name": "Thunderbolts*"}, {"id": "tt2", "name": "Avengers"}]
    assert [r["meta_id"] for r in cinemeta.search_results("avengers", more, series, fame=fame)][-2:] == ["tt2", "tt1"]


def test_search_puts_other_scripts_last():
    """Idioma colado (como `OtherScript` del iPhone): «Бархан» va después de lo que se lee en tu alfabeto."""
    movies = [{"id": "tt1", "name": "Бархан", "type": "movie"}, {"id": "tt2", "name": "Barján", "type": "movie"}]
    names = [r["title"] for r in cinemeta.search_results("barkhan", movies, [])]
    assert names.index("Barján") < names.index("Бархан")
    assert cinemeta.other_script("Бархан") and not cinemeta.other_script("Amélie") and not cinemeta.other_script("2046")

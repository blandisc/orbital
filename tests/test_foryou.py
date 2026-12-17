"""«Para ti»: Trakt, TMDB, RAWG y tus juegos, con dobles de red (nunca sale a internet)."""

from __future__ import annotations

import json
import re
import time
from datetime import date

import pytest
from fastapi.testclient import TestClient

from orbital import foryou as foryou_mod
from orbital import net as net_lib
from orbital.config import parse_config
from orbital.foryou import Cache, ForYou, Services, game_item, hours_text, runtime_text, video_item
from orbital.library import charts, rawg, tmdb, trakt
from orbital.server import create_app


class FakeNet:
    """Responde por URL (expresión regular) y anota lo que se pidió."""

    def __init__(self) -> None:
        self.routes: list[tuple[str, str, object]] = []
        self.calls: list[tuple[str, str, dict | None]] = []

    def on(self, method: str, pattern: str, reply) -> FakeNet:
        self.routes.append((method, pattern, reply))
        return self

    def __call__(self, url, *, method="GET", headers=None, body=None, timeout=10, **_):
        self.calls.append((method, url, body))
        for m, pattern, reply in self.routes:
            if m == method and re.search(pattern, url):
                try:
                    return reply(url, body) if callable(reply) else reply
                except OSError as exc:  # como http_json: un fallo de la red sale como NetError
                    if isinstance(exc, net_lib.NetError):
                        raise
                    raise net_lib.NetError(str(exc)) from exc
        return 404, None


def show(title, imdb, trakt_id=1, year=2022, episodes=None):
    return {"title": title, "year": year, "aired_episodes": episodes, "ids": {"imdb": imdb, "trakt": trakt_id}}


def movie(title, imdb, runtime=120, year=2020):
    return {"title": title, "year": year, "runtime": runtime, "ids": {"imdb": imdb, "trakt": 9}}


@pytest.fixture
def net(monkeypatch):
    fake = FakeNet()
    for module in (trakt, tmdb, rawg):
        monkeypatch.setattr(module, "http_json", fake)
    return fake


@pytest.fixture
def make_foryou(library):
    def make(trakt_keys=True, tmdb_key="", rawg_key="", linked=False):
        p = library.config.para_ti
        p.trakt_client_id, p.trakt_client_secret = ("cid", "secret") if trakt_keys else ("", "")
        p.tmdb_key, p.rawg_key = tmdb_key, rawg_key
        fy = ForYou(library.config, Services.of(library))  # solo lo que «Para ti» usa del catálogo
        library.foryou = fy
        if linked:
            library.credentials.set(trakt.TOKENS_KEY, json.dumps({"access_token": "tok", "refresh_token": "ref",
                                                                  "expires_at": time.time() + 86400}))
        else:
            library.credentials.set(trakt.TOKENS_KEY, None)
        return fy
    return make


# ---------------------------------------------------------------- textos y piezas
def test_runtime_and_hours_read_like_a_console():
    assert runtime_text(164) == "2 h 44 min" and runtime_text(60) == "1 h" and runtime_text(45) == "45 min"
    assert runtime_text(None) is None
    assert hours_text(48 * 3600) == "48 h" and hours_text(5400) == "1 h 30 min" and hours_text(35 * 60) == "35 min"


def test_series_you_are_watching_continue_where_you_left():
    e = {**trakt.entry(show("Severance", "tt11280740"), "series"), "next": {"season": 2, "episode": 6}}
    item = video_item(e, "Sigues viéndola")
    assert item["action"] == "Ver la serie" and item["video_id"] == "tt11280740:2:6"
    assert item["detail"] == "Sigue T2 E6" and item["id"] == "cinemeta:series:tt11280740"
    fresh = video_item(trakt.entry(show("Andor", "tt9253284", episodes=24), "series"), "Recomendada")
    assert fresh["action"] == "Ver la serie" and fresh["video_id"] == "tt9253284:1:1" and fresh["detail"] == "24 episodios"
    film = video_item(trakt.entry(movie("Blade Runner 2049", "tt1856101", runtime=164), "movie"), "Recomendada")
    assert film["action"] == "Ver" and film["video_id"] == "tt1856101" and film["detail"] == "2 h 44 min"
    assert film["image"].endswith("/poster/medium/tt1856101/img")


def test_titles_without_imdb_are_skipped():
    assert trakt.entry({"title": "Sin IMDb", "ids": {"trakt": 3}}, "movie") is None
    assert trakt.entry({"title": "", "ids": {"imdb": "tt1"}}, "movie") is None
    mixed = trakt._typed([{"type": "movie", "movie": movie("A", "tt1")}, {"type": "show", "show": show("B", "tt2")},
                          {"type": "episode", "episode": {}}, {"type": "movie", "movie": movie("A", "tt1")}])
    assert [(m["kind"], m["imdb"]) for m in mixed] == [("movie", "tt1"), ("series", "tt2")]


def test_a_library_game_plays_from_here():
    item = game_item({"id": "steam:1145360", "title": "Hades", "playtime": 48 * 3600, "extra": {"logo": "/l.png"}}, "Tu más jugado")
    assert item["detail"] == "48 h jugadas" and item["action"] == "Jugar" and item["logo"] == "/l.png"
    # BL-18: los minutos reales o «Sin estrenar»; con la etiqueta «Sin jugar», nada más (no se repite).
    assert game_item({"id": "x", "title": "Celeste", "playtime": 35 * 60}, "Al azar")["detail"] == "35 min jugados"
    assert game_item({"id": "x", "title": "Celeste", "playtime": 0}, "Al azar")["detail"] == "Sin estrenar"
    assert game_item({"id": "x", "title": "Celeste", "playtime": 0}, "Sin jugar")["detail"] == ""


# ---------------------------------------------------------------- caché
def test_cache_keeps_the_last_answer_when_the_network_fails():
    now = [0.0]
    cache = Cache(clock=lambda: now[0])
    assert cache.get("k", 10, lambda: [1]) == [1]
    now[0] = 100

    def broken():
        raise trakt.TraktError("sin red")

    assert cache.get("k", 10, broken) == [1]  # sin internet: lo de la última vez
    with pytest.raises(trakt.TraktError):
        cache.get("nuevo", 10, broken)


# ---------------------------------------------------------------- Trakt: conectar
def test_link_with_a_code_and_save_the_session(make_foryou, net, monkeypatch):
    fy = make_foryou()
    replies = iter([(400, None), (429, None), (200, {"access_token": "tok", "refresh_token": "ref", "expires_in": 86400, "created_at": time.time()})])
    net.on("POST", r"/oauth/device/code$", (200, {"device_code": "dev", "user_code": "4F7K2Q", "verification_url": "https://trakt.tv/activate", "interval": 5, "expires_in": 600}))
    net.on("POST", r"/oauth/device/token$", lambda url, body: next(replies))
    net.on("GET", r"/users/settings$", (200, {"user": {"username": "fer", "name": "Fernando"}}))
    events = []
    fy.services.events.subscribe(events.append)
    monkeypatch.setattr(foryou_mod.threading, "Thread", lambda **kw: type("T", (), {"start": lambda self: None})())
    code = fy.start_link()
    assert code["code"] == "4F7K2Q" and code["url"] == "trakt.tv/activate"
    waits = []
    assert fy._wait_link(fy._link, sleep=waits.append) == "linked"
    assert waits == [5, 5, 10]  # «más despacio» (429) espera más
    assert fy.trakt.linked and {"type": "trakt-linked", "name": "Fernando"} in events
    assert {"type": "foryou-changed"} in events


def test_an_expired_or_cancelled_code_stops_waiting(make_foryou, net):
    fy = make_foryou()
    code = trakt.DeviceCode("dev", "ABC", "https://trakt.tv/activate", 1, time.time() + 60)
    net.on("POST", r"/oauth/device/token$", (410, None))
    events = []
    fy.services.events.subscribe(events.append)
    fy._link = code
    assert fy._wait_link(code, sleep=lambda s: None) == "expired"
    assert events[-1]["type"] == "trakt-link-failed" and not fy.trakt.linked
    fy._link = None  # cancelado (B): deja de preguntar sin avisar de nada
    assert fy._wait_link(code, sleep=lambda s: None) == "cancelled"


def test_linking_without_the_app_keys_says_what_is_missing(make_foryou):
    fy = make_foryou(trakt_keys=False)
    with pytest.raises(ValueError, match="Ajustes › Cuentas"):
        fy.start_link()


def test_an_old_session_is_renewed_and_a_rejected_one_is_forgotten(make_foryou, net):
    fy = make_foryou(linked=True)
    fy.services.credentials.set(trakt.TOKENS_KEY, json.dumps({"access_token": "old", "refresh_token": "ref", "expires_at": time.time() + 60}))
    net.on("POST", r"/oauth/token$", (200, {"access_token": "new", "refresh_token": "ref2", "expires_in": 86400, "created_at": time.time()}))
    net.on("GET", r"/sync/watchlist", (200, []))
    assert fy.trakt.watchlist() == []
    assert any(c[1].endswith("/oauth/token") for c in net.calls)
    assert json.loads(fy.services.credentials.get(trakt.TOKENS_KEY))["access_token"] == "new"
    net.routes.insert(0, ("GET", r"/sync/watchlist", (401, None)))
    renewals = sum(c[1].endswith("/oauth/token") for c in net.calls)
    with pytest.raises(trakt.TraktAuthError):
        fy.trakt.watchlist()
    assert sum(c[1].endswith("/oauth/token") for c in net.calls) == renewals + 1  # primero intentó renovarla
    assert not fy.trakt.linked  # renovada y aun así rechazada: hay que volver a conectar


def test_your_series_bring_the_next_episode_and_skip_finished_ones(make_foryou, net):
    fy = make_foryou(linked=True)
    net.on("GET", r"/sync/history/episodes", (200, [
        {"show": show("Severance", "tt11280740", trakt_id=11)}, {"show": show("Severance", "tt11280740", trakt_id=11)},
        {"show": show("Breaking Bad", "tt0903747", trakt_id=22)}]))
    net.on("GET", r"/shows/11/progress/watched", (200, {"next_episode": {"season": 2, "number": 6}}))
    net.on("GET", r"/shows/22/progress/watched", (200, {"next_episode": None, "completed": 62}))
    items = fy.list_items("mine")
    assert [(i["title"], i["action"]) for i in items] == [("Severance", "Ver la serie")]


# ---------------------------------------------------------------- listas y servicios
CHART_LIST_IDS = ["critics", "chart:netflix", "jw:disney", "jw:hbo", "jw:prime", "jw:appletv", "jw:paramount"]  # critics: Rotten Tomatoes


def core(rows) -> list[str]:
    """Las listas de siempre (sin las de Películas y series que vienen del iPhone: premios, estudios, años…)."""
    return [row["id"] for row in rows if not row["id"].startswith(foryou_mod.TV_ONLY_PREFIXES)]


def test_only_the_services_you_have_show_up(make_foryou, net):
    # Netflix (Top 10 oficial) y JustWatch no piden clave: siempre están, aunque vengan vacíos sin red.
    assert core(make_foryou(trakt_keys=False).lists()) == [*CHART_LIST_IDS, "mygames"]
    ids = core(make_foryou().lists())
    assert ids == ["trend", "popular", *CHART_LIST_IDS, "mygames"]  # Trakt sin cuenta: tendencias y popular sí
    net.on("GET", r"/users/me/lists$", (200, [{"name": "Ciencia ficción", "ids": {"trakt": 77}}]))
    linked = core(make_foryou(linked=True, rawg_key="r").lists())
    assert linked[:7] == ["recs", "mine", "watchlist", "trakt-favorites", "nuevo", "estrenos", "list:77"]
    assert linked[-4:] == ["mygames", "rawg:new", "rawg:popular", "rawg:best"]


def test_trakt_favorites_are_a_list_apart_from_your_game_favorites(make_foryou, net):
    """Tus favoritos de Trakt (el corazón del iPhone) son una lista más; no se llaman solo «Favoritos» (así se llaman los
    de tus juegos) ni marcan la ★ de favorito de un juego."""
    fy = make_foryou(linked=True)
    net.on("GET", r"/sync/favorites/movies", (200, [{"type": "movie", "listed_at": "2026-01-01T00:00:00.000Z", "movie": movie("Dune", "tt1160419")}]))
    net.on("GET", r"/sync/favorites/shows", (200, [{"type": "show", "listed_at": "2026-05-01T00:00:00.000Z", "show": show("Severance", "tt11280740")}]))
    row = next(r for r in fy.lists() if r["id"] == foryou_mod.TRAKT_FAVORITES)
    assert row["title"] == "Series y películas favoritas" and row["source"] == "Trakt" and row["group"] == "video"
    items = fy.list_items(foryou_mod.TRAKT_FAVORITES)
    assert [(i["title"], i["why"]) for i in items] == [("Severance", "En tus favoritos"), ("Dune", "En tus favoritos")]
    assert not any(i.get("favorite") for i in items)
    assert foryou_mod.TRAKT_FAVORITES != "favorites"  # «favorites» es la categoría de juegos (catalog.py)


def test_streaming_platforms_come_from_tmdb_with_their_logo(make_foryou, net):
    fy = make_foryou(trakt_keys=False, tmdb_key="k")
    net.on("GET", r"/watch/providers/movie", (200, {"results": [
        {"provider_id": 8, "provider_name": "Netflix", "logo_path": "/n.png"},
        {"provider_id": 337, "provider_name": "Disney Plus", "logo_path": "/d.png"},
        {"provider_id": 1796, "provider_name": "Netflix basic with Ads", "logo_path": "/x.png"}]}))
    net.on("GET", r"/watch/providers/tv", (200, {"results": [{"provider_id": 1899, "provider_name": "HBO Max", "logo_path": "/h.png"}]}))
    net.on("GET", r"/discover/tv\?.*with_watch_providers=8", (200, {"results": [{"id": 1}, {"id": 2}]}))
    net.on("GET", r"/tv/1\?", (200, {"id": 1, "name": "Merlina", "first_air_date": "2022-11-23", "overview": "Merlina investiga…",
                                     "number_of_seasons": 2, "number_of_episodes": 16, "poster_path": "/p.jpg",
                                     "external_ids": {"imdb_id": "tt13443470"}}))
    net.on("GET", r"/tv/2\?", (200, {"id": 2, "name": "Sin IMDb", "external_ids": {}}))
    rows = {row["id"]: row for row in fy.lists()}
    assert core(rows.values()) == [*CHART_LIST_IDS, "coming", "netflix", "disney", "hbo", "mygames"]  # EN5: «Llega pronto» con TMDB
    assert rows["netflix"]["logo"] == "https://image.tmdb.org/t/p/w154/n.png" and rows["netflix"]["split"]
    items = fy.list_items("netflix", "series")
    assert [(i["title"], i["detail"], i["why"]) for i in items] == [("Merlina", "2 temporadas", "En Netflix")]
    assert items[0]["image"] == "https://image.tmdb.org/t/p/w500/p.jpg" and items[0]["overview"].startswith("Merlina")
    assert "watch_region=MX" in next(c[1] for c in net.calls if "/discover/" in c[1])


def test_netflix_top10_and_justwatch_lists_bring_rank_and_why(make_foryou, monkeypatch):
    fy = make_foryou(trakt_keys=False)
    monkeypatch.setattr(charts, "netflix_entries", lambda region, kind, **kw:
                        [{"imdb": "tt6933238", "title": "UNABOMBER", "rank": 1, "weeks": 2}] if kind == "movie" else [])
    monkeypatch.setattr(charts, "fetch_justwatch_chart", lambda brand, region, kind:
                        [{"imdb": "tt29355505", "title": "Toy Story 5", "year": 2026, "rank": 1}]
                        if brand == "disney" and kind == "movie" else [])
    items = fy.list_items("chart:netflix", "movie")
    assert [(i["title"], i["why"], i["rank"]) for i in items] == [("UNABOMBER", "N.º 1 en Netflix", 1)]
    jw_items = fy.list_items("jw:disney", "movie")
    assert [(i["title"], i["why"], i["rank"]) for i in jw_items] == [("Toy Story 5", "N.º 1 en Disney+", 1)]
    assert fy.list_items("jw:disney", "series") == []  # esa plataforma no trajo series: queda vacía, no tumba nada


def test_netflix_top10_keeps_the_rank_and_name_of_what_has_no_poster(make_foryou, monkeypatch):
    """T10-1 B (Fernando, 6 dic 2026): el Top 10 nunca se renumera. Lo que no se identificó, otra temporada de una serie que ya
    está y lo que quitaste con «No me interesa» dejan su puesto con su nombre (`gaps`); lo que ya viste se queda (el Top 10 es
    de afuera: «lo visto fuera» es del mosaico y la banda)."""
    fy = make_foryou(trakt_keys=False)
    monkeypatch.setattr(charts, "netflix_entries", lambda region, kind, **kw: [
        {"imdb": "tt1", "title": "Uno", "rank": 1, "weeks": 1}, {"imdb": None, "title": "Sin ficha", "rank": 2, "weeks": 1},
        {"imdb": "tt3", "title": "Tres", "rank": 3, "weeks": 1}, {"imdb": "tt4", "title": "Cuatro", "rank": 4, "weeks": 1},
        {"imdb": "tt1", "title": "Uno", "full_title": "Uno: Season 1", "rank": 5, "weeks": 1, "repeat": True}])
    fy.services.state.dismiss("video:tt3")
    payload = fy.list_payload("chart:netflix", "series")
    assert [(i["rank"], i["title"]) for i in payload["items"]] == [(1, "Uno"), (4, "Cuatro")]
    # {rank, title, kind}: el puesto, su nombre y el tipo (el iPhone lo enseña igual, sin calcularlo).
    assert payload["gaps"] == [{"rank": 2, "title": "Sin ficha", "kind": "series"}, {"rank": 3, "title": "Tres", "kind": "series"},
                               {"rank": 5, "title": "Uno: Season 1", "kind": "series"}]


def test_tmdb_platform_backup_always_comes_with_what_its_ranked_list_covers(make_foryou, net, monkeypatch):
    """El respaldo de TMDB va siempre (si JustWatch trae películas pero no series, con «Series» no quedaba nada de la
    plataforma), con `fallback_for` y `covered`: lo que su lista con puesto ya trae, sin salir a internet."""
    fy = make_foryou(trakt_keys=False, tmdb_key="k")
    net.on("GET", r"/watch/providers/movie", (200, {"results": [{"provider_id": 8, "provider_name": "Netflix", "logo_path": "/n.png"}]}))
    net.on("GET", r"/watch/providers/tv", (200, {"results": []}))
    calls = []
    monkeypatch.setattr(charts, "netflix_entries", lambda region, kind, **kw: calls.append(kind) or (
        [{"imdb": "tt1", "title": "X", "rank": 1, "weeks": 1}] if kind == "movie" else []))
    rows = {row["id"]: row for row in fy.lists()}
    assert rows["netflix"]["fallback_for"] == "chart:netflix" and rows["netflix"]["covered"] == []
    assert calls == []  # el riel no espera al Top 10 de Netflix
    fy.list_items("chart:netflix", "movie")
    fy.list_items("chart:netflix", "series")
    rows = {row["id"]: row for row in fy.lists()}
    assert rows["netflix"]["covered"] == ["movie"]  # trae películas, no series: el respaldo sigue sirviendo


def test_cache_can_answer_stale_and_refresh_in_the_background():
    """Lo vencido se devuelve al instante y se renueva aparte (el iPhone no espera 30 s y se rinde)."""
    import threading

    from orbital.foryou import Cache

    now = [0.0]
    cache = Cache(clock=lambda: now[0])
    assert cache.get("k", 10, lambda: "viejo", stale=True) == "viejo"  # la primera vez sí espera
    now[0] = 100
    done = threading.Event()
    assert cache.get("k", 10, lambda: (done.set(), "nuevo")[1], stale=True) == "viejo"
    assert done.wait(2)
    for _ in range(50):
        if cache.peek("k") == "nuevo":
            break
        threading.Event().wait(.02)
    assert cache.peek("k") == "nuevo"


def test_rawg_games_you_own_are_marked_and_play(make_foryou, net):
    fy = make_foryou(trakt_keys=False, rawg_key="r")
    net.on("GET", r"/api/games\?", (200, {"results": [
        {"id": 1, "name": "Hades", "released": "2020-09-17", "metacritic": 93, "background_image": "https://r/h.jpg"},
        {"id": 2, "name": "Hollow Knight", "released": "2017-02-24", "metacritic": 87},
        {"id": 3, "name": "Clair Obscur: Expedition 33", "released": "2025-04-24", "metacritic": 92, "background_image": "https://r/c.jpg"}]}))
    net.on("GET", r"/api/games/1/stores", (200, {"results": [{"store_id": 1, "url": "https://store.steampowered.com/app/1145360/Hades/"}]}))
    net.on("GET", r"/api/games/2/stores", (200, {"results": []}))
    net.on("GET", r"/api/games/3/stores", (200, {"results": [{"store_id": 1, "url": "https://store.steampowered.com/app/1903340/x/"}]}))
    items = {i["title"]: i for i in fy.list_items("rawg:best")}
    assert items["Hades"]["owned"] and items["Hades"]["id"] == "steam:1145360" and items["Hades"]["action"] == "Jugar"
    assert items["Hollow Knight"]["owned"]  # sin id de Steam en RAWG: por el nombre
    clair = items["Clair Obscur: Expedition 33"]
    assert not clair["owned"] and clair["action"] is None and clair["detail"] == "Metacritic 92"
    assert clair["image"].endswith("/1903340/library_600x900.jpg") and clair["image_fallback"] == "https://r/c.jpg"
    assert "ordering=-metacritic" in next(c[1] for c in net.calls if "/api/games?" in c[1])


def test_your_games_favorites_most_played_unopened_and_one_at_random(library, make_foryou):
    hades, hollow = library.get("steam:1145360"), library.get("steam:367520")
    library.set_prefs(hollow.id, favorite=True)
    library.state.record_launch(hades.id)
    library.state.record_session(hades.id, 3 * 3600)
    picks = make_foryou(trakt_keys=False).local_games(seed=1)
    by = {p["title"]: p["why"] for p in picks}
    assert by["Hollow Knight"] == "Tu favorito" and by["Hades"] == "Tu más jugado"
    assert "Sin jugar" in by.values()  # las ROMs que nunca abriste
    assert all(p["kind"] == "game" and p["item"]["id"] == p["id"] for p in picks)


def test_not_interested_is_remembered(library, make_foryou):
    fy = make_foryou(trakt_keys=False)
    key = fy.local_games(seed=1)[0]["key"]
    fy.dismiss(key)
    assert key not in [p["key"] for p in fy.local_games(seed=1)]
    with pytest.raises(ValueError):
        fy.dismiss("cualquier cosa")


def test_the_mosaic_mixes_videos_and_games_and_survives_a_broken_service(make_foryou, net):
    fy = make_foryou()
    net.on("GET", r"/shows/trending", (200, [{"show": show(f"Serie {i}", f"tt{100 + i}")} for i in range(6)]))
    net.on("GET", r"/movies/trending", (500, None))  # Trakt falla en películas: el mosaico sigue
    mosaic = fy.mosaic()
    kinds = [m["kind"] for m in mosaic]
    assert kinds[:5] == ["series", "series", "series", "game", "game"]
    assert len({m["key"] for m in mosaic}) == len(mosaic)
    assert {m["why"] for m in mosaic if m["kind"] == "series"} == {"En tendencia"}


# ---------------------------------------------------------------- ficha
def test_details_bring_the_spanish_overview(make_foryou, net):
    fy = make_foryou(trakt_keys=False, tmdb_key="k")
    net.on("GET", r"/find/tt9253284", (200, {"tv_results": [{"id": 83867}]}))
    net.on("GET", r"/tv/83867\?", (200, {"id": 83867, "name": "Andor", "overview": "La historia de Cassian Andor.",
                                         "number_of_seasons": 2, "number_of_episodes": 24, "external_ids": {"imdb_id": "tt9253284"}}))
    info = fy.details("video:tt9253284", "series")
    assert info["overview"] == "La historia de Cassian Andor." and info["facts"] == [["Temporadas", "2"], ["Episodios", "24"]]


def test_rawg_details_prefer_the_spanish_steam_text(make_foryou, net, monkeypatch):
    fy = make_foryou(trakt_keys=False, rawg_key="r")
    net.on("GET", r"/api/games/3/stores", (200, {"results": [{"store_id": 1, "url": "https://store.steampowered.com/app/1903340/x/"}]}))
    monkeypatch.setattr(rawg, "steam_description", lambda appid: "Un juego de rol por turnos." if appid == 1903340 else "")
    assert fy.details("rawg:3") == {"overview": "Un juego de rol por turnos."}
    assert rawg.plain("<p>Hola&nbsp;<b>mundo</b></p>") == "Hola mundo"


# ---------------------------------------------------------------- API y config
def test_api_lists_details_dismiss_and_trakt(library, make_foryou):
    make_foryou(trakt_keys=False)
    with TestClient(create_app(library.config, library), base_url="http://127.0.0.1:8710", client=("127.0.0.1", 5000)) as c:
        data = c.get("/api/foryou").json()
        assert data["status"]["trakt"] == {"configured": False, "linked": False, "scrobble": {"last": None, "error": None}}
        assert core(data["lists"]) == [*CHART_LIST_IDS, "mygames"] and data["mosaic"]
        assert c.get("/api/foryou/list", params={"id": "mygames"}).json()["items"]
        assert c.get("/api/foryou/list", params={"id": "nada"}).status_code == 404
        # Los estantes de Películas y series en una sola petición: cada lista con lo suyo, y la que falla no tumba a las demás.
        many = c.post("/api/foryou/lists", json={"lists": [{"id": "mygames"}, {"id": "nada", "kind": "movie"}]}).json()["lists"]
        assert [(l["id"], l["kind"]) for l in many] == [("mygames", None), ("nada", "movie")]
        assert many[0]["items"] == c.get("/api/foryou/list", params={"id": "mygames"}).json()["items"]
        assert many[1]["items"] == [] and many[1]["status"] == 404
        # Un error inesperado en una lista (no de red: un error de programa) tampoco tumba a las demás.
        real = library.foryou.list_payload
        library.foryou.list_payload = lambda list_id, kind=None: (_ for _ in ()).throw(AttributeError("x")) if list_id == "nada" else real(list_id, kind)
        try:
            many = c.post("/api/foryou/lists", json={"lists": [{"id": "mygames"}, {"id": "nada"}]}).json()["lists"]
        finally:
            library.foryou.list_payload = real
        assert many[0]["items"] and many[1]["status"] == 500
        assert c.post("/api/foryou/dismiss", json={"key": "lo que sea"}).status_code == 422
        assert c.post("/api/foryou/dismiss", json={"key": data["mosaic"][0]["key"]}).json() == {"ok": True}
        # DE1 (3 dic 2026, como el iPhone): «No me interesa» y «Hoy no» tienen su «Deshacer».
        key = data["mosaic"][0]["key"]
        state = library.foryou.services.state
        assert key in state.dismissed()
        assert c.post("/api/foryou/dismiss/undo", json={"key": key}).json() == {"ok": True, "undone": True}
        assert key not in state.dismissed()
        assert c.post("/api/foryou/dismiss/undo", json={"key": key}).json()["undone"] is False
        assert c.post("/api/foryou/dismiss/undo", json={"key": "lo que sea"}).status_code == 422
        assert c.post("/api/foryou/decide/skip", json={"key": "video:tt0386676"}).json() == {"ok": True}
        assert "tt0386676" in state.skipped(3600)
        assert c.post("/api/foryou/decide/skip/undo", json={"key": "video:tt0386676"}).json() == {"ok": True, "undone": True}
        assert "tt0386676" not in state.skipped(3600)
        assert c.post("/api/foryou/decide/skip/undo", json={"key": "nada"}).json()["undone"] is False
        assert c.post("/api/foryou/trakt/link").status_code == 409  # sin la aplicación de Trakt en config.yaml
        assert c.get("/api/foryou/details", params={"key": "nada"}).status_code == 404


def test_para_ti_config_checks_the_country():
    assert parse_config({"para_ti": {"region": "mx", "tmdb_key": " k "}}).para_ti.region == "MX"
    assert parse_config({"para_ti": {"tmdb_key": " k "}}).para_ti.tmdb_key == "k"
    with pytest.raises(ValueError, match="dos letras"):
        parse_config({"para_ti": {"region": "Mexico"}})


def test_the_mosaic_leaves_out_games_without_their_own_art(make_foryou, net):
    fy = make_foryou(trakt_keys=False)
    games = fy.local_games(seed=1)
    assert any(g["placeholder"] for g in games) and any(not g["placeholder"] for g in games)  # en Listas, todos
    in_mosaic = [m for m in fy.mosaic() if m["kind"] == "game"]
    assert in_mosaic and not any(m["placeholder"] for m in in_mosaic)  # el mosaico es de imágenes


# ---------------------------------------------------------------- sin claves: lo de tu Stremio
def stremio_title(meta_id, title, kind="series", continue_=False, in_library=True, video_id=None, last=0, source="stremio"):
    from orbital.library.models import LibraryItem

    prefix = "stremio" if source == "stremio" else f"cinemeta:{kind}"
    return LibraryItem(id=f"{prefix}:{meta_id}", title=title, source=source,
                       category="continue" if continue_ else ("stremio" if source == "stremio" else "series" if kind == "series" else "movies"),
                       last_watched=last, extra={"kind": kind, "meta_id": meta_id, "video_id": video_id, "in_library": in_library,
                                                 "year": "2019–", "runtime": "148 min", "description": "Sinopsis"})


def test_without_any_key_para_ti_still_has_movies_and_series(library, make_foryou):
    fy = make_foryou(trakt_keys=False)
    library.store.replace_source("stremio", [
        stremio_title("tt0903747", "Breaking Bad", continue_=True, video_id="tt0903747:2:6", last=5),
        stremio_title("tt1375666", "Inception", kind="movie", last=9),
        stremio_title("bad-id", "Sin IMDb", continue_=True)])
    library.store.replace_source("cinemeta", [stremio_title(f"tt{900 + i}", f"Popular {i}", kind=("movie", "series")[i % 2],
                                                            source="cinemeta") for i in range(6)])
    lists = [row["id"] for row in fy.lists()]
    assert lists[:2] == ["continue", "cinemeta"]  # sin Mi lista de Stremio (3 dic 2026) and lists[-1] == "mygames"
    bb = fy.list_items("continue")[0]
    assert (bb["title"], bb["action"], bb["video_id"], bb["why"]) == ("Breaking Bad", "Ver la serie", "tt0903747:2:6", "Seguir viendo")
    assert fy.list_items("mylist")[0]["detail"] == "2 h 28 min"
    assert {i["kind"] for i in fy.list_items("cinemeta", "movie")} == {"movie"}
    mosaic = fy.mosaic()
    assert {"series", "movie", "game"} <= {m["kind"] for m in mosaic}
    assert "video:tt0903747" in [m["key"] for m in mosaic[:3]]


def test_keys_written_in_settings_are_checked_saved_and_removed(library, make_foryou, net):
    fy = make_foryou(trakt_keys=False)
    net.on("GET", r"api_key=mala", (401, None))
    net.on("GET", r"/watch/providers/", (200, {"results": [{"provider_id": 8, "provider_name": "Netflix", "logo_path": "/n.png"}]}))
    with pytest.raises(tmdb.TmdbKeyError):
        fy.set_keys("tmdb", ["mala"])
    assert not fy.tmdb.configured and library.credentials.get("para_ti.tmdb_key") is None
    fy.set_keys("tmdb", [" buena "])
    assert fy.tmdb.key == "buena" and fy.status()["saved"] == ["tmdb"]
    with pytest.raises(ValueError, match="Client ID"):
        fy.set_keys("trakt", ["", "solo-secreto"])
    with pytest.raises(ValueError):
        fy.set_keys("trakt", ["con espacio", "x"])
    fy.set_keys("trakt", ["cid", "secret"])
    assert fy.trakt.configured
    fy.set_keys("tmdb", [""])
    assert not fy.tmdb.configured and fy.status()["saved"] == ["trakt"]
    with TestClient(create_app(library.config, library), base_url="http://127.0.0.1:8710", client=("127.0.0.1", 5000)) as c:
        assert c.post("/api/foryou/keys", json={"service": "rawg", "values": []}).status_code == 422
        net.on("GET", r"rawg.io/api/games\?key=mala", (401, None))
        assert c.post("/api/foryou/keys", json={"service": "rawg", "values": ["mala"]}).status_code == 422
        assert c.get("/api/settings").json()["para_ti"]["saved"] == ["trakt"]


def test_steam_games_carry_their_store_capsule_for_the_mosaic():
    item = game_item({"id": "steam:1313140", "title": "Cult of the Lamb", "playtime": 0, "extra": {}}, "Sin jugar")
    assert item["steam_appid"] == 1313140 and item["wide"].endswith("/1313140/capsule_616x353.jpg")
    gba = game_item({"id": "emu:gba:1", "title": "Kirby", "playtime": 0, "extra": {"hero_lowres": True}}, "Al azar")
    assert gba["wide"] is None and gba["hero_weak"]


def test_renewing_tries_the_https_redirect_and_then_the_old_one(make_foryou, net):
    fy = make_foryou(linked=True)
    fy.services.credentials.set(trakt.TOKENS_KEY, json.dumps({"access_token": "old", "refresh_token": "ref", "expires_at": time.time() + 60}))
    sent = []

    def token(url, body):
        sent.append(body["redirect_uri"])
        ok = body["redirect_uri"] == "urn:ietf:wg:oauth:2.0:oob"  # una aplicación vieja
        return (200, {"access_token": "new", "refresh_token": "r", "expires_in": 86400, "created_at": time.time()}) if ok else (401, None)

    net.on("POST", r"/oauth/token$", token)
    net.on("GET", r"/sync/watchlist", (200, []))
    assert fy.trakt.watchlist() == []
    assert sent == ["https://localhost/", "https://localhost", "urn:ietf:wg:oauth:2.0:oob"]


def test_a_new_trakt_app_without_secret_links_and_renews(make_foryou, net):
    """developer.trakt.tv ya no da Client Secret (PKCE): con el Client ID basta y no se manda secreto."""
    fy = make_foryou(trakt_keys=False)
    fy.set_keys("trakt", ["cid-nuevo", ""])
    assert fy.trakt.configured and fy.status()["saved"] == ["trakt"]
    bodies = []
    net.on("POST", r"/oauth/device/token$", lambda url, body: bodies.append(body) or (200, {
        "access_token": "tok", "refresh_token": "ref", "expires_in": 60, "created_at": time.time()}))
    net.on("POST", r"/oauth/token$", lambda url, body: bodies.append(body) or (200, {
        "access_token": "new", "refresh_token": "r2", "expires_in": 86400, "created_at": time.time()}))
    net.on("GET", r"/sync/watchlist", (200, []))
    assert fy.trakt.poll_device(trakt.DeviceCode("dev", "ABC", "https://trakt.tv/activate", 1, time.time() + 60)) == "linked"
    assert fy.trakt.watchlist() == []  # la sesión dura 60 s: se renueva antes de pedir
    assert [b.get("client_id") for b in bodies] == ["cid-nuevo", "cid-nuevo"]
    assert not any("client_secret" in b for b in bodies)


# ---------------------------------------------------------------- tus complementos de Stremio
class FakeAddons:
    """addonCollectionGet de mentiras (como el de una cuenta real) y los catálogos que sirven."""

    def __init__(self):
        self.calls = []

    def request(self, method, params):
        self.calls.append(method)
        cat = lambda t, i, n, extra=None: {"type": t, "id": i, "name": n, "extra": extra or []}  # noqa: E731
        return {"addons": [
            {"transportUrl": "https://v3-cinemeta.strem.io/manifest.json", "manifest": {"name": "Cinemeta", "catalogs": [cat("movie", "top", "Popular")]}},
            {"transportUrl": "https://torrent-catalogs.strem.fun/manifest.json", "manifest": {"name": "Torrent Catalogs", "catalogs": [cat("movie", "top-movies", "Top seeded")]}},
            {"transportUrl": "https://www.strem.io/trakt/tok/manifest.json", "manifest": {"name": "Trakt Integration", "catalogs": [
                cat("movie", "watchlist", "Trakt Watchlist"), cat("series", "watchlist", "Trakt Watchlist"), cat("series", "recommendations", "Trakt Recommendations")]}},
            {"transportUrl": "https://x.baby-beamup.club/manifest.json", "manifest": {"name": "Streaming Catalogs", "catalogs": [
                cat("movie", "nfx", "Netflix"), cat("movie", "amp", "Prime Video"), cat("series", "amp", "Prime Video")]}},
            {"transportUrl": "https://tmdb.baby-beamup.club/manifest.json", "manifest": {"name": "The Movie Database Addon", "catalogs": [
                cat("movie", "tmdb.top", "Popular"), cat("movie", "tmdb.search", "Search", [{"name": "search", "isRequired": True}])]}},
        ]}


def test_stremio_addon_catalogs_join_para_ti(library, make_foryou, monkeypatch):
    import io

    fy = make_foryou(trakt_keys=False)
    library.credentials.set("stremio_auth_key", "auth")
    from orbital.library import addons as addons_mod

    # 4 nov: los catálogos salen de tu lista de complementos (los que ya contestaron), nunca de tu cuenta de Stremio.
    known = [addons_mod.parse_manifest({"resources": ["catalog"], **row["manifest"]}, row["transportUrl"])
             for row in FakeAddons().request("", {})["addons"]]
    monkeypatch.setattr(library.watch.addons, "known", lambda: known)
    served = []

    def urlopen(req, timeout=10):
        served.append(req.full_url)
        metas = [{"id": "tt0903747", "type": "series", "name": "Breaking Bad", "releaseInfo": "2008–2013", "background": "https://b/bb.jpg"},
                 {"id": "kitsu:1", "name": "Sin IMDb"}]
        return io.BytesIO(json.dumps({"metas": metas}).encode())

    monkeypatch.setattr(foryou_mod.urllib.request, "urlopen", urlopen)
    titles = {a["title"]: a for a in fy.addon_catalogs()}
    # Lo genérico, los torrents y Cinemeta no; Netflix sí (sin TMDB no hay otra lista de Netflix).
    assert set(titles) == {"Watchlist", "Recommendations", "Netflix", "Prime Video"}
    assert titles["Prime Video"]["kinds"] == ["movie", "series"] and titles["Watchlist"]["addon"] == "Trakt Integration"
    rail = [row for row in fy.lists() if row["id"].startswith("addon:")]
    assert {row["title"] for row in rail} == set(titles) and next(r for r in rail if r["title"] == "Prime Video")["split"]
    items = fy.list_items(titles["Prime Video"]["id"], "series")
    assert [i["title"] for i in items] == ["Breaking Bad"] and items[0]["year"] == 2008 and items[0]["why"] == "En Prime Video"
    assert served[-1] == "https://x.baby-beamup.club/catalog/series/amp.json"
    # Sin Trakt conectado, el mosaico toma la watchlist y las recomendaciones del complemento.
    assert any(m["why"] in ("En Mi lista", "Recomendada") for m in fy.mosaic())
    # Con Trakt conectado, las de «Trakt Integration» ya llegan de Trakt: no se repiten.
    fy2 = make_foryou(linked=True)
    assert {a["title"] for a in fy2.addon_catalogs()} == {"Netflix", "Prime Video"}


# ---------------------------------------------------------------- próximos estrenos
def test_upcoming_episodes_by_day_with_local_time(make_foryou, net):
    from datetime import datetime, timedelta

    fy = make_foryou(linked=True)
    now = datetime(2026, 10, 15, 12, 0).astimezone()
    at = lambda days, hour: (now.replace(hour=hour) + timedelta(days=days)).astimezone(tz=None).isoformat()  # noqa: E731
    utc = lambda local: datetime.fromisoformat(local).astimezone(tz=__import__("datetime").timezone.utc).strftime("%Y-%m-%dT%H:%M:%S.000Z")  # noqa: E731
    row = lambda title, imdb, s, e, when, net_="NBC", ep_title="": {  # noqa: E731
        "first_aired": utc(when), "episode": {"season": s, "number": e, "title": ep_title},
        "show": {**show(title, imdb), "network": net_}}
    net.on("GET", r"/calendars/my/shows/", (200, [
        row("Ayer", "tt9", 1, 1, at(-1, 20)), row("SVU", "tt1", 28, 2, at(0, 19), ep_title="Midway"),
        row("Avatar", "tt2", 1, 4, at(1, 1), "Paramount+"), row("Avatar", "tt2", 1, 5, at(1, 1), "Paramount+"),
        row("Avatar", "tt2", 1, 6, at(1, 1), "Paramount+"), {"first_aired": "basura", "episode": {}, "show": None}, None,
        row("Lejos", "tt3", 1, 1, at(20, 20))]))
    items = fy.calendar(now=now)
    assert [(i["title"], i["day_label"], i["time"], i["episode_label"]) for i in items] == [
        ("SVU", "Hoy", "7:00 p. m.", "T28 E2"), ("Avatar", "Mañana", "Desde la madrugada", "T1 E4–E6")]
    assert items[0]["today"] and items[0]["why"] == "Sale hoy" and items[0]["action"] == "Ver la serie"
    assert ["Episodio", "T1 E4–E6"] in items[1]["facts"] and items[1]["overview"].startswith("T1 E4–E6 · 3 episodios")
    lists = {row["id"]: row for row in fy.lists()}
    assert lists["estrenos"]["views"][1]["label"] == "Semana"


def test_whats_new_of_yours_has_last_week_and_whats_coming(make_foryou, net):
    """«Lo nuevo de lo tuyo» (como el Inicio del iPhone): lo que salió la semana pasada («Disponible», «Ayer») y lo que viene,
    en un solo pedido a Trakt que empieza ocho días antes (hora universal)."""
    from datetime import datetime, timedelta

    fy = make_foryou(linked=True)
    now = datetime(2026, 10, 15, 12, 0).astimezone()
    utc = lambda local: local.astimezone(tz=__import__("datetime").timezone.utc).strftime("%Y-%m-%dT%H:%M:%S.000Z")  # noqa: E731
    row = lambda title, imdb, s, e, days: {"first_aired": utc(now.replace(hour=20) + timedelta(days=days)),  # noqa: E731
                                           "episode": {"season": s, "number": e, "title": ""}, "show": {**show(title, imdb), "network": "HBO"}}
    net.on("GET", r"/calendars/my/shows/", (200, [row("Vieja", "tt0", 1, 1, -9), row("Martes", "tt1", 2, 4, -6), row("Ayer", "tt2", 1, 3, -1),
                                                  row("Hoy", "tt3", 5, 1, 0), row("Luego", "tt4", 1, 2, 3), row("Lejos", "tt5", 1, 1, 30)]))
    items = fy.latest(now=now)
    assert [(i["title"], i["day_label"], i["why"], i["released"]) for i in items] == [
        ("Martes", "Viernes 9", "Disponible", True), ("Ayer", "Ayer", "Disponible", True), ("Hoy", "Hoy", "Sale hoy", False),
        ("Luego", "Domingo 18", "Episodio nuevo el domingo 18", False)]
    asked = [c for c in net.calls if "/calendars/my/shows/" in c[1]]
    assert len(asked) == 1 and "/2026-10-07/23" in asked[0][1]
    assert {row["id"]: row for row in fy.lists()}["nuevo"]["title"] == "Lo nuevo de lo tuyo"


def test_the_month_calendar_includes_past_days_and_asks_trakt_in_two_halves(make_foryou, net):
    """Vista calendario (como «Sale hoy › el mes» del iPhone): el mes entero, también lo que ya salió."""
    from datetime import datetime

    fy = make_foryou(linked=True)
    now = datetime(2026, 10, 15, 12, 0).astimezone()
    utc = lambda local: local.astimezone(tz=__import__("datetime").timezone.utc).strftime("%Y-%m-%dT%H:%M:%S.000Z")  # noqa: E731
    row = lambda title, imdb, s, e, when: {"first_aired": utc(when), "episode": {"season": s, "number": e, "title": ""},  # noqa: E731
                                           "show": {**show(title, imdb), "network": "HBO"}}
    rows = [row("Pasada", "tt1", 1, 1, datetime(2026, 10, 2, 20, 0).astimezone()),
            row("Hoy", "tt2", 2, 3, datetime(2026, 10, 15, 21, 0).astimezone()),
            row("Fin de mes", "tt3", 1, 9, datetime(2026, 10, 31, 20, 0).astimezone()),
            row("Noviembre", "tt4", 1, 1, datetime(2026, 11, 2, 20, 0).astimezone())]
    net.on("GET", r"/calendars/my/shows/", (200, rows))
    month = fy.calendar_month(2026, 10, now=now)
    assert month["month"] == "2026-10" and month["today"] == "2026-10-15"
    assert [(i["title"], i["day"]) for i in month["items"]] == [("Pasada", "2026-10-02"), ("Hoy", "2026-10-15"), ("Fin de mes", "2026-10-31")]
    asked = [c for c in net.calls if "/calendars/my/shows/" in c[1]]
    assert len(asked) == 2 and "/2026-09-30/16" in asked[0][1] and "/2026-10-16/17" in asked[1][1]


def test_unfollowing_a_series_hides_it_from_your_releases_like_the_iphone(make_foryou, net):
    """Dejar de seguir (la campana de la ficha): Trakt la oculta del calendario y del progreso y ya no sale en tus estrenos."""
    from datetime import datetime

    net.on("POST", r"/users/hidden/", (201, {}))
    fy = make_foryou(linked=True)
    now = datetime(2026, 10, 15, 12, 0).astimezone()
    utc = lambda local: local.astimezone(tz=__import__("datetime").timezone.utc).strftime("%Y-%m-%dT%H:%M:%S.000Z")  # noqa: E731
    row = lambda title, imdb: {"first_aired": utc(datetime(2026, 10, 16, 21, 0).astimezone()),  # noqa: E731
                               "episode": {"season": 1, "number": 2, "title": ""}, "show": {**show(title, imdb), "network": "HBO"}}
    net.on("GET", r"/calendars/my/shows/", (200, [row("Sigo", "tt1"), row("Ya no", "tt2")]))
    fy.set_following("tt2", False)
    hidden = [c[1] for c in net.calls if "/users/hidden/" in c[1]]
    assert [h.rsplit("/users/hidden/", 1)[1] for h in hidden] == ["calendar", "progress_watched"]
    assert [i["title"] for i in fy.calendar(now=now)] == ["Sigo"] and fy.unfollowed() == {"tt2"}
    fy.set_following("tt2", True)
    assert [h.rsplit("/users/hidden/", 1)[1] for h in [c[1] for c in net.calls if "/users/hidden/" in c[1]]][-2:] == ["calendar/remove", "progress_watched/remove"]
    assert fy.unfollowed() == set()


def test_airing_today_is_empty_without_trakt_or_network(make_foryou, net):
    fy = make_foryou(trakt_keys=False)
    assert fy.airing_today() == {}
    fy = make_foryou(linked=True)
    net.on("GET", r"/calendars/my/shows/", (500, None))
    assert fy.airing_today() == {}


def test_chart_lists_say_what_they_measure_and_carry_movement(make_foryou, monkeypatch):
    """Netflix: «Top 10» con la semana; JustWatch: «Tendencias» (mide interés, no vistas). Cada título lleva rank,
    movement y new; el motivo es «N.º 3 en …»."""
    fy = make_foryou(trakt_keys=False)
    monkeypatch.setattr(charts, "netflix_entries", lambda region, kind, **kw: [
        {"imdb": "tt1", "title": "A", "rank": 1, "weeks": 3, "movement": 2, "new": False, "week": "2026-10-11"},
        {"imdb": "tt2", "title": "B", "rank": 2, "weeks": 1, "movement": None, "new": True, "week": "2026-10-11"}]
        if kind == "series" else [])
    monkeypatch.setattr(charts, "fetch_justwatch_chart", lambda brand, region, kind:
                        [{"imdb": "tt9", "title": "Z", "year": 2026, "rank": 1}] if brand == "disney" else [])
    items = fy.list_items("chart:netflix", "series")
    assert [(i["why"], i["rank"], i["movement"], i["new"]) for i in items] == [("N.º 1 en Netflix", 1, 2, False), ("N.º 2 en Netflix", 2, None, True)]
    rows = {r["id"]: r for r in fy.lists()}
    assert rows["chart:netflix"]["title"] == "Top 10 en Netflix"
    assert rows["chart:netflix"]["meta"].endswith("semana del 5 de oct")  # la semana termina el domingo 11
    assert rows["jw:disney"]["title"] == "Tendencias en Disney+" and rows["jw:disney"]["meta"].startswith("Tendencia en JustWatch")
    jw = fy.list_items("jw:disney", "movie")
    assert jw[0]["rank"] == 1 and jw[0]["movement"] is None and jw[0]["new"] is False  # primera foto: sin flechas


def test_my_list_is_the_trakt_watchlist_or_else_stremio():
    """Mismo glosario que el iPhone (31 oct 2026): «Mi lista» es tu watchlist de Trakt; sin Trakt, tu biblioteca de Stremio."""
    import inspect

    from orbital import foryou
    src = inspect.getsource(foryou.ForYou._list)
    assert '"mylist": "En Mi lista"' in src and 'video_item(e, "En Mi lista")' in src and "tu watchlist" not in src


def test_trakt_qr_opens_the_activation_page_and_setup_knows_about_para_ti(library):
    """Conectar Trakt: un QR con trakt.tv/activate (sin teclear la dirección). «Tu consola» también dice si falta Trakt."""
    with TestClient(create_app(library.config, library), base_url="http://127.0.0.1:8710", client=("127.0.0.1", 5000)) as c:
        res = c.get("/api/foryou/trakt/qr.svg")
        assert res.status_code == 200 and res.headers["content-type"].startswith("image/svg+xml") and "<svg" in res.text
        assert c.get("/api/setup").json()["trakt"] == library.foryou.status()["trakt"]


# ---------------------------------------------------------------- logos sin aire
def _logo_png(size=(80, 40), box=(10, 20, 70, 30)) -> bytes:
    import io

    from PIL import Image, ImageDraw

    image = Image.new("RGBA", size, (0, 0, 0, 0))
    if box[2] > box[0]:
        ImageDraw.Draw(image).rectangle((box[0], box[1], box[2] - 1, box[3] - 1), fill=(255, 255, 255, 255))
    out = io.BytesIO()
    image.save(out, "PNG")
    return out.getvalue()


def test_title_logos_lose_their_transparent_padding_and_are_kept(library, make_foryou, monkeypatch, tmp_path):
    """El logo de Midnight Mass trae casi la mitad de aire arriba: se recorta, así el hueco bajo la etiqueta es parejo."""
    import io

    from PIL import Image

    from orbital.library import iptv_logos

    asked: list[str] = []

    def download(url, timeout=8):
        asked.append(url)
        if "tt404" in url:
            raise net_lib.NetError("404")
        return _logo_png()

    monkeypatch.setattr(iptv_logos, "download_logo", download)
    fy = make_foryou(trakt_keys=False)
    fy.logo_dir = tmp_path / "title-logos"
    png = fy.trimmed_logo("tt10574558")
    assert Image.open(io.BytesIO(png)).size == (60, 10)
    assert asked == ["https://images.metahub.space/logo/medium/tt10574558/img"]
    assert fy.trimmed_logo("tt10574558") == png and len(asked) == 1  # del disco
    assert (tmp_path / "title-logos" / "tt10574558.v3.png").read_bytes() == png
    assert fy.trimmed_logo("tt404") is None and fy.trimmed_logo("tt404") is None and len(asked) == 2  # no insiste
    assert fy.trimmed_logo("../etc") is None and len(asked) == 2  # solo ids de IMDb
    with TestClient(create_app(library.config, library), base_url="http://127.0.0.1:8710", client=("127.0.0.1", 5000)) as c:
        library.foryou = fy
        ok = c.get("/api/foryou/logo/tt10574558")
        assert ok.status_code == 200 and ok.headers["content-type"] == "image/png" and ok.content == png
        assert c.get("/api/foryou/logo/tt404").status_code == 404


def test_trim_rejects_what_is_not_a_logo():
    from orbital.library import iptv_logos

    with pytest.raises(iptv_logos.LogoError):
        iptv_logos.trim(b"no soy una imagen")
    with pytest.raises(iptv_logos.LogoError):
        iptv_logos.trim(_logo_png(box=(0, 0, 0, 0)))


def test_the_first_mosaic_art_is_ready_before_it_is_seen(library, make_foryou, monkeypatch):
    from orbital import remote_art

    asked: list[tuple[str, int]] = []
    monkeypatch.setattr(remote_art, "sized", lambda url, width, *a, **k: asked.append((url, width)) or "ok")
    fy = make_foryou(trakt_keys=False)
    items = [{"image": "https://images.metahub.space/poster/medium/tt1/img"}, {"image": "img/placeholders/x.jpg"}]
    assert fy.prefetch_art(items) == 1
    assert asked == [("https://images.metahub.space/poster/medium/tt1/img", 360)]


def test_each_row_carries_genres_and_runtime_for_the_iphone():
    """«Decide por mí» del iPhone: cada fila trae sus géneros y lo que dura (en una serie, un episodio), si se saben."""
    from orbital import foryou
    from orbital.library import trakt

    e = trakt.entry({"title": "Severance", "year": 2022, "runtime": 55, "genres": ["drama", "science-fiction"],
                     "ids": {"imdb": "tt11280740", "trakt": 1}}, "series")
    item = foryou.video_item(e, "Porque sí")
    assert item["genres"] == ["Drama", "Science Fiction"] and item["runtime"] == 55
    bare = foryou.video_item({"imdb": "tt1", "kind": "movie", "title": "Sin datos"}, "x")
    assert "genres" not in bare and "runtime" not in bare  # sin el dato: se omite (el iPhone le pregunta a Cinemeta)


# --- Películas y series como Para ti › Listas del iPhone ---------------------------------------------------------------
def test_the_awards_are_the_iphones_and_each_opens_its_winners(make_foryou):
    """Los premios salen de design/awards.json (el mismo archivo del iPhone): siempre están, con su estatuilla."""
    rows = {row["id"]: row for row in make_foryou(trakt_keys=False).lists()}
    awards = [r for r in rows.values() if r.get("collection") == "award"]
    assert [r["id"] for r in awards] == ["award:oscar", "award:emmy", "award:globe", "award:palm", "award:bafta", "award:ariel"]
    oscar = rows["award:oscar"]
    assert oscar["title"] == "Óscar" and oscar["meta"] == "Mejor película" and oscar["statue"] == "/img/awards/oscar.png"
    assert oscar["tint"] == "gold" and rows["award:emmy"]["tint"] == "silver" and rows["award:ariel"]["tint"] == "bronze"
    assert sum(r["count"] for r in awards) == 154
    winners = make_foryou(trakt_keys=False).list_items("award:oscar")
    assert winners[0]["meta_id"] == "tt30144839" and winners[0]["title"] == "One Battle After Another" and winners[0]["award_year"] == 2026
    assert winners[0]["why"] == "Óscar 2026" and winners[0]["kind"] == "movie"
    assert make_foryou(trakt_keys=False).list_items("award:emmy")[0]["kind"] == "series"
    with pytest.raises(KeyError):
        make_foryou(trakt_keys=False).list_items("award:razzie")


def test_awards_file_missing_or_broken_leaves_the_section_without_them(tmp_path):
    assert foryou_mod.load_awards(tmp_path / "no.json") == []
    (tmp_path / "roto.json").write_text("{", encoding="utf-8")
    assert foryou_mod.load_awards(tmp_path / "roto.json") == []
    (tmp_path / "raro.json").write_text(json.dumps({"awards": [{"id": "x", "kind": "movie", "tint": "verde", "winners": [
        {"imdb": "tt1", "title": "A", "award_year": 2020}, {"imdb": "mal", "title": "B", "award_year": 2020}]}]}), encoding="utf-8")
    assert foryou_mod.load_awards(tmp_path / "raro.json") == [
        {"id": "x", "kind": "movie", "tint": "gold", "winners": [{"imdb": "tt1", "title": "A", "award_year": 2020}]}]


def test_years_and_studios_only_with_their_service(make_foryou, net):
    assert not [r for r in make_foryou(trakt_keys=False).lists() if r.get("collection") in ("year", "studio")]
    years = [r for r in make_foryou().lists() if r.get("collection") == "year"]
    assert years[0]["id"] == f"year:{foryou_mod.datetime.now().year}" and years[-1]["id"] == "year:1980" and years[0]["split"]
    studios = [r["title"] for r in make_foryou(trakt_keys=False, tmdb_key="k").lists() if r.get("collection") == "studio"]
    assert studios == ["A24", "Pixar", "Studio Ghibli", "Marvel Studios", "Lucasfilm", "Blumhouse", "DreamWorks Animation", "NEON"]


def test_trakt_discovery_keeps_future_releases_out_of_trending(make_foryou, net):
    fy = make_foryou()
    net.on("GET", r"/movies/trending", (200, [
        {"movie": {"ids": {"imdb": "tt100"}, "title": "Próxima", "year": 2026, "released": "2999-12-18"}},
        {"movie": {"ids": {"imdb": "tt101"}, "title": "Disponible", "year": 2026, "released": "2000-12-17"}},
    ]))
    assert [item["meta_id"] for item in fy.list_items("trend", "movie")] == ["tt101"]


def test_a_year_puts_that_years_winners_first_then_whats_popular(make_foryou, net):
    net.on("GET", r"/movies/popular\?.*years=2024", (200, [
        {"title": "Dune: Part Two", "year": 2024, "ids": {"imdb": "tt15239678"}, "rating": 8.4},
        {"title": "Anora", "year": 2024, "ids": {"imdb": "tt28607951"}}]))
    items = make_foryou().list_items("year:2024", "movie")
    ids = [i["meta_id"] for i in items]
    assert ids.index("tt28607951") < ids.index("tt15239678") and ids.count("tt28607951") == 1  # la premiada primero, una vez
    assert next(i for i in items if i["meta_id"] == "tt15239678")["rating"] == 8.4  # la calificación de Trakt viaja
    with pytest.raises(KeyError):
        make_foryou().list_items("year:1900")


def test_because_you_watched_uses_your_last_title_and_trakts_related(make_foryou, net):
    net.on("GET", r"/sync/history\?", (200, [{"type": "episode", "watched_at": "2026-10-16T01:00:00.000Z",
                                              "show": {"title": "Severance", "year": 2022, "ids": {"imdb": "tt11280740"}}}]))
    net.on("GET", r"/shows/tt11280740/related", (200, [{"title": "Dark", "year": 2017, "ids": {"imdb": "tt5753856"}}]))
    fy = make_foryou(linked=True)
    because = next(r for r in fy.lists() if r["id"] == "because")
    assert because["title"] == "Porque viste Severance" and because["seed"]["meta_id"] == "tt11280740"
    assert because["seed"]["kind"] == "series" and because["source"] == "Trakt"
    items = fy.list_items("because")
    assert [i["title"] for i in items] == ["Dark"] and items[0]["why"] == "Porque viste Severance"


def test_the_iphone_does_not_get_the_tv_only_lists(library, make_foryou):
    """El iPhone calcula sus premios, años y estudios: por el túnel no le llegan los de la TV (los pintaría como estantes)."""
    from orbital.server import create_public_app

    make_foryou(trakt_keys=False)
    main = create_app(library.config, library)
    with TestClient(main, base_url="http://127.0.0.1:8710", client=("127.0.0.1", 1)):
        public = TestClient(create_public_app(library.config, main), base_url="https://legion.ts.net", client=("127.0.0.1", 2))
        tv = [row["id"] for row in TestClient(main, base_url="http://127.0.0.1:8710", client=("127.0.0.1", 1)).get("/api/foryou").json()["lists"]]
        phone = [row["id"] for row in public.get("/api/foryou", headers={"Authorization": "Bearer secreto"}).json()["lists"]]
    assert "award:oscar" in tv
    assert phone and not [i for i in phone if i.startswith(foryou_mod.TV_ONLY_PREFIXES)]


def test_studios_and_whats_new_come_from_tmdb_with_the_iphones_rules(make_foryou, net):
    fy = make_foryou(trakt_keys=False, tmdb_key="k")
    net.on("GET", r"/watch/providers/movie", (200, {"results": [{"provider_id": 8, "provider_name": "Netflix", "logo_path": "/n.png"}]}))
    net.on("GET", r"/watch/providers/tv", (200, {"results": []}))
    net.on("GET", r"/discover/movie\?.*with_companies=41077", (200, {"results": [{"id": 5}]}))
    net.on("GET", r"/discover/tv\?.*air_date\.gte=", (200, {"results": [{"id": 6}]}))
    net.on("GET", r"/movie/5\?", (200, {"id": 5, "title": "Past Lives", "release_date": "2023-06-02", "external_ids": {"imdb_id": "tt13238346"}}))
    net.on("GET", r"/tv/6\?", (200, {"id": 6, "name": "Merlina", "first_air_date": "2022-11-23", "external_ids": {"imdb_id": "tt13443470"}}))
    ids = [r["id"] for r in fy.lists()]
    assert "fresh" in ids and "studio:41077" in ids
    assert [i["title"] for i in fy.list_items("studio:41077")] == ["Past Lives"]
    fresh = fy.list_items("fresh", "series")
    assert [(i["title"], i["why"], i["brand"]) for i in fresh] == [("Merlina", "Nuevo en Netflix", "netflix")]
    urls = [url for _, url, _ in net.calls]
    assert any("air_date.lte=" in u for u in urls) and any("with_watch_monetization_types=flatrate" in u for u in urls)


def test_a_list_can_be_sorted_by_imdb_and_hide_what_you_watched(make_foryou, net, library, monkeypatch):
    fy = make_foryou(linked=True)
    seen = []

    def meta(kind, imdb, localized=True):
        seen.append(imdb)
        if imdb == "tt2":
            raise RuntimeError("sin ficha")
        return {"imdbRating": "8.1" if imdb == "tt1" else ""}

    monkeypatch.setattr(library.cinemeta, "meta", meta)
    assert fy.imdb_ratings([("movie", "tt1"), ("series", "tt2"), ("movie", "tt3"), ("movie", "nada")]) == {"tt1": 8.1}
    assert "nada" not in seen
    fy.imdb_ratings([("movie", "tt1")])
    assert seen.count("tt1") == 1  # se recuerda
    net.on("GET", r"/sync/watched/movies", (200, [{"movie": {"ids": {"imdb": "tt9"}}}]))
    net.on("GET", r"/sync/watched/shows", (200, [{"show": {"ids": {"imdb": "tt8"}}}, {"show": {"ids": {}}},
                                                 {"show": {"ids": {"imdb": "tt7"}, "aired_episodes": 20},
                                                  "seasons": [{"number": 1, "episodes": [{"number": 1}]}]}]))
    assert fy.watched_ids() == ["tt9", "tt8"]  # tt7 va a la mitad: no cuenta como vista
    assert make_foryou().watched_ids() == []  # sin cuenta de Trakt, nada que ocultar


def test_the_title_shows_imdb_tmdb_and_trakt_like_the_iphone(make_foryou, net, library, monkeypatch):
    fy = make_foryou(tmdb_key="k")
    monkeypatch.setattr(library.cinemeta, "meta", lambda kind, imdb, localized=True: {"imdbRating": "8.6"})
    net.on("GET", r"/find/tt2788316", (200, {"tv_results": [{"id": 126308}]}))
    net.on("GET", r"/tv/126308\?", (200, {"id": 126308, "name": "Shōgun", "vote_average": 8.55, "vote_count": 2100,
                                         "external_ids": {"imdb_id": "tt2788316"}}))
    net.on("GET", r"/shows/tt2788316\?", (200, {"title": "Shōgun", "year": 2024, "ids": {"imdb": "tt2788316"}, "rating": 8.62}))
    assert fy.title_ratings("series", "tt2788316") == {"imdb": 8.6, "tmdb": 8.6, "trakt": 8.6}
    assert fy.title_ratings("series", "nada") == {"imdb": None, "tmdb": None, "trakt": None}
    # Sin claves de TMDB ni Trakt: solo IMDb, y la ficha no truena.
    assert make_foryou(trakt_keys=False).title_ratings("movie", "tt1")["tmdb"] is None


def test_because_you_watched_follows_the_iphone_rotation_and_lets_you_pick(make_foryou, net, monkeypatch):
    """Como el iPhone: tus últimos títulos distintos para elegir; cada día otro de los primeros cinco (si no tiene
    relacionados, el siguiente); la TV pide «because:<imdb>» para elegir otro."""
    show = lambda title, imdb: {"type": "episode", "show": {"title": title, "year": 2020, "ids": {"imdb": imdb}}}  # noqa: E731
    net.on("GET", r"/sync/history\?", (200, [show("Severance", "tt11280740"), show("Severance", "tt11280740"),  # repetida: una vez
                                              {"type": "movie", "movie": {"title": "Anora", "year": 2024, "ids": {"imdb": "tt28607951"}}},
                                              show("The Bear", "tt14452776")]))
    net.on("GET", r"/shows/tt14452776/related", (200, [{"title": "Hacks", "year": 2021, "ids": {"imdb": "tt11815682"}},
                                                       {"title": "The Bear", "year": 2022, "ids": {"imdb": "tt14452776"}}]))
    fy = make_foryou(linked=True)
    because = next(r for r in fy.lists() if r["id"] == "because")
    assert [s["title"] for s in because["seeds"]] == ["Severance", "Anora", "The Bear"]
    assert because["seeds"][1]["kind"] == "movie"
    assert because["seed"]["title"] == "The Bear"  # las otras dos no tienen relacionados: pasa a la siguiente
    assert [i["title"] for i in fy.list_items("because:tt14452776")] == ["Hacks"]  # sin ella misma, en el orden de Trakt
    with pytest.raises(KeyError):
        fy.list_items("because:tt0000001")  # solo de tus últimos títulos
    seeds = [{"imdb": f"tt{n}", "title": str(n)} for n in range(1, 13)]
    monkeypatch.setattr(fy, "_related", lambda s: [{"imdb": "x"}])
    days = [fy._seed_of_day(seeds, foryou_mod.date.fromordinal(n))["imdb"] for n in range(738000, 738014)]
    # Motor fresco: entre las 12 y sin repetir la de los últimos 5 días (antes, día % 5 entre las primeras cinco).
    assert all(d not in days[max(0, n - 5):n] for n, d in enumerate(days)) and len(set(days)) >= 8
    assert fy._seed_of_day(seeds, foryou_mod.date.fromordinal(738013))["imdb"] == days[-1]  # el mismo día, la misma


def test_para_ti_remembers_on_disk_what_it_brought_for_when_there_is_no_internet(tmp_path):
    """Modo sin internet: lo traído queda en disco; al arrancar sin conexión, Para ti enseña eso (vencido)."""
    path = tmp_path / "foryou-cache.json"
    first = foryou_mod.Cache(path=path)
    assert first.get("trakt:trend:series", 60, lambda: [{"title": "Dark"}]) == [{"title": "Dark"}]
    first._save()  # (normalmente, unos segundos después)

    def offline():
        raise foryou_mod.trakt_api.TraktError("sin internet")

    later = foryou_mod.Cache(clock=lambda: time.time() + 10_000, path=path)  # otro arranque, ya vencido
    assert later.get("trakt:trend:series", 60, offline) == [{"title": "Dark"}]


# --- Lo mejor del género y Temporadas (TMDB) ---------------------------------------------------------------------------
def _discover_page(n, vote=8.0, pop=40):
    return 200, {"results": [{"id": i, "vote_average": vote - i / 100, "popularity": pop - i} for i in range(1, n + 1)]}


def test_genre_top_asks_for_this_years_best_rated_in_spanish(net):
    """Películas por primary_release_year, series por first_air_date_year, nota alta y es-MX."""
    client = tmdb.Tmdb("k")
    net.on("GET", r"/discover/", lambda url, _: _discover_page(12, vote=9))
    out = client.genre_top(28, 10759, 2026)
    urls = [url for _, url, _ in net.calls]
    assert len(urls) == 2  # con el piso alto ya hay 10: no baja ni cambia de año
    movie = next(url for url in urls if "/discover/movie" in url)
    show = next(url for url in urls if "/discover/tv" in url)
    assert "with_genres=28" in movie and "primary_release_year=2026" in movie and "first_air_date_year" not in movie
    assert "with_genres=10759" in show and "first_air_date_year=2026" in show and "primary_release_year" not in show
    assert "sort_by=vote_average.desc" in movie and "vote_count.gte=150" in movie and "language=es-MX" in movie
    assert out["basis"] == "votes" and out["year"] == 2026 and len(out["rows"]) == 20
    assert out["rows"][0]["vote_average"] >= out["rows"][-1]["vote_average"]


def test_genre_top_and_seasons_never_ask_for_unreleased(net):
    """Ni el Top del género ni las temporadas piden lo que aún no se estrena, en ningún paso (como el iPhone)."""
    from datetime import date
    client = tmdb.Tmdb("k")
    net.on("GET", r"/discover/", lambda url, _: _discover_page(0))
    client.genre_top(27, 10765, 2026)
    client.season_titles(3335)
    urls = [url for _, url, _ in net.calls if "/discover/" in url]
    today = date.today().isoformat()
    assert len(urls) > 4
    assert all((f"primary_release_date.lte={today}" in u) if "/discover/movie" in u else (f"first_air_date.lte={today}" in u) for u in urls)


def test_genre_top_lowers_the_vote_floor_then_uses_popularity_then_last_year(net):
    client = tmdb.Tmdb("k")

    def thin(url, _body):
        if "vote_count" in url:
            return _discover_page(1)
        return _discover_page(11, pop=80)

    net.on("GET", r"/discover/", thin)
    popular = client.genre_top(27, None, 2026)
    assert popular["basis"] == "popular" and popular["year"] == 2026
    assert not any("2025" in url or "/discover/tv" in url for _, url, _ in net.calls)
    assert any("sort_by=popularity.desc" in url and "primary_release_year=2026" in url and "vote_count.gte" not in url
               for _, url, _ in net.calls)

    net.calls.clear()
    net.routes.clear()

    def scarce(url, _body):
        year = 2025 if "2025" in url else 2026
        if "vote_count.gte=150" in url:
            return _discover_page(1)
        if "vote_count.gte=50" in url:
            return _discover_page(11 if year == 2025 else 3)
        return _discover_page(2)

    net.on("GET", r"/discover/", scarce)
    previous = tmdb.Tmdb("k").genre_top(27, None, 2026)
    assert previous["basis"] == "previous" and previous["year"] == 2025 and len(previous["rows"]) >= 10
    urls = [url for _, url, _ in net.calls]
    assert any("vote_count.gte=150" in url and "primary_release_year=2026" in url and "sort_by=vote_average.desc" in url for url in urls)
    assert any("vote_count.gte=50" in url and "primary_release_year=2026" in url for url in urls)
    assert any("sort_by=popularity.desc" in url and "primary_release_year=2026" in url and "vote_count.gte" not in url for url in urls)
    assert any("primary_release_year=2025" in url and "vote_count.gte=50" in url and "sort_by=vote_average.desc" in url for url in urls)
    assert not any("sort_by=popularity.desc" in url and "2025" in url for url in urls)


def test_a_season_keyword_is_the_exact_name_and_the_list_is_in_spanish(net):
    client = tmdb.Tmdb("k")

    def search(url, _body):
        if "christmas" in url:
            return 200, {"results": [{"id": 9, "name": "christmas movie"}, {"id": 207317, "name": "christmas"}]}
        if "day+of+the+dead" in url:
            return 200, {"results": []}
        if "dia+de+los+muertos" in url:
            return 200, {"results": [{"id": 42, "name": "dia de los muertos"}]}
        return 200, {"results": []}

    net.on("GET", r"/search/keyword", search)
    assert client.keyword_id(("christmas",)) == 207317
    assert "language=en-US" in net.calls[-1][1]
    assert client.keyword_id(("day of the dead", "dia de los muertos")) == 42
    assert client.keyword_id(("no-such-keyword",)) is None
    net.calls.clear()
    net.on("GET", r"/discover/", lambda url, _: _discover_page(11, pop=100))
    rows = client.season_titles(3335)
    urls = [url for _, url, _ in net.calls]
    assert len(urls) == 2  # con 50 votos ya hay 10
    assert all("with_keywords=3335" in url and "sort_by=popularity.desc" in url and "language=es-MX" in url
               and "vote_count.gte=50" in url for url in urls)
    assert any("/discover/movie" in url for url in urls) and any("/discover/tv" in url for url in urls)
    assert rows[0]["popularity"] >= rows[1]["popularity"]


def test_seasons_put_the_current_one_first_and_then_the_calendar():
    def ids(day):
        return [s.slug for s in tmdb.ordered_seasons(foryou_mod.date.fromisoformat(day))]

    assert ids("2026-10-24") == ["halloween", "muertos", "navidad", "sanvalentin", "verano"]
    assert ids("2026-04-10") == ["verano", "halloween", "muertos", "navidad", "sanvalentin"]
    assert ids("2026-01-03") == ["navidad", "sanvalentin", "verano", "halloween", "muertos"]  # Navidad cruza el año
    assert ids("2026-11-15") == ["navidad", "sanvalentin", "verano", "halloween", "muertos"]  # entre dos: la siguiente
    assert ids("2026-02-01") == ["sanvalentin", "verano", "halloween", "muertos", "navidad"]
    for month in range(1, 13):
        for day in (1, 15, 28):
            hit = [s for s in tmdb.SEASONS if tmdb._in_season(s.start, s.end, (month, day))]
            assert len(hit) <= 1


def test_the_genre_screen_names_the_year_it_actually_used(make_foryou, net):
    fy = make_foryou(trakt_keys=False, tmdb_key="k")
    fy._today = lambda: foryou_mod.date(2026, 10, 24)

    def detail(url, _body):
        i = int(re.search(r"/movie/(\d+)", url).group(1))
        return 200, {"id": i, "title": f"Película {i}", "release_date": "2025-04-01", "poster_path": "/p.jpg",
                     "external_ids": {"imdb_id": f"tt{i:07d}"}}

    net.on("GET", r"/movie/\d+", detail)

    def chart(basis, used):
        return {"rows": [{"kind": "movie", "id": i} for i in range(1, 11)], "year": used, "basis": basis}

    fy.tmdb.genre_top = lambda movie, tv, year: chart("popular", year)
    popular = fy.list_payload("genre:romance")
    assert popular["title"] == "Lo mejor de Romance en 2026" and popular["meta"] == "Las más populares de 2026"
    assert [i["rank"] for i in popular["items"]] == list(range(1, 11))
    fy.tmdb.genre_top = lambda movie, tv, year: chart("previous", year - 1)
    previous = fy.list_payload("genre:terror")
    assert previous["title"] == "Lo mejor de Terror en 2025"
    assert previous["meta"] == "Pocas de 2026: las mejor calificadas de 2025"
    fy.tmdb.genre_top = lambda movie, tv, year: chart("previous-popular", year - 1)
    thin = fy.list_payload("genre:suspenso")
    assert thin["title"] == "Lo mejor de Suspenso en 2025" and thin["meta"] == "Pocas de 2026: lo más visto en 2025"


def test_genre_and_season_shelves_need_tmdb_and_the_phone_does_not_get_them(make_foryou, net, library):
    assert not [r for r in make_foryou(trakt_keys=False).lists() if r.get("collection") in ("genre", "season")]
    fy = make_foryou(trakt_keys=False, tmdb_key="k")
    fy._today = lambda: foryou_mod.date(2026, 10, 24)
    genres = [r for r in fy.lists() if r.get("collection") == "genre"]
    seasons = [r for r in fy.lists() if r.get("collection") == "season"]
    assert [r["title"] for r in genres[:3]] == ["Acción", "Aventura", "Animación"]
    assert genres[0]["headline"] == "Lo mejor de Acción en 2026" and len(genres) == 14
    assert [r["id"] for r in seasons] == ["season:halloween", "season:muertos", "season:navidad", "season:sanvalentin", "season:verano"]

    def discover(url, _body):
        if "/discover/movie" in url:
            return 200, {"results": [{"id": 10 + i, "vote_average": 7 + i / 10, "popularity": 30 - i} for i in range(6)]}
        return 200, {"results": [{"id": 30 + i, "vote_average": 8.5 - i / 10, "popularity": 40 - i} for i in range(6)]}

    def detail(url, _body):
        found = re.search(r"/(movie|tv)/(\d+)", url)
        kind, i = found.group(1), int(found.group(2))
        body = {"id": i, "poster_path": "/p.jpg", "backdrop_path": "/b.jpg", "external_ids": {"imdb_id": f"tt{i:07d}"}}
        if kind == "movie":
            return 200, {**body, "title": f"Película {i}", "release_date": "2026-02-02"}
        return 200, {**body, "name": f"Serie {i}", "first_air_date": "2026-02-02", "number_of_seasons": 2}

    net.on("GET", r"/discover/", discover)
    net.on("GET", r"/(movie|tv)/\d+", detail)
    net.on("GET", r"/search/keyword", lambda url, _: (200, {"results": [{"id": 3335, "name": "halloween"}]}))
    payload = fy.list_payload("genre:accion")
    assert payload["title"] == "Lo mejor de Acción en 2026" and payload["meta"] == "Las mejor calificadas del año"
    assert [i["rank"] for i in payload["items"]] == list(range(1, 11))
    assert payload["items"][0]["kind"] == "series" and payload["items"][0]["why"] == "N.º 1 · Acción"
    assert payload["items"][0]["meta_id"].startswith("tt")
    before = len(net.calls)
    assert fy.list_items("genre:accion")[0]["meta_id"] == payload["items"][0]["meta_id"]
    assert len(net.calls) == before  # la segunda vez sale de la caché
    season = fy.list_payload("season:halloween")
    assert season["title"] == "Halloween" and season["meta"] == "Sustos, brujas y calabazas" and season["items"]
    assert "rank" not in season["items"][0]
    urls = [url for _, url, _ in net.calls]
    assert any("/search/keyword" in url and "language=en-US" in url and "query=halloween" in url for url in urls)
    assert any("/discover/" in url and "with_keywords=3335" in url and "language=es-MX" in url and "sort_by=popularity.desc" in url
               for url in urls)
    with pytest.raises(KeyError):
        fy.list_items("genre:no-existe")

    from orbital.server import create_public_app

    main = create_app(library.config, library)
    with TestClient(main, base_url="http://127.0.0.1:8710", client=("127.0.0.1", 1)) as tv:
        public = TestClient(create_public_app(library.config, main), base_url="https://legion.ts.net", client=("127.0.0.1", 2))
        home = tv.get("/api/foryou").json()
        assert any(row["id"] == "genre:accion" for row in home["lists"])
        got = tv.get("/api/foryou/list", params={"id": "genre:accion"}).json()
        assert got["title"] == "Lo mejor de Acción en 2026" and len(got["items"]) == 10
        assert tv.get("/api/foryou/list", params={"id": "genre:no-existe"}).status_code == 404
        phone = [row["id"] for row in public.get("/api/foryou", headers={"Authorization": "Bearer secreto"}).json()["lists"]]
        assert phone and not [i for i in phone if i.startswith(("genre:", "season:"))]


def test_a_title_from_a_named_list_is_marked_so_the_hero_skips_the_list_name():
    from orbital.foryou import video_item

    e = {"imdb": "tt1375666", "kind": "movie", "title": "Origen"}
    assert video_item(e, "En RT: Certified Fresh", in_list=True)["in_list"] is True
    assert "in_list" not in video_item(e, "Recomendada")


def test_the_platform_pill_logos_are_the_justwatch_ones():
    import re
    from pathlib import Path

    from orbital.library import charts

    ui = (Path(__file__).parent.parent / "orbital" / "web" / "js" / "components" / "ui.js").read_text("utf-8")
    block = ui[ui.index("PLATFORM_PILLS = {"):ui.index("};", ui.index("PLATFORM_PILLS = {"))]
    pills = dict(re.findall(r'(\w+): "(/icon/[^"]+)"', block))
    assert pills and all(charts.JUSTWATCH_PACKAGES[brand][2] == path for brand, path in pills.items())


def test_match_deck_saves_to_your_trakt_list_and_creates_it_once(make_foryou, net):
    """«¿Qué vemos hoy?» guarda en «Tu match perfecto» de Trakt (como el iPhone): la busca sin importar acentos y, si no
    está, la crea; sin Trakt dice «none» (la interfaz usa Mi lista)."""
    lists = []
    net.on("GET", r"/users/me/lists$", lambda url, body: (200, list(lists)))
    net.on("POST", r"/users/me/lists$", lambda url, body: lists.append({"name": body["name"], "ids": {"trakt": 77}}) or (201, {"ids": {"trakt": 77}}))
    net.on("POST", r"/users/me/lists/77/items", (201, {}))
    fy = make_foryou(linked=True)
    assert fy.save_match("movie", "tt1", True) == "match"
    assert fy.save_match("series", "tt2", True) == "match"
    created = [c for c in net.calls if c[0] == "POST" and c[1].endswith("/users/me/lists")]
    assert len(created) == 1 and created[0][2]["name"] == "Tu match perfecto"  # una sola vez
    added = [c for c in net.calls if "/lists/77/items" in c[1]]
    assert added[-1][2] == {"shows": [{"ids": {"imdb": "tt2"}}]}
    assert make_foryou().save_match("movie", "tt1", True) == "none"


def test_rating_with_stars_counts_double_in_trakt(make_foryou, net):
    net.on("POST", r"/sync/ratings$", (201, {}))
    net.on("POST", r"/sync/ratings/remove", (200, {}))
    net.on("GET", r"/sync/ratings/movies", (200, [{"rating": 8, "movie": {"ids": {"imdb": "tt1"}}}]))
    fy = make_foryou(linked=True)
    fy.rate("movie", "tt1", 4)
    assert next(c for c in net.calls if c[1].endswith("/sync/ratings"))[2] == {"movies": [{"ids": {"imdb": "tt1"}, "rating": 8}]}
    assert fy.my_rating("movie", "tt1") == 4 and fy.my_rating("movie", "tt9") is None
    fy.rate("movie", "tt1", None)
    assert any(c[1].endswith("/sync/ratings/remove") for c in net.calls)


def test_when_did_you_watch_it(make_foryou, net):
    """«¿Cuándo la viste?»: ahora, el día que salió («released»), no sé cuándo («unknown»), un episodio o la serie entera."""
    net.on("POST", r"/sync/history$", (201, {}))
    fy = make_foryou(linked=True)
    fy.mark_watched("movie", "tt1", None, "released")
    fy.mark_watched("series", "tt2", "tt2:3:5", "unknown")
    fy.mark_watched("series", "tt2", None, 1_767_225_600)
    bodies = [c[2] for c in net.calls if c[1].endswith("/sync/history")]
    assert bodies[0] == {"movies": [{"ids": {"imdb": "tt1"}, "watched_at": "released"}]}
    assert bodies[1] == {"shows": [{"ids": {"imdb": "tt2"}, "seasons": [{"number": 3, "episodes": [{"number": 5, "watched_at": "unknown"}]}]}]}
    assert bodies[2] == {"shows": [{"ids": {"imdb": "tt2"}, "watched_at": "2026-01-01T00:00:00.000Z"}]}  # la serie completa
    with pytest.raises(trakt.TraktAuthError):
        make_foryou().mark_watched("movie", "tt1", None, "now")


def test_match_deck_is_shuffled_per_day_without_what_you_watched(make_foryou, monkeypatch):
    """El mazo de hoy: sin lo visto ni repetidos, del ánimo pedido, en el orden del iPhone (FNV de «día:imdb»)."""
    from orbital import decide

    fy = make_foryou()
    pool = [{"meta_id": f"tt{i}", "kind": "movie", "title": str(i), "genres": ["comedy" if i % 2 else "horror"]} for i in range(1, 9)]
    monkeypatch.setattr(fy, "_decide_pool", lambda *_, **__: pool + pool[:2])
    monkeypatch.setattr(fy, "watched_ids", lambda *_, **__: ["tt1"])
    deck = fy.match_deck(now=86400 * 20000, utc_offset=0)
    ids = [c["meta_id"] for c in deck]
    assert "tt1" not in ids and len(ids) == len(set(ids)) == 7
    assert ids == sorted(ids, key=lambda i: decide.fnv_order(20000, i))
    assert ids != [c["meta_id"] for c in fy.match_deck(now=86400 * 20001, utc_offset=0)]  # mañana, otro orden
    assert all("comedy" in c["genres"] for c in fy.match_deck("light", now=86400 * 20000, utc_offset=0))


def test_the_deck_day_changes_at_your_midnight():
    """DIA-A (Fernando, 29 nov 2026): el mazo cambia a tu medianoche, no a las 18:00 de México (medianoche UTC)."""
    from orbital.foryou.home import local_day

    mexico = -6 * 3600
    assert local_day(86400 * 20001 + 3600, mexico) == 20000  # 19:00 del día 20000 en México: aún es hoy
    assert local_day(86400 * 20001 + 6 * 3600, mexico) == 20001  # tu medianoche: ya es mañana
    assert local_day(86400 * 20001 + 3600, 0) == 20001


def test_collections_count_what_you_watched(make_foryou, net, monkeypatch):
    """Colecciones (la repisa del iPhone): cada premio y cada lista famosa con cuántas ya viste; una lista que no llega no sale."""
    from orbital import foryou as foryou_mod

    monkeypatch.setattr(foryou_mod, "load_awards", lambda: [{"id": "oscar", "title": "Óscar", "kind": "movie", "tint": "gold",
                                                            "winners": [{"imdb": "tt1", "title": "A", "award_year": 2020}, {"imdb": "tt2", "title": "B", "award_year": 2021}]}])
    fy = make_foryou(linked=True)
    monkeypatch.setattr(fy, "watched_ids", lambda *_, **__: ["tt1", "tt7"])
    monkeypatch.setattr(fy, "_weekly", list)  # «Esta semana» rota con la fecha: su prueba va aparte
    monkeypatch.setattr(fy.mdblist, "list_items", lambda ref, limit=60: [{"imdb": "tt7", "kind": "movie", "title": "C"}, {"imdb": "tt8", "kind": "movie", "title": "D"}] if "criterion" in ref else (_ for _ in ()).throw(foryou_mod.mdblist_api.MdbListError("no")))
    net.on("GET", r"/users/me/lists$", (200, []))
    got = {c["id"]: (c["seen"], c["total"]) for c in fy.collections()}
    assert got == {"award:oscar": (1, 2), "canon:criterion": (1, 2)}
    assert [i["meta_id"] for i in fy.list_items("canon:criterion", None)] == ["tt7", "tt8"]


def test_weekly_episode_lists_open_their_series_and_count_progress(make_foryou, net, monkeypatch):
    """«Esta semana» en la TV: una lista de capítulos (los especiales de Los Simpson) sale en Colecciones, cuenta los que ya
    viste según tu avance en Trakt y cada capítulo abre la ficha de su serie en ese capítulo («T7 E11»), como en el iPhone."""
    from orbital import foryou as foryou_mod

    monkeypatch.setattr(foryou_mod, "load_awards", list)
    fy = make_foryou(linked=True)
    monkeypatch.setattr(fy, "watched_ids", lambda *_, **__: [])
    monkeypatch.setattr(fy, "_canon", lambda cid: [] if cid != "simpsons-navidad" else [
        {"imdb": "tt0096697:1:1", "kind": "episode", "title": "Especial de Navidad", "year": 1989},
        {"imdb": "tt0096697:7:11", "kind": "episode", "title": "El bebé de mamá", "year": 1995}])
    monkeypatch.setattr(fy, "_weekly", lambda: [{"id": "simpsons-navidad", "title": "Navidad Simpson", "about": "x", "art": "navidad", "from": "12-01", "to": "01-06"}])
    monkeypatch.setattr(fy.trakt, "show_progress", lambda imdb: {"watched": {(1, 1)}, "next": None, "last_watched": None})
    got = {c["id"]: c for c in fy.collections()}["canon:simpsons-navidad"]
    # OE-A: una entrada da opciones, no conteo: lo que no has visto (el capítulo visto, según Trakt, no sale), cuántos tiene
    # y su ícono y su color (ninguna tarjeta gris).
    assert (got["seen"], got["total"], got["art"], got["unit"], got["section"]) == (None, 2, "navidad", "capítulos", "season")
    assert [p["video_id"] for p in got["picks"]] == ["tt0096697:7:11"]
    items = fy.list_items("canon:simpsons-navidad", None)
    assert [(i["meta_id"], i["video_id"], i["title"], i["detail"]) for i in items] == [
        ("tt0096697", "tt0096697:1:1", "Especial de Navidad", "T1 E1"), ("tt0096697", "tt0096697:7:11", "El bebé de mamá", "T7 E11")]
    assert len({i["key"] for i in items}) == 2  # dos capítulos de la misma serie no se confunden


def test_advanced_filter_asks_tmdb_with_every_choice(make_foryou, net, monkeypatch):
    """El filtro avanzado (como el del iPhone): género, década, calificación, fama, plataforma y país van a /discover; un
    género que no existe en series no pide nada; sin clave de TMDB lo dice."""
    fy = make_foryou(tmdb_key="k")
    monkeypatch.setattr(fy, "platforms", lambda: {"netflix": {"id": 8}})
    p = fy.filter_params("movie", {"genre": "terror", "decade": "1990", "rating": "7", "fame": "hidden", "platform": "netflix", "country": "KR"})
    assert p["with_genres"] == "27" and p["primary_release_date.gte"] == "1990-01-01" and p["primary_release_date.lte"] == "1999-12-31"
    assert p["vote_average.gte"] == 7 and p["vote_count.gte"] == 100 and p["vote_count.lte"] == 1000
    assert p["with_watch_providers"] == 8 and p["with_origin_country"] == "KR"
    assert p["with_watch_monetization_types"] == "flatrate|free|ads"  # también lo gratis, como el iPhone
    assert fy.filter_params("series", {"genre": "terror"}) is None  # Terror no tiene género de serie en TMDB
    tv = fy.filter_params("series", {})
    assert tv["without_genres"] == "10762,10763,10764,10766,10767"  # sin relleno de TV, como el iPhone
    assert tv["vote_count.gte"] == 50 and fy.filter_params("movie", {})["vote_count.gte"] == 100
    assert fy.filter_params("movie", {"country": "MX"})["vote_count.gte"] == 20  # de un país donde se vota poco, más bajo
    assert fy.filter_params("movie", {})["primary_release_date.lte"] <= date.today().isoformat()
    assert fy.filter_params("series", {"decade": "old"})["first_air_date.lte"] == "1979-12-31"
    net.on("GET", r"/discover/movie", (200, {"results": [{"id": 1}], "total_results": 340}))
    assert fy.filtered("movie", {"genre": "comedia"}, count_only=True) == {"total": 340}
    with pytest.raises(tmdb.TmdbError):
        make_foryou().filtered("movie", {}, count_only=True)


def test_advanced_search_several_genres_all_or_any(make_foryou, net):
    """BA-G (Fernando, 14 dic 2026: «que pueda escoger que sea terror y comedia o terror o comedia»): varios géneros, «Todos»
    (con «,», como el iPhone) o «Cualquiera» (con «|»); en series, con «Todos» un género que no existe deja cero, y con
    «Cualquiera» se piden solo los que sí hay. El `genre` de un solo género de antes sigue sirviendo."""
    fy = make_foryou(tmdb_key="k")
    both = {"genres": ["terror", "comedia"], "genres_mode": "all"}
    assert fy.filter_params("movie", both)["with_genres"] == "27,35"
    assert fy.filter_params("movie", {**both, "genres_mode": "any"})["with_genres"] == "27|35"
    assert fy.filter_params("movie", {"genres": ["comedia", "terror"]})["with_genres"] == "27,35"  # sin modo: «Todos»
    assert fy.filter_params("series", both) is None  # Terror no existe en series: ninguna los tiene todos
    assert fy.filter_params("series", {**both, "genres_mode": "any"})["with_genres"] == "35"
    assert fy.filter_params("series", {"genres": ["terror", "romance"], "genres_mode": "any"}) is None
    # En series Fantasía y Ciencia ficción son un solo género: se pide una vez.
    assert fy.filter_params("series", {"genres": ["fantasia", "ciencia-ficcion"]})["with_genres"] == "10765"
    # Con Animación entre los elegidos, lo infantil sí sale en series (como el iPhone).
    assert fy.filter_params("series", {"genres": ["comedia", "animacion"]})["without_genres"] == "10763,10764,10766,10767"
    assert fy.filter_params("movie", {"genre": "terror"})["with_genres"] == "27"  # el de antes
    assert fy.filter_params("movie", {"genres": ["nada", "drama", "drama"]})["with_genres"] == "18"  # sin inventados ni repetidos
    assert "with_genres" not in fy.filter_params("movie", {"genres": []})
    assert fy.filtered("series", both, count_only=True)["total"] == 0  # cero sin preguntarle a TMDB (`net` no responde)


def test_advanced_search_route_takes_genres_and_the_old_genre(library, make_foryou, monkeypatch):
    """La ruta acepta `genres=terror,comedia&genres_mode=any` y el `genre` de antes (BA-G)."""
    seen = []
    fy = make_foryou(tmdb_key="k")
    monkeypatch.setattr(fy, "filtered", lambda kind, f, count_only=False: seen.append(f) or {"total": 1})
    with TestClient(create_app(library.config, library), base_url="http://127.0.0.1:8710", client=("127.0.0.1", 5000)) as c:
        assert c.get("/api/foryou/filter?genres=terror,comedia&genres_mode=any&count=true").json() == {"total": 1}
        assert seen[-1]["genres"] == ["terror", "comedia"] and seen[-1]["genres_mode"] == "any"
        c.get("/api/foryou/filter?genre=terror&genres_mode=raro")
        assert seen[-1]["genre"] == "terror" and seen[-1]["genres"] == [] and seen[-1]["genres_mode"] == "all"


def test_advanced_search_length_and_hiding_what_you_saw_like_the_iphone(make_foryou, monkeypatch):
    """PA3-A (23 nov 2026): «Tiempo» con los minutos del iPhone (en películas lo filtra TMDB; en series, el capítulo con su
    ficha) y «Ocultar lo que ya vi» con lo visto en Trakt."""
    fy = make_foryou(tmdb_key="k", linked=True)
    p = fy.filter_params("movie", {"length": "short"})
    assert p["with_runtime.gte"] == 60 and p["with_runtime.lte"] == 95
    assert "with_runtime.lte" not in fy.filter_params("movie", {"length": "long"})
    assert "with_runtime.gte" not in fy.filter_params("series", {"length": "short"})  # en series TMDB casi no lo sabe
    rows = [{"id": n} for n in (1, 2, 3, 4)]
    fichas = {1: ("tt1", 25), 2: ("tt2", 55), 3: ("tt3", None), 4: ("tt4", 20)}
    monkeypatch.setattr(fy.tmdb, "discover_page", lambda kind, **params: (rows, 4))
    monkeypatch.setattr(fy.tmdb, "details", lambda kind, n: {"kind": kind, "imdb": fichas[n][0], "title": str(n), "year": 2020,
                                                              "runtime": fichas[n][1], "overview": "", "poster": None, "backdrop": None})
    monkeypatch.setattr(fy, "watched_ids", lambda *_, **__: ["tt4"])
    got = fy.filtered("series", {"length": "short", "unseen": "hide"})["items"]
    assert [i["meta_id"] for i in got] == ["tt1", "tt3"]  # tt2 dura 55; tt3 sin dato se queda; tt4 ya la viste


def test_the_title_page_gets_letterboxd_with_your_review_from_the_diary(make_foryou, monkeypatch):
    from test_letterboxd import DIARY, FILM

    from orbital.library import letterboxd as lb

    fy = make_foryou()
    monkeypatch.setattr(fy.letterboxd, "user", "fer")
    monkeypatch.setattr(fy.letterboxd, "info", lambda imdb: lb.parse_film_info(FILM))
    monkeypatch.setattr(fy.letterboxd, "diary", lambda user=None: lb.parse_diary(DIARY))
    x = fy.title_letterboxd("movie", "tt1160419")
    assert x["average"] == 3.89 and len(x["reviews"]) == 2
    assert x["mine"] == {"rating": 4.5, "liked": True, "rewatch": True, "watched": "2026-10-30", "review": "Arena & especias.\nOtra vez."}
    assert fy.title_letterboxd("series", "tt1160419")["average"] is None  # las series casi nunca están: ni se pregunta


def test_a_list_that_comes_empty_or_half_is_shown_but_not_kept():
    """Una lista vacía o con la mayoría de sus fichas caídas se enseña pero no se guarda: se vuelve a pedir (como el iPhone)."""
    from orbital import foryou as fy
    cache = fy.Cache(clock=lambda: 1000.0)
    calls = []

    def empty():
        calls.append(1)
        return []
    assert cache.get("tmdb:x", 60, empty, whole=True) == [] and cache.get("tmdb:x", 60, empty, whole=True) == []
    assert len(calls) == 2  # no se guardó

    def half():
        calls.append(1)
        fy._mark_partial(10, 6)
        return [{"id": 1}]
    assert cache.get("tmdb:y", 60, half, whole=True) == [{"id": 1}]
    cache.get("tmdb:y", 60, half, whole=True)
    assert len(calls) == 4  # a medias: tampoco
    assert cache.get("tmdb:z", 60, lambda: {"items": [1]}, whole=True) == {"items": [1]}
    assert cache.get("tmdb:z", 60, lambda: {"items": []}, whole=True) == {"items": [1]}  # entera: se guarda


def test_the_mosaic_suggests_a_series_never_a_specific_episode():
    """Fernando, 4 nov 2026: «Puedes sugerir una serie, pero no un episodio específico»."""
    e = {"imdb": "tt0903747", "kind": "series", "title": "Breaking Bad", "year": 2008, "next": {"season": 3, "episode": 5}}
    item = foryou_mod.video_item(e, "Seguir viendo")
    assert item["detail"] == "Sigue T3 E5"  # las filas de lo tuyo sí lo dicen
    tile = foryou_mod.series_only(item)
    assert tile["episode"] is None and tile["detail"] == "2008"
    assert all(k not in ("Sigue", "Episodio") for k, _ in tile["facts"]) and "T3 E5" not in json.dumps(tile, ensure_ascii=False)
    assert tile["action"] == "Ver la serie"
    movie = foryou_mod.video_item({"imdb": "tt1375666", "kind": "movie", "title": "El origen", "year": 2010}, "Para ti")
    assert foryou_mod.series_only(movie) is movie


def test_followed_series_lists_what_you_watched_with_its_bell_like_the_iphone(make_foryou, net):
    """Ajustes › Avisos › «Series que sigues» (PA1-A, 23 nov 2026): cada serie que viste en Trakt, lo último primero, con
    su campana; la que dejaste de seguir sale apagada."""
    net.on("POST", r"/users/hidden/", (201, {}))
    net.on("GET", r"/sync/watched/shows", (200, [
        {"last_watched_at": "2026-10-01T10:00:00.000Z", "show": {"title": "Vieja", "year": 2010, "ids": {"imdb": "tt1"}}},
        {"last_watched_at": "2026-11-20T10:00:00.000Z", "show": {"title": "Nueva", "year": 2024, "ids": {"imdb": "tt2"}}},
        {"last_watched_at": "2026-11-01T10:00:00.000Z", "show": {"title": "Sin IMDb", "ids": {}}}]))
    fy = make_foryou(linked=True)
    fy.set_following("tt1", False)
    assert fy.followed_series() == [{"id": "tt2", "title": "Nueva", "year": 2024, "following": True},
                                    {"id": "tt1", "title": "Vieja", "year": 2010, "following": False}]
    with pytest.raises(foryou_mod.trakt_api.TraktAuthError):
        make_foryou(trakt_keys=False).followed_series()  # sin Trakt, «Conectar Trakt»


def test_coming_list_brings_the_next_movie_premieres_as_cards(make_foryou, net):
    """EN5 «Llega pronto»: la lista `coming` (TMDB /movie/upcoming) trae los estrenos que aún no salen, con su día y su aviso."""
    fy = make_foryou(trakt_keys=False, tmdb_key="k")
    later = date.fromordinal(date.today().toordinal() + 5).isoformat()
    net.on("GET", r"/movie/upcoming", (200, {"results": [
        {"id": 7, "title": "Estreno", "release_date": later, "poster_path": "/p.jpg"},
        {"id": 8, "title": "Ya salió", "release_date": "2001-01-01", "poster_path": "/q.jpg"}]}))
    assert any(row["id"] == "coming" for row in fy.lists())
    items = fy.list_items("coming")
    assert [(i["key"], i["days"], i["reminded"]) for i in items] == [("coming:7", 5, False)]


def test_decide_quality_filters_like_the_iphone(make_foryou, monkeypatch):
    """Fernando, 3 dic 2026: «Decide por mí» de la TV suma Calificación (según IMDb, Trakt o TMDB: con que cumpla una basta),
    Letterboxd, «Fama» y Premios (varios, cualquiera de ellos), como el iPhone. Letterboxd deja fuera las series; sin datos,
    no pasa."""
    import orbital.foryou.home as home

    fy = make_foryou()
    pool = [{"meta_id": f"tt{i}", "kind": "movie" if i < 5 else "series", "title": str(i), "genres": ["drama"], "runtime": 90}
            for i in range(1, 7)]
    pool[3]["rating"] = 8.4  # tt4: Trakt 8.4 (IMDb 6.5)
    monkeypatch.setattr(fy, "_decide_pool", lambda *_, **__: pool)
    monkeypatch.setattr(fy, "watched_ids", lambda *_, **__: [])
    monkeypatch.setattr(type(fy.tmdb), "configured", property(lambda self: True))
    monkeypatch.setattr(fy, "_decide_details", lambda items: {i["meta_id"]: {"rating": 8.1 if i["meta_id"] in ("tt1", "tt5") else 6.5}
                                                              for i in items})
    monkeypatch.setattr(fy, "_decide_letterboxd", lambda imdb: {"tt1": 4.2, "tt2": 3.6}.get(imdb))
    monkeypatch.setattr(fy, "_decide_tmdb", lambda imdb, kind: {"tt3": (7.4, 900), "tt6": (8.2, 900)}.get(imdb, (None, None)))
    monkeypatch.setattr(home, "load_awards", lambda: [{"id": "oscar", "winners": [{"imdb": "tt2"}]},
                                                      {"id": "emmy", "winners": [{"imdb": "tt6"}]}])
    ids = lambda **kw: sorted(p["meta_id"] for p in fy.decide("any", **kw)["picks"])  # noqa: E731
    assert ids(rating=8.0) == ["tt1", "tt4", "tt5"]  # de entrada IMDb y Trakt: con una basta
    assert ids(rating=8.0, sources=frozenset({"imdb"})) == ["tt1", "tt5"]
    assert ids(rating=8.0, sources=frozenset({"tmdb"})) == ["tt6"]
    assert ids(letterboxd=3.5) == ["tt1", "tt2"]  # solo películas
    assert ids(fame="gems") == ["tt3", "tt6"]  # 7.2+ y 300–3000 votos (en series, 200)
    assert ids(fame="classics") == ["tt6"]  # serie: 7.5+ y 800 votos
    assert ids(awards=["oscar"]) == ["tt2"]
    assert ids(awards=["oscar", "emmy"]) == ["tt2", "tt6"]  # varios premios: cualquiera de ellos
    out = fy.decide("any", rating=8.0, awards=["emmy"], sources=frozenset({"tmdb", "nada"}))
    assert out["rating"] == 8.0 and out["awards"] == ["emmy"] and out["sources"] == ["tmdb"]


def test_decide_quality_answers_within_its_budget_and_keeps_checking(make_foryou, monkeypatch):
    """3 dic 2026: la primera búsqueda con Letterboxd tardaba ~40 s (cada página, hasta 15 s). Ahora se contesta al tope de
    tiempo con lo que ya se sabe, y al juntar suficientes ya no se espera a las demás."""
    import threading
    import time as clock

    from orbital import decide

    fy = make_foryou()
    pool = [{"meta_id": f"tt{i}", "kind": "movie", "title": str(i)} for i in range(1, 41)]
    release = threading.Event()

    def letterboxd(imdb):
        if int(imdb[2:]) % 2:  # la mitad se cuelga (como una página de Letterboxd que no contesta)
            release.wait(5)
        return 4.0

    monkeypatch.setattr(fy, "_decide_letterboxd", letterboxd)
    started = clock.monotonic()
    out = fy._decide_quality(pool, set(), None, rating=None, letterboxd=3.5, fame=None, budget=0.5)
    took = clock.monotonic() - started
    release.set()
    assert took < 1.5, took
    assert out and all(int(i["meta_id"][2:]) % 2 == 0 for i in out)  # las que ya se sabían
    monkeypatch.setattr(fy, "_decide_letterboxd", lambda imdb: 4.0)
    assert len(fy._decide_quality(pool, set(), None, rating=None, letterboxd=3.5, fame=None)) == decide.QUALITY_ENOUGH


def test_decide_warm_runs_once_at_a_time(make_foryou, monkeypatch):
    """Al elegir Letterboxd en «Filtros» se empieza a pedir en segundo plano; un segundo pedido mientras corre no abre otro."""
    import threading

    fy = make_foryou()
    gate, seen = threading.Event(), []
    monkeypatch.setattr(fy, "_decide_pool", lambda *_, **__: [{"meta_id": "tt1", "kind": "movie"}])
    monkeypatch.setattr(fy, "watched_ids", lambda *_, **__: [])
    monkeypatch.setattr(fy, "_decide_letterboxd", lambda imdb: (seen.append(imdb), gate.wait(2)))
    assert fy.decide_warm() is False  # nada que calentar
    assert fy.decide_warm(letterboxd=True) is True
    assert fy.decide_warm(letterboxd=True) is False
    gate.set()
    for _ in range(100):
        if not fy._decide_warming:
            break
        threading.Event().wait(0.02)
    assert seen == ["tt1"] and fy._decide_warming is False


def test_decide_endpoint_reads_only_the_iphone_steps():
    from orbital import decide

    assert decide.step("7", decide.RATING_STEPS) == 7.0 and decide.step("5", decide.RATING_STEPS) is None
    assert decide.step("3.5", decide.LETTERBOXD_STEPS) == 3.5 and decide.step("x", decide.LETTERBOXD_STEPS) is None
    assert decide.sources("tmdb,imdb,otra") == {"tmdb", "imdb"} and decide.sources("") == {"imdb", "trakt"}
    assert decide.fame_matches("niche", 6.6, 40, series=True) and not decide.fame_matches("niche", 6.6, 40, series=False)
    assert decide.fame_matches("blockbusters", 5.0, 3000, series=False) and not decide.fame_matches("gems", None, None, False)


def test_decide_pool_is_kept_and_served_at_once(make_foryou, monkeypatch):
    """«Decide por mí» recién abierto (4 dic 2026: ~11 s): las sugerencias se guardan juntas y, guardadas, salen al instante
    aunque hayan vencido (se renuevan detrás); lo que dijiste «No me interesa» no sale."""
    fy = make_foryou()
    calls = []
    monkeypatch.setattr(fy, "mosaic", lambda: [{"key": "video:tt1", "meta_id": "tt1"}, {"key": "game:x"}])
    monkeypatch.setattr(fy, "list_items", lambda list_id, kind=None: calls.append(list_id) or [{"key": f"video:{list_id}", "meta_id": list_id}])
    first = fy._decide_pool()
    assert [i["meta_id"] for i in first] == ["tt1", "recs", "watchlist", "trend"]  # en orden; el juego sin ficha no entra
    assert fy.cache.peek("decide:pool") == first
    monkeypatch.setattr(fy, "list_items", lambda *a, **k: pytest.fail("guardada: no se vuelve a pedir"))
    fy.services.state.dismiss("video:recs")
    assert [i["meta_id"] for i in fy._decide_pool()] == ["tt1", "watchlist", "trend"]


def test_decide_pool_answers_with_what_arrived_within_its_budget(make_foryou, monkeypatch):
    """Sin nada guardado, una fuente lenta no detiene a las demás: a los `budget` s se contesta con lo que llegó, y la
    reserva completa se guarda cuando llega la lenta."""
    import threading

    fy = make_foryou()
    gate = threading.Event()
    monkeypatch.setattr(fy, "mosaic", lambda: [{"key": "video:tt1", "meta_id": "tt1"}])

    def items(list_id, kind=None):
        if list_id == "trend":
            gate.wait(5)
        return [{"key": f"video:{list_id}", "meta_id": list_id}]
    monkeypatch.setattr(fy, "list_items", items)
    started = time.monotonic()
    assert [i["meta_id"] for i in fy._decide_pool(budget=0.3)] == ["tt1", "recs", "watchlist"]
    assert time.monotonic() - started < 2 and fy.cache.peek("decide:pool") is None
    gate.set()
    for _ in range(200):
        if fy.cache.peek("decide:pool") is not None:
            break
        time.sleep(0.02)
    assert [i["meta_id"] for i in fy.cache.peek("decide:pool")] == ["tt1", "recs", "watchlist", "trend"]


def test_warm_prepares_decide_only_without_a_game(make_foryou, monkeypatch):
    """Al arrancar, la reserva de «Decide por mí» se prepara una sola vez, y no si hay un juego abierto."""
    import threading

    from orbital.foryou import home

    monkeypatch.setattr(home, "DECIDE_WARM_DELAY", 0)
    monkeypatch.setattr(home, "PREFETCH_DELAY", 0)
    for busy, expected in ((lambda: True, []), (lambda: False, ["pool"])):
        fy = make_foryou()
        done, asked = threading.Event(), []
        monkeypatch.setattr(fy, "mosaic", list)
        monkeypatch.setattr(fy, "_decide_pool", lambda *a, asked=asked, **k: asked.append("pool"))
        monkeypatch.setattr(fy, "prefetch_art", lambda items, done=done: done.set())
        fy.warm(busy=busy)
        assert done.wait(5)
        assert asked == expected


def test_explore_entries_never_repeat_a_movie(make_foryou, monkeypatch):
    """OE-A (8 dic 2026): en Colecciones, la TV arma las entradas de arriba abajo (Temporada, Para hoy, Descubre) con unas 6
    sin ver cada una, y ninguna película sale en dos entradas; Colecciones (con su avance) va al final."""
    from orbital import foryou as foryou_mod
    from orbital.foryou import entries as entries_api

    monkeypatch.setattr(foryou_mod, "load_awards", list)
    fy = make_foryou(linked=True)
    monkeypatch.setattr(fy, "watched_ids", lambda *_, **__: ["tt3"])
    lists = {"afi-100": [f"tt{n}" for n in range(1, 13)], "tspdt-1000": [f"tt{n}" for n in range(1, 4)] + [f"tt{n}" for n in range(20, 26)]}
    monkeypatch.setattr(fy, "_canon", lambda cid: [{"imdb": i, "kind": "movie", "title": i} for i in lists.get(cid, [])])
    monkeypatch.setattr(fy, "_weekly", lambda: [{"id": k, "eyebrow": "x", "title": k} for k in lists])
    monkeypatch.setattr(fy, "_today_recipes", list)
    monkeypatch.setattr(fy, "_table_lists", list)
    monkeypatch.setattr(entries_api, "moment", lambda *_, **__: {"id": "x", "heading": "M", "eyebrow": "E", "titles": [["tt1", "A", 1], ["tt30", "B", 2]]})
    got = [c for c in fy.collections() if c.get("picks")]
    flat = [p["meta_id"] for c in got for p in c["picks"]]
    assert len(flat) == len(set(flat)) and "tt3" not in flat
    assert [c["section"] for c in got] == ["discover", "discover", "moment"]
    assert all(len(c["picks"]) <= 6 for c in got) and all(c["seen"] is None for c in got)
    assert "tt30" in [p["meta_id"] for p in got[-1]["picks"]]  # el momento elige de lo que nadie enseñó arriba


def test_explore_season_falls_to_the_next_when_the_turns_one_is_empty(make_foryou, monkeypatch):
    """Regla de Temporada (Fer, 8 dic 2026: en diciembre no salía ninguna de Navidad): sale una por turno, pero la primera
    que trae algo sin ver. Si la del turno llegó vacía o ya la viste toda, entra la siguiente; nunca queda sin ninguna
    mientras alguna traiga algo. La misma regla en el iPhone (`RepisaModel.exploreEntries`)."""
    from orbital import foryou as foryou_mod
    from orbital.foryou import entries as entries_api
    from orbital.foryou import rotation, weekly

    monkeypatch.setattr(foryou_mod, "load_awards", list)
    fy = make_foryou(linked=True)
    season = [{"id": k, "title": k, "from": "12-01", "to": "01-06"} for k in ("simpsons-navidad", "navidad-100", "temporada-navidad")]
    turn = weekly.turn_now()
    first = rotation.rank_season([e["id"] for e in season], turn["number"], turn["start"], turn["previous_start"], fy._list_records())[0]
    lists = {"simpsons-navidad": ["tt1", "tt2"], "navidad-100": ["tt3", "tt4"], "temporada-navidad": ["tt5", "tt6"]}
    watched = lists[first]  # la del turno: ya la viste toda
    monkeypatch.setattr(fy, "watched_ids", lambda *_, **__: watched)
    monkeypatch.setattr(fy, "_canon", lambda cid: [{"imdb": i, "kind": "movie", "title": i} for i in lists.get(cid, [])])
    monkeypatch.setattr(fy, "_weekly", lambda: season)
    monkeypatch.setattr(fy, "_today_recipes", list)
    monkeypatch.setattr(fy, "_table_lists", list)
    monkeypatch.setattr(entries_api, "moment", lambda *_, **__: None)
    got = [c for c in fy.collections() if c.get("section") == "season"]
    assert len(got) == 1 and got[0]["id"] != f"canon:{first}"
    lists = {first: lists[first]}  # solo la del turno trae algo, y ya la viste: no sale ninguna
    assert [c for c in fy.collections() if c.get("section") == "season"] == []


def test_explore_discover_and_today_fill_their_places_when_one_comes_back_empty(make_foryou, monkeypatch):
    """La misma regla en Descubre y en «Para hoy»: se recorre el orden del motor hasta juntar las que tocan con algo sin ver.
    Antes, una lista que no cargó (sin Trakt, sin red) o una receta vacía dejaba su lugar sin nadie."""
    from orbital import foryou as foryou_mod
    from orbital.foryou import entries as entries_api

    monkeypatch.setattr(foryou_mod, "load_awards", list)
    fy = make_foryou(linked=True)
    monkeypatch.setattr(fy, "watched_ids", lambda *_, **__: [])
    wheel = [{"id": f"lista-{n}", "title": str(n)} for n in range(5)]
    moods = [{"id": f"hoy-animo-{n}", "title": str(n), "filter": {}} for n in range(4)]
    full = {e["id"]: [f"tt{n}{k}" for k in range(3)] for n, e in enumerate([*wheel, *moods])}
    for empty in ("lista-0", "lista-1", "lista-2", "hoy-animo-0", "hoy-animo-1"):  # tres de la rueda y dos recetas, vacías
        full[empty] = []
    monkeypatch.setattr(fy, "_canon", lambda cid: [{"imdb": i, "kind": "movie", "title": i} for i in full.get(cid, [])])
    monkeypatch.setattr(fy, "_weekly", lambda: wheel)
    monkeypatch.setattr(fy, "_today_recipes", lambda: moods)
    monkeypatch.setattr(fy, "_table_lists", list)
    monkeypatch.setattr(entries_api, "moment", lambda *_, **__: None)
    got = [c for c in fy.collections() if c.get("picks")]
    assert [c["section"] for c in got] == ["today", "today", "discover", "discover"]
    assert {c["id"] for c in got} == {"canon:hoy-animo-2", "canon:hoy-animo-3", "canon:lista-3", "canon:lista-4"}

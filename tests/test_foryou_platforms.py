"""Tus plataformas (FR-5 A, Fernando, 6 dic 2026): se marcan en Ajustes › Cuentas (y desde el iPhone por el túnel), y Para ti
baja lo que se sabe que solo está en otras. Lo compartido con el iPhone está en tests/fixtures/motor/plataformas.json
(test_motor_fixtures.py), y lo de la banda y «Decide por mí» en plataformas-banda.json; aquí, lo de la TV: el ajuste, la API,
«Nuevo en tus plataformas», el mosaico armado y de dónde sale lo de fuera para la banda y Decide."""

from __future__ import annotations

from fastapi.testclient import TestClient
from test_foryou import make_foryou  # noqa: F401  (fixture)
from test_motor import batch

from orbital.foryou import home, motor
from orbital.server import create_app


def fresh(n: int, brand: str) -> dict:
    return {"key": f"video:tt{9000 + n}", "meta_id": f"tt{9000 + n}", "kind": "movie", "title": f"Nueva {n}", "brand": brand}


def test_nothing_marked_is_how_it_was(make_foryou):  # noqa: F811
    fy = make_foryou(trakt_keys=False)
    assert fy.my_platforms() == [] and fy.fresh_brands() == ["netflix", "disney", "hbo", "paramount"]  # Paramount+ como el iPhone
    assert [c["brand"] for c in fy.platform_choices()][:4] == ["netflix", "disney", "hbo", "prime"]
    assert all(c["logo"].startswith("https://images.justwatch.com/") for c in fy.platform_choices())


def test_marking_keeps_the_order_and_refuses_what_it_does_not_know(make_foryou, library):  # noqa: F811
    fy = make_foryou(trakt_keys=False)
    events = []
    fy.publish = events.append
    saved = fy.set_my_platforms(["hbo", "netflix", "hbo"])
    assert saved["platforms"] == ["netflix", "hbo"] and saved["fresh"] == ["netflix", "hbo"]
    assert library.state.settings()["platforms"] == ["netflix", "hbo"]
    assert events == [{"type": "foryou-changed"}]  # Para ti se vuelve a acomodar en la TV
    for bad in (["mubi"], "netflix", [1]):
        try:
            fy.set_my_platforms(bad)
            raise AssertionError(bad)
        except ValueError:
            pass
    assert fy.my_platforms() == ["netflix", "hbo"]
    fy.set_my_platforms([])
    assert "platforms" not in library.state.settings()  # ninguna: como si nunca hubieras dicho


def test_new_on_your_platforms_is_only_yours_without_asking_again(make_foryou):  # noqa: F811
    fy = make_foryou(trakt_keys=False)
    cached = [fresh(0, "netflix"), fresh(1, "disney"), fresh(2, "hbo"), fresh(3, "netflix")]
    fy.cache.put("tmdb:fresh:movie", cached)
    assert [i["meta_id"] for i in fy.list_items("fresh", "movie")] == ["tt9000", "tt9001", "tt9002", "tt9003"]
    fy.set_my_platforms(["disney"])
    assert [i["meta_id"] for i in fy.list_items("fresh", "movie")] == ["tt9001"]  # lo guardado, sin pedir nada
    assert {i["meta_id"] for i in fy._discovery()} == {"tt9001"}  # el descubrimiento también
    fy.set_my_platforms(["prime"])  # Prime Video todavía no trae «Nuevo en…»: la fila no sale
    assert fy.fresh_brands() == [] and fy.list_items("fresh", "movie") == []


def test_the_mosaic_lowers_what_is_only_elsewhere_and_never_what_is_yours(make_foryou):  # noqa: F811
    fy = make_foryou(trakt_keys=False)
    watchlist = batch("watchlist", 1000, 30, False)
    watchlist["items"].insert(0, {"key": "video:tt3000", "meta_id": "tt3000", "kind": "movie", "title": "N.º 1 de Netflix"})
    fy.cache.put(home.MOSAIC_KEY, {"batches": [watchlist, batch("chart:netflix", 3000, 16, True), batch("jw:disney", 4000, 16, True)],
                                   "games": []})
    before = [i["meta_id"] for i in fy.mosaic()]
    fy.set_my_platforms(["disney"])
    after = [i["meta_id"] for i in fy.mosaic()]
    netflix = lambda ids: [n for n, i in enumerate(ids) if 3000 < int(i[2:]) < 3100]  # noqa: E731
    disney = lambda ids: [n for n, i in enumerate(ids) if int(i[2:]) >= 4000]  # noqa: E731
    assert len(netflix(after)) < len(netflix(before)) and netflix(after), "baja sin desaparecer"
    assert len(disney(after)) > len(disney(before))
    assert "tt3000" in before and after.index("tt3000") <= before.index("tt3000")  # en tu watchlist: lo tuyo nunca baja
    assert len(after) == len(before)


def test_the_api_reads_and_changes_them_and_settings_say_them(library, make_foryou):  # noqa: F811
    make_foryou(trakt_keys=False)
    with TestClient(create_app(library.config, library), base_url="http://127.0.0.1:8710", client=("127.0.0.1", 5000)) as c:
        assert c.get("/api/foryou/platforms").json()["platforms"] == []
        assert c.put("/api/foryou/platforms", json={"platforms": ["appletv", "netflix"]}).json()["platforms"] == ["netflix", "appletv"]
        assert c.get("/api/settings").json()["platforms"] == ["netflix", "appletv"]  # Ajustes › Cuentas lo enseña
        assert c.put("/api/foryou/platforms", json={"platforms": ["vix"]}).status_code == 422
        assert c.get("/api/foryou/platforms").json()["platforms"] == ["netflix", "appletv"]  # lo de antes sigue


def _lists(fy) -> None:
    watchlist = batch("watchlist", 1000, 6, False)
    watchlist["items"].insert(0, {"key": "video:tt3000", "meta_id": "tt3000", "kind": "movie", "title": "N.º 1 de Netflix"})
    fy.cache.put(home.MOSAIC_KEY, {"batches": [watchlist, batch("chart:netflix", 3000, 6, True), batch("jw:disney", 4000, 6, True),
                                               batch("hbo", 5000, 4, True)], "games": []})


def test_the_band_and_decide_know_what_is_outside_from_the_lists_already_there(make_foryou):  # noqa: F811
    """FR-5 A en la banda y en Decide (`platforms_away`, como `ParaTiModel.platformsAway`): de las listas que ya juntó Para ti
    (sin red); lo popular de una plataforma en TMDB es de esa plataforma; lo de tu watchlist nunca es de fuera."""
    fy = make_foryou(trakt_keys=False)
    _lists(fy)
    assert fy.platforms_away() == set()  # sin plataformas: nada
    fy.set_my_platforms(["disney"])
    away = fy.platforms_away()
    assert away == {f"tt{n}" for n in (*range(3001, 3006), *range(5000, 5004))}  # Netflix y HBO, menos tt3000 (tu watchlist)
    fy.set_my_platforms(["netflix", "hbo"])
    assert fy.platforms_away() == {f"tt{n}" for n in range(4000, 4006)}


def test_decide_lowers_what_is_outside_on_every_shuffle(make_foryou, monkeypatch):  # noqa: F811
    """FR-5 A en «Decide por mí» (como el iPhone): cada revuelto (al abrir, «Otras tres» y al cambiar un filtro) pasa por
    `platforms_first`: lo de fuera casi nunca abre; sin plataformas, el revuelto de siempre."""
    fy = make_foryou(trakt_keys=False)
    _lists(fy)
    pool = [{**i, "runtime": 90, "genres": ["drama"]} for b in fy.cache.peek(home.MOSAIC_KEY)["batches"] if b["top"] for i in b["items"]]
    monkeypatch.setattr(fy, "_decide_pool", lambda *_, **__: pool)
    monkeypatch.setattr(fy, "watched_ids", lambda *_, **__: [])
    monkeypatch.setattr(fy, "_decide_details", lambda items: {})
    first = lambda: [fy.decide("any")["picks"][0]["meta_id"] for _ in range(60)]  # noqa: E731
    without = first()
    fy.set_my_platforms(["disney"])
    away = fy.platforms_away()
    with_disney = first()
    assert not set(with_disney) & away  # 6 de Disney+ y tt3000 (tu watchlist): siempre alcanza para la primera
    assert set(without) & away  # antes, lo de fuera también abría
    picks = [p["meta_id"] for _ in range(30) for p in fy.decide("any")["picks"]]
    assert sum(1 for i in picks if i in away) <= len(picks) // 3  # a lo más una de cada tres
    assert motor.platforms_first(pool, set()) is pool

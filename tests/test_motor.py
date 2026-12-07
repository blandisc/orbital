"""El motor fresco (Fernando, 6 dic 2026): las impresiones (F0) y los arreglos rápidos (F1) sobre Para ti. La batería
compartida con el iPhone vive aparte (test_motor_fixtures.py); aquí, lo que es solo de la TV: el archivo, la API y el mosaico."""

from __future__ import annotations

import json

from fastapi.testclient import TestClient
from test_foryou import make_foryou  # noqa: F401  (fixture)

from orbital.foryou import home, motor
from orbital.foryou.impressions import MAX_IDS, Impressions, metrics
from orbital.server import create_app

T0 = 1_765_000_000.0  # un viernes de diciembre de 2026, en la tarde de México
MX = -6 * 3600.0


def clock(t):
    box = {"t": t}
    return box, lambda: box["t"]


# ---------------------------------------------------------------- las impresiones (F0)
def test_impressions_remember_what_was_shown_and_what_opened_each_entry(tmp_path):
    box, now = clock(T0)
    imp = Impressions(tmp_path / "impresiones.json", clock=now, utc_offset=lambda t: MX)
    assert imp.note({"mosaic": ["video:tt1", "tt2", "game:hades", "tt2"]}, {"mosaic": ["tt1", "tt2"]}, ["tt2"]) == 2
    imp.note({"mosaic": ["tt3"]}, {"mosaic": ["tt3"]})  # con lo que abrió: solo la primera del día
    imp.save()
    data = json.loads((tmp_path / "impresiones.json").read_text(encoding="utf-8"))
    assert set(data["ids"]) == {"tt1", "tt2"} | {"tt3"}
    assert data["ids"]["tt2"][2:4] == [1, 1]  # una vez mostrada, una vez abierta
    today = str(motor.day_number(T0, MX))
    assert data["opens"] == {"mosaic": {today: ["tt1", "tt2"]}}


def test_impressions_keep_the_last_time_before_this_turn_so_nothing_moves_mid_turn():
    box, now = clock(T0)
    imp = Impressions(clock=now, utc_offset=lambda t: MX)
    imp.note({"band": ["tt1"]})
    start = motor.turn_of(T0, MX)["start"]
    assert imp.fatigue(start) == {}  # mostrada en este turno: todavía no cansa
    box["t"] = T0 + 9 * 3600  # otro turno
    imp.note({"band": ["tt1"]})
    later = motor.turn_of(box["t"], MX)["start"]
    assert later > start and imp.fatigue(later) == {"tt1": 2}  # la vez del turno anterior sí cuenta, aunque hoy se volvió a ver


def test_impressions_have_a_ceiling_and_forget_after_thirty_days():
    box, now = clock(T0)
    imp = Impressions(clock=now, utc_offset=lambda t: MX)
    imp.note({"mosaic": [f"tt{n}" for n in range(150)]})
    box["t"] = T0 + 31 * 86400
    imp.note({"mosaic": ["tt999"]})
    assert set(imp.ids) == {"tt999"}
    for n in range(0, MAX_IDS + 100, 200):
        imp.note({"mosaic": [f"tt{n + k}" for k in range(200)]})
    assert len(imp.ids) == MAX_IDS


def test_metrics_measure_repeat_coverage_and_the_popular_share():
    today = motor.day_number(T0, MX)
    data = {"ids": {"tt1": [T0, T0, 1, 0, 0], "tt2": [T0, T0, 1, 0, 0], "tt3": [T0 - 9 * 86400] * 2 + [1, 0, 0]},
            "opens": {"mosaic": {str(today): ["tt1", "tt2"], str(today - 1): ["tt2", "tt4"]}}}
    found = metrics(data, T0, MX, pool={"tt1", "tt2", "tt3", "tt4"}, popular={"tt2"})
    assert found["repeat"]["mosaic"] == round(1 / 3, 3)  # {tt2} de {tt1, tt2, tt4}
    assert found["repeat"]["band"] is None
    assert found["coverage_7d"] == .5 and found["popular_share_7d"] == .5 and found["shown_7d"] == 2


def test_the_api_takes_what_the_interface_gathered_and_relevance_reports_it(library, make_foryou):  # noqa: F811
    fy = make_foryou(trakt_keys=False)
    with TestClient(create_app(library.config, library), base_url="http://127.0.0.1:8710", client=("127.0.0.1", 5000)) as c:
        res = c.post("/api/foryou/impressions", json={"shown": {"mosaic": ["tt1", "tt2"], "band": ["tt3"]},
                                                      "opens": {"mosaic": ["tt1"]}, "opened": ["tt2"]})
        assert res.json() == {"noted": 3}
        found = c.get("/api/foryou/relevance").json()["motor"]
        assert set(found) >= {"repeat", "coverage_7d", "popular_share_7d", "turn"}
        assert found["turn"]["slot"] in ("mañana", "tarde", "noche")
    assert set(fy.impressions.ids) == {"tt1", "tt2", "tt3"}
    assert "impresiones" not in json.dumps(library.state.settings())  # nunca en state.json


# ---------------------------------------------------------------- el mosaico (F1)
def batch(source, start, count, top):
    return {"source": source, "top": top, "items": [{"key": f"video:tt{start + n}", "meta_id": f"tt{start + n}", "kind": "movie",
                                                     "title": f"{source} {n}"} for n in range(count)]}


def test_the_mosaic_drops_what_you_watched_and_keeps_tops_to_thirty_percent(make_foryou, monkeypatch):  # noqa: F811
    """FR-6 A y FR-4 A: con el mosaico real de Fernando (59 % Tops el 6 dic), sin lo visto y Tops a lo más el 30 %."""
    fy = make_foryou(trakt_keys=False)
    raw = {"batches": [batch("recs", 1000, 30, False), batch("watchlist", 2000, 20, False), batch("chart:netflix", 3000, 10, True),
                       *[batch(f"jw:{b}", 4000 + 100 * n, 10, True) for n, b in enumerate(("hbo", "disney", "prime", "appletv"))]],
           "games": [], "watched": ["tt1000", "tt3001"]}
    fy.cache.put(home.MOSAIC_KEY, raw)
    fy.cache.put("trakt:watched", ["tt2000"])
    items = fy.mosaic()
    ids = [i["meta_id"] for i in items]
    assert not {"tt1000", "tt3001", "tt2000"} & set(ids)
    tops = sum(1 for i in ids if int(i[2:]) >= 3000)
    assert tops <= .3 * len(ids) + 1 and len(ids) >= 40


def test_the_mosaic_renews_by_turn_and_what_was_shown_steps_back(make_foryou):  # noqa: F811
    fy = make_foryou(trakt_keys=False)
    fy.cache.put(home.MOSAIC_KEY, {"batches": [batch("recs", 1000, 32, False), batch("chart:netflix", 3000, 10, True)], "games": []})
    box, now = clock(T0)
    fy.impressions = Impressions(clock=now, utc_offset=lambda t: MX)
    first = [i["meta_id"] for i in fy.mosaic()]
    assert [i["meta_id"] for i in fy.mosaic()] == first  # el mismo turno, el mismo mosaico
    fy.impressions.note({"mosaic": first[:12]})
    assert [i["meta_id"] for i in fy.mosaic()] == first  # lo mostrado en este turno no lo reacomoda
    box["t"] = T0 + 9 * 3600
    second = [i["meta_id"] for i in fy.mosaic()]
    assert not set(second[:12]) & set(first[:12])  # el turno siguiente abre con otras


def test_discovery_comes_only_from_what_is_already_cached(make_foryou):  # noqa: F811
    """FR-2 A: lo nuevo sale de «Nuevo en tus plataformas», la crítica y las joyas ocultas que ya están en caché (sin red)."""
    fy = make_foryou(trakt_keys=False)
    fresh = [{"key": f"video:tt{9000 + n}", "meta_id": f"tt{9000 + n}", "kind": "movie", "title": f"Nueva {n}"} for n in range(4)]
    fy.cache.put("tmdb:fresh:movie", fresh)
    fy.cache.put(home.DECIDE_POOL_KEY, [{"key": "video:tt8000", "meta_id": "tt8000", "kind": "movie", "title": "Joya"},
                                         {"key": "video:tt8001", "meta_id": "tt8001", "kind": "movie", "title": "Famosa"}])
    fy.cache.put("decide:fame:tt8000", {"average": 7.8, "votes": 900})
    fy.cache.put("decide:fame:tt8001", {"average": 7.8, "votes": 90000})
    found = {i["meta_id"]: i.get("why") for i in fy._discovery()}
    assert set(found) == {"tt9000", "tt9001", "tt9002", "tt9003", "tt8000"} and found["tt8000"] == "Joya oculta"
    fy.cache.put(home.MOSAIC_KEY, {"batches": [batch("recs", 1000, 30, False)], "games": []})
    ids = [i["meta_id"] for i in fy.mosaic()]
    assert sum(1 for i in ids[4::5] if i in found) >= 3  # uno de cada cinco lugares

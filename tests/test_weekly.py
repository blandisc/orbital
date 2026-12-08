"""«Esta semana» en la TV (orbital/foryou/weekly.py): la misma tabla y la misma rueda que el iPhone (ExploreListsTests)."""

from __future__ import annotations

from datetime import date

from orbital.foryou import weekly


def test_la_tabla_del_repositorio_se_lee():
    table = weekly.local_table()
    assert table.get("rotate", 0) > 0
    ids = [e["id"] for e in table["lists"]]
    assert len(ids) == len(set(ids))


def test_las_de_temporada_salen_en_su_temporada_y_primero():
    table = weekly.local_table()
    october = [e["id"] for e in weekly.this_week(table, date(2026, 10, 15))]
    assert october[0] in ("simpsons-halloween", "terror-letterboxd", "temporada-terror")  # NS-A: una por turno, primero
    assert "simpsons-navidad" not in october
    # NS-A (8 dic 2026): ninguna es fija; en diciembre rotan Navidad en Springfield, Las 100 de Navidad y la que se arma sola.
    seen, before = set(), None
    for n in range(62000, 62012):
        turn = {"number": n, "start": n * 28800.0, "previous_start": n * 28800.0 - 28800}
        first = weekly.this_week(table, date(2026, 12, 8), turn)[0]["id"]
        assert first != before
        seen.add(first)
        before = first
    assert seen == {"simpsons-navidad", "navidad-100", "temporada-navidad"}
    assert "simpsons-navidad" in [e["id"] for e in weekly.this_week(table, date(2027, 1, 3))]  # cruza el año
    assert not any(weekly.dated(e) for e in weekly.this_week(table, date(2026, 11, 23)))


def test_las_demas_rotan_por_turno_con_el_motor():
    # LR-A (7 dic 2026): 2 por turno con rotation.pick_lists, la misma cuenta que el iPhone (tests/fixtures/motor/descubre.json).
    table = {"rotate": 2, "lists": [{"id": f"l{n}"} for n in range(8)]}
    seen = set()
    for n in range(62000, 62012):
        turn = {"number": n, "start": n * 28800.0, "previous_start": n * 28800.0 - 28800}
        now = [e["id"] for e in weekly.this_week(table, date(2026, 11, 23), turn)]
        before = [e["id"] for e in weekly.this_week(table, date(2026, 11, 23), {**turn, "number": n - 1})]
        assert len(now) == 2 and not set(now) & set(before)
        seen |= set(now)
    assert seen == {f"l{n}" for n in range(8)}


def test_ln_a_el_porque_que_es_y_la_fuente():
    sight = {"id": "sight-sound", "eyebrow": "Las que nunca fallan", "title": "Las mejores de la historia",
             "source": "Sight & Sound, 1639 críticos", "about": "x"}
    assert weekly.words(sight) == {"eyebrow": "Las que nunca fallan", "title": "Las mejores de la historia",
                                   "source": "Sight & Sound, 1639 críticos"}
    assert [e["id"] for e in weekly.everything(weekly.local_table())][:2] == ["sight-sound", "sight-sound-directores"]


def test_los_capitulos_salen_y_abren_su_serie_en_ese_capitulo():
    entry = {"items": [{"id": "tt0096697:7:11", "kind": "episode", "title": "El bebé de mamá", "year": 1995},
                       {"id": "tt0099785", "kind": "movie", "title": "Mi pobre angelito", "year": 1990}]}
    items = weekly.written(entry)
    assert [(e["imdb"], e["kind"]) for e in items] == [("tt0096697:7:11", "episode"), ("tt0099785", "movie")]
    assert weekly.episode("tt0096697:7:11") == ("tt0096697", 7, 11)
    assert weekly.episode("tt0099785") is None


def test_la_tabla_tiene_icono_en_cada_lista_y_la_afi_en_orden():
    table = weekly.local_table()
    assert all(e.get("art") for e in table["lists"])
    afi = next(e for e in table["lists"] if e["id"] == "afi-100")["items"]
    assert (afi[0]["title"], afi[-1]["title"], len(afi)) == ("Citizen Kane", "Ben-Hur", 100)


def test_cada_lista_lleva_su_icono_como_en_el_iphone():
    # La de la tabla y, sin ella, la misma cuenta que DS.Collections.art del iPhone (siempre la misma para la misma lista).
    assert weekly.art({"id": "afi-100", "art": "accion"}) == "accion"
    assert weekly.art({"id": "x", "art": "no-existe"}) in weekly.ART_SLUGS
    assert weekly.art({"id": "nueva"}) == weekly.art({"id": "nueva"})
    n = 0
    for ch in "nueva":
        n = (n * 31 + ord(ch)) & 0xFFFF
    assert weekly.art({"id": "nueva"}) == weekly.ART_SLUGS[n % 19]
    assert all(weekly.art(e) == e["art"] for e in weekly.local_table()["lists"])

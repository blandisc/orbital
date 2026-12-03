"""La ficha de los juegos sigue el idioma de las fichas (Fernando, 3 dic 2026: «si elijo inglés, la ficha de los juegos en
inglés; si elijo español, en español»).

Antes la tienda de Steam se pedía siempre con `l=spanish` y Wikipedia siempre en es.wikipedia, aunque eligieras inglés en
Ajustes › Idiomas. Regla: todo texto de una ficha sigue el idioma de fichas (`title_language`), también el de un juego;
ninguna fuente lo fija, y lo que falta en ese idioma sale en el otro mientras llega.
"""

from __future__ import annotations

import json
import re
from pathlib import Path

from orbital.library import localize, steam_store, wiki_games
from orbital.library.models import LibraryItem

real_fetch = steam_store.fetch  # la de verdad (conftest la cambia en cada prueba por una que no sale a internet)

ROOT = Path(__file__).resolve().parents[1]

ES = {"description": "Forja tu propio camino.", "year": "2017", "genres": ["Acción", "Aventura"], "developer": "Team Cherry",
      "controller": "full"}
EN = {"description": "Forge your own path.", "year": "2017", "genres": ["Action", "Adventure"], "developer": "Team Cherry",
      "controller": "full"}


# --- La regla: ninguna fuente de la ficha de un juego fija el idioma ------------------------------------------------------


def test_ninguna_fuente_de_juegos_fija_el_idioma():
    """Si alguien vuelve a escribir «l=spanish», «es.wikipedia» o «language=es» a mano en una fuente de la ficha de un juego,
    esta prueba falla: el idioma sale de `localize.facts_language` (el de Ajustes › Idiomas)."""
    fixed = re.compile(r"[?&]l=(spanish|english)|\b(es|en)\.wikipedia\.org|language=(es|en)\b|languages=(es|en)\||"
                       r"\.get\(\"(es|en)wiki\"\)")
    for source in ("orbital/library/steam_store.py", "orbital/library/wiki_games.py"):
        text = (ROOT / source).read_text(encoding="utf-8")
        assert not fixed.search(text), f"{source} fija el idioma: {fixed.search(text).group(0)}"
    # La TV toma el idioma de los juegos del mismo lugar que las películas y series.
    facts = (ROOT / "orbital/catalog/facts.py").read_text(encoding="utf-8")
    assert "localize.facts_language(self.watch.title_language())" in facts


def test_el_idioma_de_las_fichas_de_juegos():
    assert [localize.facts_language(x) for x in ("en", "en-US", "EN", "es", "es-MX", "", None, "pt")] == \
        ["en", "en", "en", "es", "es", "es", "es", "es"]
    assert localize.other_facts_language("en") == "es" and localize.other_facts_language("es") == "en"


# --- Tienda de Steam -----------------------------------------------------------------------------------------------------


def test_la_tienda_se_pide_en_el_idioma_de_las_fichas(monkeypatch):
    asked: list[str] = []

    def fake(url, timeout=10):
        asked.append(url)
        return 200, {"1": {"success": True, "data": {"short_description": "x", "type": "game", "name": "A"}}}

    monkeypatch.setattr(steam_store, "http_json", fake)
    real_fetch(1, "en")
    real_fetch(1, "es")
    real_fetch(1)  # sin decir: español, como siempre
    assert [u.split("&l=")[1] for u in asked] == ["english", "spanish", "spanish"]


def test_la_tienda_guarda_cada_idioma_sin_perder_lo_de_antes(tmp_path):
    path = tmp_path / "steam-store.json"
    # Lo guardado hasta hoy (español, en la raíz de cada juego) sigue sirviendo.
    path.write_text(json.dumps({"367520": {"info": {**ES, "_name": "Hollow Knight", "_type": "game"}, "at": 1000.0}}), encoding="utf-8")
    asked: list[tuple[int, str]] = []
    store = steam_store.SteamStore(path, fetch_fn=lambda a, lang: asked.append((a, lang)) or {"description": EN["description"],
                                                                                           "genres": EN["genres"], "controller": "full"},
                                   clock=lambda: 2000.0, sleep=lambda s: None)
    assert store.cached(367520) == ES and store.cached(367520, "es") == ES
    # En inglés, mientras llega: lo de español (nunca vacía).
    assert store.cached(367520, "en") == ES
    assert store.warm([367520], "es") == 0 and asked == []  # el español ya está
    assert store.warm([367520], "en") == 1 and asked == [(367520, "en")]
    assert store.cached(367520, "en") == {**ES, "description": EN["description"], "genres": EN["genres"]}  # el estudio y el año, del otro
    assert store.cached(367520, "es") == ES
    assert store.game_name(367520) == "Hollow Knight"
    saved = json.loads(path.read_text(encoding="utf-8"))["367520"]
    assert saved["info"]["description"] == ES["description"] and saved["en"]["info"]["description"] == EN["description"]
    # Ya guardado, no se vuelve a pedir en ninguno de los dos.
    again = steam_store.SteamStore(path, fetch_fn=lambda a, lang: asked.append((a, lang)) or {}, clock=lambda: 2000.0)
    assert again.warm([367520], "en") == 0 and again.cached(367520, "en")["description"] == EN["description"]


def test_un_juego_que_no_esta_en_la_tienda_no_se_pregunta_otra_vez_en_otro_idioma(tmp_path):
    asked: list[str] = []
    store = steam_store.SteamStore(None, fetch_fn=lambda a, lang: asked.append(lang) or {}, clock=lambda: 0.0, sleep=lambda s: None)
    assert store.warm([9], "es") == 1 and store.warm([9], "en") == 0 and asked == ["es"]


def test_la_vuelta_se_detiene_si_cambias_el_idioma():
    store = steam_store.SteamStore(None, fetch_fn=lambda a, lang: {"description": "x", "controller": "none"}, sleep=lambda s: None)
    calls = iter([False, True, True])
    assert store.warm([1, 2, 3], "en", stop=lambda: next(calls)) == 1


# --- Wikidata y Wikipedia -------------------------------------------------------------------------------------------------


def _wiki(monkeypatch, sitelinks: dict) -> list[str]:
    asked: list[str] = []
    answers = {
        "wbsearchentities": {"search": [{"id": "Q1", "description": "2004 video game"}]},
        "ids=Q1&props=claims": {"entities": {"Q1": {"claims": {
            "P577": [{"mainsnak": {"datavalue": {"value": {"time": "+2004-11-23T00:00:00Z"}}}}],
            "P178": [{"mainsnak": {"datavalue": {"value": {"id": "Q50"}}}}],
            "P136": [{"mainsnak": {"datavalue": {"value": {"id": "Q60"}}}}]}, "sitelinks": sitelinks}}},
        "props=labels": {"entities": {"Q50": {"labels": {"es": {"value": "Blizzard"}, "en": {"value": "Blizzard Entertainment"}}},
                                      "Q60": {"labels": {"es": {"value": "videojuego de rol"}, "en": {"value": "role-playing video game"}}}}},
        "en.wikipedia.org": {"extract": "World of Warcraft is an online role-playing game."},
        "es.wikipedia.org": {"extract": "World of Warcraft es un videojuego de rol en línea."},
    }

    def fake(url, headers=None, timeout=10):
        asked.append(url)
        return 200, next((v for k, v in answers.items() if k in url), {})

    monkeypatch.setattr(wiki_games, "http_json", fake)
    return asked


def test_wikipedia_en_ingles(monkeypatch):
    asked = _wiki(monkeypatch, {"eswiki": {"title": "World of Warcraft"}, "enwiki": {"title": "World of Warcraft"}})
    info = wiki_games.find("World of Warcraft", "en")
    assert info == {"description": "World of Warcraft is an online role-playing game.", "year": "2004",
                    "developer": "Blizzard Entertainment", "genres": ["Role-playing"]}
    assert "language=en&uselang=en" in asked[0] and "languages=en|es" in asked[2] and "en.wikipedia.org" in asked[3]
    assert wiki_games.find("World of Warcraft", "es")["description"] == "World of Warcraft es un videojuego de rol en línea."


def test_sin_articulo_en_tu_idioma_va_el_del_otro(monkeypatch):
    _wiki(monkeypatch, {"eswiki": {"title": "World of Warcraft"}})
    assert wiki_games.find("World of Warcraft", "en")["description"] == "World of Warcraft es un videojuego de rol en línea."


def test_wikipedia_guarda_cada_idioma_sin_perder_lo_de_antes(tmp_path):
    path = tmp_path / "wiki-games.json"
    path.write_text(json.dumps({"hearthstone": {"info": {"description": "Un juego de cartas.", "year": "2014"}, "at": 1000.0}}),
                    encoding="utf-8")
    store = wiki_games.WikiGames(path, lookup_fn=lambda t, lang: {"description": "A card game."}, clock=lambda: 2000.0,
                                 sleep=lambda s: None)
    assert store.cached("Hearthstone", "en") == {"description": "Un juego de cartas.", "year": "2014"}  # mientras llega
    assert store.warm(["Hearthstone"], "en") == 1
    assert store.cached("Hearthstone", "en") == {"description": "A card game.", "year": "2014"}
    assert wiki_games.WikiGames(path).cached("Hearthstone") == {"description": "Un juego de cartas.", "year": "2014"}


# --- La biblioteca de la TV -----------------------------------------------------------------------------------------------


def _steam_item(library) -> None:
    library.steam_store._data["367520"] = {"info": ES, "at": 9e12, "en": {"info": EN, "at": 9e12}}
    gfn = LibraryItem(id="gfn:1", title="Hollow Knight", category="geforcenow", source="geforcenow", steam_appid=367520,
                      extra={"year": "2018"})
    steam = LibraryItem(id="steam:367520", title="Hollow Knight", category="steam", source="steam", steam_appid=367520)
    for item in (steam, gfn):
        library._store_facts(item, fresh=True)
    library.store.replace([steam, gfn])


def test_cambiar_el_idioma_cambia_las_fichas_de_juegos_sin_reiniciar(library):
    _steam_item(library)
    assert library.get("steam:367520").extra["description"] == ES["description"]
    library.state.set_setting("title_language", "en")
    library.relanguage_games(background=False)
    assert library.get("steam:367520").extra["description"] == EN["description"]
    assert library.get("steam:367520").extra["genres"] == EN["genres"]
    assert library.get("gfn:1").extra["year"] == "2018"  # lo que el juego ya traía se queda
    library.state.set_setting("title_language", "es")
    library.relanguage_games(background=False)
    assert library.get("steam:367520").extra["description"] == ES["description"]
    assert library.game_facts(library.get("steam:367520"), "en")["description"] == EN["description"]


def test_los_generos_de_los_emuladores_siguen_el_idioma(library, monkeypatch):
    monkeypatch.setattr(library.media, "meta", lambda system, key: {"genres": ["Role-Playing", "Adventure"]})
    item = LibraryItem(id="emu:snes:ct", title="Chrono Trigger", category="emulators", source="snes", system="snes", media_key="ct",
                       extra={"genres": ["Rol", "Aventura"], "description": "A time-travel adventure."})
    library.store.replace([item])
    assert library.game_facts(item, "en")["genres"] == ["Role-Playing", "Adventure"]
    assert library.game_facts(item)["genres"] == ["Rol", "Aventura"]
    library.state.set_setting("title_language", "en")
    library.relanguage_games(background=False)
    assert library.get("emu:snes:ct").extra["genres"] == ["Role-Playing", "Adventure"]


# --- Lo que pide el iPhone -------------------------------------------------------------------------------------------------


def test_el_iphone_pide_la_lista_de_juegos_en_su_idioma(tmp_path, monkeypatch):
    from tests.test_companion_games_fast import _public

    library, main, local, public = _public(tmp_path, monkeypatch)
    catalog = main.state.catalog
    monkeypatch.setattr(catalog.media, "meta", lambda system, key: {"genres": ["Role-Playing"]})
    with local:
        item = next(i for i in catalog.items() if i.category == "emulators")
        item.system, item.media_key = "gba", "Pokemon - Esmeralda (USA)"
        item.extra.update({"description": "An adventure in Hoenn.", "genres": ["Rol"], "year": "2004"})
        key = {"Authorization": f"Bearer {main.state.devices.pair(main.state.devices.code(), 'iPhone', 'iphone')['key']}"}
        assert public.get("/api/companion/games", headers=key).json()["games"][0]["genres"] == ["Rol"]  # un iPhone de antes
        assert public.get("/api/companion/games", headers=key, params={"lang": "en"}).json()["games"][0]["genres"] == ["Role-Playing"]
        assert public.get("/api/companion/games", headers=key, params={"lang": "es"}).json()["games"][0]["genres"] == ["Rol"]
        # Cambiar el idioma en Ajustes de la TV cambia lo que dice la TV, sin reiniciar.
        assert local.post("/api/settings", json={"title_language": "en"},
                          headers={"Authorization": "Bearer secreto"}).status_code == 200
        assert public.get("/api/companion/games", headers=key).json()["games"][0]["genres"] == ["Role-Playing"]

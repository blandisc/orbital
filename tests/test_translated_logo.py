"""El logo de metahub dice el nombre en inglés: junto a un nombre ya traducido (TMDB en español, el Top 10 de tu país, la
saga) solo va si dice lo mismo (7 dic 2026: «The Lord of the Rings» junto a «El Señor de los Anillos»). Como
TranslatedTitleLogoTests del iPhone."""
from pathlib import Path

from orbital.foryou.items import video_item
from orbital.library.tmdb import Tmdb, english_title, local_logo


def _detail(title, english):
    return {"imdb": "tt0120737", "kind": "movie", "tmdb_id": 120, "title": title, "english_title": english, "year": 2001}


def test_translated_tmdb_title_goes_without_english_logo():
    lotr = _detail("El Señor de los Anillos: La Comunidad del Anillo", "The Lord of the Rings: The Fellowship of the Ring")
    assert video_item(lotr, "x", title=lotr["title"])["logo"] is None
    assert video_item(_detail("Amélie", None), "x", title="Amélie")["logo"] is None
    assert video_item(_detail("Oppenheimer", "Oppenheimer"), "x", title="Oppenheimer")["logo"]


def test_old_cached_tmdb_detail_without_english_title_has_no_logo():
    old = _detail("El Señor de los Anillos", None)
    del old["english_title"]
    assert video_item(old, "x", title=old["title"])["logo"] is None


def test_cinemeta_title_keeps_its_logo():
    assert video_item({"imdb": "tt0903747", "kind": "series", "title": "Breaking Bad"}, "x")["logo"]


def test_english_title_only_for_english_originals():
    assert english_title({"original_language": "en", "original_title": "The Lord of the Rings"}) == "The Lord of the Rings"
    assert english_title({"original_language": "ja", "original_title": "千と千尋の神隠し"}) is None


def test_chart_and_saga_do_not_guess_the_logo():
    root = Path(__file__).resolve().parents[1]
    sources = (root / "orbital/foryou/sources.py").read_text(encoding="utf-8")
    assert '"english_title": None' in sources.split("def _chart_item", 1)[1][:900]
    entradas = (root / "orbital/web/js/components/entradas.js").read_text(encoding="utf-8")
    assert "logo: p.logo || null" in entradas


# Con el nombre traducido (o una obra que no es en inglés, como el anime), el logo de TMDB en tu idioma o sin texto.
_LOCAL = "https://image.tmdb.org/t/p/w500/es.png"


def test_translated_title_uses_the_local_logo():
    lotr = {**_detail("El Señor de los Anillos", "The Lord of the Rings"), "local_logo": _LOCAL}
    assert video_item(lotr, "x", title=lotr["title"])["logo"] == _LOCAL
    anime = {**_detail("El viaje de Chihiro", None), "local_logo": _LOCAL}
    assert video_item(anime, "x", title=anime["title"])["logo"] == _LOCAL
    assert video_item({**_detail("Oppenheimer", "Oppenheimer"), "local_logo": _LOCAL}, "x", title="Oppenheimer")["logo"].startswith(
        "https://images.metahub.space/logo/")
    assert video_item(lotr, "x", title="Otro nombre")["logo"] is None, "el logo de TMDB dice su nombre, no otro"


def test_local_logo_picks_your_language_then_textless():
    logos = [{"file_path": "/en.png", "iso_639_1": "en", "vote_average": 9},
             {"file_path": "/null.png", "iso_639_1": None, "vote_average": 5},
             {"file_path": "/es.png", "iso_639_1": "es", "vote_average": 3}]
    assert local_logo({"images": {"logos": logos}}, "es-MX").endswith("/es.png")
    assert local_logo({"images": {"logos": logos[:2]}}, "es-MX").endswith("/null.png")
    assert local_logo({"images": {"logos": logos[:1]}}, "es-MX") is None


def test_details_asks_images_in_your_language(monkeypatch):
    seen = {}

    def fake(path, headers=None, timeout=None):
        seen["url"] = path
        return 200, {"id": 120, "title": "El Señor de los Anillos", "original_language": "en", "original_title": "The Lord of the Rings",
                     "images": {"logos": [{"file_path": "/es.png", "iso_639_1": "es"}]}}

    monkeypatch.setattr("orbital.library.tmdb.http_json", fake)
    d = Tmdb("k", language="es-MX").details("movie", 120)
    assert "include_image_language=es%2Cnull" in seen["url"]
    assert d["local_logo"].endswith("/es.png")

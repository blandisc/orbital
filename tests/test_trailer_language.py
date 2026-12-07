"""El tráiler en tu idioma (revisión 2 del 11 nov, como `Tmdb.parseExtras(language:)` del iPhone): Cinemeta no dice el idioma
del suyo, así que se le pide a TMDB el de tu idioma; el oficial primero aunque TMDB mande antes otro, y si no hay, el de
Cinemeta."""

from orbital.library import localize, tmdb


def test_the_official_trailer_in_your_language_first():
    videos = [{"site": "YouTube", "key": "en-trailer", "type": "Trailer", "iso_639_1": "en"},
              {"site": "YouTube", "key": "es-teaser", "type": "Teaser", "iso_639_1": "es"},
              {"site": "YouTube", "key": "es-trailer", "type": "Trailer", "iso_639_1": "es"},
              {"site": "Vimeo", "key": "vimeo", "type": "Trailer", "iso_639_1": "es"}]
    assert tmdb.pick_trailer(videos, "es") == "es-trailer"
    assert tmdb.pick_trailer(videos[:2], "es") == "es-teaser"
    assert tmdb.pick_trailer(videos[:1], "es") is None  # sin uno en tu idioma: se queda el de Cinemeta


class FakeTmdb:
    configured = True

    def __init__(self):
        self.asked = []

    def find_id(self, imdb, kind):
        return 42

    def trailer(self, kind, tmdb_id, lang):
        self.asked.append((kind, tmdb_id, lang))
        return "es-trailer"


def test_the_localizer_asks_in_the_app_language_and_remembers():
    fake = FakeTmdb()
    loc = localize.Localizer(fake, lambda: "es")
    assert loc.trailer("movie", "tt0133093") == "es-trailer"
    assert loc.trailer("movie", "tt0133093") == "es-trailer" and fake.asked == [("movie", 42, "es")]
    assert localize.Localizer(fake, lambda: "en").trailer("movie", "tt0133093") is None  # en inglés, el de Cinemeta


def test_play_trailer_prefers_yours(library, monkeypatch):
    w = library.watch
    monkeypatch.setattr(w.localizer, "trailer", lambda kind, imdb: "es-trailer")
    monkeypatch.setattr(w, "trailer_available", lambda key: True)
    assert w.trailer_for("movie", "tt1", {"trailerStreams": [{"ytId": "cinemeta"}]}) == "es-trailer"
    monkeypatch.setattr(w.localizer, "trailer", lambda kind, imdb: None)
    assert w.trailer_for("movie", "tt1", {"trailerStreams": [{"ytId": "cinemeta"}]}) == "cinemeta"

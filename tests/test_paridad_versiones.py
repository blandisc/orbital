"""Paridad con el iPhone en versiones y Real-Debrid (registro de paridad, 3 dic 2026): lo que la TV elige sola."""

from orbital.library import streams


def source(index, title, name="[RD+] Torrentio\n1080p", **extra):
    stream = {"name": name, "title": title, "url": f"https://cdn/{index}.mkv", **extra}
    return streams.parse(stream, "Torrentio", "https://t/manifest.json", index)


def test_nunca_se_abre_sola_una_version_de_otro_titulo(library, monkeypatch):
    # Fernando, 9 nov: el capítulo 6 de «Clone Wars» (2003) solo lo tenía Comet, de la serie de 2008.
    w = library.watch
    other = source(0, "Star.Wars.The.Clone.Wars.S01E06.1080p")
    other.other_series = True
    monkeypatch.setattr(w, "stream_sources", lambda kind, video_id, prefs=None: [other])
    assert w.best_source("series", "tt0361243:1:6") is None
    monkeypatch.setattr(w.streams, "cached", lambda kind, video_id, prefs: [other])
    assert w.no_sources_message("series", "tt0361243:1:6").startswith("Solo encontré versiones de otra serie")
    right = source(1, "Star.Wars.Clone.Wars.2003.S01E06.720p")
    monkeypatch.setattr(w, "stream_sources", lambda kind, video_id, prefs=None: [other, right])
    assert w.best_source("series", "tt0361243:1:6") is right


def test_lo_que_se_elige_solo_no_pone_otra_pelicula(library, monkeypatch):
    # Fernando, 28 nov: eligió «You Can See Everything» y puso «Porrada 2026 DUAL».
    titles = ["You Can See Everything"]
    assert not streams.shares_a_title_word(titles, "Porrada 2026 WEB-DL 1080p DUAL")
    assert streams.shares_a_title_word(["Dexter: Resurrection"], "Dexter Resurreccion 1080p Latino")
    w = library.watch
    porrada = source(0, "Porrada 2026 WEB-DL 1080p DUAL")
    porrada.other_title = porrada.unrelated_name = True
    named = source(1, "You.Can.See.Everything.2026.720p", name="[RD download] Torrentio\n720p")
    monkeypatch.setattr(w, "stream_sources", lambda kind, video_id, prefs=None: [porrada, named])
    assert w.best_source("movie", "tt1") is named
    monkeypatch.setattr(w, "stream_sources", lambda kind, video_id, prefs=None: [porrada])
    assert w.best_source("movie", "tt1") is porrada  # si ninguna lo nombra, algo hay que poner (como el iPhone)


def test_ids_de_anime_y_de_tmdb_se_traducen_a_imdb(monkeypatch):
    # M5 (como el iPhone, IDBridge): Trakt y los complementos que solo saben de IMDb.
    from orbital.library import id_bridge
    from orbital.library.trakt import base as trakt_base

    monkeypatch.setattr(id_bridge, "_memo", {})
    asked = []
    fetch = lambda url: asked.append(url) or {"imdb": "tt0213338"}  # noqa: E731
    assert id_bridge.translate("kitsu:1376", "series", None, fetch) == "tt0213338"
    assert "source=kitsu&id=1376" in asked[0]
    assert id_bridge.translate("kitsu:1376:5", "series", None, fetch) is None  # de corrido: sin temporada
    assert id_bridge.translate("tmdb:1399:1:2", "series", lambda kind, n: "tt0944947") == "tt0944947:1:2"
    assert id_bridge.translate("tmdb:603", "movie", lambda kind, n: "tt0133093") == "tt0133093"
    assert id_bridge.known("tmdb:603", "movie") == "tt0133093"
    assert id_bridge.translate("tt0133093", "movie", None) is None  # ya es de IMDb
    assert trakt_base.scrobble_target("series", "tmdb:1399", "tmdb:1399:1:2") == {
        "show": {"ids": {"imdb": "tt0944947"}}, "episode": {"season": 1, "number": 2}}
    assert trakt_base.scrobble_target("movie", "tmdb:603", "tmdb:603") == {"movie": {"ids": {"imdb": "tt0133093"}}}


def _audio(title, file="", marks="", name="Torrentio", size="49.7 MB", site="ThePirateBay"):
    stream = {"name": name, "title": f"{title}\n👤 15 💾 {size} ⚙️ {site}" + (f"\n{marks}" if marks else ""),
              "infoHash": "a" * 40, "behaviorHints": {"filename": file}}
    return streams.parse(stream, "Torrentio", "https://torrentio.strem.fun/manifest.json", 0, "en")


def test_dual_no_anuncia_un_idioma_supuestamente_original():
    src = _audio("Serie.1080p.Dual-Lat", marks="Dual Audio / 🇲🇽")
    assert src.display_audio == {"es-419": "name"}
    assert [a["code"] for a in src.public()["audio_langs"]] == ["es-419"]
    assert src.public()["languages"] == [streams.LANG_NAMES["es"]]
    assert set(_audio("Serie.1080p.Dual.Latino.English").display_audio) == {"es-419", "en"}
    src.audio_langs = {"es-419": "seen", "en": "seen"}
    assert set(src.display_audio) == {"es-419", "en"}


def test_latino_mejor_detectado():
    # Los mismos casos que LatinoDetectionTests del iPhone (Los Simpson, 9 nov).
    homer = _audio("Los Simpson: Español: Temporadas 1 A 10\nLos Simpson T05/Los Simpson 5x16 - Homer ama a Flanders.avi",
                   "Los Simpson 5x16 - Homer ama a Flanders.avi", "🇪🇸")
    assert homer.audio_langs == {"es-ES": "name"}
    radiactivo = _audio("Los Simpson: Español: Temporadas 1 A 10\nLos Simpson T07/7x02 Radiactivo-Man.avi", "7x02 Radiactivo-Man.avi", "🇪🇸")
    assert radiactivo.audio_langs == {"es": "name"}  # sin pista de Homero no se inventa
    assert _audio("Simpsons temporada 8\n08x03 Homero por el campeonato.mp4", "08x03 Homero por el campeonato.mp4").dub == "latino"
    english = _audio("The.Simpsons.S05E16.Homer.Loves.Flanders.720p", "The.Simpsons.S05E16.Homer.Loves.Flanders.mkv")
    assert english.audio_langs == {"en": "original"}
    for title, code in [("Coco.2017.1080p.WEB-DL.[Lat].mkv", "es-419"), ("Coco.2017.1080p.BluRay.Esp-Lat.x264.mkv", "es-419"),
                        ("Coco.2017.1080p.Lat-Ing.WEB-DL.mkv", "es-419"), ("Coco.2017.1080p.WEB-DL.spa_mx.AAC.mkv", "es-419"),
                        ("Coco (2017) 1080p Doblaje Mexicano", "es-419"), ("Coco.2017.1080p.BluRay.[Cast].mkv", "es-ES"),
                        ("Coco.2017.1080p.Esp-Cast.x264.mkv", "es-ES"), ("Coco (2017) 1080p Español de España", "es-ES")]:
        assert next(iter(_audio(title).audio_langs)) == code, title
    for flag in ["🇨🇴", "🇨🇱", "🇵🇪", "🇻🇪"]:
        assert _audio("Encanto.2021.1080p.WEB-DL", marks=flag).audio_langs.get("es-419") == "name", flag
    dual = _audio("The Simpsons S07 1995 DVDrip Xvid MP3 Dual\nEpisódio 02 - Radioactive Man.avi",
                  "Episódio 02 - Radioactive Man.avi", "Dual Audio", name="Torrentio\nDVDRip")
    assert set(dual.audio_langs) == {"pt", "en"}
    comet = {"name": "[RD⚡] Comet 1080p", "url": "https://x/a.mkv",
             "description": "📄 The.Simpsons.S05E16.1080p.WEB-DL.mkv\n📹 WEB-DL\n🌎 la/en\n📦 900 MB"}
    src = streams.parse(comet, "Comet", "https://comet.elfhosted.com/x/manifest.json", 0, "en")
    assert next(iter(src.audio_langs.items())) == ("es-419", "name") and src.dub == "latino"
    assert streams.comet_flags("🌎 Multi es fr") == "Multi Audio 🇪🇸 🇫🇷" and streams.comet_flags("📄 nada") == ""


def test_ln1_lo_que_se_abre_solo_dice_que_tu_idioma_hay_que_pedirlo(library, monkeypatch):
    # Fernando, 12 nov: la ruleta de Los Simpson ponía inglés sin decir que el latino estaba para pedir.
    w = library.watch
    english = source(0, "The.Simpsons.S11E02.1080p.WEB-DL", infoHash="a" * 40)
    latino = source(1, "Los.Simpson.S11E02.720p.Latino", name="[RD download] Torrentio\n720p", infoHash="b" * 40)
    prefs = streams.Preferences(audio="es", spanish="es-419")
    monkeypatch.setattr(w, "stream_sources", lambda kind, video_id, prefs=None: [english, latino])
    monkeypatch.setattr(w.rd, "client", lambda: object())
    monkeypatch.setattr(w.rd, "refused", lambda: set())
    assert w.yours_by_request("series", "tt0096697:11:2", prefs, english) == "No está en latino al instante"
    assert w.yours_by_request("series", "tt0096697:11:2", prefs, latino) is None  # ya suena en tu idioma
    monkeypatch.setattr(w, "stream_sources", lambda kind, video_id, prefs=None: [english])
    monkeypatch.setattr(w.rd, "candidates", lambda kind, video_id, prefs: [])
    assert w.yours_by_request("series", "tt0096697:11:2", prefs, english) is None  # ni para pedir: no se promete

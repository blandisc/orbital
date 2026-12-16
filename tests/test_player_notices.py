"""Los avisos del reproductor (15 dic 2026): una sola pieza (`player_ui.notice`), los botones como en el pie según con qué
se maneja, y las pistas al empezar y al cambiar (PI-C) con su ícono y su bandera, sin frases."""

from __future__ import annotations

import ast
import re
from pathlib import Path
from types import SimpleNamespace

import pytest

from orbital import player_ui
from orbital.player.lifecycle import _Lifecycle
from orbital.player.tracks import _Tracks
from orbital.player_ui import canvas, mentions, notice, tint

ROOT = Path(__file__).resolve().parent.parent / "orbital"
SOURCES = [*(ROOT / "player").glob("*.py"), *(ROOT / "player_screen").glob("*.py"), *(ROOT / "watch").glob("*.py"),
           *ROOT.glob("player_subs*.py"), ROOT / "tv.py", *(ROOT / "voice").glob("*.py")]

# Un botón escrito con letras sueltas: «Y ›», «con Y», «(Y)», «mantén X», una flecha o un triángulo de la cruceta.
BARE = re.compile(r"\b[ABXY] ›|\bcon [ABXY]\b|\([ABXY]\)|\b(mantén|oprime) [ABXYS]\b|[◀▶▲▼←→↑↓]|\b[LR][BT]\b")


@pytest.fixture(autouse=True)
def _canvas():
    canvas.set_canvas(1920, 1080)
    canvas.set_input("gamepad")
    canvas.set_text_size("normal")
    yield
    canvas.set_canvas(1920, 1080)
    canvas.set_input("gamepad")
    canvas.set_text_size("normal")


def _toast_texts() -> list[tuple[str, str]]:
    """Todo texto fijo que llega a un aviso: lo que va dentro de `.toast(…)` y en `failed=` (lo que se avisa si falla)."""
    found = []
    for path in SOURCES:
        tree = ast.parse(path.read_text(encoding="utf-8"))
        for node in ast.walk(tree):
            if not isinstance(node, ast.Call):
                continue
            name = node.func.attr if isinstance(node.func, ast.Attribute) else getattr(node.func, "id", "")
            parts = list(node.args) if name == "toast" else [k.value for k in node.keywords if k.arg == "failed"]
            for part in parts:
                for leaf in ast.walk(part):
                    if isinstance(leaf, ast.Constant) and isinstance(leaf.value, str):
                        found.append((f"{path.name}:{node.lineno}", leaf.value))
    return found


def test_no_notice_spells_a_button_with_bare_characters():
    """Un botón en un aviso es una ficha (`{Y:Versión}`), que se dibuja como en el pie; nunca «Y ›», «◀» o «▲▼» sueltos."""
    texts = _toast_texts()
    assert len(texts) > 40  # de verdad encontró los avisos
    bare = [(where, t) for where, t in texts if BARE.search(mentions.TOKEN.sub("", t))]
    assert not bare, bare
    from orbital.watch.versions import give_up_words
    dynamic = [player_ui.buffer_words(9, 0.4)[1], give_up_words("Dune", [], "es", player=True)[1]]
    assert not [t for t in dynamic if BARE.search(mentions.TOKEN.sub("", t))], dynamic


def _glyphs(ass: str) -> int:
    """Cuántos discos o teclas de color hay (el contorno del glifo, en el color de su botón)."""
    return sum(ass.count(f"\\3c{c}\\3a&H00&\\bord2") for c in canvas.GLYPH.values())


def test_a_button_token_draws_the_footer_glyph_for_each_way_of_playing():
    message = "Esta versión no trae audio en tu idioma · {Y:Versión} para elegir otra"
    pad = player_ui.toast_ass(message)
    assert _glyphs(pad) == 1 and "Y ›" not in pad and "}Versión para elegir otra" in pad
    canvas.set_input("keyboard")
    keys = player_ui.toast_ass(message)
    assert _glyphs(keys) == 1 and "}Y" in keys  # la tecla Y, en su color
    assert "}←" in player_ui.toast_ass("Sigues donde te quedaste · {left:regresa|−10 s para regresar}")  # la flecha del teclado
    canvas.set_input("touch")
    touch = player_ui.toast_ass(message)
    assert _glyphs(touch) == 0 and "Toca Versión para elegir otra" in touch
    assert "Toca −10 s para regresar" in player_ui.toast_ass("Sigues donde te quedaste · {left:regresa|−10 s para regresar}")
    assert "cambiar" not in player_ui.toast_ass("Sin señal · {updown:para cambiar}")  # con el dedo no se dice lo que no se puede
    assert player_ui.toast_ass("Para probar subtítulos: mantén {X}") == ""  # nada que decir: ningún aviso vacío


def test_the_glyph_sits_in_its_own_gap_with_even_air():
    """El botón no se encima con el texto: la píldora y cada pieza se miden con la letra de verdad (Segoe UI)."""
    line = mentions.pieces("No encontré otra más rápida · {Y:Versión}", "regular", canvas.SOFT)
    drawn = "\n".join(notice.draw_line(0, 100, line, notice.TITLE))
    text_x = [float(x) for x in re.findall(r"\\an4\\pos\(([\d.]+),", drawn)]
    disc = re.search(r"\\3c" + re.escape(canvas.GLYPH["Y"]) + r"\\3a&H00&\\bord2\\shad0\\1c[^}]*\\p1}m ([\d.]+)", drawn)
    assert disc is not None
    before = mentions.measure("No encontré otra más rápida ·", notice.TITLE)
    gap_left = float(disc.group(1)) - before
    glyph_w = notice.glyph_size(notice.TITLE)
    gap_right = max(text_x) - (float(disc.group(1)) - glyph_w / 2 + glyph_w)  # el disco se dibuja desde su esquina + radio
    assert gap_left > 6 and abs(gap_left - gap_right - glyph_w / 2) < glyph_w  # aire a los dos lados, no encimado


def test_every_notice_is_the_same_piece(monkeypatch):
    """Avisos, pistas y la espera de carga salen de `notice.draw`; el reproductor no pinta otra cosa en sus capas de aviso."""
    calls = []
    real = notice.draw
    monkeypatch.setattr(notice, "draw", lambda *a, **k: calls.append(1) or real(*a, **k))
    player_ui.toast_ass("Subtítulos ajustados")
    player_ui.toast_ass(player_ui.track_line("sub", {"type": "sub", "lang": "spa"}))
    player_ui.buffer_ass(40, 9, 0.4)
    assert len(calls) == 3
    shown = []
    for path in [*(ROOT / "player").glob("*.py"), *(ROOT / "player_screen").glob("*.py"), *ROOT.glob("player_subs*.py")]:
        for node in ast.walk(ast.parse(path.read_text(encoding="utf-8"))):
            if isinstance(node, ast.Call) and getattr(node.func, "attr", "") == "_show_notice" and node.args:
                first = node.args[0]
                call = first.func if isinstance(first, ast.Call) else first
                shown.append(getattr(call, "attr", getattr(call, "id", "?")))
    # El volumen es un control (su riel y, con el dedo, − y +), no un aviso.
    assert set(shown) <= {"toast_ass", "buffer_ass", "volume_ass"}, shown


def test_a_notice_reads_on_a_white_scene():
    """El velo deja el blanco, el gris claro y el ámbar ≥ 4,6:1 sobre una escena blanca, y el turquesa de los íconos ≥ 3:1
    (como los paneles: CL-C), medido donde menos cubre bajo las letras: la orilla del texto, con sus capas difuminadas."""
    under = notice.veil_under_text()
    assert under < notice.VEIL  # de verdad cuenta lo que se desvanece a la orilla
    behind = tuple(255 * (1 - under) for _ in range(3))
    for key in ("paper", "ink-200", "amber-300"):
        assert tint.contrast(tint._rgb(canvas.PALETTE[key]), behind) >= tint.TEXT_CONTRAST, key
    assert tint.contrast(tint.TEAL, behind) >= tint.GRAPHIC_CONTRAST


def test_nothing_is_cut_on_a_narrow_screen_with_very_large_text():
    canvas.set_canvas(1440, 1080)
    canvas.set_text_size("xlarge")
    ass = player_ui.toast_ass("No pude abrir ninguna versión de Dune: Parte dos en latino · Las que hay no abrieron · "
                              "inténtalo más tarde o {Y:Versión} para elegir otra")
    assert "…" not in ass
    for x in re.findall(r"\\an4\\pos\(([\d.]+),", ass):
        assert float(x) >= canvas.MARGIN - 1


# --- PI-C: las pistas al empezar --------------------------------------------------------------------------------------
LATINO = {"id": 1, "type": "audio", "lang": "spa", "title": "Latino"}
CASTELLANO = {"id": 2, "type": "audio", "lang": "spa", "title": "Castellano"}
ENGLISH = {"id": 3, "type": "audio", "lang": "eng"}
SUB_ES = {"id": 4, "type": "sub", "lang": "spa"}


def _player(tracks):
    said: list[tuple[str, float]] = []
    fake = SimpleNamespace(mpv=SimpleNamespace(get=lambda prop: tracks), TRACKS_NOTICE=4.0, TRACKS_NOTICE_WARN=6.0)
    fake.toast = lambda text, seconds=1.6: said.append((text, seconds))
    return fake, said


def _segment(start=0.0):
    return SimpleNamespace(meta={"video_id": "tt1"}, start=start, title="Dune")


def test_what_you_asked_for_is_two_lines_with_flags_and_no_sentence():
    fake, said = _player([{**LATINO, "selected": True}, CASTELLANO])
    assert _Lifecycle._tracks_notice(fake, _segment())
    text, seconds = said[-1]
    assert text.split("\n") == ["{audio}{flag:mx}Español latino", "{cc}{soft}Sin subtítulos"] and seconds == 4.0
    assert ":" not in mentions.plain(text) and "Esta versión" not in text


def test_what_is_not_there_says_so_in_amber_with_what_was_put():
    fake, said = _player([{**CASTELLANO, "selected": True}])
    _Lifecycle._tracks_notice(fake, _segment(), "No hay latino")
    lines, seconds = said[-1][0].split("\n"), said[-1][1]
    assert lines == ["{audio}{flag:es}Castellano", "{cc}{soft}Sin subtítulos", "{dot}No hay latino · se puso castellano"]
    assert seconds == 6.0
    fake, said = _player([{**ENGLISH, "selected": True}, {**SUB_ES, "selected": True}])
    _Lifecycle._tracks_notice(fake, _segment(), "No hay en español")
    assert said[-1][0].split("\n")[-1] == "{dot}No hay en español · se puso inglés"  # «con subtítulos» lo dice su renglón
    drawn = player_ui.toast_ass(said[-1][0])
    assert drawn.count(canvas.NEXT) >= 2  # el punto y su renglón, en ámbar


def test_resuming_with_the_same_tracks_does_not_repeat_it():
    fake, said = _player([{**LATINO, "selected": True}])
    assert _Lifecycle._tracks_notice(fake, _segment())
    assert not _Lifecycle._tracks_notice(fake, _segment(start=600))  # sigues donde ibas y suena lo mismo
    fake.mpv = SimpleNamespace(get=lambda prop: [{**ENGLISH, "selected": True}])
    assert _Lifecycle._tracks_notice(fake, _segment(start=600))  # cambió: se dice
    assert len(said) == 2


def test_changing_subtitles_shows_the_same_line_not_a_sentence():
    line = player_ui.track_line("sub", {"type": "sub", "lang": "eng"})
    assert line == "{cc}{flag:us}Inglés"
    assert player_ui.track_line("sub", None) == "{cc}{soft}Sin subtítulos"
    assert player_ui.track_line("sub", {"type": "sub", "lang": "spa", "title": "Forced", "forced": True}).endswith("Solo carteles")
    ass = player_ui.toast_ass(line)
    assert "}Inglés" in ass and "Subtítulos:" not in ass


# --- tras la crítica (15 dic 2026) ------------------------------------------------------------------------------------
class _Fake:
    """Lo justo del reproductor para las pistas al empezar: las piezas de verdad de `_Lifecycle` y `_Tracks`."""
    TRACKS_NOTICE, TRACKS_NOTICE_WARN, TRACKS_WAIT = 4.0, 6.0, 3.0
    RESUME_NOTICE = _Lifecycle.RESUME_NOTICE
    _say_tracks = _Lifecycle._say_tracks
    _subs_pending = _Lifecycle._subs_pending
    _after_tracks = _Lifecycle._after_tracks
    _tracks_notice = _Lifecycle._tracks_notice
    _tracks_coming = _Lifecycle._tracks_coming
    RESUME_PATIENCE = _Lifecycle.RESUME_PATIENCE
    tracks_reason = _Lifecycle.tracks_reason
    _say_audio = _Tracks._say_audio
    _selected_sub = _Tracks._selected_sub

    def __init__(self, tracks):
        self.tracks = tracks
        self.said: list[tuple[str, float]] = []
        self.mpv = SimpleNamespace(get=lambda prop: self.tracks)
        self.current = object()
        self.segment = None
        self._subs_lang = "es"

    def toast(self, text, seconds=1.6):
        self._toast_serial = self.__dict__.get("_toast_serial", 0) + 1
        self.said.append((text, seconds))


def _wait(cond, seconds=2.0):
    import time
    until = time.monotonic() + seconds
    while not cond() and time.monotonic() < until:
        time.sleep(.02)
    return cond()


def test_subtitles_still_downloading_are_not_called_missing_and_resume_does_not_repeat():
    """1: mientras bajan los de internet no se dice «Sin subtítulos»; al llegar se vuelve a pintar; y al continuar no se
    repite (lo que se recuerda es el audio, la razón y los subtítulos pedidos, no el texto que cambió al llegar)."""
    fake = _Fake([{**ENGLISH, "selected": True}])
    fake._subs_jobs = {1: fake.current}
    first = _segment()
    fake.segment = first
    assert fake._tracks_notice(first, "No hay en español")
    assert fake.said[-1][0].split("\n") == ["{audio}{flag:us}Inglés", "{dot}No hay en español · se puso inglés"]
    fake._subs_jobs = {}
    fake.tracks = [{**ENGLISH, "selected": True}, {**SUB_ES, "selected": True, "title": "Latino"}]
    assert fake._tracks_notice(first, refresh=True)
    assert fake.said[-1][0].split("\n")[1] == "{cc}{flag:mx}Español latino" and fake.said[-1][1] <= 6.0
    again = _segment(start=900)
    fake.segment = again
    assert not fake._tracks_notice(again, "No hay en español")  # lo mismo de antes: no se repite
    assert len(fake.said) == 2


def test_a_pending_download_holds_the_start_notice_until_it_lands():
    fake = _Fake([{**LATINO, "selected": True}])
    fake.TRACKS_WAIT = 1.0
    segment = _segment()
    fake.segment = segment
    fake._subs_jobs = {1: fake.current}
    fake._say_tracks(segment, None)
    assert fake.said == []  # espera a los subtítulos
    fake.tracks = [{**LATINO, "selected": True}, {**SUB_ES, "selected": True}]
    fake._subs_jobs = {}
    assert _wait(lambda: fake.said)
    assert fake.said[0][0].split("\n")[1].startswith("{cc}")


def test_resume_notice_follows_the_tracks_notice_instead_of_replacing_it():
    """2: «Sigues donde te quedaste» sale justo después de las pistas, en fila."""
    fake = _Fake([{**LATINO, "selected": True}])
    fake.TRACKS_NOTICE = .1
    segment = _segment(start=600)
    fake.segment = segment
    fake._say_tracks(segment, None)
    assert fake.said[0][0].startswith("{audio}")
    assert _wait(lambda: len(fake.said) == 2)
    assert fake.said[1][0] == _Lifecycle.RESUME_NOTICE and "{left:Regresar" in fake.said[1][0]
    # Ya dichas (el mismo video, lo mismo): solo «Sigues donde te quedaste».
    fake.said.clear()
    again = _segment(start=700)
    fake.segment = again
    fake._say_tracks(again, None)
    assert [t for t, _ in fake.said] == [_Lifecycle.RESUME_NOTICE]


def test_a_late_reason_is_said_again_and_never_leaks_to_another_start():
    """3: «El latino tarda en llegar» se calcula con el video ya andando: si las pistas ya salieron, salen otra vez con la
    razón; cada arranque empieza sin razón pendiente."""
    from orbital.library import streams
    from orbital.watch import Watch
    fake = _Fake([{**ENGLISH, "selected": True}])
    segment = _segment()
    fake.segment = segment
    fake._say_tracks(segment, None)
    reason = Watch._request_reason(streams.Preferences(audio="es", spanish="es-419"))
    assert reason == "El latino tarda en llegar"
    assert fake.tracks_reason("tt1", reason)
    assert fake.said[-1][0].split("\n")[-1] == "{dot}El latino tarda en llegar · se puso inglés"
    assert not fake.tracks_reason("tt2", reason)  # otro video: no es suyo
    watch = SimpleNamespace(player=fake)
    Watch._late_reason(watch, "tt1", reason)
    assert watch._request_reasons == {}  # ya la dijo el reproductor: no queda para otro arranque
    watch = SimpleNamespace(player=SimpleNamespace(tracks_reason=lambda v, r: False))
    Watch._late_reason(watch, "tt1", reason)
    assert watch._request_reasons == {"tt1": reason}  # todavía no dice sus pistas: la toma `_tracks_seen`
    source = (ROOT / "watch" / "playback.py").read_text(encoding="utf-8")
    start = source.index("    def play_source(")
    body = source[start:source.index("\n    def ", start + 10)]
    assert ".pop(video_id, None)" in body  # cada arranque la limpia


def test_trailers_say_no_tracks_and_untagged_audio_is_the_original():
    """5: un tráiler no dice sus pistas; una pista sin idioma es «Audio original», nunca «Pista 1»."""
    fake = _Fake([{**ENGLISH, "selected": True}])
    clip = SimpleNamespace(meta={"video_id": "tt1", "clip": True}, start=0.0, title="Tráiler")
    fake.segment = clip
    fake._say_tracks(clip, "No hay en español")
    assert fake.said == []
    untagged = {"id": 1, "type": "audio", "selected": True}
    assert player_ui.track_line("audio", untagged) == "{audio}Audio original"
    fake = _Fake([untagged])
    fake._tracks_notice(_segment(), "No hay en español")
    lines = fake.said[-1][0].split("\n")
    assert lines[0] == "{audio}Audio original" and lines[-1] == "{dot}No hay en español"
    assert "pista" not in fake.said[-1][0].lower()


def test_an_audio_change_that_moves_the_subtitles_says_both():
    """6: cambiar el audio y que los subtítulos lo sigan (SA-1) dice los dos renglones, como al empezar; 2,5 s."""
    fake = _Fake([{**ENGLISH, "selected": True}, {**SUB_ES, "selected": True}])
    before = fake._selected_sub()
    fake.tracks = [{**LATINO, "selected": True}, SUB_ES]  # al pasar a español, los subtítulos se van
    fake._say_audio(LATINO, before)
    text, seconds = fake.said[-1]
    assert text.split("\n") == ["{audio}{flag:mx}Español latino", "{cc}{soft}Sin subtítulos"]
    assert seconds == player_ui.TRACK_CHANGE == 2.5
    fake._say_audio(LATINO, None)  # los subtítulos no cambiaron: solo el audio
    assert fake.said[-1][0] == "{audio}{flag:mx}Español latino"


def test_name_and_flag_always_agree():
    """8: la variante sale de las mismas palabras que la bandera; los mismos nombres para audio y subtítulos."""
    cases = [
        ({"lang": "spa", "title": "Latino"}, "mx", "Español latino"),
        ({"lang": "spa", "title": "Spanish (Latin America)"}, "mx", "Español latino"),
        ({"lang": "spa", "title": "Latin American"}, "mx", "Español latino"),
        ({"lang": "spa", "title": "Latinoamérica"}, "mx", "Español latino"),
        ({"lang": "spa", "title": "México"}, "mx", "Español latino"),
        ({"lang": "spa", "title": "España"}, "es", "Castellano"),
        ({"lang": "spa", "title": "Español (España)"}, "es", "Castellano"),
        ({"lang": "spa", "title": "Castellano"}, "es", "Castellano"),
        ({"lang": "es-419"}, "mx", "Español latino"),
        ({"lang": "es-ES"}, "es", "Castellano"),
        ({"lang": "spa"}, "esmx", "Español"),
        ({"lang": "spa", "title": "Español"}, "esmx", "Español"),
    ]
    for track, flag, name in cases:
        for kind, icon in (("audio", "{audio}"), ("sub", "{cc}")):
            assert player_ui.track_line(kind, {"type": kind, **track}) == icon + "{flag:" + flag + "}" + name, (kind, track)
    # «pon latino» (la voz) con una pista que no lo dice en su título: «Español latino», con la bandera de México.
    fake = _Fake([{"id": 1, "type": "audio", "lang": "spa", "selected": True}])
    fake._say_audio({"id": 1, "type": "audio", "lang": "es-419"}, None)
    assert fake.said[-1][0] == "{audio}{flag:mx}Español latino"


def test_the_amber_line_names_what_was_put_whole_unless_it_is_about_spanish():
    """9: «No hay X · se puso Y», con Y el nombre entero del renglón del audio."""
    latino, castellano = "{audio}{flag:mx}Español latino", "{audio}{flag:es}Castellano"
    assert mentions.spoken(latino, "No hay en inglés") == "español latino"
    assert mentions.spoken(castellano, "No hay latino") == "castellano"
    assert mentions.spoken(latino, "No hay castellano") == "español latino"  # el mismo nombre del renglón de arriba
    assert mentions.spoken(latino, "El castellano tarda en llegar") == "español latino"
    assert mentions.spoken("{audio}{flag:us}Inglés", "No hay en español") == "inglés"
    fake = _Fake([{**LATINO, "selected": True}])
    fake._tracks_notice(_segment(), "No hay en inglés")
    assert fake.said[-1][0].split("\n")[-1] == "{dot}No hay en inglés · se puso español latino"


def test_reasons_are_plain_words():
    """10: sin jerga ni nombres de servicios en la línea ámbar."""
    source = (ROOT / "watch" / "playback.py").read_text(encoding="utf-8")
    assert "no está disponible" in source and "no dejó bajar {" not in source


def test_track_toasts_count_icons_as_words():
    """7: el aviso de una pista dura 2,5 s; un ícono o una bandera cuentan como palabra al medir cuánto se lee."""
    assert player_ui.toast_seconds("{cc}{flag:mx}Español latino", player_ui.TRACK_CHANGE) == player_ui.TRACK_CHANGE
    with_marks = player_ui.toast_seconds("{audio}{flag:mx}Español latino\n{cc}{flag:us}Inglés", 0)
    without = player_ui.toast_seconds("Español latino Inglés", 0)
    assert with_marks > without


# --- lo que se ve -----------------------------------------------------------------------------------------------------
def test_the_veil_hugs_the_text():
    """15: el velo, pegado al texto (no una losa en la esquina): una sombra por renglón (`_row_spans`) con poco sobrante,
    que sigue el largo de cada renglón y nunca toca la orilla de la pantalla."""
    assert max(notice.VEIL_REACHES) <= 60 and min(notice.VEIL_REACHES) >= 8
    message = "{audio}{flag:us}Inglés\n{cc}{flag:mx}Español latino\n{dot}No hay en español · se puso inglés"
    box = notice.layout(notice.message_lines(message))
    spans = notice._row_spans(box)
    assert len(spans) == len(box.rows)
    widths = [x1 - x0 for x0, _, x1, _ in spans]
    assert len(set(round(w) for w in widths)) == 3  # cada renglón, su largo: no una caja del más ancho
    reach = max(notice.VEIL_REACHES)
    assert min(y0 for _, y0, _, _ in spans) - reach > 0  # no sube hasta la orilla de arriba
    assert max(x1 for _, _, x1, _ in spans) + reach < canvas.W  # ni se pega a la derecha
    for (x0, y0, _x1, y1), row in zip(spans, box.rows, strict=True):
        assert x0 <= row.x and y0 < row.cy < y1  # cubre su texto


def test_track_icons_form_a_column_and_the_amber_gap_shows():
    """16 y 18: las pistas como una leyenda (los íconos y el punto ámbar en una columna, los nombres desde la misma orilla);
    antes del renglón ámbar, un respiro que se ve."""
    message = "{audio}{flag:us}Inglés\n{cc}{flag:mx}Español latino\n{dot}No hay en español · se puso inglés"
    box = notice.layout(notice.message_lines(message))
    assert len({round(row.x, 1) for row in box.rows}) == 1  # los nombres desde la misma orilla
    rights = [row.mark_x + notice._mark_size(row.mark, row.line.size)[0] for row in box.rows]
    assert max(rights) - min(rights) < 1  # el punto, a la orilla derecha de la columna: tan cerca de su texto como un ícono
    amber = box.rows[-1].line.pieces[0]
    assert amber.weight == "semi" and amber.color == canvas.NEXT  # 10: en seminegrita
    assert .25 <= notice.DOT <= .3
    gaps = [b.cy - a.cy for a, b in zip(box.rows, box.rows[1:], strict=False)]
    assert notice.WARN_GAP >= 18 and gaps[1] - gaps[0] > 0
    assert notice.ICON >= .85 and notice.ICON_STROKE > 1
    ass = player_ui.toast_ass(message)
    assert ass.count(canvas.SHADE) > 3  # los íconos llevan su halo, como las letras


def test_wrapped_lines_have_no_trailing_space():
    canvas.set_canvas(1440, 1080)
    canvas.set_text_size("xlarge")
    lines = notice.message_lines("Una frase bastante larga que no cabe en un solo renglón de la pantalla angosta con letra "
                                 "muy grande · y sigue con más palabras para que tenga que bajar")
    for line in notice._wrap(lines[-1], 600):
        last = line.pieces[-1]
        assert not isinstance(last, mentions.Span) or last.text == last.text.rstrip()


def test_pad_glyphs_read():
    """17: la cruceta, la cruz tenue a la vista y el brazo que cuenta lleno; la letra de un botón, más grande y seminegrita."""
    from orbital.player_ui import draw
    assert abs(draw.DPAD_SIZE * 12.8 / 16 - .70) < .02
    cross, arm = draw.dpad(0, 0, 32, ("left",)).splitlines()
    assert canvas.SOFT in cross and canvas.TEXT in arm and arm.count("m ") == 1  # la cruz gris, el brazo blanco, nada adentro
    assert draw.FACE_LETTER >= .5
    ass, _ = draw.glyph(0, 50, "Y", 40)
    assert "\\fs" + str(round(round(40 * draw.FACE_LETTER) * canvas.FS)) in ass and canvas.FONT_SEMI in ass


@pytest.mark.parametrize("size", ["normal", "xlarge"])
def test_the_volume_goes_below_the_notice(size):
    """4: con un aviso arriba a la derecha, el volumen baja bajo su orilla medida (letra normal y muy grande); si no caben,
    `volume_top` dice None (el aviso se quita)."""
    canvas.set_text_size(size)
    message = "{audio}{flag:us}Inglés\n{cc}{flag:mx}Español latino\n{dot}No hay en español · se puso inglés"
    bottom = player_ui.toast_bottom(message)
    top = player_ui.volume_top(bottom)
    assert top is not None and top >= bottom
    assert player_ui.volume_top(900) is None


# --- segunda ronda de crítica (15 dic 2026) ---------------------------------------------------------------------------
def test_no_subtitles_in_your_language_goes_in_the_tracks_notice():
    """1: «No hay en español · hay en inglés» va en el renglón ámbar bajo «Sin subtítulos», no en otro aviso que las tapa;
    con una razón del audio, manda esa (un solo renglón ámbar)."""
    fake = _Fake([{**LATINO, "selected": True}])
    fake._sub_auto = {"playback": fake.current, "said": "No hay en español · hay en inglés"}
    segment = _segment()
    fake.segment = segment
    fake._tracks_for = (segment, None)
    assert fake._tracks_coming()  # todavía no las dicen: el aviso de subtítulos espera a ir con ellas
    fake._say_tracks(segment, None)
    lines = fake.said[-1][0].split("\n")
    assert lines[1:] == ["{cc}{soft}Sin subtítulos", "{dot}No hay en español · hay en inglés"] and fake.said[-1][1] == 6.0
    assert fake._tracks_coming()  # a la vista
    fake._tracks_notice(_segment(), "No hay latino")
    assert [ln for ln in fake.said[-1][0].split("\n") if ln.startswith("{dot}")] == ["{dot}No hay latino · se puso español latino"]
    source = (ROOT.parent / "orbital" / "player_subs_more.py").read_text(encoding="utf-8")
    assert "_tracks_coming" in source  # el aviso suelto se salta mientras las pistas vienen o se ven


def test_a_late_toast_does_not_eat_the_resume_notice():
    fake = _Fake([{**LATINO, "selected": True}])
    fake.TRACKS_NOTICE = .1
    segment = _segment(start=600)
    fake.segment = segment
    fake._say_tracks(segment, None)
    fake.toast("Algo más", .2)
    import time
    fake._toast_reach = (None, time.monotonic() + .2)
    assert _wait(lambda: fake.said[-1][0] == _Lifecycle.RESUME_NOTICE)


def test_subtitles_that_follow_an_audio_change_are_said_when_they_land():
    """2: con un cambio de audio, los subtítulos de internet que bajan se dicen al llegar, con los dos renglones."""
    fake = _Fake([{**ENGLISH, "selected": True}])
    fake.background = lambda work: work()
    fake._safe = staticmethod(lambda fn, *a: fn(*a))
    fake._subs_job = _Tracks._subs_job.__get__(fake)
    landed = []

    def work():
        assert fake._subs_pending()
        fake._say_audio(ENGLISH, None)  # dicho mientras bajan: solo el audio
        landed.append(fake.said[-1][0])
        fake.tracks = [{**ENGLISH, "selected": True}, {**SUB_ES, "selected": True}]
    fake._subs_job(work)
    assert landed == ["{audio}{flag:us}Inglés"]
    assert fake.said[-1][0].split("\n") == ["{audio}{flag:us}Inglés", "{cc}{flag:esmx}Español"]


def test_two_downloads_each_keep_their_token():
    """6: una bajada que termina no borra a otra que sigue."""
    fake = _Fake([{**ENGLISH, "selected": True}])
    held = []
    fake.background = lambda work: held.append(work)
    fake._safe = staticmethod(lambda fn, *a: fn(*a))
    fake._subs_job = _Tracks._subs_job.__get__(fake)
    fake._subs_job(lambda: None)
    fake._subs_job(lambda: None)
    held.pop()()
    assert fake._subs_pending()
    held.pop()()
    assert not fake._subs_pending()


def test_a_reason_before_the_notice_is_kept_and_resume_does_not_repeat_it():
    """3 y 4: la razón que llega antes de que se digan las pistas no se pierde; al continuar, sin la razón todavía, no se
    repiten (y si llega la misma de antes, tampoco)."""
    fake = _Fake([{**ENGLISH, "selected": True}])
    segment = _segment()
    fake.segment = segment
    fake._tracks_for = (segment, None)  # lo pone `_started` antes de preguntar
    assert fake.tracks_reason("tt1", "El latino tarda en llegar")
    fake._say_tracks(segment, None)
    assert fake.said[-1][0].endswith("{dot}El latino tarda en llegar · se puso inglés")
    fake.said.clear()
    again = _segment(start=900)
    fake.segment = again
    fake._tracks_for = (again, None)
    fake._say_tracks(again, None)
    assert [t for t, _ in fake.said] == [_Lifecycle.RESUME_NOTICE]  # sin razón todavía: no se repiten
    assert fake.tracks_reason("tt1", "El latino tarda en llegar")
    assert [t for t, _ in fake.said] == [_Lifecycle.RESUME_NOTICE]  # la misma de antes: tampoco


def test_giving_up_waits_while_you_choose_another_version():
    """5: con Versión abierta, el reproductor no se cierra a los 4 s; sin quién ofrezca versiones, no se nombra Y."""
    import orbital.player.lifecycle as lifecycle
    timers = []
    quits = []
    fake = SimpleNamespace(segment="s", menu="versión", _quit=lambda: quits.append(1))
    real = lifecycle._timer
    lifecycle._timer = lambda seconds, fn: timers.append(fn)
    try:
        _Lifecycle._quit_soon(fake, "s")
        timers.pop()()
        assert not quits and timers  # espera
        fake.menu = None
        timers.pop()()
        assert quits == [1]
    finally:
        lifecycle._timer = real
    source = (ROOT / "player" / "lifecycle.py").read_text(encoding="utf-8")
    assert '"No abrió ninguna versión · {Y:Versión} para elegir otra" if getattr(self, "versions_provider", None)' in source

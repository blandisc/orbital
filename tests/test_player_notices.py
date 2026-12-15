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
    """El velo de la esquina deja el blanco, el gris claro y el ámbar ≥ 4,6:1 sobre una escena blanca, y el turquesa de los
    íconos ≥ 3:1 (como los paneles: CL-C)."""
    behind = tuple(255 * (1 - notice.VEIL) for _ in range(3))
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
    assert said[-1][0].split("\n")[-1] == "{dot}No hay en español · se puso inglés con subtítulos"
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

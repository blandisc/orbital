"""El aviso del reproductor: una sola pieza para todo lo que avisa encima del video (Fernando, 15 dic 2026: «pule los
anuncios… para que todos sean del mismo estilo», y PI-C, «sin caja, como un título», arriba a la derecha).

Sin caja: renglones grandes alineados a la derecha (o al centro, el de «Cargando»), sobre un velo negro difuminado en la
esquina (no una caja) y con un halo oscuro detrás de cada letra, para que se lean sobre una escena blanca. El primer
renglón en seminegrita (`TITLE`), lo demás en el gris claro (`DETAIL`); lo que no es lo que pediste, en ámbar con su punto.
Los botones, íconos y banderas son fichas del texto (`mentions`): «{Y:Versión}», «{cc}{flag:mx} Español».

La usan los avisos (`overlays.toast_ass`, que es lo que pinta `PlayerScreen.toast`), las pistas al empezar y al cambiar
(PI-C, por `toast`) y la espera de carga (`overlays.buffer_ass`). `tests/test_player_notices.py` cuida que no haya otra."""

from __future__ import annotations

import math
import re
from dataclasses import dataclass

from .. import flags
from . import canvas
from .canvas import FONT, FONT_SEMI, LIVE, MARGIN, NEXT, SHADE, SOFT, TEXT, TYPE_LG, TYPE_XL, H
from .draw import _alpha, _shape, circle, fit, glyph, icon, ring, rrect_path, text
from .labels import esc
from .mentions import Key, Mark, Piece, Span, has_buttons, line_px, measure, pieces, plain, resolve

TITLE, DETAIL = TYPE_XL, TYPE_LG  # como un título (PI-C: ~44 px a 1080) y lo de abajo un paso menos

NOTICE_Y = 124  # el primer renglón de arriba, bajo la hora (a la misma altura la tapaba)

VEIL = .70  # lo oscuro del velo detrás del texto (con el halo de cada letra): el gris claro sobre una escena blanca, ≥ 4,6:1 (como los paneles)
# El velo son capas que se apilan, cada una más grande y más difuminada: lo más oscuro detrás del texto y se desvanece hacia
# afuera sin orilla (una sola capa se veía como una caja borrosa). Cuánto sobra cada una alrededor del texto.
VEIL_REACHES = (24, 48, 76, 108)
HALO = (3, 5, .55)  # el halo de cada letra: su grosor, su difuminado y lo oscuro (como `text-shadow`)
LINE_GAP, WARN_GAP = 6, 12
MARK_DROP = .04  # botones, íconos y banderas un poco abajo del centro de la línea: donde el ojo ve el centro de las letras  # entre renglones; antes del de ámbar, un poco más


@dataclass
class Line:
    pieces: list[Piece]
    size: int


def lines_of(message: str) -> tuple[str, str]:
    """Título y detalle de un aviso, con la misma regla de la interfaz (toast.js · linesOf): sin punto final; se parte por el
    primer « · » si es largo o si nombra un botón (lo que se hace va siempre en el detalle), si no por la primera frase y,
    si es largo, por «Algo: lo demás»."""
    def tidy(t: str) -> str:
        t = " ".join(str(t or "").split())
        return t[:-1] if t.endswith(".") and not t.endswith("..") else t
    text_ = tidy(message)
    if " · " in text_ and (len(plain(text_)) > 48 or has_buttons(text_)):
        title, rest = text_.split(" · ", 1)
        return title, tidy(rest)
    m = re.match(r"^(.{4,64}?(?:[.?!]|…))\s+(\S.*)$", text_)
    if m and not has_buttons(m.group(1)):
        rest = tidy(m.group(2))
        return tidy(m.group(1)), rest[:1].upper() + rest[1:]
    colon = text_.find(": ")
    if len(plain(text_)) > 48 and 0 < colon <= 48 and not has_buttons(text_[:colon]):
        rest = text_[colon + 2:]
        return text_[:colon], rest[:1].upper() + rest[1:]
    return text_, ""


# --- medidas de cada pieza ---------------------------------------------------------------------------------------------
GLYPH_RIM = 2  # el contorno de color del glifo (`draw.glyph`, \bord2) se pinta por fuera de lo que mide


def glyph_size(size: int) -> int:
    return round(line_px(size) * .8)


def _mark_size(name: str, size: int) -> tuple[float, float]:
    """(ancho, alto) de un ícono, una bandera, el punto o el anillo, del alto de la letra."""
    lp = line_px(size)
    if name.startswith("flag:"):
        h = round(lp * .62)
        return h * flags.W / flags.H, h
    if name == "dot":
        return round(lp * .22), round(lp * .22)
    if name.startswith("ring:"):
        return round(lp * .86), round(lp * .86)
    return round(lp * .8), round(lp * .8)  # un ícono


def _air(size: int, a: Piece, b: Piece) -> float:
    """El aire entre dos piezas que no son texto seguido: un botón lleva un poco más que un espacio (y su contorno); un ícono
    o una bandera, un tercio de la letra; el punto, un poco menos."""
    lp = line_px(size)
    if isinstance(a, Key) or isinstance(b, Key):
        return round(.27 * lp + GLYPH_RIM, 1)
    if isinstance(a, Mark) and a.name == "dot":
        return round(.24 * lp, 1)
    return round(.3 * lp, 1)


def _runs(line: list[Piece]) -> list[list[Span] | Key | Mark]:
    """Junta el texto seguido (un solo evento ASS con su cambio de letra en medio: el espacio lo pone libass) y deja aparte
    lo demás. Sin espacios en las orillas de un botón, un ícono o una bandera: su aire es `_air`."""
    runs: list[list[Span] | Key | Mark] = []
    for piece in line:
        if not isinstance(piece, Span):
            if runs and isinstance(runs[-1], list):
                last = runs[-1][-1]
                runs[-1][-1] = Span(last.text.rstrip(), last.weight, last.color)
            runs.append(piece)
            continue
        value = piece.text.lstrip() if runs and not isinstance(runs[-1], list) else piece.text
        if not value:
            continue
        if runs and isinstance(runs[-1], list) and (runs[-1][-1].weight, runs[-1][-1].color) == (piece.weight, piece.color):
            runs[-1][-1] = Span(runs[-1][-1].text + value, piece.weight, piece.color)  # la misma letra: un solo pedazo
        elif runs and isinstance(runs[-1], list):
            runs[-1].append(Span(value, piece.weight, piece.color))
        else:
            runs.append([Span(value, piece.weight, piece.color)])
    return [r for r in runs if not isinstance(r, list) or any(s.text.strip() for s in r)]


def _run_width(run: list[Span] | Key | Mark, size: int) -> float:
    if isinstance(run, Key):
        return glyph(0, 0, run.label, glyph_size(size))[1]
    if isinstance(run, Mark):
        return _mark_size(run.name, size)[0]
    return sum(measure(s.text, size, s.weight) for s in run)


def line_width(line: list[Piece], size: int) -> float:
    """Lo que mide un renglón: el texto medido con la letra de verdad, cada pieza con su ancho y su aire."""
    runs = _runs(line)
    total = sum(_run_width(r, size) for r in runs)
    for a, b in zip(runs, runs[1:], strict=False):
        if not (isinstance(a, list) and isinstance(b, list)):
            total += _air(size, a if not isinstance(a, list) else Span(""), b if not isinstance(b, list) else Span(""))
    return total + GLYPH_RIM * sum(isinstance(r, Key) for r in runs[:1] + runs[-1:])  # su contorno, en la orilla


# --- que quepa sin cortar -----------------------------------------------------------------------------------------------
def _wrap(line: Line, room: float) -> list[Line]:
    """Un renglón que no cabe en `room` baja en más renglones, entre palabras (nada se corta). Un botón, un ícono o una
    bandera nunca se separan de la palabra que les sigue."""
    if line_width(line.pieces, line.size) <= room:
        return [line]
    words: list[list[Piece]] = []
    glue = False  # lo siguiente se pega a lo de antes (después de una ficha)
    for piece in line.pieces:
        if not isinstance(piece, Span):
            (words[-1].append(piece) if words and glue else words.append([piece]))
            glue = True
            continue
        for i, chunk in enumerate(re.split(r"(?<= )", piece.text)):
            if not chunk:
                continue
            if words and (glue or (i == 0 and not piece.text[:1].isspace() and not chunk.startswith(" "))):
                words[-1].append(Span(chunk, piece.weight, piece.color))
            else:
                words.append([Span(chunk, piece.weight, piece.color)])
            glue = False
    out, current = [], []
    for word in words:
        if current and line_width([*current, *word], line.size) > room:
            out.append(Line(current, line.size))
            current = []
        current = [*current, *word]
    if current:
        out.append(Line(current, line.size))
    for one in out:  # una sola palabra más ancha que el renglón (un nombre de archivo): con «…»
        if line_width(one.pieces, one.size) > room and isinstance(one.pieces[-1], Span):
            last = one.pieces[-1]
            rest = line_width(one.pieces[:-1], one.size)
            one.pieces[-1] = Span(fit(last.text, one.size, max(0.0, room - rest), last.weight), last.weight, last.color)
    return out


# --- los renglones de un aviso ------------------------------------------------------------------------------------------
def message_lines(message: str, *, lead: list[Piece] | None = None) -> list[Line]:
    """Los renglones de un aviso. Con «\\n», uno por renglón (las pistas: «{audio}…\\n{cc}…\\n{dot}No hay latino…»); si no,
    título y detalle (`lines_of`): en un renglón si caben en la mitad de la pantalla, si no, en dos. `lead`: lo que va
    antes del título (el anillo de «Cargando»). Con el dedo, los botones en palabras (`mentions.resolve`)."""
    message = str(message or "")
    if "\n" in message:
        out = []
        for raw in message.split("\n"):
            said = resolve(raw)
            if not said.strip():
                continue
            if said.startswith("{dot}"):
                out.append(Line(pieces(said, "regular", NEXT), DETAIL))
            else:
                out.append(Line(pieces(said, "semi", TEXT, soft=SOFT), TITLE))
        return out
    title, detail = (resolve(part) for part in lines_of(message))
    title, detail = (title, detail) if title.strip() else (detail, "")
    if not title.strip():
        return []
    head = [*(lead or []), *pieces(title, "semi", TEXT, soft=SOFT)]
    if not detail:
        return [Line(head, TITLE)]
    one = [*head, Span(" · ", "regular", SOFT), *pieces(detail, "regular", SOFT)]
    if line_width(one, TITLE) <= canvas.W / 2:  # Fernando, 15 dic 2026: «no deberías tener dobles líneas cuando no sea…»
        return [Line(one, TITLE)]
    return [Line(head, TITLE), Line(pieces(detail, "regular", SOFT), DETAIL)]


# --- dibujar ------------------------------------------------------------------------------------------------------------
def _halo(ass: str) -> str:
    """La misma letra, transparente, con un contorno negro difuminado: la sombra que la despega de una escena clara."""
    width, blur, dark = HALO
    return (ass.replace("\\bord0\\shad0", f"\\bord{width}\\shad0\\blur{blur}\\3c{SHADE}\\3a&H{_alpha(dark)}&", 1)
            .replace("\\1a&H00&", "\\1a&HFF&", 1))


def _draw_mark(name: str, x: float, cy: float, size: int) -> list[str]:
    w, h = _mark_size(name, size)
    if name.startswith("flag:"):
        code = name[5:]
        if code not in flags.FLAGS:
            return []
        return [_shape(rrect_path(x - 1.5, cy - h / 2 - 1.5, w + 3, h + 3, 4), SHADE, _alpha(.35), blur=2),
                *flags.ass(code, x, cy - h / 2, h)]
    if name == "dot":
        return [circle(x + w / 2, cy, w / 2, NEXT)]
    if name.startswith("ring:"):
        try:
            fraction = max(0.0, min(1.0, float(name[5:])))
        except ValueError:
            fraction = 0.0
        r = w / 2
        thick = max(3.0, r * .18)
        return [ring(x + r, cy, r, thick, 1.0, TEXT, "C0"), ring(x + r, cy, r, thick, fraction, TEXT) if fraction > .005 else ""]
    return [icon(name, x + w / 2, cy, w, LIVE)]


def draw_line(x: float, cy: float, line: list[Piece], size: int) -> list[str]:
    """Un renglón desde `x` (su orilla izquierda), centrado en `cy`: el texto con su halo, los botones del alto del texto,
    los íconos en turquesa y las banderas."""
    out: list[str] = []
    runs = _runs(line)
    x += GLYPH_RIM if runs and isinstance(runs[0], Key) else 0
    for i, run in enumerate(runs):
        if i and not (isinstance(run, list) and isinstance(runs[i - 1], list)):
            prev = runs[i - 1]
            x += _air(size, prev if not isinstance(prev, list) else Span(""), run if not isinstance(run, list) else Span(""))
        if isinstance(run, Key):
            shape, w = glyph(x, cy + line_px(size) * MARK_DROP, run.label, glyph_size(size))
            out.append(shape)
            x += w
            continue
        if isinstance(run, Mark):
            out += [m for m in _draw_mark(run.name, x, cy + line_px(size) * MARK_DROP, size) if m]
            x += _mark_size(run.name, size)[0]
            continue
        first = run[0]
        body = esc(first.text) + "".join(
            f"{{\\fn{FONT_SEMI if s.weight == 'semi' else FONT}\\1c{s.color}}}{esc(s.text)}" for s in run[1:])
        crisp = text(x, cy, body, size, first.color, weight=first.weight, align=4)
        out += [_halo(crisp), crisp]
        x += _run_width(run, size)
    return out


def draw(lines: list[Line], *, align: str = "right", top: float = NOTICE_Y, middle: float | None = None) -> str:
    """El aviso: los renglones uno bajo otro (a la derecha desde `top`, o al centro de la pantalla en `middle`), sobre su
    velo. Nada se corta: lo que no cabe baja de renglón."""
    room = canvas.W - 2 * MARGIN
    lines = [part for line in lines for part in _wrap(line, room)]
    if not lines:
        return ""
    heights = [line_px(line.size) for line in lines]
    gaps = [0] + [WARN_GAP if isinstance(line.pieces[0], Mark) and line.pieces[0].name == "dot" else LINE_GAP for line in lines[1:]]
    block_h = sum(heights) + sum(gaps)
    widths = [line_width(line.pieces, line.size) for line in lines]
    block_w = max(widths)
    y = top if middle is None else middle - block_h / 2
    right = canvas.W - MARGIN
    layer = 1 - (1 - VEIL) ** (1 / len(VEIL_REACHES))  # todas juntas, `VEIL` detrás del texto
    left = right - block_w if align == "right" else canvas.W / 2 - block_w / 2
    out = []
    for reach in VEIL_REACHES:
        if align == "right":  # contra la esquina: sin orilla arriba ni a la derecha
            # Una cápsula que sale de la esquina (redonda del lado del video, sin esquinas): con su difuminado grande se lee
            # como una sombra que se abre desde la orilla, no como un bloque (15 dic 2026: la caja borrosa se veía pesada).
            h = y + block_h + reach * .7
            veil = rrect_path(left - reach, -reach, canvas.W - left + reach * 2, h + reach, min((h + reach) / 2, block_w / 2 + reach))
        else:
            veil = rrect_path(left - reach, y - reach * .6, block_w + 2 * reach, block_h + 1.2 * reach, reach)
        out.append(_shape(veil, SHADE, _alpha(layer), blur=reach * .7))
    for line, h, gap, w in zip(lines, heights, gaps, widths, strict=True):
        y += gap
        x = right - w if align == "right" else canvas.W / 2 - w / 2
        out += draw_line(x, y + h / 2, line.pieces, line.size)
        y += h
    return "\n".join(out)


def toast_ass(message: str, top: float = NOTICE_Y) -> str:
    """Un aviso arriba a la derecha («Subtítulos» con su bandera, «Esa versión todavía no está en la nube · probando otra…»).
    Vacío si con este modo no queda nada que decir (un atajo de la cruceta, con el dedo)."""
    return draw(message_lines(message), top=top)


def buffer_ass(title: str, detail: str, fraction: float) -> str:
    """La espera de carga, al centro: el anillo que se llena con lo que lleva el búfer y «Cargando» (y, si se alarga, por
    qué y qué hacer), con la misma letra, el mismo velo y el mismo halo que los avisos."""
    fraction = max(0.0, min(1.0, fraction)) if math.isfinite(fraction) else 0.0
    message = f"{title} · {detail}" if detail else title
    lines = message_lines(message, lead=[Mark(f"ring:{fraction:.3f}")])
    return draw(lines, align="center", middle=H / 2)


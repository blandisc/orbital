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

VEIL = .80  # lo oscuro del velo, sumadas sus capas: el gris claro sobre una escena blanca, ≥ 4,6:1 bajo las letras (`veil_under_text`)
# El velo son capas que se apilan, cada una más grande y más difuminada, pegadas al texto: lo más oscuro detrás de las letras y
# se desvanece a poco de ellas (con más, se veía como una losa gris en la esquina). Cuánto sobra cada una alrededor del texto.
VEIL_REACHES = (12, 26, 48)
VEIL_BLUR = 1.0  # el difuminado de cada capa, por lo que sobra
VEIL_BELOW = 1.3  # abajo sobra un poco más: las letras que bajan (g, p, y) no quedan en lo que se desvanece
HALO = (3, 5, .55)  # el halo de cada letra: su grosor, su difuminado y lo oscuro (como `text-shadow`)
LINE_GAP = 6  # entre renglones
WARN_GAP = 18  # antes del renglón en ámbar: un respiro que se ve (lo que no es lo que pediste va aparte)
# Botones, íconos y banderas un poco abajo del centro de la línea: donde el ojo ve el centro de las letras.
MARK_DROP = .04
DOT = .28  # el punto ámbar, del alto de su línea
ICON = .9  # el ícono de una pista, del alto de la línea
ICON_STROKE = 1.35  # su trazo, más grueso que en los paneles: va sobre el video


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
        return round(lp * DOT), round(lp * DOT)
    if name.startswith("ring:"):
        return round(lp * .86), round(lp * .86)
    return round(lp * ICON), round(lp * ICON)  # un ícono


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
    for one in out:  # sin espacios colgando al final de un renglón (corrían el texto a la izquierda)
        while one.pieces and isinstance(one.pieces[-1], Span) and one.pieces[-1].text != one.pieces[-1].text.rstrip():
            last = one.pieces[-1]
            one.pieces[-1] = Span(last.text.rstrip(), last.weight, last.color)
            if not one.pieces[-1].text:
                one.pieces.pop()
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
                out.append(Line(pieces(said, "semi", NEXT), DETAIL))  # en seminegrita: se lee a 32 px sobre el video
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
    return [_halo_icon(icon(name, x + w / 2, cy, w, SHADE, _alpha(HALO[2]), weight=ICON_STROKE)),
            icon(name, x + w / 2, cy, w, LIVE, weight=ICON_STROKE)]


def _halo_icon(ass: str) -> str:
    """El mismo ícono en negro, con un contorno difuminado: el halo de las letras, también detrás de sus trazos."""
    width, blur, dark = HALO
    return re.sub(r"\\bord([\d.]+)\\shad0",
                  lambda m: f"\\3c{SHADE}\\3a&H{_alpha(dark)}&\\bord{float(m.group(1)) + width:g}\\shad0\\blur{blur}", ass)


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


LEGEND_MARKS = ("audio", "cc", "dot")  # los renglones de las pistas: su ícono (o el punto ámbar) en una columna


@dataclass
class Row:
    """Un renglón ya acomodado: desde `x`, centrado en `cy`; `mark`, la ficha de la columna de los íconos (pistas)."""
    x: float
    cy: float
    line: Line
    mark: str = ""
    mark_x: float = 0.0


@dataclass
class Layout:
    rows: list[Row]
    left: float
    top: float
    width: float
    height: float


def _legend(lines: list[Line]) -> bool:
    """Las pistas («{audio}…», «{cc}…», «{dot}…»): una leyenda, con los íconos en columna a la izquierda del bloque."""
    return len(lines) > 1 and all(line.pieces and isinstance(line.pieces[0], Mark) and line.pieces[0].name in LEGEND_MARKS
                                  for line in lines)


def layout(lines: list[Line], *, align: str = "right", top: float = NOTICE_Y, middle: float | None = None) -> Layout | None:
    """Dónde va cada renglón. A la derecha, el bloque contra la orilla derecha y cada renglón alineado a la derecha; las
    pistas, como una leyenda: el bloque a la derecha, pero sus renglones desde la misma orilla izquierda, con los íconos (y el
    punto ámbar) en una columna y las banderas en otra. Al centro (la espera de carga), cada renglón centrado."""
    room = canvas.W - 2 * MARGIN
    legend = align == "right" and _legend(lines)
    slot = _mark_size("audio", TITLE)[0] + round(.3 * line_px(TITLE), 1) if legend else 0.0
    placed: list[tuple[Line, str]] = []
    for line in lines:
        if legend:
            mark, rest = line.pieces[0].name, Line(line.pieces[1:], line.size)
            for i, part in enumerate(_wrap(rest, room - slot)):
                placed.append((part, mark if i == 0 else ""))
        else:
            placed += [(part, "") for part in _wrap(line, room)]
    placed = [(line, mark) for line, mark in placed if line.pieces or mark]
    if not placed:
        return None
    heights = [line_px(line.size) for line, _ in placed]
    gaps = [0.0] + [WARN_GAP if mark == "dot" or (not legend and line.pieces and isinstance(line.pieces[0], Mark)
                                                  and line.pieces[0].name == "dot") else LINE_GAP
                     for line, mark in placed[1:]]
    widths = [slot + line_width(line.pieces, line.size) for line, _ in placed]
    block_w, block_h = max(widths), sum(heights) + sum(gaps)
    y = top if middle is None else middle - block_h / 2
    right = canvas.W - MARGIN
    left = right - block_w if align == "right" else canvas.W / 2 - block_w / 2
    rows, at = [], y
    for (line, mark), h, gap, w in zip(placed, heights, gaps, widths, strict=True):
        at += gap
        x = left + slot if legend else right - w if align == "right" else canvas.W / 2 - w / 2
        icon_w = _mark_size("audio", TITLE)[0]
        # Los íconos llenan su columna; el punto va a su orilla derecha, a la misma distancia de su texto que un ícono de su
        # bandera.
        mark_x = left + icon_w - _mark_size(mark, line.size)[0] if mark else 0.0
        rows.append(Row(x, at + h / 2, line, mark, mark_x))
        at += h
    return Layout(rows, left, y, block_w, block_h)


def _row_spans(box: Layout) -> list[tuple[float, float, float, float]]:
    """(izquierda, arriba, derecha, abajo) del texto de cada renglón, con la columna de íconos de una leyenda."""
    spans = []
    for row in box.rows:
        h = line_px(row.line.size)
        x0 = box.left if row.mark else row.x
        spans.append((x0, row.cy - h / 2, row.x + line_width(row.line.pieces, row.line.size), row.cy + h / 2))
    return spans


def veil_under_text() -> float:
    """Lo oscuro del velo en el peor punto bajo las letras (la orilla del bloque de texto), sumando sus capas: cada capa
    difuminada (una gaussiana de `reach × VEIL_BLUR`) cubre ahí Φ(reach / difuminado) de lo suyo. Es lo que se mide contra la
    escena blanca en las pruebas."""
    layer = 1 - (1 - VEIL) ** (1 / len(VEIL_REACHES))
    cover = .5 * (1 + math.erf((1 / VEIL_BLUR) / math.sqrt(2)))
    clear = 1.0
    for _ in VEIL_REACHES:
        clear *= 1 - layer * cover
    return 1 - clear


def bottom(box: Layout | None) -> float | None:
    """Hasta dónde llega un aviso (con su velo), para que el volumen se acomode debajo."""
    return None if box is None else box.top + box.height + VEIL_REACHES[0] * VEIL_BELOW


def draw(lines: list[Line], *, align: str = "right", top: float = NOTICE_Y, middle: float | None = None) -> str:
    """El aviso: los renglones uno bajo otro (a la derecha desde `top`, o al centro de la pantalla en `middle`), sobre su
    velo. Nada se corta: lo que no cabe baja de renglón."""
    box = layout(lines, align=align, top=top, middle=middle)
    if box is None:
        return ""
    layer = 1 - (1 - VEIL) ** (1 / len(VEIL_REACHES))  # todas juntas, `VEIL` detrás del texto
    out = []
    for reach in VEIL_REACHES:  # una sombra por renglón (juntas en una figura): sigue la forma del texto, nunca una caja
        paths = []
        for i, (x0, y0, x1, y1) in enumerate(_row_spans(box)):
            below = reach * (VEIL_BELOW if i == len(box.rows) - 1 else 1)
            h = y1 - y0 + reach + below
            paths.append(rrect_path(x0 - reach, y0 - reach, x1 - x0 + 2 * reach, h, h / 2))
        out.append(_shape(" ".join(paths), SHADE, _alpha(layer), blur=reach * VEIL_BLUR))
    for row in box.rows:
        if row.mark:
            out += [m for m in _draw_mark(row.mark, row.mark_x, row.cy + line_px(row.line.size) * MARK_DROP, row.line.size) if m]
        out += draw_line(row.x, row.cy, row.line.pieces, row.line.size)
    return "\n".join(out)


def toast_ass(message: str, top: float = NOTICE_Y) -> str:
    """Un aviso arriba a la derecha («Subtítulos» con su bandera, «Esa versión todavía no está en la nube · probando otra…»).
    Vacío si con este modo no queda nada que decir (un atajo de la cruceta, con el dedo)."""
    return draw(message_lines(message), top=top)


def toast_bottom(message: str, top: float = NOTICE_Y) -> float | None:
    """Hasta dónde baja ese aviso arriba a la derecha (None si no dibuja nada)."""
    return bottom(layout(message_lines(message), top=top))


def buffer_ass(title: str, detail: str, fraction: float) -> str:
    """La espera de carga, al centro: el anillo que se llena con lo que lleva el búfer y «Cargando» (y, si se alarga, por
    qué y qué hacer), con la misma letra, el mismo velo y el mismo halo que los avisos."""
    fraction = max(0.0, min(1.0, fraction)) if math.isfinite(fraction) else 0.0
    message = f"{title} · {detail}" if detail else title
    lines = message_lines(message, lead=[Mark(f"ring:{fraction:.3f}")])
    return draw(lines, align="center", middle=H / 2)


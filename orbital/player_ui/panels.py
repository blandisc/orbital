"""Los paneles: pistas de audio y subtítulos, Más, versiones y episodios."""

from __future__ import annotations

from dataclasses import dataclass, field

from .. import flags
from . import canvas, tint
from .canvas import (
    FLAG_GAP,
    FLAG_H,
    LIVE,
    MARGIN,
    MUTED,
    NEXT,
    ON_LIGHT,
    RADIUS_CARD,
    SHADE,
    SOFT,
    TEXT,
    TYPE_MD,
    TYPE_SM,
    H,
    targets,
)
from .draw import _shape, fit, glass, gradient, hints, hints_width, icon, rrect, text, text_width, wrap
from .hud import pills, pills_width
from .labels import clock, esc, sub_kind, track_labels


# --- panel de columnas (X: Audio · Subtítulos · Tamaño; Y: Episodios · Versión) ------------------------------------
@dataclass
class Column:
    key: str  # "audio" | "sub" | "size" | "episodes" | "source" | "playback"
    options: list[dict] = field(default_factory=list)  # {"label", "action", "current", "hint"?, "progress"?}
    index: int = 0
    top: int = 0  # primera fila a la vista: la lista solo se desplaza cuando el foco llega al borde
    cell: int = 0  # en una cuadrícula (Versión: un renglón por idioma), la casilla enfocada del renglón
    pages: list[dict] = field(default_factory=list)  # Episodios: una por temporada, {"label": "T5", "options": […]}
    page: int = 0  # la temporada a la vista (LB/RB)

    def turn(self, step: int) -> bool:
        """Episodios: LB/RB, otra temporada (en la que estás viendo, el foco va al que ves). False si no hay más."""
        if not 0 <= self.page + step < len(self.pages):
            return False
        self.page += step
        self.options = self.pages[self.page]["options"]
        self.index = next((i for i, o in enumerate(self.options) if o.get("current")), 0)
        self.top = 0
        return True

    @property
    def grid(self) -> bool:
        """Cada opción es un renglón con casillas (Versión: idioma × calidad); ◀ ▶ recorre las casillas."""
        return bool(self.options) and "cells" in self.options[0]

    @property
    def chosen(self) -> dict | None:
        """Lo que elige A: la opción enfocada o, en una cuadrícula, su casilla enfocada."""
        if not self.options:
            return None
        option = self.options[self.index]
        if not self.grid:
            return option
        cells = option["cells"]
        return cells[min(self.cell, len(cells) - 1)] if cells else None


@dataclass
class Panel:
    kind: str  # "tracks" (X) | "more" (Y)
    columns: list[Column] = field(default_factory=list)
    col: int = 0  # columna enfocada

    @property
    def column(self) -> Column:
        return self.columns[self.col]

    @property
    def options(self) -> list[dict]:  # la columna enfocada (para quien solo mira una lista)
        return self.column.options

    @property
    def index(self) -> int:
        return self.column.index

    def find(self, key: str) -> Column | None:
        return next((c for c in self.columns if c.key == key), None)


TAB_NAMES = {"audio": "Audio", "sub": "Subtítulos", "look": "Cómo se ven", "episodes": "Episodios",
             "source": "Versión", "playback": "Reproducción", "category": "Categoría", "channels": "Canales",
             "seek": "Adelantar", "volume": "Volumen", "episode": "Episodio"}

PANEL_ROWS = 6  # filas visibles por columna; el resto se desplaza con el foco

# Dónde empieza el panel (X, Y): 40 más arriba que antes, que la sexta fila terminaba en 998 y la fila de abajo (botones,
# la nota de Versión, «Cerrar» con el dedo desde 986) empezaba ahí mismo: se encimaban (visto en la TV el 2026-10-29).
PANEL_TOP = 520

PANEL_INSET = 36  # el vidrio del panel sale esto de sus columnas (y queda separado de las orillas: «Menú flotante»)

PANEL_BOTTOM = 976  # donde acaba el vidrio: las filas terminan en 958 y abajo van las pistas (1022) o «Cerrar» (986)

GLASS_TOP = PANEL_TOP - 16  # donde empieza el vidrio (y, debajo de él, el velo parejo: CL-C mide el texto contra ese velo)

ROWS_TOP = PANEL_TOP + 84  # la primera fila de cada columna

ROWS_BOTTOM = ROWS_TOP + PANEL_ROWS * 60 - 6  # lo más abajo que llega una fila (958)

# X «Audio y subtítulos» (SI-A, como la tarjeta del iPhone): una sola tarjeta con las pestañas «Audio» y «Subtítulos» arriba
# (con lo puesto debajo: «🇲🇽 Latino», «Solo carteles») y «Aa», que abre «Cómo se ven» (Tamaño y Tiempo) en la misma
# tarjeta; debajo, la lista de la pestaña, sin caja. No va de orilla a orilla: el video sigue a la derecha.
TRACK_TABS = ("audio", "sub")

TRACKS_CARD_W = 1180  # lo ancho de la tarjeta de X a 1080p (crece con el tamaño del texto)

AA_W, AA_H = 76, 48  # el botón «Aa» (crece con el tamaño del texto)

LOOK_ROW_H, LOOK_STEP = 72, 84  # «Cómo se ven»: renglones con su nombre y, debajo, de cuánto es cada paso

# Lo que mide «Cómo se ven» en renglones de lista (su título, Tamaño, Tiempo y, RP-1 c, «Acomodar solo»): 5 × 60 − 6 ≥ 52 +
# 2 × 84 + 72. Siempre el mismo (RP-3 a): el renglón de «Acomodar solo» cambia de texto, nunca de alto, y nada brinca.
LOOK_ROWS = 5


def _veil(top: float = GLASS_TOP) -> list[str]:
    """Un velo corto que oscurece lo de abajo (para que las pistas del pie se lean sobre cualquier escena): parejo desde
    donde empieza el vidrio, así el texto del panel se mide siempre contra lo mismo (`tint.PANEL_VEIL`)."""
    return [gradient(top - 160, top, 255, 110, 10), rrect(0, top, canvas.W, H - top, 0, SHADE, "6E")]


def tracks_rows(panel: Panel) -> int:
    """Los renglones que mide la tarjeta de X: los de su pestaña más larga (no se encoge al pasar de Subtítulos a Audio, como
    el iPhone), y al menos lo que pide «Cómo se ven» (su título y dos renglones)."""
    lists = [len(c.options) for c in panel.columns if c.key in TRACK_TABS]
    return max(LOOK_ROWS, min(PANEL_ROWS, max(lists, default=PANEL_ROWS)))


def panel_ass(panel: Panel, *, playing: bool = True, muted: bool = False, tone: dict | None = None) -> str:
    """Panel abajo, de vidrio fuerte (receta «Menú flotante»): el video sigue arriba. CL-C: el vidrio se tiñe del color de
    lo que ves (`tone`, el de `art_tone`; sin él, el vidrio de siempre) y lo puesto va en turquesa hondo con su ✓; la opción
    enfocada, clara. X («tracks») es la tarjeta de «Audio y subtítulos» (SI-A); Y, el panel de columnas."""
    # Pocas figuras grandes: SHADE_BUDGET.
    targets["panel"] = []
    colors = tint.for_tone(tone)
    tracks = panel.kind == "tracks"
    left = MARGIN - PANEL_INSET
    width = canvas.W - 2 * left
    shift = 0.0  # X: la tarjeta mide lo que trae y crece desde abajo (Y siempre mide sus seis filas)
    if tracks:
        width = min(width, TRACKS_CARD_W * canvas._text_scale)
        shift = (PANEL_ROWS - tracks_rows(panel)) * 60
        if canvas.TOUCH:  # tocar el video arriba o a un lado de la tarjeta la cierra
            targets["panel"] += [(0, 0, canvas.W, GLASS_TOP + shift - 14, "close"),
                                 (left + width + 14, GLASS_TOP + shift, canvas.W - left - width - 14, H, "close")]
    lines = [*_veil(GLASS_TOP + shift), glass(left, GLASS_TOP + shift, width, PANEL_BOTTOM - GLASS_TOP - shift, RADIUS_CARD,
                                              "glass-strong", fill=tint.sheet_fill(colors))]
    if playing or muted:
        label = " · ".join(p for p in ("Sigue reproduciendo" if playing else "", "sin sonido" if muted else "") if p)
        label = label[:1].upper() + label[1:]
        # Un aviso que flota sobre el video: vidrio fuerte (con el de control, sobre una escena blanca no se leía).
        lines += [glass(MARGIN, 64, text_width(label, TYPE_SM, "semi") + 70, 46, 23, "glass-strong"),
                  _shape(f"m {MARGIN + 24} 77 l {MARGIN + 38} 87 l {MARGIN + 24} 97", TEXT),
                  text(MARGIN + 50, 87, label, TYPE_SM, weight="semi", align=4)]
    legend_below: list[tuple[str, str, str]] = []
    if tracks:
        lines += _tracks_card(panel, colors, MARGIN, width - 2 * PANEL_INSET, shift)
    else:
        legend_below = _columns(panel, colors, lines)
    seasons = len(panel.column.pages) > 1  # Episodios con más de una temporada: LB/RB (o sus botones) la cambian
    turn = [("‹ Temporada", "lb"), ("Temporada ›", "rb")] if seasons else []
    keys = [("◀ ▶", "Pestaña" if tracks else "Columna"), ("A", "Elegir"), *([("LB RB", "Temporada")] if seasons else []),
            ("B", "Cerrar")]
    if panel.column.key == "look":  # «Cómo se ven»: ↑↓ tamaño o tiempo, ◀▶ de opción en opción (del borde, a «Subtítulos»)
        keys = [("↑ ↓", "Tamaño o tiempo"), ("◀ ▶", "Opción"), ("A", "Poner"), ("B", "Cerrar")]
        chosen = panel.column.chosen or {}
        if chosen.get("action", ("",))[0] == "autosync":  # «Acomodar solo»: una sola casilla; A solo si puede oír
            keys = [("↑ ↓", "Tamaño o tiempo"), *([("A", chosen.get("verb") or "Acomodar")] if not chosen.get("idle") else []),
                    ("B", "Cerrar")]
    # Lo que queda a la izquierda de los botones de abajo (con el dedo, «‹ Temporada · Temporada › · Cerrar» miden más).
    note_room = canvas.W - 2 * MARGIN - 48 - (pills_width([*turn, ("Cerrar", "close")]) if canvas.TOUCH else hints_width(keys))
    while legend_below and legend_width(legend_below) > note_room:  # 4:3 con la letra más grande: lo de menos uso, fuera
        legend_below.pop()
    if panel.column.key == "source":  # la enfocada en palabras y qué quiere decir «Al instante», donde se elige
        note = "Al instante: tu nube ya la tiene guardada y arranca en segundos. Las demás primero se descargan y pueden tardar."
        if panel.column.grid and panel.column.chosen:
            row, cell = panel.column.options[panel.column.index], panel.column.chosen
            said = " · ".join(p for p in (row["label"], cell["label"], cell["doubt"], cell["hint"], cell["size"],
                                          ADDON_MARKS.get(cell.get("addon") or "", ("",))[0],
                                          "la que ves" if cell.get("current") else "") if p)
            note = said if legend_below else f"{said}      Al instante: tu nube ya la tiene y arranca en segundos"
        room = note_room - (legend_width(legend_below) + 40 if legend_below else 0)
        note = fit(note, TYPE_SM, room) if room >= 160 else ""  # sin lugar (4:3, letra grande), la dice solo la casilla enfocada
        if note:
            lines.append(text(MARGIN, 1022, esc(note), TYPE_SM, MUTED, align=4))
        if legend_below:
            lines += states_legend(legend_below, MARGIN + (text_width(note, TYPE_SM) + 40 if note else 0), 1022)
    elif legend_below:
        lines += states_legend(legend_below, MARGIN, 1022)
    if canvas.TOUCH:
        lines.append(pills([*turn, ("Cerrar", "close")], 986, right=canvas.W - MARGIN, layer="panel"))
    else:
        lines.append(hints(keys, 1022, right=canvas.W - MARGIN))
    return "\n".join(lines)


def _columns(panel: Panel, colors: tint.Colors, lines: list[str]) -> list[tuple[str, str, str]]:
    """Y (y la guía de canales): las columnas lado a lado, cada una con su nombre arriba. Devuelve la leyenda de Versión si
    no cupo en su encabezado (va abajo)."""
    n = len(panel.columns)
    # Fuentes y Episodios más anchas (el detalle de cada fuente, el nombre de cada episodio); Reproducción, la de siempre. La
    # cuadrícula de versiones, la que más: hasta cuatro calidades por idioma.
    weights = [2.0 if column.grid else {"source": 1.4, "episodes": 1.35, "playback": 1.0, "channels": 1.5, "category": .7}
               .get(column.key, 1.0) for column in panel.columns]
    unit = min(520, (canvas.W - 2 * MARGIN - 64 * (n - 1)) / max(1.0, sum(weights)))
    x, legend_below = MARGIN, []
    for c, column in enumerate(panel.columns):
        col_w = unit * weights[c]
        if c:
            x += unit * weights[c - 1] + 64
        active = c == panel.col
        name = TAB_NAMES.get(column.key, column.key)
        if column.pages:  # «Episodios · T5»: la temporada a la vista
            name += f" · {column.pages[column.page]['label']}"
        lines.append(text(x + 18, PANEL_TOP + 40, esc(name), TYPE_SM, TEXT if active else MUTED, weight="semi"))
        if canvas.TOUCH:
            targets["panel"].append((x, PANEL_TOP + 20, col_w, 44, ("column", c)))
        if column.key in ICON_COLUMNS:  # Reproducción: cada renglón con su ícono y su texto entero (dos renglones si hace falta)
            lines += _icon_rows(column, c, x, col_w, active, colors)
            continue
        if column.grid:
            _scroll(column)
            lines += _grid_rows(column, c, x, ROWS_TOP, col_w, active, colors)
            name_w = text_width(name, TYPE_SM, "semi") + 48
            counter = text_width("99 de 99", TYPE_SM) + 24 if len(column.options) > PANEL_ROWS else 0
            legend = legend_items(column.options)
            if legend_width(legend) <= col_w - 36 - name_w - counter:  # en el encabezado si cabe entera; si no, abajo
                lines += states_legend(legend, x + 18 + name_w, PANEL_TOP + 40 + 15)
            else:
                legend_below = legend
        else:
            lines += _list_rows(column, c, x, col_w, active, colors)
        if len(column.options) > PANEL_ROWS:  # en el encabezado, a la derecha: abajo se encimaba con la nota de Fuentes
            lines.append(text(x + col_w - 18, PANEL_TOP + 42, f"{column.index + 1} de {len(column.options)}", TYPE_SM, MUTED, align=9))
    return legend_below


def _scroll(column: Column) -> int:
    """La primera fila a la vista. Antes la lista se recentraba en cada paso de la cruceta (todo brincaba); ahora solo se
    desplaza cuando el foco sale de las filas a la vista."""
    if column.index < column.top:
        column.top = column.index
    elif column.index >= column.top + PANEL_ROWS:
        column.top = column.index - PANEL_ROWS + 1
    column.top = max(0, min(column.top, len(column.options) - PANEL_ROWS))
    return column.top


def _list_rows(column: Column, c: int, x: float, col_w: float, active: bool, colors: tint.Colors,
               top: float = ROWS_TOP) -> list[str]:
    """Una lista de renglones (filas de 54 cada 60: la sexta termina en 958, bien antes de la fila de botones). La enfocada,
    clara; la puesta, en turquesa hondo con su ✓ turquesa (CL-C); las demás, sin caja."""
    first = _scroll(column)
    y, lines = top, []
    if not column.options:
        lines.append(text(x + 18, y + 27, "Nada que elegir aquí", TYPE_MD, MUTED, align=4))
    for i, option in enumerate(column.options[first:first + PANEL_ROWS], start=first):
        focused = active and i == column.index
        current = bool(option.get("current"))
        if focused:
            lines.append(rrect(x, y, col_w, 54, 12, TEXT))
        elif current:
            lines.append(rrect(x, y, col_w, 54, 12, *tint.selected_fill(colors)))
        if canvas.TOUCH:
            targets["panel"].append((x, y, col_w, 54, ("option", c, i)))
        color = ON_LIGHT if focused else (TEXT if current else SOFT)
        if current:  # la palomita, en blanco sobre el turquesa (turquesa sobre turquesa apenas se veía)
            lines.append(text(x + 18, y + 27, "✓", TYPE_MD, ON_LIGHT if focused else TEXT, weight="semi", align=4))
        hint = option.get("hint") or ""
        room = col_w - 70 - (text_width(hint, TYPE_SM) + 20 if hint else 0)
        if hint and room < (col_w - 70) * .45:  # en 4:3 / 16:10 «720p» desaparecía bajo «MediaFusion · 900 MB…»
            room = (col_w - 70) * .45
            hint = fit(hint, TYPE_SM, col_w - 70 - room - 20)
        weight = "semi" if focused or current else "regular"
        left = x + 52
        if option.get("flag"):  # la banderita del idioma, antes de su nombre (como en la interfaz)
            lines += flags.ass(option["flag"], left, y + 27 - FLAG_H / 2, FLAG_H)
            left += FLAG_H * flags.W / flags.H + FLAG_GAP
            room -= left - x - 52
        need = text_width(option["label"], TYPE_MD, weight)
        if hint and need > room:  # el nombre primero: la pista suelta sus datos del final («En otra · 4K» → «En otra»)
            spare = col_w - 70 - (left - x - 52) - need - 20
            shorter = fit(hint, TYPE_SM, spare) if spare > 0 else ""
            if shorter and not shorter.endswith("…"):
                hint, room = shorter, col_w - 70 - (left - x - 52) - text_width(shorter, TYPE_SM) - 20
        lines.append(text(left, y + 27, esc(fit(option["label"], TYPE_MD, room, weight)), TYPE_MD, color, weight=weight, align=4))
        if hint:  # sobre lo puesto, en el gris claro (el gris no se lee sobre el turquesa: `tint.SELECTED_TEXTS`)
            ink = ON_LIGHT if focused else SOFT if current else NEXT if option.get("accent") else MUTED
            lines.append(text(x + col_w - 18, y + 27, esc(hint), TYPE_SM, ink, align=6))
        if option.get("progress"):
            bar_w = col_w - 70
            ink = ON_LIGHT if focused else TEXT
            lines += [rrect(x + 52, y + 47, bar_w, 4, 2, ink, "A0"),
                      rrect(x + 52, y + 47, max(4, bar_w * min(1, option["progress"])), 4, 2, ink)]
        y += 60
    return lines


def tab_detail(column: Column) -> tuple[str, str | None]:
    """Lo que va bajo una pestaña de X: lo puesto («Latino» con su bandera, «Apagados», «Solo carteles»)."""
    on = next((o for o in column.options if o.get("current")), None)
    if on is None:
        return ("Apagados" if column.key == "sub" else "Del video"), None
    return str(on.get("short") or str(on["label"]).split(" · ")[0]), on.get("flag")


def _tracks_card(panel: Panel, colors: tint.Colors, x: float, w: float, shift: float = 0.0) -> list[str]:
    """X (SI-A): arriba las pestañas «Audio» y «Subtítulos», cada una con lo puesto debajo (así se lee qué suena junto a lo
    que lees), y «Aa» a la derecha; debajo, la lista de la pestaña (o «Cómo se ven»). ◀ ▶ van de una a otra, y de
    «Subtítulos» a «Aa»."""
    lines: list[str] = []
    scale = canvas._text_scale
    look = panel.find("look")
    top, rows_top = PANEL_TOP + shift, ROWS_TOP + shift
    aa_w, aa_h = AA_W * scale, AA_H * scale
    tabs = [column for column in panel.columns if column.key in TRACK_TABS]
    room = (w - (aa_w + 48 if look else 0) - 48 * (len(tabs) - 1)) / max(1, len(tabs))
    tx = x
    for column in tabs:
        c = panel.columns.index(column)
        active = c == panel.col
        name = TAB_NAMES[column.key]
        detail, flag = tab_detail(column)
        flag_w = FLAG_H * flags.W / flags.H + FLAG_GAP if flag else 0
        tab_w = min(room, max(text_width(name, TYPE_SM, "semi"), flag_w + text_width(detail, TYPE_MD, "semi")))
        lines.append(text(tx, top + 10, esc(name), TYPE_SM, TEXT if active else MUTED, weight="semi", align=4))
        if flag:
            lines += flags.ass(flag, tx, top + 42 - FLAG_H / 2, FLAG_H)
        lines.append(text(tx + flag_w, top + 42, esc(fit(detail, TYPE_MD, tab_w - flag_w + .5, "semi")), TYPE_MD,
                          TEXT if active else SOFT, weight="semi", align=4))
        if active:  # la raya turquesa de la pestaña abierta
            lines.append(rrect(tx, top + 64, tab_w, 4, 2, LIVE))
        if canvas.TOUCH:
            targets["panel"].append((tx - 12, top - 12, tab_w + 24, 84, ("column", c)))
        tx += tab_w + 48
    column = panel.column
    if look is not None:  # «Aa»: abre «Cómo se ven» (abierto, en vidrio elegido y con la raya, como una pestaña)
        c = panel.columns.index(look)
        ax, ay = x + w - aa_w, top + 26 - aa_h / 2
        on = column is look
        lines.append(glass(ax, ay, aa_w, aa_h, aa_h / 2, "glass-selected" if on else "glass",
                           edge="glass-selected" if on else "glass-hairline"))
        lines.append(text(ax + aa_w / 2, ay + aa_h / 2, "Aa", TYPE_MD, TEXT, weight="semi", align=5))
        if on:
            lines.append(rrect(ax, top + 64, aa_w, 4, 2, LIVE))
        if canvas.TOUCH:
            targets["panel"].append((ax, ay, aa_w, aa_h, ("column", c)))
    if column.key == "look":
        lines.append(text(x + 18, rows_top + 14, "Cómo se ven", TYPE_MD, TEXT, weight="semi", align=4))
        lines += _look_rows(column, panel.col, x, rows_top + 52, w, colors)
        return lines
    if len(column.options) > PANEL_ROWS:  # cuál es la enfocada, a la derecha de las pestañas
        right = x + w - (aa_w + 24 if look else 0)
        lines.append(text(right, top + 42, f"{column.index + 1} de {len(column.options)}", TYPE_SM, MUTED, align=6))
    return lines + _list_rows(column, panel.col, x, w, True, colors, rows_top)


def _look_rows(column: Column, c: int, x: float, y: float, w: float, colors: tint.Colors) -> list[str]:
    """«Cómo se ven» (PF-B): Tamaño y Tiempo en renglones, cada uno con sus opciones en casillas de vidrio. La enfocada,
    clara; la puesta, en turquesa con su ✓. Debajo del nombre de la opción, de cuánto es (−0,5 s, «Volver a cero»)."""
    lines: list[str] = []
    # Los nombres enteros también con la letra más grande («Acomodar solo» no cabía en la cuarta parte): la columna crece.
    widest = max((text_width(row["label"], TYPE_MD, "semi") for row in column.options), default=0.0)
    name_w = min(w * .36, max(min(GRID_NAME, w * .26), widest + 36))
    for i, row in enumerate(column.options):
        here = i == column.index
        weight = "semi" if here else "regular"
        lines.append(text(x + 18, y + LOOK_ROW_H / 2, esc(fit(row["label"], TYPE_MD, name_w - 24, weight)), TYPE_MD,
                          TEXT if here else SOFT, weight=weight, align=4))
        cells = row["cells"]
        cell_w = (w - name_w - 12 * (len(cells) - 1)) / max(1, len(cells))
        cx = x + name_w
        for j, cell in enumerate(cells):
            focused = here and j == min(column.cell, len(cells) - 1)
            current = bool(cell.get("current"))
            idle = bool(cell.get("idle"))  # «Acomodar solo» sin qué oír (o ya oyendo): se lee, pero A no hace nada
            if focused:
                lines.append(rrect(cx, y, cell_w, LOOK_ROW_H, 12, TEXT))
            elif current:
                lines.append(rrect(cx, y, cell_w, LOOK_ROW_H, 12, *tint.selected_fill(colors)))
            else:
                lines.append(glass(cx, y, cell_w, LOOK_ROW_H, 12, edge="glass-hairline"))
            if canvas.TOUCH:
                targets["panel"].append((cx, y, cell_w, LOOK_ROW_H, ("cell", c, i, j)))
            hint = cell.get("hint") or ""
            mark = text_width("✓", TYPE_MD, "semi") + 10 if current else 0
            label = fit(cell["label"], TYPE_MD, cell_w - 24 - mark, "semi")
            bar = cell.get("progress") is not None  # con raya, el texto sube un poco para dejarle su lugar al pie
            middle = y + (21 if bar else 25 if hint else LOOK_ROW_H / 2)
            left = cx + (cell_w - mark - text_width(label, TYPE_MD, "semi")) / 2
            if current:
                lines.append(text(left, middle, "✓", TYPE_MD, ON_LIGHT if focused else TEXT, weight="semi", align=4))
            lines.append(text(left + mark, middle, esc(label), TYPE_MD, ON_LIGHT if focused else SOFT if idle else TEXT,
                              weight="semi", align=4))
            if hint:
                ink = ON_LIGHT if focused else SOFT if current else MUTED
                lines.append(text(cx + cell_w / 2, y + (46 if bar else 52), esc(fit(hint, TYPE_SM, cell_w - 24)), TYPE_SM, ink,
                                  align=5))
            if bar:  # «Acomodando…»: cuánto lleva oído, en una raya al pie de la casilla
                ink = ON_LIGHT if focused else LIVE
                bar_x, bar_w = cx + 24, cell_w - 48
                lines += [rrect(bar_x, y + LOOK_ROW_H - 6, bar_w, 4, 2, ink, "A0"),
                          rrect(bar_x, y + LOOK_ROW_H - 6, max(4, bar_w * min(1.0, cell["progress"])), 4, 2, ink)]
            cx += cell_w + 12
        y += LOOK_STEP
    return lines


ICON_COLUMNS = {"playback"}  # columnas de acciones: un ícono por renglón y el texto entero, en dos renglones si no cabe

ICON_SIZE = 30  # el ícono de un renglón (crece con el tamaño del texto)

ICON_STEP = 32  # de un renglón al otro del nombre de una acción (TYPE_MD con su interlineado)


def _icon_row_lines(option: dict, room: float) -> tuple[list[str], float]:
    """Los renglones del nombre de una acción (hasta tres, partidos entre palabras: nunca «…» a media palabra) y lo que mide
    su fila. La pista («Mismo minuto») va debajo, en chico: a la derecha le quitaba lugar al nombre."""
    words = str(option["label"]).split()
    label = wrap(option["label"], TYPE_MD, room, 3)
    if " ".join(label) != " ".join(words):  # ni en tres renglones (no pasa con estos textos): una palabra por renglón
        label = [fit(w, TYPE_MD, room, "semi") for w in words]
    step = ICON_STEP * canvas._text_scale
    body = step * len(label) + (26 * canvas._text_scale if option.get("hint") else 0)
    return label, max(54.0, body + 22)


def _icon_rows(column: Column, c: int, x: float, col_w: float, active: bool, colors: tint.Colors) -> list[str]:
    """Reproducción (Y): cada acción con su ícono y su nombre completo, como los renglones de un menú de Orbital. La fila
    crece si el nombre necesita dos renglones; se ven las que caben entre ROWS_TOP y ROWS_BOTTOM y el resto se desplaza con
    el foco (sin brincar: solo cuando el foco sale de las que se ven)."""
    lines: list[str] = []
    if not column.options:
        return [text(x + 18, ROWS_TOP + 27, "Nada que elegir aquí", TYPE_MD, MUTED, align=4)]
    size = ICON_SIZE * canvas._text_scale
    left = x + 18 + size + 14
    room = x + col_w - 18 - left
    rows = [_icon_row_lines(option, room) for option in column.options]
    budget = ROWS_BOTTOM - ROWS_TOP

    def fits(first: int, last: int) -> bool:  # ¿caben de `first` a `last` (incluidas)?
        return sum(h for _, h in rows[first:last + 1]) + 6 * (last - first) <= budget

    column.top = max(0, min(column.top, column.index))
    while column.top < column.index and not fits(column.top, column.index):
        column.top += 1
    y, shown = ROWS_TOP, 0
    for i in range(column.top, len(column.options)):
        option, (label, h) = column.options[i], rows[i]
        if i > column.top and y + h > ROWS_BOTTOM:
            break
        focused = active and i == column.index
        if focused:
            lines.append(rrect(x, y, col_w, h, 12, TEXT))
        elif option.get("current"):  # lo puesto, en turquesa hondo (CL-C)
            lines.append(rrect(x, y, col_w, h, 12, *tint.selected_fill(colors)))
        if canvas.TOUCH:
            targets["panel"].append((x, y, col_w, h, ("option", c, i)))
        ink = ON_LIGHT if focused else TEXT if option.get("current") else SOFT
        weight = "semi" if focused or option.get("current") else "regular"
        hint = option.get("hint") or ""
        step = ICON_STEP * canvas._text_scale
        top = y + (h - step * len(label) - (26 * canvas._text_scale if hint else 0)) / 2
        lines.append(icon(option.get("icon") or "restart", x + 18 + size / 2, y + h / 2, size, ink))
        for n, part in enumerate(label):
            lines.append(text(left, top + step * (n + .5), esc(part), TYPE_MD, ink, weight=weight, align=4))
        if hint:
            lines.append(text(left, top + step * len(label) + 13 * canvas._text_scale, esc(fit(hint, TYPE_SM, room)), TYPE_SM,
                              ON_LIGHT if focused else MUTED, align=4))
        y += h + 6
        shown += 1
    if shown < len(column.options):  # no caben todas: cuál es la enfocada, en el encabezado (como las demás columnas)
        lines.append(text(x + col_w - 18, PANEL_TOP + 42, f"{column.index + 1} de {len(column.options)}", TYPE_SM, MUTED, align=9))
    return lines


GRID_NAME = 215  # la banderita y el nombre del idioma («Castellano» entero), a la izquierda de sus casillas


# Lo que dice cada casilla de Versión, en íconos (como el iPhone, D10: íconos, no cápsulas de texto; Fernando, 6 nov: «solo se lee
# completo "Al instante"»). En palabras va abajo, en la nota de la enfocada, y el encabezado de la columna dice qué es cada uno.
CELL_STATES = (("Al instante", "bolt", LIVE), ("Hay que bajarla", "cloud-down", MUTED), ("Idioma dudoso", "doubt", NEXT))

CELL_ICON = 22  # los íconos de una casilla (crecen con el tamaño del texto)

ADDON_MARKS = {"torrentio": ("Torrentio", "addon-torrentio"), "comet": ("Comet", "addon-comet"), "other": ("Otro complemento", "addon")}


def cell_states(cell: dict) -> list[tuple[str, str, str]]:
    """Lo que dice una casilla (de `CELL_STATES`): primero qué tan rápido arranca y luego si su idioma es dudoso."""
    said = {cell.get("hint"), cell.get("doubt")}
    return [state for state in CELL_STATES if state[0] in said]


def legend_items(grid: list[dict]) -> list[tuple[str, str, str]]:
    """Los íconos de `CELL_STATES` que aparecen en la cuadrícula (la leyenda solo explica lo que se ve)."""
    present = {s[0] for row in grid for cell in row.get("cells", []) for s in cell_states(cell)}
    return [s for s in CELL_STATES if s[0] in present]


def legend_width(items: list[tuple[str, str, str]]) -> float:
    size = CELL_ICON * canvas._text_scale
    return sum(size + 8 + text_width(name, TYPE_SM) for name, _, _ in items) + 24 * max(0, len(items) - 1)


def states_legend(items: list[tuple[str, str, str]], x: float, cy: float) -> list[str]:
    """«⚡ Al instante  ☁ Hay que bajarla  ? Idioma dudoso»: cada ícono con su nombre (nunca un ícono sin él)."""
    size, out = CELL_ICON * canvas._text_scale, []
    for name, shape, color in items:
        out.append(icon(shape, x + size / 2, cy, size, color))
        out.append(text(x + size + 8, cy, esc(name), TYPE_SM, MUTED, align=4))
        x += size + 8 + text_width(name, TYPE_SM) + 24
    return out


def _grid_rows(column: Column, c: int, x: float, y: float, col_w: float, active: bool, colors: tint.Colors) -> list[str]:
    """La cuadrícula de Versión (como «Versión» de la ficha): un renglón por idioma, su nombre a la izquierda y
    sus calidades en casillas de vidrio («1080p» y debajo sus íconos: ⚡ al instante, la nube si hay que bajarla, «?» si el
    idioma es dudoso); la enfocada, clara; la que ves, con contorno."""
    lines = []
    # Hasta cuatro calidades (4K, 1080p, 720p, SD), pero solo el lugar de las que hay: con dos, cada casilla mide el doble. En
    # una columna angosta (4:3), el nombre del idioma cede un poco antes que las casillas.
    slots = max(1, min(4, max((len(row["cells"]) for row in column.options), default=1)))
    name_w = min(GRID_NAME, col_w * .34)
    width = min((col_w - name_w - 10 * (slots - 1)) / slots, (col_w - GRID_NAME - 30) / 2)
    size = CELL_ICON * canvas._text_scale
    for i, row in enumerate(column.options[column.top:column.top + PANEL_ROWS], start=column.top):
        here = active and i == column.index
        left = x + 18
        if row.get("flag"):
            lines += flags.ass(row["flag"], left, y + 27 - FLAG_H / 2, FLAG_H)
            left += FLAG_H * flags.W / flags.H + FLAG_GAP
        weight, room = "semi" if here else "regular", name_w - 8 - (left - x)
        # Si no cabe, baja un paso de la escala (B4: no de uno en uno, que inventaba tamaños) antes de cortarse.
        name_size = TYPE_MD if text_width(row["label"], TYPE_MD, weight) <= room else TYPE_SM
        lines.append(text(left, y + 27, esc(fit(row["label"], name_size, room, weight)), name_size,
                          TEXT if here or any(cell.get("current") for cell in row["cells"]) else SOFT, weight=weight, align=4))
        cx = x + name_w
        for j, cell in enumerate(row["cells"][:4]):
            focused = here and j == min(column.cell, len(row["cells"]) - 1)
            if focused:
                lines.append(rrect(cx, y, width, 54, 12, TEXT))
            else:
                lines.append(glass(cx, y, width, 54, 12, edge="glass-hairline"))  # la casilla: un control de vidrio
            if cell.get("current") and not focused:  # la que ves: turquesa hondo (CL-C), con su contorno
                lines.append(rrect(cx, y, width, 54, 12, *tint.selected_fill(colors)))
            if cell.get("current"):
                lines.append(rrect(cx, y, width, 54, 12, TEXT, "FF", outline=TEXT if not focused else ON_LIGHT, width=2))
            if canvas.TOUCH:
                targets["panel"].append((cx, y, width, 54, ("cell", c, i, j)))
            ink = ON_LIGHT if focused else TEXT
            # De qué complemento viene (Ⓣ, Ⓒ o la pieza): tenue, en el renglón de los íconos y a la derecha (junto a la
            # calidad, en una casilla angosta de 4:3, cortaba «4K HDR»).
            if mark := ADDON_MARKS.get(cell.get("addon") or ""):
                lines.append(icon(mark[1], cx + width - 12 - size / 2, y + 40, size, ON_LIGHT if focused else MUTED))
            room = width - 24
            # La calidad, en lo chico de la escala; «4K HDR» en una casilla angosta (16:10, letra grande) se lee entera en
            # seminegrita normal o, si de plano no cabe, en normal (más angosta) antes de cortarse.
            cell_weight = "semi" if text_width(cell["label"], TYPE_SM, "semi") <= room else "regular"
            lines.append(text(cx + 12, y + 17, esc(fit(cell["label"], TYPE_SM, room, cell_weight)), TYPE_SM, ink,
                              weight=cell_weight, align=4))
            ix = cx + 12
            for _name, shape, color in cell_states(cell):
                lines.append(icon(shape, ix + size / 2, y + 40, size, ON_LIGHT if focused else color))
                ix += size + 6
            cx += width + 10
        y += 60
    return lines


SUB_SCALES = [(.85, "Pequeño"), (1.0, "Normal"), (1.25, "Grande"), (1.5, "Muy grande")]


def sub_scale_label(scale: float) -> str:
    return next((name for value, name in SUB_SCALES if abs(value - scale) < .01), "Normal")


def track_options(kind: str, tracks: list[dict], extra: list[dict] | None = None) -> list[dict]:
    """Opciones de una columna de pistas (y «Apagados» / buscar en tu addon)."""
    options = [o for o in extra or [] if o.get("first")]  # «Probar otros · mantén X»: arriba, donde se ve
    extra = [o for o in extra or [] if not o.get("first")]
    if kind == "sub":
        none_selected = not any(t.get("type") == "sub" and t.get("selected") for t in tracks)
        options.append({"label": "Apagados", "action": ("sid", "no"), "current": none_selected})
    mine = [t for t in tracks if t.get("type") == kind]
    for t, label in zip(mine, track_labels(mine), strict=True):
        flag = flags.flag_for(t.get("lang"), str(t.get("title") or ""))
        # Lo que dice la pestaña con esta puesta: el idioma (con su variante: «Español latino») o «Solo carteles».
        short = "Solo carteles" if kind == "sub" and sub_kind(t) == "forced" else label.split(" · ")[0]
        options.append({"label": label, "action": ("aid" if kind == "audio" else "sid", t["id"]),
                        "current": bool(t.get("selected")), "lang": t.get("lang"), "flag": flag, "short": short})
    return options + (extra or [])


def _column(key: str, options: list[dict]) -> Column:
    return Column(key, options, next((i for i, o in enumerate(options) if o.get("current")), 0))


SUB_STEP = .5  # s por paso de «Sincronía»


def delay_label(delay: float) -> str:
    """«A tiempo», «0,5 s antes», «1,0 s después» (negativo: los subtítulos salen antes)."""
    if abs(delay) < .05:
        return "A tiempo"
    return f"{abs(delay):.1f} s {'antes' if delay < 0 else 'después'}".replace(".", ",")


def sync_options(delay: float) -> list[dict]:
    """Sincronía de los subtítulos (como el iPhone): Antes · A tiempo (o «+1.0 s») · Después, de medio segundo en medio
    segundo. La de en medio vuelve a cero."""
    # El signo de menos de verdad («−0,5 s», como «Antes»), no el guion.
    middle = "A tiempo" if abs(delay) < .05 else f"{delay:+.1f} s".replace(".", ",").replace("-", "−")
    return [{"label": "Antes", "hint": "−0,5 s", "action": ("subdelay", -SUB_STEP), "current": False},
            {"label": middle, "hint": "" if abs(delay) < .05 else "Volver a cero", "action": ("subdelay", 0.0), "current": True},
            {"label": "Después", "hint": "+0,5 s", "action": ("subdelay", SUB_STEP), "current": False}]


def tracks_panel(tracks: list[dict], sub_scale: float, extra_subs: list[dict] | None = None, focus: str = "audio",
                 sub_delay: float = 0.0, versions: list[dict] | None = None, autosync: dict | None = None) -> Panel:
    """X (SI-A): las pestañas Audio y Subtítulos y «Aa» (Cómo se ven: Tamaño y Tiempo), en una tarjeta (el video sigue).
    En Audio, después de las pistas de esta versión, tu idioma en otra («Latino · en otra versión  4K · al instante»):
    cambia de fuente y sigue donde ibas."""
    other = [{"label": v["label"], "hint": v.get("hint", ""), "action": ("source", v["id"]), "current": False,
              "flag": v.get("flag")} for v in versions or []]
    columns = [_column("audio", track_options("audio", tracks, other)), _column("sub", track_options("sub", tracks, extra_subs)),
               look_column(sub_scale, sub_delay, autosync)]
    focus = "look" if focus in ("size", "sync") else focus
    return Panel("tracks", columns, next((i for i, c in enumerate(columns) if c.key == focus), 0))


def autosync_cell(status: dict | None) -> dict:
    """RP-1 c: la casilla de «Acomodar solo» (lo que en el iPhone es su renglón): qué hace A o, si no puede, por qué, y en qué
    va mientras oye y después. `status` es el de `autosync_status` del reproductor."""
    status = status or {"state": "off"}
    state = str(status.get("state") or "off")
    shift = f"{status.get('shift') or 0:+.1f} s".replace(".", ",").replace("-", "−")
    said = {"off": ("Sin subtítulos", "Elige unos en Subtítulos y aquí se acomodan"),
            "inside": ("No se puede aquí", "Vienen dentro del video: muévelos con Tiempo"),
            "ready": ("Acomodar", "Oye la película y los pone a tiempo"),
            "listening": ("Acomodando…", "Escuchando… sigue viendo"),
            "adjusted": ("Acomodados", f"{shift} · ajustado solo"),
            "fine": ("Ya iban a tiempo", "No hubo que moverlos"),
            "unsure": ("No pude saber", "Oye otra vez, o muévelos con Tiempo")}
    label, hint = said.get(state, said["off"])
    cell = {"label": label, "hint": hint, "action": ("autosync", None), "current": False,
            "idle": state in ("off", "inside", "listening"), "verb": "Acomodar" if state == "ready" else "Oír otra vez"}
    if state == "listening":
        cell["progress"] = float(status.get("heard") or 0.0)
    return cell


def look_options(sub_scale: float, sub_delay: float, autosync: dict | None = None) -> list[dict]:
    """«Cómo se ven» (PF-B, como el iPhone): Tamaño (Pequeño · Normal · Grande · Muy grande), Tiempo (Antes · A tiempo ·
    Después, de medio segundo en medio segundo; la de en medio dice cómo va y vuelve a cero) y, RP-1 c (Fer, 15 dic 2026),
    «Acomodar solo» donde el iPhone tiene «Una línea»: oye la película y pone los subtítulos a tiempo (ST2 a pedido)."""
    sizes = [{"label": name, "action": ("subscale", value), "current": abs(value - sub_scale) < .01} for value, name in SUB_SCALES]
    return [{"label": "Tamaño", "cells": sizes}, {"label": "Tiempo", "cells": sync_options(sub_delay)},
            {"label": "Acomodar solo", "cells": [autosync_cell(autosync)]}]


def look_column(sub_scale: float, sub_delay: float, autosync: dict | None = None) -> Column:
    """La columna de «Aa»: una cuadrícula (↑↓ Tamaño, Tiempo o Acomodar solo; ◀▶ sus opciones), empezando en el tamaño
    puesto."""
    options = look_options(sub_scale, sub_delay, autosync)
    return Column("look", options, 0, cell=next((j for j, o in enumerate(options[0]["cells"]) if o["current"]), 1))


def more_panel(*, episodes: list[dict] | None = None, sources: list[dict] | None = None,
               back_to: float | None = None, iphone: bool = False, channel: bool = False) -> Panel:
    """Y: Episodios (series) · Versión · Reproducción (Desde el principio / Volver a… y, con un iPhone conectado, mandarlo o
    descargarlo allá). El iPhone va dentro de Reproducción: como cuarta columna todo se cortaba («2…», «Desde el prin…»)."""
    columns = []
    # Episodios primero (en una serie es lo que más se busca), luego Versión y Reproducción.
    if episodes:
        columns.append(episodes_column(episodes))
    if sources and "cells" in sources[0]:  # idioma × calidad: empieza en la que ves (o en la primera, la recomendada)
        rows = [{"label": r["label"], "flag": r.get("flag"), "cells": [{**cell, "action": ("source", cell["id"])} for cell in r["cells"]]}
                for r in sources if r.get("cells")]
        at = next(((i, j) for i, r in enumerate(rows) for j, cell in enumerate(r["cells"]) if cell.get("current")), (0, 0))
        if rows:
            columns.append(Column("source", rows, at[0], cell=at[1]))
    elif sources:
        columns.append(_column("source", [{"label": s["label"], "hint": s.get("hint", ""), "action": ("source", s["id"]),
                                           "current": bool(s.get("current"))} for s in sources]))
    if channel:  # un canal de Orbital: salirte del canal y quedarte en este episodio, o seguirlo en el iPhone
        playback = [{"label": "Seguir solo este capítulo", "hint": "Sale del canal", "action": ("detach", None), "current": False,
                     "icon": "episode"}]
        if iphone:
            playback.append({"label": "Seguir en el iPhone", "hint": "Mismo minuto", "action": ("iphone", "continue"), "current": False,
                             "icon": "phone-play"})
        columns.append(Column("playback", playback))
        return Panel("more", columns, 0)
    playback = [{"label": "Desde el principio", "action": ("restart", None), "current": False, "icon": "restart"}]
    if back_to:  # empezaste desde el principio sin querer: volver a donde ibas
        playback.insert(0, {"label": f"Volver a {clock(back_to)}", "action": ("resume-at", back_to), "current": False, "icon": "resume"})
    if iphone:  # lo que ves: seguir en el iPhone en el mismo minuto, mandarlo (desde donde ibas) o descargarlo allá
        playback += [{"label": "Seguir en el iPhone", "hint": "Mismo minuto", "action": ("iphone", "continue"), "current": False,
                      "icon": "phone-play"},
                     {"label": "Enviar al iPhone", "action": ("iphone", "open"), "current": False, "icon": "phone-send"},
                     {"label": "Descargar en el iPhone", "action": ("iphone", "download"), "current": False, "icon": "phone-down"}]
    columns.append(Column("playback", playback))
    return Panel("more", columns, 0)


def episodes_column(episodes: list[dict]) -> Column:
    """Y › Episodios: una página por temporada (`season` de cada episodio; LB/RB las cambia), empezando en la que ves.
    El que ves dice «Viendo»; el que sigue, «Siguiente» (en ámbar)."""
    pages: list[dict] = []
    for e in episodes:
        season = e.get("season")
        label = "" if season is None else "Especiales" if season == 0 else f"T{season}"
        if not pages or pages[-1]["label"] != label:
            pages.append({"label": label, "options": []})
        hint = "Viendo" if e.get("current") else "Siguiente" if e.get("next") else e.get("hint", "")
        pages[-1]["options"].append({"label": e["label"], "action": ("episode", e["id"]), "current": bool(e.get("current")),
                                     "hint": hint, "accent": bool(e.get("next")) and not e.get("current"),
                                     "progress": e.get("progress")})
    page = next((i for i, p in enumerate(pages) if any(o["current"] for o in p["options"])), 0)
    column = _column("episodes", pages[page]["options"])
    if len(pages) > 1 or pages[0]["label"]:
        column.pages, column.page = pages, page
    return column

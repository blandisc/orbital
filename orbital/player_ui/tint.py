"""CL-C (Fer, 14 dic 2026: «un poco más de color, de diferentes colores… con tu sensibilidad artística»): los paneles del
reproductor (X «Audio y subtítulos», Y «Episodios · Versión · Reproducción») se tiñen del color de lo que ves, y lo
elegido va en un turquesa hondo con su palomita. Es la cuenta de `PlayerSheetTint` del iPhone (OrbitalCore), medida con
lo que la TV de verdad pinta: la escena detrás, el velo del panel (`PANEL_VEIL`), el vidrio teñido (`SHEET_ALPHA`) con su
luz blanca encima, y lo elegido (`SELECTED_ALPHA`) sobre él. mpv no aclara el vidrio como iOS: aquí no hay `glassLift`.

El tono viene del arte (`art_tone.palette_for`: {"hue", "saturation"} o {"neutral": True}); un arte casi gris, o uno que
todavía no se mide, deja el vidrio de siempre (`glass-strong`) y solo lo elegido va en turquesa. Todo se lee: el texto
(blanco, el gris claro, el gris y el ámbar) ≥ 4.6:1, el turquesa de los íconos ≥ 3:1, sobre lo elegido el blanco y el gris
claro ≥ 4.6:1 y la palomita ≥ 3:1, y lo elegido 1.3 veces más claro u oscuro que el panel, sobre una escena negra o blanca de verdad
(`tests/test_player_tint.py`)."""

from __future__ import annotations

from dataclasses import dataclass
from functools import lru_cache

from ..art_tone import hsl_to_rgb, rgb_to_hsl
from .canvas import GLASS_TOKENS, PALETTE, ass_color

RGB = tuple[float, float, float]

PANEL_VEIL = 1 - 0x6E / 255  # el velo negro bajo el panel (`panels.panel_ass`: SHADE «6E»): lo que oscurece la escena
SHEET_ALPHA = .85  # cuánto pesa el color en el vidrio del panel (el `PlayerSheetTint.alpha` del iPhone)
SELECTED_ALPHA = .9  # lo elegido: un relleno turquesa casi opaco sobre el panel (no se mezcla con el tinte)
SELECTED_HUE, SELECTED_SATURATION = 174.0, .75  # el tono de `teal-300`, como el iPhone
SELECTED_LIGHTS = [round(.24 - i / 100, 2) for i in range(19)]  # de la más clara (.24) a la más honda (.06)
SATURATION = (.8, .95)  # siempre de color, sin miedo
LIGHT_MAX, LIGHT_MIN, LIGHT_STEP = .55, .04, .01
TEAL_APART = 25.0  # un arte a menos de esto del turquesa corre su panel de tono (cian 180° → petróleo 199°)
TEXT_CONTRAST, GRAPHIC_CONTRAST, SELECTED_APART = 4.6, 3.0, 1.3
SCENES: tuple[RGB, ...] = ((0.0, 0.0, 0.0), (255.0, 255.0, 255.0))  # el peor caso: una escena negra y una blanca


def _rgb(hex_color: str) -> RGB:
    return float(int(hex_color[1:3], 16)), float(int(hex_color[3:5], 16)), float(int(hex_color[5:7], 16))


# Lo que va encima del panel: el nombre (`paper`), el gris claro y el gris (`ink-200`, `ink-300`), el ámbar de «Siguiente»
# y de «Idioma dudoso» (`amber-300`); los gráficos en turquesa (`teal-300`: el rayo de «Al instante», la palomita, la raya de
# la pestaña).
TEXTS = tuple(_rgb(PALETTE[k]) for k in ("paper", "ink-200", "ink-300", "amber-300"))
TEAL = _rgb(PALETTE["teal-300"])
# Sobre lo elegido van su nombre (`paper`), su pista en el gris claro (`ink-200`: «Viendo», «Mantén X») y la palomita
# turquesa (gráfico). El gris (`ink-300`) no va ahí: con él, lo elegido no podía ser más claro que el panel y leerse a la vez.
SELECTED_TEXTS = tuple(_rgb(PALETTE[k]) for k in ("paper", "ink-200"))


def compose(layers) -> tuple[RGB, float]:
    """Capas (r, g, b, opacidad), de abajo hacia arriba, en una sola: su color y su opacidad (como lo mezcla libass)."""
    rgb, opacity = (0.0, 0.0, 0.0), 0.0
    for *c, a in layers:
        out = a + opacity * (1 - a)
        rgb = tuple((ci * a + pi * opacity * (1 - a)) / out for ci, pi in zip(c, rgb, strict=True)) if out else rgb
        opacity = out
    return rgb, opacity  # type: ignore[return-value]


def glass_layers(kind: str = "glass-strong", base: RGB | None = None) -> list[tuple[float, float, float, float]]:
    """Las capas de un vidrio de `GLASS_TOKENS`: el fondo abajo (o, teñido, `base` a `SHEET_ALPHA`) y la luz blanca encima
    en su promedio (el mismo orden que `draw.glass_fill`)."""
    layers = list(GLASS_TOKENS[kind])
    light = [layer for layer in layers if layer[:3] == (255, 255, 255)]
    bottom = [layer for layer in layers if layer[:3] != (255, 255, 255)]
    if base is not None:
        bottom = [(*base, SHEET_ALPHA)]
    sheen = (255, 255, 255, sum(layer[3] for layer in light) / len(light))
    return [*bottom, sheen]


def _over(top: RGB, alpha: float, bottom: RGB) -> RGB:
    return tuple(t * alpha + b * (1 - alpha) for t, b in zip(top, bottom, strict=True))  # type: ignore[return-value]


def luminance(c: RGB) -> float:
    def channel(v: float) -> float:
        v /= 255
        return v / 12.92 if v <= .03928 else ((v + .055) / 1.055) ** 2.4
    return .2126 * channel(c[0]) + .7152 * channel(c[1]) + .0722 * channel(c[2])


def contrast(a: RGB, b: RGB) -> float:
    la, lb = luminance(a), luminance(b)
    return (max(la, lb) + .05) / (min(la, lb) + .05)


@dataclass(frozen=True)
class Colors:
    """Los colores de un panel: el tinte de su vidrio (None: el vidrio de siempre) y el turquesa de lo elegido."""
    sheet: RGB | None
    selected: RGB


def backgrounds(colors: Colors) -> list[tuple[RGB, RGB]]:
    """Lo que se ve detrás del texto, con cada escena: (el panel, lo elegido encima de él)."""
    fill, opacity = compose(glass_layers(base=colors.sheet))
    out = []
    for scene in SCENES:
        veiled = _over((0.0, 0.0, 0.0), PANEL_VEIL, scene)
        plain = _over(fill, opacity, veiled)
        out.append((plain, _over(colors.selected, SELECTED_ALPHA, plain)))
    return out


def readable(colors: Colors) -> bool:
    """¿Todo se lee y lo elegido se distingue, con la escena negra y con la blanca? Sin tinte, el panel es el vidrio de
    siempre (no cambia aquí): solo se mide lo elegido."""
    for plain, chosen in backgrounds(colors):
        if colors.sheet is not None and (any(contrast(t, plain) < TEXT_CONTRAST for t in TEXTS)
                                         or contrast(TEAL, plain) < GRAPHIC_CONTRAST):
            return False
        if any(contrast(t, chosen) < TEXT_CONTRAST for t in SELECTED_TEXTS) or contrast(TEAL, chosen) < GRAPHIC_CONTRAST:
            return False
        if contrast(plain, chosen) < SELECTED_APART:
            return False
    return True


def away_from_teal(hue: float) -> float:
    """Un tono cerca del turquesa se corre hasta `TEAL_APART` (al lado que le toca): con un arte cian solo se veía la palomita."""
    d = (hue - SELECTED_HUE + 540) % 360 - 180
    if abs(d) >= TEAL_APART:
        return hue % 360
    return (SELECTED_HUE + (TEAL_APART if d >= 0 else -TEAL_APART)) % 360


def _teal(light: float) -> RGB:
    return tuple(float(v) for v in hsl_to_rgb(SELECTED_HUE, SELECTED_SATURATION, light))  # type: ignore[return-value]


def _first_teal(sheet: RGB | None) -> RGB | None:
    return next((teal for teal in map(_teal, SELECTED_LIGHTS) if readable(Colors(sheet, teal))), None)


@lru_cache(maxsize=64)
def colors(hue: float, saturation: float) -> Colors:
    """El tono del arte con la luz más alta en que todo se lee, y el turquesa más claro que se distingue de él."""
    s = min(max(saturation, SATURATION[0]), SATURATION[1])
    h = away_from_teal(hue)
    light = LIGHT_MAX
    while light >= LIGHT_MIN - 1e-9:
        sheet = tuple(float(v) for v in hsl_to_rgb(h, s, light))
        teal = _first_teal(sheet)  # type: ignore[arg-type]
        if teal is not None:
            return Colors(sheet, teal)  # type: ignore[arg-type]
        light -= LIGHT_STEP
    return plain()


@lru_cache(maxsize=1)
def plain() -> Colors:
    """Sin tinte (arte gris o sin medir): el vidrio de siempre y el turquesa más claro que se lee sobre él."""
    return Colors(None, _first_teal(None) or _teal(SELECTED_LIGHTS[-1]))


def for_tone(tone: dict | None) -> Colors:
    """Los colores para el tono del arte (`art_tone.palette_for`); sin tono o con uno gris, el vidrio de siempre."""
    if not isinstance(tone, dict) or tone.get("neutral"):
        return plain()
    try:
        hue, saturation = float(tone["hue"]), float(tone["saturation"])
    except (KeyError, TypeError, ValueError):
        return plain()
    if min(saturation, .55) < .1:  # como el iPhone: el tinte oscuro del arte (saturación ≤ 0,55) casi gris no tiñe
        return plain()
    return colors(round(hue % 360, 1), round(saturation, 3))


def sheet_fill(colors: Colors) -> tuple[str, str] | None:
    """El color y la transparencia ASS del vidrio teñido de un panel (para `draw.glass(fill=…)`); None: el de siempre."""
    if colors.sheet is None:
        return None
    rgb, opacity = compose(glass_layers(base=colors.sheet))
    return ass_color(hex_of(rgb)), f"{max(0, min(255, round(255 * (1 - opacity)))):02X}"


def selected_fill(colors: Colors) -> tuple[str, str]:
    """El turquesa de lo elegido, en ASS, con su transparencia (`SELECTED_ALPHA`)."""
    return ass_color(hex_of(colors.selected)), f"{round(255 * (1 - SELECTED_ALPHA)):02X}"


def hex_of(c: RGB) -> str:
    return "#" + "".join(f"{round(v):02X}" for v in c)


def hue_of(c: RGB) -> float:
    return rgb_to_hsl(*c)[0]

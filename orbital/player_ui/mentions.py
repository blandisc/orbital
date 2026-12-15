"""Las fichas de un aviso del reproductor: los botones que nombra, dibujados como en el pie, y los íconos y banderas de las
pistas (Fernando, 15 dic 2026: «se siguen viendo feas con control conectado»; PI-C: las pistas al empezar, con su
bandera). El texto de un aviso lleva fichas y se resuelve al dibujar (`notice`), según con qué se maneja:

* `{Y:Versión}`: con el mando, el botón Y redondo y amarillo y «Versión» al lado; con teclado, la tecla Y; con el dedo, en
  palabras («Toca Versión»), que no hay botón que enseñar. `{Y:› Volver a 12:34|Versión › Volver a 12:34}`: con el dedo
  dice lo de después de la barra (lo que se toca no siempre se llama como la fila del panel).
* `{left:regresa|−10 s para regresar}`: la cruceta y su flecha; con teclado, «←»; con el dedo, «Toca −10 s para regresar».
  Una ficha de la cruceta (o de LB/RB, LT/RT, S) sin palabras para el dedo se lleva su pedazo del aviso (lo que va entre
  « · »): con el dedo no se dice lo que no se puede hacer.
* `{X}` sola: el botón, sin nada al lado («mantén {X}»).
* `{audio}`, `{cc}`: el ícono del audio o de los subtítulos (en turquesa); `{flag:mx}`: la bandera (`flags`); `{dot}`: el
  punto ámbar de lo que no es lo que pediste (el renglón va en ámbar); `{soft}`: lo que sigue, en el gris claro («Sin
  subtítulos»). Un aviso con varios renglones los separa con «\\n» (`track_line`).

`button()` arma la ficha de un botón (para no pelear con las llaves de un f-string). Lo que cruza al iPhone o a la
interfaz va en palabras de siempre (`plain`). Todo se mide con la letra de verdad (`measure`: las tablas de Segoe UI, las
mismas que usa libass) para que cada pieza quede en su hueco, con el mismo aire a los dos lados."""

from __future__ import annotations

import re
from dataclasses import dataclass
from functools import lru_cache
from pathlib import Path

from .. import flags
from . import canvas
from .canvas import FS, TEXT
from .draw import text_width
from .labels import language, sub_kind

# Las teclas que puede nombrar un aviso y el glifo del pie que les toca (`draw.glyph`, `draw.DPAD_LABELS`).
KEYS = {"A": "A", "B": "B", "X": "X", "Y": "Y", "LB": "LB", "RB": "RB", "LT": "LT", "RT": "RT", "S": "S",
        "left": "◀", "right": "▶", "up": "▲", "down": "▼", "updown": "▲ ▼", "leftright": "◀ ▶"}

FACE = {"A", "B", "X", "Y"}  # los que con el dedo son un botón del pie con el mismo nombre: «Toca Versión»

TOKEN = re.compile(r"\{(" + "|".join(sorted(KEYS, key=len, reverse=True)) + r")(?::([^{}|]*))?(?:\|([^{}]*))?\}")

DECOR = re.compile(r"\{(audio|cc|dot|soft)\}|\{flag:([a-z]+)\}")  # íconos, banderas, el punto y el gris claro

ANY = re.compile(f"{TOKEN.pattern}|{DECOR.pattern}")

TOUCH_VERB = "Toca"


def button(key: str, label: str = "", touch: str = "") -> str:
    """La ficha de un botón para un aviso: `button("Y", "Versión")` → «{Y:Versión}»."""
    if key not in KEYS:
        raise ValueError(f"Botón desconocido: {key}")
    return "{" + key + (f":{label}" if label else "") + (f"|{touch}" if touch else "") + "}"


def has_buttons(message: str) -> bool:
    return bool(TOKEN.search(str(message or "")))


def _touch_words(m: re.Match) -> str | None:
    key, label, touch = m.group(1), (m.group(2) or "").strip(), (m.group(3) or "").strip()
    if touch:
        return f"{TOUCH_VERB} {touch}"
    if key in FACE and label:
        return f"{TOUCH_VERB} {label}"
    return None  # la cruceta, los gatillos o una tecla: con el dedo no hay nada que tocar con ese nombre


def for_touch(message: str) -> str:
    """El aviso con el dedo: cada ficha de botón en palabras («Toca Versión»); el pedazo (entre « · ») cuya ficha no tiene
    qué tocar, fuera. «Toca» va con mayúscula solo al principio de un pedazo. Íconos y banderas no cambian."""
    kept = []
    for piece in str(message or "").split(" · "):
        gone = False

        def words(m: re.Match) -> str:
            nonlocal gone
            said = _touch_words(m)
            if said is None:
                gone = True
                return ""
            return said if m.start() == 0 else said[:1].lower() + said[1:]
        out = TOKEN.sub(words, piece)
        if not gone:
            kept.append(out)
    return " · ".join(kept)


def plain(message: str) -> str:
    """En palabras de siempre, para lo que no dibuja el reproductor (el iPhone, la interfaz, el registro): «Y › Versión»,
    «◀ regresa»; sin íconos ni banderas, y un renglón por « · »."""
    def words(m: re.Match) -> str:
        label = (m.group(2) or "").strip()
        return f"{KEYS[m.group(1)]} › {label}" if label and m.group(1) in FACE else " ".join(filter(None, [KEYS[m.group(1)], label]))
    out = DECOR.sub("", TOKEN.sub(words, str(message or "")))
    return " · ".join(" ".join(line.split()) for line in out.split("\n") if line.strip())


def resolve(message: str) -> str:
    """Lo que de verdad se dibuja en el modo de ahora: con el dedo, palabras; con mando o teclado, las fichas siguen."""
    return for_touch(message) if canvas.TOUCH else str(message or "")


# --- las pistas (PI-C) ------------------------------------------------------------------------------------------------
SPANISH_NAMES = {"mx": "Español latino", "es": "Castellano", "esmx": "Español"}  # como en Tus idiomas

UNTAGGED = {"audio": "Audio original", "sub": "Subtítulos"}  # una pista que no dice su idioma («Pista 3»)


def track_name(kind: str, track: dict) -> tuple[str | None, str]:
    """(bandera, nombre) de una pista, sacados de lo mismo: la variante del español sale de las palabras que eligen la
    bandera (`flags.LATINO`, `flags.CASTELLANO`: «Latino», «Spanish (Latin America)», «Latinoamérica», «México», «España»,
    «Español (España)»), así que nunca dicen cosas distintas. «Español latino» o «Castellano»; «Español» solo si de verdad
    no se sabe cuál, y los mismos nombres para el audio y los subtítulos. Sin idioma: «Audio original», nunca «Pista 1»."""
    code = str(track.get("lang") or "")
    flag = flags.flag_for(code, str(track.get("title") or ""))
    if kind != "audio" and sub_kind(track) == "forced":
        name = "Solo carteles"
    elif flag in SPANISH_NAMES and code.strip().lower().replace("_", "-").split("-")[0] in ("es", "spa"):
        name = SPANISH_NAMES[flag]
    else:
        name = language(code)
    return flag, name or UNTAGGED["audio" if kind == "audio" else "sub"]


def track_line(kind: str, track: dict | None) -> str:
    """El renglón de una pista, en fichas: «{audio}{flag:mx}Español latino», «{cc}{flag:us}Inglés», «{cc}{soft}Sin
    subtítulos». Lo mismo al empezar (PI-C) que al cambiar de pista: sin frases."""
    icon = "{audio}" if kind == "audio" else "{cc}"
    if not isinstance(track, dict):
        return f"{icon}{{soft}}{'Sin audio' if kind == 'audio' else 'Sin subtítulos'}"
    flag, name = track_name(kind, track)
    return f"{icon}{'{flag:' + flag + '}' if flag else ''}{name}"


def spoken(line: str, reason: str = "") -> str:
    """Lo que dice un renglón de pista, para la línea en ámbar. Si lo que no hubo ya habla del español («No hay latino»),
    sin repetir «español» («se puso castellano»); si no, entero («No hay en inglés · se puso español latino»)."""
    name = DECOR.sub("", str(line or "")).strip().lower()
    about_spanish = any(w in str(reason or "").lower() for w in ("latino", "castellano", "español"))
    return name.removeprefix("español ") if about_spanish and name.startswith("español ") else name


def selected(tracks: list[dict], kind: str) -> dict | None:
    """La pista puesta de ese tipo («audio» o «sub»)."""
    return next((t for t in tracks or [] if isinstance(t, dict) and t.get("type") == kind and t.get("selected")), None)


# --- medir con la letra de verdad ----------------------------------------------------------------------------------------
FONT_FILES = {"regular": "segoeui.ttf", "semi": "seguisb.ttf", "bold": "segoeuib.ttf"}
EM = 2048 / (2210 + 514)  # Segoe UI: \fs es el alto de la línea (usWinAscent + usWinDescent); la letra mide esto de él


@lru_cache(maxsize=32)
def _font(weight: str, px: int):
    try:
        from PIL import ImageFont
        for folder in (Path("C:/Windows/Fonts"), Path.home() / "AppData/Local/Microsoft/Windows/Fonts"):
            path = folder / FONT_FILES[weight]
            if path.exists():
                return ImageFont.truetype(str(path), px, layout_engine=ImageFont.Layout.BASIC)
    except Exception:  # noqa: BLE001 — sin la letra (otra máquina), la medida aproximada
        return None
    return None


def line_px(size: int) -> int:
    """El \\fs entero que pide `draw.text` para ese tamaño (el alto de la línea en el lienzo)."""
    return round(size * FS * canvas._text_scale)


def measure(value: str, size: int, weight: str = "regular") -> float:
    """El ancho de `value` (sin etiquetas) en el lienzo, con las tablas de la letra; sin ellas, `draw.text_width`."""
    font = _font(weight, round(line_px(size) * EM * 4))  # cuatro veces más grande y se divide: menos error de redondeo
    if font is None:
        return text_width(value, size, weight)
    return font.getlength(str(value)) / 4


# --- las piezas ---------------------------------------------------------------------------------------------------------
@dataclass
class Span:
    """Un pedazo de texto con su letra y su color."""
    text: str
    weight: str = "regular"
    color: str = TEXT


@dataclass
class Key:
    """Un botón dibujado (el glifo del pie)."""
    label: str


@dataclass
class Mark:
    """Un ícono («audio», «cc»), una bandera («flag:mx»), el punto ámbar («dot») o el anillo de carga («ring:0.4»)."""
    name: str


Piece = Span | Key | Mark


def pieces(message: str, weight: str = "regular", color: str = TEXT, soft: str = TEXT) -> list[Piece]:
    """Un renglón con fichas en piezas. `soft`: el color de lo que va después de `{soft}`."""
    out: list[Piece] = []
    at = 0
    value = str(message or "")
    for m in ANY.finditer(value):
        if m.start() > at:
            out.append(Span(value[at:m.start()], weight, color))
        key, label = m.group(1), (m.group(2) or "").strip()
        decor, flag = m.group(4), m.group(5)
        if key:
            out.append(Key(KEYS[key]))
            if label:
                out.append(Span(" " + label, weight, color))
        elif decor == "soft":
            color = soft
        elif decor:
            out.append(Mark(decor))
        elif flag:
            out.append(Mark("flag:" + flag))
        at = m.end()
    if at < len(value):
        out.append(Span(value[at:], weight, color))
    return out

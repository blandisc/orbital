"""UJ-4 (3 dic 2026): el ícono de cada app de consola es el de Orbital con el nombre de la consola abajo.

Uso: python icono_de_consola.py <consola> <salida.png>   (por ejemplo: GameCube, Xbox, Switch)
Necesita Pillow. Toma el ícono de Orbital del repo, así si cambia el de Orbital, se vuelven a generar igual.
"""
import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter, ImageFont

REPO = Path(__file__).resolve().parents[2]
ICONO = REPO / "ios/App/Resources/Assets.xcassets/AppIcon.appiconset/AppIcon.png"
FONDO = (19, 19, 22)        # ink-900
PAPEL = (245, 244, 240)     # paper
FUENTE = "/System/Library/Fonts/SFNSRounded.ttf"


def icono(consola: str) -> Image.Image:
    base = Image.open(ICONO).convert("RGB")
    lado = base.width
    # El fondo es el mismo de Orbital (su degradado); la marca se recorta por su brillo y se pone más chica y arriba,
    # para dejar el nombre abajo sin que se note un cuadro pegado.
    # Fondo: el de Orbital sin la marca (lo que brilla se cambia por el color de fondo y luego se difumina).
    sin_marca = Image.composite(Image.new("RGB", base.size, FONDO), base, base.convert("L").point(lambda v: 255 if v > 34 else 0)
                                .filter(ImageFilter.MaxFilter(9)))
    lienzo = sin_marca.filter(ImageFilter.GaussianBlur(lado // 16))
    marca = base.resize((int(lado * 0.78), int(lado * 0.78)), Image.LANCZOS)
    mascara = marca.convert("L").point(lambda v: max(0, min(255, (v - 40) * 255 // 120)))
    lienzo.paste(marca, ((lado - marca.width) // 2, int(lado * 0.02)), mascara)
    dibujo = ImageDraw.Draw(lienzo)
    tam = int(lado * 0.15)
    while True:
        fuente = ImageFont.truetype(FUENTE, tam)
        fuente.set_variation_by_axes([700])
        caja = dibujo.textbbox((0, 0), consola, font=fuente)
        if caja[2] - caja[0] <= lado * 0.72 or tam < 60:
            break
        tam -= 4
    ancho = caja[2] - caja[0]
    dibujo.text(((lado - ancho) / 2 - caja[0], lado * 0.74 - caja[1]), consola, font=fuente, fill=PAPEL)
    return lienzo


if __name__ == "__main__":
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    icono(sys.argv[1]).save(sys.argv[2])

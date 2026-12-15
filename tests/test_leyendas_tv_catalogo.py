"""Lo que la TV dice en su pie llega al control del iPhone (su `legend`) y se enseña con la app en inglés.

La TV arma su pie con `{ glyph, label }` (orbital/web/js) y manda esos nombres al iPhone, que rotula sus teclas con ellos
(`Text(tv:)`). Un nombre que no está en el catálogo de la app sale en español con la app en inglés: el 14 dic 2026 las
teclas de saltar decían «Grupo» y «Saltar 5» donde antes decían «5 titles». Cada nombre fijo del pie tiene su inglés.
"""

import glob
import json
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
LABEL = re.compile(r"glyph:\s*[^,{}]+?,\s*label:\s*(.+?)(?:,\s*(?:secondary|offscreen|end|collapsible)\b|\s*\})")


# Lo que A dice en la ficha llega de los botones de core/watch.js (`buttons[action]?.verb || short`, title.js).
BUTTON_WORD = re.compile(r'\b(?:verb|short):\s*"([^"\n]+)"')


def joined(text: str) -> list[tuple[int, str]]:
    """Los renglones con su número; uno que sigue un ternario («: … ? "Continuar episodio" : "Ver"») se une al anterior."""
    out: list[tuple[int, str]] = []
    for number, line in enumerate(text.splitlines(), 1):
        if out and re.match(r"^\s*[?:]", line):
            out[-1] = (out[-1][0], out[-1][1] + " " + line.strip())
        else:
            out.append((number, line))
    return out


def tv_legends() -> dict[str, str]:
    """Los nombres fijos del pie de la TV (también los de un `cond ? «a» : «b»`, aunque se parta en renglones, y los verbos
    cortos de los botones de la ficha), con dónde salen."""
    found: dict[str, str] = {}
    for path in sorted(glob.glob(str(ROOT / "orbital/web/js/**/*.js"), recursive=True)):
        where = Path(path).relative_to(ROOT).as_posix()   # en Windows la ruta lleva «\»
        for number, line in joined(Path(path).read_text(encoding="utf-8")):
            texts = [t for m in LABEL.finditer(line) for t in re.findall(r'"([^"\n]+)"', m.group(1))]
            if where.endswith("core/watch.js"):
                texts += BUTTON_WORD.findall(line)
            for text_ in texts:
                if re.match(r"^[A-ZÁÉÍÓÚÑ¿¡]", text_):
                    found.setdefault(text_, f"{where}:{number}")
    return found


def test_the_tv_legends_have_english_on_the_phone():
    catalog = json.loads((ROOT / "ios/App/Resources/Localizable.xcstrings").read_text(encoding="utf-8"))["strings"]
    legends = tv_legends()
    assert {"Saltar 5", "Grupo", "Otra consola", "Categoría", "De 10 en 10", "Cambiar de campo"} <= set(legends), \
        "la búsqueda ya no encuentra las leyendas de las teclas de saltar"
    assert {"Ver de internet", "Continuar episodio", "Ver tu pedido", "Desde el inicio"} <= set(legends), \
        "la búsqueda ya no encuentra lo que dice A en la ficha (un ternario en dos renglones, los verbos de core/watch.js)"
    missing = {text: where for text, where in legends.items()
               if "en" not in (catalog.get(text, {}).get("localizations") or {})}
    assert not missing, ("Leyendas de la TV sin inglés en el catálogo del iPhone (agrégalas a TV_LEGENDS en "
                         f"scripts/ios_strings.py y al catálogo): {missing}")


if __name__ == "__main__":   # también con `python3 tests/test_leyendas_tv_catalogo.py` (en la Mac no hay pytest)
    test_the_tv_legends_have_english_on_the_phone()
    print(f"ok: {len(tv_legends())} leyendas de la TV con su inglés")

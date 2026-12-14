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


def tv_legends() -> dict[str, str]:
    """Los nombres fijos del pie de la TV (también los de un `cond ? «a» : «b»`), con dónde salen."""
    found: dict[str, str] = {}
    for path in sorted(glob.glob(str(ROOT / "orbital/web/js/**/*.js"), recursive=True)):
        for number, line in enumerate(Path(path).read_text(encoding="utf-8").splitlines(), 1):
            for match in LABEL.finditer(line):
                for text in re.findall(r'"([^"\n]+)"', match.group(1)):
                    if re.match(r"^[A-ZÁÉÍÓÚÑ¿¡]", text):
                        found.setdefault(text, f"{Path(path).relative_to(ROOT)}:{number}")
    return found


def test_the_tv_legends_have_english_on_the_phone():
    catalog = json.loads((ROOT / "ios/App/Resources/Localizable.xcstrings").read_text(encoding="utf-8"))["strings"]
    legends = tv_legends()
    assert {"Saltar 5", "Grupo", "Otra consola", "Categoría", "De 10 en 10", "Cambiar de campo"} <= set(legends), \
        "la búsqueda ya no encuentra las leyendas de las teclas de saltar"
    missing = {text: where for text, where in legends.items()
               if "en" not in (catalog.get(text, {}).get("localizations") or {})}
    assert not missing, ("Leyendas de la TV sin inglés en el catálogo del iPhone (agrégalas a TV_LEGENDS en "
                         f"scripts/ios_strings.py y al catálogo): {missing}")

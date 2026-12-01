"""El demo (`scripts/demo_server.py`) es lo primero para ver la interfaz y lo usan las pruebas de humo: su OneDrive de
mentira tiene que decir todo lo que la biblioteca le pregunta al de verdad. Del 30 nov al 1 dic Ajustes daba 500 en el
demo porque no sabía `can_write`, y las pruebas de humo de la CI quedaron en rojo días (solo corren en Windows)."""

import re
from pathlib import Path

from orbital.library.onedrive import OneDrive

ROOT = Path(__file__).resolve().parents[1]


def test_the_fake_onedrive_says_everything_the_library_asks():
    asked = set(re.findall(r"client\.(\w+)", (ROOT / "orbital" / "onedrive_library.py").read_text(encoding="utf-8")))
    properties = {name for name, value in vars(OneDrive).items() if isinstance(value, property)}
    demo = (ROOT / "scripts" / "demo_server.py").read_text(encoding="utf-8")
    fake = demo[demo.index("class DemoOneDrive"):demo.index("lib.client = DemoOneDrive()")]
    missing = sorted(name for name in asked & properties if not re.search(rf"\b{name}\b", fake))
    assert not missing, f"El OneDrive del demo no dice {missing}: Ajustes daría 500 en el demo y en las pruebas de humo"

"""El control de las apps de consola llena la pantalla del iPhone, también la del Duo abierto (regla en parches/README.md,
7 dic 2026: Pikmin y Battlefront II se veían en una franja al centro con negro a los lados)."""

from pathlib import Path

PARCHES = Path(__file__).resolve().parents[1] / "docs" / "producto" / "emulacion-iphone" / "parches"


def test_la_piel_se_reparte_a_lo_ancho() -> None:
    for motor in ("dukex", "icube"):
        parche = (PARCHES / f"{motor}.patch").read_text(encoding="utf-8")
        assert "+" in parche and "spreadX" in parche, f"{motor}: los botones deben repartirse a todo el ancho"
        assert "func widened" in parche, f"{motor}: el juego debe crecer a lo ancho sin tapar los botones"

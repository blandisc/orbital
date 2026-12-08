"""El control de las apps de consola llena la pantalla del iPhone, también la del Duo abierto (regla en parches/README.md,
7 dic 2026: Pikmin y Battlefront II se veían en una franja al centro con negro a los lados)."""

from pathlib import Path

PARCHES = Path(__file__).resolve().parents[1] / "docs" / "producto" / "emulacion-iphone" / "parches"


def test_la_piel_se_reparte_a_lo_ancho() -> None:
    for motor in ("dukex", "icube"):
        parche = (PARCHES / f"{motor}.patch").read_text(encoding="utf-8")
        assert "+" in parche and "spreadX" in parche, f"{motor}: los botones deben repartirse a todo el ancho"
        assert "func widened" in parche, f"{motor}: el juego debe crecer a lo ancho sin tapar los botones"
        # 8 dic 2026 (Fer en el Duo: «apachurrado por los lados» y «el stick está mal dibujado»): parado, el control baja y se
        # achica lo justo para que el juego llene el ancho, y el dibujo del fondo va en pedazos con cada botón (sin estirar).
        assert "func controlScale" in parche and "minControlScale: CGFloat = 0.8" in parche, (
            f"{motor}: parado, el juego debe llenar el ancho con el control debajo")
        assert ("artFrames" if motor == "icube" else "artCrops") in parche, (
            f"{motor}: el dibujo de la piel debe ir con cada botón, no en una franja al centro")


PIEL_DELTA = Path(__file__).resolve().parents[1] / "ios" / "Engines" / "OrbitalDeltaMotor" / "Piel" / "hacer-piel.swift"


def test_los_juegos_de_dentro_llenan_el_duo_abierto() -> None:
    """GBA y GB/GBC no traen acomodo para el Duo abierto y Delta caía al del iPhone (botones al doble y el juego angosto
    con negro a los lados; acostado, la piel de parado encima del juego). La piel de Orbital lo arma; el DS crece arriba."""
    piel = PIEL_DELTA.read_text(encoding="utf-8")
    assert 'iphone["inner"] = ["portrait": duoParadoDesde' in piel, "GBA y GB/GBC necesitan su acomodo del Duo abierto"
    assert '"landscape": duoAcostadoDesde' in piel, "acostado en el Duo: el juego grande y los botones en las orillas"
    assert "inner[\"portrait\"] = dsParadoMasGrande" in piel, "DS parado en el Duo: la pantalla de arriba a lo ancho"
    # El control parado llena el ancho y el juego también: la escala sale del alto que deja el juego a todo el ancho.
    assert "duoParado.height - duoParado.width / proporcion" in piel, "parado, el juego va a todo el ancho"
    assert 'reps.filter { $0.key == "iphone" }' in piel, "el acomodo del Duo se arma antes de quitar iPad"
    # Antes de quitar iPad: el bloque del Duo va antes de «Armar la piel nueva».
    assert piel.index("MARK: El iPhone Duo abierto") < piel.index("MARK: Armar la piel nueva")


def test_al_girar_la_piel_se_vuelve_a_poner() -> None:
    """Dentro de SwiftUI, DeltaCore no se entera del giro y dibujaba la piel de la postura anterior (7 dic 2026)."""
    motor = (PIEL_DELTA.parents[1] / "Sources" / "OrbitalDeltaMotor.swift").read_text(encoding="utf-8")
    assert "let giro = traits != postura" in motor, "al cambiar de postura la piel se pone de nuevo"
    assert "giro || controllerView.controllerSkin?.identifier != quiere.identifier" in motor

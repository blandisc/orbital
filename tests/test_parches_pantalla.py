"""El juego llena la pantalla del iPhone, también la del Duo abierto, y el control se toca donde se dibuja (regla en
parches/README.md, 7 y 8 dic 2026)."""

from pathlib import Path

PARCHES = Path(__file__).resolve().parents[1] / "docs" / "producto" / "emulacion-iphone" / "parches"


def test_la_piel_se_queda_a_su_tamano_con_el_juego_en_su_hueco() -> None:
    """8 dic 2026: repartir los botones y cortar el dibujo en pedazos dejó cuadros negros, X y Y cortadas y sticks que no
    respondían en iCube; agrandar el juego lo dejaba medio tapado por el negro de la piel. Prioridad: que funcione. En iCube
    y DukeX la piel va a su tamaño y al centro, y el juego en el hueco que ella le deja."""
    for motor in ("dukex", "icube"):
        agregado = "\n".join(l for l in (PARCHES / f"{motor}.patch").read_text(encoding="utf-8").splitlines() if l.startswith("+"))
        for prohibido in ("spreadX", "artFrames", "artCrops", "controlScale", "func widened"):
            assert prohibido not in agregado, f"{motor}: la piel no se reparte, no se corta y el juego no crece ({prohibido})"
    icube = (PARCHES / "icube.patch").read_text(encoding="utf-8")
    assert "OrbitalSkinTouchTests" in icube, "iCube: cada botón se toca donde se dibuja, en el Duo y en el 17 Pro"


def test_en_el_duo_parado_la_piel_entera_crece_hasta_el_ancho() -> None:
    """Fer, 8 dic 2026: «Xbox… sigue apretado de los lados. En modo dúo parado no llena la pantalla». Cuenta la franja de
    los botones: la piel crece por igual hasta el ancho sin achicar el juego, que llena lo de arriba; la piel es negra solo
    de los botones para abajo, para no tapar el juego."""
    icube = (PARCHES / "icube.patch").read_text(encoding="utf-8")
    assert "static func wideStandingGame" in icube and "let band = bottom - top + bandGap" in icube
    assert "testTheDuoGrowsTheWholeSkinToTheWidthAndTheGameAboveTheControls" in icube
    dukex = (PARCHES / "dukex.patch").read_text(encoding="utf-8")
    assert "let band = bottom - top + 8" in dukex, "DukeX: la misma franja que iCube"
    piel = PIEL.read_text(encoding="utf-8")
    assert 'let pie = max(0, (items.compactMap { rect($0["frame"]) }.map(\\.minY).min() ?? 0) - 8)' in piel, (
        "negro solo de los botones para abajo")
    assert "let franja = abajo - arriba + 8" in (PIEL.parent / "revisar-control.swift").read_text(encoding="utf-8"), (
        "el revisor acomoda la piel igual que las apps")


PIEL = Path(__file__).resolve().parents[1] / "ios" / "Engines" / "OrbitalDeltaMotor" / "Piel" / "piel-transparente.swift"


def test_el_control_de_orbital_cabe_y_la_palanca_en_su_aro() -> None:
    """8 dic 2026: la X de GameCube salía cortada en la orilla y la bolita de la palanca medía casi el doble de su aro."""
    piel = PIEL.read_text(encoding="utf-8")
    assert "!dentro.contains(r)" in piel, "ningún botón se sale de la pantalla"
    assert "let bolitaEnElAro: CGFloat = 0.72" in piel and "min(base.width, base.height) * bolitaEnElAro" in piel, (
        "la bolita de la palanca cabe en su aro")


VIDRIO = PIEL.parent / "vidrio.swift"
HACER = PIEL.parent / "hacer-piel.swift"
# El dibujo de la piel de los juegos de dentro vive aquí desde el 11 dic 2026 (JC2-A): lo comparten el script de la Mac
# (hacer-piel.swift) y el editor de botones del iPhone (OrbitalPiel), para que den la misma piel.
DIBUJO = PIEL.parent / "piel-dibujo.swift"


def test_cada_boton_con_su_color_y_su_dedo() -> None:
    """Fer, 8 dic 2026: «pon los colores que tenía la consola en los botones» y «cheques botones, cheques todo». Los botones
    llevan el color de la consola de verdad y cada uno se toca en al menos 44 puntos en la pantalla más chica donde se ve
    (el Duo cerrado achica la piel), sin meterse en el área de otro. El botón «Orbital» guarda aire de lo que se aprieta."""
    vidrio = VIDRIO.read_text(encoding="utf-8")
    assert "var tinte: UInt32?" in vidrio and "func esClaro" in vidrio, "el vidrio se tiñe y la letra se lee en claros"
    assert "func agrandarToques" in vidrio and "return 44 / (escalas.min() ?? 1)" in vidrio, "44 puntos de dedo"
    assert "let aireDelMenu: CGFloat = 14" in vidrio
    for archivo, consolas in ((PIEL, ('"gamecube": ["a": 0x', '"xbox": ["a": 0x')), (DIBUJO, ('"gbc": ["a": 0x', '"gba": ["a": 0x'))):
        texto = archivo.read_text(encoding="utf-8")
        assert "agrandarToques(&items" in texto, f"{archivo.name}: cada botón crece hasta el dedo"
        assert "v.tinte = colores[consola]" in texto, f"{archivo.name}: cada botón con su color"
        for consola in consolas:
            assert consola in texto, f"{archivo.name}: faltan los colores de {consola}"
    assert (PIEL.parent / "revisar-control.swift").exists(), "el revisor de cada consola en cada pantalla"


PIEL_DELTA = Path(__file__).resolve().parents[1] / "ios" / "Engines" / "OrbitalDeltaMotor" / "Piel" / "hacer-piel.swift"


def test_los_botones_de_dentro_van_como_delta() -> None:
    """Fer, 13 dic 2026: «la distribución de teclas como Delta». En el Duo abierto, GBA y GB/GBC usan la piel de iPad de Delta
    (lo que hace Delta cuando una consola no trae la suya); el DS trae la suya y su pantalla de arriba crece. Acostado,
    «Orbital» va arriba al centro como el menú de Delta (en el DS también: «arriba en medio») y el juego baja lo justo."""
    piel = PIEL_DELTA.read_text(encoding="utf-8")
    dibujo = DIBUJO.read_text(encoding="utf-8")
    assert 'iphone["inner"] = duoComoDelta(ipad)' in piel, "Duo abierto sin piel propia: la de iPad, como Delta"
    assert "dsDelDuo && pantalla == \"inner\"" in piel and "dsDelDuo && !acostado ? dsParadoMasGrande(rep)" in dibujo, \
        "DS parado en el Duo: la pantalla de arriba a lo ancho (prepararPostura, la misma que usa la prueba de toques)"
    assert "prepararPostura(valor" in piel and "if acostado { rep = orbitalArribaAlCentro(juegoATodoLoAlto(rep), tipo: tipo) }" in dibujo, \
        "acostado, «Orbital» arriba al centro"
    assert 'guard consola == "nds" || alCentro else { return rep }' in dibujo, "GB/GBC: se queda en su esquina, como Delta"
    assert "duoParadoDesde" not in dibujo and "duoAcostadoDesde" not in dibujo, "sin el acomodo propio del Duo (no era el de Delta)"
    assert piel.index('duoComoDelta(ipad)') < piel.index('reps.filter { $0.key == "iphone" }'), "el de iPad se toma antes de quitar iPad"


def test_al_girar_la_piel_se_vuelve_a_poner() -> None:
    """Dentro de SwiftUI, DeltaCore no se entera del giro y dibujaba la piel de la postura anterior (7 dic 2026)."""
    motor = (PIEL_DELTA.parents[1] / "Sources" / "OrbitalDeltaMotor.swift").read_text(encoding="utf-8")
    assert "let giro = traits != postura" in motor, "al cambiar de postura la piel se pone de nuevo"
    assert "giro || controllerView.controllerSkin?.identifier != quiere.identifier" in motor


def test_con_mando_el_juego_llena_y_el_boton_de_inicio_regresa() -> None:
    """11 dic 2026: con mando, iCube dibujaba su tele alrededor del juego (dos barras a los lados) y no había cómo volver a
    Orbital sin tocar la pantalla. Un juego que abrió Orbital va sin tele, y el botón de inicio del mando regresa."""
    raiz = Path(__file__).resolve().parents[1] / "ios" / "Engines" / "OrbitalPartidas"
    assert "BotonDeInicio.swift" in (raiz / "copiar-a-motor.sh").read_text(encoding="utf-8"), "el botón entra a cada app"
    boton = (raiz / "Sources" / "OrbitalPartidas" / "BotonDeInicio.swift").read_text(encoding="utf-8")
    assert ".alwaysReceive" in boton and "abrirOrbital(pausa: true)" in boton, "el botón de inicio se le pide a iOS y regresa a Orbital"
    # 13 dic 2026: el emulador ponía su propio manejador al botón y borraba el de Orbital; ahora se vigila.
    assert "VigiaDeInicio {" in boton and "previo?(boton, valor, apretado)" in boton, \
        "el botón de inicio se vigila (VigiaDeInicio) y su manejador se encadena, nunca se reemplaza"
    assert "BotonOrbital.poner()" in boton, "con mando queda el botoncito casi invisible para volver a Orbital"
    for motor in ("dukex", "icube"):
        agregado = "\n".join(l for l in (PARCHES / f"{motor}.patch").read_text(encoding="utf-8").splitlines() if l.startswith("+"))
        assert "BotonDeInicio.empezar()" in agregado, f"{motor}: el juego que abrió Orbital toma el botón de inicio del mando"
    icube = "\n".join(l for l in (PARCHES / "icube.patch").read_text(encoding="utf-8").splitlines() if l.startswith("+"))
    assert "if OrbitalJugar.abiertoPorOrbital { return false }" in icube, "iCube: sin tele alrededor de un juego de Orbital"


def test_la_luz_del_boton_se_apaga_suave() -> None:
    """Fer, 13 dic 2026: «el botón de puntear desaparece muy rápido y de manera muy abrupta». La luz de un botón se apaga con
    un fundido (parche de DeltaCore, que el script aplica), y sin fundido con «Reducir movimiento». Lo del guardado (la
    partida y los momentos) lo prueban de verdad `PartidaDelMotorTests` y `BuzonTests` (revisión del 14 dic 2026)."""
    parche = (PARCHES / "deltacore.patch").read_text(encoding="utf-8")
    assert "UIView.transition(with: self.imageView" in parche or "UIView.transition(with: imageView" in parche
    assert "apagarLuz" in parche and "isReduceMotionEnabled" in parche, "el fundido tiene su duración con nombre"
    script = (PIEL_DELTA.parents[3] / "scripts" / "motor-delta.sh").read_text(encoding="utf-8")
    assert "parches/deltacore.patch" in script and "apply --reverse --check" in script, "el script pone el parche una vez"
    assert "PartidaDelMotor.swift" in script, "el motor usa el mismo código de la partida que prueba OrbitalCore"
    # Que el motor de verdad use ese código probado (revisión del 14 dic 2026): sin estas llamadas las pruebas de OrbitalCore
    # pasarían aunque el motor escribiera la partida a su modo o siguiera sin esperar al momento.
    motor = (PIEL_DELTA.parents[1] / "Sources" / "OrbitalDeltaMotor.swift").read_text(encoding="utf-8")
    assert "vigia.alEscribir(" in motor and "vigia.delJuego" in motor and "avisaElNucleo: gba" in motor \
        and "vigia.siguienteSinAviso { if vista.pauseEmulation() { _ = vista.resumeEmulation() } }" in motor \
        and "vigia.tarjetaDePausa()" in motor and "if base.armar()" in motor \
        and "BaseEnSilencio.paso(" in motor, \
        "la partida nunca se encoge y «Partida guardada» avisa según el núcleo (VigiaDePartida, probado en OrbitalCore)"
    assert "momentos.despues" in motor and "momentos.porDetras" in motor, "seguir y salir esperan al momento que se escribe"
    # La tarjeta deja de esperar la base antes de que la pausa escriba la partida (octava revisión del 14 dic 2026).
    pausar = motor[motor.index("    func pausar() {"):]
    pausar = pausar[:pausar.index("\n    }\n")]
    assert "vigia.tarjetaDePausa()" in pausar and "vista.pauseEmulation()" in pausar \
        and pausar.index("vigia.tarjetaDePausa()") < pausar.index("vista.pauseEmulation()"), \
        "en pausar(), vigia.tarjetaDePausa() va antes de vista.pauseEmulation()"
    assert "alCerrar: { MainActor.assumeIsolated { despues() } }" in motor, "salir marca la pausa rápida con el .sav ya escrito"
    assert "gameViewControllerShouldResumeEmulation" in motor and "ReanudarDelta.puede(" in motor, \
        "DeltaCore no reanuda debajo de la pausa"
    # El orden importa: `vista.game = juego` crea el núcleo (y su `saveHandler`), y la partida se vigila justo después, antes de
    # que DeltaCore lo arranque en `viewWillAppear`; antes de crearlo no habría a quién vigilar, y después de arrancar se
    # escapaba la primera escritura (revisión del 14 dic 2026).
    inicio = motor.index("init(juego: JuegoDeOrbital, alPausar:")
    fin = motor.index("\n    }\n", inicio)
    cuerpo = motor[inicio:fin]
    assert "vigilarPartida()" in cuerpo, "la partida se vigila desde init"
    assert cuerpo.index("vista.game = juego") < cuerpo.rindex("vigilarPartida()"), "vigilarPartida va después de crear el núcleo"
    assert "vigilarPartida()" not in cuerpo[cuerpo.index("vista.alEmpezar"):cuerpo.index("vista.delegate")], \
        "no espera a que el juego ya corra"


def test_la_app_que_toma_el_pedido_dice_que_juego_abrio() -> None:
    """Quinta revisión del 14 dic 2026: tomar el pedido del buzón no es abrir el juego. Toda app que toma el pedido
    (`Buzon.tomar`) dice cuál abrió de verdad con `Buzon.jugando`, para que la pausa (`orbital-ios://pausa?juego=…`) sea
    la del juego que tienes abierto allá y no la de un pedido que falló."""
    con_buzon = []
    for parche in sorted(PARCHES.glob("*.patch")):
        agregado = "\n".join(l for l in parche.read_text(encoding="utf-8").splitlines() if l.startswith("+"))
        if "Buzon.tomar(" not in agregado:
            continue
        con_buzon.append(parche.stem)
        assert "Buzon.jugando(" in agregado, f"{parche.stem}: toma el pedido y nunca dice qué juego abrió (Buzon.jugando)"
    assert con_buzon, "al menos una app de consola toma el pedido del buzón"

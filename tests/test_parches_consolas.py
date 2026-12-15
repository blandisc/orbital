"""Las apps de consola (iCube y DukeX): que abran, que el mando apriete los gatillos completos, que el juego vaya primero a
lo ancho, que junten cualquier juego y que arranquen sin logo (reglas en parches/README.md, 14 dic 2026)."""

import re
import shutil
import subprocess
import tempfile
from pathlib import Path

import pytest

RAIZ = Path(__file__).resolve().parents[1]
PARCHES = RAIZ / "docs" / "producto" / "emulacion-iphone" / "parches"
PIEL = RAIZ / "ios" / "Engines" / "OrbitalDeltaMotor" / "Piel"
# Las apps viven fuera de git (parches/README.md); las pruebas que las compilan o las corren se saltan si no están.
DUKEX = Path("/var/tmp/orbital-motores/dukex/ios/DukeX/DukeX")
ICUBE_PIEL = Path("/var/tmp/orbital-motores/icube/Source/iOS/App/Common/Resources/BundledSkins/orbital-gamecube.manicskin")


def con_swift() -> None:
    if shutil.which("xcrun") is None:
        pytest.skip("sin xcrun (no es una Mac)")


def agregado(motor: str) -> str:
    texto = (PARCHES / f"{motor}.patch").read_text(encoding="utf-8")
    return "\n".join(l for l in texto.splitlines() if l.startswith("+"))


def test_una_app_de_consola_no_se_entrega_si_no_abre() -> None:
    """Fer, 13 dic 2026: «GameCube está tronando». iCube 13 se cerraba al abrir: PVLookup subió solo a la 1.2.2, armada con
    un SQLite más nuevo que el de la app («Symbol not found: SQLite.Connection.JournalMode»). Las dependencias que llegan
    compiladas van fijas, y antes de entregar se revisa que cada biblioteca encuentre lo que pide."""
    icube = agregado("icube")
    assert 'PVLookup.git", requirement: .exact("1.2.1")' in icube, "PVLookup fijo en la que se armó con PVDependencies 1.0.1"
    revisor = RAIZ / "ios" / "scripts" / "revisar-simbolos.py"
    assert revisor.exists() and "dyld_info" in revisor.read_text(encoding="utf-8")
    readme = (PARCHES / "README.md").read_text(encoding="utf-8")
    assert "**Regla: una app de consola no se entrega si no abre.**" in readme
    assert "ios/scripts/instalar-consola.sh" in readme
    texto = revisor.read_text(encoding="utf-8")
    assert "weak-import" in texto and "-linked_dylibs:" in texto and "PlugIns" in texto and "returncode" in texto
    assert "revisar-simbolos.py" in (RAIZ / "ios" / "scripts" / "instalar-consola.sh").read_text(encoding="utf-8")


def test_el_mando_aprieta_el_gatillo_completo() -> None:
    """Fer, 13 dic 2026: «Luigi's Mansion no detecta cuando dejo presionado el gatillo derecho». Los gatillos de GameCube
    tienen recorrido y clic al fondo; el perfil del mando solo ponía el recorrido, y Luigi's Mansion aspira con el clic."""
    icube = agregado("icube")
    assert "+Triggers/R = `R Trigger`" in icube and "+Triggers/L = `L Trigger`" in icube, "el perfil trae el clic"
    assert "static func gatillosCompletos(" in icube, "a un mando ya configurado se le agrega el clic"
    assert "completarGatillos()" in icube
    assert "guard !defaults.bool(forKey: gatillosHechos)" in icube, "una sola vez"
    assert "final class OrbitalGatillosTests" in icube and "DUALSHOCK 4 Wireless Controller" in icube, "con el archivo real"


def test_el_juego_va_primero_a_lo_ancho() -> None:
    """Fer, 13 dic 2026, Xbox en el Duo: «no ocupa los extremos de la derecha y la izquierda». Parado en una pantalla más
    ancha que la piel, el juego va a todo lo ancho con su forma y los botones toman lo que queda (nunca más chicos que a su
    tamaño). Igual en iCube, DukeX y el revisor del control. Tercera revisión del 14 dic 2026: «todo lo ancho» es el ancho
    entre las áreas seguras de los lados (la barra de sensores del Duo); lo prueban SkinLayoutTests y el revisor."""
    assert "max(fitScale, (free - side / shape) / band)" in agregado("icube")
    assert "max(scale, (free - lados.width / shape) / band)" in agregado("dukex")
    revisor = (RAIZ / "ios" / "Engines" / "OrbitalDeltaMotor" / "Piel" / "revisar-control.swift").read_text(encoding="utf-8")
    assert "max(s, (libre - ancho / forma) / franja)" in revisor
    assert "XCTAssertEqual(game.width, 669, accuracy: 0.5" in agregado("icube"), "la prueba de iCube pide el juego a lo ancho"


def test_a_lo_ancho_solo_si_cada_boton_se_sigue_tocando() -> None:
    """XA-B (14 dic 2026, mientras Fer decide): el juego va a lo ancho solo si ningún botón queda de menos de 44 puntos; si no,
    como antes. Solo con la piel de Orbital, debajo del área segura. El revisor sale con 1 si suben las fallas."""
    icube, dukex = agregado("icube"), agregado("dukex")
    assert "smallestTouch(rep) * gameFirst >= fingerSize - 0.5" in icube
    assert "smallestTouch * gameFirst >= 44 - 0.5" in dukex
    assert "max(wideTop, safeTop)" in icube and "max(24, safeAreaInsets.top)" in dukex
    assert "wide: skin.letsGameGoWide" in icube and "definition.identifier == Self.orbitalIdentifier" in dukex
    assert "func testTheDuoKeepsTheControlsBigWhenFullWidthWouldShrinkOne()" in icube
    assert 'forResource: "orbital-gamecube", withExtension: "manicskin"' in (PARCHES / "icube.patch").read_text(encoding="utf-8")
    revisor = (RAIZ / "ios" / "Engines" / "OrbitalDeltaMotor" / "Piel" / "revisar-control.swift").read_text(encoding="utf-8")
    assert "toqueMenor * juegoPrimero >= dedo - 0.5" in revisor
    assert "--conocidas=" in revisor and "exit(1)" in revisor
    assert '"quickSave": "Guardar"' in revisor, "también los botones de la app"


def test_icube_junta_cualquier_juego_de_gamecube() -> None:
    """iCube solo juntaba con la TV las partidas de los juegos que ya había abierto Orbital. Ahora, al arrancar cualquier
    juego de GameCube, recuerda su lugar (`gc-<código>`) sin traer nada encima de la tarjeta que ya está usando."""
    icube = agregado("icube")
    assert "recordarElQueArranco()" in icube
    assert 'recordar("gc-" + disco.lowercased(), disco: disco, traer: false)' in icube
    assert "!TVEmulationBridge.isCurrentSystemWii()" in icube
    assert "TarjetaGameCube.recordar(lugar, disco: disco, en: antes)" in icube, "un disco, un lugar"
    # Antes que nada al arrancar: lo que llegue tarde de la TV ya no pisa la tarjeta a media partida.
    inicio = icube.index("OrbitalPartidas.shared?.cerrarPlazo()")
    assert inicio < icube.index("MotorInfo.anotarRapido(JitManager")


def test_sin_logo_entre_los_telones() -> None:
    """La pantalla de arranque de iCube y DukeX es negra: entre el telón de Orbital y el de la app no sale su logo."""
    assert 'hidden="YES"' in agregado("icube") and "LaunchBlack" in agregado("dukex")


def test_xbox_arma_el_jit_fuera_del_hilo_principal() -> None:
    """Fer, 13 dic 2026: «tronó con el de lanzar». La zona de JIT se arma en un hilo aparte antes de xemu_ios_main. Eso no
    quita el cierre del vigilante (0x8BADF00D): el depurador detiene la app entera en cada pedido. No se da por arreglado; la
    bitácora dice cuándo empezó y cuánto tardó, para medirlo en el iPhone (revisión del 14 dic 2026)."""
    dukex = agregado("dukex")
    assert 'dlsym(handle, "xemu_ios_universal_jit_early_setup")' in dukex
    assert "await Task.detached(priority: .userInitiated) { armar(tamano) }.value" in dukex
    assert "NO quita el cierre del vigilante (0x8BADF00D)" in dukex, "el comentario no lo da por arreglado"
    parche = (PARCHES / "dukex.patch").read_text(encoding="utf-8")
    assert parche.index("armar(tamano) }.value") < parche.index("let status = Self.invoke("), "antes de arrancar el núcleo"
    assert parche.index('unsetenv("XEMU_IOS_DIRECT_RWX_COPY")') < parche.index("armar(tamano) }.value"), "como lo deja invoke"
    assert "horaConMilisegundos(inicio)" in dukex and "ms)\")" in dukex, "la hora y lo que tardó, en la bitácora"


def test_volver_a_jugar_no_tapa_el_juego_abierto() -> None:
    """Con el juego ya abierto, volver a picar «Jugar» en Orbital no pone el telón encima (se quedaba 45 s): primero se
    pregunta si hay juego y se quita el telón, y solo sin juego se muestra; en DukeX, antes de esperar nada."""
    for motor, hay_juego in (("dukex", "if runtime.state.isRunning {"), ("icube", "if TVEmulationBridge.isRunning() {")):
        parche = agregado(motor)
        hay, quita = parche.index(hay_juego), parche.index("TelonOrbital.quitar()", parche.index(hay_juego))
        muestra = parche.index("TelonOrbital.mostrar(nombre: pedido.nombre")
        assert hay < quita < muestra, motor
        assert "await" not in parche[hay:quita], f"{motor}: el telón se quita antes de esperar"


def archivo_del_parche(motor: str, ruta: str) -> str:
    """Un archivo nuevo tal como sale del parche (todas sus líneas son «+»)."""
    texto = (PARCHES / f"{motor}.patch").read_text(encoding="utf-8")
    inicio = texto.index(f"diff --git a/{ruta} b/{ruta}")
    fin = texto.find("\ndiff --git ", inicio + 1)
    bloque = texto[inicio:fin if fin != -1 else len(texto)].splitlines()
    cuerpo = bloque[next(i for i, l in enumerate(bloque) if l.startswith("@@")) + 1:]
    assert all(l.startswith("+") for l in cuerpo), f"{ruta} no es un archivo nuevo del parche"
    return "\n".join(l[1:] for l in cuerpo) + "\n"


def test_las_reglas_de_dukex_se_portan_bien() -> None:
    """Revisiones del 14 dic 2026, con pruebas de comportamiento (no de texto): saca `App/OrbitalReglas.swift` del parche
    (no de la copia de /var/tmp), lo compila con `parches/pruebas/dukex-reglas.swift` y lo corre. Cubre: con el JIT
    universal hay JIT con la zona armada aunque el núcleo ya haya soltado al depurador (antes la Xbox no abría nunca) y, sin
    zona, solo con un depurador pegado ahora, no con CS_DEBUGGED; el segundo juego del mismo proceso no va a StikDebug; el
    candado de 30 s no vale si ese arranque terminó; sin Title ID se compara el juego de Orbital o su carpeta (y si no se
    sabe, se avisa); el disco queda sucio desde que se enciende la Xbox, también tras un cierre de iOS, solo un final con
    estado 0 lo manda, y un fallo antes de encender no lo ensucia ni apaga la sincronización (con un OrbitalPartidas
    falso); su suite de UserDefaults se borra. Quinta revisión: las dos respuestas del disco sucio se fuerzan, contra
    OrbitalPartidas de verdad y una TV de mentiras (lo que contestas queda aquí y en la TV, sin otra pregunta), una sola
    pregunta a la vez y nunca con la Xbox encendida; la zona de JIT exige el tamaño de este arranque y, sin `ready`, que el
    depurador quedara suelto; tras usar la Xbox, otro juego pide reabrir DukeX."""
    con_swift()
    with tempfile.TemporaryDirectory() as tmp:
        reglas = Path(tmp) / "OrbitalReglas.swift"
        reglas.write_text(archivo_del_parche("dukex", "ios/DukeX/DukeX/App/OrbitalReglas.swift"), encoding="utf-8")
        exe = Path(tmp) / "reglas"
        # Con OrbitalPartidas de verdad (lo que `copiar-a-motor.sh` pone en DukeX): el disco se prueba contra él.
        partidas = sorted(str(f) for f in (RAIZ / "ios/Engines/OrbitalPartidas/Sources/OrbitalPartidas").glob("*.swift"))
        subprocess.run(["xcrun", "swiftc", "-parse-as-library", "-lz", str(reglas), *partidas,
                        str(PARCHES / "pruebas" / "dukex-reglas.swift"), "-o", str(exe)], check=True, capture_output=True)
        corrida = subprocess.run([str(exe)], capture_output=True, text=True)
    assert corrida.returncode == 0, corrida.stdout


def test_el_parche_de_dukex_usa_sus_reglas() -> None:
    """Las reglas que prueba la de arriba son las que usa la app. P_TRACED se mira una sola vez en el arranque, antes de
    armar y junto con la zona (después de armar siempre da falso: el núcleo suelta al depurador). El disco se ensucia justo
    antes de encender la Xbox, no cuando ya corre."""
    dukex = agregado("dukex")
    assert "OrbitalReglas.queHay(" in dukex and "OrbitalReglas.bloqueaLanzar(" in dukex
    assert "OrbitalReglas.vaAStikDebug(" in dukex, "el segundo juego no da otro viaje"
    # Sexta revisión: un tamaño 0 es «no se pidió» (nil), no «otro tamaño».
    assert "let zona = Self.zonaDeJIT(pedida: pedida > 0 ? pedida : nil)" in dukex
    assert "zonaLista: zona == .lista" in dukex and "Self.zonaSuelta = !OrbitalReglas.depuradorPegado()" in dukex
    # Quinta revisión: con el disco sucio no se junta antes de contestar; la pregunta va antes de lanzar, con la app al
    # frente, y la respuesta se fuerza con `DiscoConLaTV`.
    pedido = dukex[dukex.index("await OrbitalJugar.disco.resolver(alVolverAlFrente: false)") - 200:]
    assert "if OrbitalJugar.disco.sucio {" in pedido[:250] and "antesDeJugar()" in pedido[:400]
    assert pedido.index("resolver(alVolverAlFrente: false)") < pedido.index("launch(.game)")
    assert dukex.count("OrbitalJugar.preguntarPorElDisco()") == 2, "al aparecer al frente y al volver a .active"
    assert "OrbitalPartidas.shared?.forzar(Self.partida" in dukex
    assert "disco.sinPreguntar = preparadoPorOrbital" in dukex, "modo rápido: no se pregunta"
    assert "await partidas.forzar(respuesta), !encendida else" in dukex, "encendida a media subida: sigue sucio"
    assert dukex.count("OrbitalJugar.disco.hayQueReabrir") == 2, "en «Lanzar» y en el pedido de Orbital"
    assert "bool xemu_ios_universal_jit_ready(void)" in dukex, "el núcleo dice si su zona sirve sin depurador"
    parche = (PARCHES / "dukex.patch").read_text(encoding="utf-8")
    enciende = parche.index("OrbitalJugar.disco.seEnciende()")
    assert parche.index("let status = Self.invoke(", enciende) - enciende < 400, "justo antes de encender"
    assert "OrbitalJugar.juegoArranco()" not in dukex


def test_cada_app_dice_que_juego_corre_solo_cuando_arranca() -> None:
    """76f02dde6 (cuarta revisión de Juegos): `Buzon.tomar` ya no anota el juego en curso (tomar el pedido no es abrirlo).
    Cada app de consola llama `Buzon.jugando(<juego del pedido>)` donde de verdad arranca y `Buzon.jugando(nil)` al
    cerrarlo, nunca al tomar el pedido. El comportamiento lo prueban el arnés de DukeX (`OrbitalReglas.enCurso`) y
    `OrbitalPedidoTests` de iCube; Olympus y MeloNX no se compilan aquí."""
    for motor, arranca in (("dukex", "Buzon.jugando(OrbitalReglas.enCurso(arrancoUnJuego:"),
                           ("icube", "Buzon.jugando(juego)"), ("olympus", "Buzon.jugando(pedido.juego)"),
                           ("melonx", "Buzon.jugando(juegoDelPedido(arranca: titleId")):
        parche = agregado(motor)
        assert arranca in parche, motor
        assert "Buzon.jugando(nil)" in parche, f"{motor}: al cerrar"
        toma = parche.index("Buzon.tomar(")
        assert "Buzon.jugando(" not in parche[toma:toma + 200], f"{motor}: no al tomar el pedido"
    icube = agregado("icube")
    assert "testOnlyAGameThatStartedIsTheOneBeingPlayed" in icube
    # Quinta revisión: la piel alta de iCube vive en SkinInfo y SkinOverlayInput; el parche de la cuarta no los llevaba y,
    # aplicado en limpio, SkinMount no compilaba (`representation(…, canvas:, safe:)`).
    parche = (PARCHES / "icube.patch").read_text(encoding="utf-8")
    for archivo in ("Skins/SkinInfo.swift", "Skins/SkinOverlayInput.swift"):
        assert f"diff --git a/Source/iOS/App/DolphiniOS/UI/Emulation/{archivo}" in parche, archivo
    assert "canvas: CGSize? = nil" in icube and "tallLandscape" in icube
    assert "arranco(juego: pedido.juego)" in icube
    # Sexta revisión: si arranca después del tope también se fija; en MeloNX, si `ryujinx.start` falla, se borra.
    assert "esElDelPedido(corre: TVEmulationBridge.currentGameID(), disco)" in icube, "solo el disco del pedido"
    assert "await arrancaTarde(juego: pedido.juego" in icube and "testAGameThatStartsLateIsStillTheOneBeingPlayed" in icube
    assert "Buzon.jugando(nil)   // Orbital: no arrancó" in agregado("melonx")


def test_lo_de_orbital_se_va_cuando_el_juego_termina_o_no_arranca() -> None:
    """Revisión del 14 dic 2026: al terminar, el siguiente juego de la biblioteca heredaba la piel, la pausa y la foto; si el
    juego no se encontraba (o el pedido no traía disco), el botón de inicio se quedaba prendido."""
    icube, dukex = agregado("icube"), agregado("dukex")
    assert "static func juegoTermino() {" in icube and "juegoDeOrbital = nil" in icube and "lugarDeOrbital = nil" in icube
    assert "Task { @MainActor in juegoTermino() }" in icube
    assert "testWhenTheGameEndsOrbitalsGameIsForgotten" in icube
    assert 'avisar("Juego no encontrado"' in icube and 'avisar("No se pudo abrir"' in icube
    no_esta = dukex.index('title: "Juego no encontrado"')
    assert "BotonDeInicio.terminar()" in dukex[no_esta - 300:no_esta]


def test_el_clic_de_los_gatillos_se_queda() -> None:
    """Revisión del 14 dic 2026: Dolphin ya tenía los mandos en memoria y el siguiente SaveConfig borraba el clic del archivo,
    con la bandera ya puesta. Ahora se vuelve a leer a la memoria y la bandera se pone solo con un mando físico y el clic
    comprobado en el archivo."""
    icube = agregado("icube")
    assert "+ (void)reloadGCPadConfig" in icube and "Pad::LoadConfig();" in icube
    assert 'guard texto.contains("Device = MFi/") else { return false }' in icube
    assert icube.index("recargar()") < icube.index("defaults.set(true, forKey: gatillosHechos)")
    assert "testWithoutARealControllerItTriesAgainLater" in icube and "testItRunsOnlyOnceWithARealController" in icube


def test_la_franja_parada_deja_el_juego_a_lo_ancho_en_el_duo() -> None:
    """Fer, 13 dic 2026: «no ocupa los extremos de la derecha y la izquierda». Con XA-B había que escoger entre el juego a lo
    ancho y botones de 44 puntos; la franja parada de la piel de Orbital ahora es baja (Xbox 248, GameCube 220 de la piel) y no
    hay que escoger. Si alguien la crece, la piel no se arma; la prueba de iCube pide el juego a lo ancho en el Duo de pie,
    abierto y cerrado, con la piel real, y el revisor baja su tope."""
    piel = (RAIZ / "ios" / "Engines" / "OrbitalDeltaMotor" / "Piel" / "piel-transparente.swift").read_text(encoding="utf-8")
    # 14 dic 2026 (Fer: «que el control de Xbox, cuando está en modo parado, ocupe toda la pantalla»): ya no una franja baja
    # sino varias pieles paradas enteras; la baja de antes sigue para el Duo abierto.
    assert '("portraitAncho", 248)' in piel and '("portraitAncho", 220)' in piel
    assert "if abs(franja - alto) > 0.5 {" in piel
    assert 'el juego no va a todo lo ancho' in agregado("icube")
    assert "--conocidas=" in (PARCHES / "README.md").read_text(encoding="utf-8")
    revisor = (RAIZ / "ios" / "Engines" / "OrbitalDeltaMotor" / "Piel" / "revisar-control.swift").read_text(encoding="utf-8")
    # Cada pantalla con su área segura real, el SE incluido (revisión del 14 dic 2026: antes, 24 puntos en todas).
    for pantalla in ('"iphone-17-pro"', '"duo-cerrado"', '"duo-abierto"', '"iphone-se"'):
        assert pantalla in revisor
    assert "tam.height - 24" not in revisor and "y: 24 +" not in revisor
    assert "max(24, margen.arriba)" in revisor


def test_xbox_de_pie_back_orbital_y_start_hasta_abajo_en_todas() -> None:
    """Fer, 15 dic 2026: «Start, Back y Orbital estén abajo, hasta abajo en modo parado». En las tres pieles paradas de Xbox,
    la franja baja del Duo abierto incluida (donde juega Fer): Back · «Orbital» · Start en la fila de hasta abajo, nunca
    «Orbital» arriba entre los gatillos."""
    piel = (RAIZ / "ios" / "Engines" / "OrbitalDeltaMotor" / "Piel" / "piel-transparente.swift").read_text(encoding="utf-8")
    baja = piel.split("// La franja baja (el SE y el Duo abierto")[1].split("cruzMarco = ")[0]
    fila = re.findall(r'"(select|menu|start)": r\(\d+, (\d+), \d+, (\d+)\)', baja)
    assert {n for n, _, _ in fila} == {"select", "menu", "start"}, "Back, «Orbital» y Start en la franja baja"
    pie = max(int(y) + int(h) for y, h in re.findall(r'r\(\d+, (\d+), \d+, (\d+)\)', baja))
    for nombre, y, h in fila:
        assert pie - (int(y) + int(h)) <= 10, f"{nombre} va hasta abajo"
    assert '"menu": r(160, 620' not in piel, "«Orbital» ya no va entre los gatillos"


def test_de_pie_el_control_llena_lo_de_abajo() -> None:
    """Fer, 14 dic 2026: «que el control de Xbox, cuando está en modo parado, ocupe toda la pantalla». La piel de Orbital trae
    varias pieles paradas (alta, media, ancha y, en GameCube, baja), cada una entera y con su dibujo; DukeX, iCube y el revisor
    usan la más alta que quepa con el juego a todo lo ancho arriba, en cualquier pantalla de pie (antes solo en una más ancha
    que la piel, el Duo). El revisor falla si quedan más de 40 puntos sin botones entre el juego y el control o si los botones
    no llegan a los lados; lo mismo `OrbitalSkinTouchTests` de iCube y el arnés de DukeX en el simulador."""
    piel = (PIEL / "piel-transparente.swift").read_text(encoding="utf-8")
    for postura in ('"portrait", 500', '"portraitMedio", 370', '"portraitMedio", 336', '"portraitBajo", 186'):
        assert postura in piel, postura
    assert "func paradoAlto(alto: CGFloat, tam: CGSize)" in piel and "posturas[nombre] = rep" in piel
    dukex, icube = agregado("dukex"), agregado("icube")
    assert 'static let standingKeys = ["portrait", "portraitMedio", "portraitAncho", "portraitBajo"]' in dukex
    assert "self.standingFits($0, bounds: bounds, safeAreaInsets: safeAreaInsets)" in dukex
    assert "lados.width / bounds.height > designSize.width / designSize.height + 0.01" not in dukex, "en toda pantalla de pie"
    assert 'static let shorterStandingKeys = ["portraitMedio", "portraitAncho", "portraitBajo"]' in icube
    assert "SkinLayout.standingFits($0, canvas: canvas, safe: safe)" in icube
    assert "side / canvas.height > map.width / map.height + 0.01" not in icube
    assert "un hueco sin botones entre el juego y el control" in icube
    revisor = (PIEL / "revisar-control.swift").read_text(encoding="utf-8")
    assert "let huecoParado: CGFloat = 40" in revisor and "sin botones entre el juego y el control" in revisor
    assert "parado, los botones no llegan a los lados" in revisor
    # Revisión del 14 dic 2026: con espacio de sobra el juego iba centrado y dejaba 65 a 85 puntos de hueco (iPhone Air, iPad
    # partido, 1 punto más de área segura). Ahora va pegado al control y lo que sobra queda arriba; un barrido de pie (anchos
    # de 375 a 700, altos de 600 a 1200, siete áreas seguras de arriba) lo cuida en el revisor, en iCube y en el arnés de DukeX.
    assert "wideGame = CGRect(x: lados.midX - width / 2, y: bounds.minY + above + room - height" in dukex
    assert "let game = CGRect(x: centreX - width / 2, y: above + room - height" in icube
    assert "y: margenArriba + sobra - h, width: w" in revisor
    assert "let barrido: [Pantalla] = {" in revisor and "for arriba in [0, 20, 47, 56, 59, 62, 68]" in revisor
    assert "func testStandingSweepKeepsTheGameWideAndTheControlsClose()" in icube
    arnes = (PARCHES / "pruebas" / "dukex-piel-arnes.swift").read_text(encoding="utf-8")
    assert "for arriba in [0, 20, 47, 56, 59, 62, 68]" in arnes and "puntos entre el juego y el control" in arnes
    # Revisión de e0e457793: la piel parada se escoge midiendo el ancho del juego y los toques de 44 (en 375×825 con 68 la
    # alta «cabía» por 0.4 puntos y el juego quedaba bajo la isla), y el barrido revisa todo, no solo lo de `parado,`.
    assert "&& Self.smallestTouch(representation) * scale >= 44 - 0.5" in dukex
    assert "&& smallestTouch(rep) * scale >= fingerSize - 0.5" in icube
    assert "&& toqueMasChico(rep) * s >= dedo - 0.5" in revisor
    assert "let suyas = problemas\n" in revisor and 'hasPrefix("parado,") ||' not in revisor
    assert 'consola == "xbox"' in revisor   # el respaldo de DukeX va al centro (`AVMakeRect`)
    assert "el juego empieza bajo la isla" in icube and "el juego empieza en" in arnes


def test_al_girar_manda_la_forma_de_la_pantalla() -> None:
    """Fer, 13 dic 2026: «cuando lo rotas y regresas se queda roto». DukeX escogía la piel parada o acostada por la postura de
    la escena, que a media vuelta todavía es la de antes: la piel de una postura quedaba en la pantalla de la otra y, como el
    tamaño ya no cambiaba, nadie la rearmaba. Ahora manda la forma de la vista (la postura solo en una cuadrada). El arnés
    (`parches/pruebas/dukex-piel-arnes.swift`) lo prueba con el código de la app: girar da lo mismo que abrir así."""
    dukex = agregado("dukex")
    assert 'if abs(bounds.width - bounds.height) > 1 { return bounds.width > bounds.height ? "landscape" : "portrait" }' in dukex
    assert "if !previewMode, abs(bounds.width - bounds.height) > 1 {" in dukex
    arnes = (PARCHES / "pruebas" / "dukex-piel-arnes.swift").read_text(encoding="utf-8")
    assert "al girar:" in arnes and "vista al regresar" in arnes
    # En el Duo abierto la piel es más grande que su PDF: `getDrawingTransform` no agranda, y el dibujo se quedaba chico, al
    # centro y encima del juego, con los toques en otro lugar. El arnés mide que lo dibujado llegue a las orillas.
    assert "page.getDrawingTransform(" not in dukex and "cgContext.concatenate(Self.fit(page.getBoxRect(.mediaBox), in: bounds))" in dukex
    assert "el dibujo ocupa de" in arnes and "func orillasDibujadas(" in arnes
    # Si ninguna piel parada cabe entera, la más baja (como iCube y el revisor), no la alta.
    assert "?? paradas.last" in dukex


def test_el_arnes_de_la_piel_de_dukex_compila_con_el_parche() -> None:
    """El arnés junta los archivos de la piel tal como quedan con el parche (el índice de git de DukeX, que es lo que sale
    en `dukex.patch`: se comprueba que sean iguales) y compila para el simulador. Con `ORBITAL_SIM_UDID` (el simulador encendido y con su candado), además lo corre con `-revisar`: de pie el
    juego arriba a lo ancho y los botones llenan lo de abajo en el 17 Pro, el SE y el Duo cerrado y abierto; acostado,
    entre los lados; girar y regresar deja todo igual."""
    con_swift()
    if not (DUKEX / "Skins" / "Orbital.manicskin").exists():
        pytest.skip("DukeX no está en /var/tmp/orbital-motores")
    import os
    repo = DUKEX.parents[2]
    indice = subprocess.run(["git", "-C", str(repo), "diff", "--cached"], capture_output=True, text=True).stdout
    assert indice == (PARCHES / "dukex.patch").read_text(encoding="utf-8"), "dukex.patch no es lo preparado en DukeX"

    def archivo_parchado(ruta: str) -> str:
        return subprocess.run(["git", "-C", str(repo), "show", f":{ruta}"], capture_output=True, text=True, check=True).stdout

    with tempfile.TemporaryDirectory() as tmp:
        base = Path(tmp) / "dukex"
        carpeta = base / "ios" / "DukeX" / "DukeX"
        (carpeta / "Presenter" / "ManicSkin").mkdir(parents=True)
        (carpeta / "Skins").mkdir()
        for nombre in ("ManicSkinModels.swift", "ManicSkinTouchControlsView.swift", "ManicSkinVirtualController.swift"):
            ruta = f"ios/DukeX/DukeX/Presenter/ManicSkin/{nombre}"
            destino = carpeta / "Presenter" / "ManicSkin" / nombre
            if nombre == "ManicSkinVirtualController.swift":
                destino.write_bytes((DUKEX / "Presenter" / "ManicSkin" / nombre).read_bytes())   # el parche no lo toca
            else:
                destino.write_text(archivo_parchado(ruta), encoding="utf-8")
        (carpeta / "Skins" / "Orbital.manicskin").write_bytes((DUKEX / "Skins" / "Orbital.manicskin").read_bytes())
        exe = Path(tmp) / "arnes"
        compilado = subprocess.run(["xcrun", "--sdk", "iphonesimulator", "swiftc", "-target", "arm64-apple-ios17.0-simulator",
                                    "-parse-as-library", *sorted(str(f) for f in (carpeta / "Presenter" / "ManicSkin").glob("*.swift")),
                                    str(PARCHES / "pruebas" / "dukex-piel-arnes.swift"), "-o", str(exe)], capture_output=True, text=True)
        assert compilado.returncode == 0, compilado.stderr[-2000:]
        udid = os.environ.get("ORBITAL_SIM_UDID")
        if udid:
            corrida = subprocess.run(["zsh", str(PARCHES / "pruebas" / "dukex-piel.sh"), udid, "-revisar", str(base)],
                                     capture_output=True, text=True, timeout=600)
            assert corrida.returncode == 0, corrida.stdout + corrida.stderr


def test_acostado_cada_boton_tiene_su_casilla_de_44() -> None:
    """14 dic 2026: acostados quedaban 19 botones de menos de 44 puntos en Xbox y GameCube (RS de 33 en el Duo cerrado, X y
    Y de GameCube…). Cada botón tiene su casilla en la franja de su lado: es su toque, mide 44 puntos en la pantalla más
    chica, no se encima con otra ni se mete al juego; si no cabe, la piel no se arma."""
    piel = (RAIZ / "ios" / "Engines" / "OrbitalDeltaMotor" / "Piel" / "piel-transparente.swift").read_text(encoding="utf-8")
    assert "minimo: minimoAcostadoEntreLados(tam: tam, alto: alto), alto: alto)" in piel
    assert "if min(c.width, c.height) < minimo - 0.5 {" in piel and "if c.intersects(juego) {" in piel
    assert "where c.intersects(d) {" in piel and "Toques acostados de" in piel
    assert "bordesDeCasilla(&items)" in piel, "el toque es la casilla, aunque lo que se ve sea chico"


def test_el_revisor_compara_contra_las_fallas_conocidas_por_nombre() -> None:
    """Tercera revisión del 14 dic 2026: el revisor del control compara contra una lista con nombre, no contra un número.
    Con la lista sale bien; si una falla de la lista ya no pasa, o falta una, sale con 1. Mide el juego y los botones dentro
    de las cuatro áreas seguras de cada pantalla."""
    con_swift()
    xbox = DUKEX / "Skins" / "Orbital.manicskin"
    if not xbox.exists() or not ICUBE_PIEL.exists():
        pytest.skip("las pieles de iCube y DukeX no están en /var/tmp/orbital-motores")
    delta = RAIZ / "ios" / "Vendor" / "motores" / "delta" / "iphoneos" / "OrbitalDeltaMotor.framework"
    pieles = [f"gba={delta / 'Orbital-gba.deltaskin'}", f"gbc={delta / 'Orbital-gbc.deltaskin'}",
              f"nds={delta / 'Orbital-nds.deltaskin'}", f"gamecube={ICUBE_PIEL}", f"xbox={xbox}"]
    lista = PIEL / "fallas-conocidas.txt"

    def correr(conocidas: Path) -> subprocess.CompletedProcess:
        with tempfile.TemporaryDirectory() as salida:
            return subprocess.run(["xcrun", "swift", str(PIEL / "revisar-control.swift"), salida, f"--conocidas={conocidas}",
                                   *pieles], capture_output=True, text=True)

    bien = correr(lista)
    assert bien.returncode == 0
    # Cuarta revisión del 14 dic 2026 (opción B; Fer: más ancho, no menos): acostado en el Duo, la piel alta da al juego al
    # menos 400 puntos de ancho (antes 364 en el cerrado), con cada toque de 44 o más.
    import re
    for caso in ("xbox-duo-cerrado-acostado", "xbox-duo-abierto-acostado", "gamecube-duo-cerrado-acostado",
                 "gamecube-duo-abierto-acostado"):
        m = re.search(rf"\*\*{caso}\*\* \([^;]*; juego (\d+)×\d+, toque más chico ([\d.]+)", bien.stdout)
        assert m, caso
        assert int(m.group(1)) >= 400 and float(m.group(2)) >= 44, f"{caso}: juego {m.group(1)}, toque {m.group(2)}"
    renglones = [r for r in lista.read_text(encoding="utf-8").splitlines() if r.strip() and not r.startswith("#")]
    # Quinta revisión: de Xbox y GameCube solo quedan brazos de la cruz por medir (la franja parada y la Xbox acostada en el
    # SE); acostado en el Duo y en el 17 Pro (el de Fer), ninguna.
    consolas = [r for r in renglones if r.startswith(("xbox-", "gamecube-"))]
    assert all("de la cruz se toca en" in r for r in consolas), "Xbox y GameCube, solo brazos de la cruz pendientes"
    assert not any(c in r for r in consolas for c in ("-duo-cerrado-acostado", "-duo-abierto-acostado", "-iphone-17-pro-acostado"))
    for caso in ("xbox-duo-cerrado-acostado", "gamecube-duo-cerrado-acostado"):
        linea = next(l for l in bien.stdout.splitlines() if f"**{caso}**" in l)
        assert "bien" in linea, linea
    # 14 dic 2026 («ocupe toda la pantalla»): de pie, Xbox y GameCube bien en las cuatro pantallas (el control llena lo de
    # abajo y la cruz ya se toca en 44); ninguna falla parada en la lista.
    for consola in ("xbox", "gamecube"):
        for pantalla in ("iphone-17-pro", "iphone-se", "duo-cerrado", "duo-abierto"):
            caso = f"{consola}-{pantalla}-parado"
            linea = next(l for l in bien.stdout.splitlines() if f"**{caso}**" in l)
            assert "bien" in linea, linea
    assert not any("-parado:" in r for r in consolas)
    m = re.search(r"Barrido de pie \(iCube y DukeX\): (\d+) pantallas, (\d+) fallas", bien.stdout)
    assert m and int(m.group(1)) > 1800 and m.group(2) == "0", m and m.group(0)
    with tempfile.TemporaryDirectory() as tmp:
        de_mas = Path(tmp) / "de-mas.txt"
        de_mas.write_text("xbox-duo-cerrado-parado: A se sale de la pantalla\n", encoding="utf-8")
        corrida = correr(de_mas)
        assert corrida.returncode == 1 and "Ya no falla" in corrida.stdout, "una falla arreglada se quita de la lista"


def test_xbox_un_dedo_que_se_levanta_suelta_lo_que_apretaba() -> None:
    """Fer, 15 dic 2026: «se pega el stick en el emulador de Xbox». Los toques llegan por dos caminos (directo y el puente de
    la app); el puente se saltaba el evento entero si el otro pulgar acababa de tocar, también el «soltó» del stick. Ahora el
    soltar pasa siempre, lo que sigue apretado con un dedo que ya no está se suelta, y el stick cuenta desde donde pusiste el
    dedo (CS-B), no desde su centro."""
    dukex = agregado("dukex")
    assert "for touch in touches where touch.phase == .ended || touch.phase == .cancelled {" in dukex, "el soltar no se salta"
    assert "manicSkinControlsView.forgetLiftedTouches(stillDown:" in dukex and "func forgetLiftedTouches(stillDown:" in dukex
    assert "updateThumbstick(item: activeTouch.item, element: element, point: point, origin: activeTouch.origin)" in dukex
    assert "if let click = activeTouch.clickInput { controllerBridge.setButtonInput(click, pressed: false) }" in dukex, (
        "LS/RS del doble toque se sueltan con el dedo")


def test_xbox_el_control_de_verdad_es_el_jugador_uno() -> None:
    """Fer, 15 dic 2026: «el control de Xbox no reconoce el control externo». Conectado con los botones de pantalla puestos,
    entraba al puerto 2 y ahí se quedaba al quitarse los de pantalla; el juego solo oye al 1."""
    dukex = agregado("dukex")
    assert "if (!xemu_input_get_bound(0)) {" in dukex and "xemu_input_bind(0, iter, 0);" in dukex


def test_select_orbital_start_al_centro_y_el_juego_a_todo_lo_alto() -> None:
    """Fer, 15 dic 2026 (CG-A, CL-A y su ajuste de Xbox): de pie, en Game Boy y Game Boy Advance Select y Start más grandes con
    «Orbital» en medio (a un lado se apretaba sin querer); acostados, el juego a todo lo alto con los botones encima. En Xbox,
    de pie, Back · Orbital · Start al pie, y acostado un poco más grandes. El revisor (`revisar-control.swift`) mide que nada
    se encime ni baje de 44."""
    dibujo = (PIEL / "piel-dibujo.swift").read_text(encoding="utf-8")
    assert 'if consola != "nds" { rep = selectOrbitalStart(rep, tipo: tipo) }' in dibujo
    assert "rep = orbitalArribaAlCentro(juegoATodoLoAlto(rep), tipo: tipo)" in dibujo
    assert "topeDeRedondo = 42" in (PIEL / "hacer-piel.swift").read_text(encoding="utf-8")
    xbox = (PIEL / "piel-transparente.swift").read_text(encoding="utf-8")
    assert '"select": CGRect(x: w / 2 - 47 - 8 - 58, y: yb' in xbox and 'lugar["select"] = CGRect(x: izq, y: yb' in xbox
    assert 'if consola == "xbox" { topeDeRedondo = 34 }' in xbox and "centrado(bs[0], 62, 34)" in xbox

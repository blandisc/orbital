"""Las apps de consola (iCube y DukeX): que abran, que el mando apriete los gatillos completos, que el juego vaya primero a
lo ancho, que junten cualquier juego y que arranquen sin logo (reglas en parches/README.md, 14 dic 2026)."""

from pathlib import Path

RAIZ = Path(__file__).resolve().parents[1]
PARCHES = RAIZ / "docs" / "producto" / "emulacion-iphone" / "parches"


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
    tamaño). Igual en iCube, DukeX y el revisor del control."""
    assert "max(fitScale, (free - canvas.width / shape) / band)" in agregado("icube")
    assert "max(scale, (free - bounds.width / shape) / band)" in agregado("dukex")
    revisor = (RAIZ / "ios" / "Engines" / "OrbitalDeltaMotor" / "Piel" / "revisar-control.swift").read_text(encoding="utf-8")
    assert "max(s, (libre - tam.width / forma) / franja)" in revisor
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
    assert "toqueMasChico * juegoPrimero >= dedo - 0.5" in revisor
    assert "if let tope, fallas > tope {" in revisor and "exit(1)" in revisor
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


def test_jugar_con_otro_juego_abierto_avisa() -> None:
    """Revisión del 14 dic 2026: con un juego abierto, «Jugar» con otro le cambiaba el nombre, la piel y la foto al abierto.
    Ahora se compara el disco (iCube) o el Title ID (DukeX): el mismo sigue como antes, otro avisa «Cierra X para abrir Y».
    La función es la misma en las dos apps; la de iCube la prueba OrbitalPedidoTests."""
    def funcion(parche: str) -> str:
        inicio = parche.index("static func esOtroJuego(")
        cuerpo = parche[inicio:parche.index("static func cierraParaAbrir(", inicio)]
        return "".join(l.lstrip("+").strip() for l in cuerpo.splitlines())
    icube, dukex = agregado("icube"), agregado("dukex")
    assert funcion(icube) == funcion(dukex)
    assert "final class OrbitalPedidoTests" in icube and "testAnotherDiscIsAnotherGame" in icube
    for parche in (icube, dukex):
        avisa = parche.index("esOtroJuego(abierto:")
        assert "avisar(\"Ya hay un juego abierto\"" in parche[avisa:avisa + 400]
    assert dukex.index("esOtroJuego(abierto:") < dukex.index("OrbitalJugar.juego = pedido.juego"), "sin pisar el abierto"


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
    assert 'let franjaMaxima: [String: CGFloat] = ["xbox": 248, "gamecube": 220]' in piel
    assert "if franja > franjaMaxima[consola]! + 0.5 {" in piel
    assert '["xbox", "gamecube"].contains(consola), let juego = pantallas.first {\n        items = parado(' in piel
    assert 'el juego no va a todo lo ancho' in agregado("icube")
    assert "--tope=6 " in (PARCHES / "README.md").read_text(encoding="utf-8")
    revisor = (RAIZ / "ios" / "Engines" / "OrbitalDeltaMotor" / "Piel" / "revisar-control.swift").read_text(encoding="utf-8")
    # Cada pantalla con su área segura real, el SE incluido (revisión del 14 dic 2026: antes, 24 puntos en todas).
    for pantalla in ('"iphone-17-pro"', '"duo-cerrado"', '"duo-abierto"', '"iphone-se"'):
        assert pantalla in revisor
    assert "tam.height - 24" not in revisor and "y: 24 +" not in revisor
    assert "max(24, pantalla.arriba)" in revisor


def test_acostado_cada_boton_tiene_su_casilla_de_44() -> None:
    """14 dic 2026: acostados quedaban 19 botones de menos de 44 puntos en Xbox y GameCube (RS de 33 en el Duo cerrado, X y
    Y de GameCube…). Cada botón tiene su casilla en la franja de su lado: es su toque, mide 44 puntos en la pantalla más
    chica, no se encima con otra ni se mete al juego; si no cabe, la piel no se arma."""
    piel = (RAIZ / "ios" / "Engines" / "OrbitalDeltaMotor" / "Piel" / "piel-transparente.swift").read_text(encoding="utf-8")
    assert "acomodarAcostado(items, juego: juego, tam: tam, minimo: minimoDeToque(tipo: tipo, tam: tam))" in piel
    assert "if min(c.width, c.height) < minimo - 0.5 {" in piel and "if c.intersects(juego) {" in piel
    assert "where c.intersects(d) {" in piel and "Toques acostados de" in piel
    assert "bordesDeCasilla(&items)" in piel, "el toque es la casilla, aunque lo que se ve sea chico"


def test_el_disco_de_xbox_no_sube_a_medio_escribir() -> None:
    """Revisión del 14 dic 2026: cada pausa con el botón de inicio mandaba `xbox_hdd.qcow2` con la Xbox corriendo (a medio
    escribir, y pesa mucho). Al arrancar deja de escuchar la salida; al terminar bien se manda una vez."""
    dukex = agregado("dukex")
    assert "juntarDisco(juntarAlAbrir: false, escucharSalida: false)" in dukex
    arranca = dukex.index("OrbitalJugar.juegoArranco()")
    assert dukex.index("case .running where", arranca - 400) < arranca, "al pasar a corriendo"
    termina = dukex.index("static func juegoTermino(bien: Bool) {")
    cuerpo = dukex[termina:dukex.index("static func tomarFoto()", termina)]
    assert "juntarDisco(juntarAlAbrir: false, escucharSalida: true)" in cuerpo
    assert "if bien && !vuelve { Task { @MainActor in await OrbitalPartidas.shared?.alSalir() } }" in cuerpo

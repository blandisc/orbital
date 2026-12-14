import Foundation
import XCTest
@testable import OrbitalCore

/// La partida del juego de adentro (GBA, GB/GBC y DS con el motor de Delta) y los momentos que se escriben por detrás
/// (revisión del 14 dic 2026). El motor compila este mismo código (`PartidaDelMotor.swift`).
final class PartidaDelMotorTests: XCTestCase {
    private var carpeta: URL!

    override func setUpWithError() throws {
        carpeta = FileManager.default.temporaryDirectory.appendingPathComponent("partida-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: carpeta, withIntermediateDirectories: true)
    }

    override func tearDown() { try? FileManager.default.removeItem(at: carpeta) }

    private func bytes(_ n: Int, _ valor: UInt8) -> Data { Data(repeating: valor, count: n) }

    /// Kirby: VBA-M escribe 512 B de una EEPROM de 8 KB; se completa con lo que venía de la TV.
    func testUnaEepromDe512SeCompletaHasta8KB() throws {
        let url = carpeta.appendingPathComponent("kirby.sav")
        let antes = bytes(8 * 1024, 0xAA)
        try bytes(512, 0x11).write(to: url)
        let quedo = try XCTUnwrap(PartidaDelMotor.cuidarTamano(url, antes: antes, gba: true))
        XCTAssertEqual(quedo.count, 8 * 1024)
        XCTAssertEqual(quedo.prefix(512), bytes(512, 0x11))
        XCTAssertEqual(quedo.suffix(8 * 1024 - 512), bytes(8 * 1024 - 512, 0xAA))
        XCTAssertEqual(try Data(contentsOf: url), quedo, "se escribió completa")
    }

    /// El `.sav` de mGBA con reloj (128 KB + 16) no lo lee VBA-M: lo que escribe el núcleo (128 KB) se deja pasar, sin pegarle
    /// el reloj otra vez encima.
    func testUnaPartidaConRelojDeMGBANoSeCompleta() throws {
        let url = carpeta.appendingPathComponent("pokemon.sav")
        try bytes(128 * 1024, 0x22).write(to: url)
        let quedo = try XCTUnwrap(PartidaDelMotor.cuidarTamano(url, antes: bytes(128 * 1024 + 16, 0xBB), gba: true))
        XCTAssertEqual(quedo.count, 128 * 1024)
        XCTAssertEqual(try Data(contentsOf: url).count, 128 * 1024)
    }

    /// GB/GBC con reloj MBC3: Gambatte guarda el reloj en su `.rtc`; el `.sav` de la TV con el reloj al final se encoge a la
    /// RAM y se deja pasar.
    func testEnGameBoyNadaSeCompleta() throws {
        let url = carpeta.appendingPathComponent("oro.sav")
        try bytes(32 * 1024, 0x33).write(to: url)
        XCTAssertEqual(PartidaDelMotor.cuidarTamano(url, antes: bytes(32 * 1024 + 48, 0xCC), gba: false)?.count, 32 * 1024)
        XCTAssertNil(PartidaDelMotor.completar(ahora: bytes(512, 1), antes: bytes(8 * 1024, 2), gba: false))
    }

    /// Cualquier otro encogimiento (de 32 KB a 8 KB, de 64 a 32) también pasa.
    func testOtrosEncogimientosPasan() {
        XCTAssertNil(PartidaDelMotor.completar(ahora: bytes(8 * 1024, 1), antes: bytes(32 * 1024, 2), gba: true))
        XCTAssertNil(PartidaDelMotor.completar(ahora: bytes(512, 1), antes: bytes(32 * 1024, 2), gba: true))
        XCTAssertNil(PartidaDelMotor.completar(ahora: bytes(512, 1), antes: nil, gba: true))
    }

    /// Si no se pudo escribir la completa, no se da por buena la chica: lo que se conocía no baja.
    func testSiNoSePuedeEscribirNoBaja() throws {
        struct SinLugar: Error {}
        let url = carpeta.appendingPathComponent("kirby.sav")
        try bytes(512, 0x11).write(to: url)
        XCTAssertNil(PartidaDelMotor.cuidarTamano(url, antes: bytes(8 * 1024, 0xAA), gba: true) { _, _ in throw SinLugar() })
    }

    /// «Partida guardada» solo si cambió lo que hay adentro.
    func testSoloAvisaSiCambioElContenido() {
        let a = bytes(8 * 1024, 1), b = bytes(8 * 1024, 2)
        XCTAssertFalse(PartidaDelMotor.huboCambio(antes: a, nueva: a), "lo mismo otra vez no es guardar")
        XCTAssertTrue(PartidaDelMotor.huboCambio(antes: a, nueva: b))
        XCTAssertFalse(PartidaDelMotor.huboCambio(antes: a, nueva: nil))
    }

    /// Un juego nuevo: el núcleo crea la partida vacía (no avisa) y luego guardas de verdad (sí avisa).
    func testElPrimerGuardadoDeUnJuegoNuevoAvisaSiTraeAlgo() {
        XCTAssertFalse(PartidaDelMotor.huboCambio(antes: nil, nueva: bytes(32 * 1024, 0xFF)), "la memoria recién nacida")
        XCTAssertFalse(PartidaDelMotor.huboCambio(antes: nil, nueva: bytes(8 * 1024, 0x00)))
        XCTAssertFalse(PartidaDelMotor.huboCambio(antes: nil, nueva: Data()))
        var jugada = bytes(32 * 1024, 0xFF)
        jugada[100] = 0x42
        XCTAssertTrue(PartidaDelMotor.huboCambio(antes: nil, nueva: jugada), "tu primer guardado")
        XCTAssertTrue(PartidaDelMotor.huboCambio(antes: bytes(32 * 1024, 0xFF), nueva: jugada))
    }

    /// Salir con un momento que no termina a tiempo: el cierre va detrás de él (nunca a la mitad) y salir no espera.
    func testSalirConUnMomentoAMediasCierraDetrasDeEl() {
        let fila = FilaDeMomentos()
        let orden = Orden()
        fila.porDetras({ Thread.sleep(forTimeInterval: 0.8); orden.anotar("momento"); return true }, alTerminar: { _ in })
        let antes = Date()
        let cerrado = fila.cerrar(tope: .milliseconds(150)) { orden.anotar("cierre") }
        XCTAssertFalse(cerrado)
        XCTAssertLessThan(Date().timeIntervalSince(antes), 0.6, "la vista sale sin esperar")
        XCTAssertEqual(orden.todo, [], "nada se para a media escritura")
        fila.esperar()
        XCTAssertEqual(orden.todo, ["momento", "cierre"])
        XCTAssertTrue(FilaDeMomentos().cerrar { orden.anotar("libre") }, "sin nada pendiente cierra ya")
    }

    /// GB/GBC con la partida de la TV (trae el reloj al final): Gambatte la escribe sin él. Eso no es «Partida guardada».
    func testUnaPartidaQueSoloSeAcortaNoCuentaComoGuardada() {
        var juego = bytes(32 * 1024, 0x11)
        juego[7] = 0x42
        let conReloj = juego + bytes(48, 0x07)
        XCTAssertFalse(PartidaDelMotor.huboCambio(antes: conReloj, nueva: juego), "solo se quitó el reloj")
        var otra = juego
        otra[9] = 0x43
        XCTAssertTrue(PartidaDelMotor.huboCambio(antes: conReloj, nueva: otra), "más corta pero con algo nuevo sí cuenta")
    }

    /// En un juego nuevo, lo que escribe Orbital al pausar o salir no es «guardar»; lo que escribe el juego, sí.
    func testEnUnJuegoNuevoSoloCuentaLoQueGuardaElJuego() {
        var jugada = bytes(32 * 1024, 0xFF)
        jugada[3] = 0x01
        XCTAssertFalse(PartidaDelMotor.huboCambio(antes: nil, nueva: jugada, deOrbital: true), "la escribió Orbital al pausar")
        XCTAssertTrue(PartidaDelMotor.huboCambio(antes: nil, nueva: jugada, deOrbital: false), "la guardó el juego")
    }

    private var primeraPartida: Data {
        var escrita = bytes(32 * 1024, 0xFF)
        escrita[3] = 0x01
        return escrita
    }

    /// GB/GBC (Gambatte): el núcleo nunca llama `saveUpdateHandler`, así que se compara contra una base tomada en silencio a
    /// los ~12 s de juego; desde ahí, la primera escritura que cambia cuenta aunque la haga Orbital al pausar (cuarta revisión
    /// del 14 dic 2026: el primer guardado de un juego nuevo nunca avisaba).
    func testEnGBCLaPrimeraEscrituraConAlgoAvisa() {
        let vigia = VigiaDePartida(conocida: nil, avisaElNucleo: false)
        vigia.siguienteSinAviso { XCTAssertFalse(vigia.escribio(bytes(32 * 1024, 0xFF)), "la base") }
        XCTAssertFalse(vigia.esperaBase)
        XCTAssertTrue(vigia.escribio(primeraPartida), "el juego guardó; Orbital lo escribe al pausar")
        XCTAssertFalse(vigia.escribio(primeraPartida), "lo mismo otra vez no es guardar")
    }

    /// DS (melonDS): igual que GB/GBC, nunca avisa. Al salir del juego, lo que escribe Orbital trae el guardado y cuenta.
    /// Empieza sin archivo, como melonDS: no lo crea hasta que el juego escribe.
    func testEnDSLaPrimeraEscrituraConAlgoAvisa() {
        let vigia = VigiaDePartida(conocida: nil, avisaElNucleo: false)
        vigia.siguienteSinAviso { XCTAssertFalse(vigia.escribio(bytes(512 * 1024, 0x00))) }
        XCTAssertFalse(vigia.esperaBase)
        var ds = bytes(512 * 1024, 0x00)
        ds[100] = 0x42
        XCTAssertTrue(vigia.escribio(ds))
        XCTAssertEqual(vigia.conocida, ds)
    }

    /// DS: la base a los 12 s no escribe nada si el juego aún no escribe (melonDS no crea el archivo). Se sigue esperando la
    /// base, y es la siguiente escritura de verdad (al pausar o salir), con la firma del juego (sexta revisión del 14 dic
    /// 2026).
    func testBaseSinArchivoLaFirmaPosteriorNoAvisa() {
        let vigia = VigiaDePartida(conocida: nil, avisaElNucleo: false)
        vigia.siguienteSinAviso {}   // el núcleo guardó, pero no quedó archivo: no llega ninguna escritura
        XCTAssertTrue(vigia.esperaBase, "sin escritura no hay base")
        var firma = bytes(512 * 1024, 0x00)
        firma.replaceSubrange(0..<4, with: [0x4D, 0x4B, 0x44, 0x53])
        XCTAssertFalse(vigia.escribio(firma), "la firma posterior es la base, no «Partida guardada»")
        XCTAssertFalse(vigia.esperaBase)
        var guardada = firma
        guardada[300] = 0x09
        XCTAssertTrue(vigia.escribio(guardada), "guardar después sí avisa")
    }

    /// «La siguiente es la base» solo vale antes de la primera tarjeta de pausa y en los primeros ~60 s de juego: un guardado
    /// de verdad después sí avisa (séptima revisión del 14 dic 2026).
    func testBaseVaciaUnGuardadoRealDespuesDeLaPausaSiAvisa() {
        var real = bytes(512 * 1024, 0x00)
        real[100] = 0x42
        let t0 = Date(timeIntervalSince1970: 1_000_000)

        let conPausa = VigiaDePartida(conocida: nil, avisaElNucleo: false)
        conPausa.siguienteSinAviso(en: t0.addingTimeInterval(12)) {}   // la base no escribió nada
        conPausa.tarjetaDePausa()
        XCTAssertTrue(conPausa.escribio(real, en: t0.addingTimeInterval(20)), "guardaste y luego pausaste: avisa")

        let tarde = VigiaDePartida(conocida: nil, avisaElNucleo: false)
        tarde.siguienteSinAviso(en: t0.addingTimeInterval(12)) {}
        XCTAssertTrue(tarde.escribio(real, en: t0.addingTimeInterval(12 + VigiaDePartida.ventanaDeBase + 1)),
                      "pasado el minuto desde la base, lo que escribas es tuyo")

        let pronto = VigiaDePartida(conocida: nil, avisaElNucleo: false)
        pronto.siguienteSinAviso(en: t0.addingTimeInterval(12)) {}
        XCTAssertFalse(pronto.escribio(real, en: t0.addingTimeInterval(20)), "en el minuto y sin tarjeta, es la base")

        let antesDeLaBase = VigiaDePartida(conocida: nil, avisaElNucleo: false)
        antesDeLaBase.tarjetaDePausa()
        XCTAssertFalse(antesDeLaBase.escribio(real, en: t0.addingTimeInterval(5)), "antes de la base, la firma no avisa")
    }

    /// El minuto se mide desde el intento de base, no desde que se abrió: con la app atrás a los 5 s, la base espera a que
    /// vuelvas (2 min después) y la siguiente escritura todavía es la base (octava revisión del 14 dic 2026).
    func testLaVentanaSeMideDesdeElIntentoDeBase() {
        var firma = bytes(512 * 1024, 0x00)
        firma[0] = 0x4D
        let t0 = Date()   // se abre ahora: medido desde aquí, la ventana ya habría pasado
        let vigia = VigiaDePartida(conocida: nil, avisaElNucleo: false)
        let alVolver = t0.addingTimeInterval(5 + 120 + 3)   // atrás a los 5 s, vuelve 2 min después, la base 3 s más tarde
        vigia.siguienteSinAviso(en: alVolver) {}
        XCTAssertFalse(vigia.escribio(firma, en: alVolver.addingTimeInterval(5)), "la siguiente escritura no avisa")
        var guardada = firma
        guardada[50] = 0x01
        XCTAssertTrue(vigia.escribio(guardada, en: alVolver.addingTimeInterval(10)), "lo de después sí")
    }

    /// Un temporizador por apertura; la base solo con la app activa, el núcleo corriendo y sin un momento a medio escribir
    /// (si no, se reintenta), y nada si ya no hace falta (sexta revisión del 14 dic 2026).
    func testElTemporizadorDeLaBase() {
        var base = BaseEnSilencio()
        XCTAssertTrue(base.armar())
        XCTAssertFalse(base.armar(), "un solo temporizador por apertura")
        XCTAssertEqual(BaseEnSilencio.paso(esperaBase: true, activa: true, corriendo: true, escribiendo: false), .tomar)
        XCTAssertEqual(BaseEnSilencio.paso(esperaBase: true, activa: false, corriendo: true, escribiendo: false), .reintentar,
                       "en segundo plano borraría la pausa rápida")
        XCTAssertEqual(BaseEnSilencio.paso(esperaBase: true, activa: true, corriendo: false, escribiendo: false), .reintentar,
                       "con la pausa de Orbital, al volver")
        XCTAssertEqual(BaseEnSilencio.paso(esperaBase: true, activa: true, corriendo: true, escribiendo: true), .reintentar)
        XCTAssertEqual(BaseEnSilencio.paso(esperaBase: false, activa: true, corriendo: true, escribiendo: false), .nada)
        XCTAssertGreaterThanOrEqual(BaseEnSilencio.primera, 10)
        XCTAssertLessThanOrEqual(BaseEnSilencio.primera, 15)
    }

    /// Un juego nuevo de GB/GBC o DS pone su firma en la memoria al arrancar: la primera pausa no es «Partida guardada»
    /// (quinta revisión del 14 dic 2026). Lo de antes de la base y la base misma solo se recuerdan; avisa lo que cambie
    /// después. Un juego con partida, o en GBA (que avisa), no espera base.
    func testElJuegoFormateaAlArrancarSinAviso() {
        var firma = bytes(8 * 1024, 0xFF)
        firma.replaceSubrange(0..<4, with: [0x4F, 0x52, 0x42, 0x31])
        for vacia in [nil, bytes(8 * 1024, 0xFF)] as [Data?] {
            let vigia = VigiaDePartida(conocida: vacia, avisaElNucleo: false)
            XCTAssertTrue(vigia.esperaBase)
            XCTAssertFalse(vigia.escribio(firma), "pausaste antes de la base: la firma del juego no es guardar")
            vigia.siguienteSinAviso { XCTAssertFalse(vigia.escribio(firma), "la base, en silencio") }
            XCTAssertFalse(vigia.escribio(firma), "pausar después sin guardar no avisa")
            var guardada = firma
            guardada[200] = 0x07
            XCTAssertTrue(vigia.escribio(guardada), "guardar después de la base sí avisa")
        }
        XCTAssertFalse(VigiaDePartida(conocida: firma, avisaElNucleo: false).esperaBase, "un juego con partida compara contra ella")
        XCTAssertFalse(VigiaDePartida(conocida: nil, avisaElNucleo: true).esperaBase, "GBA avisa solo")
    }

    /// GBA (VBA-M) sí avisa, 5 s después: lo que escribe Orbital solo cuenta si el juego escribió en esos 5 s (el aviso aún
    /// no llegaba); lo que llega por `delJuego` siempre cuenta. Como en el motor, el aviso del juego llega desde la cola del
    /// núcleo y desde adentro se escribe el archivo, sin trabarse con el candado.
    func testEnGBACuentaElAvisoDelJuegoYLoPendiente() {
        let nueva = VigiaDePartida(conocida: nil, avisaElNucleo: true)
        XCTAssertFalse(nueva.escribio(primeraPartida), "Orbital pausó sin que el juego hubiera escrito")
        let pendiente = VigiaDePartida(conocida: nil, avisaElNucleo: true)
        XCTAssertTrue(pendiente.escribio(primeraPartida, juegoPendiente: true), "pausaste antes de los 5 s del aviso")
        let delJuego = VigiaDePartida(conocida: nil, avisaElNucleo: true)
        let jugada = primeraPartida
        let termino = expectation(description: "no se traba")
        DispatchQueue.global().async {
            var avisa = false
            delJuego.delJuego { avisa = delJuego.escribio(jugada) }
            XCTAssertTrue(avisa, "lo guardó el juego")
            termino.fulfill()
        }
        wait(for: [termino], timeout: 5)
        XCTAssertEqual(delJuego.conocida, jugada)
    }

    /// Lo que hace el motor al escribir el núcleo no depende de la pantalla: completa la EEPROM de Kirby y avisa.
    func testAlEscribirCompletaLaEepromYAvisa() throws {
        let carpeta = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: carpeta, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: carpeta) }
        let url = carpeta.appendingPathComponent("kirby.sav")
        var tele = bytes(8 * 1024, 0x11)
        tele[0] = 0x22
        var chica = bytes(512, 0x33)
        chica[0] = 0x44
        try chica.write(to: url)
        let vigia = VigiaDePartida(conocida: tele, avisaElNucleo: true)
        let avisada = vigia.alEscribir(url, gba: true, juegoPendiente: true)
        XCTAssertEqual(try Data(contentsOf: url).count, 8 * 1024, "la partida de la TV no se encoge")
        XCTAssertEqual(avisada?.count, 8 * 1024)
        XCTAssertEqual(avisada?.prefix(512), chica)
    }

    /// Salir con un momento a medias: lo que el cierre necesita (el juego, su vista) sigue vivo hasta que termina, aunque la
    /// pantalla ya lo soltó.
    func testElCierreEncoladoMantieneVivoAlJuego() {
        // Se suelta en el hilo principal (el juego y su vista son de la pantalla; quinta revisión del 14 dic 2026).
        final class Juego {
            let alIrse: (Bool) -> Void
            init(alIrse: @escaping (Bool) -> Void) { self.alIrse = alIrse }
            deinit { alIrse(Thread.isMainThread) }
        }
        let seFue = expectation(description: "se suelta")
        nonisolated(unsafe) var enElPrincipal = false
        let fila = FilaDeMomentos()
        let suelta = DispatchSemaphore(value: 0)
        fila.porDetras({ suelta.wait(); return true }, alTerminar: { _ in })
        weak var debil: Juego?
        do {
            let juego = Juego { principal in enElPrincipal = principal; seFue.fulfill() }
            debil = juego
            XCTAssertFalse(fila.cerrar(tope: .milliseconds(50), manteniendo: [juego], {}))
        }
        XCTAssertNotNil(debil, "sigue vivo mientras el cierre espera")
        suelta.signal()
        fila.esperar()
        wait(for: [seFue], timeout: 5)
        XCTAssertNil(debil, "se suelta al terminar")
        XCTAssertTrue(enElPrincipal, "se suelta en el hilo principal, no en la cola de momentos")
    }

    /// `alCerrar` corre en el hilo principal cuando la partida ya quedó escrita, también si el cierre tuvo que esperar
    /// (octava revisión del 14 dic 2026: la pausa rápida se marcaba con la partida de antes).
    func testAlCerrarCorreCuandoElCierreTermina() {
        let fila = FilaDeMomentos()
        let suelta = DispatchSemaphore(value: 0)
        fila.porDetras({ suelta.wait(); return true }, alTerminar: { _ in })
        nonisolated(unsafe) var escrito = false, enOrden = false, enElPrincipal = false
        let cerro = expectation(description: "alCerrar")
        XCTAssertFalse(fila.cerrar(tope: .milliseconds(50), { escrito = true }, alCerrar: {
            enOrden = escrito; enElPrincipal = Thread.isMainThread; cerro.fulfill()
        }))
        XCTAssertFalse(escrito)
        suelta.signal()
        wait(for: [cerro], timeout: 5)
        XCTAssertTrue(enOrden, "después de escribir la partida")
        XCTAssertTrue(enElPrincipal)
        nonisolated(unsafe) var enSeguida = false
        XCTAssertTrue(FilaDeMomentos().cerrar({}, alCerrar: { enSeguida = true }))
        XCTAssertTrue(enSeguida, "sin esperar, aquí mismo")
    }

    /// La pausa de Orbital se quita por todos los caminos y nunca deja el juego congelado sin tarjeta.
    func testLaPausaDeOrbitalSeQuitaEnTodosLosCaminos() {
        var pausa = PausaDeOrbital()
        XCTAssertFalse(pausa.puesta, "las pausas en silencio no la ponen")
        pausa.tarjeta()
        XCTAssertTrue(pausa.puesta)
        XCTAssertEqual(pausa.seguir(escribiendo: false), .ahora)
        XCTAssertFalse(pausa.puesta, "Seguir, Esc o tocar el juego la quitan")
        XCTAssertTrue(ReanudarDelta.puede(pausado: true, pausaDeOrbital: pausa.puesta, escribiendo: false))

        // Cerrar la tarjeta con un momento escribiéndose: sigue al terminar.
        pausa.tarjeta()
        guard case .alTerminar(let turno) = pausa.seguir(escribiendo: true) else { return XCTFail("debía esperar al momento") }
        XCTAssertTrue(pausa.puesta, "mientras se escribe, DeltaCore no lo sigue solo")
        XCTAssertTrue(pausa.termino(turno: turno), "al terminar, sigue")
        XCTAssertFalse(pausa.puesta, "no se queda congelado sin tarjeta")

        // …salvo que hayas vuelto a pausar mientras: entonces manda la tarjeta nueva.
        pausa.tarjeta()
        guard case .alTerminar(let viejo) = pausa.seguir(escribiendo: true) else { return XCTFail() }
        pausa.tarjeta()
        XCTAssertFalse(pausa.termino(turno: viejo))
        XCTAssertTrue(pausa.puesta)

        // Volver de una pausa en silencio (sin tarjeta) con algo escribiéndose: también sigue al terminar.
        var silencio = PausaDeOrbital()
        guard case .alTerminar(let t) = silencio.seguir(escribiendo: true) else { return XCTFail() }
        XCTAssertTrue(silencio.termino(turno: t), "no se queda congelado al volver a la app")
        XCTAssertFalse(silencio.puesta)
    }

    /// DeltaCore no reanuda solo con la pausa de Orbital puesta ni con un momento escribiéndose; arrancar sí.
    func testDeltaNoReanudaDebajoDeLaPausa() {
        XCTAssertFalse(ReanudarDelta.puede(pausado: true, pausaDeOrbital: true, escribiendo: false))
        XCTAssertFalse(ReanudarDelta.puede(pausado: true, pausaDeOrbital: false, escribiendo: true))
        XCTAssertTrue(ReanudarDelta.puede(pausado: true, pausaDeOrbital: false, escribiendo: false), "seguir de Orbital")
        XCTAssertTrue(ReanudarDelta.puede(pausado: false, pausaDeOrbital: true, escribiendo: false), "arrancar el núcleo")
    }

    /// Esperar tiene tope: si el momento no termina, no se toca el núcleo y quien llama decide.
    func testEsperarTieneTope() {
        let fila = FilaDeMomentos()
        fila.porDetras({ Thread.sleep(forTimeInterval: 1); return true }, alTerminar: { _ in })
        let antes = Date()
        let hizo = fila.despues(tope: .milliseconds(200)) { true }
        XCTAssertNil(hizo, "no tocó el núcleo con el momento a medias")
        XCTAssertLessThan(Date().timeIntervalSince(antes), 0.8)
        fila.esperar()
    }

    /// Seguir y salir esperan al momento que se escribe por detrás (el núcleo no se lee y se mueve a la vez).
    func testSeguirYSalirEsperanAlMomentoPendiente() {
        let fila = FilaDeMomentos()
        let listo = Bandera()
        fila.porDetras({ Thread.sleep(forTimeInterval: 0.3); listo.poner(); return true }, alTerminar: { _ in })
        XCTAssertTrue(fila.escribiendo)
        let vioTerminado = fila.despues { listo.puesta }   // lo que hacen seguir, terminar, cargar y guardar
        XCTAssertEqual(vioTerminado, true, "siguió antes de que terminara de escribirse el momento")
        XCTAssertFalse(fila.escribiendo)
    }

    /// Dos momentos seguidos se escriben uno tras otro, nunca a la vez.
    func testLosMomentosVanUnoTrasOtro() {
        let fila = FilaDeMomentos()
        let cuenta = Bandera()
        let termino = expectation(description: "los dos")
        termino.expectedFulfillmentCount = 2
        for _ in 0..<2 {
            fila.porDetras({
                XCTAssertFalse(cuenta.puesta, "dos a la vez")
                cuenta.poner(); Thread.sleep(forTimeInterval: 0.1); cuenta.quitar()
                return true
            }, alTerminar: { _ in termino.fulfill() })
        }
        wait(for: [termino], timeout: 3)
    }
}

private final class Bandera: @unchecked Sendable {
    private let candado = NSLock()
    private var valor = false
    var puesta: Bool { candado.withLock { valor } }
    func poner() { candado.withLock { valor = true } }
    func quitar() { candado.withLock { valor = false } }
}

/// «Tu partida se guardó hace…»: la hora del último cambio de verdad, no la fecha del archivo.
final class UltimoGuardadoTests: XCTestCase {
    func testLaHoraValeSoloMientrasLaPartidaSeaEsa() throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "ultimo-\(UUID().uuidString)"))
        let jugada = Data("jugada".utf8), deLaTV = Data("de la tv".utf8)
        let hora = Date(timeIntervalSince1970: 1_800_000_000)
        XCTAssertNil(UltimoGuardado.leer("kirby", ahora: jugada, defaults: defaults), "sin guardar nada no hay hora")
        UltimoGuardado.anotar("kirby", datos: jugada, fecha: hora, defaults: defaults)
        XCTAssertEqual(UltimoGuardado.leer("kirby", ahora: jugada, defaults: defaults), hora)
        XCTAssertNil(UltimoGuardado.leer("kirby", ahora: deLaTV, defaults: defaults), "llegó otra de la TV: esa hora ya no es de esta partida")
        XCTAssertNil(UltimoGuardado.leer("otro", ahora: jugada, defaults: defaults))
    }
}

private final class Orden: @unchecked Sendable {
    private let lock = NSLock()
    private var pasos: [String] = []
    func anotar(_ paso: String) { lock.withLock { pasos.append(paso) } }
    var todo: [String] { lock.withLock { pasos } }
}

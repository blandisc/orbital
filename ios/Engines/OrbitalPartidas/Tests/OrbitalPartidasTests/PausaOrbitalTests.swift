import Foundation
@testable import OrbitalPartidas
import XCTest

/// IJ-A, UJ-2 y UJ-3: lo que las apps de consola comparten con Orbital para sentirse Orbital.
final class PausaOrbitalTests: XCTestCase {
    private func carpeta() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString).appendingPathComponent("Juegos")
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        return url
    }

    func testLosAjustesViajanYUnoQueFaltaTomaElDeSiempre() throws {
        let raiz = try carpeta()
        XCTAssertEqual(AjustesDeJuego.leer(raiz: raiz), .deSiempre, "sin archivo: los de siempre")
        let mios = AjustesDeJuego(botones: false, opacidad: 0.4, vibracion: false, sonido: true, idioma: "en")
        try mios.guardar(raiz: raiz)
        XCTAssertEqual(AjustesDeJuego.leer(raiz: raiz), mios)
        // Un Orbital de antes que solo sabía de botones: lo demás, de siempre.
        try Data(#"{"botones":false}"#.utf8).write(to: raiz.appendingPathComponent("Ajustes.json"))
        let leidos = AjustesDeJuego.leer(raiz: raiz)
        XCTAssertFalse(leidos.botones)
        XCTAssertEqual(leidos.vibracion, AjustesDeJuego.deSiempre.vibracion)
        // Valores fuera de lugar no rompen la app.
        XCTAssertEqual(AjustesDeJuego(botones: true, opacidad: 9, vibracion: true, sonido: true, idioma: "fr").opacidad, 1)
        XCTAssertEqual(AjustesDeJuego(botones: true, opacidad: 0, vibracion: true, sonido: true, idioma: "fr").idioma, "es")
    }

    func testElArteDelTelonVaJuntoAlPedido() throws {
        let raiz = try carpeta()
        XCTAssertNil(Buzon.arte(motor: "icube", raiz: raiz))
        Buzon.dejarArte(Data([0xFF, 0xD8, 0xFF]), motor: "icube", raiz: raiz)
        XCTAssertEqual(Buzon.arte(motor: "icube", raiz: raiz), Data([0xFF, 0xD8, 0xFF]))
        XCTAssertNil(Buzon.arte(motor: "dukex", raiz: raiz), "cada app ve solo el suyo")
        Buzon.dejarArte(nil, motor: "icube", raiz: raiz)
        XCTAssertNil(Buzon.arte(motor: "icube", raiz: raiz), "un juego sin arte no hereda el del anterior")
    }

    /// La pausa y el telón de las apps se ven como Orbital: sus colores son los tokens de Orbital, no unos parecidos.
    func testLosColoresSonLosDeOrbital() throws {
        let tokens = try String(contentsOf: repo.appendingPathComponent("ios/OrbitalCore/Sources/OrbitalCore/DesignTokens.swift"), encoding: .utf8)
        func hex(_ c: (r: Double, g: Double, b: Double)) -> String {
            String(format: "#%02x%02x%02x", Int((c.r * 255).rounded()), Int((c.g * 255).rounded()), Int((c.b * 255).rounded()))
        }
        for (nombre, color) in [("ink-900", MarcaOrbital.fondo), ("ink-1000", MarcaOrbital.fondoProfundo), ("ink-700", MarcaOrbital.tecla), ("paper", MarcaOrbital.papel), ("teal-300", MarcaOrbital.luna)] {
            XCTAssertTrue(tokens.contains("\"\(nombre)\": \"\(hex(color))\""), "\(nombre) no es \(hex(color)) en DesignTokens.swift")
        }
    }

    /// TR-A en las apps de consola: la órbita del telón gira, se inclina y brilla como la de Orbital (`DS.Games.launch*`).
    func testLaOrbitaDelTelonEsLaDeOrbital() throws {
        let tokens = try String(contentsOf: repo.appendingPathComponent("ios/App/Sources/Design/Tokens+Games.swift"), encoding: .utf8)
        func vale(_ nombre: String) -> String? {
            guard let r = tokens.range(of: #"\b"# + nombre + #"(: [A-Za-z]+)? = ([-0-9.]+)"#, options: .regularExpression) else { return nil }
            return tokens[r].components(separatedBy: "= ").last
        }
        for (nombre, valor) in [("launchOrbitPeriod", OrbitaOrbital.periodo), ("launchOrbitTilt", OrbitaOrbital.inclinacion),
                                ("launchOrbitExtra", OrbitaOrbital.extra), ("launchOrbitSquash", OrbitaOrbital.achatado),
                                ("launchTail", OrbitaOrbital.estela), ("launchSatellite", OrbitaOrbital.satelite),
                                ("launchSatelliteGlow", OrbitaOrbital.brilloSatelite), ("launchFloat", OrbitaOrbital.flotar),
                                ("launchSweep", OrbitaOrbital.barrido), ("curtainCover", OrbitaOrbital.caja)] {
            let texto = try XCTUnwrap(vale(nombre), "\(nombre) ya no está en Tokens+Games.swift")
            XCTAssertEqual(Double(texto), valor, "\(nombre): Orbital usa \(texto), el telón de las apps \(valor)")
        }
    }

    /// Lo que se agrega al paquete para las apps llega a las apps: `copiar-a-motor.sh` junta cada archivo salvo los que
    /// solo usa Orbital (JuegoBajada) y los que van aparte (Partida, StoredZip).
    func testCopiarAMotorLlevaCadaPieza() throws {
        let raiz = repo.appendingPathComponent("ios/Engines/OrbitalPartidas")
        let guion = try String(contentsOf: raiz.appendingPathComponent("copiar-a-motor.sh"), encoding: .utf8)
        let piezas = try FileManager.default.contentsOfDirectory(atPath: raiz.appendingPathComponent("Sources/OrbitalPartidas").path)
            .filter { $0.hasSuffix(".swift") && !["JuegoBajada.swift"].contains($0) }
        for pieza in piezas { XCTAssertTrue(guion.contains("$src/\(pieza)"), "copiar-a-motor.sh no lleva \(pieza)") }
    }

    private var repo: URL {
        var url = URL(fileURLWithPath: #filePath)
        for _ in 0..<6 { url.deleteLastPathComponent() }
        return url
    }

    /// PZ-C · PZH-1 (Fer, 14 dic 2026): el plan de la pausa. Acostado solo con alto compacto, la barra contraria a la isla;
    /// lo de vez en cuando se junta en «Más» con letra grande, en el Duo cerrado y de lado; la barra de lado cabe en el SE.
    func testElPlanDeLaPausa() {
        XCTAssertEqual(PlanDePausa.forma(altoCompacto: false, islaALaDerecha: true), .abajo, "de pie, el iPad y la Mac: abajo")
        XCTAssertEqual(PlanDePausa.forma(altoCompacto: true, islaALaDerecha: true), .lado(izquierda: true), "isla a la derecha: barra a la izquierda")
        XCTAssertEqual(PlanDePausa.forma(altoCompacto: true, islaALaDerecha: false), .lado(izquierda: false))
        XCTAssertFalse(PlanDePausa.juntaEnMas(letraGrande: false, duoCerrado: false, forma: .abajo), "de pie caben los cinco")
        XCTAssertTrue(PlanDePausa.juntaEnMas(letraGrande: true, duoCerrado: false, forma: .abajo))
        XCTAssertTrue(PlanDePausa.juntaEnMas(letraGrande: false, duoCerrado: true, forma: .abajo))
        XCTAssertTrue(PlanDePausa.juntaEnMas(letraGrande: false, duoCerrado: false, forma: .lado(izquierda: false)))
        // El SE acostado mide 667 de ancho: el juego se queda con más de la mitad.
        XCTAssertLessThan(PlanDePausa.anchoDeLado(pantalla: 667), 667 * 0.45)
        XCTAssertEqual(PlanDePausa.anchoDeLado(pantalla: 932), PlanDePausa.anchoLado)
        XCTAssertEqual(MarcaOrbital.altoSeguir, PlanDePausa.altoSeguir, "«Seguir» mide lo mismo en las cinco consolas")
    }

    /// PU-A: las dos pausas (la de Orbital y la de las apps de GameCube y Xbox) siguen el mismo plan: mismas medidas, misma
    /// forma, sin la ✕ ni el fondo casi negro; y la B del mando la cierra (PM-A) en las tres (dentro, de regreso y en la app).
    func testLasDosPausasSonDelMismoPlan() throws {
        let ios = repo.appendingPathComponent("ios")
        func leer(_ ruta: String) throws -> String { try String(contentsOf: ios.appendingPathComponent(ruta), encoding: .utf8) }
        let tokens = try leer("App/Sources/Design/Tokens+Games.swift")
        for (token, plan) in [("pauseWidth", "anchoBarra"), ("pauseSide", "anchoLado"), ("pauseResume", "altoSeguir"),
                              ("pauseAir", "aire")] {
            XCTAssertTrue(tokens.contains("\(token) = CGFloat(PlanDePausa.\(plan))"), "DS.Games.\(token) es PlanDePausa.\(plan)")
        }
        let escenario = try leer("App/Sources/Design/GamePauseStage.swift"), orbital = try leer("App/Sources/Design/GamePause.swift")
        let consola = try leer("Engines/OrbitalPartidas/Sources/OrbitalPartidas/PausaOrbital.swift")
        XCTAssertTrue(escenario.contains("PlanDePausa.forma(") && consola.contains("PlanDePausa.forma("), "las dos deciden la forma con el plan")
        XCTAssertTrue(orbital.contains("PlanDePausa.juntaEnMas("), "«Más» con el plan")
        XCTAssertTrue(consola.contains("PlanDePausa.altoSeguir") && consola.contains("PlanDePausa.anchoBarra"), "las medidas del plan")
        XCTAssertFalse(consola.contains("\"xmark\"") || consola.contains("0.94"), "sin la ✕ ni el fondo al 94 %")
        XCTAssertFalse(orbital.contains("DS.scrim.ignoresSafeArea()") || escenario.contains("DS.scrim.ignoresSafeArea()"), "sin velo: el juego a la vista")
        // PV-A: «Seguir» toma el mismo turquesa y las teclas son círculos del mismo tamaño en las dos.
        XCTAssertTrue(tokens.contains("PlanDePausa.tinteSeguir.r") && consola.contains("PlanDePausa.tinteSeguir"), "el turquesa de «Seguir», del plan")
        XCTAssertFalse(consola.contains("PlanDePausa.turquesa)"), "un solo turquesa: no el de la luna a media luz")
        XCTAssertTrue(tokens.contains("pauseShort = CGFloat(PlanDePausa.altoCorto)") && tokens.contains("pauseVeilLead = CGFloat(PlanDePausa.veloAntes)"),
                      "lo bajo de la pantalla y el velo, del plan")
        XCTAssertTrue(tokens.contains("pauseSideVeil = CGFloat(PlanDePausa.veloLado)") && tokens.contains("pauseSideGap = CGFloat(PlanDePausa.huecoLado)")
                      && tokens.contains("pauseRotateSettle = PlanDePausa.asentarGiro"), "acostado, el mismo velo y el mismo giro en las dos")
        XCTAssertEqual(PlanDePausa.veloLado, PlanDePausa.huecoLado + PlanDePausa.aire, "el velo de lado llega justo a la orilla del juego")
        XCTAssertTrue(consola.contains("PlanDePausa.circulo") && consola.contains("vidrioDePausa(Circle(), tinte: tinte)"), "las teclas, círculos de vidrio del color del juego (CL-C)")
        XCTAssertFalse(consola.contains("vidrioDePausa(forma)") || consola.contains("RoundedRectangle(cornerRadius: PlanDePausa"), "sin paneles: ni franja ni barra")
        for (nombre, texto) in [("PausaOrbital", consola), ("GameInsideView", try leer("App/Sources/Screens/Games/GameInsideView.swift")),
                                ("GameAwayPause", try leer("App/Sources/Screens/Games/GameAwayPause.swift"))] {
            XCTAssertTrue(texto.contains("MandoDePausa.tomar") && texto.contains("MandoDePausa.soltar()"), "\(nombre): B cierra la pausa y luego vuelve al juego")
        }
    }

    /// Revisión de PV-A: «Seguir» tiene un solo turquesa, el fondo de la pausa mezclado con la luna; la app de consola lo
    /// ponía a media luz y se veía más claro que en Orbital.
    func testUnSoloTurquesaParaSeguir() {
        let t = PlanDePausa.tinteSeguir, f = MarcaOrbital.fondoProfundo, l = MarcaOrbital.luna
        XCTAssertEqual(t.r, (f.r + l.r) / 2, accuracy: 0.001)
        XCTAssertEqual(t.g, (f.g + l.g) / 2, accuracy: 0.001)
        XCTAssertEqual(t.b, (f.b + l.b) / 2, accuracy: 0.001)
        XCTAssertEqual(t.a, (PlanDePausa.veloAbajo + 1) / 2, accuracy: 0.001, "casi opaco, no a media luz")
    }

    /// Revisión de PV-A: las teclas van en columnas iguales (los centros parejos aunque «Acelerar ×3» sea más ancho), y como en
    /// Orbital todas en un renglón con el nombre largo partido (revisión de 4613064fb: «Guardar este momento» de iCube mandaba
    /// una tecla por renglón porque se medía en una sola línea).
    func testLasTeclasVanEnColumnasIguales() {
        let icube = PlanDePausa.columnas(ancho: 204, cuantas: 3, espacio: 8)
        XCTAssertEqual(icube.cuantas, 3, "las tres de iCube en un renglón, en la columna acostada")
        XCTAssertEqual(icube.celda, (204 - 16) / 3, accuracy: 0.001, "el ancho se reparte parejo")
        XCTAssertGreaterThanOrEqual(icube.celda, PlanDePausa.circulo, "cada celda cabe su círculo")
        let angosta = PlanDePausa.columnas(ancho: 140, cuantas: 4, espacio: 8)
        XCTAssertEqual(angosta.cuantas, 2, "las que caben con la celda mínima; el resto abajo")
        XCTAssertEqual(angosta.celda, 66, accuracy: 0.001)
        XCTAssertEqual(PlanDePausa.columnas(ancho: nil, cuantas: 3, espacio: 8).cuantas, 3)
        XCTAssertEqual(PlanDePausa.columnas(ancho: 10, cuantas: 3, espacio: 8).cuantas, 1, "nunca cero columnas")
        // Cada tecla va centrada en su celda: los centros a pasos iguales, a media celda de la orilla.
        XCTAssertEqual(PlanDePausa.centros(cuantas: 3, celda: 60, espacio: 8), [30, 98, 166])
        XCTAssertEqual(PlanDePausa.centros(cuantas: 0, celda: 60, espacio: 8), [])
    }

    /// FlowDePausa reparte con el plan, mide cada renglón en el ancho de su celda (el nombre partido, sin encimarse) y la pausa
    /// enciende sus propios avisos de giro.
    func testLaFilaDeConsolaUsaElPlan() throws {
        let consola = try String(contentsOf: repo.appendingPathComponent("ios/Engines/OrbitalPartidas/Sources/OrbitalPartidas/PausaOrbital.swift"), encoding: .utf8)
        XCTAssertTrue(consola.contains("let x = bounds.minX + CGFloat(centros[c])")
                      && consola.contains("PlanDePausa.centros(cuantas: n, celda: Double(celda), espacio: Double(espacio))"), "los centros, del plan")
        XCTAssertTrue(consola.contains("$0.sizeThatFits(ProposedViewSize(width: celda, height: nil)).height")
                      && !consola.contains("sizeThatFits(.unspecified)"), "el alto de un renglón, en el ancho de su celda")
        XCTAssertTrue(consola.contains(".onAppear { UIDevice.current.beginGeneratingDeviceOrientationNotifications() }")
                      && consola.contains(".onDisappear { UIDevice.current.endGeneratingDeviceOrientationNotifications() }"),
                      "la pausa enciende sus propios avisos de giro")
        XCTAssertTrue(consola.contains("let grande = letra.isAccessibilitySize, apiladas = grande && !deLado, alto = grande ? PlanDePausa.altoSeguir : altoSeguir")
                      && consola.contains("let orden = apiladas ? AnyLayout(VStackLayout(spacing: 8)) : AnyLayout(HStackLayout(spacing: 8))")
                      && consola.contains("if deLado {   // acostada, también con letra muy grande (AX1-B)")
                      && consola.contains(".dynamicTypeSize(...Self.letraDelCirculo)"),
                      "con letra muy grande, de pie «Volver» encima de «Seguir»; acostada, en su círculo al lado (AX1-B)")
        XCTAssertFalse(consola.contains("try?"), "sin tragarse errores a ciegas (trinquete de concurrencia)")
        XCTAssertEqual(consola.components(separatedBy: ".lineLimit(1).minimumScaleFactor(PlanDePausa.achicar).labelStyle(EtiquetaDeAccion(soloPalabra: grande))").count - 1, 1,
                       "«Volver» en un renglón que se achica (con letra muy grande se partía letra por letra)")
        // AX1-B (Fer, 14 dic 2026): con letra muy grande «Seguir» se lee entero junto al círculo de «Volver», nunca «Se…».
        XCTAssertTrue(consola.contains(".lineLimit(1).minimumScaleFactor(grande ? PlanDePausa.achicarSeguir : PlanDePausa.achicar)"),
                      "«Seguir» se achica lo necesario para leerse entero")
    }

    /// «Más» como en Orbital: con lo de vez en cuando junto, solo las primeras sueltas; un «Más» de una sola no se hace.
    func testMasJuntaSoloSiHayMasDeUna() {
        XCTAssertEqual(PlanDePausa.sueltas(de: 4, junta: true), 2)
        XCTAssertEqual(PlanDePausa.sueltas(de: 3, junta: true), 3, "un «Más» con una sola tecla no vale")
        XCTAssertEqual(PlanDePausa.sueltas(de: 4, junta: false), 4)
        XCTAssertEqual(PlanDePausa.sueltas(de: 5, siempre: 2, junta: true), 2)
    }

    /// Revisión de PV-A: la pausa de las apps de consola se ve como la de Orbital, también acostada.
    func testLaDeConsolaSeVeComoLaDeOrbital() throws {
        let consola = try String(contentsOf: repo.appendingPathComponent("ios/Engines/OrbitalPartidas/Sources/OrbitalPartidas/PausaOrbital.swift"), encoding: .utf8)
        // PZ-C: acostada, «Volver | Seguir» abajo, en el rincón del pulgar (columna de alto completo); con letra grande solo
        // lo de arriba se desliza y ellas se quedan fijas.
        XCTAssertTrue(consola.contains("ScrollView { arriba.frame(maxWidth: .infinity, alignment: .leading) }\n                .rebotaSoloSiNoCabe().contentShape(Rectangle())   // atrapa el dedo en todo su ancho: deslizar en el hueco junto al texto reanudaba el juego\n            acciones(deLado: true)"),
                      "acostada, las acciones van abajo, fuera de lo que se desliza")
        XCTAssertTrue(consola.contains("PlanDePausa.juntaEnMas(") && consola.contains("PlanDePausa.sueltas(") && consola.contains("Menu {"),
                      "acostada junta lo de vez en cuando en «Más», como Orbital")
        XCTAssertTrue(consola.contains("deLado ? .subheadline.weight(.semibold) : .headline"), "el nombre con la letra de Orbital (de lado, más chica)")
        XCTAssertTrue(consola.contains("@ScaledMetric(relativeTo: .subheadline) private var altoSeguir = PlanDePausa.altoSeguir")
                      && consola.contains(".frame(width: alto, height: alto).vidrioDePausa(Circle(), tinte: tinte)")
                      && consola.contains(".frame(maxWidth: .infinity, minHeight: alto)"),
                      "de lado, «Volver» del alto de «Seguir», también con letra muy grande")
        XCTAssertTrue(consola.contains("Image(systemName: \"arrow.uturn.backward\").font(.subheadline.weight(.semibold))"),
                      "de lado, el ícono de «Volver» con la letra de «Seguir» (labelLarge en Orbital)")
        XCTAssertFalse(consola.contains(".body.weight("), "la letra de los círculos es la de Orbital (subheadline seminegrita), no body")
        XCTAssertTrue(consola.contains("let circulo = Image(systemName: simbolo)\n            .font(.subheadline.weight(.semibold))"),
                      "las teclas con la letra de `PlayerCircleGlyph`")
        XCTAssertTrue(consola.contains("Toggle(isOn: Binding(get: { activa(tecla) }"), "una tecla que se prende, en «Más», dice si está prendida")
        XCTAssertTrue(consola.contains("Task.sleep(for: PlanDePausa.asentarGiro)") && !consola.contains(".milliseconds("),
                      "el tiempo del giro, del plan")
        XCTAssertTrue(consola.contains("Label(Textos.volverCorto, systemImage: \"arrow.uturn.backward\").font(.subheadline.weight(.semibold))"),
                      "«Volver» con la letra de siempre…")
        XCTAssertTrue(consola.contains("Label(Textos.seguir, systemImage: \"play.fill\").font(.subheadline.weight(.semibold))"), "…y «Seguir» con la misma")
        XCTAssertTrue(consola.contains(".accessibilityLabel(Text(tecla.nombre))"), "VoiceOver dice el nombre de la tecla, no su ícono")
        XCTAssertTrue(consola.contains("PlanDePausa.columnas("), "las teclas en columnas iguales")
        XCTAssertTrue(consola.contains("PlanDePausa.veloAntes") && consola.contains(".padding(izquierda ? .trailing : .leading, -lado)")
                      && consola.contains("PlanDePausa.veloLado"), "el velo pegado a los controles; acostado, del ancho de la columna y el hueco")
    }

    /// CL-C (15 dic 2026): `presentar` (lo que llaman DukeX e iCube) le pasa a la pausa el color del juego en curso, y «Seguir»
    /// queda en turquesa, nunca del color del juego. Con letra muy grande, cada tecla con su ícono en el círculo y el nombre
    /// en un renglón que se achica, como en Orbital.
    @MainActor func testLaPausaDeConsolaTomaElColorYSeguirNo() throws {
        let raiz = try carpeta()
        let tinte = [0.2, 0.4, 0.6, 0.85]
        try Buzon.dejar(PedidoDeJuego(juego: "pikmin", abrir: "GPIE01", nombre: "Pikmin", tinte: tinte), motor: "icube", raiz: raiz)
        _ = Buzon.tomar(motor: "icube", raiz: raiz)
        Buzon.jugando("pikmin")
        defer { Buzon.jugando(nil) }
        #if canImport(UIKit)   // la pausa es de UIKit; en la Mac queda la cuenta del buzón (BuzonTests) y lo de abajo
        XCTAssertNotNil(PausaOrbital(juego: "Pikmin", teclas: [], seguir: {}, volver: {}).tinte, "la pausa toma el color sola")
        Buzon.jugando("otro")
        XCTAssertNil(PausaOrbital(juego: "Otro", teclas: [], seguir: {}, volver: {}).tinte, "con otro juego abierto, el vidrio de siempre")
        #else
        XCTAssertEqual(Buzon.tinteEnCurso, tinte)
        #endif
        let consola = try String(contentsOf: repo.appendingPathComponent("ios/Engines/OrbitalPartidas/Sources/OrbitalPartidas/PausaOrbital.swift"), encoding: .utf8)
        XCTAssertTrue(consola.contains("congela: congela, tinte: Buzon.tinteEnCurso, seguir:"), "`presentar` pasa el color del juego en curso")
        let seguir = try XCTUnwrap(consola.range(of: "Button(action: seguir) {")), fin = try XCTUnwrap(consola.range(of: "\"pausa-seguir\""))
        let pieza = String(consola[seguir.upperBound..<fin.lowerBound])
        XCTAssertTrue(pieza.contains("PlanDePausa.tinteSeguir") && !pieza.contains("tinte: tinte"), "«Seguir» en turquesa, no del color del juego")
        XCTAssertTrue(consola.contains(".font(.subheadline.weight(.semibold))\n            .dynamicTypeSize(...Self.letraDelCirculo)"), "el ícono de la tecla, con tope en su círculo")
        XCTAssertTrue(consola.contains("Text(nombre).font(.subheadline).lineLimit(1).minimumScaleFactor(PlanDePausa.achicarNombre)"), "el nombre de la tecla, en un renglón que se achica")
        XCTAssertTrue(consola.contains("isAccessibilitySize ? PlanDePausa.achicarNombre : 1"), "el nombre del juego, nunca más chico que con letra normal")
        XCTAssertGreaterThanOrEqual(PlanDePausa.achicarNombre, 0.5)
    }

    /// PM-A: la B cierra al soltarla (así el juego sigue con la B arriba y nunca la recibe).
    func testLaBCierraAlSoltarla() {
        XCTAssertFalse(MandoDePausa.alCambiar(apretada: true))
        XCTAssertTrue(MandoDePausa.alCambiar(apretada: false))
    }
}

import XCTest

/// El control no corta sus nombres (14 dic 2026: con letra xxxl salían «Pa…», «S…», «Ante…» y «Prueba: «siguiente epi…»).
/// Regla en docs/ios-interfaz.md § Bordes: una tecla del control (`RemoteKey`), con letra muy grande, deja solo el ícono si
/// su nombre ya no cabe (VoiceOver y mantener el dedo lo dicen); la pista de «Dile a Orbital» pasa a dos renglones.
extension DesignRulesTests {
    func testElControlNoCortaSusNombres() throws {
        let files = try sources(["Design", "Screens"])
        let remote = try XCTUnwrap(files.first { $0.name == "Remote.swift" }).lines.joined(separator: "\n")
        XCTAssertTrue(remote.contains("typeSize >= .xxxLarge") && remote.contains("ViewThatFits(in: .horizontal)")
                      && remote.contains("keyShape: .icon"),
                      "RemoteKey, con letra muy grande, pasa a solo el ícono si el nombre no cabe (ViewThatFits)")
        // Solo el ícono: mantener el dedo dice el nombre (`DesignTests.testFixedBarsStopGrowingWithTheText`).
        // Las teclas del control salen de `RemoteKey`, no de otra etiqueta que se corte por su lado.
        let keyLabels = files.filter { $0.name.hasPrefix("RemoteSheet") || $0.name == "TVCards.swift" }
            .flatMap { file in file.lines.filter { $0.contains("ActionTileLabel(style: .key") }.map { "\(file.name): \($0)" } }
        XCTAssertEqual(keyLabels, [], "una tecla del control es un `RemoteKey` (así hereda cómo se acomoda con letra grande)")
        let voice = try XCTUnwrap(files.first { $0.name == "VoiceRow.swift" }).lines.joined(separator: "\n")
        XCTAssertTrue(voice.contains("typeSize >= .xxxLarge ? 2 : 1"), "la pista de «Dile a Orbital», en dos renglones con letra muy grande")
    }

    /// Al día, la línea del control no lleva puntito (Fer, 15 dic 2026: «no me encanta el puntito»): sale solo para avisar, y
    /// después del texto, así el texto no brinca cuando aparece.
    func testLaLineaDelControlSinPuntitoAlDia() throws {
        let files = try sources(["Design"])
        let line = try XCTUnwrap(files.first { $0.name == "RemoteLinkLine.swift" }).lines.joined(separator: "\n")
        XCTAssertTrue(line.contains("case .fresh, .connecting, .catchingUp: return nil"), "al día no hay puntito")
        let label = try XCTUnwrap(line.range(of: "label.font(DS.TextRecipe.footnote.font)"))
        let dot = try XCTUnwrap(line.range(of: "if let dot { Circle()"))
        XCTAssertLessThan(label.lowerBound, dot.lowerBound, "el puntito va después del texto")
    }

    /// El control no crece y se encoge al volver a la app (Fer, 15 dic 2026: «le dan ahí ataques de crecimiento»): mientras se
    /// pone al día no toma alto nuevo; al quedar al día, una sola vez.
    func testElControlNoCambiaDeAltoMientrasSePoneAlDia() throws {
        let files = try sources(["Screens"])
        let sheet = try XCTUnwrap(files.first { $0.name == "RemoteSheet.swift" }).lines.joined(separator: "\n")
        XCTAssertTrue(sheet.contains("[.connecting, .catchingUp].contains(tvNow.model.link)"), "se congela mientras se pone al día")
        XCTAssertTrue(sheet.contains("if holdsHeight { return }"), "no toma alto nuevo mientras tanto")
        XCTAssertTrue(sheet.contains("if !holding { settle() }"), "al quedar al día toma su alto una vez")
        XCTAssertTrue(sheet.contains("heldSingle ?? "), "ni cambia de una a dos alturas mientras tanto")
    }

    /// La línea del control dice solo lo que hay en la TV; mientras se pone al día, el texto se recorre con una luz (Fer,
    /// 15 dic 2026: «no se entiende eso del día, mejor quítalo… pon un indicador de carga muy elegante»).
    func testElControlNoDiceAlDia() throws {
        let files = try sources(["Design"])
        let line = try XCTUnwrap(files.first { $0.name == "RemoteLinkLine.swift" }).lines
            .filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("//") }.joined(separator: "\n")
        XCTAssertFalse(line.contains("Al día"), "sin «Al día»")
        XCTAssertFalse(line.contains("Poniéndose al día"), "sin «Poniéndose al día…»")
        XCTAssertFalse(line.contains("DSSpinner"), "sin ruedita: la luz va sobre el texto")
        XCTAssertTrue(line.contains(".dsLoadingSheen(state == .connecting || state == .catchingUp)"), "la luz mientras se pone al día")
    }
}

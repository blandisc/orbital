import XCTest

/// DL-A: el motor de Delta (código de terceros, ~40 MB) solo entra a Orbital Ultra en el iPhone. Lo copia un paso de
/// `ios/App/project.yml`; esta prueba falla si ese paso deja de exigir Ultra, de excluir la Mac (Catalyst) o de limitarse a
/// iPhone y su simulador, o si la app empieza a enlazar el motor en lugar de cargarlo.
final class EngineEditionTests: XCTestCase {
    private var ios: URL {
        var url = URL(fileURLWithPath: #filePath)
        for _ in 0..<4 { url.deleteLastPathComponent() }
        return url
    }

    private func step() throws -> String {
        let yml = try String(contentsOf: ios.appendingPathComponent("App/project.yml"), encoding: .utf8)
        let start = try XCTUnwrap(yml.range(of: "- name: \"Motores de juego dentro"), "falta el paso de los motores en project.yml")
        let rest = yml[start.upperBound...]
        let end = rest.range(of: "\n      - name: ")?.lowerBound ?? rest.endIndex
        return String(rest[..<end])
    }

    func testStepDemandsUltraIPhoneAndNotTheMac() throws {
        let s = try step()
        XCTAssertTrue(s.contains("[ \"${ORBITAL_EDITION}\" = \"ultra\" ] || exit 0"), "el motor solo va en Ultra")
        XCTAssertTrue(s.contains("[ \"${IS_MACCATALYST}\" = \"YES\" ] && exit 0"), "el motor nunca va en la app de Mac")
        XCTAssertTrue(s.contains("iphoneos|iphonesimulator) ;; *) exit 0"), "solo iPhone y su simulador")
        // Las tres salidas van antes de copiar nada.
        XCTAssertTrue(s.contains("Vendor/motores/*/\"${PLATFORM_NAME}\"/*.framework"), "copia todos los motores, no uno")
        let copy = try XCTUnwrap(s.range(of: "rsync")).lowerBound
        for guardLine in ["ORBITAL_EDITION", "IS_MACCATALYST", "PLATFORM_NAME"] {
            XCTAssertLessThan(try XCTUnwrap(s.range(of: guardLine)).lowerBound, copy, "\(guardLine) se revisa antes de copiar")
        }
    }

    func testAppNeverLinksTheEngine() throws {
        let yml = try String(contentsOf: ios.appendingPathComponent("App/project.yml"), encoding: .utf8)
        for name in ["DeltaCore", "GBADeltaCore", "GBCDeltaCore", "MelonDSDeltaCore"] {
            XCTAssertFalse(yml.contains("framework: \(name)"), "\(name) se carga en ejecución, no se enlaza")
        }
        let sources = ios.appendingPathComponent("App/Sources")
        let files = try XCTUnwrap(FileManager.default.enumerator(at: sources, includingPropertiesForKeys: nil)).allObjects
        for case let file as URL in files where file.pathExtension == "swift" {
            let text = try String(contentsOf: file, encoding: .utf8)
            XCTAssertFalse(text.contains("import DeltaCore"), "\(file.lastPathComponent) importa DeltaCore")
        }
    }

    /// Girar el iPhone a media partida no cierra Orbital: el motor dibuja con Metal. Con OpenGL ES (lo que DeltaCore usa si
    /// no se le pide otra cosa) se caía al cambiar de tamaño (2 dic 2026).
    func testEngineDrawsWithMetal() throws {
        let engine = ios.appendingPathComponent("Engines/OrbitalDeltaMotor/Sources/OrbitalDeltaMotor.swift")
        let text = try String(contentsOf: engine, encoding: .utf8)
        XCTAssertTrue(text.contains("optionsFor game: GameProtocol) -> [EmulatorCore.Option: Any] {\n        [.metal: true]"),
                      "el motor debe pedirle Metal a DeltaCore en gameViewController(_:optionsFor:)")
    }

    /// Tocar «Jugar» no cierra Orbital (4 dic 2026): Orbital pone los botones antes de mostrar el juego y los controles de
    /// DeltaCore (`controllerView`) nacen al cargar la vista; sin cargarla antes, un nil cerraba la app.
    func testButtonsWaitForTheGameView() throws {
        let engine = ios.appendingPathComponent("Engines/OrbitalDeltaMotor/Sources/OrbitalDeltaMotor.swift")
        let text = try String(contentsOf: engine, encoding: .utf8)
        let body = try XCTUnwrap(text.range(of: "func ponerBotones(").map { String(text[$0.upperBound...].prefix(400)) })
        let carga = try XCTUnwrap(body.range(of: "vista.loadViewIfNeeded()"), "ponerBotones carga la vista antes de tocar los controles")
        XCTAssertLessThan(carga.lowerBound, try XCTUnwrap(body.range(of: "controllerView")).lowerBound)
    }
}

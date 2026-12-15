import Foundation
import XCTest
@testable import OrbitalPartidas

/// Regla 16 de Juegos (15 dic 2026): todo aviso de una app de consola trae primero «Volver a Orbital» y habla con palabras
/// de persona. «Juego no encontrado… ponlo en ROMs» y «Falta el JIT» dejaban a Fer dentro de la app, sin salida.
final class AvisoDelMotorTests: XCTestCase {
    private var todos: [AvisoDelMotor] {
        [.faltaModoRapido, .noEsta("Halo 2"), .noArranco("Halo 2"), .cerrarLaApp("Orbital Xbox"), .sinStikDebug, .rapidoNoLlego]
    }

    /// Las palabras de programador que una persona no tiene por qué saber (con plural: «ROMs» también).
    static let jerga = [#"\broms?\b"#, #"\bjit\b"#, #"\btitle ?id\b"#, #"\bdebug\b"#, #"\bdukex\b"#]

    static func dice(_ texto: String) -> String? {
        jerga.first { texto.lowercased().range(of: $0, options: .regularExpression) != nil }
    }

    func testTheJargonCheckCatchesPlurals() {
        XCTAssertNotNil(Self.dice("Bájalo o ponlo en ROMs"), "«ROMs» es jerga aunque vaya en plural")
        XCTAssertNotNil(Self.dice("Falta el JIT"))
        XCTAssertNil(Self.dice("Abriendo como antes, con StikDebug"), "el nombre de la app que la persona instaló sí va")
    }

    func testEveryEngineNoticeLeadsBackToOrbital() {
        for aviso in todos {
            XCTAssertEqual(aviso.botones.first, Textos.volver, "«\(aviso.titulo)»: el primer botón regresa a Orbital")
            XCTAssertEqual(aviso.botones.count, 2, "«\(aviso.titulo)»: volver y quedarse, nada más")
        }
    }

    func testEngineNoticesSpeakPlainly() {
        for aviso in todos {
            XCTAssertNil(Self.dice(aviso.titulo + " " + aviso.texto), "«\(aviso.titulo)» usa jerga")
        }
    }

    func testTheNoticeMakesTheWayBackTheMainButton() throws {
        let fuente = try String(contentsOf: URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .appendingPathComponent("../../Sources/OrbitalPartidas/AvisoDelMotor.swift").standardized, encoding: .utf8)
        XCTAssertTrue(fuente.contains("botones[0]") && fuente.contains("preferredAction = regreso"),
                      "el aviso pone «Volver a Orbital» como el botón principal")
    }

    /// El código de las apps de consola (fuera de este repo, en la Mac donde se arman: `/var/tmp/orbital-motores`, o
    /// `ORBITAL_MOTORES`). Sin ellas (la CI) se salta.
    static func fuentes() throws -> [(nombre: String, codigo: String)] {
        let base = ProcessInfo.processInfo.environment["ORBITAL_MOTORES"] ?? "/var/tmp/orbital-motores"
        let rutas = ["dukex/ios/DukeX/DukeX/App/OrbitalJugar.swift", "dukex/ios/DukeX/DukeX/App/ContentView.swift",
                     "dukex/ios/DukeX/DukeX/App/OrbitalReglas.swift",
                     "dukex/ios/DukeX/DukeX/Presenter/ExitOverlay/GameplayExitOverlayView.swift",
                     "icube/Source/iOS/App/Common/Orbital/OrbitalJugar.swift"]
        let leidas = rutas.compactMap { ruta in
            (try? String(contentsOfFile: "\(base)/\(ruta)", encoding: .utf8)).map { (ruta, $0) }
        }
        if leidas.isEmpty { throw XCTSkip("sin el código de las apps de consola en esta máquina") }
        return leidas
    }

    /// Las apps usan estos avisos: ninguna alerta de un solo botón («Entendido», «OK») que deja a la persona sin salida, y
    /// la alerta general de DukeX (`store.message`) también trae «Volver a Orbital».
    func testAppsUseTheNoticesWithAWayBack() throws {
        for (nombre, codigo) in try Self.fuentes() {
            for boton in [#"UIAlertAction(title: "Entendido""#, #"UIAlertAction(title: "OK""#, #"dismissButton: .default(Text("OK"))"#] {
                XCTAssertFalse(codigo.contains(boton), "\(nombre): una alerta sin camino de regreso (\(boton))")
            }
            if nombre.hasSuffix("ContentView.swift") {
                XCTAssertTrue(codigo.contains("primaryButton: .default(Text(Textos.volver))"),
                              "\(nombre): los avisos de DukeX traen «Volver a Orbital» primero")
            }
        }
    }

    /// Lo que dicen los avisos sueltos de las apps (`store.message`, `avisar`, `AvisoBreve`, la pausa de salida): sin jerga.
    func testAppNoticesSpeakPlainly() throws {
        let aviso = try NSRegularExpression(pattern: #"(?:title|detail|titulo|detalle|texto): "([^"]*)"|avisar\("([^"]*)", "([^"]*)""#)
        for (nombre, codigo) in try Self.fuentes() {
            for (i, linea) in codigo.components(separatedBy: "\n").enumerated() {
                if linea.trimmingCharacters(in: .whitespaces).hasPrefix("//") { continue }
                for m in aviso.matches(in: linea, range: NSRange(linea.startIndex..., in: linea)) {
                    for g in 1...3 {
                        guard let r = Range(m.range(at: g), in: linea) else { continue }
                        let texto = String(linea[r])
                        XCTAssertNil(Self.dice(texto), "\(nombre):\(i + 1): «\(texto)» usa jerga")
                    }
                }
            }
        }
    }
}

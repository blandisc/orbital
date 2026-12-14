import Foundation
import XCTest

/// Revisión del 14 dic 2026: acostado, «◉ Orbital» va arriba al centro y su toque mide al menos 44 puntos también en la
/// pantalla más chica (el Duo cerrado de lado, 678×466), sin pisar el juego. Arma la piel con el mismo código que
/// `motor-delta.sh` (`vidrio.swift` + `piel-dibujo.swift`, con `xcrun swift`) sobre un GBA acostado como lo trae Delta.
final class PielOrbitalAcostadoTests: XCTestCase {
    func testElBotonOrbitalAcostadoSeTocaCon44Puntos() throws {
        let piel = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Engines/OrbitalDeltaMotor/Piel")
        let codigo = try String(contentsOf: piel.appendingPathComponent("vidrio.swift"), encoding: .utf8)
            + String(contentsOf: piel.appendingPathComponent("piel-dibujo.swift"), encoding: .utf8) + Self.prueba
        let swift = Process()
        swift.executableURL = URL(fileURLWithPath: "/usr/bin/xcrun")
        swift.arguments = ["swift", "-", "gba"]
        let entrada = Pipe(), salida = Pipe()
        swift.standardInput = entrada
        swift.standardOutput = salida
        swift.standardError = FileHandle.nullDevice
        try swift.run()
        entrada.fileHandleForWriting.write(Data(codigo.utf8))
        try entrada.fileHandleForWriting.close()
        let texto = String(decoding: salida.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        swift.waitUntilExit()
        let linea = try XCTUnwrap(texto.split(separator: "\n").first { $0.hasPrefix("TOQUE") }, "la piel no se armó: \(texto)")
        let partes = linea.split(separator: " ")
        let ancho = try XCTUnwrap(Double(partes[1])), alto = try XCTUnwrap(Double(partes[2]))
        XCTAssertGreaterThanOrEqual(ancho, 44, "ancho del toque de «Orbital» en el Duo cerrado de lado")
        XCTAssertGreaterThanOrEqual(alto, 44, "alto del toque de «Orbital» en el Duo cerrado de lado")
        XCTAssertGreaterThanOrEqual(try XCTUnwrap(Double(partes[4])), 8, "el botón no va pegado a la orilla de arriba")
        XCTAssertEqual(partes.last, "false", "el toque de «Orbital» no pisa el juego")
    }

    private static let prueba = #"""

// Prueba: GBA acostado como lo trae Delta (el menú arriba al centro), armado por el mismo código del script.
consola = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "gba"
let tamPrueba = CGSize(width: 812, height: 375)
var repPrueba: [String: Any] = [
    "mappingSize": ["width": 812.0, "height": 375.0],
    "extendedEdges": ["top": 7.0, "bottom": 7.0, "left": 7.0, "right": 7.0],
    "screens": [["outputFrame": ["x": 166.0, "y": 0.0, "width": 480.0, "height": 320.0]]],
    "items": [
        ["inputs": ["menu"], "frame": ["x": 386.0, "y": 8.0, "width": 40.0, "height": 22.0]],
        ["inputs": ["up": "up", "down": "down", "left": "left", "right": "right"], "frame": ["x": 20.0, "y": 180.0, "width": 120.0, "height": 120.0]],
        ["inputs": ["a"], "frame": ["x": 720.0, "y": 200.0, "width": 60.0, "height": 60.0]],
        ["inputs": ["b"], "frame": ["x": 660.0, "y": 240.0, "width": 60.0, "height": 60.0]],
        ["inputs": ["start"], "frame": ["x": 680.0, "y": 330.0, "width": 50.0, "height": 20.0]],
        ["inputs": ["select"], "frame": ["x": 80.0, "y": 330.0, "width": 50.0, "height": 20.0]],
        ["inputs": ["l"], "frame": ["x": 10.0, "y": 20.0, "width": 100.0, "height": 40.0]],
        ["inputs": ["r"], "frame": ["x": 702.0, "y": 20.0, "width": 100.0, "height": 40.0]],
    ],
]
repPrueba = orbitalArribaAlCentro(repPrueba, tipo: "edgeToEdge")
let salidaPrueba = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("piel-\(UUID().uuidString).pdf")
guard let itemsPrueba = dibujar(repPrueba, en: salidaPrueba, apretado: salidaPrueba.appendingPathExtension("p.pdf"), acostado: true, tipo: "edgeToEdge") else {
    print("FALLO \(falloDePiel ?? "")"); exit(1)
}
let menuPrueba = itemsPrueba.first { ($0["inputs"] as? [String]) == ["menu"] }!
let fPrueba = rect(menuPrueba["frame"])!, ePrueba = menuPrueba["extendedEdges"] as? [String: Double] ?? [:]
let toquePrueba = CGRect(x: fPrueba.minX - (ePrueba["left"] ?? 0), y: fPrueba.minY - (ePrueba["top"] ?? 0),
                         width: fPrueba.width + (ePrueba["left"] ?? 0) + (ePrueba["right"] ?? 0), height: fPrueba.height + (ePrueba["top"] ?? 0) + (ePrueba["bottom"] ?? 0))
let juegoPrueba = (repPrueba["screens"] as! [[String: Any]]).compactMap { rect($0["outputFrame"]) }
let escala = min(678 / tamPrueba.width, 466 / tamPrueba.height)   // el Duo cerrado de lado
print("TOQUE \(toquePrueba.width * escala) \(toquePrueba.height * escala) BOTON \(fPrueba.minY) JUEGO \(juegoPrueba.map(\.minY).min()!) CHOCA \(juegoPrueba.contains { $0.intersects(toquePrueba) })")
"""#
}

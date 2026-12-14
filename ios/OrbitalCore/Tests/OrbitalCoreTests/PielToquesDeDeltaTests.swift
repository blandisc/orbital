import Foundation
import XCTest

/// Revisión del 14 dic 2026 (el revisor con el área segura real): seis botones de los juegos de dentro medían menos de 44
/// puntos: Select del GBA y del GBC y «Orbital» del GBC de pie en el SE (la piel de 320×240 se tomaba por acostada), y L, R y
/// Start del DS en el Duo cerrado (L y R metidos entre las dos pantallas; Start entre «Orbital» y Select). Arma cada postura
/// como la trae Delta con el mismo código que `motor-delta.sh` y mide cada toque en su pantalla.
final class PielToquesDeDeltaTests: XCTestCase {
    func testLosBotonesChicosDeDeltaSeTocanCon44Puntos() throws {
        for caso in ["gba", "gbc", "nds"] {
            let lineas = try correr(caso)
            XCTAssertFalse(lineas.isEmpty, "\(caso): la piel no se armó")
            for linea in lineas {
                let partes = linea.split(separator: " ")
                let ancho = try XCTUnwrap(Double(partes[2])), alto = try XCTUnwrap(Double(partes[3]))
                XCTAssertGreaterThanOrEqual(min(ancho, alto), 44, "\(caso) \(partes[1]): se toca en \(Int(ancho))×\(Int(alto)) pt")
            }
        }
    }

    private func correr(_ caso: String) throws -> [Substring] {
        let piel = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Engines/OrbitalDeltaMotor/Piel")
        let codigo = try String(contentsOf: piel.appendingPathComponent("vidrio.swift"), encoding: .utf8)
            + String(contentsOf: piel.appendingPathComponent("piel-dibujo.swift"), encoding: .utf8) + Self.prueba
        let swift = Process()
        swift.executableURL = URL(fileURLWithPath: "/usr/bin/xcrun")
        swift.arguments = ["swift", "-", caso]
        let entrada = Pipe(), salida = Pipe()
        swift.standardInput = entrada
        swift.standardOutput = salida
        swift.standardError = FileHandle.nullDevice
        try swift.run()
        entrada.fileHandleForWriting.write(Data(codigo.utf8))
        try entrada.fileHandleForWriting.close()
        let texto = String(decoding: salida.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        swift.waitUntilExit()
        return texto.split(separator: "\n").filter { $0.hasPrefix("TOQUE") }
    }

    private static let prueba = #"""

// Prueba: la postura de pie como la trae Delta (`Standard.deltaskin`), armada por el mismo código del script.
consola = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "gba"
func marco(_ x: Double, _ y: Double, _ w: Double, _ h: Double) -> [String: Double] { ["x": x, "y": y, "width": w, "height": h] }
let repPrueba: [String: Any], tipoPrueba: String, pantallaPrueba: CGFloat, medir: [String]
switch consola {
case "nds":   // el Duo cerrado de pie: la piel a su tamaño
    tipoPrueba = "outer"; pantallaPrueba = 466; medir = ["l", "r", "start", "select", "menu"]
    repPrueba = [
        "mappingSize": ["width": 466.0, "height": 678.0], "extendedEdges": ["top": 20.0, "bottom": 20.0, "left": 20.0, "right": 20.0],
        "screens": [["outputFrame": marco(79, 17, 308, 231)], ["outputFrame": marco(79, 283, 308, 231)]],
        "items": [
            ["inputs": ["up": "up", "down": "down", "left": "left", "right": "right"], "frame": marco(24, 528, 132, 132), "extendedEdges": ["top": 8.0, "left": 24.0]],
            ["inputs": ["a"], "frame": marco(395, 570, 48, 48), "extendedEdges": ["top": 4.0, "bottom": 4.0, "left": 0.0, "right": 24.0]],
            ["inputs": ["b"], "frame": marco(351, 614, 48, 48), "extendedEdges": ["top": 0.0, "bottom": 24.0, "left": 4.0, "right": 4.0]],
            ["inputs": ["x"], "frame": marco(351, 526, 48, 48), "extendedEdges": ["top": 8.0, "bottom": 0.0, "left": 4.0, "right": 4.0]],
            ["inputs": ["y"], "frame": marco(307, 570, 48, 48), "extendedEdges": ["top": 4.0, "bottom": 4.0, "left": 20.0, "right": 0.0]],
            ["inputs": ["l"], "frame": marco(0, 248, 100, 35), "extendedEdges": ["bottom": 0.0]],
            ["inputs": ["r"], "frame": marco(367, 248, 100, 35), "extendedEdges": ["bottom": 0.0]],
            ["inputs": ["start"], "frame": marco(205, 585, 18, 18), "extendedEdges": ["top": 10.0, "bottom": 10.0, "right": 50.0]],
            ["inputs": ["select"], "frame": marco(205, 622, 18, 18), "extendedEdges": ["top": 10.0, "bottom": 40.0, "right": 50.0]],
            ["inputs": ["menu"], "frame": marco(205, 548, 18, 18), "extendedEdges": ["top": 25.0, "bottom": 10.0, "right": 50.0]],
            ["inputs": ["x": "touchScreenX", "y": "touchScreenY"], "frame": marco(79, 283, 308, 231)],
        ],
    ]
default:   // GBA y GB/GBC de pie en el SE: solo los controles, 320×240, a lo ancho de la pantalla
    tipoPrueba = "standard"; pantallaPrueba = 375; medir = ["start", "select", "menu"]
    let y: Double = consola == "gba" ? 205 : 211
    repPrueba = [
        "mappingSize": ["width": 320.0, "height": 240.0], "extendedEdges": ["top": 7.0, "bottom": 7.0, "left": 7.0, "right": 7.0],
        "items": [
            ["inputs": ["up": "up", "down": "down", "left": "left", "right": "right"], "frame": marco(6, 56, 132, 132), "extendedEdges": ["top": 15.0, "bottom": 15.0, "left": 15.0, "right": 15.0]],
            ["inputs": ["a"], "frame": marco(241, 62, 64, 64), "extendedEdges": ["right": 15.0]],
            ["inputs": ["b"], "frame": marco(176, 121, 64, 64)],
            ["inputs": ["start"], "frame": marco(173, y, 33, 16), "extendedEdges": ["bottom": 13.0]],
            ["inputs": ["select"], "frame": marco(113, y, 33, 16), "extendedEdges": ["bottom": 13.0]],
            ["inputs": ["menu"], "frame": marco(7, y, 33, 16), "extendedEdges": ["left": 7.0, "bottom": 13.0]],
        ],
    ]
}
let tamD = repPrueba["mappingSize"] as! [String: Double]
let salidaPrueba = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("piel-\(UUID().uuidString).pdf")
guard let itemsPrueba = dibujar(repPrueba, en: salidaPrueba, apretado: salidaPrueba.appendingPathExtension("p.pdf"), acostado: false, tipo: tipoPrueba) else {
    print("FALLO \(falloDePiel ?? "")"); exit(1)
}
let escala = pantallaPrueba / CGFloat(tamD["width"]!)
let base = repPrueba["extendedEdges"] as! [String: Double]
let piel = CGRect(x: 0, y: 0, width: tamD["width"]!, height: tamD["height"]!)
for item in itemsPrueba {
    guard let i = item["inputs"] as? [String], medir.contains(i[0]), let f = rect(item["frame"]) else { continue }
    let e = item["extendedEdges"] as? [String: Double] ?? base
    let t = CGRect(x: f.minX - (e["left"] ?? 0), y: f.minY - (e["top"] ?? 0), width: f.width + (e["left"] ?? 0) + (e["right"] ?? 0),
                   height: f.height + (e["top"] ?? 0) + (e["bottom"] ?? 0)).intersection(piel)   // lo de fuera no se toca
    print("TOQUE \(i[0]) \(t.width * escala) \(t.height * escala)")
}
"""#
}

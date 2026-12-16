import Foundation
import XCTest

/// Revisión del 14 dic 2026: acostado, «◉ Orbital» va arriba al centro y su toque mide al menos 44 puntos también en la
/// pantalla más chica (el Duo cerrado de lado, 678×466), flotando en GBA y fuera del juego en DS. Arma la piel con el mismo código que
/// `motor-delta.sh` (`vidrio.swift` + `piel-dibujo.swift`, con `xcrun swift`) sobre un GBA acostado como lo trae Delta.
final class PielOrbitalAcostadoTests: XCTestCase {
    /// GBA y DS: «Orbital» arriba al centro (el DS siempre, así lo pidió Fer: «arriba en medio»).
    func testElBotonOrbitalAcostadoSeTocaCon44Puntos() throws {
        for consola in ["gba", "nds"] {
            let m = try medir(consola)
            XCTAssertGreaterThanOrEqual(m.ancho, 44, "\(consola): ancho del toque de «Orbital» en el Duo cerrado de lado")
            XCTAssertGreaterThanOrEqual(m.alto, 44, "\(consola): alto del toque de «Orbital» en el Duo cerrado de lado")
            XCTAssertGreaterThanOrEqual(m.arriba, 8, "\(consola): el botón no va pegado a la orilla de arriba")
            XCTAssertLessThan(abs(m.centro - m.mitad), 1, "\(consola): «Orbital» va al centro")
            if consola == "gba" {
                XCTAssertTrue(m.choca, "Orbital flota sobre el juego en GBA")
                XCTAssertEqual(m.alturaJuego, 375, accuracy: 1, "GBA aprovecha todo el alto de la piel")
                XCTAssertLessThanOrEqual(m.alto, 46, "El toque no invade más de lo necesario")
            } else {
                XCTAssertFalse(m.choca, "En DS el botón queda fuera de las dos pantallas")
            }
        }
    }

    /// GB/GBC: Delta lo trae en la esquina de arriba a la izquierda y ahí se queda (no tapa el juego), pero su toque
    /// también mide 44 en el Duo cerrado de lado y el botón no queda en la curva de la esquina.
    func testElBotonOrbitalEnLaEsquinaDelGBCSeTocaCon44Puntos() throws {
        let m = try medir("gbc")
        XCTAssertGreaterThanOrEqual(m.ancho, 44, "ancho del toque de «Orbital» en la esquina")
        XCTAssertGreaterThanOrEqual(m.alto, 44, "alto del toque de «Orbital» en la esquina")
        XCTAssertGreaterThanOrEqual(m.arriba, 8, "el botón no va pegado a la orilla de arriba")
        XCTAssertGreaterThanOrEqual(m.izquierda, 44, "el botón no queda en la curva de la esquina")
        XCTAssertFalse(m.choca, "el toque de «Orbital» no pisa el juego")
    }

    private struct Medida { var ancho, alto, arriba, izquierda, centro, mitad, alturaJuego: Double; var choca: Bool }

    /// Arma la piel acostada de la consola con el código del script y mide el toque de «Orbital» en el Duo cerrado de lado.
    private func medir(_ consola: String) throws -> Medida {
        let piel = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Engines/OrbitalDeltaMotor/Piel")
        let codigo = try SourceCache.text(piel.appendingPathComponent("vidrio.swift"))
            + SourceCache.text(piel.appendingPathComponent("piel-dibujo.swift")) + Self.prueba
        let swift = Process()
        swift.executableURL = URL(fileURLWithPath: "/usr/bin/xcrun")
        swift.arguments = ["swift", "-", consola]
        let entrada = Pipe(), salida = Pipe()
        swift.standardInput = entrada
        swift.standardOutput = salida
        swift.standardError = FileHandle.nullDevice
        try swift.run()
        entrada.fileHandleForWriting.write(Data(codigo.utf8))
        try entrada.fileHandleForWriting.close()
        let texto = String(decoding: salida.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        swift.waitUntilExit()
        let linea = try XCTUnwrap(texto.split(separator: "\n").first { $0.hasPrefix("TOQUE") }, "\(consola): la piel no se armó: \(texto)")
        let n = linea.split(separator: " ").compactMap { Double($0) }
        guard n.count == 7 else { throw NSError(domain: String(linea), code: 1) }
        return Medida(ancho: n[0], alto: n[1], arriba: n[2], izquierda: n[3], centro: n[4], mitad: n[5], alturaJuego: n[6], choca: linea.hasSuffix("true"))
    }

    private static let prueba = #"""

// Prueba: la consola acostada como la trae Delta (`Standard.deltaskin` de cada núcleo, iPhone de orilla a orilla), armada por el
// mismo código del script. GBA y DS: el menú arriba al centro / abajo; GB/GBC: en la esquina de arriba a la izquierda.
consola = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "gba"
func marco(_ x: Double, _ y: Double, _ w: Double, _ h: Double) -> [String: Double] { ["x": x, "y": y, "width": w, "height": h] }
var repPrueba: [String: Any]
switch consola {
case "gbc":
    repPrueba = [
        "mappingSize": ["width": 812.0, "height": 375.0], "extendedEdges": ["top": 7.0, "bottom": 7.0, "left": 7.0, "right": 7.0],
        "gameScreenFrame": marco(255, 0, 300, 270),
        "items": [
            ["inputs": ["menu"], "frame": marco(60, 18, 49, 23), "extendedEdges": ["left": 13.0, "top": 18.0]],
            ["inputs": ["up": "up", "down": "down", "left": "left", "right": "right"], "frame": marco(60, 231, 131, 131)],
            ["inputs": ["a"], "frame": marco(670, 242, 64, 64)],
            ["inputs": ["b"], "frame": marco(604, 295, 64, 64)],
            ["inputs": ["start"], "frame": marco(428, 334, 49, 23)],
            ["inputs": ["select"], "frame": marco(332, 334, 49, 23)],
        ],
    ]
case "nds":
    repPrueba = [
        "mappingSize": ["width": 896.0, "height": 414.0], "extendedEdges": ["top": 15.0, "bottom": 15.0, "left": 15.0, "right": 15.0],
        "screens": [["outputFrame": marco(91, 0, 342, 257)], ["outputFrame": marco(463, 0, 342, 257)]],
        "items": [
            ["inputs": ["menu"], "frame": marco(292, 363, 21, 21), "extendedEdges": ["bottom": 30.0, "right": 50.0]],
            ["inputs": ["up": "up", "down": "down", "left": "left", "right": "right"], "frame": marco(43, 258, 142, 142)],
            ["inputs": ["a"], "frame": marco(800, 302, 53, 53)],
            ["inputs": ["b"], "frame": marco(755, 347, 53, 53)],
            ["inputs": ["x"], "frame": marco(755, 257, 53, 53)],
            ["inputs": ["y"], "frame": marco(709, 302, 53, 53)],
            ["inputs": ["l"], "frame": marco(275, 257, 160, 42)],
            ["inputs": ["r"], "frame": marco(461, 257, 160, 42)],
            ["inputs": ["start"], "frame": marco(412, 363, 21, 21)],
            ["inputs": ["select"], "frame": marco(530, 363, 21, 21)],
            ["inputs": ["x": "touchScreenX", "y": "touchScreenY"], "frame": marco(463, 0, 342, 257)],
        ],
    ]
default:
    repPrueba = [
        "mappingSize": ["width": 812.0, "height": 375.0], "extendedEdges": ["top": 7.0, "bottom": 7.0, "left": 7.0, "right": 7.0],
        "screens": [["outputFrame": marco(166, 0, 480, 320)]],
        "items": [
            ["inputs": ["menu"], "frame": marco(386, 8, 40, 22)],
            ["inputs": ["up": "up", "down": "down", "left": "left", "right": "right"], "frame": marco(20, 180, 120, 120)],
            ["inputs": ["a"], "frame": marco(720, 200, 60, 60)],
            ["inputs": ["b"], "frame": marco(660, 240, 60, 60)],
            ["inputs": ["start"], "frame": marco(680, 330, 50, 20)],
            ["inputs": ["select"], "frame": marco(80, 330, 50, 20)],
            ["inputs": ["l"], "frame": marco(10, 20, 100, 40)],
            ["inputs": ["r"], "frame": marco(702, 20, 100, 40)],
        ],
    ]
}
let tamD = repPrueba["mappingSize"] as! [String: Double]
let tamPrueba = CGSize(width: tamD["width"]!, height: tamD["height"]!)
repPrueba = orbitalArribaAlCentro(juegoATodoLoAlto(repPrueba), tipo: "edgeToEdge")
let salidaPrueba = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("piel-\(UUID().uuidString).pdf")
defer {
    try? FileManager.default.removeItem(at: salidaPrueba)
    try? FileManager.default.removeItem(at: salidaPrueba.appendingPathExtension("p.pdf"))
}
guard let itemsPrueba = dibujar(repPrueba, en: salidaPrueba, apretado: salidaPrueba.appendingPathExtension("p.pdf"), acostado: true, tipo: "edgeToEdge") else {
    print("FALLO \(falloDePiel ?? "")"); exit(1)
}
let menuPrueba = itemsPrueba.first { ($0["inputs"] as? [String]) == ["menu"] }!
let fPrueba = rect(menuPrueba["frame"])!, ePrueba = menuPrueba["extendedEdges"] as? [String: Double] ?? [:]
let toquePrueba = CGRect(x: fPrueba.minX - (ePrueba["left"] ?? 0), y: fPrueba.minY - (ePrueba["top"] ?? 0),
                         width: fPrueba.width + (ePrueba["left"] ?? 0) + (ePrueba["right"] ?? 0), height: fPrueba.height + (ePrueba["top"] ?? 0) + (ePrueba["bottom"] ?? 0))
let marcosPrueba = (repPrueba["screens"] as? [[String: Any]])?.compactMap { rect($0["outputFrame"]) } ?? []
let juegoPrueba = marcosPrueba.isEmpty ? [rect(repPrueba["gameScreenFrame"])].compactMap { $0 } : marcosPrueba
let escala = min(678 / tamPrueba.width, 466 / tamPrueba.height)   // el Duo cerrado de lado
print("TOQUE \(toquePrueba.width * escala) \(toquePrueba.height * escala) \(fPrueba.minY) \(fPrueba.minX * escala) \(fPrueba.midX) \(tamPrueba.width / 2) \(juegoPrueba.first?.height ?? 0) CHOCA \(juegoPrueba.contains { $0.intersects(toquePrueba) })")
"""#
}

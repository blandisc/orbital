import Foundation
import XCTest

/// Fer, 14 dic 2026: «El L y R debería estar más abajo para que esté como Delta. Debería estar arriba de la cruceta y arriba
/// de la A». Arma el GBA de pie con el código de `motor-delta.sh` (`vidrio.swift` + `piel-dibujo.swift`) sobre la piel
/// estándar de Delta y mide dónde quedan L y R.
final class PielHombrosGBATests: XCTestCase {
    func testLyRQuedanJustoArribaDeLaCrucetaYDeLaA() throws {
        let m = try medir()
        // L sobre la cruceta, R sobre la A: centrados (R puede tocar la orilla derecha de la piel).
        XCTAssertLessThan(abs(m["L"]!.midX - m["cruceta"]!.midX), 1, "L va centrada sobre la cruceta")
        XCTAssertTrue(abs(m["R"]!.midX - m["A"]!.midX) < 1 || abs(m["R"]!.maxX - 320) < 0.5, "R va sobre la A (o pegada a su orilla)")
        XCTAssertGreaterThan(m["R"]!.maxX, m["A"]!.midX, "R cubre la A por arriba")
        // Justo arriba: su toque termina 8 puntos de la piel antes del de su botón, ni encimado ni lejos.
        for (hombro, boton) in [("L", "cruceta"), ("R", "A")] {
            let hueco = m[boton]!.minY - m[hombro]!.maxY
            XCTAssertGreaterThanOrEqual(hueco, 8, "\(hombro) no se encima con \(boton) (Delta aprieta todo lo que está bajo el dedo)")
            XCTAssertLessThanOrEqual(hueco, 12, "\(hombro) queda justo arriba de \(boton), no en la orilla de la piel")
        }
        XCTAssertEqual(m["Lbajo"]?.minX, 0, "el toque de L no crece hacia la cruceta")
    }

    private func medir() throws -> [String: CGRect] {
        let piel = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Engines/OrbitalDeltaMotor/Piel")
        let codigo = try String(contentsOf: piel.appendingPathComponent("vidrio.swift"), encoding: .utf8)
            + String(contentsOf: piel.appendingPathComponent("piel-dibujo.swift"), encoding: .utf8) + Self.prueba
        let swift = Process()
        swift.executableURL = URL(fileURLWithPath: "/usr/bin/xcrun")
        swift.arguments = ["swift", "-"]
        let entrada = Pipe(), salida = Pipe()
        swift.standardInput = entrada
        swift.standardOutput = salida
        swift.standardError = FileHandle.nullDevice
        try swift.run()
        entrada.fileHandleForWriting.write(Data(codigo.utf8))
        try entrada.fileHandleForWriting.close()
        let texto = String(decoding: salida.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        swift.waitUntilExit()
        var marcos: [String: CGRect] = [:]
        for linea in texto.split(separator: "\n") where linea.hasPrefix("MARCO ") {
            let p = linea.split(separator: " ")
            let n = p.dropFirst(2).compactMap { Double($0) }
            guard n.count == 4 else { continue }
            marcos[String(p[1])] = CGRect(x: n[0], y: n[1], width: n[2], height: n[3])
        }
        XCTAssertEqual(Set(marcos.keys), ["L", "R", "cruceta", "A", "Lbajo"], "la piel no se armó: \(texto)")
        return marcos
    }

    /// La estándar de Delta del GBA de pie (`GBADeltaCore/Controller Skin/Standard.deltaskin`, iPhone `standard`).
    private static let prueba = #"""

consola = "gba"
func m(_ x: Double, _ y: Double, _ w: Double, _ h: Double) -> [String: Double] { ["x": x, "y": y, "width": w, "height": h] }
let delta: [String: Any] = [
    "mappingSize": ["width": 320.0, "height": 240.0], "extendedEdges": ["top": 7.0, "bottom": 7.0, "left": 7.0, "right": 7.0],
    "items": [
        ["inputs": ["up": "up", "down": "down", "left": "left", "right": "right"], "frame": m(15, 61, 128, 128)],
        ["inputs": ["a"], "frame": m(249, 74, 56, 56)],
        ["inputs": ["b"], "frame": m(180, 120, 56, 56)],
        ["inputs": ["l"], "frame": m(0, 2, 108, 30)],
        ["inputs": ["r"], "frame": m(212, 2, 108, 30)],
        ["inputs": ["menu"], "frame": m(17, 204, 17, 17)],
    ],
]
let hecha = prepararPostura(delta, tipo: "standard", acostado: false, dsDelDuo: false)
let items = hecha["items"] as! [[String: Any]]
func toque(_ i: [String: Any]) -> CGRect {
    let f = rect(i["frame"])!, e = (i["extendedEdges"] as? [String: Double]) ?? [:], p = delta["extendedEdges"] as! [String: Double]
    let arriba = e["top"] ?? p["top"]!, abajo = e["bottom"] ?? p["bottom"]!
    return CGRect(x: f.minX, y: f.minY - arriba, width: f.width, height: f.height + arriba + abajo)
}
for (nombre, quien) in [("L", "l"), ("R", "r"), ("A", "a")] {
    let i = items.first { ($0["inputs"] as? [String]) == [quien] }!
    let t = toque(i)
    print("MARCO \(nombre) \(t.minX) \(t.minY) \(t.width) \(t.height)")
}
let cruceta = toque(items.first { ($0["inputs"] as? [String: String])?["up"] != nil }!)
print("MARCO cruceta \(cruceta.minX) \(cruceta.minY) \(cruceta.width) \(cruceta.height)")
let l = items.first { ($0["inputs"] as? [String]) == ["l"] }!
print("MARCO Lbajo \((l["extendedEdges"] as? [String: Double])?["bottom"] ?? -1) 0 0 0")
"""#
}

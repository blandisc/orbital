import CoreGraphics
import Foundation
@testable import OrbitalPiel
import XCTest

/// JC2-A: acomodar un botón cambia solo su lugar en esa postura; lo demás de la piel queda igual y el dibujo se rehace.
final class PielAcomodadaTests: XCTestCase {
    let gba = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent(
        "../../../Vendor/motores/delta/iphoneos/OrbitalDeltaMotor.framework/Orbital-gba.deltaskin").standardized

    func testMovingAButtonChangesOnlyThatButton() throws {
        let info = try PielAcomodada.info(de: gba)
        var postura = try PielAcomodada.postura(info, pantalla: "edgeToEdge", orientacion: "portrait")
        XCTAssertTrue(postura.botones.contains { $0.nombre == "Cruz" } && postura.botones.contains { $0.nombre == "A" })
        XCTAssertFalse(postura.botones.contains { $0.nombre == "Orbital" }, "el botón «Orbital» no se acomoda")
        let n = postura.botones.firstIndex { $0.nombre == "A" }!
        postura.botones[n].marco.origin.y -= 20
        let salida = FileManager.default.temporaryDirectory.appendingPathComponent("acomodada-\(UUID()).deltaskin")
        defer { try? FileManager.default.removeItem(at: salida) }
        try PielAcomodada.guardar(origen: gba, postura: postura, en: salida, nombre: "Tuya", identificador: "mx.prueba")

        let nueva = try PielAcomodada.info(de: salida)
        let despues = try PielAcomodada.postura(nueva, pantalla: "edgeToEdge", orientacion: "portrait")
        XCTAssertEqual(despues.botones.first { $0.id == postura.botones[n].id }?.marco, postura.botones[n].marco.integral)
        for b in despues.botones where b.id != postura.botones[n].id {
            XCTAssertEqual(b.marco, try PielAcomodada.postura(info, pantalla: "edgeToEdge", orientacion: "portrait").botones.first { $0.id == b.id }?.marco, b.nombre)
        }
        let antesAcostado = try PielAcomodada.postura(info, pantalla: "edgeToEdge", orientacion: "landscape")
        XCTAssertEqual(try PielAcomodada.postura(nueva, pantalla: "edgeToEdge", orientacion: "landscape").botones, antesAcostado.botones, "la otra postura no cambia")
        XCTAssertEqual(nueva["name"] as? String, "Tuya")
        XCTAssertEqual(nueva["gameTypeIdentifier"] as? String, info["gameTypeIdentifier"] as? String)
        let archivos = try Zip.leer(Data(contentsOf: salida))
        XCTAssertNotNil(archivos["edgeToEdge_portrait.pdf"]); XCTAssertNotNil(archivos["edgeToEdge_portrait_pressed.pdf"])
        XCTAssertTrue(try Zip.leer(Data(contentsOf: gba)).keys.allSatisfy { archivos[$0] != nil }, "ningún archivo se pierde")
    }

    func testAButtonOnAnotherOrOffTheSkinIsRefused() throws {
        let info = try PielAcomodada.info(de: gba)
        var postura = try PielAcomodada.postura(info, pantalla: "edgeToEdge", orientacion: "portrait")
        XCTAssertNil(PielAcomodada.problema(postura), "la piel tal cual está bien")
        let a = postura.botones.firstIndex { $0.nombre == "A" }!, b = postura.botones.firstIndex { $0.nombre == "B" }!
        postura.botones[a].marco = postura.botones[b].marco
        XCTAssertEqual(PielAcomodada.problema(postura).map { if case .encima = $0 { true } else { false } }, true)
        XCTAssertThrowsError(try PielAcomodada.guardar(origen: gba, postura: postura,
                                                        en: FileManager.default.temporaryDirectory.appendingPathComponent("no.deltaskin"),
                                                        nombre: "x", identificador: "x"))
        postura.botones[a].marco.origin.x = postura.tamano.width + 10
        XCTAssertEqual(PielAcomodada.problema(postura), .fuera("A"))
    }

    /// Acostado y DS van por el mismo camino: cada postura se lee, se mueve un botón y se guarda sin romper la piel.
    func testLandscapeAndDSSave() throws {
        XCTAssertEqual(PielAcomodada.consolaDe(["gameTypeIdentifier": "com.rileytestut.delta.game.ds"]), "nds")
        let base = gba.deletingLastPathComponent()
        let estandar = ["Orbital-gba": "GBADeltaCore", "Orbital-nds": "MelonDSDeltaCore"]
        for (piel, orientacion) in [("Orbital-gba", "landscape"), ("Orbital-nds", "portrait"), ("Orbital-nds", "landscape")] {
            let dibujo = base.deletingLastPathComponent().appendingPathComponent("\(estandar[piel]!).framework/Standard.deltaskin")
            let origen = base.appendingPathComponent(piel + ".deltaskin")
            var postura = try PielAcomodada.postura(try PielAcomodada.info(de: origen), pantalla: "edgeToEdge", orientacion: orientacion)
            XCTAssertNil(PielAcomodada.problema(postura), "\(piel) \(orientacion) tal cual")
            let n = postura.botones.firstIndex { $0.nombre == "A" }!
            postura.botones[n].marco = postura.botones[n].marco.insetBy(dx: 2, dy: 2)
            let salida = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID()).deltaskin")
            defer { try? FileManager.default.removeItem(at: salida) }
            try PielAcomodada.guardar(origen: origen, dibujo: dibujo, postura: postura, en: salida, nombre: "Tuya", identificador: "x")
            let otra = try PielAcomodada.postura(try PielAcomodada.info(de: salida), pantalla: "edgeToEdge", orientacion: orientacion)
            XCTAssertEqual(otra.botones[n].marco, postura.botones[n].marco.integral, "\(piel) \(orientacion)")
        }
    }

    /// Regla (11 dic 2026, Fer: «cuando picas Start sale un cuadrito blanco»): lo que Delta enciende al apretar (el «frame»)
    /// cubre todo lo que se dibuja del botón, en todas las pieles de Orbital y todas sus posturas.
    func testPressingLightsTheWholeButton() throws {
        let base = gba.deletingLastPathComponent()
        for piel in ["Orbital-gba", "Orbital-gbc", "Orbital-nds"] {
            let info = try PielAcomodada.info(de: base.appendingPathComponent(piel + ".deltaskin"))
            let iphone = (info["representations"] as? [String: Any])?["iphone"] as? [String: Any] ?? [:]
            for (pantalla, posturas) in iphone {
                for (orientacion, rep) in posturas as? [String: Any] ?? [:] {
                    let rep = rep as? [String: Any] ?? [:], bordes = rep["extendedEdges"] as? [String: Double] ?? [:]
                    for item in rep["items"] as? [[String: Any]] ?? [] {
                        guard let inputs = item["inputs"] as? [String], [["start"], ["select"]].contains(inputs),
                              let r = rect(item["frame"]) else { continue }
                        let e = item["extendedEdges"] as? [String: Double] ?? [:]
                        func b(_ k: String) -> CGFloat { CGFloat(e[k] ?? bordes[k] ?? 0) }
                        let toque = CGRect(x: r.minX - b("left"), y: r.minY - b("top"), width: r.width + b("left") + b("right"), height: r.height + b("top") + b("bottom"))
                        // La cápsula cabe en lo que se enciende (si no, Delta recorta la luz en un cuadro dentro de ella).
                        let dibujo = pildoraDentro(r, nombres[inputs[0]]!, toque: toque)
                        XCTAssertTrue(r.width >= dibujo.width - 0.5 && r.height >= dibujo.height - 0.5, "\(piel) \(pantalla) \(orientacion) \(inputs[0])")
                    }
                }
            }
        }
    }

    /// La misma regla, mirada en el dibujo (11 dic 2026, Fer: «verifícalo para todas las consolas»): en cada piel y cada
    /// postura, todo lo que cambia entre la piel en reposo y la apretada cae dentro del «frame» de algún botón. Si algo se
    /// enciende fuera (o un botón se recorta en un cuadro), falla.
    func testPressedDrawingStaysInsideButtons() throws {
        let base = gba.deletingLastPathComponent()
        for piel in ["Orbital-gba", "Orbital-gbc", "Orbital-nds"] {
            let archivos = try Zip.leer(Data(contentsOf: base.appendingPathComponent(piel + ".deltaskin")))
            let info = try PielAcomodada.info(de: base.appendingPathComponent(piel + ".deltaskin"))
            for (pantalla, posturas) in (info["representations"] as? [String: Any])?["iphone"] as? [String: Any] ?? [:] {
                for (orientacion, rep) in posturas as? [String: Any] ?? [:] {
                    let rep = rep as? [String: Any] ?? [:]
                    guard let pdf = (rep["assets"] as? [String: String])?["resizable"], let m = rep["mappingSize"] as? [String: Double],
                          let normal = archivos[pdf], let apretada = archivos[pdf.replacingOccurrences(of: ".pdf", with: "_pressed.pdf")] else { continue }
                    let tam = CGSize(width: m["width"]!, height: m["height"]!), k: CGFloat = 2
                    let frames = (rep["items"] as? [[String: Any]] ?? []).compactMap { rect($0["frame"]) }
                    let a = pintar(normal, tam, k), b = pintar(apretada, tam, k)
                    let w = Int(tam.width * k)
                    var fuera = 0
                    for idx in stride(from: 0, to: a.count, by: 4) where abs(Int(a[idx]) - Int(b[idx])) + abs(Int(a[idx + 1]) - Int(b[idx + 1])) + abs(Int(a[idx + 2]) - Int(b[idx + 2])) > 24 {
                        let px = idx / 4, punto = CGPoint(x: (CGFloat(px % w) + 0.5) / k, y: (CGFloat(px / w) + 0.5) / k)
                        if !frames.contains(where: { $0.insetBy(dx: -1, dy: -1).contains(punto) }) { fuera += 1 }
                    }
                    XCTAssertEqual(fuera, 0, "\(piel) \(pantalla) \(orientacion): se enciende fuera de los botones")
                }
            }
        }
    }

    /// Regla (11 dic 2026): de pie y a pantalla completa, ninguna pantalla del juego entra bajo la isla.
    func testNoScreenUnderTheIsland() throws {
        let base = gba.deletingLastPathComponent()
        for piel in ["Orbital-gba", "Orbital-gbc", "Orbital-nds"] {
            let info = try PielAcomodada.info(de: base.appendingPathComponent(piel + ".deltaskin"))
            let rep = (((info["representations"] as? [String: Any])?["iphone"] as? [String: Any])?["edgeToEdge"] as? [String: Any])?["portrait"] as? [String: Any] ?? [:]
            let ancho = CGFloat((rep["mappingSize"] as? [String: Double])?["width"] ?? 0)
            for pantalla in (rep["screens"] as? [[String: Any]] ?? []).compactMap({ rect($0["outputFrame"]) }) {
                XCTAssertGreaterThanOrEqual(pantalla.minY, altoDeLaIsla * ancho / 402 - 0.5, "\(piel): una pantalla bajo la isla")
            }
        }
    }

    private func pintar(_ datos: Data, _ tam: CGSize, _ k: CGFloat) -> [UInt8] {
        let doc = CGPDFDocument(CGDataProvider(data: datos as CFData)!)!, pagina = doc.page(at: 1)!
        let w = Int(tam.width * k), h = Int(tam.height * k)
        let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: CGColorSpaceCreateDeviceRGB(),
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        let caja = pagina.getBoxRect(.mediaBox)
        ctx.scaleBy(x: CGFloat(w) / caja.width, y: CGFloat(h) / caja.height); ctx.drawPDFPage(pagina)
        return Array(UnsafeBufferPointer(start: ctx.data!.assumingMemoryBound(to: UInt8.self), count: w * h * 4))
    }
}

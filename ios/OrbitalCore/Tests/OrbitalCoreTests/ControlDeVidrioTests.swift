import XCTest

/// CT-B (Fernando, 4 dic 2026: «que tengan un look liquid glass… chécate las áreas de toque»): los controles de los juegos
/// (GBA, GB/GBC y DS dentro de Orbital; Xbox y GameCube en sus apps) se dibujan con un solo vidrio, `vidrio.swift`. Regla:
/// todo lo que se ve de un control se puede tocar y se enciende al tocarlo. Estas pruebas fallan si una piel vuelve a
/// dibujar sus propios botones, si un degradado se pinta directo en el PDF (pierde la transparencia y sale opaco), si la
/// piel deja de tener su versión apretada o si el armador deja de negarse a una piel con botones que no se pueden tocar.
///
/// JC-B (Fer, 15 dic 2026: «vamos con tus sugerencias»): de pie, la zona de los botones es el cuerpo de la consola, de su
/// color, con los mismos botones de vidrio encima; acostado no hay cuerpo (el vidrio flota sobre el juego) y solo ahí cuenta
/// «Qué tanto se ven». El vidrio lleva el relieve de JC-A: sombra suave abajo, la cruceta de una pieza sin flechas y Start y
/// Select redondos con su nombre abajo. Estas pruebas arman la piel y miden su color, y fallan si vuelve el fondo negro de
/// pie, si el cuerpo tapa una pantalla o si la transparencia vuelve a lavar el cuerpo.
final class ControlDeVidrioTests: XCTestCase {
    private var piel: URL {
        var url = URL(fileURLWithPath: #filePath)
        for _ in 0..<4 { url.deleteLastPathComponent() }
        return url.appendingPathComponent("Engines/OrbitalDeltaMotor/Piel")
    }

    private func leer(_ nombre: String) throws -> String {
        try SourceCache.text(piel.appendingPathComponent(nombre))
    }

    func testLasDosPielesUsanElMismoVidrio() throws {
        // piel-dibujo.swift: el dibujo de la piel de los juegos de dentro.
        for nombre in ["hacer-piel.swift", "piel-dibujo.swift", "piel-transparente.swift"] {
            let texto = try leer(nombre)
            for pieza in ["func vidrio(", "func disco(", "func cruz(", "func hombro(", "func marca(", "func pastilla("] {
                XCTAssertFalse(texto.contains(pieza), "\(nombre) dibuja su propio \(pieza): va en vidrio.swift")
            }
        }
        let motor = try SourceCache.text(piel.deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("scripts/motor-delta.sh"))
        XCTAssertTrue(motor.contains("cat \"$PIEL/vidrio.swift\" \"$PIEL/piel-dibujo.swift\" \"$PIEL/hacer-piel.swift\""),
                      "motor-delta.sh arma la piel con el vidrio y el dibujo compartido")
    }

    func testLosDegradadosPasanPorLaMascara() throws {
        let texto = try leer("vidrio.swift")
        for linea in texto.split(separator: "\n") where linea.contains("drawLinearGradient") || linea.contains("drawRadialGradient") {
            XCTAssertTrue(linea.trimmingCharacters(in: .whitespaces).hasPrefix("g."),
                          "un degradado directo en el PDF sale opaco; píntalo en la máscara de pintarPapel: \(linea)")
        }
    }

    func testCadaPielTraeSuVersionApretada() throws {
        for nombre in ["hacer-piel.swift", "piel-transparente.swift"] {
            XCTAssertTrue(try leer(nombre).contains("_pressed.pdf"), "\(nombre) arma la versión apretada")
        }
    }

    func testLaPielSeNiegaABotonesQueNoSePuedenTocar() throws {
        let texto = try leer("piel-dibujo.swift")
        XCTAssertTrue(texto.contains("se ve más grande que su toque"), "el armador revisa que lo que se ve se pueda tocar")
        XCTAssertTrue(texto.contains("se mete en el de «Orbital»"), "el armador revisa que ningún toque se meta en «Orbital»")
    }

    func testDePieLosBotonesVanSobreElCuerpoDeLaConsola() throws {
        let p = try pixeles()
        let cuerpo = try XCTUnwrap(p["parado-cuerpo"], "la piel de pie no se armó")
        XCTAssertEqual(cuerpo[3], 255, "de pie el cuerpo es opaco")
        XCTAssertGreaterThan(cuerpo[2], 60, "de pie, abajo, el morado del GBA, no el negro de antes: \(cuerpo)")
        XCTAssertGreaterThan(Int(cuerpo[2]), Int(cuerpo[0]) + 20, "el cuerpo del GBA es morado: \(cuerpo)")
        let arriba = try XCTUnwrap(p["parado-cuerpoArriba"])
        XCTAssertGreaterThan(Int(arriba[2]), Int(cuerpo[2]), "la luz viene de arriba: el cuerpo se aclara hacia arriba")
        XCTAssertEqual(try XCTUnwrap(p["acostado-orilla"])[3], 0, "acostado no hay cuerpo: el vidrio flota sobre el juego")
        XCTAssertGreaterThan(try XCTUnwrap(p["ds-cuerpo"])[2], 50, "el DS de pie también lleva su cuerpo")
        XCTAssertEqual(try XCTUnwrap(p["ds-pantallaDeAbajo"])[3], 0, "el cuerpo rodea la pantalla de abajo del DS, nunca la tapa")
    }

    func testLasCincoConsolasTienenSuCuerpo() throws {
        let vidrio = try leer("vidrio.swift")
        let tabla = try XCTUnwrap(vidrio.range(of: "let cuerpos: [String: UInt32] = [").map { String(vidrio[$0.upperBound...].prefix(160)) })
        for consola in ["gba", "gbc", "nds", "gamecube", "xbox"] {
            XCTAssertTrue(tabla.contains("\"\(consola)\":"), "\(consola) no tiene el color de su cuerpo")
        }
        for nombre in ["piel-dibujo.swift", "piel-transparente.swift"] {
            XCTAssertTrue(try leer(nombre).contains("cuerpoDeConsola(ctx"), "\(nombre) dibuja de pie el cuerpo de la consola")
            XCTAssertTrue(try leer(nombre).contains("sobreCuerpo: cuerpo?.intersects(r) == true"), "\(nombre): el vidrio sobre el cuerpo lleva su sombra")
        }
    }

    func testElRelieveDeLosBotones() throws {
        let vidrio = try leer("vidrio.swift")
        let cruz = try XCTUnwrap(vidrio.range(of: "func cruz(").map { String(vidrio[$0.upperBound...].prefix(2400)) })
        let fin = cruz.range(of: "\n}\n").map { String(cruz[..<$0.lowerBound]) } ?? cruz
        XCTAssertFalse(fin.contains("flecha") || fin.contains("tri."), "la cruceta es una sola pieza, sin flechas")
        let pildora = try XCTUnwrap(vidrio.range(of: "func pildora(").map { String(vidrio[$0.upperBound...].prefix(700)) })
        XCTAssertTrue(pildora.contains("ellipseIn"), "Start y Select son redondos")
        XCTAssertTrue(pildora.contains("boton.maxY"), "Start y Select llevan su nombre abajo")
        XCTAssertTrue(vidrio.contains("if v.sobreJuego || v.sobreCuerpo {"), "la sombra suave abajo, sobre el juego y sobre el cuerpo")
    }

    func testQueTantoSeVenCuentaSoloAcostado() throws {
        let motor = try SourceCache.text(piel.deletingLastPathComponent().appendingPathComponent("Sources/OrbitalDeltaMotor.swift"))
        XCTAssertTrue(motor.contains("controllerView.alpha = acostado ? opacidadAcostado : 1"), "de pie el cuerpo va entero")
        XCTAssertTrue(motor.contains("ponerOpacidad(acostado: traits.orientation == .landscape)"), "al girar se vuelve a poner")
        XCTAssertEqual(motor.components(separatedBy: "controllerView.alpha =").count, 2, "la transparencia se pone en un solo lugar")
    }

    /// Arma tres posturas con el código de `motor-delta.sh` (`vidrio.swift` + `piel-dibujo.swift`) y lee el color de unos
    /// puntos de su dibujo: GBA de pie y acostado, y un DS de pie con su pantalla de abajo.
    private func pixeles() throws -> [String: [UInt8]] {
        let codigo = try leer("vidrio.swift") + leer("piel-dibujo.swift") + Self.prueba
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
        var p: [String: [UInt8]] = [:]
        for linea in texto.split(separator: "\n") where linea.hasPrefix("PIXEL ") {
            let partes = linea.split(separator: " ")
            p[String(partes[1])] = partes.dropFirst(2).compactMap { UInt8($0) }
        }
        XCTAssertEqual(p.count, 5, "la piel no se armó: \(texto)")
        return p
    }

    private static let prueba = #"""

consola = "gba"
func m(_ x: Double, _ y: Double, _ w: Double, _ h: Double) -> [String: Double] { ["x": x, "y": y, "width": w, "height": h] }
let items: [[String: Any]] = [
    ["inputs": ["up": "up", "down": "down", "left": "left", "right": "right"], "frame": m(15, 61, 128, 128)],
    ["inputs": ["a"], "frame": m(249, 74, 56, 56)],
    ["inputs": ["b"], "frame": m(180, 120, 56, 56)],
    ["inputs": ["l"], "frame": m(0, 2, 108, 30)],
    ["inputs": ["r"], "frame": m(212, 2, 108, 30)],
    ["inputs": ["menu"], "frame": m(17, 204, 17, 17)],
    ["inputs": ["select"], "frame": m(120, 204, 30, 20)],
    ["inputs": ["start"], "frame": m(170, 204, 30, 20)],
]
let carpeta = FileManager.default.temporaryDirectory.appendingPathComponent("piel-cuerpo-\(UUID().uuidString)")
try! FileManager.default.createDirectory(at: carpeta, withIntermediateDirectories: true)
defer { try? FileManager.default.removeItem(at: carpeta) }
/// Arma una postura y dice el color de unos puntos de su dibujo (en puntos de la piel, y hacia abajo).
func pixeles(_ nombre: String, _ rep: [String: Any], acostado: Bool, tipo: String, puntos: [(String, CGFloat, CGFloat)]) {
    let url = carpeta.appendingPathComponent("\(nombre).pdf")
    guard dibujar(rep, en: url, apretado: carpeta.appendingPathComponent("\(nombre)_pressed.pdf"), acostado: acostado, tipo: tipo) != nil,
          let pagina = CGPDFDocument(url as CFURL)?.page(at: 1) else { print("FALLO \(nombre) \(falloDePiel ?? "")"); return }
    let caja = pagina.getBoxRect(.mediaBox)
    let ctx = CGContext(data: nil, width: Int(caja.width), height: Int(caja.height), bitsPerComponent: 8, bytesPerRow: 0,
                        space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.drawPDFPage(pagina)
    let datos = ctx.data!.assumingMemoryBound(to: UInt8.self)
    for (quien, x, y) in puntos {
        let i = (Int(y) * ctx.bytesPerRow) + Int(x) * 4   // la fila 0 del mapa es la de arriba de la piel
        print("PIXEL \(nombre)-\(quien) \(datos[i]) \(datos[i + 1]) \(datos[i + 2]) \(datos[i + 3])")
    }
}
let parado: [String: Any] = ["mappingSize": ["width": 320.0, "height": 240.0], "items": items]
pixeles("parado", parado, acostado: false, tipo: "standard", puntos: [("cuerpo", 300, 230), ("cuerpoArriba", 160, 40)])
var acostado = parado; acostado["mappingSize"] = ["width": 640.0, "height": 240.0]
pixeles("acostado", acostado, acostado: true, tipo: "standard", puntos: [("orilla", 630, 230)])
consola = "nds"
let ds: [String: Any] = ["mappingSize": ["width": 320.0, "height": 480.0], "items": items.map { i in
    var i = i; if let f = rect(i["frame"]) { i["frame"] = dict(f.offsetBy(dx: 0, dy: 240)) }; return i
} + [["inputs": ["x": "touchScreenX", "y": "touchScreenY"], "frame": m(100, 150, 120, 90)]],
    "screens": [["outputFrame": m(40, 0, 240, 140)], ["outputFrame": m(100, 150, 120, 90)]]]
pixeles("ds", ds, acostado: false, tipo: "standard", puntos: [("cuerpo", 300, 470), ("pantallaDeAbajo", 160, 195)])
"""#
}

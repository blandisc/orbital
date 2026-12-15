import Foundation
import XCTest

/// Las pieles de los juegos de dentro, armadas con el mismo código que `motor-delta.sh` a partir de las posturas de pie de
/// Delta (`Standard.deltaskin`, copiadas abajo), y medidas en su pantalla: el SE (standard), el Duo cerrado (outer) y el
/// 17 Pro (edgeToEdge).
/// - Revisión del 14 dic 2026: Select del GBA y del GBC y «Orbital» del GBC medían 42 en el SE; L, R y Start del DS, 35 en el
///   Duo cerrado.
/// - Cuarta revisión: Start y Select del DS se encimaban 88×8 en el Duo cerrado, y R quedó en los 84 puntos de la derecha que
///   no son seguros ahí.
final class PielToquesDeDeltaTests: XCTestCase {
    struct Caso { let clave: String; let tipo: String; let pantalla: Double; let nombre: String }
    static let casos = [
        Caso(clave: "gba-standard", tipo: "standard", pantalla: 375, nombre: "GBA en el SE"),
        Caso(clave: "gbc-standard", tipo: "standard", pantalla: 375, nombre: "GBC en el SE"),
        Caso(clave: "nds-outer", tipo: "outer", pantalla: 466, nombre: "DS en el Duo cerrado"),
        Caso(clave: "nds-inner", tipo: "inner", pantalla: 669, nombre: "DS en el Duo abierto"),
        Caso(clave: "gba-edgeToEdge", tipo: "edgeToEdge", pantalla: 402, nombre: "GBA en el 17 Pro"),
        Caso(clave: "gbc-edgeToEdge", tipo: "edgeToEdge", pantalla: 402, nombre: "GBC en el 17 Pro"),
        Caso(clave: "nds-edgeToEdge", tipo: "edgeToEdge", pantalla: 402, nombre: "DS en el 17 Pro"),
    ]

    struct Toque { let boton: String; let marco: CGRect; let toque: CGRect }

    func testCadaBotonSeTocaCon44Puntos() throws {
        for caso in Self.casos {
            let toques = try armar(caso)
            XCTAssertFalse(toques.isEmpty, "\(caso.nombre): la piel no se armó")
            for t in toques {
                XCTAssertGreaterThanOrEqual(min(t.toque.width, t.toque.height), 44 - 0.5,
                                            "\(caso.nombre) \(t.boton): se toca en \(Int(t.toque.width))×\(Int(t.toque.height)) pt")
            }
        }
    }

    /// Delta aprieta todo lo que tiene el dedo encima: dos áreas encimadas más de un punto aprietan dos botones. Las de A, B,
    /// X e Y entre sí vienen así de Delta (tocar entre dos aprieta los dos) y se quedan mientras Fer decide.
    func testNingunaAreaSeEncimaConOtra() throws {
        let caras: Set<String> = ["a", "b", "x", "y"]
        for caso in Self.casos {
            let toques = try armar(caso)
            for (i, a) in toques.enumerated() {
                for b in toques[(i + 1)...] where !(caras.contains(a.boton) && caras.contains(b.boton)) {
                    let c = a.toque.intersection(b.toque)
                    XCTAssertFalse(!c.isNull && c.width > 1 && c.height > 1,
                                   "\(caso.nombre): \(a.boton) y \(b.boton) se enciman \(Int(c.width))×\(Int(c.height)) pt")
                }
            }
        }
    }

    /// En el DS, ningún toque de botón se mete en la pantalla táctil (taparía el juego que se toca), y en la pantalla de
    /// arriba, que no se toca, solo entran L y R cuando no caben en la orilla (quinta revisión del 14 dic 2026).
    func testLosToquesRespetanLasPantallasDelDS() throws {
        for caso in Self.casos where caso.clave.hasPrefix("nds") {
            let (toques, pantallas) = try armarConPantallas(caso)
            let tactil = try XCTUnwrap(pantallas.first { $0.tactil }, "\(caso.nombre): sin pantalla táctil").marco
            let arriba = pantallas.filter { !$0.tactil }.map(\.marco)
            XCTAssertFalse(arriba.isEmpty, "\(caso.nombre): sin pantalla de arriba")
            for t in toques {
                let c = t.toque.intersection(tactil)
                XCTAssertFalse(!c.isNull && c.width > 1 && c.height > 1,
                               "\(caso.nombre): \(t.boton) se mete \(Int(c.width))×\(Int(c.height)) pt en la pantalla táctil")
                for p in arriba where !["l", "r"].contains(t.boton) {
                    let d = t.toque.intersection(p)
                    XCTAssertFalse(!d.isNull && d.width > 1 && d.height > 1,
                                   "\(caso.nombre): \(t.boton) se mete en la pantalla de arriba")
                }
            }
        }
    }

    /// Lo que la piel de Orbital acomoda (L, R, Start, Select y «Orbital») no se mete en los 84 puntos de la derecha del Duo
    /// cerrado, que no son seguros (la cámara).
    func testLoQueAcomodaOrbitalNoSeMeteEnLoNoSeguro() throws {
        let caso = try XCTUnwrap(Self.casos.first { $0.clave == "nds-outer" })
        for t in try armar(caso) where ["l", "r", "start", "select", "menu"].contains(t.boton) {
            XCTAssertLessThanOrEqual(t.marco.maxX, 466 - 84 + 0.5, "\(t.boton) se mete en lo no seguro")
            XCTAssertLessThanOrEqual(t.toque.maxX, 466 - 84 + 0.5, "el toque de \(t.boton) se mete en lo no seguro")
        }
    }

    private func armar(_ caso: Caso) throws -> [Toque] { try armarConPantallas(caso).toques }

    typealias Armada = (toques: [Toque], pantallas: [(marco: CGRect, tactil: Bool)])
    private static let candado = NSLock()
    nonisolated(unsafe) private static var armadas: [String: Result<Armada, Error>]?

    /// Las siete pieles se arman una vez por corrida y a la vez (15 dic 2026: cada prueba volvía a armar las siete, una tras
    /// otra, con `xcrun swift`, y eran ~30 s). Cada prueba mide lo mismo que antes sobre lo ya armado.
    private func armarConPantallas(_ caso: Caso) throws -> Armada {
        let todas: [String: Result<Armada, Error>] = Self.candado.withLock {
            if let hechas = Self.armadas { return hechas }
            final class Juntas: @unchecked Sendable { let candado = NSLock(); var hechas: [String: Result<Armada, Error>] = [:] }
            let juntas = Juntas()
            DispatchQueue.concurrentPerform(iterations: Self.casos.count) { i in
                let c = Self.casos[i]
                let r = Result { try Self.armarUna(c) }
                juntas.candado.withLock { juntas.hechas[c.clave] = r }
            }
            Self.armadas = juntas.hechas
            return juntas.hechas
        }
        return try XCTUnwrap(todas[caso.clave], "\(caso.nombre): sin armar").get()
    }

    private static func armarUna(_ caso: Caso) throws -> Armada {
        let piel = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Engines/OrbitalDeltaMotor/Piel")
        let codigo = try SourceCache.text(piel.appendingPathComponent("vidrio.swift"))
            + SourceCache.text(piel.appendingPathComponent("piel-dibujo.swift")) + Self.prueba
        let posturas = FileManager.default.temporaryDirectory.appendingPathComponent("posturas-\(UUID().uuidString).json")
        try Data(Self.posturas.utf8).write(to: posturas)
        defer { try? FileManager.default.removeItem(at: posturas) }
        let swift = Process()
        swift.executableURL = URL(fileURLWithPath: "/usr/bin/xcrun")
        swift.arguments = ["swift", "-", posturas.path, caso.clave, caso.tipo, String(caso.pantalla)]
        let entrada = Pipe(), salida = Pipe()
        swift.standardInput = entrada
        swift.standardOutput = salida
        swift.standardError = FileHandle.nullDevice
        try swift.run()
        entrada.fileHandleForWriting.write(Data(codigo.utf8))
        try entrada.fileHandleForWriting.close()
        let texto = String(decoding: salida.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        swift.waitUntilExit()
        let lineas = texto.split(separator: "\n")
        let pantallas: [(marco: CGRect, tactil: Bool)] = lineas.filter { $0.hasPrefix("PANTALLA ") }.compactMap { linea in
            let p = linea.split(separator: " ")
            let n = p.dropFirst(2).compactMap { Double($0) }
            guard n.count == 4 else { return nil }
            return (CGRect(x: n[0], y: n[1], width: n[2], height: n[3]), p[1] == "tactil")
        }
        let toques: [Toque] = lineas.filter { $0.hasPrefix("TOQUE ") }.compactMap { linea in
            let p = linea.split(separator: " ")
            let n = p.dropFirst(2).compactMap { Double($0) }
            guard n.count == 8 else { return nil }
            return Toque(boton: String(p[1]), marco: CGRect(x: n[0], y: n[1], width: n[2], height: n[3]),
                         toque: CGRect(x: n[4], y: n[5], width: n[6], height: n[7]))
        }
        return (toques, pantallas)
    }

    private static let prueba = #"""

// Prueba: arma una postura con el código del script y escribe cada botón en puntos de la pantalla: marco y área de toque.
let argumentos = CommandLine.arguments
let todas = try! JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: argumentos[1]))) as! [String: Any]
var repPrueba = todas[argumentos[2]] as! [String: Any]
let tipoPrueba = argumentos[3], pantallaPrueba = CGFloat(Double(argumentos[4])!)
consola = String(argumentos[2].prefix(while: { $0 != "-" }))
// La misma cadena que hacer-piel.swift: el DS parado del Duo abierto agranda su pantalla de arriba, y de pie ninguna
// pantalla entra bajo la isla (sexta revisión del 14 dic 2026).
repPrueba = prepararPostura(repPrueba, tipo: tipoPrueba, acostado: false, dsDelDuo: consola == "nds" && tipoPrueba == "inner")
let tamD = repPrueba["mappingSize"] as! [String: Double]
let salidaPrueba = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("piel-\(UUID().uuidString).pdf")
guard let itemsPrueba = dibujar(repPrueba, en: salidaPrueba, apretado: salidaPrueba.appendingPathExtension("p.pdf"), acostado: false, tipo: tipoPrueba) else {
    print("FALLO \(falloDePiel ?? "")"); exit(1)
}
let escala = pantallaPrueba / CGFloat(tamD["width"]!)
let base = repPrueba["extendedEdges"] as? [String: Double] ?? [:]
let pielPrueba = CGRect(x: 0, y: 0, width: tamD["width"]!, height: tamD["height"]!)
let tactilPrueba = itemsPrueba.first { ($0["inputs"] as? [String: String])?["x"] != nil }.flatMap { rect($0["frame"]) }
for pantalla in repPrueba["screens"] as? [[String: Any]] ?? [] {
    guard let f = rect(pantalla["outputFrame"]), f != tactilPrueba else { continue }
    print("PANTALLA arriba " + [f.minX, f.minY, f.width, f.height].map { "\($0 * escala)" }.joined(separator: " "))
}
for item in itemsPrueba {
    guard let f = rect(item["frame"]) else { continue }
    let nombre: String
    if let i = item["inputs"] as? [String] { nombre = i.joined(separator: "+") }
    else if let d = item["inputs"] as? [String: String], d["up"] != nil, d["x"] == nil { nombre = "cruz" }
    else {   // la pantalla táctil
        print("PANTALLA tactil " + [f.minX, f.minY, f.width, f.height].map { "\($0 * escala)" }.joined(separator: " "))
        continue
    }
    let e = item["extendedEdges"] as? [String: Double] ?? base
    let t = CGRect(x: f.minX - (e["left"] ?? 0), y: f.minY - (e["top"] ?? 0), width: f.width + (e["left"] ?? 0) + (e["right"] ?? 0),
                   height: f.height + (e["top"] ?? 0) + (e["bottom"] ?? 0)).intersection(pielPrueba)   // lo de fuera no se toca
    let n = [f.minX, f.minY, f.width, f.height, t.minX, t.minY, t.width, t.height].map { "\($0 * escala)" }
    print("TOQUE \(nombre) " + n.joined(separator: " "))
}
"""#

    /// Las posturas de pie de Delta, tal como vienen (sin dibujos): `items`, `mappingSize`, `extendedEdges` y `screens`.
    private static let posturas = #"""
{"gba-standard":{"items":[{"asset":{"name":"iphone_dpad.pdf"},"inputs":{"up":"up","down":"down","left":"left","right":"right"},"frame":{"x":15,"y":61,"width":128,"height":128},"extendedEdges":{"top":15,"bottom":15,"left":15,"right":15}},{"asset":{"name":"iphone_a.pdf"},"inputs":["a"],"frame":{"x":249,"y":74,"width":56,"height":56},"extendedEdges":{"right":15}},{"asset":{"name":"iphone_b.pdf"},"inputs":["b"],"frame":{"x":180,"y":120,"width":56,"height":56}},{"asset":{"name":"iphone_l.pdf"},"inputs":["l"],"frame":{"x":0,"y":2,"width":108,"height":30}},{"asset":{"name":"iphone_r.pdf"},"inputs":["r"],"frame":{"x":212,"y":2,"width":108,"height":30}},{"asset":{"name":"iphone_start_select.pdf"},"inputs":["start"],"frame":{"x":181,"y":204,"width":17,"height":17},"extendedEdges":{"bottom":13}},{"asset":{"name":"iphone_start_select.pdf"},"inputs":["select"],"frame":{"x":125,"y":204,"width":17,"height":17},"extendedEdges":{"bottom":13}},{"asset":{"name":"iphone_menu.pdf"},"inputs":["menu"],"frame":{"x":17,"y":204,"width":17,"height":17},"extendedEdges":{"left":8,"bottom":13}}],"mappingSize":{"width":320,"height":240},"extendedEdges":{"top":7,"bottom":7,"left":7,"right":7}},"gba-edgeToEdge":{"items":[{"asset":{"name":"iphone_dpad.pdf"},"inputs":{"up":"up","down":"down","left":"left","right":"right"},"frame":{"x":15,"y":61,"width":128,"height":128},"extendedEdges":{"top":15,"bottom":15,"left":15,"right":15}},{"asset":{"name":"iphone_a.pdf"},"inputs":["a"],"frame":{"x":249,"y":74,"width":56,"height":56},"extendedEdges":{"right":15}},{"asset":{"name":"iphone_b.pdf"},"inputs":["b"],"frame":{"x":180,"y":120,"width":56,"height":56}},{"asset":{"name":"iphone_l.pdf"},"inputs":["l"],"frame":{"x":0,"y":2,"width":108,"height":30}},{"asset":{"name":"iphone_r.pdf"},"inputs":["r"],"frame":{"x":212,"y":2,"width":108,"height":30}},{"asset":{"name":"iphone_start_select.pdf"},"inputs":["start"],"frame":{"x":181,"y":215,"width":17,"height":17},"extendedEdges":{"bottom":13}},{"asset":{"name":"iphone_start_select.pdf"},"inputs":["select"],"frame":{"x":125,"y":215,"width":17,"height":17},"extendedEdges":{"bottom":13}},{"asset":{"name":"iphone_menu.pdf"},"inputs":["menu"],"frame":{"x":17,"y":215,"width":17,"height":17},"extendedEdges":{"left":8,"bottom":13}}],"mappingSize":{"width":320,"height":274},"extendedEdges":{"top":7,"bottom":7,"left":7,"right":7}},"gbc-standard":{"items":[{"inputs":{"up":"up","down":"down","left":"left","right":"right"},"frame":{"x":6,"y":56,"width":132,"height":132},"extendedEdges":{"top":15,"bottom":15,"left":15,"right":15}},{"inputs":["a"],"frame":{"x":241,"y":62,"width":64,"height":64},"extendedEdges":{"right":15}},{"inputs":["b"],"frame":{"x":176,"y":121,"width":64,"height":64}},{"inputs":["start"],"frame":{"x":173,"y":211,"width":33,"height":16},"extendedEdges":{"bottom":13}},{"inputs":["select"],"frame":{"x":113,"y":211,"width":33,"height":16},"extendedEdges":{"bottom":13}},{"inputs":["menu"],"frame":{"x":7,"y":211,"width":33,"height":16},"extendedEdges":{"left":7,"bottom":13}}],"mappingSize":{"width":320,"height":240},"extendedEdges":{"top":7,"bottom":7,"left":7,"right":7}},"gbc-edgeToEdge":{"items":[{"inputs":{"up":"up","down":"down","left":"left","right":"right"},"frame":{"x":6,"y":56,"width":132,"height":132},"extendedEdges":{"top":15,"bottom":15,"left":15,"right":15}},{"inputs":["a"],"frame":{"x":241,"y":62,"width":64,"height":64},"extendedEdges":{"right":15}},{"inputs":["b"],"frame":{"x":176,"y":121,"width":64,"height":64}},{"inputs":["start"],"frame":{"x":173,"y":211,"width":33,"height":16},"extendedEdges":{"bottom":13}},{"inputs":["select"],"frame":{"x":113,"y":211,"width":33,"height":16},"extendedEdges":{"bottom":13}},{"inputs":["menu"],"frame":{"x":7,"y":211,"width":33,"height":16},"extendedEdges":{"left":7,"bottom":13}}],"mappingSize":{"width":320,"height":274},"extendedEdges":{"top":7,"bottom":7,"left":7,"right":7}},"nds-outer":{"items":[{"inputs":{"up":"up","down":"down","left":"left","right":"right"},"frame":{"x":24,"y":528,"width":132,"height":132},"extendedEdges":{"top":8,"left":24}},{"inputs":["a"],"frame":{"x":395,"y":570,"width":48,"height":48},"extendedEdges":{"top":4,"bottom":4,"left":0,"right":24}},{"inputs":["b"],"frame":{"x":351,"y":614,"width":48,"height":48},"extendedEdges":{"top":0,"bottom":24,"left":4,"right":4}},{"inputs":["x"],"frame":{"x":351,"y":526,"width":48,"height":48},"extendedEdges":{"top":8,"bottom":0,"left":4,"right":4}},{"inputs":["y"],"frame":{"x":307,"y":570,"width":48,"height":48},"extendedEdges":{"top":4,"bottom":4,"left":20,"right":0}},{"inputs":["l"],"frame":{"x":0,"y":248,"width":100,"height":35},"extendedEdges":{"bottom":0}},{"inputs":["r"],"frame":{"x":367,"y":248,"width":100,"height":35},"extendedEdges":{"bottom":0}},{"inputs":["start"],"frame":{"x":205,"y":585,"width":18,"height":18},"extendedEdges":{"top":10,"bottom":10,"right":50}},{"inputs":["select"],"frame":{"x":205,"y":622,"width":18,"height":18},"extendedEdges":{"top":10,"bottom":40,"right":50}},{"inputs":["menu"],"frame":{"x":205,"y":548,"width":18,"height":18},"extendedEdges":{"top":25,"bottom":10,"right":50}},{"inputs":{"x":"touchScreenX","y":"touchScreenY"},"frame":{"x":79,"y":283,"width":308,"height":231},"extendedEdges":{"top":0,"bottom":0,"left":0,"right":0}}],"mappingSize":{"width":466,"height":678},"extendedEdges":{"top":20,"bottom":20,"left":20,"right":20},"screens":[{"outputFrame":{"x":79,"y":17,"width":308,"height":231}},{"outputFrame":{"x":79,"y":283,"width":308,"height":231}}]},"nds-inner":{"items":[{"inputs":{"up":"up","down":"down","left":"left","right":"right"},"frame":{"x":19,"y":600,"width":132,"height":132}},{"inputs":["a"],"frame":{"x":603,"y":642,"width":48,"height":48},"extendedEdges":{"top":5,"bottom":5,"left":0}},{"inputs":["b"],"frame":{"x":559,"y":686,"width":48,"height":48},"extendedEdges":{"top":0,"left":5,"right":5}},{"inputs":["x"],"frame":{"x":559,"y":598,"width":48,"height":48},"extendedEdges":{"bottom":0,"left":5,"right":5}},{"inputs":["y"],"frame":{"x":515,"y":642,"width":48,"height":48},"extendedEdges":{"top":5,"bottom":5,"left":15,"right":0}},{"inputs":["l"],"frame":{"x":0,"y":477,"width":127,"height":46}},{"inputs":["r"],"frame":{"x":542,"y":477,"width":127,"height":46}},{"inputs":["start"],"frame":{"x":518,"y":784,"width":18,"height":18},"extendedEdges":{"bottom":8,"right":80}},{"inputs":["select"],"frame":{"x":518,"y":821,"width":18,"height":18},"extendedEdges":{"top":8,"right":80}},{"inputs":["menu"],"frame":{"x":132,"y":821,"width":18,"height":18},"extendedEdges":{"left":80}},{"inputs":{"x":"touchScreenX","y":"touchScreenY"},"frame":{"x":174,"y":605,"width":321,"height":240},"extendedEdges":{"top":0,"bottom":0,"left":0,"right":0}}],"mappingSize":{"width":669,"height":951},"extendedEdges":{"top":20,"bottom":20,"left":20,"right":20},"screens":[{"outputFrame":{"x":174,"y":120,"width":321,"height":240}},{"outputFrame":{"x":174,"y":605,"width":321,"height":240}}]},"nds-edgeToEdge":{"items":[{"inputs":{"up":"up","down":"down","left":"left","right":"right"},"frame":{"x":18,"y":650,"width":165,"height":165},"extendedEdges":{"top":15,"bottom":15,"left":18,"right":10}},{"inputs":["a"],"frame":{"x":336,"y":703,"width":60,"height":60},"extendedEdges":{"top":0,"bottom":0,"left":0,"right":18}},{"inputs":["b"],"frame":{"x":280,"y":759,"width":60,"height":60},"extendedEdges":{"top":0,"left":0,"right":0}},{"inputs":["l"],"frame":{"x":29,"y":590,"width":136,"height":35},"extendedEdges":{"top":0,"left":29}},{"inputs":["r"],"frame":{"x":249,"y":590,"width":136,"height":35},"extendedEdges":{"top":0,"right":29}},{"inputs":["start"],"frame":{"x":174,"y":844,"width":20,"height":20},"extendedEdges":{"bottom":32,"left":15,"right":75}},{"inputs":["select"],"frame":{"x":369,"y":844,"width":20,"height":20},"extendedEdges":{"bottom":32,"left":75,"right":25}},{"inputs":["menu"],"frame":{"x":25,"y":844,"width":20,"height":20},"extendedEdges":{"bottom":32,"left":25,"right":75}},{"inputs":["y"],"frame":{"x":224,"y":703,"width":60,"height":60},"extendedEdges":{"top":0,"bottom":0,"right":0}},{"inputs":["x"],"frame":{"x":280,"y":647,"width":60,"height":60},"extendedEdges":{"bottom":0,"left":0,"right":0}},{"inputs":{"x":"touchScreenX","y":"touchScreenY"},"frame":{"x":30,"y":324,"width":354,"height":265},"extendedEdges":{"top":0,"bottom":0,"left":0,"right":0}}],"mappingSize":{"width":414,"height":896},"extendedEdges":{"top":7,"bottom":7,"left":7,"right":7},"screens":[{"outputFrame":{"x":30,"y":43,"width":354,"height":265}},{"outputFrame":{"x":30,"y":324,"width":354,"height":265}}]}}
"""#
}

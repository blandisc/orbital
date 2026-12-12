import CoreGraphics
import Foundation

/// JC2-A (Fernando, 10 dic 2026: «Acomodar botones»): mover y agrandar los botones de la piel de un juego que se juega
/// dentro de Orbital. Lee una piel (`.deltaskin`, un zip), cambia el lugar de los botones de una postura y la vuelve a
/// dibujar con el mismo vidrio de siempre (`vidrio.swift` y `piel-dibujo.swift`, los del script de la Mac), así el dibujo
/// y el toque nunca se separan.
public enum PielAcomodada {
    /// Un botón que se puede acomodar, en puntos de la piel (`mappingSize`).
    public struct Boton: Identifiable, Equatable, Sendable {
        public let id: Int          // su lugar en `items`
        public let nombre: String   // «A», «B», «Cruz», «L»…
        public var marco: CGRect
    }

    /// Una postura de la piel (`edgeToEdge`/`portrait`, por ejemplo).
    public struct Postura: Equatable, Sendable {
        public let pantalla: String
        public let orientacion: String
        public let tamano: CGSize
        public var botones: [Boton]
        /// Donde se ve el juego (no se puede tapar).
        public let juego: [CGRect]
        /// El botón «Orbital» (abre la pausa): se ve en el editor pero no se mueve, y nada puede pisarlo.
        public var fijo: CGRect?
    }

    public enum Falla: Error, Equatable { case noEsPiel, sinPostura, noCabe(String), encima(String), fuera(String), sobreJuego(String) }

    /// ¿Dónde puede quedar este botón? Dentro de la piel, sin pisar otro botón ni el juego. nil: ahí está bien.
    public static func problema(_ postura: Postura) -> Falla? {
        let piel = CGRect(origin: .zero, size: postura.tamano)
        for (n, b) in postura.botones.enumerated() {
            if !piel.contains(b.marco.integral.insetBy(dx: 0.5, dy: 0.5)) { return .fuera(b.nombre) }
            if postura.juego.contains(where: { $0.intersects(b.marco) }), postura.orientacion == "portrait" { return .sobreJuego(b.nombre) }
            if let fijo = postura.fijo, fijo.insetBy(dx: -8, dy: -8).intersects(b.marco) { return .encima("\(b.nombre) y Orbital") }
            if let otro = postura.botones[(n + 1)...].first(where: { seEnciman($0, b) }) { return .encima("\(b.nombre) y \(otro.nombre)") }
        }
        return nil
    }

    /// Los botones redondos (A, B, X, Y, Start, Select) se comparan como círculos: en la piel del DS, A y B vienen en rombo y
    /// sus cuadros se tocan aunque los círculos no (11 dic 2026: el editor no dejaba guardar nada en DS).
    static func seEnciman(_ a: Boton, _ b: Boton) -> Bool {
        func redondo(_ x: Boton) -> Bool { !["Cruz", "L", "R"].contains(x.nombre) && abs(x.marco.width - x.marco.height) < 2 }
        guard redondo(a), redondo(b) else { return a.marco.intersects(b.marco) }
        let d = hypot(a.marco.midX - b.marco.midX, a.marco.midY - b.marco.midY)
        return d < (a.marco.width + b.marco.width) / 2
    }

    // MARK: Leer

    public static func info(de piel: URL) throws -> [String: Any] {
        let archivos = try Zip.leer(Data(contentsOf: piel))
        guard let datos = archivos["info.json"], let info = try JSONSerialization.jsonObject(with: datos) as? [String: Any] else { throw Falla.noEsPiel }
        return info
    }

    static func representacion(_ info: [String: Any], _ pantalla: String, _ orientacion: String) -> [String: Any]? {
        ((info["representations"] as? [String: Any])?["iphone"] as? [String: Any])
            .flatMap { $0[pantalla] as? [String: Any] }.flatMap { $0[orientacion] as? [String: Any] }
    }

    /// Los botones que se acomodan: la cruz, A, B, X, Y, L, R, Start y Select. El botón «Orbital» (el menú) no: lo acomoda
    /// la piel sola para que nunca tape el juego. Los atajos invisibles y la pantalla táctil del DS, tampoco.
    public static func postura(_ info: [String: Any], pantalla: String, orientacion: String) throws -> Postura {
        guard let rep = representacion(info, pantalla, orientacion), let tamD = rep["mappingSize"] as? [String: Double] else { throw Falla.sinPostura }
        let tam = CGSize(width: tamD["width"] ?? 0, height: tamD["height"] ?? 0)
        let items = rep["items"] as? [[String: Any]] ?? []
        var botones: [Boton] = []
        for (n, item) in items.enumerated() {
            guard let r = rect(item["frame"]) else { continue }
            if let d = item["inputs"] as? [String: String], d["up"] != nil { botones.append(Boton(id: n, nombre: "Cruz", marco: r)) }
            else if let i = item["inputs"] as? [String], i.count == 1, let nombre = nombres[i[0]] { botones.append(Boton(id: n, nombre: nombre, marco: r)) }
        }
        let pantallas = (rep["screens"] as? [[String: Any]] ?? []).compactMap { rect($0["outputFrame"]) }
        consola = consolaDe(info)
        let juego = pantallas + pantallaDelJuego(rep, tam: tam, acostado: orientacion == "landscape")
        let menu = items.first { ($0["inputs"] as? [String]) == ["menu"] }.flatMap { rect($0["frame"]) }
        return Postura(pantalla: pantalla, orientacion: orientacion, tamano: tam, botones: botones, juego: juego, fijo: menu)
    }

    static func consolaDe(_ info: [String: Any]) -> String {
        let tipo = (info["gameTypeIdentifier"] as? String ?? "").lowercased()
        if tipo.hasSuffix(".ds") || tipo.contains("nds") { return "nds" }   // Delta dice «game.ds»
        if tipo.contains("gbc") || tipo.hasSuffix(".gb") { return "gbc" }
        return "gba"
    }

    // MARK: Escribir

    /// Arma la piel nueva: la de `origen` con los botones de `postura` donde quedaron, esa postura redibujada y lo demás
    /// igual. Lanza `noCabe` si un botón taparía al botón «Orbital» o quedaría más grande que su toque.
    /// `dibujo`: la piel estándar del motor de la que salió la de Orbital. Se dibuja desde ella, como el script de la Mac:
    /// redibujar una piel ya armada la arma dos veces (el botón Orbital ya crecido choca con Start en el DS).
    public static func guardar(origen: URL, dibujo: URL? = nil, postura: Postura, en salida: URL, nombre: String, identificador: String) throws {
        if let falla = problema(postura) { throw falla }
        var archivos = try Zip.leer(Data(contentsOf: origen))
        guard let datos = archivos["info.json"], var info = try JSONSerialization.jsonObject(with: datos) as? [String: Any],
              var reps = info["representations"] as? [String: Any], var iphone = reps["iphone"] as? [String: Any],
              var pantalla = iphone[postura.pantalla] as? [String: Any], var rep = pantalla[postura.orientacion] as? [String: Any]
        else { throw Falla.sinPostura }
        if let dibujo, let base = representacion(try PielAcomodada.info(de: dibujo), postura.pantalla, postura.orientacion),
           (base["items"] as? [[String: Any]])?.count == (rep["items"] as? [[String: Any]])?.count {
            rep = sinIsla(base, tipo: postura.pantalla, acostado: postura.orientacion == "landscape")
        }
        var items = rep["items"] as? [[String: Any]] ?? []
        for b in postura.botones where items.indices.contains(b.id) && rect(items[b.id]["frame"])?.integral != b.marco.integral {   // los que no moviste, ni un pelo
            items[b.id]["frame"] = dict(b.marco.integral)
            items[b.id]["extendedEdges"] = nil   // solo el que se movió: su toque vuelve a crecer desde el lugar nuevo
        }
        rep["items"] = items
        consola = consolaDe(info)
        falloDePiel = nil
        let trabajo = FileManager.default.temporaryDirectory.appendingPathComponent("piel-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: trabajo, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: trabajo) }
        let archivo = "\(postura.pantalla)_\(postura.orientacion).pdf", apretado = archivo.replacingOccurrences(of: ".pdf", with: "_pressed.pdf")
        guard let nuevos = dibujar(rep, en: trabajo.appendingPathComponent(archivo), apretado: trabajo.appendingPathComponent(apretado),
                                   acostado: postura.orientacion == "landscape", tipo: postura.pantalla)
        else { throw Falla.noCabe(falloDePiel ?? "") }
        rep["items"] = nuevos
        rep["assets"] = ["resizable": archivo]
        pantalla[postura.orientacion] = rep
        iphone[postura.pantalla] = pantalla
        reps["iphone"] = iphone
        info["representations"] = reps
        info["name"] = nombre
        info["identifier"] = identificador
        archivos["info.json"] = try JSONSerialization.data(withJSONObject: info, options: [.prettyPrinted, .sortedKeys])
        archivos[archivo] = try Data(contentsOf: trabajo.appendingPathComponent(archivo))
        archivos[apretado] = try Data(contentsOf: trabajo.appendingPathComponent(apretado))
        let temporal = salida.deletingLastPathComponent().appendingPathComponent(".\(UUID().uuidString).tmp")
        try Zip.escribir(archivos).write(to: temporal, options: .atomic)
        // Nunca a medias: se reemplaza de una vez (regla del repo).
        if FileManager.default.fileExists(atPath: salida.path) { _ = try FileManager.default.replaceItemAt(salida, withItemAt: temporal) }
        else { try FileManager.default.moveItem(at: temporal, to: salida) }
    }
}

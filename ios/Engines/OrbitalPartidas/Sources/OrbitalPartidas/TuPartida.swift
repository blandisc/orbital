import Foundation
import ImageIO
#if canImport(UIKit)
import UIKit
#endif

/// Fase 6, «Tu partida te sigue» (1 dic 2026): la foto de dónde te quedaste. Cada app de consola la toma al salir del juego
/// (con «Volver a Orbital» o al pasar a segundo plano) y la deja en la carpeta compartida, `Fotos/<partida>.jpg`, con su
/// fecha. Orbital la enseña en la ficha y, si jugaste en los dos lados, junto a la de la TV para que elijas.
public struct FotoDePartida: Codable, Equatable, Sendable {
    /// Cuándo se tomó (la hora en que dejaste de jugar en el iPhone).
    public let fecha: Double
    /// La app que la tomó (`GameEngine.id`).
    public let motor: String
    /// El juego que se veía (`PhoneGame.id`) cuando una partida la comparten varios juegos (el disco de Xbox): Orbital solo la
    /// enseña en la ficha de ese juego. nil: la partida es de un solo juego.
    public let juego: String?

    public init(fecha: Date = Date(), motor: String, juego: String? = nil) {
        self.fecha = fecha.timeIntervalSince1970; self.motor = motor; self.juego = juego
    }

    /// Esta foto es de `juego` (o de cualquiera, si la partida es de un solo juego).
    public func es(de juego: String) -> Bool { self.juego == nil || self.juego == juego }

    public var tomada: Date { Date(timeIntervalSince1970: fecha) }

    /// El ancho más grande que se guarda: la ficha la enseña a lo ancho del iPhone, no hace falta más.
    public static let ancho = 720

    static func carpeta(raiz: URL?) -> URL? { raiz?.deletingLastPathComponent().appendingPathComponent("Fotos", isDirectory: true) }

    /// Donde Orbital la lee (nil sin la carpeta compartida).
    public static func imagen(partida: String, raiz: URL? = CarpetaCompartida.juegos) -> URL? {
        carpeta(raiz: raiz)?.appendingPathComponent("\(partida).jpg")
    }

    /// La app de consola: guarda la foto de esta partida (reemplaza la anterior). La imagen se achica y va en JPEG.
    @discardableResult
    public static func guardar(_ imagen: CGImage, partida: String, motor: String, juego: String? = nil, fecha: Date = Date(),
                               raiz: URL? = CarpetaCompartida.juegos) -> Bool {
        guard let datos = jpeg(imagen), let carpeta = carpeta(raiz: raiz) else { return false }
        do {
            try FileManager.default.createDirectory(at: carpeta, withIntermediateDirectories: true)
            try datos.write(to: carpeta.appendingPathComponent("\(partida).jpg"), options: .atomic)
            try JSONEncoder().encode(FotoDePartida(fecha: fecha, motor: motor, juego: juego))
                .write(to: carpeta.appendingPathComponent("\(partida).json"), options: .atomic)
            return true
        } catch { return false }
    }

    /// Orbital: lo que se sabe de la foto de esta partida; nil si nunca se tomó (una app de antes o nunca jugaste aquí).
    public static func leer(partida: String, raiz: URL? = CarpetaCompartida.juegos) -> FotoDePartida? {
        guard let carpeta = carpeta(raiz: raiz),
              FileManager.default.fileExists(atPath: carpeta.appendingPathComponent("\(partida).jpg").path),
              let datos = try? Data(contentsOf: carpeta.appendingPathComponent("\(partida).json")) else { return nil }
        return try? JSONDecoder().decode(FotoDePartida.self, from: datos)
    }

    /// Una imagen negra (la pantalla de Metal que no se dejó copiar) no sirve de foto: mejor ninguna.
    static func jpeg(_ imagen: CGImage) -> Data? {
        let escala = min(1, Double(ancho) / Double(max(1, imagen.width)))
        let w = max(1, Int(Double(imagen.width) * escala)), h = max(1, Int(Double(imagen.height) * escala))
        guard let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
        else { return nil }
        ctx.interpolationQuality = .high
        ctx.draw(imagen, in: CGRect(x: 0, y: 0, width: w, height: h))
        guard let chica = ctx.makeImage(), !casiNegra(ctx) else { return nil }
        let datos = NSMutableData()
        guard let destino = CGImageDestinationCreateWithData(datos, "public.jpeg" as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(destino, chica, [kCGImageDestinationLossyCompressionQuality: 0.75] as CFDictionary)
        return CGImageDestinationFinalize(destino) ? datos as Data : nil
    }

    static func casiNegra(_ ctx: CGContext) -> Bool {
        guard let base = ctx.data else { return true }
        let bytes = base.assumingMemoryBound(to: UInt8.self)
        let total = ctx.bytesPerRow * ctx.height
        var claros = 0
        for i in stride(from: 0, to: total, by: 4 * 97) where Int(bytes[i]) + Int(bytes[i + 1]) + Int(bytes[i + 2]) > 30 {
            claros += 1
            if claros > 8 { return false }
        }
        return true
    }

    #if canImport(UIKit)
    /// Para la app de consola: la foto de lo que se ve (la vista del juego). Con Metal, `drawHierarchy` a veces da negro:
    /// entonces no se guarda (mejor ninguna que una negra) y la app puede pasar su propio cuadro con `guardar`.
    @MainActor @discardableResult
    public static func tomar(de vista: UIView, partida: String, motor: String, juego: String? = nil) -> Bool {
        guard vista.bounds.width > 0, vista.bounds.height > 0 else { return false }
        let formato = UIGraphicsImageRendererFormat()
        formato.scale = min(2, vista.window?.screen.scale ?? 2)
        let imagen = UIGraphicsImageRenderer(bounds: vista.bounds, format: formato).image { _ in
            vista.drawHierarchy(in: vista.bounds, afterScreenUpdates: false)
        }
        guard let cg = imagen.cgImage else { return false }
        return guardar(cg, partida: partida, motor: motor, juego: juego)
    }
    #endif
}

/// Fase 6: si jugaste en la TV y en el iPhone sin juntarlas, eliges en Orbital (con las dos fotos) y la app de consola
/// lo hace al abrir: trae la de la TV o manda la suya. La que no elegiste se guarda aparte (en la TV, las últimas 10 en
/// `partidas`; aquí, en `Library/OrbitalPartidas` de la app). La elección vale solo para esas dos versiones exactas: si
/// cualquiera cambió después, se vuelve a preguntar.
public struct Eleccion: Codable, Equatable, Sendable {
    public enum Cual: String, Codable, Sendable { case tv, aqui }
    public let cual: Cual
    /// Las huellas de las dos que viste al elegir.
    public let aqui: String
    public let tv: String
    public let fecha: Double

    public init(cual: Cual, aqui: String, tv: String, fecha: Date = Date()) {
        self.cual = cual; self.aqui = aqui; self.tv = tv; self.fecha = fecha.timeIntervalSince1970
    }

    static func lugar(_ partida: String, raiz: URL?) -> URL? {
        // La demostración de Orbital no escribe en la carpeta que comparten iCube y Delta: usa una temporal (ronda 4).
        let raiz = TVLink.soloEnMemoria ? raiz.map { _ in TVLink.carpetaDeLaDemo } : raiz
        return raiz?.deletingLastPathComponent().appendingPathComponent("Elecciones", isDirectory: true).appendingPathComponent("\(partida).json")
    }

    /// Orbital: deja lo que elegiste, antes de abrir la app.
    public static func dejar(_ eleccion: Eleccion, partida: String, raiz: URL? = CarpetaCompartida.juegos) throws {
        guard let url = lugar(partida, raiz: raiz) else { throw CocoaError(.fileNoSuchFile) }
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(eleccion).write(to: url, options: .atomic)
    }

    /// Cuánto vale lo que elegiste en Orbital aunque la de aquí haya cambiado un poco: lo que tarda en abrir la app.
    public static let vigencia: TimeInterval = 10 * 60

    /// Lo elegido para esas dos versiones (sin borrarlo: se borra al cumplirlo con `cumplida`). nil si no hay o es de otras.
    ///
    /// La de la TV tiene que ser la misma que viste. La de aquí puede ser otra solo al abrir (`alAbrir`) y si elegiste hace
    /// poco (`vigencia`): Orbital la conoce por lo último que dejó la app, y algunas la cambian después de avisar (DukeX
    /// escribe el disco de la Xbox al encender). Antes eso hacía que la app volviera a preguntar lo que ya elegiste en Orbital
    /// (Fer, 13 dic 2026: «pregunta dos veces qué partida quieres, si la del teléfono o la de la tele»). Al salir, solo la
    /// exacta: si elegiste la de la TV, no llegó a tiempo y jugaste aquí, lo jugado no se pisa (se vuelve a preguntar).
    public static func para(partida: String, aqui: String, tv: String, alAbrir: Bool = false,
                            raiz: URL? = CarpetaCompartida.juegos, ahora: Date = Date()) -> Eleccion? {
        guard let url = lugar(partida, raiz: raiz), let datos = try? Data(contentsOf: url),
              let eleccion = try? JSONDecoder().decode(Eleccion.self, from: datos) else { return nil }
        guard eleccion.vale(aqui: aqui, tv: tv, flexible: alAbrir, ahora: ahora) else {
            try? FileManager.default.removeItem(at: url)   // de otras versiones: ya no dice nada
            return nil
        }
        return eleccion
    }

    /// Si vale para esas dos versiones. `flexible`: la de aquí puede haber cambiado un poco desde que elegiste (recién
    /// elegido, al abrir). Lo mismo para Orbital (`GameSaves.chosen`) y para la app de consola.
    public func vale(aqui: String, tv: String, flexible: Bool, ahora: Date = Date()) -> Bool {
        guard self.tv == tv else { return false }
        if self.aqui == aqui { return true }
        return flexible && abs(ahora.timeIntervalSince1970 - fecha) <= Self.vigencia
    }

    /// La app abrió pero la de la TV no llegó a tiempo: la elección sigue, pero ya solo para la de aquí de ahora. Si juegas
    /// con ella, cambia y se vuelve a preguntar (antes, al abrir otra vez antes de 10 min, la de la TV pisaba lo jugado).
    static func soloExacta(_ eleccion: Eleccion, aqui: String, partida: String, raiz: URL?) {
        try? dejar(Eleccion(cual: eleccion.cual, aqui: aqui, tv: eleccion.tv, fecha: .distantPast), partida: partida, raiz: raiz)
    }

    /// Al abrir y al salir (revisión del 14 dic 2026): la elección queda atada a la partida de aquí de ahora. Si ya no vale
    /// (al salir, cualquier cambio aquí; al abrir, uno que no cabe en `vigencia`) se borra; si vale pero la de aquí cambió un
    /// poco (al abrir), pasa a exacta con la de ahora, así la flexibilidad se usa una sola vez y nunca tapa lo que juegues.
    static func fijar(partida: String, aqui: String, alAbrir: Bool, raiz: URL?, ahora: Date = Date()) {
        guard let eleccion = pendiente(partida: partida, raiz: raiz) else { return }
        if !eleccion.vale(aqui: aqui, tv: eleccion.tv, flexible: alAbrir, ahora: ahora) {
            cumplida(partida: partida, raiz: raiz)
        } else if eleccion.aqui != aqui {
            soloExacta(eleccion, aqui: aqui, partida: partida, raiz: raiz)
        }
    }

    public static func cumplida(partida: String, raiz: URL? = CarpetaCompartida.juegos) {
        if let url = lugar(partida, raiz: raiz) { try? FileManager.default.removeItem(at: url) }
    }

    /// Orbital: hay una elección esperando a que la app la cumpla.
    public static func pendiente(partida: String, raiz: URL? = CarpetaCompartida.juegos) -> Eleccion? {
        guard let url = lugar(partida, raiz: raiz), let datos = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(Eleccion.self, from: datos)
    }
}

/// Fase 6: lo que Orbital sabe de una partida para decir si están juntas o si hay que elegir, sin abrir la app.
public enum PartidaJunta: Equatable, Sendable {
    /// Igual aquí y en la TV.
    case juntas
    /// Solo cambió aquí: la app la manda la próxima vez que pueda.
    case porMandar
    /// Solo cambió en la TV: la app la trae al abrir.
    case porTraer
    /// Cambiaron las dos desde la última vez que estuvieron juntas: hay que elegir.
    case elegir
    /// No hay con qué comparar (nunca se jugó aquí o la TV no tiene).
    case sinDatos

    /// `aqui`/`acordada`: lo que dejó la app (`PartidaEstado`); `tv`: la huella que da la TV ahora.
    public static func de(aqui: String, acordada: String, tv: String) -> PartidaJunta {
        if aqui.isEmpty || tv.isEmpty { return aqui == tv ? .sinDatos : (aqui.isEmpty ? .porTraer : .porMandar) }
        switch PartidaPaso.decidir(aqui: aqui, tv: tv, acordada: acordada.isEmpty ? nil : acordada) {
        case .nada: return .juntas
        case .mandar: return .porMandar
        case .traer: return .porTraer
        case .preguntar: return .elegir
        }
    }
}

/// «Traer una partida de otra app» (14 dic 2026): pone aquí una partida que llegó de fuera (Delta de la App Store, Archivos)
/// y la sube a la TV, sin que se pierda ninguna de las de antes.
public enum PartidaImportada: Equatable, Sendable {
    /// Quedó aquí y en la TV (la de la TV y la de aquí de antes quedan entre sus anteriores).
    case enLaTV
    /// Quedó aquí; la TV no contestó o no la tomó: sube sola la próxima vez que se junte.
    case soloAqui
}

extension OrbitalPartidas {
    /// Regla: una partida de fuera nunca borra otra. La de aquí de antes se respalda en el iPhone y, si era distinta de la de
    /// la TV, sube primero a la TV (así queda en «Regresar a una anterior»); luego sube la nueva con `forzar`, que la acuerda
    /// (lo que juegues después se junta solo). `respaldos`: dónde va la copia de aquí (las pruebas usan otra carpeta).
    @MainActor
    public static func importar(_ datos: Data, en partida: Partida, fecha: Date?,
                                tv: PartidasTV? = TVLink.load().map { PartidasTV(link: $0) },
                                defaults: UserDefaults = .standard, respaldos: URL? = nil,
                                informa: Bool = true) async throws -> PartidaImportada {
        guard let nombre = partida.folders.first?.tv else { throw CocoaError(.fileNoSuchFile) }
        let antes = (try? partida.read()) ?? [:]
        let antesFecha = Self.fecha(partida)
        respaldar(partida, antes, raiz: respaldos)
        try partida.write([nombre: datos])
        partida.fechar(fecha ?? Date())
        guard let tv else { return .soloAqui }
        let sync = OrbitalPartidas([partida], defaults: defaults)
        sync.informa = informa
        sync.raizCompartida = informa ? raizPorOmision : nil
        defer { sync.detener() }
        let remota = try? await tv.info(partida.id)
        let nueva = PartidaHash.of([nombre: datos]), deAntes = PartidaHash.of(antes)
        // La de aquí de antes, a la TV primero, si la TV no la tiene ya y no es la misma que llega (la TV guarda la suya entre
        // las anteriores al recibirla). Aunque la TV ya tenga la que llega: si no, la de antes se perdía (ronda 3, 14 dic 2026).
        // Una en blanco no (es justo Kirby: no hay nada que cuidar y subirla la pondría como la de ahora un momento).
        if !antes.isEmpty, !PartidaHash.enBlanco(antes), let remota, remota.hash != deAntes, deAntes != nueva {
            _ = try? await tv.subir(partida.id, antes, base: nil, force: true, jugada: antesFecha)
        } else if let remota, remota.hash == nueva {
            // La TV ya tiene esta misma y no hay otra que cuidar: nada que subir (antes la volvía a mandar y quedaba repetida
            // entre las anteriores). Se acuerda como si se hubiera mandado.
            sync.yaEsLaDeLaTV(partida, remota)
            return .enLaTV
        }
        return await sync.forzar(partida, .aqui, tv: tv) ? .enLaTV : .soloAqui
    }
}

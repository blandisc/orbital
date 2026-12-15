import Foundation

/// Fase 2 (1 dic 2026): «Jugar» en un toque. Orbital deja el pedido en el buzón de la carpeta compartida y solo despierta a
/// la app de consola con su dirección propia (`orbital-<motor>://jugar`, que no choca con la app original si también la
/// tienes). La dirección no lleva nada: lo que hay que abrir viene del buzón, que solo Orbital y las apps de consola pueden
/// escribir. Así ninguna página web puede pedirle a una app «abre esto» o «borra aquello».
public struct PedidoDeJuego: Codable, Equatable, Sendable {
    /// El id del iPhone (`PhoneGame.id`).
    public let juego: String
    /// Lo que la app necesita para abrirlo directo: el id del disco (GameCube), el Title ID (Xbox, Switch). nil: abre su lista.
    public let abrir: String?
    public let nombre: String
    public let fecha: Double
    /// El lugar de su partida en la TV (`gc-gpie01`, `pikmin`…), el `partida` de la fila de la TV. La app junta ese y no uno
    /// fijo, así un juego nuevo funciona solo. nil: un Orbital de antes o un juego sin partida.
    public let partida: String?
    /// CL-C (15 dic 2026): el color del juego para el vidrio de la pausa (`PausaOrbital`), ya resuelto en Orbital con la cuenta
    /// de las hojas del reproductor (`PlayerSheetTint`, que cuida que se lea): rojo, verde, azul y opacidad, de 0 a 1. nil: un
    /// Orbital de antes o un arte casi gris (el vidrio de siempre).
    public let tinte: [Double]?

    public init(juego: String, abrir: String?, nombre: String, fecha: Date = Date(), partida: String? = nil, tinte: [Double]? = nil) {
        self.juego = juego; self.abrir = abrir; self.nombre = nombre; self.fecha = fecha.timeIntervalSince1970
        self.partida = partida; self.tinte = tinte?.count == 4 ? tinte : nil
    }

    /// El mismo pedido, fechado `fecha`: cada vez que se deja en el buzón es un pedido de ahora (revisión del 14 dic 2026:
    /// el reintento y la reapertura del modo rápido volvían a dejar el de «Jugar», y pasados 120 s la app lo tiraba por viejo).
    public func fechado(_ fecha: Date) -> PedidoDeJuego {
        PedidoDeJuego(juego: juego, abrir: abrir, nombre: nombre, fecha: fecha, partida: partida, tinte: tinte)
    }
}

/// Lo que Orbital le pide a la app de consola además de abrir un juego (15 dic 2026). Va en el buzón, como el pedido: la
/// dirección solo despierta a la app.
public enum OrdenDeJuego: String, Codable, Sendable {
    /// «Terminar y volver» en la pausa que abre Orbital: la app cierra el juego (el disco se guarda y va a la TV) y regresa.
    case terminar
    /// La app solo se presenta (deja su `MotorInfo`) y regresa: la primera vez, para que Orbital sepa que ya está instalada.
    case presentarse
}

public enum Buzon {
    /// Un pedido viejo no abre nada: si la app tardó más que esto en despertar, el pedido ya no es de ahora.
    public static let vigencia: TimeInterval = 120

    static func lugar(_ motor: String, raiz: URL?) -> URL? {
        raiz?.deletingLastPathComponent().appendingPathComponent("Buzon", isDirectory: true).appendingPathComponent("\(motor).json")
    }

    /// Orbital: deja el pedido (reemplaza el anterior) antes de abrir `orbital-<motor>://jugar`. Siempre con la hora de
    /// `ahora`: el mismo pedido dejado otra vez (reintento, reapertura del modo rápido) vale otros 120 s.
    public static func dejar(_ pedido: PedidoDeJuego, motor: String, raiz: URL? = CarpetaCompartida.juegos,
                             ahora: Date = Date()) throws {
        guard let url = lugar(motor, raiz: raiz) else { throw CocoaError(.fileNoSuchFile) }
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(pedido.fechado(ahora)).write(to: url, options: .atomic)
        // Lo más nuevo manda (revisión del 15 dic 2026): una orden que quedó de antes («Terminar y volver») ya no le gana a
        // este juego.
        borrarOrden(motor: motor, raiz: raiz)
    }

    /// La app de consola: el juego que tiene abierto ahora (el id del iPhone, `PedidoDeJuego.juego`). Va en
    /// `orbital-ios://pausa?juego=…`, así Orbital abre la pausa de este juego y no la de otro que recuerde. nil: ninguno
    /// (o la app no lo dice: Orbital usa lo que recuerda).
    public static var enCurso: String? { cerrojo.lock(); defer { cerrojo.unlock() }; return _enCurso }

    /// La app de consola lo llama donde de verdad arranca el juego del pedido (no al tomarlo: tomarlo no es abrirlo, y el
    /// juego puede no arrancar), y con nil al cerrarlo. Cuarta revisión del 14 dic 2026.
    public static func jugando(_ juego: String?) {
        cerrojo.lock(); _enCurso = juego; if juego == nil { _tinte = nil }; cerrojo.unlock()   // al cerrarlo, su color se va con él
    }
    private static let cerrojo = NSLock()
    nonisolated(unsafe) private static var _enCurso: String?

    /// La app de consola: toma el pedido (lo borra para que no se abra dos veces). nil si no hay o es viejo.
    public static func tomar(motor: String, raiz: URL? = CarpetaCompartida.juegos, ahora: Date = Date()) -> PedidoDeJuego? {
        let pedido = leer(motor: motor, raiz: raiz, ahora: ahora)
        // Sin pedido, el color de antes no se queda (sería el de otro juego).
        cerrojo.lock(); _tinte = pedido.flatMap { p in p.tinte.map { (p.juego, $0) } }; cerrojo.unlock()
        return pedido
    }

    private static func leer(motor: String, raiz: URL?, ahora: Date) -> PedidoDeJuego? {
        guard let url = lugar(motor, raiz: raiz), let datos = try? Data(contentsOf: url) else { return nil }
        try? FileManager.default.removeItem(at: url)
        guard let pedido = try? JSONDecoder().decode(PedidoDeJuego.self, from: datos),
              abs(ahora.timeIntervalSince1970 - pedido.fecha) <= vigencia else { return nil }
        return pedido
    }

    /// Cerraste el telón mientras Orbital preparaba el modo rápido (15 dic 2026): el pedido se quita, así la app que el motor
    /// abra de todos modos no arranca un juego que ya no quieres (y regresa sola a Orbital).
    public static func quitar(motor: String, raiz: URL? = CarpetaCompartida.juegos) {
        guard let url = lugar(motor, raiz: raiz) else { return }
        try? FileManager.default.removeItem(at: url)
        borrarOrden(motor: motor, raiz: raiz)
    }

    private static func borrarOrden(motor: String, raiz: URL?) {
        guard let url = lugarDeOrden(motor, raiz: raiz) else { return }
        try? FileManager.default.removeItem(at: url)
    }

    static func lugarDeOrden(_ motor: String, raiz: URL?) -> URL? {
        raiz?.deletingLastPathComponent().appendingPathComponent("Buzon", isDirectory: true).appendingPathComponent("\(motor).orden.json")
    }

    private struct OrdenFechada: Codable { let orden: OrdenDeJuego; let fecha: Double }

    /// Orbital: deja una orden para la app de consola (reemplaza la anterior) antes de despertarla con `orbital-<motor>://jugar`.
    public static func ordenar(_ orden: OrdenDeJuego, motor: String, raiz: URL? = CarpetaCompartida.juegos, ahora: Date = Date()) throws {
        guard let url = lugarDeOrden(motor, raiz: raiz) else { throw CocoaError(.fileNoSuchFile) }
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(OrdenFechada(orden: orden, fecha: ahora.timeIntervalSince1970)).write(to: url, options: .atomic)
        // Lo más nuevo manda: un juego pedido antes no se abre encima de «Terminar y volver».
        if let pedido = lugar(motor, raiz: raiz) { try? FileManager.default.removeItem(at: pedido) }
    }

    /// La app de consola, al despertar: la orden de Orbital (la borra para que no se cumpla dos veces). nil si no hay, es vieja
    /// o hay un pedido de juego más nuevo (lo más nuevo manda).
    public static func tomarOrden(motor: String, raiz: URL? = CarpetaCompartida.juegos, ahora: Date = Date()) -> OrdenDeJuego? {
        guard let url = lugarDeOrden(motor, raiz: raiz), let datos = try? Data(contentsOf: url) else { return nil }
        try? FileManager.default.removeItem(at: url)
        guard let leida = try? JSONDecoder().decode(OrdenFechada.self, from: datos),
              abs(ahora.timeIntervalSince1970 - leida.fecha) <= vigencia else { return nil }
        if let pedido = lugar(motor, raiz: raiz).flatMap({ try? Data(contentsOf: $0) }),
           let fecha = (try? JSONDecoder().decode(PedidoDeJuego.self, from: pedido))?.fecha, fecha > leida.fecha { return nil }
        return leida.orden
    }

    /// Lo que hace la app de consola al despertar (15 dic 2026): primero una orden de Orbital, si no un juego pedido. Sin
    /// nada y abierta por Orbital (`volverSiNoHay`: cerraste el telón mientras se preparaba), de vuelta a Orbital.
    public enum AlDespertar: Equatable, Sendable {
        case terminar, presentarse, abrir(PedidoDeJuego), volverAOrbital, nada
    }

    public static func queHacer(motor: String, volverSiNoHay: Bool, raiz: URL? = CarpetaCompartida.juegos,
                                ahora: Date = Date()) -> AlDespertar {
        switch tomarOrden(motor: motor, raiz: raiz, ahora: ahora) {
        case .terminar?: return .terminar
        case .presentarse?: return .presentarse
        case nil: break
        }
        if let pedido = tomar(motor: motor, raiz: raiz, ahora: ahora) { return .abrir(pedido) }
        return volverSiNoHay ? .volverAOrbital : .nada
    }

    /// CL-C: el color del juego que está abierto (`jugando`), guardado con su juego al tomar el pedido; la pausa
    /// (`PausaOrbital.presentar`) lo usa sola. nil si el juego abierto no es el del pedido: nunca el color de otro juego.
    public static var tinteEnCurso: [Double]? {
        cerrojo.lock(); defer { cerrojo.unlock() }
        guard let guardado = _tinte, guardado.juego == _enCurso else { return nil }
        return guardado.color
    }
    nonisolated(unsafe) private static var _tinte: (juego: String, color: [Double])?
}

/// Cómo quedó el juego que Orbital abrió en su app de consola (revisión del 15 dic 2026): Orbital decía «Tu avance va a
/// la TV» aunque la Xbox se hubiera cerrado de golpe o siguiera abierta allá. La app lo deja aquí, en el buzón, y Orbital
/// dice lo que de verdad pasó (y espera a que termine de mandar antes de abrir otro juego).
public struct SalidaDeJuego: Codable, Equatable, Sendable {
    public enum Como: String, Codable, Sendable {
        /// El juego está corriendo allá (o iOS cerró la app con el juego abierto): el avance todavía no va a la TV.
        case jugando
        /// Terminó bien y lo está mandando.
        case mandando
        /// Ya quedó igual que en la TV.
        case mandada
        /// Terminó bien, pero no se pudo mandar (sin TV, se acabó el tiempo): se manda la próxima vez que abras la app.
        case pendiente
        /// Se cerró de golpe: no se manda; al abrir la app se pregunta cuál se queda.
        case sucia
    }
    public let como: Como
    /// El juego (`PedidoDeJuego.juego`); nil si no lo abrió Orbital.
    public let juego: String?
    public let fecha: Double

    public init(como: Como, juego: String?, fecha: Date = Date()) {
        self.como = como; self.juego = juego; self.fecha = fecha.timeIntervalSince1970
    }

    public var cuando: Date { Date(timeIntervalSince1970: fecha) }

    static func lugar(_ motor: String, raiz: URL?) -> URL? {
        raiz?.deletingLastPathComponent().appendingPathComponent("Buzon", isDirectory: true).appendingPathComponent("\(motor).salida.json")
    }

    /// La app de consola: cómo va.
    public static func dejar(_ como: Como, juego: String?, motor: String, raiz: URL? = CarpetaCompartida.juegos, ahora: Date = Date()) {
        guard let url = lugar(motor, raiz: raiz) else { return }
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? JSONEncoder().encode(SalidaDeJuego(como: como, juego: juego, fecha: ahora)).write(to: url, options: .atomic)
    }

    /// Orbital: lo último que dejó la app (nil si nunca, o una app de antes).
    public static func leer(motor: String, raiz: URL? = CarpetaCompartida.juegos) -> SalidaDeJuego? {
        guard let url = lugar(motor, raiz: raiz), let datos = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(SalidaDeJuego.self, from: datos)
    }
}

/// Fase 2: cada app de consola dice su versión y cuándo vence su permiso de Apple (el perfil con que se instaló). Orbital
/// lo lee para avisar días antes, en vez de que un día la app no abra.
public struct MotorInfo: Codable, Equatable, Sendable {
    public let version: String
    public let compilacion: String
    /// Cuándo deja de abrir (la fecha del perfil); nil si no se supo.
    public let vence: Double?
    public let fecha: Double
    /// Fase 5: si la última vez que abrió un juego consiguió el modo rápido (JIT, por StikDebug), y cuándo. nil: no se sabe.
    public var rapido: Bool?
    public var rapidoFecha: Double?
    /// Lo que sabe hacer esta versión de la app (`MotorInfo.todo`): Orbital ofrece solo eso. nil: una versión de antes de
    /// la fase 6, que lee el buzón y la carpeta pero no toma la foto ni cumple lo que elijas en Orbital.
    public var puede: [String]?

    /// Lo que trae esta versión del paquete: el buzón (fase 2), la carpeta compartida (fase 4), la foto y lo que elijas
    /// entre dos partidas (fase 6).
    /// `latido`: late mientras Orbital la prepara con el modo rápido (`LatidoDeApp`, 14 dic 2026).
    /// `terminar` (cumple `OrdenDeJuego`) no va aquí: cada app lo agrega cuando su código lo hace (hoy DukeX, `conOrdenes`).
    public static let todo = ["buzon", "carpeta", "foto", "eleccion", "latido"]
    /// Lo que anuncia una app que también cumple las órdenes de Orbital (`OrdenDeJuego`).
    public static let conOrdenes = todo + ["terminar"]

    /// Lo que puede, contando a las versiones de antes (que ya leían el buzón y la carpeta).
    public func sabe(_ cosa: String) -> Bool { (puede ?? ["buzon", "carpeta"]).contains(cosa) }

    public init(version: String, compilacion: String, vence: Date?, fecha: Date = Date(), rapido: Bool? = nil, rapidoFecha: Date? = nil) {
        self.version = version; self.compilacion = compilacion
        self.vence = vence?.timeIntervalSince1970; self.fecha = fecha.timeIntervalSince1970
        self.rapido = rapido; self.rapidoFecha = rapidoFecha?.timeIntervalSince1970
    }

    /// Fase 5: la última vez abrió un juego sin el modo rápido (en las últimas 12 h: lo de ayer ya no dice nada de hoy).
    public func sinRapidoHace(ahora: Date = Date()) -> Bool {
        guard rapido == false, let rapidoFecha else { return false }
        return ahora.timeIntervalSince1970 - rapidoFecha < 12 * 3600
    }

    public var venceEl: Date? { vence.map(Date.init(timeIntervalSince1970:)) }

    /// Días que le quedan, contando el de hoy si queda algo (a 2 días y medio dice 3; 0 si ya venció); nil si no se sabe.
    public func diasQueQuedan(ahora: Date = Date()) -> Int? {
        guard let venceEl else { return nil }
        return max(0, Int((venceEl.timeIntervalSince(ahora) / 86_400).rounded(.up)))
    }

    static func lugar(_ motor: String, raiz: URL?) -> URL? {
        raiz?.deletingLastPathComponent().appendingPathComponent("Motores", isDirectory: true).appendingPathComponent("\(motor).json")
    }

    /// La app de consola, al abrir: deja su versión y su vencimiento.
    public static func anunciar(motor: String, bundle: Bundle = .main, puede: [String] = todo,
                                raiz: URL? = CarpetaCompartida.juegos) {
        guard let url = lugar(motor, raiz: raiz) else { return }
        let antes = leer(motor: motor, raiz: raiz)
        var info = MotorInfo(version: bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "",
                             compilacion: bundle.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "",
                             vence: vencimiento(bundle))
        info.rapido = antes?.rapido; info.rapidoFecha = antes?.rapidoFecha
        info.puede = puede
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? JSONEncoder().encode(info).write(to: url, options: .atomic)
        #if canImport(UIKit)
        // Abierta por Orbital: su telón desde que la app tiene pantalla, no después de pintar su propia lista.
        if Thread.isMainThread { MainActor.assumeIsolated { TelonOrbital.alArrancar(motor: motor) } }
        #endif
        LatidoDeApp.empezar(motor: motor, raiz: raiz)   // desde su propia cola, llamen desde donde llamen
    }

    /// Fase 5: la app de consola, al arrancar un juego, anota si consiguió el modo rápido.
    public static func anotarRapido(_ conseguido: Bool, motor: String, ahora: Date = Date(), raiz: URL? = CarpetaCompartida.juegos) {
        guard let url = lugar(motor, raiz: raiz) else { return }
        var info = leer(motor: motor, raiz: raiz) ?? MotorInfo(version: "", compilacion: "", vence: nil, fecha: ahora)
        info.rapido = conseguido; info.rapidoFecha = ahora.timeIntervalSince1970
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? JSONEncoder().encode(info).write(to: url, options: .atomic)
    }

    /// Orbital: lo que dejó la app de consola (nil si nunca se ha abierto una versión que lo diga).
    public static func leer(motor: String, raiz: URL? = CarpetaCompartida.juegos) -> MotorInfo? {
        guard let url = lugar(motor, raiz: raiz), let datos = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(MotorInfo.self, from: datos)
    }

    /// La fecha de vencimiento del perfil con que se instaló (`embedded.mobileprovision`, un plist dentro de una firma).
    static func vencimiento(_ bundle: Bundle) -> Date? {
        guard let url = bundle.url(forResource: "embedded", withExtension: "mobileprovision"),
              let datos = try? Data(contentsOf: url) else { return nil }
        return vencimiento(perfil: datos)
    }

    static func vencimiento(perfil datos: Data) -> Date? {
        guard let inicio = datos.range(of: Data("<?xml".utf8)), let fin = datos.range(of: Data("</plist>".utf8), in: inicio.lowerBound..<datos.endIndex),
              let plist = try? PropertyListSerialization.propertyList(from: datos[inicio.lowerBound..<fin.upperBound], format: nil) as? [String: Any]
        else { return nil }
        return plist["ExpirationDate"] as? Date
    }
}

/// `orbital-ios://pausa?juego=<id del iPhone>` (revisión del 14 dic 2026): la app de consola dice de qué juego es la pausa
/// (el que tiene abierto: lo dice con `Buzon.jugando` donde de verdad lo arranca, `Buzon.enCurso`) y Orbital prefiere ese
/// id al que recuerda. Sin juego abierto desde Orbital (la abriste a mano), la dirección sola, como antes.
public enum DireccionDePausa {
    public static let base = "orbital-ios://pausa"

    public static func para(juego: String?) -> String {
        guard let juego, !juego.isEmpty, var partes = URLComponents(string: base) else { return base }
        partes.queryItems = [URLQueryItem(name: "juego", value: juego)]
        return partes.string ?? base
    }

    /// El juego que dice la dirección; nil si no dice (una app de antes).
    public static func juego(de url: URL) -> String? {
        guard url.absoluteString.hasPrefix(base) else { return nil }
        let valor = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "juego" }?.value
        return valor?.isEmpty == false ? valor : nil
    }
}

import Foundation

/// «Terminar y volver» con una app de consola que no contesta (15 dic 2026). Orbital deja la orden en el buzón
/// (`Buzon.ordenar(.terminar)`) y despierta a la app; la app la toma (el archivo de la orden desaparece: ese es su acuse) y
/// cierra el juego, y al cerrarlo deja dicho cómo quedó (`SalidaDeJuego`). Una app de antes no conoce la orden: no la toma
/// nunca y el juego sigue abierto allá. Antes Orbital esperaba sin tope y al volver decía «va a la TV» aunque no fuera
/// cierto. Con esto, pasado `plazo` sin acuse, Orbital lo dice en palabras claras y ofrece abrir la app para salir desde su
/// pausa; y esa misma compilación no vuelve a recibir «Terminar y volver» (`Silencio`), para no repetirlo en círculo.
public struct EsperaDeTerminar: Codable, Equatable, Sendable {
    public let motor: String
    /// El juego que se termina (el id de la TV).
    public let juego: String
    /// Cuándo se dejó la orden.
    public let desde: Double

    /// Lo que tiene la app para tomar la orden desde que despierta (una app nueva la toma en menos de un segundo).
    public static let plazo: TimeInterval = 4
    /// Ya la tomó: lo que tiene para cerrar el juego y decir cómo quedó. Si iOS la detuvo a medio cerrar (volviste a Orbital
    /// a mano), pasado esto también se dice.
    public static let plazoParaCerrar: TimeInterval = 30

    public init(motor: String, juego: String, desde: Date = Date()) {
        self.motor = motor; self.juego = juego; self.desde = desde.timeIntervalSince1970
    }

    public enum Estado: Equatable, Sendable {
        /// Todavía no toca decir nada: se vuelve a ver en `quedan` segundos.
        case esperando(quedan: TimeInterval)
        /// La app ya dijo que el juego se cerró (mandando, mandado, pendiente o de golpe).
        case cumplida(SalidaDeJuego.Como)
        /// No contestó a tiempo; el juego sigue abierto allá. `deAntes`: abrió y dijo ser una versión que no sabe terminar.
        case sinRespuesta(deAntes: Bool)
    }

    /// Cómo va la orden. `ordenPendiente`: el archivo de la orden sigue en el buzón (nadie la tomó); `salida` e `info`: lo
    /// último que dejó la app.
    public func estado(ordenPendiente: Bool, salida: SalidaDeJuego?, info: MotorInfo?, ahora: Date = Date()) -> Estado {
        if let salida, salida.fecha >= desde, salida.como != .jugando { return .cumplida(salida.como) }
        // Abrió después de la orden y dijo que no sabe terminar: no la va a cumplir, no hace falta esperar.
        if let info, info.fecha >= desde, !info.sabe("terminar") { return .sinRespuesta(deAntes: true) }
        let pasaron = ahora.timeIntervalSince1970 - desde
        let tope = ordenPendiente ? Self.plazo : Self.plazoParaCerrar
        return pasaron < tope ? .esperando(quedan: tope - pasaron) : .sinRespuesta(deAntes: false)
    }

    /// La compilación de una app que no contestó «terminar»: no se le vuelve a ofrecer «Terminar y volver» hasta que se
    /// instale otra (o pase `dura`), así Orbital no repite la misma promesa en círculo.
    public struct Silencio: Codable, Equatable, Sendable {
        public let version: String
        public let compilacion: String
        public let fecha: Double
        public static let dura: TimeInterval = 12 * 3600

        public init(de info: MotorInfo?, fecha: Date = Date()) {
            version = info?.version ?? ""; compilacion = info?.compilacion ?? ""; self.fecha = fecha.timeIntervalSince1970
        }

        /// Sigue valiendo para esta app: es la misma compilación y no ha pasado `dura`.
        public func vale(para info: MotorInfo?, ahora: Date = Date()) -> Bool {
            guard ahora.timeIntervalSince1970 - fecha < Self.dura else { return false }
            return (info?.version ?? "") == version && (info?.compilacion ?? "") == compilacion
        }
    }

    /// Si a esta app se le ofrece «Terminar y volver»: dice que sabe terminar y no se quedó callada la última vez.
    public static func ofrecer(info: MotorInfo?, silencio: Silencio?, ahora: Date = Date()) -> Bool {
        guard info?.sabe("terminar") == true else { return false }
        return silencio?.vale(para: info, ahora: ahora) != true
    }
}

extension Buzon {
    /// Orbital: la orden sigue en el buzón (la app todavía no la toma).
    public static func hayOrden(motor: String, raiz: URL? = CarpetaCompartida.juegos) -> Bool {
        guard let url = lugarDeOrden(motor, raiz: raiz) else { return false }
        return FileManager.default.fileExists(atPath: url.path)
    }

    /// Orbital: la app no contestó; la orden se quita para que una versión nueva no cierre el juego por sorpresa después.
    public static func quitarOrden(motor: String, raiz: URL? = CarpetaCompartida.juegos) {
        guard let url = lugarDeOrden(motor, raiz: raiz) else { return }
        try? FileManager.default.removeItem(at: url)
    }
}

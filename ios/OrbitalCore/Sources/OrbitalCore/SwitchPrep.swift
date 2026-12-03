import Foundation

/// Un juego de Switch que tu Mac arma como su propia app de iPhone (IN-A · MC-A · ES-A, 2–3 dic 2026). El iPhone pide
/// «Bajar al iPhone», la TV lo anota (`orbital/switch_prep.py`, `/api/companion/games/prepare`) y la Mac va diciendo en qué
/// va: pedido, bajando, convirtiendo, compilando, instalando, lista o error, con su avance de 0 a 1.
///
/// En el iPhone se ve en dos tramos lado a lado (Fernando, 3 dic 2026: «2 progress bars de manera horizontal… para que se
/// vean los múltiples pasos»): «Preparando en tu Mac» (bajar, convertir y compilar) y luego «Instalando en este iPhone».
public struct SwitchPrep: Sendable, Equatable {
    public var id: String
    public var title: String
    /// El juego conocido del iPhone (`lm3`, `mk8`…), si lo es: su app se abre por su esquema.
    public var phone: String?
    public var state: String
    public var progress: Double?
    public var detail: String?

    public init(id: String, title: String, phone: String? = nil, state: String, progress: Double? = nil, detail: String? = nil) {
        self.id = id; self.title = title; self.phone = phone; self.state = state; self.progress = progress; self.detail = detail
    }

    /// En qué paso va, para la fila y la ficha.
    public enum Step: Equatable, Sendable {
        /// Pedido: la Mac todavía no lo toma (apagada o dormida). ES-A: se queda anotado y sigue solo.
        case waitsMac
        /// En tu Mac: bajando de la TV, convirtiendo o compilando.
        case mac
        /// Instalando en este iPhone.
        case phone
        case ready
        case failed
    }

    public var step: Step {
        switch state {
        case "pedido": .waitsMac
        case "bajando", "convirtiendo", "compilando": .mac
        case "instalando": .phone
        case "lista": .ready
        default: .failed
        }
    }

    /// Sigue en camino (ni lista ni con error).
    public var active: Bool { step == .waitsMac || step == .mac || step == .phone }

    /// Lo lleno de cada tramo (0 a 1). El de la Mac junta sus tres pasos en partes iguales: bajar, convertir y compilar.
    public var segments: (mac: Double, phone: Double) {
        let p = min(1, max(0, progress ?? 0))
        switch state {
        case "bajando": return (p / 3, 0)
        case "convirtiendo": return ((1 + p) / 3, 0)
        case "compilando": return ((2 + p) / 3, 0)
        case "instalando": return (1, p)
        case "lista": return (1, 1)
        default: return (0, 0)
        }
    }

    /// Lo que la TV manda (`GET /api/companion/games/prepare`).
    static func parse(_ json: JSON?) -> [SwitchPrep] {
        (json?["games"]?.array ?? []).compactMap { entry in
            guard let id = entry["id"]?.nonEmptyString, let state = entry["state"]?.nonEmptyString else { return nil }
            return SwitchPrep(id: id, title: entry["title"]?.string ?? "", phone: entry["phone"]?.nonEmptyString, state: state,
                              progress: entry["progress"]?.doubleValue, detail: entry["detail"]?.nonEmptyString)
        }
    }
}

extension OrbitalRemote {
    /// Los juegos de Switch que la Mac prepara. nil: tu Orbital es de antes (no tiene la lista).
    public func switchPreps() async throws -> [SwitchPrep]? {
        do { return SwitchPrep.parse(try await send("api/companion/games/prepare", method: "GET", body: nil)) }
        catch Failure.refused { return nil }
    }

    /// «Bajar al iPhone» de un juego de Switch: la TV lo anota para la Mac. Pedir otra vez uno en camino no lo reinicia.
    public func askSwitchPrep(id: String) async throws -> SwitchPrep? {
        let body = JSON.object(["id": .string(id)]).serialized()
        let json = try await send("api/companion/games/prepare", method: "POST", body: body)
        return SwitchPrep.parse(.object(["games": .array(json.map { [$0] } ?? [])])).first
    }

    /// NT-A: el buzón de avisos del iPhone (con permiso de notificaciones). Con él, la TV avisa «Ya está en tu iPhone» de un
    /// juego que tu Mac preparó aunque Orbital esté cerrada. Da si la TV tiene la llave de Apple.
    @discardableResult
    public func registerGameAlerts(token: String, language: String, sandbox: Bool) async throws -> Bool {
        let json = try await send("api/companion/alerts", method: "POST", body: JSON.object([
            "token": .string(token), "language": .string(language), "sandbox": .bool(sandbox)]).serialized())
        return json?["ready"]?.bool ?? false
    }

    /// «Cancelar» lo que tu Mac prepara: sale de la lista de la TV y la Mac deja de armarlo en su siguiente aviso.
    public func cancelSwitchPrep(id: String) async throws {
        let body = JSON.object(["id": .string(id)]).serialized()
        _ = try await send("api/companion/games/prepare/cancel", method: "POST", body: body)
    }
}

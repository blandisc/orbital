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
    /// El porqué de una falla, ya en español y para Fer (lo escribe la Mac: «Falta el convertidor en tu Mac: …»).
    public var detail: String?
    /// Qué tipo de falla (`preparar.py`, `TEXTOS`): «no-convertible», «sin-espacio», «sin-convertidor»… Una TV de antes no lo
    /// guarda; entonces se reconoce por el texto.
    public var motivo: String?
    /// La última vez que la Mac dijo algo de este pedido (la TV lo anota en cada aviso). Es el latido de la Mac.
    public var changed: Date?

    public init(id: String, title: String, phone: String? = nil, state: String, progress: Double? = nil, detail: String? = nil,
                motivo: String? = nil, changed: Date? = nil) {
        self.id = id; self.title = title; self.phone = phone; self.state = state; self.progress = progress; self.detail = detail
        self.motivo = motivo; self.changed = changed
    }

    /// El texto de la Mac para un juego que nxnative no convierte (`preparar.py`, `TEXTOS["no-convertible"]`; la prueba
    /// `tests/test_preparar_switch.py` cuida que sean iguales).
    public static let notConvertible = "Este juego no se puede convertir"

    /// Falló y pedirlo otra vez volvería a fallar (6b, 14 dic 2026): no se ofrece «Pedirlo otra vez»; se juega en la TV.
    public var unsupported: Bool {
        step == .failed && (motivo == "no-convertible" || detail?.hasPrefix(Self.notConvertible) == true)
    }

    /// Tu Mac armándolo y sin decir nada en este rato (2a): se apagó o se trabó a la mitad. Mientras convierte, compila o espera
    /// turno, la Mac avisa cada 30 s; bajando, cada 10 s; esperando al iPhone, cada vuelta (2 min).
    public static let macSilence: TimeInterval = 10 * 60

    public func macSilent(now: Date = .now) -> Bool {
        guard step == .mac || step == .phone, let changed else { return false }
        return now.timeIntervalSince(changed) > Self.macSilence
    }

    /// El porqué para ponerle punto y seguir con otra frase (sin «..» si ya traía el suyo).
    public var detailSentence: String? {
        detail.map { $0.trimmingCharacters(in: CharacterSet(charactersIn: ". ")) }.flatMap { $0.isEmpty ? nil : $0 }
    }

    /// A1 (14 dic 2026): los juegos que tu Mac dejó instalados en este iPhone. Cuentan como en el iPhone, igual que lm3, mk8 y
    /// mps: «Jugar», «Seguir jugando» y «Juegos en tu iPhone».
    public static func readyIDs(_ preps: [SwitchPrep]) -> Set<String> {
        Set(preps.filter { $0.step == .ready }.map(\.id))
    }

    /// Lo que se recuerda de un pedido a otro: lo listo se suma; lo que se volvió a pedir o falló sale; lo que la TV ya no
    /// tiene en su lista se queda como estaba (una app instalada no se va porque la TV limpie su lista).
    public static func remember(_ before: Set<String>, _ preps: [SwitchPrep]) -> Set<String> {
        before.subtracting(preps.filter { $0.step != .ready }.map(\.id)).union(readyIDs(preps))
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
                              progress: entry["progress"]?.doubleValue, detail: entry["detail"]?.nonEmptyString,
                              motivo: entry["motivo"]?.nonEmptyString,
                              changed: entry["changed"]?.doubleValue.map { Date(timeIntervalSince1970: $0) })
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

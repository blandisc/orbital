import Foundation

/// Un juego de Switch que tu Mac arma como su propia app de iPhone (IN-A · MC-A · ES-A, 2–3 dic 2026). El iPhone pide
/// «Bajar al iPhone», la TV lo anota (`orbital/switch_prep.py`, `/api/companion/games/prepare`) y la Mac va diciendo en qué
/// va: pedido, bajando, convirtiendo, compilando, instalando, lista, error o no-convertible, con su avance de 0 a 1. Desde el 14
/// dic 2026 también lo pide la TV (`askedBy`). Las palabras son las de la TV (`switchPrepWords`): «Esperando a tu Mac»,
/// «Preparando en tu Mac · N %», «Instalando en tu iPhone · N %», «En tu iPhone», «No se pudo preparar» y «No se puede
/// convertir».
///
/// En el iPhone se ve en dos tramos lado a lado (Fernando, 3 dic 2026: «2 progress bars de manera horizontal… para que se
/// vean los múltiples pasos»): «Preparando en tu Mac» (bajar, convertir y compilar) y luego «Instalando en tu iPhone».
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
    /// Quién lo pidió: «iphone» o «tv» (la TV lo anota desde el 14 dic 2026; una TV de antes no lo manda).
    public var askedBy: String?
    /// `changed` ya está en la hora de este aparato porque la TV mandó la suya (`now`); si no, los relojes pueden no coincidir.
    public var clockFromTV: Bool

    public init(id: String, title: String, phone: String? = nil, state: String, progress: Double? = nil, detail: String? = nil,
                motivo: String? = nil, changed: Date? = nil, askedBy: String? = nil, clockFromTV: Bool = false) {
        self.id = id; self.title = title; self.phone = phone; self.state = state; self.progress = progress; self.detail = detail
        self.motivo = motivo; self.changed = changed; self.askedBy = askedBy; self.clockFromTV = clockFromTV
    }

    /// 6 (revisión del 14 dic 2026): tu Mac instala la app en tu iPhone (devicectl a su UDID), así que «lista» quiere decir
    /// «en este aparato» solo en el iPhone; en el iPad y en la Mac el juego sigue en la TV.
    public static func installsHere(platform: String) -> Bool { platform == "iphone" }

    /// El texto de la Mac cuando tu iPhone está lleno (`preparar.py`, `TEXTOS["sin-espacio-iphone"]`): la fila lo dice tal cual.
    public static let phoneFull = "Tu iPhone no tiene espacio"
    public var waitsPhoneSpace: Bool { step == .phone && detail?.hasPrefix(Self.phoneFull) == true }

    /// 12b (la TV, b6403247): un pedido en camino 2 h sin aviso, o que tu Mac no toma en 7 días, la TV lo pasa a «error» con
    /// `motivo` «sin-respuesta». Se dice «Tu Mac no contestó» y se puede pedir otra vez.
    public var macGaveUp: Bool { step == .failed && motivo == "sin-respuesta" }

    /// El texto de la Mac para un juego que nxnative no convierte (`preparar.py`, `TEXTOS["no-convertible"]`; la prueba
    /// `tests/test_preparar_switch.py` cuida que sean iguales).
    public static let notConvertible = "Este juego no se puede convertir"

    /// Pedirlo otra vez volvería a fallar (6b, 14 dic 2026): no se ofrece «Pedirlo otra vez»; se juega en la TV.
    public var unsupported: Bool { step == .unconvertible }

    /// Tu Mac armándolo y sin decir nada en este rato (2a): se apagó o se trabó a la mitad. Mientras convierte, compila,
    /// instala o espera turno, la Mac avisa cada 30 s; bajando, cada 10 s; y cada vuelta toca todos sus pedidos. Con la hora
    /// de la TV (`now`), 10 min; sin ella, 30 (el reloj del iPhone y el de la TV pueden no coincidir).
    public static let macSilence: TimeInterval = 10 * 60
    public static let macSilenceUnsureClock: TimeInterval = 30 * 60

    public func macSilent(now: Date = .now) -> Bool {
        guard step == .mac || step == .phone, let changed else { return false }
        return now.timeIntervalSince(changed) > (clockFromTV ? Self.macSilence : Self.macSilenceUnsureClock)
    }

    /// El porqué para ponerle punto y seguir con otra frase (sin «..» si ya traía el suyo). El texto de la Mac con una TV de
    /// antes («Este juego no se puede convertir») no es un porqué: repetiría el título «No se puede convertir».
    public var detailSentence: String? {
        detail.map { $0.trimmingCharacters(in: CharacterSet(charactersIn: ". ")) }
            .flatMap { $0.isEmpty || $0.hasPrefix(Self.notConvertible) ? nil : $0 }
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
        /// Falló esta vez: «No se pudo preparar», y se puede pedir otra vez.
        case failed
        /// «No se puede convertir»: la Mac sabe que ese juego no se hace app (no es un fallo de esta vez). Final, sin
        /// «Pedirlo otra vez». Llega como estado `no-convertible` (TV con `switch_no_convertible`) o, con una TV de antes,
        /// como «error» con `motivo` «no-convertible» (o el texto de la Mac).
        case unconvertible
    }

    public var step: Step {
        switch state {
        case "pedido": .waitsMac
        case "bajando", "convirtiendo", "compilando": .mac
        case "instalando": .phone
        case "lista": .ready
        case "no-convertible": .unconvertible
        default: motivo == "no-convertible" || detail?.hasPrefix(Self.notConvertible) == true ? .unconvertible : .failed
        }
    }

    /// Terminó sin quedar: «No se pudo preparar» o «No se puede convertir».
    public var finishedBadly: Bool { step == .failed || step == .unconvertible }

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

    /// Lo que la TV manda (`GET /api/companion/games/prepare`). Si trae su hora (`now`), `changed` se pasa a la de este
    /// aparato: lo que cuenta es cuánto hace, no qué hora marca cada reloj.
    static func parse(_ json: JSON?, now: Date = .now) -> [SwitchPrep] {
        let tvNow = json?["now"]?.doubleValue
        let skew = tvNow.map { now.timeIntervalSince1970 - $0 } ?? 0
        return (json?["games"]?.array ?? []).compactMap { entry in
            guard let id = entry["id"]?.nonEmptyString, let state = entry["state"]?.nonEmptyString else { return nil }
            return SwitchPrep(id: id, title: entry["title"]?.string ?? "", phone: entry["phone"]?.nonEmptyString, state: state,
                              progress: entry["progress"]?.doubleValue, detail: entry["detail"]?.nonEmptyString,
                              motivo: entry["motivo"]?.nonEmptyString,
                              changed: entry["changed"]?.doubleValue.map { Date(timeIntervalSince1970: $0 + skew) },
                              askedBy: entry["asked_by"]?.nonEmptyString, clockFromTV: tvNow != nil)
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

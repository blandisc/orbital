import Foundation

/// CT-C con lo que la TV anuncia (e451a373, 14 dic 2026). Cada cosa se usa solo si la TV la anuncia en `capabilities`; sin
/// anuncio todo va como antes:
/// - `remote_batch`: varias teclas en una petición con su `seq` (la TV no repite una que ya aplicó) y un «recibido» de verdad
///   (`InputReceipt`: a dónde fue y si llegó).
/// - `remote_rev` / `remote_wait`: /now trae `rev` y `at`; con `since` y `wait`, la TV contesta en cuanto algo cambia.
/// - `remote_lan`: en casa, las teclas y /now van directo por la wifi con un pase del aparato (`HomeRoute`), nunca con la llave;
///   si no contesta, por Funnel.
extension OrbitalRemote {
    /// La TV anunció esto (una TV de antes no anuncia nada: no se usa).
    public func announces(_ capability: String) -> Bool { contract.isKnown && contract.supports(capability) }

    /// Lo que contestó la TV a un lote de teclas.
    public struct InputReceipt: Sendable, Equatable {
        public var ok: Bool, target: String?, appliedSeq: Int?, uiRev: Int?, applied: Int, repeated: Bool, detail: String?
        /// En un lote, a dónde fue cada tecla (en orden).
        public var targets: [String]?
        public init(ok: Bool, target: String? = nil, appliedSeq: Int? = nil, uiRev: Int? = nil, applied: Int = 0, repeated: Bool = false,
                    detail: String? = nil, targets: [String]? = nil) {
            self.ok = ok; self.target = target; self.appliedSeq = appliedSeq; self.uiRev = uiRev; self.applied = applied
            self.repeated = repeated; self.detail = detail; self.targets = targets
        }
        static func parse(_ json: JSON?) -> InputReceipt {
            InputReceipt(ok: json?["ok"]?.bool ?? true, target: json?["target"]?.nonEmptyString, appliedSeq: json?["applied_seq"]?.intValue,
                         uiRev: json?["ui_rev"]?.intValue, applied: json?["applied"]?.intValue ?? 0, repeated: json?["repeated"]?.bool ?? false,
                         detail: json?["detail"]?.nonEmptyString, targets: json?["targets"]?.array?.compactMap(\.string))
        }
        /// La tecla que no llegó: la primera que fue a donde no la toman (con otra app o el juego al frente, solo Inicio sirve).
        public func missedKey(_ actions: [InputAction]) -> InputAction? {
            guard !ok else { return nil }
            let each = targets ?? Array(repeating: target ?? "", count: actions.count)
            for (action, to) in zip(actions, each) {
                if to == "offline" || ((to == "other" || to == "game") && action != .home) { return action }
            }
            return actions.last
        }
        /// Un recibido de verdad: un objeto con `ok` o `applied_seq` (por la red de casa, otra cosa no se cree).
        static func looksReal(_ json: JSON?) -> Bool { json?["ok"]?.bool != nil || json?["applied_seq"] != nil }
    }

    /// Lo más que cabe en un lote (más: 422).
    public static let batchLimit = 20

    /// Varias teclas en orden, con su `seq` (sube por aparato; `session` separa esta instalación de otra con la misma llave).
    public func input(_ actions: [InputAction], seq: Int, session: String, home: HomeRoute? = nil) async throws -> InputReceipt {
        let body = JSON.object(["actions": .array(actions.prefix(Self.batchLimit).map { .string($0.rawValue) }), "seq": .int(seq),
                                "session": .string(String(session.prefix(40)))]).serialized()
        if let home {
            let json = try await sendHome(home, path: home.input, method: "POST", body: body, timeout: Self.homeTimeout)
            guard InputReceipt.looksReal(json) else { throw HomeFailure(route: home) }
            return InputReceipt.parse(json)
        }
        return InputReceipt.parse(try await send("api/companion/input", method: "POST", body: body, timeout: 5))
    }

    /// /now; con `since` (el `rev` que ya tienes) y `wait`, la TV contesta en cuanto algo cambia (o al vencer, igual).
    public func snapshot(since: Int?, wait: TimeInterval, home: HomeRoute? = nil) async throws -> Snapshot {
        var query: [URLQueryItem] = []
        if let since, wait > 0 {
            query = [URLQueryItem(name: "since", value: String(since)), URLQueryItem(name: "wait", value: String(format: "%.1f", min(wait, Self.waitMax)))]
        }
        let timeout = (query.isEmpty ? 0 : min(wait, Self.waitMax)) + 8
        if let home {
            // En casa la TV contesta en milisegundos: si no, se pasa a Funnel pronto (no 8 s después).
            let json = try await sendHome(home, path: home.now, method: "GET", query: query, body: nil,
                                          timeout: (query.isEmpty ? 0 : min(wait, Self.waitMax)) + Self.homeTimeout)
            guard json?["rev"]?.intValue != nil else { throw HomeFailure(route: home) }   // de esta TV, no de otra cosa en esa dirección
            return Self.parseSnapshot(json, base: base)
        }
        return Self.parseSnapshot(try await send("api/companion/now", method: "GET", query: query, body: nil, timeout: timeout), base: base)
    }
    /// Cuánto se espera a la TV por la red de casa antes de volver a Funnel.
    public static let homeTimeout: TimeInterval = 1.5
    /// Lo más que la TV deja esperar (`WAIT_MAX`).
    public static let waitMax: TimeInterval = 25

    /// El camino de casa al control (`remote_lan`): la dirección de la TV en la wifi, su saludo y el pase de este aparato.
    public struct HomeRoute: Sendable, Equatable {
        public var base: URL, orbital: String, pass: String, header: String, expires: Date, input: String, now: String
        public init(base: URL, orbital: String, pass: String, header: String = "X-Orbital-Pass", expires: Date,
                    input: String = "/control/input", now: String = "/control/now") {
            self.base = base; self.orbital = orbital; self.pass = pass; self.header = header; self.expires = expires
            self.input = input; self.now = now
        }
        static func parse(_ json: JSON?) -> HomeRoute? {
            guard let json, let raw = json["base"]?.nonEmptyString, let base = URL(string: raw), let orbital = json["orbital"]?.nonEmptyString,
                  let pass = json["pass"]?.nonEmptyString, let expires = json["expires"]?.doubleValue else { return nil }
            return HomeRoute(base: base, orbital: orbital, pass: pass, header: json["header"]?.nonEmptyString ?? "X-Orbital-Pass",
                             expires: Date(timeIntervalSince1970: expires), input: json["input"]?.nonEmptyString ?? "/control/input",
                             now: json["now"]?.nonEmptyString ?? "/control/now")
        }
        /// Le queda poco al pase: se pide otro.
        public func expiresSoon(_ now: Date = Date()) -> Bool { expires.timeIntervalSince(now) < 10 * 60 }
    }

    /// El pase de casa (por Funnel, con la llave) y que de verdad conteste esta TV en la wifi (`GET /hola`). nil: no hay (la TV
    /// no sirve en la red de casa, otra red, no contesta): todo por Funnel.
    public func homeRoute() async -> HomeRoute? {
        guard announces("remote_lan"), let json = try? await send("api/companion/lan", method: "GET", body: nil, timeout: 5),
              let route = HomeRoute.parse(json) else { return nil }
        // Sin pase ni redirecciones: el pase solo sale hacia una dirección que contestó como esta TV.
        var hello = HTTPRequest(url: route.base.appendingPathComponent("hola"), headers: [:], timeout: Self.homeTimeout)
        hello.followsRedirects = false
        guard let answer = try? await http.send(hello), answer.status == 200,
              JSON.parse(answer.data)?["orbital"]?.string == route.orbital else { return nil }
        return route
    }

    /// Por la red de casa: el pase en su cabecera y nunca la llave (`Authorization` daría 403). Un 403 «pase» o no contestar:
    /// `HomeFailure` (quien llama vuelve a Funnel).
    func sendHome(_ route: HomeRoute, path: String, method: String, query: [URLQueryItem] = [], body: Data?, timeout: TimeInterval) async throws -> JSON? {
        var components = URLComponents(url: route.base.appendingPathComponent(path), resolvingAgainstBaseURL: false)
        if !query.isEmpty { components?.queryItems = query }
        guard let url = components?.url else { throw HomeFailure(route: route) }
        var headers = [route.header: route.pass]
        if body != nil { headers["Content-Type"] = "application/json" }
        let response: HTTPResponse
        // Sin redirecciones: una respuesta 30x no se sigue con el pase a otra dirección (cae abajo como `HomeFailure`).
        var request = HTTPRequest(url: url, method: method, headers: headers, body: body, timeout: timeout)
        request.followsRedirects = false
        do { response = try await http.send(request) }
        catch { if Task.isCancelled { throw CancellationError() }; throw HomeFailure(route: route) }
        switch response.status {
        case 200..<300:
            guard let json = JSON.parse(response.data), json.object != nil else { throw HomeFailure(route: route) }   // un objeto JSON o nada
            return json
        case 429: throw Failure.refused(Self.waitLine)
        default: throw HomeFailure(route: route)
        }
    }

    /// La red de casa no sirvió para esta petición: se repite por Funnel y se deja de usar.
    public struct HomeFailure: Error {
        /// El camino que falló: quien llama deja de usarlo solo si sigue siendo ese (una comprobación nueva no se pierde).
        public var route: HomeRoute?
        public init(route: HomeRoute? = nil) { self.route = route }
    }
}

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
        public init(ok: Bool, target: String? = nil, appliedSeq: Int? = nil, uiRev: Int? = nil, applied: Int = 0, repeated: Bool = false,
                    detail: String? = nil) {
            self.ok = ok; self.target = target; self.appliedSeq = appliedSeq; self.uiRev = uiRev; self.applied = applied
            self.repeated = repeated; self.detail = detail
        }
        static func parse(_ json: JSON?) -> InputReceipt {
            InputReceipt(ok: json?["ok"]?.bool ?? true, target: json?["target"]?.nonEmptyString, appliedSeq: json?["applied_seq"]?.intValue,
                         uiRev: json?["ui_rev"]?.intValue, applied: json?["applied"]?.intValue ?? 0, repeated: json?["repeated"]?.bool ?? false,
                         detail: json?["detail"]?.nonEmptyString)
        }
    }

    /// Lo más que cabe en un lote (más: 422).
    public static let batchLimit = 20

    /// Varias teclas en orden, con su `seq` (sube por aparato; `session` separa esta instalación de otra con la misma llave).
    public func input(_ actions: [InputAction], seq: Int, session: String, home: HomeRoute? = nil) async throws -> InputReceipt {
        let body = JSON.object(["actions": .array(actions.prefix(Self.batchLimit).map { .string($0.rawValue) }), "seq": .int(seq),
                                "session": .string(String(session.prefix(40)))]).serialized()
        if let home { return InputReceipt.parse(try await sendHome(home, path: home.input, method: "POST", body: body, timeout: 3)) }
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
            return Self.parseSnapshot(try await sendHome(home, path: home.now, method: "GET", query: query, body: nil, timeout: timeout), base: base)
        }
        return Self.parseSnapshot(try await send("api/companion/now", method: "GET", query: query, body: nil, timeout: timeout), base: base)
    }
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
        let hello = HTTPRequest(url: route.base.appendingPathComponent("hola"), headers: [:], timeout: 1.5)
        guard let answer = try? await http.send(hello), answer.status == 200,
              JSON.parse(answer.data)?["orbital"]?.string == route.orbital else { return nil }
        return route
    }

    /// Por la red de casa: el pase en su cabecera y nunca la llave (`Authorization` daría 403). Un 403 «pase» o no contestar:
    /// `HomeFailure` (quien llama vuelve a Funnel).
    func sendHome(_ route: HomeRoute, path: String, method: String, query: [URLQueryItem] = [], body: Data?, timeout: TimeInterval) async throws -> JSON? {
        var components = URLComponents(url: route.base.appendingPathComponent(path), resolvingAgainstBaseURL: false)
        if !query.isEmpty { components?.queryItems = query }
        guard let url = components?.url else { throw HomeFailure() }
        var headers = [route.header: route.pass]
        if body != nil { headers["Content-Type"] = "application/json" }
        let response: HTTPResponse
        do { response = try await http.send(HTTPRequest(url: url, method: method, headers: headers, body: body, timeout: timeout)) }
        catch { if Task.isCancelled { throw CancellationError() }; throw HomeFailure() }
        switch response.status {
        case 200..<300: return JSON.parse(response.data)
        case 429: throw Failure.refused(Self.waitLine)
        default: throw HomeFailure()
        }
    }

    /// La red de casa no sirvió para esta petición: se repite por Funnel y se deja de usar.
    public struct HomeFailure: Error {}
}

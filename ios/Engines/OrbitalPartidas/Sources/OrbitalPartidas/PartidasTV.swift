import Foundation
import os

/// Lo que la TV contesta de una partida.
public struct TVPartida: Decodable, Sendable {
    public let hash: String
    public let updated: Double?
    /// Fase 6: las anteriores que guarda la TV (las últimas 10, la más nueva primero). nil en una TV de antes.
    public let history: [Anterior]?
    /// PH-A, «Partidas honestas» (TV `saves_honest`, 14 dic 2026): de dónde vino la de ahora («tv», «iphone», «restore»),
    /// si está en blanco y las huérfanas (otra del mismo juego junto a la suya con otro nombre). nil en una TV de antes.
    public let origin: String?
    public let blank: Bool?
    public let orphans: [Huerfana]?

    /// Otra partida del mismo juego en la TV con otro nombre (Kirby: «Kirby & the Amazing Mirror.sav», de octubre).
    public struct Huerfana: Decodable, Sendable, Equatable {
        public let name: String
        public let size: Int?
        public let updated: Double?
        public init(name: String, size: Int? = nil, updated: Double? = nil) { self.name = name; self.size = size; self.updated = updated }
    }

    public struct Anterior: Decodable, Sendable, Equatable, Identifiable {
        public let name: String
        public let hash: String
        public let saved: Double
        /// PH-A: la fecha de su contenido y de dónde vino (nil en una TV de antes).
        public var updated: Double? = nil
        public var origin: String? = nil
        public var id: String { name }
        public init(name: String, hash: String, saved: Double) { self.name = name; self.hash = hash; self.saved = saved }
    }

    /// Las anteriores sin la de ahora: al recibir otra, la TV aparta la que tenía (`_backup`), y si luego vuelve a recibirla
    /// la misma queda como «de ahora» y como anterior (ronda 4: «Traer de Archivos» con una que la TV ya tenía).
    public var anteriores: [Anterior] { (history ?? []).filter { $0.hash != hash } }

    /// La TV después de recibir la de aquí: su huella nueva, con fecha de ahora (la de antes pasa a sus anteriores).
    func subida(_ nueva: String) -> TVPartida {
        TVPartida(hash: nueva, updated: Date().timeIntervalSince1970, history: history)
    }

    public init(hash: String, updated: Double?, history: [Anterior]? = nil, origin: String? = nil, blank: Bool? = nil,
                orphans: [Huerfana]? = nil) {
        self.hash = hash; self.updated = updated; self.history = history
        self.origin = origin; self.blank = blank; self.orphans = orphans
    }
}

/// `enBlanco`: no se manda una partida en blanco (`PartidaHash.enBlanco`), ni se pone una en blanco encima de una con datos.
public enum TVFalla: Error, Equatable { case sinTV, jugandoEnTV, conflicto(String), red(Int), enBlanco }

/// Hablar con la TV de partidas (orbital/api/saves.py).
public struct PartidasTV: Sendable {
    let link: TVLink
    let session: URLSession

    public init(link: TVLink, session: URLSession = .shared) { self.link = link; self.session = session }

    private func request(_ path: String, _ method: String = "GET", query: [URLQueryItem] = []) throws -> URLRequest {
        guard var parts = URLComponents(string: link.base.trimmingCharacters(in: CharacterSet(charactersIn: "/")) + path)
        else { throw TVFalla.sinTV }
        if !query.isEmpty { parts.queryItems = query }
        guard let url = parts.url else { throw TVFalla.sinTV }
        var req = URLRequest(url: url, timeoutInterval: 30)
        req.httpMethod = method
        req.setValue("Bearer \(link.key)", forHTTPHeaderField: "Authorization")
        return req
    }

    private func send(_ req: URLRequest, body: Data? = nil) async throws -> (Data, HTTPURLResponse) {
        let (data, response): (Data, URLResponse)
        if let body { (data, response) = try await session.upload(for: req, from: body) } else { (data, response) = try await session.data(for: req) }
        guard let http = response as? HTTPURLResponse else { throw TVFalla.red(0) }
        switch http.statusCode {
        case 200..<300: return (data, http)
        case 423: throw TVFalla.jugandoEnTV
        case 409:
            let detalle = (try? JSONSerialization.jsonObject(with: data) as? [String: Any]).flatMap { $0["detail"] as? [String: Any] }
            // PH-A: la TV no deja que una en blanco pise una con avance, ni con `force` (`reason` «blank»). Es otra
            // pregunta, no un conflicto: solo «Empezar de cero» a propósito repite con `permitirEnBlanco`.
            if detalle?["reason"] as? String == "blank" { throw TVFalla.enBlanco }
            throw TVFalla.conflicto(detalle?["hash"] as? String ?? "")
        default: throw TVFalla.red(http.statusCode)
        }
    }

    public func info(_ id: String) async throws -> TVPartida {
        let (data, _) = try await send(try request("/api/saves/\(id)"))
        return try JSONDecoder().decode(TVPartida.self, from: data)
    }

    /// Fase 6: regresar la TV a una anterior (la de ahora queda guardada). La app de consola la trae la próxima vez.
    public func restaurar(_ id: String, nombre: String) async throws -> String {
        var req = try request("/api/saves/\(id)/restore", "POST")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let (data, _) = try await send(req, body: try JSONSerialization.data(withJSONObject: ["name": nombre]))
        return ((try? JSONSerialization.jsonObject(with: data)) as? [String: Any])?["hash"] as? String ?? ""
    }

    /// Para las pruebas: cada intento de subir, también los que esta misma función rechaza por en blanco (así una prueba ve
    /// si quien llama la cuida o solo se salva por esta red; ronda 6).
    static let intentos = IntentosDeSubida()

    public func bajar(_ id: String) async throws -> [String: Data] {
        let (data, _) = try await send(try request("/api/saves/\(id)/bundle"))
        return try StoredZip.read(data)
    }

    /// `jugada`: cuándo se jugó (la fecha de sus archivos), no cuándo sube: la TV la guarda como la fecha de la partida
    /// (`played_at`, PH-A; una TV de antes no lo lee). `permitirEnBlanco`: solo si elegiste a propósito empezar de cero.
    public func subir(_ id: String, _ files: [String: Data], base: String?, force: Bool = false, jugada: Date? = nil,
                      permitirEnBlanco: Bool = false) async throws -> String {
        Self.intentos.anotar(id, enBlanco: PartidaHash.enBlanco(files))
        // Ni con `force`: una en blanco no es tu avance (la TV con PH-A también la rechaza: es la segunda red).
        guard permitirEnBlanco || !PartidaHash.enBlanco(files) else { throw TVFalla.enBlanco }
        var query = [URLQueryItem(name: "base", value: base ?? "")]
        if force { query.append(URLQueryItem(name: "force", value: "true")) }
        if let jugada { query.append(URLQueryItem(name: "played_at", value: String(Int(jugada.timeIntervalSince1970)))) }
        if permitirEnBlanco { query.append(URLQueryItem(name: "allow_blank", value: "true")) }
        var req = try request("/api/saves/\(id)/bundle", "PUT", query: query)
        req.setValue("application/zip", forHTTPHeaderField: "Content-Type")
        let (data, _) = try await send(req, body: StoredZip.make(files))
        return ((try? JSONSerialization.jsonObject(with: data)) as? [String: Any])?["hash"] as? String ?? PartidaHash.of(files)
    }
}

/// Los intentos de subir de `PartidasTV.subir`, por partida (las subidas no van en el hilo principal). Solo los últimos
/// `tope`: en el iPhone no crece sin fin (ronda 7).
final class IntentosDeSubida: Sendable {
    static let tope = 64
    private let lista = OSAllocatedUnfairLock<[(id: String, enBlanco: Bool)]>(initialState: [])
    func anotar(_ id: String, enBlanco: Bool) {
        lista.withLock { $0.append((id, enBlanco)); if $0.count > Self.tope { $0.removeFirst($0.count - Self.tope) } }
    }
    func de(_ id: String) -> [Bool] { lista.withLock { $0.filter { $0.id == id }.map(\.enBlanco) } }
    var cuantos: Int { lista.withLock { $0.count } }
    func vaciar() { lista.withLock { $0 = [] } }
}

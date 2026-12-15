import Foundation
import Security
import os

/// Las apps de cada consola (iCube, XeniOS, Olympus, DukeX, nxnative, Delta) juntan sus partidas con la TV por su cuenta
/// (ios/Engines/OrbitalPartidas). Para eso necesitan saber dónde está tu TV y con qué llave hablarle: Orbital lo deja en el
/// llavero que comparten (grupo `accessGroup`, el mismo formato que `TVLink`). Solo en Ultra y con la TV conectada; al
/// desconectarla se borra. Un App Group no sirve: el perfil de cada app tendría que pedirlo a Apple una por una.
public enum EngineLink {
    public static let accessGroup = "B7KRCF776Z.mx.iracheta.orbital.partidas"
    static let service = "mx.iracheta.orbital.partidas", account = "tv"

    /// Lo que se guarda: para las pruebas.
    public static func payload(base: URL?, key: String) -> Data? {
        guard let base, !key.isEmpty else { return nil }
        return try? JSONSerialization.data(withJSONObject: ["base": base.absoluteString, "key": key], options: [.sortedKeys])
    }

    /// La demostración no publica (apaga esto al arrancar): su TV es de mentira y sobrescribía la TV de partidas de mentira
    /// de `-demo-partidas-tv` (y el llavero), así que los juegos nunca le hablaban (14 dic 2026, toques de Kirby).
    public static var publica: Bool {
        get { demo.withLock { $0.publica } }
        set { demo.withLock { $0.publica = newValue } }
    }
    /// Lo de la demostración (`publica`, `enMemoria`) tras un candado: lo pone el hilo principal y lo leen tareas aparte
    /// (trinquete AR6: sin `nonisolated(unsafe)`; ronda 7 de Partidas, 14 dic 2026).
    private struct Demo: Sendable { var publica = true; var enMemoria: (@Sendable () -> [(String, Data)])? }
    private static let demo = OSAllocatedUnfairLock(initialState: Demo())

    public static func publish(base: URL?, key: String) {
        guard publica else { return }
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service,
                                    kSecAttrAccount as String: account, kSecAttrAccessGroup as String: accessGroup]
        guard let data = payload(base: base, key: key) else { SecItemDelete(query as CFDictionary); return }
        var read = query
        read[kSecReturnData as String] = true
        var out: CFTypeRef?
        if SecItemCopyMatching(read as CFDictionary, &out) == errSecSuccess, out as? Data == data { return }
        if SecItemUpdate(query as CFDictionary, [kSecValueData as String: data] as CFDictionary) == errSecItemNotFound {
            var add = query
            add[kSecValueData as String] = data
            add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
            SecItemAdd(add as CFDictionary, nil)
        }
    }

    /// Cómo dejó cada app de consola su partida la última vez que la juntó con la TV (`PartidaEstado` en
    /// ios/Engines/OrbitalPartidas), por id de partida. Lo que no se pudo leer no aparece.
    public struct SaveState: Decodable, Equatable, Sendable {
        public let aqui: String
        public let acordada: String
        public let nota: String
        public let fecha: Double
        /// Fase 6: lo último que dijo la TV (su huella y cuándo cambió allá) y cuándo se jugó aquí. nil en apps de antes.
        public var tv: String?
        public var tvFecha: Double?
        public var jugada: Double?

        public init(aqui: String, acordada: String, nota: String, fecha: Double, tv: String? = nil, tvFecha: Double? = nil,
                    jugada: Double? = nil) {
            self.aqui = aqui; self.acordada = acordada; self.nota = nota; self.fecha = fecha
            self.tv = tv; self.tvFecha = tvFecha; self.jugada = jugada
        }
    }

    static let stateAccountPrefix = "estado."

    public static func saveStates() -> [String: SaveState] { decode(sharedItems()) }

    /// Partidas y bajadas con una sola lectura del llavero. Tarda (SecItem): se llama fuera del hilo principal, desde
    /// `GameStates` de la app; las pantallas solo leen lo que este dejó en memoria.
    public static func states() -> (saves: [String: SaveState], downloads: [String: DownloadState]) {
        let items = sharedItems()
        return (decode(items), decodeDownloads(items))
    }

    /// NB4: cómo va la bajada de cada juego (`BajadaEstado` en ios/Engines/OrbitalPartidas), por id del iPhone
    /// (`PhoneGame.id`). La escribe la app de la consola que baja (o Orbital, para XeniOS y Delta).
    public struct DownloadState: Decodable, Equatable, Sendable {
        public let version: String
        public let bajado: Int64
        public let total: Int64
        public let nota: String
        public let fecha: Double

        public init(version: String = "", bajado: Int64, total: Int64, nota: String, fecha: Double = 0) {
            self.version = version; self.bajado = bajado; self.total = total; self.nota = nota; self.fecha = fecha
        }

        public var fraction: Double { total > 0 ? min(1, Double(bajado) / Double(total)) : 0 }
        /// Se está bajando, en pausa o esperando red: el juego todavía no se puede jugar aquí.
        /// «preparando»: la TV calcula la huella del juego la primera vez; Orbital vuelve a pedirlo solo.
        public var inProgress: Bool { ["bajando", "pausa", "sin red", "preparando", "espera wifi"].contains(nota) && !abandoned }
        /// «preparando» que nadie renueva: Orbital vuelve a pedir la lista cada 5 s y reescribe la fecha; si pasó más de un
        /// minuto, se cerró la app o dejó de esperar. Ya no es «en curso» sino un problema con «Reintentar».
        var abandoned: Bool { nota == "preparando" && fecha > 0 && Date().timeIntervalSince1970 - fecha > 60 }
        /// Detenida: hay que tocar «Reanudar» (pausa tuya o se cortó la red).
        public var stopped: Bool { nota == "pausa" || nota == "sin red" || nota == "espera wifi" }

        /// Fase 3: lo que salió mal, con nombre, para que la ficha diga qué pasó y qué hacer. nil: nada salió mal.
        /// `noCloud`: fuera de casa sin la TV y sin llegar a tu OneDrive (fase 8).
        public enum Issue: String, Sendable, Equatable { case noNetwork, tvDown, changed, incomplete, noSpace, failed, noCloud }
        public var issue: Issue? {
            switch nota {
            case "sin red", "sin conexión": .noNetwork
            case "sin TV": .tvDown
            case "sin nube": .noCloud
            case "cambió": .changed
            case "incompleto": .incomplete
            case "sin espacio": .noSpace
            default: nota.hasPrefix("falló") || abandoned ? .failed : nil
            }
        }
    }

    static let downloadAccountPrefix = "bajada."

    public static func downloadStates() -> [String: DownloadState] { decodeDownloads(sharedItems()) }

    static func decodeDownloads(_ items: [(String, Data)]) -> [String: DownloadState] {
        var states: [String: DownloadState] = [:]
        for (account, data) in items where account.hasPrefix(downloadAccountPrefix) {
            if let state = try? JSONDecoder().decode(DownloadState.self, from: data) {
                states[String(account.dropFirst(downloadAccountPrefix.count))] = state
            }
        }
        return states
    }

    /// La demostración: lo que las apps de consola dejarían en el llavero compartido viene de memoria (`TVLink.memoria` de
    /// OrbitalPartidas) y el llavero nunca se lee (ronda 4 de la revisión del 14 dic 2026). `@Sendable`: se llama fuera del
    /// hilo principal (`GameStates.readSnapshot`); sin la marca, el cierre que pone la demo desde el hilo principal quedaba
    /// atado a él y la app se cerraba al «Usar esta partida» (caso 3 de Kirby, 14 dic 2026).
    public static var enMemoria: (@Sendable () -> [(String, Data)])? {
        get { demo.withLock { $0.enMemoria } }
        set { demo.withLock { $0.enMemoria = newValue } }
    }

    static func sharedItems() -> [(String, Data)] {
        if let enMemoria { return enMemoria() }
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service,
                                    kSecAttrAccessGroup as String: accessGroup, kSecMatchLimit as String: kSecMatchLimitAll,
                                    kSecReturnAttributes as String: true, kSecReturnData as String: true]
        var out: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &out) == errSecSuccess, let items = out as? [[String: Any]] else { return [] }
        return items.compactMap { item in
            guard let account = item[kSecAttrAccount as String] as? String, let data = item[kSecValueData as String] as? Data
            else { return nil }
            return (account, data)
        }
    }

    static func decode(_ items: [(String, Data)]) -> [String: SaveState] {
        var states: [String: SaveState] = [:]
        for (account, data) in items where account.hasPrefix(stateAccountPrefix) {
            if let state = try? JSONDecoder().decode(SaveState.self, from: data) {
                states[String(account.dropFirst(stateAccountPrefix.count))] = state
            }
        }
        return states
    }
}

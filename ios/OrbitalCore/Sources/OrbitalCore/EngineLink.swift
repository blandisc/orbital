import Foundation
import Security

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

    public static func publish(base: URL?, key: String) {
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
    }

    static let stateAccountPrefix = "estado."

    public static func saveStates() -> [String: SaveState] {
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service,
                                    kSecAttrAccessGroup as String: accessGroup, kSecMatchLimit as String: kSecMatchLimitAll,
                                    kSecReturnAttributes as String: true, kSecReturnData as String: true]
        var out: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &out) == errSecSuccess, let items = out as? [[String: Any]] else { return [:] }
        return decode(items.compactMap { item in
            guard let account = item[kSecAttrAccount as String] as? String, let data = item[kSecValueData as String] as? Data
            else { return nil }
            return (account, data)
        })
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

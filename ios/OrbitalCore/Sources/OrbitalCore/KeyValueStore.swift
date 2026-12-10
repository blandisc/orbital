import Foundation

/// Almacén de pares clave–valor para ajustes y cachés pequeñas (en la app, `UserDefaults`).
public protocol KeyValueStore: Sendable {
    func data(_ key: String) -> Data?
    func set(_ key: String, data: Data?)
    /// Las claves que empiezan así (para limpiar lo de antes de un tope, `BoundedKeys`); nil si el almacén no sabe listar.
    func keys(prefix: String) -> [String]?
}

public extension KeyValueStore {
    func keys(prefix: String) -> [String]? { nil }
}

extension KeyValueStore {
    /// Un valor guardado como JSON; nil si no hay o si cambió de forma (se vuelve a armar).
    public func decoded<T: Decodable>(_ type: T.Type, _ key: String) -> T? {
        guard let data = data(key) else { return nil }
        do { return try JSONDecoder().decode(type, from: data) } catch { return nil }
    }
    /// Lo guarda como JSON; nil lo borra. Si no se pudo armar el JSON no escribe nada: lo guardado antes se queda (antes lo
    /// borraba y un valor raro te dejaba sin lo que tenías).
    public func setEncoded<T: Encodable>(_ key: String, _ value: T?) {
        guard let value else { return set(key, data: nil) }
        do { set(key, data: try JSONEncoder().encode(value)) } catch { Log.swallowed(error, where: "setEncoded \(key)") }
    }
}

public final class InMemoryKeyValueStore: KeyValueStore, @unchecked Sendable {
    private let lock = NSLock()
    private var values: [String: Data] = [:]
    public init() {}
    public func data(_ key: String) -> Data? { lock.withLock { values[key] } }
    public func set(_ key: String, data: Data?) { lock.withLock { values[key] = data } }
    public func keys(prefix: String) -> [String]? { lock.withLock { values.keys.filter { $0.hasPrefix(prefix) } } }
}

public final class UserDefaultsKeyValueStore: KeyValueStore, @unchecked Sendable {
    private let defaults: UserDefaults
    private let prefix: String
    public init(defaults: UserDefaults = .standard, prefix: String = "orbital.") { self.defaults = defaults; self.prefix = prefix }
    public func data(_ key: String) -> Data? { defaults.data(forKey: prefix + key) }
    public func set(_ key: String, data: Data?) {
        defaults.set(data, forKey: prefix + key)
        noteKey(key, present: data != nil)
    }
    /// Del índice propio de claves, no de `dictionaryRepresentation()` (que copia TODO UserDefaults, incluido lo del sistema,
    /// en cada llamada; rapidez, 9 dic 2026).
    public func keys(prefix p: String) -> [String]? {
        lock.withLock { loadedKeys().filter { $0.hasPrefix(p) } }
    }

    // El índice: se arma una sola vez con lo que ya había (la única lectura completa) y luego se lleva al guardar o borrar.
    private let lock = NSLock()
    private var known: Set<String>?
    private var indexKey: String { prefix + "__keys" }

    private func loadedKeys() -> Set<String> {
        if let known { return known }
        let found: Set<String>
        if let saved = defaults.stringArray(forKey: indexKey) { found = Set(saved) }
        else {
            found = Set(defaults.dictionaryRepresentation().keys.filter { $0.hasPrefix(prefix) && $0 != indexKey }.map { String($0.dropFirst(prefix.count)) })
            defaults.set(Array(found), forKey: indexKey)
        }
        known = found
        return found
    }

    private func noteKey(_ key: String, present: Bool) {
        lock.withLock {
            var keys = loadedKeys()
            let changed = present ? keys.insert(key).inserted : keys.remove(key) != nil
            guard changed else { return }
            known = keys
            defaults.set(Array(keys), forKey: indexKey)
        }
    }
}

import Foundation
import Security
import os


/// Dónde está tu TV y con qué llave se le habla. Lo escribe Orbital en la carpeta que comparte con las apps de cada consola.
public struct TVLink: Codable, Sendable, Equatable {
    public let base: String
    public let key: String
    public init(base: String, key: String) { self.base = base; self.key = key }

    /// El llavero que comparten Orbital y las apps de cada consola (mismo equipo; el perfil del equipo lo permite sin pedir
    /// nada a Apple, a diferencia de un App Group). Ver `EngineLink` en OrbitalCore: escribe aquí lo mismo.
    public static let accessGroup = "B7KRCF776Z.mx.iracheta.orbital.partidas"
    static let service = "mx.iracheta.orbital.partidas", account = "tv"

    static var query: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service,
         kSecAttrAccount as String: account, kSecAttrAccessGroup as String: accessGroup]
    }

    /// La demostración de Orbital: la TV vive solo en memoria y el llavero compartido (que leen las apps de consola) nunca se
    /// lee ni se escribe (ronda 3 de la revisión del 14 dic 2026: la demo escribía ahí y, sin su TV de mentira, usaba la tuya).
    /// Las tres se tocan desde el hilo principal, la cola de las bajadas y la lectura de Orbital: todas con el mismo candado
    /// (rondas 5 y 6).
    public static var soloEnMemoria: Bool {
        get { demo.withLock { $0.solo } }
        set { demo.withLock { $0.solo = newValue } }
    }
    public static var enMemoria: TVLink? {
        get { demo.withLock { $0.tv } }
        set { demo.withLock { $0.tv = newValue } }
    }
    /// Con `soloEnMemoria`, lo que iría al llavero compartido (`estado.<id>`, `bajada.<juego>`), por cuenta, en una copia. De
    /// solo lectura: se escribe con `guardar` (una cuenta a la vez, con el candado), nunca reemplazándola entera (ronda 6: un
    /// `memoria[c] = x` desde fuera era leer, cambiar y escribir sin candado, y perdía lo que otro hilo guardó en medio).
    public static var memoria: [String: Data] { demo.withLock { $0.memoria } }
    /// Para las pruebas: la memoria de la demo, vacía.
    static func vaciarMemoria() { demo.withLock { $0.memoria = [:] } }
    private struct Demo: Sendable { var solo = false; var tv: TVLink?; var memoria: [String: Data] = [:] }
    private static let demo = OSAllocatedUnfairLock(initialState: Demo())
    /// Con `soloEnMemoria`, en lugar de la carpeta compartida (`CarpetaCompartida.juegos`): sus hermanas (`Elecciones/`,
    /// `Fotos/`) caen al lado. En el simulador: `<contenedor de Orbital>/tmp/orbital-demo/Juegos`.
    public static var carpetaDeLaDemo: URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("orbital-demo/Juegos", isDirectory: true)
    }

    /// Una cuenta del llavero compartido (o de la memoria, en la demo).
    static func leer(cuenta: String) -> Data? {
        if soloEnMemoria { return demo.withLock { $0.memoria[cuenta] } }
        var q = query
        q[kSecAttrAccount as String] = cuenta
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var out: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess else { return nil }
        return out as? Data
    }

    static func guardar(cuenta: String, _ data: Data) {
        if soloEnMemoria { demo.withLock { $0.memoria[cuenta] = data }; return }
        var q = query
        q[kSecAttrAccount as String] = cuenta
        if SecItemUpdate(q as CFDictionary, [kSecValueData as String: data] as CFDictionary) == errSecItemNotFound {
            q[kSecValueData as String] = data
            q[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
            SecItemAdd(q as CFDictionary, nil)
        }
    }

    public static func load() -> TVLink? {
        if soloEnMemoria { return enMemoria }
        var q = query
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var out: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let data = out as? Data else { return nil }
        return try? JSONDecoder().decode(TVLink.self, from: data)
    }

    /// Lo llama Orbital cada vez que abre con la TV conectada (y con nil al desconectarla); en las pruebas, a mano.
    public static func save(_ link: TVLink?) {
        if soloEnMemoria { enMemoria = link; return }
        guard let link, let data = try? JSONEncoder().encode(link) else { SecItemDelete(query as CFDictionary); return }
        if SecItemUpdate(query as CFDictionary, [kSecValueData as String: data] as CFDictionary) == errSecItemNotFound {
            var add = query
            add[kSecValueData as String] = data
            add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock  // al salir en segundo plano también
            SecItemAdd(add as CFDictionary, nil)
        }
    }
}

/// Cómo quedó la partida de una app de consola después de juntarla, para que Orbital lo diga sin abrirla: la huella de
/// aquí, la última en que estuvo de acuerdo con la TV y qué pasó. Orbital lo lee del mismo llavero (`EngineLink.estados`).
public struct PartidaEstado: Codable, Sendable, Equatable {
    public let aqui: String
    public let acordada: String
    public let nota: String
    public let fecha: Double
    /// Fase 6: la huella que tenía la TV la última vez que se le preguntó, cuándo cambió allá y cuándo se jugó aquí por
    /// última vez (la fecha de los archivos). nil en las apps de antes.
    public var tv: String?
    public var tvFecha: Double?
    public var jugada: Double?

    public init(aqui: String, acordada: String, nota: String, fecha: Double, tv: String? = nil, tvFecha: Double? = nil,
                jugada: Double? = nil) {
        self.aqui = aqui; self.acordada = acordada; self.nota = nota; self.fecha = fecha
        self.tv = tv; self.tvFecha = tvFecha; self.jugada = jugada
    }

    static func account(_ id: String) -> String { "estado.\(id)" }

    /// Lo último que se dejó de esta partida (nil si nunca).
    public static func leer(_ id: String) -> PartidaEstado? {
        TVLink.leer(cuenta: account(id)).flatMap { try? JSONDecoder().decode(PartidaEstado.self, from: $0) }
    }

    public func save(_ id: String) {
        guard let data = try? JSONEncoder().encode(self) else { return }
        TVLink.guardar(cuenta: Self.account(id), data)
    }
}

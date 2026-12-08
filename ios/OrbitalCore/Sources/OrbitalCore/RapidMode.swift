import Foundation
import Security

/// El modo rápido (JT-B, 2 dic 2026): Orbital prepara los juegos de Xbox (DukeX…) sin pasar por
/// StikDebug. Solo en Ultra y en el iPhone. Para eso necesita tres cosas: el archivo de emparejamiento (lo deja nuestro
/// StikDebug en el llavero compartido, o se importa en Ajustes › Juegos), la VPN local de StikDebug prendida y wifi.
/// Aquí vive qué falta y cuál es su arreglo; quien mira el aparato (la app) solo responde las preguntas.
public enum RapidMode {
    /// Si una dirección IPv4 (en orden normal, 10.7.0.1 = 0x0A070001) es la de la VPN del modo rápido: StikDebug y Orbital
    /// usan 10.7.0.x. Otras VPN o interfaces del sistema no cuentan.
    public static func isRapidTunnel(ipv4: UInt32) -> Bool { ipv4 & 0xFFFF_FF00 == 0x0A07_0000 }

    /// Lo que la app averigua del aparato.
    public struct Conditions: Equatable, Sendable {
        public var paired: Bool
        public var vpn: Bool
        public var wifi: Bool
        public init(paired: Bool, vpn: Bool, wifi: Bool) { self.paired = paired; self.vpn = vpn; self.wifi = wifi }
    }

    /// Lo que falta, en el orden en que se arregla: sin emparejar no sirve prender la VPN, y sin wifi la VPN no llega.
    public enum Problem: String, CaseIterable, Sendable, Equatable {
        case notPaired, noWiFi, noVPN

        /// El arreglo de cada problema: un problema siempre trae su arreglo.
        public var fix: Fix {
            switch self {
            case .notPaired: .pairWithPIN
            case .noWiFi: .openWiFi
            case .noVPN: .openStikDebug
            }
        }
    }

    /// `pairWithPIN` (SD-A) es el arreglo normal; `importPairing` (el archivo de StikDebug) queda como segunda opción.
    public enum Fix: String, Sendable, Equatable { case pairWithPIN, importPairing, openWiFi, openStikDebug }

    public enum State: Equatable, Sendable {
        /// Esta edición o este aparato no lo trae (Plus, App Store, iPad, Mac): no se muestra nada.
        case notIncluded
        case ready
        case problem(Problem)
    }

    public static func state(edition: Edition, onMac: Bool, conditions: Conditions) -> State {
        guard edition == .ultra, !onMac else { return .notIncluded }
        if !conditions.paired { return .problem(.notPaired) }
        if !conditions.wifi { return .problem(.noWiFi) }
        if !conditions.vpn { return .problem(.noVPN) }
        return .ready
    }

    // MARK: - El archivo de emparejamiento (una credencial: solo en el llavero compartido, nunca en bitácoras)

    static let pairingAccount = "modo-rapido.emparejamiento"

    /// Parece un archivo de emparejamiento: un plist con contenido. El de StikDebug es RPPairing (sus llaves cambian por
    /// versión); el motor lo lee de verdad (`rp_pairing_file_from_bytes`) al prender el modo rápido.
    public static func isPairingFile(_ data: Data) -> Bool {
        do {
            let plist = try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
            return !(plist ?? [:]).isEmpty
        } catch { return false }
    }

    private static var pairingQuery: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: EngineLink.service,
         kSecAttrAccount as String: pairingAccount, kSecAttrAccessGroup as String: EngineLink.accessGroup]
    }

    public static func pairingFile() -> Data? {
        var read = pairingQuery
        read[kSecReturnData as String] = true
        var out: CFTypeRef?
        return SecItemCopyMatching(read as CFDictionary, &out) == errSecSuccess ? out as? Data : nil
    }

    /// Guarda el archivo si es válido. Devuelve si quedó guardado.
    @discardableResult public static func savePairingFile(_ data: Data) -> Bool {
        guard isPairingFile(data) else { return false }
        if SecItemUpdate(pairingQuery as CFDictionary, [kSecValueData as String: data] as CFDictionary) == errSecSuccess { return true }
        var add = pairingQuery
        add[kSecValueData as String] = data
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        return SecItemAdd(add as CFDictionary, nil) == errSecSuccess
    }
}

#if !targetEnvironment(macCatalyst)
import NetworkExtension
#endif
import Foundation
import os

/// VP-2 (Fernando, 7 dic 2026): Orbital prende su propia VPN local (la extensión `OrbitalVPN`) solo mientras prepara un juego
/// con el modo rápido, y la apaga al terminar. Así ya no hace falta abrir LocalDevVPN. La primera vez iOS pregunta si se agrega
/// la configuración de VPN; después solo se ve el ícono «VPN» unos segundos.
///
/// iOS deja una VPN a la vez: si Tailscale estaba prendido, se apaga mientras tanto (VP-4: al terminar se avisa para volver a
/// prenderlo). Sin la extensión (Plus, App Store, la Mac, el simulador sin ella) no hace nada y el modo rápido sigue pidiendo
/// la VPN de StikDebug, como antes.
@MainActor enum LocalTunnel {
    private static let log = Logger(subsystem: "mx.iracheta.orbital", category: "vpn")
    static let extensionID = "mx.iracheta.orbital.vpn"

    /// Si la app trae la extensión (solo Ultra en el iPhone: el paso de project.yml la quita en lo demás).
    nonisolated static var available: Bool {
        #if targetEnvironment(macCatalyst)
        false
        #else
        guard let plugins = Bundle.main.builtInPlugInsURL else { return false }
        return FileManager.default.fileExists(atPath: plugins.appendingPathComponent("OrbitalVPN.appex").path)
        #endif
    }

    /// Si al prender la nuestra había otra VPN (Tailscale) prendida: al apagar, se avisa.
    private(set) static var replacedAnother = false
    static func forgetReplaced() { replacedAnother = false }

    /// Prende la VPN de Orbital y espera a que conecte (máximo 8 s). true si quedó prendida.
    static func up() async -> Bool {
        #if targetEnvironment(macCatalyst)
        return false
        #else
        guard available else { return false }
        do {
            let manager = try await manager()
            if manager.connection.status == .connected { return true }
            replacedAnother = RapidModeProbe.vpnUp()   // otra VPN prendida (no la nuestra, que está apagada)
            try manager.connection.startVPNTunnel()
            for _ in 0..<32 {
                if manager.connection.status == .connected { return true }
                try await Task.sleep(for: .milliseconds(250))
            }
            log.error("La VPN de Orbital no conectó a tiempo"); RapidLaunch.trace("VPN de Orbital: no conectó en 8 s (estado \(manager.connection.status.rawValue))")
            return false
        } catch {
            log.error("La VPN de Orbital no prendió: \(error.localizedDescription, privacy: .public)"); RapidLaunch.trace("VPN de Orbital: error \(error.localizedDescription)")
            return false
        }
        #endif
    }

    /// Apaga la VPN de Orbital (si la prendimos).
    static func down() async {
        #if !targetEnvironment(macCatalyst)
        guard available, let manager = try? await existing() else { return }
        manager.connection.stopVPNTunnel()
        #endif
    }

    #if !targetEnvironment(macCatalyst)
    /// La configuración guardada; la primera vez se crea (iOS pide permiso: «Orbital quiere agregar configuraciones de VPN»).
    private static func manager() async throws -> NETunnelProviderManager {
        if let found = try await existing() {
            if !found.isEnabled { found.isEnabled = true; try await found.saveToPreferences(); try await found.loadFromPreferences() }
            return found
        }
        let manager = NETunnelProviderManager()
        let proto = NETunnelProviderProtocol()
        proto.providerBundleIdentifier = extensionID
        proto.serverAddress = "Este iPhone"   // lo que se ve en Ajustes › VPN
        manager.protocolConfiguration = proto
        manager.localizedDescription = "Orbital · modo rápido"
        manager.isEnabled = true
        try await manager.saveToPreferences()
        try await manager.loadFromPreferences()   // Apple: sin esto, el primer arranque falla
        return manager
    }

    private static func existing() async throws -> NETunnelProviderManager? {
        try await NETunnelProviderManager.loadAllFromPreferences().first {
            ($0.protocolConfiguration as? NETunnelProviderProtocol)?.providerBundleIdentifier == extensionID
        }
    }
    #endif
}

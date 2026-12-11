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

    /// Deja la configuración lista ANTES de jugar (al emparejar o al abrir «Modo rápido»): así la pregunta de iOS («Orbital
    /// quiere agregar configuraciones de VPN») nunca sale en pleno telón, donde se comía los 8 s de espera (10 dic 2026).
    static func install() async {
        #if !targetEnvironment(macCatalyst)
        guard available else { return }
        do { _ = try await manager() } catch { log.error("No se pudo instalar la VPN de Orbital: \(error.localizedDescription, privacy: .public)") }
        #endif
    }

    /// Si la configuración ya está (no pregunta nada).
    static func installed() async -> Bool {
        #if targetEnvironment(macCatalyst)
        return false
        #else
        guard available else { return false }
        return ((try? await existing()) ?? nil) != nil
        #endif
    }

    /// Prende la VPN de Orbital y espera a que conecte (máximo 8 s). true si quedó prendida.
    static func up() async -> Bool {
        #if targetEnvironment(macCatalyst)
        return false
        #else
        guard available else { return false }
        do {
            let manager = try await manager()
            let connection = manager.connection
            // Si se estaba apagando (jugaste otra vez enseguida), primero se espera a que termine: si no, iOS rechaza el arranque.
            if connection.status == .disconnecting { _ = await wait(connection, for: [.disconnected, .invalid], upTo: .seconds(3)) }
            if connection.status == .connected { return true }
            replacedAnother = RapidModeProbe.otherVPNUp()   // otra VPN prendida (Tailscale): iOS la apaga al prender la nuestra
            try connection.startVPNTunnel()
            if await wait(connection, for: [.connected], upTo: .seconds(8)) { return true }
            log.error("La VPN de Orbital no conectó a tiempo"); RapidLaunch.trace("VPN de Orbital: no conectó en 8 s (estado \(connection.status.rawValue))")
            return false
        } catch {
            log.error("La VPN de Orbital no prendió: \(error.localizedDescription, privacy: .public)"); RapidLaunch.trace("VPN de Orbital: error \(error.localizedDescription)")
            return false
        }
        #endif
    }

    /// Apaga la VPN de Orbital (si la prendimos) y espera a que quede apagada (máximo 3 s).
    static func down() async {
        #if !targetEnvironment(macCatalyst)
        guard available, let manager = try? await existing() else { return }
        manager.connection.stopVPNTunnel()
        _ = await wait(manager.connection, for: [.disconnected, .invalid], upTo: .seconds(3))
        #endif
    }

    #if !targetEnvironment(macCatalyst)
    /// Espera a que la conexión llegue a uno de esos estados, por aviso de iOS (no preguntando cada 250 ms).
    private static func wait(_ connection: NEVPNConnection, for states: Set<NEVPNStatus>, upTo limit: Duration) async -> Bool {
        if states.contains(connection.status) { return true }
        let watcher = Task { () -> Bool in
            for await _ in NotificationCenter.default.notifications(named: .NEVPNStatusDidChange, object: connection) {
                if states.contains(connection.status) { return true }
            }
            return false
        }
        let timer = Task { try? await Task.sleep(for: limit); watcher.cancel() }
        let reached = await watcher.value
        timer.cancel()
        return reached || states.contains(connection.status)
    }
    #endif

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

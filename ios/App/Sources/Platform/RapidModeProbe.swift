import Darwin
import Foundation
import Network
import OrbitalCore

/// Mira el aparato para el modo rápido (JT-B): ¿hay archivo de emparejamiento, wifi y la VPN local de StikDebug prendida?
/// Lo que significa cada respuesta vive en `RapidMode` (OrbitalCore). `-demo-rapid ok|sin-vpn|sin-wifi|sin-emparejar`
/// fija la respuesta para las capturas y las pruebas de interfaz.
enum RapidModeProbe {
    static func conditions() async -> RapidMode.Conditions {
        if let demo = Demo.value(after: "-demo-rapid") {
            return RapidMode.Conditions(paired: demo != "sin-emparejar" || PinPairingRunner.demoPaired, vpn: demo != "sin-vpn", wifi: demo != "sin-wifi")
        }
        return RapidMode.Conditions(paired: RapidMode.pairingFile() != nil, vpn: vpnUp() || LocalTunnel.available, wifi: await wifi())
    }

    /// Sin esperar: sin wifi todavía (se supone que sí). Lo que pinta la sección de inmediato.
    static func quickState() -> RapidMode.State {
        let conditions: RapidMode.Conditions
        if let demo = Demo.value(after: "-demo-rapid") {
            conditions = RapidMode.Conditions(paired: demo != "sin-emparejar" || PinPairingRunner.demoPaired, vpn: demo != "sin-vpn", wifi: demo != "sin-wifi")
        } else {
            conditions = RapidMode.Conditions(paired: RapidMode.pairingFile() != nil, vpn: vpnUp() || LocalTunnel.available, wifi: true)
        }
        return RapidMode.state(edition: Edition.bundled(), onMac: ProcessInfo.onMac, conditions: conditions)
    }

    static func state() async -> RapidMode.State {
        RapidMode.state(edition: Edition.bundled(), onMac: ProcessInfo.onMac, conditions: await conditions())
    }

    /// VP-2: con la VPN propia de Orbital (`LocalTunnel`) la VPN ya no falta: Orbital la prende al jugar.
    /// La VPN de StikDebug (LocalDevVPN) es una interfaz `utun` encendida con dirección IPv4, como la revisa StikDebug.
    static func vpnUp() -> Bool {
        var first: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&first) == 0 else { return false }
        defer { freeifaddrs(first) }
        var current = first
        while let interface = current {
            defer { current = interface.pointee.ifa_next }
            if String(cString: interface.pointee.ifa_name).hasPrefix("utun"), interface.pointee.ifa_flags & UInt32(IFF_UP) != 0,
               let address = interface.pointee.ifa_addr, address.pointee.sa_family == UInt8(AF_INET) {
                // Solo cuenta la VPN del modo rápido (la de StikDebug o la de Orbital, ambas en 10.7.0.x): iOS trae otras
                // interfaces utun con IPv4 (8 dic 2026: con todo apagado contaba como prendida y Orbital no prendía la suya).
                let ipv4 = address.withMemoryRebound(to: sockaddr_in.self, capacity: 1) { $0.pointee.sin_addr.s_addr }
                if RapidMode.isRapidTunnel(ipv4: UInt32(bigEndian: ipv4)) { return true }
            }
        }
        return false
    }

    /// Si hay OTRA VPN prendida (Tailscale, la del trabajo): una `utun` con IPv4 fuera de 10.7.0.x y fuera de las de iOS
    /// (169.254.x, sin dirección). Para avisar al terminar que se apagó mientras tanto (VP-4; antes `vpnUp()` solo veía
    /// la del modo rápido y el aviso nunca salía, 10 dic 2026).
    static func otherVPNUp() -> Bool {
        var first: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&first) == 0 else { return false }
        defer { freeifaddrs(first) }
        var current = first
        while let interface = current {
            defer { current = interface.pointee.ifa_next }
            let name = String(cString: interface.pointee.ifa_name)
            guard name.hasPrefix("utun") || name.hasPrefix("ipsec"), interface.pointee.ifa_flags & UInt32(IFF_UP) != 0,
                  let address = interface.pointee.ifa_addr, address.pointee.sa_family == UInt8(AF_INET) else { continue }
            let ipv4 = UInt32(bigEndian: address.withMemoryRebound(to: sockaddr_in.self, capacity: 1) { $0.pointee.sin_addr.s_addr })
            if RapidMode.isRapidTunnel(ipv4: ipv4) || ipv4 >> 16 == 0xA9FE || ipv4 == 0 { continue }   // la nuestra, enlace local
            return true
        }
        return false
    }

    static func wifi() async -> Bool {
        await withCheckedContinuation { done in
            let monitor = NWPathMonitor(requiredInterfaceType: .wifi)
            // Responde solo la primera vez: el monitor puede avisar dos veces antes de cancelarse.
            monitor.pathUpdateHandler = { path in
                guard monitor.pathUpdateHandler != nil else { return }
                monitor.pathUpdateHandler = nil
                monitor.cancel()
                done.resume(returning: path.status == .satisfied)
            }
            monitor.start(queue: DispatchQueue(label: "mx.iracheta.orbital.modo-rapido"))
        }
    }
}

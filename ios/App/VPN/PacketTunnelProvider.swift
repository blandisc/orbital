import NetworkExtension

/// VP-1 (Fernando, 7 dic 2026: «completa todo lo que creas necesario para una experiencia súper integrada»): la VPN local de
/// Orbital Ultra, para que el modo rápido ya no pida abrir LocalDevVPN. No es una VPN de verdad: no sale nada a internet.
/// Solo existe la ruta a `10.7.0.1` (la dirección que usa el motor OrbitalJIT para hablar con el propio iPhone) y cada
/// paquete IPv4 que entra se devuelve con el origen y el destino volteados. Escrito de cero (la idea es la de LocalDevVPN,
/// jkcoxson, MIT con crédito); ver docs/producto/emulacion-iphone/vpn-dentro-de-orbital.md.
final class PacketTunnelProvider: NEPacketTunnelProvider {
    static let deviceAddress = "10.7.0.1"
    static let tunnelAddress = "10.7.0.0"

    override func startTunnel(options: [String: NSObject]?, completionHandler: @escaping (Error?) -> Void) {
        let settings = NEPacketTunnelNetworkSettings(tunnelRemoteAddress: Self.deviceAddress)
        let ipv4 = NEIPv4Settings(addresses: [Self.tunnelAddress], subnetMasks: ["255.255.255.0"])
        // Solo la ruta al propio iPhone: lo demás (internet, la TV) sigue por donde iba.
        ipv4.includedRoutes = [NEIPv4Route(destinationAddress: Self.deviceAddress, subnetMask: "255.255.255.255")]
        ipv4.excludedRoutes = []
        settings.ipv4Settings = ipv4
        settings.mtu = 1500
        setTunnelNetworkSettings(settings) { [weak self] error in
            completionHandler(error)
            if error == nil { self?.bounce() }
        }
    }

    override func stopTunnel(with reason: NEProviderStopReason, completionHandler: @escaping () -> Void) { completionHandler() }

    /// Lee paquetes y los regresa volteados, sin fin mientras el túnel viva.
    private func bounce() {
        packetFlow.readPackets { [weak self] packets, protocols in
            guard let self else { return }
            let back = packets.map(Self.swapped)
            self.packetFlow.writePackets(back, withProtocols: protocols)
            self.bounce()
        }
    }

    /// Voltea origen y destino de un paquete IPv4 (bytes 12–15 y 16–19). Los checksums no cambian: la suma es la misma.
    static func swapped(_ packet: Data) -> Data {
        guard packet.count >= 20, packet.first.map({ $0 >> 4 }) == 4 else { return packet }
        var bytes = [UInt8](packet)
        for i in 0..<4 { bytes.swapAt(12 + i, 16 + i) }
        return Data(bytes)
    }
}

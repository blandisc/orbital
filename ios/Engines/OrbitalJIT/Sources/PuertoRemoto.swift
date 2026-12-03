import Foundation
import Network

/// En qué puerto escucha el emparejamiento remoto del iPhone dentro de la VPN local de StikDebug (10.7.0.1). Se busca por
/// Bonjour (`_remotepairing._tcp`), prefiriendo la interfaz de loopback; sin respuesta, el de siempre, 49152.
/// Tomado de StikDebug (`RemotePairingPortResolver`, commit 63713ea), sin el puerto manual ni otros aparatos.
final class PuertoRemoto {
    static let ip = "10.7.0.1"
    static let deRespaldo: UInt16 = 49152

    private let cola = DispatchQueue(label: "mx.iracheta.orbital.jit.puerto")
    private let listo = DispatchSemaphore(value: 0)
    private var browser: NWBrowser?
    private var conexion: NWConnection?
    private var elegido: NWEndpoint?
    private var elegidoLoopback = false
    private var puerto: UInt16?
    private var terminado = false

    static func buscar(tope: TimeInterval = 5) -> UInt16 {
        let buscador = PuertoRemoto()
        buscador.cola.async { buscador.empezar() }
        _ = buscador.listo.wait(timeout: .now() + tope)
        return buscador.cola.sync {
            buscador.terminar()
            return buscador.puerto ?? deRespaldo
        }
    }

    private func empezar() {
        guard !terminado else { return }
        let parametros = NWParameters.tcp
        parametros.includePeerToPeer = true
        let browser = NWBrowser(for: .bonjour(type: "_remotepairing._tcp", domain: "local."), using: parametros)
        self.browser = browser
        browser.browseResultsChangedHandler = { [weak self] resultados, _ in
            guard let self, !self.terminado else { return }
            let candidatos = resultados.compactMap { r -> (NWEndpoint, Bool)? in
                guard case .service = r.endpoint else { return nil }
                return (r.endpoint, r.interfaces.contains { $0.name.hasPrefix("lo") })
            }
            guard let mejor = candidatos.first(where: { $0.1 }) ?? candidatos.first,
                  self.elegido == nil || (!self.elegidoLoopback && mejor.1) else { return }
            self.elegido = mejor.0
            self.elegidoLoopback = mejor.1
            self.conexion?.cancel()
            let conexion = NWConnection(to: mejor.0, using: parametros)
            self.conexion = conexion
            conexion.pathUpdateHandler = { [weak self, weak conexion] path in
                guard let self, let conexion, self.conexion === conexion, !self.terminado, path.status == .satisfied else { return }
                self.anotar(conexion)
            }
            conexion.stateUpdateHandler = { [weak self, weak conexion] estado in
                guard let self, let conexion, self.conexion === conexion, !self.terminado else { return }
                switch estado {
                case .ready, .waiting: self.anotar(conexion)
                case .failed: self.terminar()
                default: break
                }
            }
            conexion.start(queue: self.cola)
        }
        browser.stateUpdateHandler = { [weak self] estado in if case .failed = estado { self?.terminar() } }
        browser.start(queue: cola)
    }

    private func anotar(_ conexion: NWConnection) {
        guard case .hostPort(_, let p) = conexion.currentPath?.remoteEndpoint, p.rawValue != 0 else { return }
        puerto = p.rawValue
        terminar()
    }

    private func terminar() {
        guard !terminado else { return }
        terminado = true
        browser?.cancel()
        conexion?.cancel()
        listo.signal()
    }
}

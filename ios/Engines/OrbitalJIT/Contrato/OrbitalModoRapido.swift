import Foundation

// El contrato entre Orbital y el motor del modo rápido (JT-B, 2 dic 2026). Lo compilan la app y el motor; los une el nombre
// de Objective-C del protocolo al cargar el motor (`InsideEngines.principal(of: "OrbitalJIT")`), así que no se renombra.
// Sin el motor (Plus, App Store, Mac, simulador, la CI) los juegos se abren con StikDebug, como antes.

/// Prepara una app de consola (DukeX…) para el modo rápido sin pasar por StikDebug: la abre en pausa, se le pega como
/// depurador, atiende sus pedidos de memoria hasta que se suelta sola y la deja al frente.
@objc(OrbitalModoRapido) public protocol OrbitalModoRapido: NSObjectProtocol {
    /// Versión del motor y de la librería que habla con el iPhone («OrbitalJIT 1 · idevice 63713ea»).
    var version: String { get }
    /// Corre en un hilo propio y tarda lo que tarde la app en soltarse (DukeX ~20 s); no bloquea al que llama.
    /// - `bundleID`: la app a abrir; `entorno`: variables para su proceso (p. ej. `ORBITAL_JUGAR=1`).
    /// - `emparejamiento`: el archivo de StikDebug (RPPairing). Es una credencial: el motor no lo escribe a ningún lado.
    /// - `paso`: avisos para el telón («tunel», «abierta», «preparando», «suelta»), en cualquier hilo.
    /// - `terminado`: nil si la app quedó lista; si no, el problema en una palabra («sin-vpn», «emparejamiento»,
    ///   «no-abre», «tiempo», «fallo: …»). Se llama una vez, en cualquier hilo.
    func preparar(bundleID: String, entorno: [String: String], emparejamiento: Data, tope: TimeInterval,
                  paso: @escaping (String) -> Void, terminado: @escaping (String?) -> Void)
}

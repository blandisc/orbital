import Foundation

/// La clase principal del motor (NSPrincipalClass): Orbital la crea con `InsideEngines.principal(of: "OrbitalJIT")` y la
/// usa por el contrato `OrbitalModoRapido`. Una preparación a la vez; si llega otra, la primera manda.
@objc(OrbitalJIT) public final class OrbitalJIT: NSObject, OrbitalModoRapido {
    public var version: String { "OrbitalJIT 7 · vigilante 5 s · emparejar con PIN · monta la imagen · latido de esta vez · idevice 63713ea" }
    /// Segundos sin respuesta del depurador antes de cerrar la app (Orbital no usa un motor que no lo diga).
    public var vigilante: TimeInterval { Vigilante.espera }

    private static let cola = DispatchQueue(label: "mx.iracheta.orbital.jit", qos: .userInitiated)
    private static let candado = NSLock()
    nonisolated(unsafe) private static var ocupado = false

    override public init() { super.init() }

    public func preparar(bundleID: String, entorno: [String: String], emparejamiento: Data, tope: TimeInterval,
                         paso: @escaping (String) -> Void, terminado: @escaping (String?) -> Void) {
        Self.candado.lock()
        if Self.ocupado { Self.candado.unlock(); terminado("fallo: ya hay una preparación en curso"); return }
        Self.ocupado = true
        Self.candado.unlock()

        Self.cola.async {
            let limite = Date().addingTimeInterval(tope)
            let pasos = Pasos(paso)   // siempre hacia adelante, también al reabrir
            // Si la app no se soltó (quedó detenida tras «D»), se cierra y se abre otra vez, una sola vez, si queda tiempo; antes,
            // Orbital deja otra vez el pedido en el buzón (`Pasos.reabrir`).
            let problema = Reabrir.correr(limite: limite, antes: {
                NSLog("OrbitalJIT: %@ no se soltó; se abre otra vez", bundleID)
                pasos.paso(Pasos.reabrir)
            }) { _ in
                var problema: String?
                do {
                    let dispositivo = Dispositivo(emparejamiento: emparejamiento)
                    try dispositivo.depurar(bundleID: bundleID, entorno: entorno, paso: pasos.paso) { pid, depurador, vigilante in
                        let canal = CanalReal(dispositivo: dispositivo, depurador: depurador, latido: vigilante.latido)
                        let r = Guion.correr(Self.guion, pid: pid, canal: canal, tope: limite, latido: vigilante.latido,
                                             enMarcha: vigilante.enMarcha)
                        problema = r.error
                        if let e = r.error {
                            NSLog("OrbitalJIT: %@ tras %d pausas. %@", e, r.pausas, r.ultimas.suffix(8).joined(separator: " | "))
                        } else {
                            NSLog("OrbitalJIT: %@ suelta tras %d pausas", bundleID, r.pausas)
                        }
                        return r.error == nil && r.suelta
                    }
                } catch let fallo as Dispositivo.Fallo {
                    NSLog("OrbitalJIT: %@", fallo.description)
                    problema = fallo.clave == "fallo" ? "fallo: \(fallo.detalle)" : fallo.clave
                } catch {
                    problema = "fallo: \(error)"
                }
                return problema
            }
            if problema == nil { pasos.paso("suelta") }
            Self.candado.lock(); Self.ocupado = false; Self.candado.unlock()
            terminado(problema)
        }
    }

    public func emparejar(nombre: String, pin: @escaping (String) -> Void, terminado: @escaping (Data?, String?) -> Void) {
        Emparejamiento.empezar(nombre: nombre, pin: pin, terminado: terminado)
    }

    public func cancelarEmparejamiento() { Emparejamiento.cancelar() }

    /// `universal.js` va dentro del motor; sin él no hay nada que correr.
    static var guion: String {
        guard let url = Bundle(for: OrbitalJIT.self).url(forResource: "universal", withExtension: "js"),
              let texto = try? String(contentsOf: url, encoding: .utf8) else { return "throw 'sin universal.js'" }
        return texto
    }
}

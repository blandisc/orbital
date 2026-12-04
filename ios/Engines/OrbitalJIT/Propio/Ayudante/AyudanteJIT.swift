import Foundation

/// GC-B (4 dic 2026): la extensión auxiliar que hace de depurador de la app que la trae. Un proceso no puede depurarse a sí
/// mismo; por eso Orbital arranca esta extensión (proceso aparte) y le pasa su PID y el emparejamiento. La extensión se pega
/// con el mismo `Dispositivo` y el mismo guion que el modo rápido de DukeX y termina el pedido cuando la app se suelta: vive
/// justo lo que dura el depurador. Diseño de StikJIT (`INTEGRATION.md`, MPL-2.0), escrito de cero.
///
/// Pedido (`NSExtensionItem.userInfo`): `pid` (NSNumber), `emparejamiento` (Data; credencial, nunca a disco ni a la bitácora),
/// `puerto` (NSNumber, opcional). Respuesta: `resultado` = «ok» o el problema en una palabra («sin-vpn», «emparejamiento»,
/// «vigilante», «tiempo», «fallo: …»), y `pausas`.
@objc(AyudanteJIT) final class AyudanteJIT: NSObject, NSExtensionRequestHandling {
    private static let cola = DispatchQueue(label: "mx.iracheta.orbital.jit.ayudante", qos: .userInitiated)
    /// Tope de toda la preparación: la app que pidió el modo rápido está detenida mientras tanto.
    static let tope: TimeInterval = 60

    func beginRequest(with context: NSExtensionContext) {
        let info = (context.inputItems.first as? NSExtensionItem)?.userInfo ?? [:]
        guard let pid = (info["pid"] as? NSNumber)?.uint64Value, pid > 0,
              let emparejamiento = info["emparejamiento"] as? Data, !emparejamiento.isEmpty else {
            Self.responder(context, "fallo: pedido incompleto", pausas: 0); return
        }
        let puerto = (info["puerto"] as? NSNumber).map { UInt16(truncatingIfNeeded: $0.intValue) }
        Self.cola.async {
            var problema: String?
            var pausas = 0
            do {
                let dispositivo = Dispositivo(emparejamiento: emparejamiento, puerto: puerto)
                try dispositivo.depurar(bundleID: "", entorno: [:], pid: pid, paso: { NSLog("AyudanteJIT: %@", $0) }) { pid, depurador, vigilante in
                    let canal = CanalReal(dispositivo: dispositivo, depurador: depurador, latido: vigilante.latido)
                    let r = Guion.correr(Self.guion, pid: pid, canal: canal, tope: Date().addingTimeInterval(Self.tope),
                                         latido: vigilante.latido, enMarcha: vigilante.enMarcha)
                    problema = r.error
                    pausas = r.pausas
                    if let e = r.error { NSLog("AyudanteJIT: %@. %@", e, r.ultimas.suffix(8).joined(separator: " | ")) }
                    return r.error == nil && r.suelta
                }
            } catch let fallo as Dispositivo.Fallo {
                NSLog("AyudanteJIT: %@", fallo.description)
                problema = fallo.clave == "fallo" ? "fallo: \(fallo.detalle)" : fallo.clave
            } catch {
                problema = "fallo: \(error)"
            }
            Self.responder(context, problema ?? "ok", pausas: pausas)
        }
    }

    private static func responder(_ context: NSExtensionContext, _ resultado: String, pausas: Int) {
        let item = NSExtensionItem()
        item.userInfo = ["resultado": resultado, "pausas": pausas]
        context.completeRequest(returningItems: [item], completionHandler: nil)
    }

    static var guion: String {
        guard let url = Bundle.main.url(forResource: "universal", withExtension: "js"),
              let texto = try? String(contentsOf: url, encoding: .utf8) else { return "throw 'sin universal.js'" }
        return texto
    }
}

import Foundation
import idevice

/// El canal del guion sobre el depurador real del iPhone. `prepararMemoria` escribe un byte por página de 16 KB en tandas
/// de 128 comandos ya armados, como StikDebug (`handleJITPageWrite`): DukeX pide cientos de regiones y uno por uno tardaba
/// minutos.
final class CanalReal: CanalDepurador {
    private let dispositivo: Dispositivo
    private let depurador: OpaquePointer
    /// Cada tanda contestada cuenta para el vigilante: preparar cientos de páginas tarda, pero no está atorado.
    private let latido: () -> Void

    init(dispositivo: Dispositivo, depurador: OpaquePointer, latido: @escaping () -> Void) {
        self.dispositivo = dispositivo
        self.depurador = depurador
        self.latido = latido
    }

    func enviar(_ comando: String) throws -> String {
        try dispositivo.comando(comando, depurador) ?? ""
    }

    private static let pagina = Memoria.pagina
    private static let porTanda = 128
    private static let largo = Memoria.largo

    func prepararMemoria(desde: UInt64, tamano: UInt64) throws {
        guard tamano > 0 else { return }
        let total = Int((tamano - 1) / Self.pagina + 1)
        let comandos = Memoria.escrituras(desde: desde, paginas: total)
        for inicio in stride(from: 0, to: total, by: Self.porTanda) {
            let cuantos = min(Self.porTanda, total - inicio)
            let ffi = comandos.withUnsafeBytes { raw in
                debug_proxy_send_raw(depurador, raw.bindMemory(to: UInt8.self).baseAddress!.advanced(by: inicio * Self.largo),
                                     UInt(cuantos * Self.largo))
            }
            if let ffi { throw Dispositivo.error(ffi, "No se preparó la memoria") }
            for _ in 0..<cuantos {
                var respuesta: UnsafeMutablePointer<CChar>?
                let ffi = debug_proxy_read_response(depurador, &respuesta)
                if let respuesta { idevice_string_free(respuesta) }
                if let ffi { throw Dispositivo.error(ffi, "Sin respuesta al preparar la memoria") }
            }
            latido()
        }
    }
}

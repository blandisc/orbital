import Foundation
import JavaScriptCore

/// Lo que el guion necesita del depurador. En el iPhone es la conexión real (`Dispositivo`); en las pruebas, uno falso.
public protocol CanalDepurador: AnyObject {
    /// Manda un comando del protocolo de gdb y devuelve la respuesta (vacía si no hubo).
    func enviar(_ comando: String) throws -> String
    /// Marca como escribibles las páginas de `tamano` bytes desde `desde` (la escritura de un byte por página que
    /// deja a la app crear código propio).
    func prepararMemoria(desde: UInt64, tamano: UInt64) throws
}

/// Corre `universal.js` (el guion de StikDebug que atiende a la app hasta que se suelta) en JavaScriptCore. El guion habla
/// con `get_pid`, `send_command`, `prepare_memory_region` y `log`; aquí se le dan esas funciones con un tope de tiempo y
/// sin pintar la bitácora: solo se guardan las últimas líneas para explicar un fallo.
public enum Guion {
    public struct Resultado: Equatable, Sendable {
        /// Cuántas veces paró la app y el guion la atendió (DukeX ~640, MeloNX ~7).
        public var pausas: Int
        /// Si el guion soltó la app (mandó «D»). Sin soltar, la app sigue detenida.
        public var suelta: Bool
        /// nil si terminó bien; si no, «tiempo», «salio» o «fallo: …».
        public var error: String?
        /// Las últimas líneas de la bitácora del guion, para diagnosticar.
        public var ultimas: [String]
    }

    private final class Estado {
        var pausas = 0
        var suelta = false
        var error: String?
        var ultimas: [String] = []
        func anotar(_ linea: String) {
            ultimas.append(linea)
            if ultimas.count > 40 { ultimas.removeFirst(ultimas.count - 40) }
        }
    }

    /// Corre el guion en el hilo que llama (tarda lo que la app tarde en soltarse). Para el `Vigilante`: `enMarcha` antes de
    /// dejar correr a la app («c», «vCont»: no hay nada que vigilar hasta su siguiente pausa) y `latido` con cada respuesta.
    public static func correr(_ texto: String, pid: UInt64, canal: CanalDepurador, tope: Date,
                              latido: @escaping () -> Void = {}, enMarcha: @escaping () -> Void = {}) -> Resultado {
        let estado = Estado()
        guard let contexto = JSContext() else {
            return Resultado(pausas: 0, suelta: false, error: "fallo: sin JavaScriptCore", ultimas: [])
        }

        func lanzar(_ mensaje: String) {
            if estado.error == nil { estado.error = mensaje }
            contexto.exception = JSValue(object: mensaje, in: contexto)
        }

        let getPid: @convention(block) () -> UInt64 = { pid }
        let enviar: @convention(block) (String?) -> String = { comando in
            guard estado.error == nil else { lanzar(estado.error ?? "fallo"); return "" }
            guard let comando else { lanzar("fallo: comando vacío"); return "" }
            if Date() > tope { lanzar("tiempo"); return "" }
            if comando == "c" { estado.pausas += 1 }
            if comando == "c" || comando.hasPrefix("vCont") { enMarcha() }
            do {
                let respuesta = try canal.enviar(comando)
                latido()
                if comando == "D" { estado.suelta = true }
                // «W» o «X»: la app se cerró mientras el guion la atendía; sin esto el guion seguiría pidiendo «c».
                if comando == "c" || comando.hasPrefix("vCont"), let primera = respuesta.first, primera == "W" || primera == "X" {
                    lanzar("salio")
                }
                return respuesta
            } catch {
                lanzar("fallo: \(error)")
                return ""
            }
        }
        let preparar: @convention(block) (JSValue, JSValue) -> String = { desde, tamano in
            guard let inicio = numero(desde), let largo = numero(tamano) else { lanzar("fallo: región sin dirección"); return "" }
            do {
                try canal.prepararMemoria(desde: inicio, tamano: largo)
                latido()
                return "OK"
            } catch {
                lanzar("fallo: \(error)")
                return ""
            }
        }
        let log: @convention(block) (String) -> Void = { estado.anotar($0) }
        // StikDebug trae a la app al frente desde el guion; aquí ya lo hizo `Dispositivo` antes de empezar.
        let resumeApp: @convention(block) () -> String = { "OK" }
        let hasTXM: @convention(block) () -> Bool = { true }

        contexto.setObject(getPid, forKeyedSubscript: "get_pid" as NSString)
        contexto.setObject(enviar, forKeyedSubscript: "send_command" as NSString)
        contexto.setObject(preparar, forKeyedSubscript: "prepare_memory_region" as NSString)
        contexto.setObject(log, forKeyedSubscript: "log" as NSString)
        contexto.setObject(resumeApp, forKeyedSubscript: "resume_app" as NSString)
        contexto.setObject(hasTXM, forKeyedSubscript: "hasTXM" as NSString)
        contexto.exceptionHandler = { _, excepcion in
            let texto = excepcion?.toString() ?? "excepción"
            estado.anotar("excepción: \(texto)")
            if estado.error == nil { estado.error = "fallo: \(texto)" }
        }

        contexto.evaluateScript(texto)
        if estado.error == nil, !estado.suelta { estado.error = "fallo: el guion terminó sin soltar la app" }
        return Resultado(pausas: estado.pausas, suelta: estado.suelta, error: estado.error, ultimas: estado.ultimas)
    }

    /// El guion pasa direcciones como BigInt; JavaScriptCore no las convierte solo a UInt64.
    static func numero(_ valor: JSValue) -> UInt64? {
        if valor.isNumber { return valor.toUInt64() }
        guard let texto = valor.toString(), !texto.isEmpty else { return nil }
        return UInt64(texto)
    }
}

private extension JSValue {
    func toUInt64() -> UInt64 { UInt64(max(0, toDouble())) }
}

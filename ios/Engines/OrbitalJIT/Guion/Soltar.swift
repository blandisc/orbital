import Foundation

/// Confirmar que la app de verdad siguió tras «D» (Fer, 12 dic 2026: «tronó con el de lanzar»). A las 15:01:39 el guion
/// mandó «D» y se anotó «suelta», pero DukeX quedó detenida justo después del `brk` de `jit26_detach` (el pc ya estaba
/// adelantado) y iOS la mató ~4 s después (0x8BADF00D). Mandar «D» no basta: se le pregunta al depurador «?» y, mientras
/// conteste que la tiene detenida («T…»/«S…»), se vuelve a soltar. Si responde otra cosa (ya no la tiene) o la conexión se
/// cerró, la app corre por su cuenta. Antes, tras el guion se mandaba siempre una interrupción (0x03) y otro «D»: con la
/// app ya suelta, esa interrupción podía volver a detenerla si el depurador aún no terminaba de soltarla.
public enum Soltar {
    /// Cuántas veces se intenta soltarla antes de rendirse (cada una pregunta y manda «D»).
    public static let intentos = 3

    /// nil si la app quedó corriendo; si no, el problema. `latido` va con cada respuesta (el vigilante sigue contando).
    ///
    /// `deLaApp`: la última vez que la app misma dio señales desde su cola de latido (`LatidoDeApp`, en la carpeta
    /// compartida). Tras «D» el depurador suele cerrar la conexión y entonces «?» no dice nada (revisión del 14 dic 2026):
    /// con esto, la app tiene que latir después de soltarla, como mucho `espera` segundos. nil: una app que no late (de
    /// antes); se confía en el depurador como antes.
    public static func confirmar(_ canal: CanalDepurador, intentos: Int = Soltar.intentos, latido: () -> Void = {},
                                 deLaApp: (() -> Date?)? = nil, lanzada: Date? = nil, espera: TimeInterval = esperaDelLatido,
                                 ahora: () -> Date = Date.init, dormir: (TimeInterval) -> Void = { Thread.sleep(forTimeInterval: $0) })
        -> String? {
        let soltada = ahora()
        /// El último latido de antes de soltarla: prueba que esta app sí late. Solo si es de esta vez: después de lanzarla
        /// (`lanzada`; sin ella, de hace menos de `latioHace`). Uno de la apertura anterior no prueba nada (cuarta revisión).
        let desdeQue = lanzada ?? soltada.addingTimeInterval(-latioHace)
        let latioAntes = deLaApp?().flatMap { $0 > desdeQue ? $0 : nil }
        /// Tras soltarla: que la app misma lata (si sabe), o nada que esperar.
        func late(desde: Date) -> String? {
            guard let deLaApp else { return nil }
            let limite = desde.addingTimeInterval(espera)
            while true {
                if let ultimo = deLaApp(), ultimo > desde { return nil }
                guard ahora() < limite else { return sinLatido() }
                latido()
                dormir(0.2)
            }
        }
        /// No latió a tiempo. Antes de decir que no se soltó, algo más (tercera revisión del 14 dic 2026): si el depurador
        /// todavía contesta, él dice; si no, solo es falla si la app ya latía antes de soltarla y dejó de hacerlo. Una que
        /// nunca latió esta vez (todavía arrancando, o el archivo no se pudo escribir) no se reabre por eso: como antes.
        func sinLatido() -> String? {
            if let estado = try? canal.enviar("?") { return detenida(estado) ? problema : nil }
            guard latioAntes != nil else {
                anotar("OrbitalJIT: la app no latió tras soltarla, pero tampoco antes (esta vez): sin latido previo, sigue")
                return nil
            }
            return problema
        }
        for _ in 0..<intentos {
            guard let estado = try? canal.enviar("?"), detenida(estado) else { return late(desde: soltada) }
            latido()
            _ = try? canal.enviar("D")
            latido()
        }
        if let estado = try? canal.enviar("?"), detenida(estado) { return problema }
        return late(desde: soltada)
    }

    /// Lo más que se espera a que la app lata después de soltarla: menos que lo que iOS tarda en matar una app trabada (~10 s).
    public static let esperaDelLatido: TimeInterval = 6
    /// Lo que se anota en la bitácora del iPhone (las pruebas lo cambian para leerlo).
    nonisolated(unsafe) static var anotar: (String) -> Void = { NSLog("%@", $0) }
    /// Qué tan viejo puede ser el latido de antes de soltarla para contar como de esta vez (lo que la app late al abrirla:
    /// `LatidoDeApp.dura`).
    public static let latioHace: TimeInterval = 120
    /// La variable con que Orbital le dice al motor dónde late la app (solo si la app sabe latir: `MotorInfo.sabe("latido")`).
    public static let variableDelLatido = "ORBITAL_LATIDO"

    /// La última vez que latió la app, del archivo que escribe (`LatidoDeApp` en OrbitalPartidas): segundos desde 1970.
    public static func leerLatido(_ ruta: String) -> Date? {
        guard let texto = try? String(contentsOfFile: ruta, encoding: .utf8), let segundos = Double(texto) else { return nil }
        return Date(timeIntervalSince1970: segundos)
    }

    /// Lo que se le dice a Orbital (y lo que `OrbitalJIT` reintenta una vez abriendo la app de nuevo).
    public static let problema = "fallo: \(detalle)"
    public static let detalle = "la app no se soltó"

    /// Una respuesta de paro del protocolo de gdb: el depurador aún tiene la app detenida.
    static func detenida(_ respuesta: String) -> Bool {
        guard let primera = respuesta.first else { return false }
        return primera == "T" || primera == "S"
    }
}

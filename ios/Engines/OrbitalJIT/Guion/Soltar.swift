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
    public static func confirmar(_ canal: CanalDepurador, intentos: Int = Soltar.intentos,
                                 latido: () -> Void = {}) -> String? {
        for _ in 0..<intentos {
            guard let estado = try? canal.enviar("?"), detenida(estado) else { return nil }
            latido()
            _ = try? canal.enviar("D")
            latido()
        }
        if let estado = try? canal.enviar("?"), detenida(estado) { return problema }
        return nil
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

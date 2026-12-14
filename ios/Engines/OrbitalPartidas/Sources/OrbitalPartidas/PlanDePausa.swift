import Foundation

/// PZ-C · PZH-1 · PU-A (Fer, 14 dic 2026: «Vamos con tu sugerencia, solamente pule el que es acostado»): el plan de la pausa
/// de los juegos, uno solo para las dos piezas que la dibujan, `GamePause` en Orbital (GBA, Game Boy, DS y el de muestra) y
/// `PausaOrbital` en las apps de consola (GameCube, Xbox). Aquí viven las medidas y las decisiones; cada pieza solo las pinta.
/// `DS.Games.pause*` son estos números y `PausaOrbitalTests` revisa que las dos piezas sigan este plan.
///
/// El juego se queda a la vista: arriba, una franja de vidrio con el nombre y la línea de la partida; abajo, una barra de
/// vidrio con tus momentos, las teclas con su nombre y, en el rincón del pulgar (donde está el botoncito), «Volver» y
/// «Seguir». Acostado (alto compacto: el iPhone de lado), una barra angosta a un lado, del lado contrario a la isla, y el
/// juego grande del otro. Se cierra con «Seguir», tocando el juego, con Esc o con B o el botón de inicio del mando (PM-A).
public enum PlanDePausa {
    /// Lo ancho de la barra y de la franja: en el Duo abierto, el iPad y la Mac no se estiran y van al centro.
    public static let anchoBarra: Double = 560
    /// Acostado: la barra angosta (cabe sin deslizar en el SE de lado) y nunca más de esta parte del ancho.
    public static let anchoLado: Double = 268
    public static let parteLado: Double = 0.42
    /// «Seguir» (y «Volver» a su lado): lo que más se toca.
    public static let altoSeguir: Double = 48
    /// El aire de adentro del vidrio y entre la barra y el juego (acostado, el juego no queda pegado a la barra).
    public static let aire: Double = 16
    /// Lo redondo del vidrio (`DesignTokens.Radius.xxl`).
    public static let radio: Double = 16
    /// Lo oscuro del vidrio: legible sobre un juego claro (el vidrio claro tomaba el color del juego).
    public static let oscuro: Double = 0.62

    /// Dónde va la barra.
    public enum Forma: Equatable, Sendable {
        /// De pie (y en el Duo abierto, el iPad y la Mac): franja arriba y barra abajo, centradas.
        case abajo
        /// Acostado: la barra a un lado (`izquierda`), contrario a la isla.
        case lado(izquierda: Bool)

        public var deLado: Bool { self != .abajo }
    }

    /// Acostado solo cuando el alto es compacto (el iPhone de lado). La isla queda del lado de arriba del aparato: con la
    /// pantalla girada a la izquierda (`landscapeLeft`, el botón de abajo a la izquierda) la isla queda a la derecha y la barra
    /// va a la izquierda; si no, a la derecha, donde está el botoncito.
    public static func forma(altoCompacto: Bool, islaALaDerecha: Bool) -> Forma {
        guard altoCompacto else { return .abajo }
        return .lado(izquierda: islaALaDerecha)
    }

    /// Trucos, Piel y Botones (lo de vez en cuando) se juntan en «Más» (···) cuando no caben cinco íconos con su nombre: con
    /// letra grande, en el Duo cerrado y acostado. Sonido y Acelerar siempre van sueltos.
    public static func juntaEnMas(letraGrande: Bool, duoCerrado: Bool, forma: Forma) -> Bool {
        letraGrande || duoCerrado || forma.deLado
    }

    /// Lo ancho de la barra de lado en una pantalla de este ancho.
    public static func anchoDeLado(pantalla: Double) -> Double { min(anchoLado, pantalla * parteLado) }
}

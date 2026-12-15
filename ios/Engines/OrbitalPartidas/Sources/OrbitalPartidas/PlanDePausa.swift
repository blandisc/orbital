import Foundation

/// PZ-C · PZH-1 · PU-A (Fer, 14 dic 2026: «Vamos con tu sugerencia, solamente pule el que es acostado»): el plan de la pausa
/// de los juegos, uno solo para las dos piezas que la dibujan, `GamePause` en Orbital (GBA, Game Boy, DS y el de muestra) y
/// `PausaOrbital` en las apps de consola (GameCube, Xbox). Aquí viven las medidas y las decisiones; cada pieza solo las pinta.
/// `DS.Games.pause*` son estos números y `PausaOrbitalTests` revisa que las dos piezas sigan este plan.
///
/// El juego se queda a la vista: arriba, el nombre y la línea de la partida; abajo, tus momentos, las teclas con su nombre y,
/// en el rincón del pulgar (donde está el botoncito), «Volver» y «Seguir». Acostado (alto compacto: el iPhone de lado), una
/// columna angosta a un lado, del lado contrario a la isla, y el juego grande del otro. Desde PV-A, sin franja ni barra: cada
/// control flota en su propio vidrio oscuro, como los del reproductor, sobre un velo que deja leer sobre un juego claro. Se cierra con «Seguir», tocando el juego, con Esc o con B o el botón de inicio del mando (PM-A).
public enum PlanDePausa {
    /// Lo ancho de los controles de la pausa: en el Duo abierto, el iPad y la Mac no se estiran y van al centro.
    public static let anchoBarra: Double = 560
    /// Acostado: la columna angosta (cabe sin deslizar en el SE de lado) y nunca más de esta parte del ancho.
    public static let anchoLado: Double = 268
    public static let parteLado: Double = 0.42
    /// «Seguir» (y «Volver» a su lado): lo que más se toca.
    public static let altoSeguir: Double = 48
    /// El aire alrededor de los controles y entre la columna y el juego (acostado, el juego no queda pegado a ella).
    public static let aire: Double = 16
    /// PV-A (Fer, 14 dic 2026: «Como el reproductor»): sin paneles. Cada tecla es un círculo de vidrio de este diámetro (el
    /// de los botones del reproductor, el toque mínimo) con su nombre debajo.
    public static let circulo: Double = 44
    /// Cuánto turquesa toma el vidrio de «Seguir» (hasta su orilla, como el ×2 del reproductor).
    public static let turquesa: Double = 0.5
    /// El velo sobre el juego para leer el nombre y los controles (el `ArtVeil` de Orbital): arriba suave hasta `veloHasta`;
    /// abajo, firme desde `veloDesde` hasta `veloPleno` (con un velo suave, el vidrio tomaba el color de un juego claro).
    public static let veloArriba: Double = 0.62, veloAbajo: Double = 0.92
    public static let veloHasta: Double = 0.3, veloDesde: Double = 0.35, veloPleno: Double = 0.8

    /// Dónde van los controles.
    public enum Forma: Equatable, Sendable {
        /// De pie (y en el Duo abierto, el iPad y la Mac): el nombre arriba y los controles abajo, centrados.
        case abajo
        /// Acostado: la columna a un lado (`izquierda`), contrario a la isla.
        case lado(izquierda: Bool)

        public var deLado: Bool { self != .abajo }
    }

    /// Acostado solo cuando el alto es compacto (el iPhone de lado). La isla queda del lado de arriba del aparato: con la
    /// pantalla girada a la izquierda (`landscapeLeft`, el botón de abajo a la izquierda) la isla queda a la derecha y la columna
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

    /// Lo ancho de la columna de lado en una pantalla de este ancho.
    public static func anchoDeLado(pantalla: Double) -> Double { min(anchoLado, pantalla * parteLado) }
}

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
    /// Con letra muy grande y acostado, «Volver» es su círculo de `altoSeguir` con el ícono de este tamaño, sin crecer: así
    /// «Seguir» ocupa el resto del renglón y se lee entero (AX1-B, Fer, 14 dic 2026; antes el círculo crecía y «Seguir» quedaba «S…»).
    public static let iconoVolver: Double = 20
    /// Y lo que se puede achicar «Seguir» en ese renglón antes de cortarse: con letra muy grande, `achicar` no alcanzaba («Se…»).
    public static let achicarSeguir: Double = 0.3
    /// Con letra muy grande, lo que se achica el nombre del juego, su línea y el de cada tecla: nunca más chico que con la
    /// letra normal (la muy grande es el doble o más), así se lee entero y no se parte letra por letra.
    public static let achicarNombre: Double = 0.5
    /// El aire alrededor de los controles y entre la columna y el juego (acostado, el juego no queda pegado a ella).
    public static let aire: Double = 16
    /// PV-A (Fer, 14 dic 2026: «Como el reproductor»): sin paneles. Cada tecla es un círculo de vidrio de este diámetro (el
    /// de los botones del reproductor, el toque mínimo) con su nombre debajo.
    public static let circulo: Double = 44
    /// Cuánto turquesa toma el vidrio de «Seguir» (hasta su orilla, como el ×2 del reproductor).
    public static let turquesa: Double = 0.5
    /// El tinte de «Seguir», uno solo para las dos piezas: el fondo de la pausa (`veloAbajo`) mezclado con el turquesa de
    /// Orbital (`MarcaOrbital.luna`) en `turquesa`. Antes la app de consola ponía el turquesa a media luz y se veía más claro.
    public static let tinteSeguir: (r: Double, g: Double, b: Double, a: Double) = {
        let fondo = MarcaOrbital.fondoProfundo, luna = MarcaOrbital.luna
        func mezcla(_ de: Double, _ a: Double) -> Double { de + (a - de) * turquesa }
        return (mezcla(fondo.r, luna.r), mezcla(fondo.g, luna.g), mezcla(fondo.b, luna.b), mezcla(veloAbajo, 1))
    }()
    /// El velo sobre el juego para leer el nombre y los controles (el `ArtVeil` de Orbital): suave (`veloArriba`) bajo el
    /// nombre y firme (`veloAbajo`) bajo los controles. Va pegado a ellos, no a partes fijas de la pantalla: de pie empieza
    /// `veloAntes` arriba de los controles y llega pleno en su orilla (el juego no queda apagado); el de arriba se acaba
    /// `veloAntes` abajo del nombre; acostado, cubre la columna y se apaga en `veloLado` más allá de ella.
    public static let veloArriba: Double = 0.62, veloAbajo: Double = 0.92
    public static let veloAntes: Double = 48
    /// Acostado: el hueco entre la columna y el juego (además del `aire` del juego) y lo que el velo se apaga más allá de la
    /// columna, justo ese hueco: nunca oscurece la orilla del juego. El mismo en las dos piezas.
    public static let huecoLado: Double = 8
    public static let veloLado: Double = huecoLado + aire
    /// Lo que tarda la pantalla en terminar de girar de un lado al otro después del aviso: la pausa vuelve a ver dónde quedó
    /// la isla (de un lado al otro el tamaño no cambia y la columna se quedaba junto a ella).
    public static let asentarGiro: Duration = .milliseconds(400)
    /// Lo alto hasta donde la pausa junta lo de vez en cuando en «Más» (el Duo cerrado mide 678; el SE, 667).
    public static let altoCorto: Double = 700
    /// Las teclas que siempre van sueltas (Sonido y Acelerar en Orbital): las primeras de la lista.
    public static let sueltasSiempre = 2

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

    /// Cuántas de `total` teclas van sueltas: todas, o las primeras `siempre` cuando se junta lo demás en «Más». Un «Más» con
    /// una sola tecla no se hace (va suelta).
    public static func sueltas(de total: Int, siempre: Int = sueltasSiempre, junta: Bool) -> Int {
        junta && total > siempre + 1 ? siempre : total
    }

    /// Hasta dónde se achica «Volver» o «Seguir» antes de cortarse (el `DS.Size.statScale` de Orbital).
    public static let achicar: Double = 0.6

    /// Lo menos que mide la celda de una tecla: su círculo y un poco de aire para el nombre (que se parte en dos renglones).
    public static let celdaMinima: Double = circulo + 16

    /// Las teclas en columnas iguales, como en Orbital: todas en un renglón mientras cada celda mida al menos `minimo` (el
    /// nombre largo se parte en dos renglones, no manda una tecla por renglón), y lo ancho de cada una repartido parejo (los
    /// centros quedan parejos aunque un nombre sea más largo). Sin ancho, todas en un renglón de celdas mínimas.
    public static func columnas(ancho: Double?, cuantas: Int, espacio: Double, minimo: Double = celdaMinima) -> (cuantas: Int, celda: Double) {
        guard let ancho, ancho.isFinite, cuantas > 0 else { return (max(cuantas, 1), minimo) }
        let n = max(1, min(cuantas, Int((ancho + espacio) / (minimo + espacio))))
        return (n, max((ancho - espacio * Double(n - 1)) / Double(n), 0))
    }

    /// El centro de cada columna, desde la orilla: la tecla va centrada en su celda.
    public static func centros(cuantas: Int, celda: Double, espacio: Double) -> [Double] {
        (0 ..< max(cuantas, 0)).map { Double($0) * (celda + espacio) + celda / 2 }
    }

    /// Lo ancho de la columna de lado en una pantalla de este ancho.
    public static func anchoDeLado(pantalla: Double) -> Double { min(anchoLado, pantalla * parteLado) }
}

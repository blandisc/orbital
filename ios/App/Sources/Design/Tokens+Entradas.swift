import SwiftUI

/// Las entradas de Orbital (EN1–EN8 menos EN7, plan del motor de recomendación, 3 dic 2026): medidas de `Design/Entradas.swift`.
extension DS {
    enum Entrada {
        /// El filo de luz de cada imagen (1 px) y qué tan claro.
        static let edge: CGFloat = 1, edgeOpacity = 0.14
        /// UX-1: la línea de «ya lo viste» bajo el arte.
        static let watchedLine: CGFloat = 2, watchedTrackOpacity = 0.18
        /// EN2: paisaje con logo; el logo sube al enfocar.
        static let landscapeWidth: CGFloat = 260, logoHeight: CGFloat = 40, logoWidthShare = 0.62
        /// EN4: el contorno de la cifra (un tubo de neón) y su brillo: uno pegado a la letra y otro que se abre.
        static let rankOutline: CGFloat = 2.5
        static let neonNearOpacity = 0.9, neonFarOpacity = 0.55
        /// Apagada (no enfocada) el neón brilla a la mitad.
        static let neonIdle = 0.45
        /// Cuánto de la cifra tapa su póster: lo justo para que se lea entera (antes el póster se comía el «2»).
        static let rankTuck = 0.18
        /// FR-A: qué parte de la franja oscura se desvanece arriba y abajo, y el aire que gana para hacerlo.
        static let bandFade = 0.18
        static let bandFadeRoom: CGFloat = 24
        /// B5 (11 dic 2026): el aire de arriba y abajo de la banda sigue al margen de la ventana solo hasta el de 1440 (72): a
        /// 2560 el margen crece a 128 y dejaba un hueco grande entre «Lo más popular» y «Para esta noche».
        static let bandEdgeMax: CGFloat = 72
        /// La unidad junto a un número («min», «días») va más tenue.
        static let unitOpacity = 0.6
    }
}

extension DS.Entrada {
    /// EN1: el póster grande de Para ti y el punto turquesa de «Nuevo».
    static let posterLarge: CGFloat = 168
    /// EN8: la banda; los pósters chicos de abajo, cuántos y qué tan borroso el fondo.
    static let bandCount = 5, bandBlur: CGFloat = 40
    /// En ancho (Mac, iPad): el arte a la izquierda y los cinco a la derecha, en esta parte del ancho y con estas columnas
    /// (a todo lo ancho el arte medía ~620 de alto en la Mac; 10 dic 2026).
    static let bandSideShare: CGFloat = 0.36, bandSideColumns = 3
    /// EN-1A: la elegida sube (pt) y las demás bajan a esta opacidad.
    static let bandLift: CGFloat = 6, bandDim = 0.42
        /// Cuántos de cada otra fila no se repiten en la banda (los que se ven al abrirla).
        static let bandAvoid = 12
}

extension DS.Entrada {
}

extension DS {
    /// El marco artístico de las entradas especiales (`ArtFrame`): paspartú, filos, esquinas y brillo.
    enum ArtFrame {
        static let radius = DS.Radius.xl, mat = DS.Space.s4, rule: CGFloat = 1.5
        static let faint = 0.35
        static let scanline: CGFloat = 1, scanlineOpacity = 0.06
    }
}

extension DS.Entrada {
    /// SG-B: cuántas partes de la saga caben lado a lado.
    /// SG-A (7 dic 2026): hasta cuántas partes llenan el ancho; con más, la fila se desliza con pósters de `sagaPartScroll`.
    static let sagaFillMax = 3, sagaPartScroll: CGFloat = 112
    /// Lo visto en el arte se apaga con su propio color (no gris): el `--saga-seen-opacity` de la TV.
    static let artDim = 0.45
    /// La línea de pasos de la saga (`SagaStep`): el punto (✓, ▶ o vacío), el grosor de la línea y lo tenue de lo que falta.
    /// El logo del destacado de «Para esta noche»: centrado abajo, hasta esta parte del ancho y del alto del arte.
    static let bandLogoWidthShare: CGFloat = 0.75, bandLogoHeightShare: CGFloat = 0.45
    static let stepDot: CGFloat = 20, stepLine: CGFloat = 2, stepTrackOpacity = 0.3
    /// CR-1 (crítica del 4 dic 2026): el ancho tope de cada parte; con dos, los pósters a media pantalla hacían la saga
    /// más alta que la pantalla.
    static let sagaPart: CGFloat = 132
    /// MO-A: el ancho de cada póster de un momento.
    static let momentPoster: CGFloat = 104
}

extension DS.Entrada {
    /// PV-A: cuántos títulos necesita un estado de ánimo para mandar en la banda, y qué es «corta» (minutos).
    static let moodMinimum = 3, shortMinutes = 90
}

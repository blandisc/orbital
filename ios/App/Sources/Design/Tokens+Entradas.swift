import SwiftUI

/// Las entradas de Orbital (EN1–EN8 menos EN7, plan del motor de recomendación, 3 dic 2026): medidas de `Design/Entradas.swift`.
extension DS {
    enum Entrada {
        /// AR-1: el aro blanco del foco y el aire entre el aro y el arte.
        static let ring: CGFloat = 2, ringAir: CGFloat = 3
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
        /// EN6: la que sigue (grande) y las vistas (chicas).
        static var sagaWideWidth: CGFloat { DS.Poster.featuredWidth }   // TM-A: destacado
        static var sagaSmallWidth: CGFloat { DS.Poster.railWidth }      // TM-A: póster
        /// Qué tanto de una entrada debe verse para contar como enfocada (la primera que se ve casi completa).
        static let visibleShare = 0.6
        /// FR-A: qué parte de la franja oscura se desvanece arriba y abajo, y el aire que gana para hacerlo.
        static let bandFade = 0.18
        static let bandFadeRoom: CGFloat = 24
        /// La unidad junto a un número («min», «días») va más tenue.
        static let unitOpacity = 0.6
    }
}

extension DS.Entrada {
    /// EN1: el póster grande de Para ti y el punto turquesa de «Nuevo».
    static let posterLarge: CGFloat = 168
    /// EN8: la banda; los pósters chicos de abajo, cuántos y qué tan borroso el fondo.
    static let bandPoster: CGFloat = 64, bandCount = 5, bandBlur: CGFloat = 40
}

extension DS.Entrada {
    /// EN5: el ancho de una entrada de «Llega pronto» (paisaje) y el del sello de vidrio con el día.
    static let comingWidth: CGFloat = 240, stampWidth: CGFloat = 56
}

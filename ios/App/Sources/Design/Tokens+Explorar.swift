import SwiftUI

/// Explorar: medidas propias de la pantalla que no son de una pieza del catálogo.
extension DS {
    enum Explore {
        /// Tras saltar a una sección desde el índice, cuánto se espera para revisar si la lista perezosa quedó más allá del
        /// final (en blanco) y volver a apuntar (15 dic 2026).
        static let jumpSettle: Duration = .milliseconds(450)
    }
}

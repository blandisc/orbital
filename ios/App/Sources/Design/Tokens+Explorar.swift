import SwiftUI

/// Explorar: medidas propias de la pantalla que no son de una pieza del catálogo.
extension DS {
    enum Explore {
        /// Tras saltar a una sección desde el índice, cuánto se espera para revisar dónde quedó (15 dic 2026).
        static let jumpSettle: Duration = .milliseconds(450)
        /// Cuántas veces, como mucho, se vuelve a apuntar un salto que no quedó en su sección.
        static let jumpTries = 4
        /// Qué parte de una sección se ve para contarla «en pantalla» (cualquier pedazo: en blanco no se ve ninguna).
        static let seenShare = 0.01
    }
}

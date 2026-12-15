import SwiftUI

extension DS {
    /// La marca de jalar para actualizar (`RefreshOrbit`, 15 dic 2026: «pule ese ícono»). Del tamaño de la marca de la barra
    /// de Inicio, en un hueco que le deja aire. Segunda pulida (Fer, 15 dic 2026: «pule la animación»): en el iPhone la marca
    /// se perdía (40 pt, luna de 7) y el hueco le quedaba justo; ahora 52 con luna de 10, en un hueco de 84. Los ángulos de la luna van en grados sobre su órbita: 0 a la derecha, 90 al
    /// frente (abajo, delante del planeta), −90 detrás.
    enum Refresh {
        static let mark: CGFloat = 52, moon: CGFloat = 10, orbit: CGFloat = 0.5, orbitSquash: CGFloat = 0.4
        /// El umbral (puntos), lo chica que empieza la marca y qué tan rápido aparece (entera a dos tercios del jalón).
        static let threshold: CGFloat = 80, startScale: CGFloat = 0.6, fadeIn: CGFloat = 1.5
        /// Una vuelta de la luna mientras actualiza: calmada, no una ruedita.
        static let lap: Double = 1.4
        /// Donde descansa la luna (adelante a la derecha) y cuánto de la órbita recorre mientras jalas para llegar ahí: entra
        /// por detrás del planeta y llega a su lugar justo en el umbral.
        static let home: Double = 35, sweep: Double = 200
        /// Desde qué parte del jalón se asoma la luna y lo chica que empieza (`DS.Brand.moonFromScale`, la de la entrada EN-A).
        static let moonShows: CGFloat = 0.3
        /// Detrás del planeta la luna se ve más chica y más tenue: así la vuelta tiene fondo y no parece una ruedita plana.
        static let backScale: CGFloat = 0.7, backOpacity: Double = 0.45
        /// El umbral: la marca da un saltito (y el teléfono un toque suave, `dsFeedback`).
        static let pop: CGFloat = 1.12, popIn: Double = 0.1
        /// Al terminar, la luna frena hasta detenerse en este tiempo, se asienta con el resorte de la entrada (EN-A) y luego el
        /// contenido regresa; la marca se va encogiéndose apenas mientras se desvanece.
        static let settle: Double = 0.45, settleHold: Duration = .milliseconds(150), leaveScale: CGFloat = 0.9
        /// Con «Reducir movimiento»: lo que tarda el planeta en apagarse y volver (late despacio, sin girar).
        static let pulse: Double = 1.4
        static let pulsing = Animation.easeInOut(duration: pulse).repeatForever()
        /// Lo menos que gira la luna al actualizar (RF3): una vuelta, aunque la red conteste antes.
        static let minimumSpin: Duration = .milliseconds(1400)
        /// El hueco que se abre arriba mientras actualiza (la marca y su aire).
        static let slot: CGFloat = 84
    }
}

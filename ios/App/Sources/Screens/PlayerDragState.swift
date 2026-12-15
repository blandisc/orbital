import SwiftUI
import OrbitalModels

/// El estado del arrastre sobre el video (brillo, volumen, buscar arrastrando y el 2× al mantener), como en Infuse. Vive
/// aparte de `PlayerScreen` (que ya carga demasiado estado) y las vistas que lo leen se vuelven a pintar con cada cambio.
/// La aritmética (eje dominante, segundos por punto, brillo y volumen 0…1) sigue en `PlayerGestures` (OrbitalModels, con pruebas).
@MainActor
@Observable
final class PlayerDragState {
    var dragAxis: GestureAxis = .undecided
    var verticalKind: VerticalGesture?
    var brightnessAtDragStart: Double = 1
    var volumeAtDragStart: Double = 0
    var originalBrightness: Double = 1
    /// Lo que va por debajo del brillo mínimo del sistema: la capa negra sobre el video (0…`DS.Gesture.extraDimMax`).
    var extraDim: Double = 0
    var indicator: (kind: VerticalGesture, symbol: String, value: Double)?
    /// Aparte de `indicator` (que se actualiza en cada punto del arrastre, sin animar) para que solo la entrada
    /// y la salida se animen; moverlo de golpe en cada cuadro se vería tembloroso.
    var indicatorVisible = false
    var indicatorHideTask: Task<Void, Never>?
    var seekPositionAtDragStart: Double?
    var seekPreview: Double?
    var isFastForwarding = false
    /// ×2 fijo: mantuviste hasta que el círculo se llenó (vibró); sigue al soltar y un toque en la píldora lo quita.
    var fastForwardLocked = false
    /// El dedo sigue puesto después de la pulsación larga (el ×2 dura lo que dure el dedo, como TikTok).
    var fastForwardHolding = false
    /// El ×2 se quedó con este toque (aunque ya hayas deslizado hacia arriba para quitarlo): el arrastre del video no lo roba.
    var fastForwardOwnsTouch = false
    /// Lo que llena el círculo y, lleno, lo fija; se cancela al soltar.
    var fastForwardLockTask: Task<Void, Never>?
    /// Dónde iba el dedo al empezar a contar el movimiento que fija el ×2 (al abrir el candado se vuelve a contar desde ahí).
    var fastForwardMoveStart: CGSize?
    /// Este toque empezó con el ×2 ya fijo: moverlo vacía el anillo (`FastForwardRing`).
    var fastForwardDrains = false
    /// Cuándo empezó a vaciarse solo (mantener con el ×2 fijo); nil cuando ya manda el dedo (`FastForwardRing.draining`).
    var fastForwardDrainStart: ContinuousClock.Instant?
    /// Si el aviso iba bajo el video al poner el dedo: ahí se queda hasta soltar (`SpeedPillPlacement.under`).
    var fastForwardPillBelow: Bool?
    /// El último movimiento del dedo mientras mantiene (para saber desde dónde contar al abrir el candado).
    var fastForwardLastMove: CGSize = .zero
    /// Al soltar un ×2 fijo el aviso se queda `DS.Timing.fastForwardNoticeFor` y se va (vuelve con los controles).
    var fastForwardLinger = false
    var fastForwardLingerTask: Task<Void, Never>?
    /// Dónde empezó el toque (el ×2 es del lado derecho, como YouTube; de aquí sale el toque).
    var touchStartX: CGFloat?
    var touchStartY: CGFloat?
}

import SwiftUI
import OrbitalCore
import OrbitalModels

/// El encuadre del video (llenar o ajustar) por orientación, el pellizco en curso y la píldora que lo anuncia.
/// Vive aparte de `PlayerScreen` (ver `PlayerDragState`): las vistas que lo leen se vuelven a pintar con cada cambio.
@MainActor
@Observable
final class PlayerZoomState {
    /// El zoom del video (botón de arriba y pellizco, como Infuse); se recuerda en ajustes. `zoomToast`: el aviso con su nombre.
    /// El zoom de horizontal, que se recuerda (Ajustes). En vertical no hay zoom (`PlayerScreen.zoom`).
    var landscapeZoom: VideoZoom = .fit
    /// Cuándo cambió el sentido: un pellizco que termina justo después (los pulgares al girar) no cuenta.
    var rotatedAt = Date.distantPast
    var pinchStartedAt: Date?
    /// Mientras pellizcas: a qué modo vas si sueltas ahora (nil en la zona muerta). La guía de arriba lo dice en vivo.
    var pinching = false
    var pinchPreview: VideoZoom?
    /// Lo que el video crece con los dedos mientras pellizcas (nil sin pellizco). Lo lee solo `PinchScaled`.
    var pinchScale: CGFloat?
    /// Lo que se corre mientras crece, del centro de «Completa» al de la pantalla (`pinchShift(at:)`).
    var pinchShift: CGSize = .zero
    var zoomBeforePinch: (zoom: VideoZoom, at: Date)?
    var lastPinch = 0.0
    var zoomToast: VideoZoom?
    /// «Orbital ajustó la imagen»: se quitaron las franjas pintadas a los lados (`PictureBars`). Dice que fue a propósito, para
    /// que el cambio de tamaño no parezca una falla (Fernando, 22 nov 2026).
    var framedToast = false
    /// Tocaste ↺ en ese aviso: regresaron las franjas y ahora dice «Imagen original» (DH-B, 6 dic 2026).
    var framedUndone = false
    /// El video en que deshiciste el ajuste: en esa reproducción no se vuelve a ajustar solo.
    var keepBarsFor: String?
    var framedToastTask: Task<Void, Never>?
    var zoomToastTask: Task<Void, Never>?
}

/// El video al tamaño del pellizco en curso. Aparte para que cada movimiento de los dedos repinte solo el video, no el reproductor.
/// Fuera de su lugar no se dibuja (un video en «Recortar» nunca queda bajo el panel de la derecha), salvo mientras pellizcas sin
/// panel: ahí crece hasta las orillas, bajo la isla, como queda al soltar. Antes se cortaba en el borde de «Completa» y al soltar
/// aparecían de golpe las orillas (Fernando, 1 dic 2026: «se reacomoda»).
struct PinchScaled: ViewModifier {
    let framing: PlayerZoomState
    let size: CGSize
    let staysInside: Bool
    func body(content: Content) -> some View {
        let free = framing.pinchScale != nil && !staysInside
        content.scaleEffect(framing.pinchScale ?? 1).offset(framing.pinchShift)
            .frame(width: size.width, height: size.height)
            .clipShape(Rectangle().inset(by: free ? -(size.width + size.height) : 0))
    }
}

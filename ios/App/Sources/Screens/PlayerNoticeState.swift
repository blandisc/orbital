import SwiftUI
import OrbitalCore
import OrbitalModels
import UserNotifications

/// Lo que el reproductor dice encima del video: el aviso del modelo, el de subtítulos, los que esperan su turno y el ícono fugaz.
/// Vive aparte de `PlayerScreen` (ver `PlayerDragState`): las vistas que lo leen se vuelven a pintar con cada cambio.
@MainActor
@Observable
final class PlayerNoticeState {
    /// «Subtítulos desactivados» o «Español · 1 de 4», un momento, al apagar o prender con el botón.
    var subtitleToast: String?
    /// Lo que pasó al pedir «Descargar» (el mismo aviso que en el resto de la app, arriba: abajo están los controles).
    var notice: PlayerScreen.PlayerNotice?
    /// P4-A: la explicación antes de la pregunta de iOS de los avisos, y qué hacer cuando se contesta.
    var askNotify: NotifyAsk?
    struct NotifyAsk: Identifiable {
        let id = UUID()
        let then: @MainActor (UNAuthorizationStatus) async -> Void
    }
    /// PT24: qué se contestó a «¿Te aviso cuando esté listo?» en la pantalla de un pedido, y de qué video (otro episodio
    /// vuelve a preguntar).
    var notifyAnswer: (videoID: String, answer: PlayerFailureView.NotifyAnswer)?
    /// Avisos que llegaron con la cápsula del candado en pantalla. Salen, en orden, cuando esa cápsula se va.
    var heldNotices = HeldNotices<PlayerScreen.QueuedNotice>()
    var heldDrain: Task<Void, Never>?
    var heldDrainGeneration = 0
    /// Sin controles, tras pausar o seguir con un gesto (doble toque al centro, toque con dos dedos): el botón grande
    /// (`PlayPauseButton`, el mismo de los controles y en el mismo lugar) se ve un momento. Nunca a la vez que los controles.
    var playPauseFlash = false
    var flashTask: Task<Void, Never>?
}

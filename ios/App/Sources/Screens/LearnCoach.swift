import SwiftUI
import OrbitalModels
import OrbitalCore

/// Un aviso sobre la pantalla de «Aprende» (F3) en una pantalla: pregunta a `LearnModel` si toca (nunca el mismo día de la
/// guía, uno cada vez que abres la app, nunca si ya usaste la función), lo enseña y lo cierra. «Ver la historia» abre la de
/// esa función. Lo que señala lleva `.coachAnchor(id.rawValue)`.
struct LearnCoach: ViewModifier {
    let id: LearnModel.CoachID
    let title: LocalizedStringKey
    let detail: LocalizedStringKey
    var used = false
    /// Solo cuando esto se cumple (el del reproductor: en pausa).
    var active = true
    @State private var showing = false
    @Environment(AppEnvironment.self) private var env
    /// Escondida en la baraja de la Mac (armada antes o detrás de otra pestaña): el aviso espera a que la veas; si no, salía
    /// donde no se ve y se gastaba el de esta vez (24 nov 2026).
    @TabHidden private var hidden

    func body(content: Content) -> some View {
        content
            .coachHost(showing ? CoachContent(id: id.rawValue, title: title, detail: detail, spotlight: id.spotlight, scene: id.scene) : nil,
                       story: LearnModel.lesson(forStory: id.story) == nil ? nil : { showing = false; env.ui.openLesson(forStory: id.story) },
                       done: { showing = false },
                       skipAll: { LearnModel(env.services).skipAllCoach(); showing = false })
            .task(id: active && !hidden) {
                guard active, !hidden else { return }
                guard await Task.nap(for: DS.Coach.wait) else { return }
                let learn = LearnModel(env.services)
                guard learn.shouldCoach(id.rawValue, used: used) else { return }
                learn.coached(id.rawValue)
                showing = true
            }
    }
}

extension View {
    func learnCoach(_ id: LearnModel.CoachID, title: LocalizedStringKey, detail: LocalizedStringKey, used: Bool = false, active: Bool = true) -> some View {
        modifier(LearnCoach(id: id, title: title, detail: detail, used: used, active: active))
    }
}

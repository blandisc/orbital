import SwiftUI
import OrbitalModels

/// Más subtítulos (opcional): tu cuenta gratuita de OpenSubtitles, con su enlace para crearla. «Ahora no» siempre a la mano;
/// después se conecta en Ajustes › Cuentas. C42-A (Fernando, 29 nov 2026): con algo escrito, el botón de abajo dice
/// «Conectar» (como «Conectar Trakt») y «Ahora no» pasa a enlace; sin nada escrito, abajo sigue «Ahora no».
struct OnboardingSubtitles: View {
    let step: (current: Int, total: Int)
    let back: (() -> Void)?
    let next: () -> Void
    let skip: () -> Void
    /// El botón de seguir: el verbo de lo que sigue (`OnboardingModel.ahead`).
    let ahead: Text
    @Environment(AppEnvironment.self) private var env
    @State private var credentials = OpenSubtitlesCredentials()

    var body: some View {
        let model = env.openSubtitles
        let _ = model.track()
        let asking = !model.connected && credentials.typing
        GuidePage(title: Text("Más subtítulos"),
                  message: Text("Más subtítulos y de tu copia exacta. Conecta tu cuenta gratuita de OpenSubtitles."),
                  step: step,
                  primary: model.connected ? ahead : asking ? Text("Conectar") : Text("Ahora no"),
                  primaryEnabled: !asking || (credentials.ready && !model.loading),
                  secondary: asking ? Text("Ahora no") : nil, skipAsLink: true,
                  next: { if asking { OpenSubtitlesForm.connect(model, $credentials, then: {}) } else { next() } },
                  skip: next, skipGuide: skip, back: back) {
            VStack(alignment: .leading, spacing: DS.Space.s2) {
                if let account = model.account {
                    GuidePiece(symbol: "checkmark.circle.fill", tint: DS.success, title: Text("Conectado como \(account.username)"))
                } else {
                    OpenSubtitlesForm(model: model, shared: $credentials)
                }
            }
        }
    }
}

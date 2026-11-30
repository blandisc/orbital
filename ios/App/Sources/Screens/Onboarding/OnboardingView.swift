import SwiftUI
import OrbitalModels

/// La guía de la primera vez, versión 3 (Fernando, 18 nov 2026; el camino en `OnboardingModel.plan`): bienvenida, tu TV,
/// Trakt, «Trajimos lo tuyo», tu nube o tus plataformas, más subtítulos y «Listo». Nada es obligatorio y «Ahora no» siempre está arriba. Un paso empuja al siguiente con una sola transición
/// (lo que sale se encoge y se desvanece, lo que entra sube); la luna avanza por el arco de arriba. Si cierras la app a
/// medias, al volver (antes de 24 h) sigues donde ibas.
struct OnboardingView: View {
    typealias Step = OnboardingModel.Step
    @State private var guide: ModelObserver<OnboardingModel>
    @State private var step: Step = .welcome
    @State private var history: [Step] = []
    /// Cuántas veces ha viajado la luna (cada paso hacia adelante).
    @State private var flights = 0
    /// Lo que la guía te explicó: su historia de «Aprende» ya cuenta como vista.
    @State private var explained: Set<OnboardingModel.Piece> = []
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let done: () -> Void
    /// La guía de práctica (Aprende › «Ver la guía otra vez»; Fernando, 18 nov 2026: «que sea dummy, que no registres
    /// cosas»): la misma guía sobre unos `Services` aparte (`AppComposition.practiceServices`), con la Trakt, la nube y la TV
    /// de mentira. Arriba lo dice; al cerrarla se olvida todo.
    let practice: Bool

    init(practice: Bool = false, done: @escaping () -> Void) {
        // Se arma dentro de `State` (perezoso): SwiftUI vuelve a llamar a este init en cada repintado del padre, y un modelo
        // armado afuera se tiraba cada vez (y con «practicar», unos servicios de mentira nuevos).
        _guide = State(wrappedValue: ModelObserver(Self.makeModel(practice: practice)))
        self.practice = practice; self.done = done
    }

    private static func makeModel(practice: Bool) -> OnboardingModel {
        let env = AppEnvironment.shared
        let model = OnboardingModel(practice ? AppComposition.practiceServices(env.transport) : env.services)
        model.practice = practice
        return model
    }

    var body: some View {
        ZStack {
            page(step)
                .id(step)
                .transition(.asymmetric(insertion: .opacity.combined(with: .offset(y: DS.Welcome.rise)),
                                        removal: .opacity.combined(with: .scale(scale: DS.Motion.leaveScale))))
        }
        .animation(DS.Motion.enter(reduceMotion) ?? DS.Motion.fade, value: step)
        // El hilo: la luna sale del botón y viaja a su marca del arco (aproximada: el arco ocupa la parte izquierda de arriba).
        .overlay {
            let p = guide.model.position(step)
            GuideMoonFlight(trigger: flights, to: DS.GuideScene.arcStart + DS.GuideScene.arcSpan * Double(p.current) / Double(max(p.total - 1, 1)))
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            if practice {
                Label("Práctica: nada de esto se guarda ni se conecta", systemImage: "graduationcap")
                    .font(DS.TextRecipe.caption.font).foregroundStyle(DS.textMuted)
                    .frame(maxWidth: .infinity).accessibilityIdentifier("guide-practice")
            }
        }
        .tint(DS.accent)
        .interactiveDismissDisabled()
        .task {
            if practice { return }   // práctica: sin subtítulos (es tu cuenta de verdad) y siempre desde el principio
            let subs = AppEnvironment.shared.openSubtitles
            await subs.refresh()
            guide.model.offersSubtitles = subs.available && !subs.connected
            if let resume = guide.model.resumeStep { history = guide.model.steps(before: resume); step = resume }
            // `-demo-open guide-<paso>` (por ejemplo `guide-trakt`): la guía abre en ese paso, para probarlo y capturarlo.
            #if DEBUG
            if Demo.isOn, let open = Demo.open, open.hasPrefix("guide-"), let start = Step(rawValue: String(open.dropFirst(6))) { step = start }
            #endif
        }
        .onChange(of: step) { _, now in guide.model.reached(now) }
    }

    @ViewBuilder private func page(_ step: Step) -> some View {
        let model = guide.model
        let position = model.position(step)
        let back: (() -> Void)? = history.isEmpty ? nil : { goBack() }
        switch step {
        case .welcome: OnboardingWelcome(guide: model, next: { go(from: step) }, skip: finish)
        case .debrid:
            OnboardingSeeHere(guide: model, step: position, back: back, next: { explained.insert(.debrid); go(from: step) }, skip: finish)
        case .trakt:
            OnboardingTrakt(guide: model, step: position, back: back, next: { explained.insert(.trakt); go(from: step) }, skip: finish)
        case .win: OnboardingWin(guide: model, step: position, back: back, next: { go(from: step) }, skip: finish)
        case .platforms: OnboardingPlatforms(guide: model, step: position, back: back, next: { go(from: step) }, skip: finish)
        case .tv: OnboardingTV(guide: model, step: position, back: back, next: { go(from: step) }, skip: finish)
        case .subtitles: OnboardingSubtitles(step: position, back: back, next: { go(from: step) }, skip: finish, ahead: model.ahead(after: step))
        case .done: OnboardingDone(guide: model, finish: finish)
        }
    }

    private func go(from current: Step) {
        guard let next = guide.model.next(after: current) else { return finish() }
        history.append(current)
        step = next
        flights += 1
    }

    private func goBack() {
        guard let previous = history.popLast() else { return }
        step = previous
    }

    private func finish() {
        if practice { Demo.practice = false; return done() }
        guide.model.finish(explained: explained)
        done()
    }
}

/// X1-B (Fernando, 20 nov 2026): el botón de seguir dice el verbo de lo que sigue, nunca «Continuar» o «Siguiente» a secas.
/// Como el camino cambia según lo que ya tienes (`plan`), el texto sale del paso que de verdad viene.
extension OnboardingModel {
    func ahead(after step: Step) -> Text {
        switch next(after: step) {
        case .tv: Text("Conectar tu TV")
        case .trakt: Text("Conectar Trakt")
        case .win: Text("Ver lo que trajimos")
        case .debrid: Text("Conectar tu nube")
        case .platforms: Text("Elegir plataformas")
        case .subtitles: Text("Conectar OpenSubtitles")
        case .done, .welcome, nil: Text("Terminar la guía")
        }
    }
}

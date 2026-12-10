import SwiftUI
import UIKit
import OrbitalCore
import OrbitalModels

/// 1 · Bienvenida (A1): el planeta atrapa siete pósters y la luna llega con un toque en la mano. Si nadie la toca en 12 s,
/// se enseña sola (B1, la vitrina): dos vueltas y se detiene en «Empezar». No sale con VoiceOver ni con «Reducir movimiento».
struct OnboardingWelcome: View {
    let next: () -> Void
    let skip: () -> Void
    @State private var guide: ModelObserver<OnboardingModel>
    @State private var appeared = false
    @State private var showsButton = false
    @State private var showsTop = false
    /// Cuántos de los cuatro renglones ya entraron (BV-T2).
    @State private var rows = 0
    @Environment(AppEnvironment.self) private var env
    @State private var moon = 0
    @State private var attract = false
    @State private var touched = 0
    /// El alto y ancho de la ventana (Mac): en una ventana apaisada la escena va a la izquierda y el texto a la derecha.
    @State private var window: CGSize = .zero
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// En pantalla ancha (iPad, Mac) la marca crece hasta `DS.Welcome.wideScale`.
    @Environment(\.horizontalSizeClass) private var sizeClass

    init(guide: OnboardingModel, next: @escaping () -> Void, skip: @escaping () -> Void) {
        _guide = State(wrappedValue: ModelObserver(guide)); self.next = next; self.skip = skip
    }

    /// El idioma, el nombre al centro de la fila y «Salir de la guía».
    @ViewBuilder private func topRow(_ model: OnboardingModel, compactSkip: Bool) -> some View {
        if split {
            // El Duo abierto y acostado: el nombre al centro de la mitad de la escena, no encima del pliegue.
            FoldHalves(splits: true) {
                ZStack { HStack { WelcomeLanguageMenu(settings: model.settings); Spacer(minLength: 0) }; wordmark }
            } trailing: {
                HStack { Spacer(minLength: 0); GuideSkip(action: skip, compact: compactSkip) }
            }
        } else {
            CenterBetween(gap: DS.Space.s2) {
                WelcomeLanguageMenu(settings: model.settings)
                wordmark
                GuideSkip(action: skip, compact: compactSkip)
            }
        }
    }

    private var wordmark: some View {
        OrbitalWordmark(size: DS.Welcome.wordmark, showsMark: false).fixedSize().hidden()
            .overlay { if showsTop { OrbitalWordmark(size: DS.Welcome.wordmark, animated: true, showsMark: false).foregroundStyle(DS.text).fixedSize().transition(.opacity) } }
    }

    /// El Duo abierto y acostado, o una ventana de Mac apaisada (950 × 667 de entrada): apilados, el texto se comía el alto
    /// y la marca quedaba en un tercio de su tamaño con aire vacío alrededor (10 dic 2026).
    private var split: Bool {
        DS.Fold.splits || (ThisDevice.isMac && window.width > window.height * DS.Welcome.macSplitAspect)
    }

    private func scene(_ model: OnboardingModel) -> some View {
        // En un iPhone chico (SE) la escena se encoge para que el texto y «Empezar» quepan.
        GeometryReader { geo in
            // Partida en dos, la escena tiene media ventana de ancho: también cabe a lo ancho (los pósters se salían del borde).
            let wide = split ? geo.size.width / DS.Welcome.sceneWidth : .infinity
            let scale = min(sizeClass == .regular ? DS.Welcome.wideScale : 1, geo.size.height / DS.Welcome.sceneHeight, wide)
            ZStack {
                OrbitCatch(posters: model.candidates) { moon += 1 }
                    .opacity(attract ? 0 : 1)
                if attract { AttractFilm(posters: model.candidates) { attract = false } }
            }
            .scaleEffect(scale)
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .frame(maxHeight: DS.Welcome.sceneHeight * DS.Welcome.wideScale)
        .layoutPriority(1)   // la marca toma su alto antes que los espacios (si no, se quedaba chica en el iPad y la Mac)
    }

    private var pitch: some View {
        // BV-T2 (Fernando, 18 nov 2026): el titular y cuatro renglones con ícono que entran al ritmo de la órbita.
        VStack(alignment: .center, spacing: DS.Space.s4) {
            Text("Todo lo que quieres ver, en un solo lugar.").recipe(.display, color: DS.text)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .opacity(appeared ? 1 : 0)
                .offset(y: appeared ? 0 : DS.Welcome.rise)
            VStack(alignment: .leading, spacing: DS.Space.s2) {
                ForEach(Array(WelcomeRow.rows(env.services.capabilities).enumerated()), id: \.offset) { i, row in
                    WelcomeRowView(row: row, shown: rows > i)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
    }
        .frame(maxWidth: .infinity)
    }

    private var start: some View {
        Button(action: next) { Text("Empezar").frame(maxWidth: .infinity) }
            .dsPrimaryButton().dsControlSize(.large)
            .frame(maxWidth: DS.Welcome.buttonWidth)
            .opacity(showsButton ? 1 : 0)
            .accessibilityIdentifier("guide-next")
    }

    var body: some View {
        let model = guide.model
        VStack(spacing: DS.Space.s6) {
            // BV-L1 (Fernando, 18 nov 2026): el idioma en un globo arriba a la izquierda; «Saltar» a la derecha.
            // El nombre arriba del planeta, al centro de esta fila (Fernando, 18 nov 2026): aquí no le quita alto a la escena.
            // Va solo la palabra (el planeta de abajo hace de marca); la luna cae cuando la fila entra.
            // En una fila angosta (el iPhone Duo cerrado con la barra al costado, ~325 pt; 27 nov 2026) el nombre se encimaba
            // con «Salir de la guía»: si no cabe centrado sin tocar a los lados, «Salir» queda en su ícono (con su nombre
            // para VoiceOver).
            // Con letra de accesibilidad el idioma crecía hasta encimarse con el nombre (que no crece): la fila se queda en la
            // letra de los controles (`dsChromeType`), como las barras.
            ViewThatFits(in: .horizontal) { topRow(model, compactSkip: false); topRow(model, compactSkip: true) }
                .dsChromeType()
                .opacity(showsTop ? 1 : 0)
            if split {
                // El Duo abierto y acostado: la escena en la mitad izquierda y el texto con «Empezar» en la derecha; nada cruza
                // el pliegue (antes el titular y la lista iban centrados encima de él; 30 nov 2026).
                FoldHalves(splits: true, system: true) { scene(model) } trailing: { VStack(spacing: DS.Space.s6) { pitch; start } }
                    .frame(maxHeight: .infinity)
            } else {
                Spacer(minLength: DS.Space.s4)
                scene(model)
                Spacer(minLength: DS.Space.s4)
                pitch
                start
            }
        }
        .padding(.vertical, DS.Space.s6)
        .padding(.horizontal, split ? DS.Space.gutter : DS.Space.s6)
        .frame(maxWidth: split ? nil : DS.Guide.readable)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Backdrop())
        .onGeometryChange(for: CGSize.self) { $0.size } action: { window = $0 }
        .contentShape(Rectangle())
        .simultaneousGesture(TapGesture().onEnded {
            touched += 1; attract = false
            // F (18 nov 2026): un toque antes de que salga «Empezar» no se pierde: el texto y el botón salen ya (parecía trabada).
            if !showsButton { withAnimation(DS.Motion.base(reduceMotion)) { appeared = true; showsTop = true; rows = WelcomeRow.count; showsButton = true } }
        })
        .dsFeedback(.impact(flexibility: .soft), trigger: moon)
        .task { await model.loadCandidates() }
        .task {
            if reduceMotion { appeared = true; showsTop = true; rows = WelcomeRow.count; showsButton = true; return }
            _ = await Task.nap(for: .seconds(DS.Welcome.topAt))
            withAnimation(DS.Motion.fade) { showsTop = true }
            _ = await Task.nap(for: .seconds(DS.Welcome.phraseAt - DS.Welcome.topAt))
            withAnimation(DS.Motion.enter(reduceMotion)) { appeared = true }
            // Los renglones, en una ola que se acorta (cada uno llega un poco más pegado al anterior).
            var at = DS.Welcome.phraseAt
            for (i, start) in DS.Welcome.rowsAt.enumerated() {
                guard await Task.nap(for: .seconds(start - at)) else { return }; at = start
                guard rows <= i else { continue }
                withAnimation(DS.Motion.enter(reduceMotion)) { rows = i + 1 }
            }
            _ = await Task.nap(for: .seconds(max(0, DS.Welcome.buttonAt - at)))
            withAnimation(DS.Motion.base(reduceMotion)) { showsButton = true }
        }
        // B1: la vitrina, a los 12 s sin tocar (cada toque vuelve a contar).
        .task(id: touched) {
            guard !reduceMotion, !UIAccessibility.isVoiceOverRunning, touched == 0 else { return }
            _ = await Task.nap(for: DS.Attract.idle)
            guard !Task.isCancelled else { return }
            withAnimation(DS.Motion.fade) { attract = true }
        }
    }
}

/// La vitrina (B1): la bienvenida se enseña sola. La luna se posa en un póster, el póster se vuelve su ficha, se encienden
/// los tres pasos de la nube y «Ver» se presiona. Dos vueltas y regresa a la órbita (`finished`).
struct AttractFilm: View {
    @Environment(\.titleName) var titleName
    let posters: [Suggestion]
    let finished: () -> Void
    @State private var scene = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let scenes = 4

    var body: some View {
        let pick = posters.first
        ZStack {
            switch scene % Self.scenes {
            case 0:
                // Encuentra qué ver: tres pósters y la luna sobre el de en medio.
                HStack(spacing: DS.Space.s2) {
                    ForEach(Array(posters.prefix(3).enumerated()), id: \.offset) { i, item in
                        PosterView(url: item.poster, title: titleName(item.title, id: item.imdb, kind: item.kind), maxPoints: DS.Welcome.posterHeight * 2)
                            .frame(height: DS.Welcome.posterHeight * 2)
                            .overlay(alignment: .topTrailing) {
                                if i == 1 { Circle().fill(DS.brandMoon).frame(width: DS.Welcome.moon, height: DS.Welcome.moon) }
                            }
                            .scaleEffect(i == 1 ? 1 : DS.Explainer.restScale)
                    }
                }
            case 1:
                // Su ficha: el póster grande, el título y «Ver».
                VStack(spacing: DS.Space.s2) {
                    PosterView(url: pick?.poster, title: pick.map { titleName($0.title, id: $0.imdb, kind: $0.kind) } ?? "", maxPoints: DS.Welcome.planet * 2)
                        .frame(height: DS.Welcome.planet * 1.6)
                    if let pick { Text(verbatim: titleName(pick.title, id: pick.imdb, kind: pick.kind)).recipe(.cardTitle, color: DS.text) }
                }
            case 2:
                DebridFlowStrip()
            default:
                Label("Ver", systemImage: "play.fill").recipe(.cardTitle, color: DS.onPrimary)
                    .padding(.horizontal, DS.Space.s6).padding(.vertical, DS.Space.s2)
                    .background(DS.primary, in: Capsule())
                    .scaleEffect(DS.Explainer.restScale)
            }
        }
        .id(scene)
        .transition(.opacity)
        .frame(maxWidth: .infinity, minHeight: DS.Welcome.orbitWidth)
        .accessibilityHidden(true)
        .task {
            for i in 1...(Self.scenes * DS.Attract.rounds) {
                guard await Task.nap(for: i % Self.scenes == 3 ? DS.Attract.scene * 2 : DS.Attract.scene) else { return }
                guard !Task.isCancelled else { return }
                if i == Self.scenes * DS.Attract.rounds { withAnimation(DS.Motion.fade) { finished() }; return }
                withAnimation(DS.Motion.fade) { scene = i }
            }
        }
    }
}

/// BV-L1: el globo con el nombre del idioma. Un toque abre el menú (Español / English); cambia toda la app al momento.
struct WelcomeLanguageMenu: View {
    @State private var settings: ModelObserver<SettingsModel>

    init(settings: SettingsModel) { _settings = State(wrappedValue: ModelObserver(settings)) }

    var body: some View {
        let model = settings.model
        let language = model.settings.uiLanguage
        Menu {
            Picker(selection: Binding(get: { language }, set: { v in model.update { $0.uiLanguage = v }; Self.applyToApp(v); NotificationButtons.register(language: v, tv: AppEnvironment.shared.services.orbitalOn) })) {
                Text(verbatim: "Español").tag("es")
                Text(verbatim: "English").tag("en")
            } label: { Text("Idioma de la app") }
        } label: {
            HStack(spacing: DS.Space.s1) {
                Image(systemName: "globe")
                Text(verbatim: language == "en" ? "English" : "Español")
                Image(systemName: "chevron.down").font(DS.styled(.caption).weight(DS.Weight.strong))
            }
            .foregroundStyle(DS.textMuted)
        }
        .accessibilityIdentifier("guide-language")
        .accessibilityLabel(Text("Idioma de la app"))
    }

    /// En la guía de práctica los ajustes son aparte (en memoria): el idioma que eliges ahí también es el de la app de verdad
    /// (antes, al cerrar la guía, la app volvía al idioma de antes). Fuera de la práctica es el mismo almacén y no cambia nada.
    static func applyToApp(_ language: String) {
        let real = AppEnvironment.shared.services.settings
        guard real.value.uiLanguage != language else { return }
        real.update { $0.uiLanguage = language }
    }
}

/// Tres piezas en una fila: la primera a la izquierda, la última a la derecha y la de en medio al centro de la fila. Su ancho
/// ideal es el que hace falta para que la de en medio quede centrada sin tocar a las otras (así `ViewThatFits` sabe si cabe).
private struct CenterBetween: Layout {
    let gap: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let sizes = subviews.map { $0.sizeThatFits(.unspecified) }
        guard sizes.count == 3 else { return .zero }
        let ideal = 2 * max(sizes[0].width, sizes[2].width) + sizes[1].width + 2 * gap
        return CGSize(width: proposal.width ?? ideal, height: sizes.map(\.height).max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard subviews.count == 3 else { return }
        subviews[0].place(at: CGPoint(x: bounds.minX, y: bounds.midY), anchor: .leading, proposal: .unspecified)
        subviews[1].place(at: CGPoint(x: bounds.midX, y: bounds.midY), anchor: .center, proposal: .unspecified)
        subviews[2].place(at: CGPoint(x: bounds.maxX, y: bounds.midY), anchor: .trailing, proposal: .unspecified)
    }
}

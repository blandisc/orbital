import SwiftUI
import OrbitalCore
import OrbitalModels

/// El control de tu Orbital, en una hoja con dos alturas (como el reproductor de Música): corta, el control de lo que se
/// ve en la TV (pausa, ±10, siguiente…); estirada hacia arriba, además el control completo de la consola: el pad
/// (`TouchPad`), sus teclas (`RemoteKey`) y «Escribir» cuando la TV tiene dónde.
struct RemoteSheet: View {
    @Environment(\.titleName) var titleName
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    var tvNow: ModelObserver<TVNowModel>
    @Binding var large: Bool
    let onContinueHere: (OrbitalRemote.NowPlaying) -> Void
    /// En un panel fijo a la derecha (ventana ancha: iPad horizontal, Mac) en vez de una hoja: con título y «Cerrar», siempre
    /// completo. Sin esto, la hoja de siempre (el iPhone no cambia).
    var close: (() -> Void)? = nil
    @State var compactHeight: CGFloat = DS.Remote.padHeight
    var measureHeight: ((CGFloat) -> Void)?
    /// El alto del control completo, medido: la hoja estirada mide eso (sin hueco abajo) y, como no llega a la altura
    /// completa de la pantalla, iOS la deja de vidrio translúcido como la corta (a la altura completa la vuelve opaca).
    @State var fullHeight: CGFloat = DS.Remote.padHeight * 4
    @State var holdsPreparedHeight = false
    var playbackTarget: String?
    /// Lo que mide el contenido ahora mismo; la hoja lo alcanza un instante después (`settle`), cuando el contenido dejó de
    /// cambiar, y en una sola animación. Antes tomaba cada medida al vuelo: al pasar del menú de la TV al reproductor el
    /// contenido cambiaba en dos pasos y la hoja bajaba y subía; al ocultar los sustos brincaba.
    @State private var measuredCompact: CGFloat?
    @State private var measuredFull: CGFloat?
    @State private var settling: Task<Void, Never>?
    /// Una o dos alturas, congelado mientras se pone al día (`holdsHeight`).
    @State private var heldSingle: Bool?
    /// La primera medida va directa (la hoja abre ya de su alto); la espera es solo para lo que cambia después.
    @State private var measuredOnce = false
    /// El alto del panel del iPad (`panel`): su contenido mide al menos eso y el control llega al borde de abajo.
    @State var panelHeight: CGFloat = 0
    /// El lugar que iOS guarda abajo del panel (la barrita de inicio): el panel lo usa, y abajo queda el mismo margen que a los lados.
    @State var panelBottomInset: CGFloat = 0
    @State var text = ""
    /// Lo que ya tiene la TV de lo que escribiste (para mandar solo la diferencia).
    @State private var sentText = ""
    /// El teclado del campo está arriba: el control se queda en «escribiendo» aunque la TV ya esté en los resultados.
    @State var editing = false
    /// Cuándo se mandó «Buscar»: uno repetido en menos de un segundo no sale (la TV abrió un juego con dos seguidos).
    @State private var submittedAt = Date.distantPast
    @State private var speech = SpeechInput()
    @State private var reply: OrbitalRemote.VoiceReply?
    @State private var asking = false
    /// La pregunta en camino a tu Orbital: la X y el botón de detener la cortan (sin conexión tardaba hasta 20 s en rendirse y
    /// el renglón no dejaba salir).
    @State private var askTask: Task<Void, Never>?
    @State private var showsGuide = false
    /// La respuesta abierta en el renglón de la voz (se pliega sola: `DS.Remote.replyStays`).
    @State private var replyOpen = false
    /// Lo último que hizo, como pista un rato después de plegarse («✓ Poniendo The Office · T2 E5»).
    @State private var lastAnswer: String?
    /// Lo último que dijiste, para «Probar otra vez».
    @State private var lastSaid: String?
    /// Qué tramo de la conexión falló cuando la orden no llegó.
    @State private var issue: ConnectionIssue?
    @State private var collapsing: Task<Void, Never>?
    @State var pickingEpisode = false
    /// IV-A: la hoja «Cómo lo ves» (idioma, subtítulos y versión).
    @State var showsWatch = false
    /// Cuál de las tres frases del momento sale de pista: otra cada vez que abres el control.
    @State private var hintIndex = Int.random(in: 0..<3)
    @State var showsScares = false
    /// En el reproductor o la TV en vivo, el pad va plegado (lo de arriba es lo que se usa); se abre a mano.
    @State var showsPad = false   // sin private: lo usa RemoteSheet+Panel
    /// El eco de CT-A en el pad (`RemoteSheet+Modes`): lo que quedó enfocado en la TV tras tu última tecla.
    @State var echo: String?
    @Environment(\.scenePhase) private var scenePhase
    /// Qué tramo falló cuando la TV no contesta (la línea de arriba, CT-C).
    @State var linkIssue: ConnectionIssue?
    /// El póster, el nombre y la voz son los mismos en las dos alturas: viajan de un lugar al otro (`remoteMorph`).
    @Namespace var morph
    @Environment(AppEnvironment.self) var env

    /// Una sola altura: sin nada en la TV, o si la corta topa igual que la completa (letra muy grande en pantalla baja).
    /// La hoja completa cabe sin deslizarse (con letra grande puede no caber: `maxHeightFitted`).
    private var fullFits: Bool { RemoteRules.fullFits(large: large, measured: measuredFull, estimate: fullHeight, limit: DS.Remote.maxHeightFitted) }
    private var singleHeight: Bool {
        // Una actualización puede vaciar la sesión un instante. La hoja de la actividad conserva también sus alturas disponibles.
        if holdsPreparedHeight { return compactHeight >= fullHeight }
        return heldSingle ?? (tvNow.model.now == nil || compactHeight >= fullHeight)
    }
    /// Mientras se pone al día (al volver a la app o al abrirla), la hoja no cambia de alto: lo de adentro cambia varias veces
    /// en un segundo («Poniéndose al día…», lo que hay en la TV, los controles) y la hoja crecía y se encogía con cada uno
    /// (Fer, 15 dic 2026: «le dan ahí ataques de crecimiento»). Al quedar al día toma su alto una sola vez.
    private var holdsHeight: Bool { measuredOnce && [.connecting, .catchingUp].contains(tvNow.model.link) }

    /// La primera medida se toma antes de presentar la hoja. No arranca tareas de voz ni de conexión.
    var body: some View {
        if let measureHeight {
            Group {
                if large { sheetContents(tvNow.model, measuring: true) }
                else { topBlock(tvNow.model).dsSheetContent(bottom: false, top: 0) }
            }
            .dsChromeType()
            .fixedSize(horizontal: false, vertical: true)
            .hidden().accessibilityHidden(true).allowsHitTesting(false)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height in
                if height > 0 { measureHeight(large ? Self.fullSize(height) : Self.compactSize(height)) }
            }
        } else { presented }
    }

    private static func compactSize(_ height: CGFloat) -> CGFloat {
        min(height + DS.Remote.sheetTop + DS.Remote.compactFoot, DS.Remote.maxHeightFitted)
    }

    private static func fullSize(_ height: CGFloat) -> CGFloat {
        min(height + DS.Remote.sheetAllowance, DS.Remote.maxHeightFitted)
    }

    private func topBlock(_ model: TVNowModel) -> some View {
        VStack(alignment: .leading, spacing: DS.Space.s2) {
            if !large || model.now == nil { linkLine(model) }
            header(model)
        }
    }

    private func sheetContents(_ model: TVNowModel, measuring: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: large ? DS.Remote.blockGap : DS.Space.s2) {   // ds-exception: la hoja del control no lleva título; sus bloques van a su ritmo
            topBlock(model)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height in
                    if !measuring && !large { measuredCompact = Self.compactSize(height); settle() }
                }
            if large { full(model).startsAfterFold().transition(.opacity) }
            else { compactFoot(model).frame(minHeight: DS.Size.touchTarget) }
        }
        .dsSheetContent(top: DS.Remote.sheetTop)
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height in
            if !measuring && large { measuredFull = Self.fullSize(height); settle() }
        }
    }

    /// El mapa llega por red. Ocupa el mismo pie que la pista de estirar, sin subir la hoja otra vez.
    @ViewBuilder private func compactFoot(_ model: TVNowModel) -> some View {
        if let scares = model.scares, model.now != nil {
            Button { withAnimation(DS.Motion.smooth(reduceMotion)) { showsScares.toggle() } } label: {
                Label(showsScares ? "Ocultar los sustos" : "Mapa de sustos · \(scares.count)", systemImage: showsScares ? "chevron.up" : "bolt.heart")
                    .recipe(.label, color: DS.text)
            }
            .dsSecondaryButton().dsControlSize(.large).frame(maxWidth: .infinity)
            .accessibilityIdentifier("remote-scares")
        } else {
            Label("Estira hacia arriba para el control completo", systemImage: "chevron.compact.up")
                .recipe(.caption, color: DS.textFaint).frame(maxWidth: .infinity)
        }
    }

    @ViewBuilder private var presented: some View {
        let model = tvNow.model
        Group {
            // iPad y Mac (CT2, 11 nov 2026): en el panel de la derecha, arriba lo que suena y abajo el control (`panel`).
            if let close { panel(model, close: close) } else {
                ScrollView {
                    sheetContents(model)
                }
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("remote-sheet")   // RemoteSegunLaTeleUITests mide el aire de abajo contra el de los lados
                .scrollDisabled(!large && compactHeight < DS.Remote.maxHeightFitted)   // corta y sin caber (letra grande): se desliza
                // La completa llega a la orilla de la hoja (sin la barrita muerta abajo). La que no cabe (letra grande) se desliza
                // y al final deja su pie, como la que cabe: lo último termina arriba de la barrita de inicio, con el mismo aire
                // que a los lados. Respetar ahí el lugar de la barrita dejaba 56 pt muertos abajo contra 23 a los lados (AX-L,
                // 17 Pro, 14 dic 2026: la hoja de iOS 27 ya flota arriba de la barrita).
                .ignoresSafeArea(.container, edges: large ? .bottom : [])
                .contentMargins(.bottom, RemoteRules.scrollFoot(large: large, fullFits: fullFits, foot: DS.Remote.sheetFloatFoot), for: .scrollContent)
            }
        }
        .scrollBounceBehavior(.basedOnSize)
        .dsChromeType()   // regla «Las barras fijas no se salen con letra grande»: el control no pierde sus nombres ni el volumen
        .presentationContentInteraction(.resizes)   // deslizar mueve la hoja primero y luego el contenido (antes se peleaban)
        // Sin nada en la TV la hoja corta no tiene qué enseñar (quedaba «Tu Orbital» y un hueco, y bajarla se atoraba ahí):
        // solo la altura completa, y bajarla la cierra.
        .presentationDetents(singleHeight ? [.height(fullHeight)] : [.height(compactHeight), .height(fullHeight)], selection: Binding(
            get: { large || singleHeight ? .height(fullHeight) : .height(compactHeight) },
            set: { value in
                if value == .height(fullHeight) { large = true }
                else if !singleHeight && value == .height(compactHeight) { large = false }
            }))
        .onChange(of: singleHeight) { _, single in if single { large = true } }
        .onChange(of: large) { _, _ in releasePreparedHeight() }
        .onChange(of: model.mode) { _, mode in
            guard model.link == .fresh else { return }
            // El aviso llega cuando la TV acepta el envío. La llegada del video sustituye el contenido dentro de la hoja.
            if let playbackTarget {
                guard model.now?.metaID == playbackTarget, mode != .video, mode != .live else { return }
            }
            releasePreparedHeight()
        }
        .onChange(of: WindowMetrics.column.width) { _, _ in releasePreparedHeight() }
        .onChange(of: WindowMetrics.halves?.first) { _, _ in releasePreparedHeight() }
        .onChange(of: DS.Remote.tight) { _, _ in releasePreparedHeight() }
        .onChange(of: typeSize) { _, _ in releasePreparedHeight() }
        .onChange(of: voicePhase) { _, _ in releasePreparedHeight() }
        .onChange(of: holdsHeight) { _, holding in heldSingle = holding ? singleHeight : nil; if !holding { settle() } }
        .presentationDragIndicator(.visible)
        .fittedFormSizing(idealHeight: large ? fullHeight : compactHeight)   // iPad y Mac: tarjeta del alto del control (ahí abre siempre completo: `MainTabs`)
        .presentationBackgroundInteraction(.disabled)
        // Vidrio en las dos alturas (la estirada no llega a la altura completa, que iOS volvería opaca).
        // El vidrio nativo se vuelve opaco al estirar la hoja; el control lo pide en las dos alturas.
        .presentationBackground { Rectangle().fill(.clear).glassEffect(.regular, in: Rectangle()) }   // ds-exception: vidrio en las dos alturas del control
        .animation(DS.Motion.smooth(reduceMotion), value: large)
        // Abrir o cerrar el Duo: el control pasa de una forma a la otra en un movimiento (las teclas acuestan su nombre, la voz
        // y el pad se acomodan), sin brincos (Fer, 11 dic 2026: «se abra con una animación elegante de un estado a otro»).
        .animation(DS.Motion.smooth(reduceMotion), value: DS.Remote.tight)
        .animation(DS.Motion.smooth(reduceMotion), value: showsScares)
        // El renglón de la voz crece y se pliega con lo de abajo en el mismo movimiento (nada brinca después).
        .animation(DS.Motion.smooth(reduceMotion), value: voicePhase)
        // Al cerrarlo, la respuesta que faltaba ya no se dice ni abre nada (antes hablaba y podía abrir el reproductor después).
        .onDisappear { speech.cancel(); stopAsking(); collapsing?.cancel(); settling?.cancel(); model.setRemoteOpen(false) }
        .onAppear { model.setRemoteOpen(true) }   // con el control abierto, la TV se consulta más seguido
        .task(id: "\(model.context)·\(model.now?.metaID ?? "")·\(model.now?.live == true)") { await model.loadHints() }   // las frases del momento
        .task(id: model.now?.metaID) { await model.loadScares() }   // el mapa de sustos de la película que suena
        // Los controles conectados (IN2-A), al abrir y cada tanto: un control que se apagó deja de salir.
        // Solo con la app al frente (en segundo plano no se ve y gasta batería).
        .task(id: "\(model.mode)·\(scenePhase == .active)") {
            guard scenePhase == .active else { return }
            while !Task.isCancelled {
                await model.loadPlayers()
                guard await Task.nap(for: .seconds(TVNowModel.playersSeconds)) else { return }
            }
        }
        // Se cayó: qué tramo falló, para decirlo arriba (CT-C). Al volver, se borra solo.
        .task(id: model.unreachable) { linkIssue = model.unreachable ? await model.diagnoseConnection() : nil }
        .background { if let scares = model.scares, let now = model.now { ScareWatcher(now: now, fetchedAt: model.fetchedAt, scares: scares) } }
        // Los botones de volumen del iPhone suben y bajan la TV mientras el control está abierto (como el del Apple TV).
        .background { if model.isConfigured { HardwareVolumeButtons { up in Task { await model.changeVolume(by: up ? 5 : -5) } } } }
        #if DEBUG
        .task { if Demo.isOn, Demo.open == "voice-guide" { showsGuide = true }; if Demo.isOn, Demo.open == "remote-pad" { showsPad = true } }   // -demo-open voice-guide: la guía, para capturas
        #endif
        .appSheet(isPresented: $showsGuide) {
            NavigationStack {
                VoiceGuideView(hints: model.hints, nowTitle: model.now?.title) { phrase in
                    showsGuide = false
                    say(model, phrase)
                }
                .toolbar { ToolbarItem(placement: .confirm) { Button("Listo") { showsGuide = false } } }
            }
        }
        .appSheet(isPresented: $showsWatch) { RemoteWatchSheet(model: model) }
        .appSheet(isPresented: $pickingEpisode) {
            if let now = model.now, let seriesID = now.metaID {
                EpisodePickerSheet(title: titleName(now.title, id: now.metaID, kind: now.kind), currentVideoID: now.videoID,
                                   load: { await VoiceAssistant(services: env.services, tvNow: model).episodes(seriesID: seriesID) },
                                   play: { season, episode in
                                       answer(model) { await $0.playEpisode(seriesID: seriesID, episode: episode, season: season.season, title: now.title) }
                                   })
            }
        }
    }

    /// El primer tamaño visible de una actividad no cambia con las respuestas de red ni con las mediciones de la apertura.
    /// Se vuelve a ajustar al cambiar de modo, de postura o al abrir un control que sí necesita más espacio.
    private func releasePreparedHeight() {
        guard holdsPreparedHeight else { return }
        holdsPreparedHeight = false
        settle()
    }

    /// La hoja alcanza lo que mide su contenido cuando este deja de cambiar, con la misma animación que lo de adentro.
    private func settle() {
        settling?.cancel()
        guard !holdsPreparedHeight else { return }
        if holdsHeight { return }   // se aplica al quedar al día (`onChange(of: holdsHeight)`)
        if !measuredOnce {
            measuredOnce = true
            if let measuredCompact { compactHeight = measuredCompact }
            if let measuredFull { fullHeight = measuredFull }
            return
        }
        settling = Task { @MainActor in
            _ = await Task.nap(nanoseconds: UInt64(DS.Remote.heightSettle * 1_000_000_000))
            guard !Task.isCancelled else { return }
            withAnimation(DS.Motion.smooth(reduceMotion)) {
                if let measuredCompact { compactHeight = measuredCompact }
                if let measuredFull { fullHeight = measuredFull }
            }
        }
    }

    /// La voz: lo que dices lo atiende el iPhone (descargar, seguir aquí, las teclas) o tu Orbital (`VoiceAssistant`); la
    /// respuesta se enseña y se dice en voz alta, en el idioma de la app.
    private func listen(_ model: TVNowModel) {
        if speech.listening { speech.finish(); return }
        if asking { stopAsking(); return }   // el botón de detener mientras se espera la respuesta
        let language = env.services.appSettings.uiLanguage
        // El nombre de lo que se ve en la TV, para que el dictado lo escriba bien («descarga Shōgun»).
        let hints = ["Orbital"] + [model.now?.title, model.now?.channel].compactMap { $0 }
        Task {
            await speech.start(language: language, hints: hints) { said in lastSaid = said; answer(model) { await $0.handle(said) } }
        }
    }

    /// Lo que contestó (a lo que dijiste o a la opción que tocaste): se enseña, se dice y, si es «sigue aquí», se hace.
    /// `aloud`: solo lo que dijiste con la voz se contesta en voz alta; una frase de ejemplo que tocaste se contesta en el renglón,
    /// callada (Fer, 11 dic 2026: «no quiero que cuando le picas un comando de prueba lo reproduzca con voz»).
    private func answer(_ model: TVNowModel, aloud: Bool = true, _ ask: @escaping @MainActor (VoiceAssistant) async -> VoiceAssistant.Outcome) {
        guard !asking else { return }
        let language = env.services.appSettings.uiLanguage
        collapsing?.cancel(); issue = nil; lastAnswer = nil
        asking = true; reply = nil
        askTask = Task {
            let outcome = await ask(VoiceAssistant(services: env.services, tvNow: model))
            guard !Task.isCancelled else { return }   // la cancelaste: no se enseña ni se dice nada
            asking = false; askTask = nil
            var shown = outcome.reply
            shown.speech = Strings.message(outcome.speech, language: language)
            // Una tecla («pausa» la atiende el iPhone) no tiene nada que enseñar: el renglón no se abre.
            if shown.speech.isEmpty && shown.choices.isEmpty && shown.ok { reply = nil; return }
            reply = shown; replyOpen = true
            if aloud { speech.speak(shown.speech, language: language) }
            if outcome.continueHere, let now = model.now { onContinueHere(now) }
            if outcome.guide { showsGuide = true }
            // No llegó: qué tramo falló (iPhone → túnel → tu Orbital).
            if !shown.ok {
                let found = await model.diagnoseConnection()
                if replyOpen { issue = found }
            }
            // Con varias, se queda abierto hasta que elijas o lo cierres; lo demás se pliega solo.
            if shown.choices.isEmpty && shown.ok { collapseLater() }
        }
    }

    /// Dejar de esperar la respuesta (la X o el botón de detener): el renglón vuelve a quieto al momento.
    private func stopAsking() {
        askTask?.cancel(); askTask = nil
        asking = false; reply = nil; issue = nil
    }

    /// Mandar una frase tal cual (la pista, la guía, «otro»), como si la hubieras dicho.
    func say(_ model: TVNowModel, _ phrase: String) {
        lastSaid = phrase
        answer(model, aloud: false) { await $0.handle(phrase) }
    }

    /// El renglón se pliega a los pocos segundos y deja la respuesta como pista otro rato.
    private func collapseLater() {
        collapsing?.cancel()
        collapsing = Task { @MainActor in
            _ = await Task.nap(nanoseconds: UInt64(DS.Remote.replyStays * 1_000_000_000))
            guard !Task.isCancelled else { return }
            collapse()
        }
    }

    func collapse() {
        collapsing?.cancel()
        guard replyOpen else { return }
        let answered = reply?.ok == true && reply?.choices.isEmpty == true ? reply?.speech : nil
        replyOpen = false; issue = nil
        lastAnswer = answered.flatMap { $0.isEmpty ? nil : $0.trimmingCharacters(in: CharacterSet(charactersIn: ".")) }
        guard lastAnswer != nil else { return }
        collapsing = Task { @MainActor in
            _ = await Task.nap(nanoseconds: UInt64(DS.Remote.answerHintStays * 1_000_000_000))
            guard !Task.isCancelled else { return }
            withAnimation(DS.Motion.base(reduceMotion)) { lastAnswer = nil }
        }
    }

    /// En qué está el renglón de la voz.
    private var voicePhase: VoiceRow.Phase {
        if speech.listening { return .listening }
        if asking { return .asking }
        return replyOpen && reply != nil ? .open : .idle
    }

    /// Una tecla del mando: su nombre es el de la leyenda de la TV para esa tecla si la consola la manda (lo que dice el pie de
    /// la pantalla); si no, el de siempre. Que no salga en el pie no quiere decir que no haga nada (en Inicio A, X y Y están en
    /// los botones del destacado), así que nunca se atenúa.
    func key(_ model: TVNowModel, _ symbol: String, _ legendKey: String?, _ fallback: Text,
                     _ action: OrbitalRemote.InputAction, hold: OrbitalRemote.InputAction? = nil, crowded: Bool = false) -> some View {
        let named = legendKey.flatMap { model.legend[$0] }
        return RemoteKey(symbol: symbol, title: named.map { Text(tv: $0) } ?? fallback,
                         longPress: hold.map { held in { Task { await model.press(held) } } }, crowded: crowded) {
            collapse()
            Task { await model.press(action) }
        }
        .accessibilityIdentifier("remote-\(action.rawValue)")   // fijo aunque el nombre cambie con la leyenda
    }

    /// Lo que se ve en la TV (el control de siempre) o, si nada se reproduce, solo el nombre de tu Orbital.
    @ViewBuilder private func header(_ model: TVNowModel) -> some View {
        if large, let now = model.now {
            HStack(spacing: DS.Space.s2) {   // estirada: lo que se ve en la TV en un renglón (póster, nombre y pausa)
                if !DuoNowArt.shown(typeSize), !DS.Remote.tight { PosterView(url: now.art, title: titleName(now.title, id: now.metaID, kind: now.kind), aspect: DS.Poster.aspect, whole: true, fallback: now.artFallback).frame(width: DS.Size.thumbSmall).remoteMorph("poster", in: morph) }
                VStack(alignment: .leading, spacing: DS.Space.s1) {
                    Text(now.live ? (now.channel ?? now.title) : now.title).recipe(.cardTitle).lineLimit(1)
                        .remoteMorph("title", in: morph)
                    linkLine(model)
                }
                Spacer(minLength: DS.Space.s2)
                if model.context == .player || model.context == .live {
                    // Reproduciendo o en vivo (la pausa ya está en sus teclas): el pad, para moverte por la TV cuando quieras.
                    DSIconButton(symbol: showsPad ? "play.rectangle" : "hand.point.up.left", label: showsPad ? (model.context == .live ? LocalizedStringKey("Volver a los canales") : LocalizedStringKey("Volver al reproductor")) : LocalizedStringKey("Moverte por la TV"),
                                 prominent: !showsPad) {
                        withAnimation(DS.Motion.smooth(reduceMotion)) { showsPad.toggle() }
                    }
                    .accessibilityIdentifier("remote-pad-button")
                } else if !now.live {
                    DSIconButton(symbol: now.paused ? "play.fill" : "pause.fill", label: now.paused ? "Seguir viendo" : "Pausa", prominent: true) {
                        Task { await model.control("toggle") }
                    }
                }
            }
            .transition(.opacity)   // lo que no viaja (la pausa, «En la TV») se funde en su lugar
            if DuoNowArt.shown(typeSize) { DuoNowArt(now: now, name: titleName(now.title, id: now.metaID, kind: now.kind)) }   // DU5-A: el Duo de pie, arriba lo que suena
        } else if let now = model.now {
            VStack(alignment: .leading, spacing: DS.Space.s2) {
                NowPlayingCard(now: now, fetchedAt: model.fetchedAt, busy: model.busy,
                               onAction: { action, delta in Task { await model.control(action, delta: delta) } },
                               onContinueHere: { onContinueHere(now) }, framed: false, scares: model.scares ?? [], morph: morph)
                // La voz, a la vista en la hoja corta (antes solo al estirarla).
                voice(model).remoteMorph("voice", in: morph)
                // Una película con mapa de sustos: un toque lo abre aquí mismo (la línea de tiempo, el siguiente y el aviso).
                if showsScares, let scares = model.scares {
                    ScarePanel(now: now, fetchedAt: model.fetchedAt, scares: scares).transition(Self.reveal)
                }
            }
            .transition(.opacity)
        } else {
            // Sin nada sonando, la línea de arriba ya dice cómo está la TV; aquí solo el aviso de volver a conectarlos. El juego
            // abierto (con «Cerrar») va en su propio control (`gameDeck`).
            RemoteStatusCard(tvNow: tvNow)
        }
    }

    /// Reproduciendo o en vivo: los botones y el pad ocupan el mismo lugar, del mismo alto, así la hoja no cambia de tamaño
    /// y solo se reacomoda lo de adentro: los botones se apagan y se encogen hacia arriba mientras el pad crece desde ahí
    /// (y al revés). Antes uno se iba, el otro llegaba y la hoja brincaba de alto un instante después.
    func deckOrPad<Deck: View>(_ model: TVNowModel, @ViewBuilder deck: () -> Deck) -> some View {
        VStack(spacing: DS.Remote.groupGap) { deck() }
            .frame(minHeight: DS.Remote.padModeHeight, alignment: .top)
            .opacity(showsPad ? 0 : 1)
            .scaleEffect(showsPad ? DS.Remote.morphScale : 1, anchor: .top)
            .blur(radius: showsPad && !reduceMotion ? DS.Remote.morphBlur : 0)
            .allowsHitTesting(!showsPad)
            .accessibilityHidden(showsPad)
            .overlay(alignment: .top) {
                if showsPad {
                    VStack(spacing: DS.Remote.groupGap) { padMode(model) }
                        .transition(reduceMotion ? .opacity : .opacity.combined(with: .scale(scale: DS.Remote.morphScale, anchor: .top)))
                }
            }
    }

    /// Cómo surge lo que cambia dentro del control: un fundido y un leve crecimiento desde arriba (y se va con un fundido).
    static let reveal = AnyTransition.asymmetric(insertion: .opacity.combined(with: .scale(scale: DS.Remote.revealScale, anchor: .top)),
                                                 removal: .opacity)

    func voice(_ model: TVNowModel) -> some View {
        // La voz, como Alexa: lo mismo que «Oye Siri, dile a Orbital…». La misma pieza en la hoja corta y estirada.
        var hint = model.hints.isEmpty ? nil : model.hints[hintIndex % model.hints.count]
        #if DEBUG
        if Demo.isOn, let said = Demo.voice { hint = said }   // -demo-voice "pon dune": esa pista, para tocarla en las pruebas
        #endif
        return VoiceRow(phase: voicePhase, transcript: speech.transcript, reply: reply,
                        hint: hint, lastAnswer: lastAnswer,
                        denied: speech.denied, heardNothing: speech.heardNothing, now: model.now, issue: issue,
                        actions: .init(
                            mic: { if voicePhase == .open { collapse() }; listen(model) },
                            guide: { showsGuide = true },
                            say: { say(model, $0) },
                            close: { if speech.listening { speech.cancel() }; if asking { stopAsking() }; collapse(); if voicePhase != .idle { replyOpen = false } },
                            other: { say(model, "otro") },
                            episodes: { pickingEpisode = true },
                            // Otra de las varias: se pone en la TV y solo cambia su letrero (el carrusel se queda).
                            choose: { choice in
                                Task {
                                    let outcome = await VoiceAssistant(services: env.services, tvNow: model).choose(choice)
                                    if outcome.ok { collapseLater(); return }
                                    // No llegó a la TV: se dice y qué tramo falló (antes decía «Poniéndose», se plegaba y nada).
                                    var shown = outcome.reply
                                    shown.speech = Strings.message(outcome.speech, language: env.services.appSettings.uiLanguage)
                                    reply = shown; replyOpen = true
                                    issue = await model.diagnoseConnection()
                                }
                            },
                            retry: { if let lastSaid { say(model, lastSaid) } },
                            checkConnection: { Task { issue = nil; issue = await model.diagnoseConnection() } }))
    }

    /// Escribir en la TV: si no tiene un campo abierto, abre su búsqueda con ese texto.
    func typing(_ model: TVNowModel, autoFocus: Bool) -> some View {
        RemoteTextField(text: $text, autoFocus: autoFocus, editing: $editing) {
            guard RemoteRules.sendsSearch(last: submittedAt, now: Date()) else { return }
            submittedAt = Date()
            let typed = text
            sentText = text   // lo que espera mandarse ya va aquí (no reemplaza el campo después de buscar)
            Task { await model.type(typed, submit: true, replace: true) }
        }
        .task(id: text) {
            // Mientras escribes, la TV lo va enseñando: el campo de la TV se reemplaza entero con lo que hay aquí (antes se
            // mandaban letras sueltas y si la TV ya tenía algo, se pegaba: «dune» + «x» = «dunex»).
            _ = await Task.nap(nanoseconds: DS.Remote.typeDebounce)
            guard !Task.isCancelled, text != sentText else { return }
            sentText = text
            await model.type(text, submit: false, replace: true)
        }
    }
}

/// Desde el dock, la altura corta se conoce antes de pedirle a iOS la primera animación.
/// Al estirarla o encogerla no se vuelve a preparar la apertura.
struct RemotePresentation: ViewModifier {
    @Binding var shown: Bool
    @Binding var large: Bool
    let tvNow: ModelObserver<TVNowModel>
    let linked: Bool
    let playbackTarget: String?
    let resume: (OrbitalRemote.NowPlaying) -> Void
    @Environment(\.scenePhase) private var phase
    @State private var initialHeight: CGFloat?
    @State private var candidateHeight: CGFloat?
    @State private var preparedPlayback = false

    func body(content: Content) -> some View {
        // El Centro de control abre la app antes de que su ventana esté activa.
        // Una vez abierta no se retira al bloquear el iPhone ni al salir y volver.
        let ready = initialHeight != nil
        // La actividad puede llegar antes que la ventana. Si ya conocemos el video, medimos su hoja completa antes de abrirla.
        let canPrepare = shown && (!linked || phase == .active)
        let now = tvNow.model.now
        let matchesTarget = playbackTarget == nil || now?.metaID == playbackTarget
        let measureFull = linked && large && now != nil && matchesTarget
            && [.video, .live].contains(tvNow.model.mode)
        content
            .background {
                if canPrepare && !ready && (!large || measureFull) {
                    RemoteSheet(tvNow: tvNow, large: .constant(large), onContinueHere: resume, measureHeight: { height in
                        if shown && initialHeight == nil { candidateHeight = height }
                    })
                }
            }
            .appSheet(isPresented: Binding(get: { shown && ready }, set: { if !$0 { shown = false } })) {
                RemoteSheet(tvNow: tvNow, large: $large, onContinueHere: resume, compactHeight: large ? DS.Remote.padHeight : initialHeight ?? DS.Remote.padHeight,
                            fullHeight: large ? initialHeight ?? DS.Remote.maxHeightFitted : DS.Remote.padHeight * 4,
                            holdsPreparedHeight: preparedPlayback, playbackTarget: playbackTarget)
            }
            .onChange(of: shown, initial: true) { _, visible in
                if !visible {
                    initialHeight = nil
                    candidateHeight = nil
                    preparedPlayback = false
                }
            }
            .task(id: candidateHeight) {
                guard let candidateHeight, canPrepare, !ready else { return }
                if measureFull {
                    // El estado de conexión y la ventana pueden cambiar al volver del sistema. La primera altura
                    // que usa iOS es la medida ya asentada, no la de un cuadro intermedio.
                    _ = await Task.nap(for: .seconds(DS.Remote.heightSettle))
                }
                guard !Task.isCancelled, shown, initialHeight == nil else { return }
                preparedPlayback = measureFull
                initialHeight = candidateHeight
            }
            .task(id: canPrepare && large && !measureFull) {
                guard canPrepare && large && !measureFull && !ready else { return }
                if linked {
                    // El reproductor puede seguir abriendo cuando tocan «Control» en «En la TV».
                    _ = await Task.nap(for: .milliseconds(playbackTarget == nil ? 600 : 1_500))
                }
                guard !Task.isCancelled, shown, initialHeight == nil else { return }
                preparedPlayback = playbackTarget != nil
                initialHeight = linked ? DS.Remote.maxHeightFitted : DS.Remote.padHeight * 4
            }
    }
}

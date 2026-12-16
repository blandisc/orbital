import SwiftUI
import OrbitalCore
import OrbitalModels

/// CT-C «Según la tele» (Fer, 14 dic 2026: «Vamos a hacer de acuerdo a tu recomendación»): el control completo cambia solo
/// según lo que hay en la TV (`TVNowModel.mode`) y enseña nada más lo que sirve ahí, en grande:
/// - **Viendo algo**: el control de video (la barra, ±10, pausa, subtítulos, audio, episodios y el volumen); el pad, a un toque.
///   Si la TV ya está en el reproductor y lo que suena aún no llega, «Abriendo en la TV…».
/// - **En vivo**: canal anterior y siguiente, la guía y el volumen.
/// - **En un menú**: el pad y las teclas, con el eco de CT-A (lo que quedó enfocado tras tu tecla aparece en el pad).
/// - **La TV pide escribir**: el campo con el teclado arriba y, debajo, el pad para los resultados.
/// - **Un juego** (al frente o en pausa): «Volver al juego», «Cerrar» y el volumen; en pausa, el pad debajo.
/// - **Nada sonando**: el pad, como en un menú. Sin «Seguir viendo» (Fer, 14 dic 2026: «quítalo del control, ya está en Inicio»).
/// Arriba siempre la línea de cómo está la TV (`linkLine`); sin noticias, el pad básico sale abajo (`basicKeys`), sin mover lo
/// que ya tenías bajo el dedo.
extension RemoteSheet {
    @ViewBuilder func full(_ model: TVNowModel) -> some View {
        let mode = model.mode.shown(editing: editing)
        VStack(spacing: DS.Remote.groupGap) {
            if model.remoteOutdated { DSNotice(text: "Actualiza tu Orbital para usar el control completo.", tone: .warn) }
            voice(model).remoteMorph("voice", in: morph)
            switch mode {
            // Reproduciendo o en vivo, el pad no se suma abajo (no cabía y repetía pausa, ±10, volumen, pistas y salir):
            // reemplaza lo de arriba cuando hace falta moverse por un panel de la TV (episodios, fuentes, la guía).
            case .video, .live:
                if let now = model.now {
                    deckOrPad(model) {
                        if mode == .video { playerDeck(model, now) } else { liveDeck(model) }
                        volume(model)
                    }
                } else {
                    opening
                    volume(model)
                }
            case .game:
                VStack(spacing: DS.Remote.groupGap) {
                    gameDeck(model)
                    volume(model)
                    // En pausa, Orbital está al frente: el pad para moverte por ella (al frente el juego, el mando es el suyo).
                    if model.game?.paused == true { navigation(model) }
                }
                .transition(Self.reveal)
            case .typing:
                VStack(spacing: DS.Remote.groupGap) {
                    typing(model, autoFocus: true)
                    navigation(model)
                }
                .transition(Self.reveal)
            case .menu, .idle:
                VStack(spacing: DS.Remote.groupGap) {
                    volume(model)
                    navigation(model)
                    // En el Duo cerrado no cabe entero: el campo sale cuando la TV tiene dónde escribir (o con «Buscar»).
                    if !DS.Remote.tight || model.textField == true { typing(model, autoFocus: model.textField == true).transition(Self.reveal) }
                }
                .transition(Self.reveal)
            }
            // Sin noticias de la TV: lo de arriba se queda y el pad básico sale abajo (donde ya hay pad, no hace falta).
            if model.stale, !model.unreachable, !showsPad, needsBasicKeys(model, mode) { basicKeys(model, mode).transition(Self.reveal) }
        }
        // Con el teclado arriba el control se queda en «escribir» mientras te mueves por los resultados; si la TV se va a otra
        // pantalla o sección, se suelta y el teclado baja (Fer, 11 dic 2026: «a pesar de que habíamos cambiado de pantalla, se
        // atoraba el modo control en la pantalla anterior»).
        .onChange(of: "\(model.screen ?? "")·\(model.section ?? "")") { _, _ in
            if editing, model.context != .typing { editing = false }
        }
        // El eco (CT-A), atado a tu tecla: lo que quedó enfocado en la respuesta que la siguió (`TVNowModel.echoTitle`).
        .onChange(of: model.echoCount) { _, _ in
            guard let title = model.echoTitle else { return }
            echo = title
            AccessibilityNotification.Announcement(String(localized: "En la TV: \(title)")).post()
            Task { @MainActor in
                _ = await Task.nap(for: .seconds(DS.Remote.echoStays))
                if echo == title { echo = nil }
            }
        }
        // Lo de adentro cambia en la misma hoja: lo nuevo surge con un fundido y crece un poco desde arriba (`reveal`).
        .animation(DS.Motion.smooth(reduceMotion), value: model.mode)
        .animation(DS.Motion.smooth(reduceMotion), value: model.stale)
        .animation(DS.Motion.smooth(reduceMotion), value: showsPad)
        .animation(DS.Motion.smooth(reduceMotion), value: model.now == nil)
        // Otra pantalla en la TV: vuelve a lo suyo; VoiceOver se entera de que el control cambió de forma.
        .onChange(of: model.mode) { _, new in
            // Una visita al menú o al teclado de la TV no deshace la elección del pad.
            if new == .game { showsPad = false }
            AccessibilityNotification.LayoutChanged().post()
        }
    }

    /// La TV ya está en el reproductor (o en vivo) y lo que suena todavía no llega.
    private var opening: some View {
        HStack(spacing: DS.Space.s2) {
            DSSpinner(small: true)
            Text("Abriendo en la TV…").recipe(.footnote, color: DS.textMuted)
        }
        .frame(maxWidth: .infinity, minHeight: DS.Size.touchTarget, alignment: .leading)
        .accessibilityElement(children: .combine)
        .transition(.opacity)
    }

    /// Dónde hace falta el pad básico sin noticias: donde no hay pad (video, en vivo, el juego al frente).
    private func needsBasicKeys(_ model: TVNowModel, _ mode: TVNowModel.Mode) -> Bool {
        switch mode {
        case .video, .live: true
        case .game: model.game?.paused != true
        case .menu, .idle, .typing: false
        }
    }

    /// La línea de arriba (CT-C): qué cree el iPhone que hay en la TV y qué tan al día está.
    func linkLine(_ model: TVNowModel) -> some View {
        RemoteLinkLine(state: linkState(model), what: Self.what(model), players: model.unreachable || model.stale ? nil : model.players,
                       dropped: model.droppedKeys) {
            Task { linkIssue = nil; await model.retryNow(); if model.unreachable { linkIssue = await model.diagnoseConnection() } }
        }
    }

    private func linkState(_ model: TVNowModel) -> RemoteLinkLine.State {
        switch model.link {
        case .lostPairing: .down(.tokenChanged)
        case .down: .down(linkIssue)
        case .connecting: .connecting
        case .catchingUp: .catchingUp
        case .fresh: .fresh
        case .waiting: .waiting
        case .stale(let since): .stale(since: since)
        case .refused: .refused(RefusalWords.line(model.refusal ?? .unknown, key: model.refusedKey, legend: model.legend,
                                                         episodes: model.context == .player && model.now?.kind == "series"))
        }
    }

    /// Lo que cree que hay en la TV, en pocas palabras.
    static func what(_ model: TVNowModel) -> Text {
        switch model.mode {
        case .video: model.now == nil ? Text("Abriendo en la TV…") : model.now?.paused == true ? Text("En pausa en la TV") : Text("Reproduciendo en la TV")
        case .live: model.now == nil ? Text("Abriendo en la TV…") : Text("En vivo en la TV")
        case .typing: Text("La TV pide escribir")
        case .game: model.game?.paused == true ? Text("Juego en pausa en la TV") : Text("Jugando en la TV")
        case .idle: model.screen == "other" ? Text("Otra app al frente en la TV") : Text("Nada sonando en la TV")
        case .menu:
            // En una sección («Inicio», «Juegos»), su nombre; encima de ella (Ajustes, una ficha, un menú), «Un menú».
            if let section = model.section, !TVNowModel.panels.contains(model.screen ?? "") { Text("\(Text(tv: section)) en la TV") }
            else { Text("Un menú de la TV") }
        }
    }

    /// Un juego abierto: su nombre con «Cerrar» y, en pausa, «Volver al juego». Los controles con su pila van en la línea de
    /// arriba (lo que dice la TV, sin inventar); aquí solo si la TV dice que no ve ninguno.
    @ViewBuilder func gameDeck(_ model: TVNowModel) -> some View {
        if let game = model.game {
            VStack(alignment: .leading, spacing: DS.Space.s2) {
                HStack(spacing: DS.Space.s2) {
                    Text(game.title).recipe(.cardTitle).lineLimit(1).minimumScaleFactor(DS.Size.statScale)
                    Spacer(minLength: DS.Space.s2)
                    // Fernando, 26 nov 2026: se abrió uno sin querer y el control no tenía cómo cerrarlo.
                    ConfirmIconButton(symbol: "xmark", prompt: "¿Cerrar el juego?", label: "Cerrar el juego") {
                        Task { await model.game("close") }
                    }
                    .accessibilityIdentifier("remote-close-game")
                }
                if game.paused {
                    RemoteKey(symbol: "play.fill", title: Text("Volver al juego")) { Task { await model.game("resume") } }
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("remote-resume-game")
                }
                if model.players?.isEmpty == true, !model.unreachable { Text("La TV no ve controles conectados").recipe(.footnote, color: DS.textMuted) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .transition(.opacity)
        }
    }

    /// El pad básico (sin noticias de la TV), con lo que dice la TV que hace cada tecla. Con el juego al frente las flechas no
    /// llegan (el mando es del juego): solo Inicio, que lo congela y regresa a Orbital.
    func basicKeys(_ model: TVNowModel, _ mode: TVNowModel.Mode) -> some View {
        Group {
            if mode == .game {
                key(model, "house", nil, Text("Inicio"), .home)
            } else {
                // Seis en un renglón; si no caben (Duo cerrado, letra grande), en dos de tres: antes ensanchaban la hoja.
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: DS.Space.s2) { arrows(model); picks(model) }
                    VStack(spacing: DS.Space.s2) { HStack(spacing: DS.Space.s2) { arrows(model) }; HStack(spacing: DS.Space.s2) { picks(model) } }
                }
            }
        }
        .fixedSize(horizontal: false, vertical: true)   // las teclas de la fila, del mismo alto
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("remote-basic-keys")
    }

    @ViewBuilder private func arrows(_ model: TVNowModel) -> some View {
        key(model, "chevron.left", nil, Text("Izquierda"), .left, crowded: true)
        key(model, "chevron.up", nil, Text("Arriba"), .up, crowded: true)
        key(model, "chevron.down", nil, Text("Abajo"), .down, crowded: true)
    }

    @ViewBuilder private func picks(_ model: TVNowModel) -> some View {
        key(model, "chevron.right", nil, Text("Derecha"), .right, crowded: true)
        key(model, "circle", "select", Text("Elegir"), .select, crowded: true)
        key(model, "arrow.uturn.backward", "back", Text("Atrás"), .back, crowded: true)   // no el chevron: se confundía con ←
    }

    /// Reproduciendo: la línea de tiempo (o el mapa de sustos), los botones del reproductor y sus pistas.
    @ViewBuilder func playerDeck(_ model: TVNowModel, _ now: OrbitalRemote.NowPlaying) -> some View {
        let series = now.kind == "series"
        // El mapa abierto va fuera del reloj de la barra (que vuelve a pintar cada segundo): ahí adentro su entrada y su
        // salida se cortaban a medias.
        if let scares = model.scares, showsScares {
            VStack(spacing: DS.Space.s2) {
                ScarePanel(now: now, fetchedAt: model.fetchedAt, scares: scares)
                Button { withAnimation(DS.Motion.smooth(reduceMotion)) { showsScares = false } } label: {
                    Label("Ocultar los sustos", systemImage: "chevron.up").recipe(.footnote, color: DS.textMuted).frame(minHeight: DS.Size.touchTarget)
                }
                .buttonStyle(.plain)
            }
            .transition(Self.reveal)
        } else {
            TimelineView(.periodic(from: model.fetchedAt, by: DS.NowPlaying.progressTick)) { context in
                let position = now.position(at: context.date, since: model.fetchedAt)
                let seek = { (to: Double) in Task { await model.control("seek", delta: to) } }
                if let scares = model.scares {
                    // La barra se arrastra para adelantar o atrasar; el renglón de abajo (cuánto falta para el siguiente
                    // susto) abre el detalle.
                    VStack(alignment: .leading, spacing: DS.Space.s1) {
                        RemoteScrubber(position: position, duration: now.duration, scares: scares) { _ = seek($0) }
                        Button { withAnimation(DS.Motion.smooth(reduceMotion)) { showsScares = true } } label: {
                            nextScare(scares, position: position).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("remote-scares")
                    }
                } else {
                    RemoteScrubber(position: position, duration: now.duration) { _ = seek($0) }
                }
            }
            .transition(.opacity)
        }
        HStack(spacing: DS.Space.s2) {
            if series { RemoteKey(symbol: "backward.end.fill", title: Text("Episodio anterior"), crowded: true) { Task { await model.press(.pageleft) } } }
            RemoteKey(symbol: DS.Symbol.skipBack, title: Text("−10 s"), crowded: true) { Task { await model.control("skip", delta: -10) } }
            RemoteKey(symbol: now.paused ? "play.fill" : "pause.fill", title: now.paused ? Text("Seguir viendo") : Text("Pausa"), crowded: true) { Task { await model.control("toggle") } }
            RemoteKey(symbol: DS.Symbol.skipForward, title: Text("+10 s"), crowded: true) { Task { await model.control("skip", delta: 10) } }
            if series { RemoteKey(symbol: "forward.end.fill", title: Text("Siguiente episodio"), crowded: true) { Task { await model.control("next") } } }
        }
        .fixedSize(horizontal: false, vertical: true)   // las teclas de la fila, del mismo alto
        // IV-A e IV-B (26 nov 2026): Idioma y Subtítulos cambian con un toque; mantenerlas o Versión abre «Cómo lo ves» en el
        // iPhone, sin el pad. Una serie suma Episodios (abre ese panel en la TV y el control cambia al pad para moverte).
        HStack(spacing: DS.Space.s2) {
            RemoteWatchKeys(model: model, now: now) { showsWatch = true }
            if series {
                RemoteKey(symbol: "list.bullet", title: Text("Episodios")) {
                    Task { await model.press(.options) }
                    withAnimation(DS.Motion.smooth(reduceMotion)) { showsPad = true }
                }
                .accessibilityIdentifier("remote-options")
            }
            // Atrás hasta la última pantalla y ahí Salir (Fernando, 6 nov): lo decide la TV (cierra el panel abierto o sale).
            let exits = (model.legend["back"] ?? "Salir") == "Salir"
            RemoteKey(symbol: exits ? DS.Symbol.leave : "chevron.backward", title: model.legend["back"].map { Text(tv: $0) } ?? Text("Salir")) {
                Task { await model.press(.back) }
            }
        }
        .fixedSize(horizontal: false, vertical: true)   // las teclas de la fila, del mismo alto
    }

    /// El pad en lugar de lo de arriba (reproduciendo o en vivo): para moverte por la TV o por el panel que abriste
    /// (episodios, fuentes, la guía). Cabe en una pantalla: el pad y Atrás · Inicio · Menú · Buscar.
    @ViewBuilder func padMode(_ model: TVNowModel) -> some View {
        // Se vuelve con el botón de arriba a la derecha (el mismo que abre el pad).
        TouchPad(selectLabel: model.legend["select"], echo: echo) { action in collapse(); Task { await model.press(action) } }
            .animation(DS.Motion.base(reduceMotion), value: model.legend["select"])
            .frame(minHeight: DS.Remote.padHeightFitted, maxHeight: .infinity)   // llena el lugar de los botones (`deckOrPad`)
        HStack(spacing: DS.Space.s2) {
            key(model, "chevron.backward", "back", Text("Atrás"), .back, hold: .home, crowded: true)
            key(model, "house", nil, Text("Inicio"), .home, crowded: true)
            key(model, "line.3.horizontal", "menu", Text("Menú"), .menu, crowded: true)
            key(model, "magnifyingglass", "search", Text("Buscar"), .search, crowded: true)
        }
        .fixedSize(horizontal: false, vertical: true)   // las teclas de la fila, del mismo alto
    }

    /// Navegar la interfaz de la TV: las secciones, el pad (tocar elige) y las teclas con lo que hace cada una.
    /// `contextKeys: false` (el panel del iPad con el reproductor arriba): sin Atrás/Opciones, que ahí repetían «Salir»,
    /// «Audio y subtítulos» y «Versión» de la tarjeta de arriba (Fernando, 11 nov: «vamos a pulir sus detalles»).
    @ViewBuilder func navigation(_ model: TVNowModel, growing: Bool = false, contextKeys: Bool = true) -> some View {
        HStack(spacing: DS.Space.s2) {
            key(model, "chevron.left.2", nil, Text("Anterior"), .prevsection)
                .accessibilityLabel(Text("Sección anterior"))
            if let section = model.section {
                // Un renglón siempre, completo o nada (I3, 10 nov): si no cabe entero entre las teclas («Películas y se…» con
                // letra grande), se esconde; es lo secundario, las teclas ya dicen qué hacen y la TV enseña la sección.
                ViewThatFits(in: .horizontal) {
                    Text(tv: section).recipe(.caption, color: DS.textMuted).lineLimit(1).fixedSize()
                    EmptyView()
                }
            }
            // sistema-base: ignora texto visible corto a propósito: el nombre de la sección de la TV va en medio («Anterior · Películas · Siguiente»)
            key(model, "chevron.right.2", nil, Text("Siguiente"), .nextsection)
                .accessibilityLabel(Text("Sección siguiente"))
        }
        .fixedSize(horizontal: false, vertical: true)   // las teclas de la fila, del mismo alto
        TouchPad(selectLabel: model.legend["select"], echo: echo) { action in collapse(); Task { await model.press(action) } }
            .animation(DS.Motion.base(reduceMotion), value: model.legend["select"])
            // Por el alto de la pantalla (en un SE, más bajito); en el panel del iPad crece con lo que le sobra (`growing`).
            .frame(minHeight: DS.Remote.padHeightFitted, maxHeight: RemoteRules.padMaxHeight(growing: growing, fitted: DS.Remote.padHeightFitted))
        if contextKeys {
            HStack(spacing: DS.Space.s2) {
                key(model, "chevron.backward", "back", Text("Atrás"), .back, hold: .home)   // mantener: al inicio
                // Sin «Atajo» (Fer, 11 dic 2026: «no sirve de nada»): lo que hacía en cada pantalla ya está en el menú de la TV.
                key(model, "ellipsis", "options", Text("Opciones"), .options)
            }
            .fixedSize(horizontal: false, vertical: true)   // las teclas de la fila, del mismo alto
        }
        HStack(spacing: DS.Space.s2) {
            // Saltan en la fila de la TV, y la TV dice qué hacen en esa pantalla (su leyenda `page`, o `pageleft`/`pageright`):
            // en la biblioteca 5 títulos, en Inicio cambian de fila, en Juegos de consola… Sin leyenda, «5 títulos» (CF-A, Fer,
            // 14 dic 2026: «Vamos con tus sugerencias»; antes «−5 en la fila», que no se entendía). La flecha dice hacia dónde;
            // VoiceOver lee la misma leyenda y el sentido (`jumpLabel`).
            jumpKey(model, DS.Symbol.rowBack, .pageleft)
            key(model, "house", nil, Text("Inicio"), .home, crowded: true)
            key(model, "line.3.horizontal", "menu", Text("Menú"), .menu, crowded: true)
            key(model, "magnifyingglass", "search", Text("Buscar"), .search, crowded: true)
            jumpKey(model, DS.Symbol.rowForward, .pageright)
        }
        .fixedSize(horizontal: false, vertical: true)   // las teclas de la fila, del mismo alto
    }

    /// Una tecla de saltar: con el nombre que le da la TV en esa pantalla, o «5 atrás» / «5 adelante»; VoiceOver lo lee con su
    /// sentido.
    private func jumpKey(_ model: TVNowModel, _ symbol: String, _ action: OrbitalRemote.InputAction) -> some View {
        let named = RefusalWords.legendName(action, in: model.legend)
        return key(model, symbol, nil, Self.jumpTitle(named, action, ownName: model.legend[action.rawValue] != nil), action, crowded: true)
            .accessibilityLabel(Self.jumpLabel(named, action))
    }

    /// Lo que dice una tecla de saltar. Cada una con su sentido: antes las dos decían lo mismo («5 títulos», o la leyenda
    /// común de la TV, «De 5 en 5») y no se sabía cuál era atrás (capturas del 15 dic 2026). Con un nombre propio de esa
    /// tecla (`pageleft`/`pageright`, p. ej. «Episodio anterior»), ese; con la leyenda común de saltar cinco o sin leyenda,
    /// «5 atrás» / «5 adelante»; con otra común («Categoría», «Grupo»), la misma con «‹» o «›».
    static func jumpTitle(_ named: String?, _ action: OrbitalRemote.InputAction, ownName: Bool) -> Text {
        let left = action == .pageleft
        if let named, ownName { return Text(tv: named) }
        if let named, !named.contains("5") { return Text(tv: left ? "‹ " + named : named + " ›") }
        return left ? Text("5 atrás") : Text("5 adelante")
    }

    /// Lo que lee VoiceOver en una tecla de saltar: la leyenda de la TV con su sentido, o «5 títulos a la izquierda/derecha».
    static func jumpLabel(_ named: String?, _ action: OrbitalRemote.InputAction) -> Text {
        let left = action == .pageleft
        guard let named else { return left ? Text("5 títulos a la izquierda") : Text("5 títulos a la derecha") }
        return left ? Text("\(Text(tv: named)), a la izquierda") : Text("\(Text(tv: named)), a la derecha")
    }
}

import SwiftUI
import OrbitalCore
import OrbitalModels

/// El control de la TV como panel fijo a la derecha (solo el iPad con ventana ancha; la Mac no tiene control de la TV): «Arriba lo que suena, abajo el control»
/// (CT2, Fernando, 11 nov 2026: «no tiene caso tener todo ese espacio vacío abajo»). Antes el panel acomodaba todo desde
/// arriba y dejaba vacío el tercio de abajo. Ahora:
/// - **Arriba** lo que hay en la tele: con algo sonando, su arte, su nombre, «T1 E3 · quedan 27 min» y lo de su reproductor
///   (la barra, ±10, pausa, subtítulos, audio, «Seguir aquí»); en reposo, tus «Seguir viendo» para mandarlos a la tele.
/// - **Abajo**, junto al pulgar, el control de siempre en el mismo orden (voz, volumen, secciones, el pad, las teclas y
///   «Escribir en la TV») hasta el borde de abajo. El pad crece con el alto que sobra; si no cabe (iPad chico acostado,
///   letra grande), el panel se desliza.
/// La hoja del iPhone no cambia (`RemoteSheet.body`). Regla en `docs/ios-interfaz.md` § «Un panel alto no deja el fondo vacío».
extension RemoteSheet {
    func panel(_ model: TVNowModel, close: @escaping () -> Void) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DS.Layout.titleToContent) {
                DSSheetHeader(title: Text("Control de la TV")) {
                    DSIconButton(symbol: "xmark", label: "Cerrar", size: .regular, action: close).accessibilityIdentifier("remote-panel-close")
                }
                VStack(alignment: .leading, spacing: DS.Remote.blockGap) {
                    panelTop(model)
                    panelControl(model)
                }
                .frame(maxHeight: .infinity, alignment: .top)
            }
            // Sin el margen de abajo de las hojas: el panel ya guarda el lugar de la barra de inicio, y sumados quedaba más
            // aire abajo que a los lados.
            .dsSheetContent(bottom: false)
            // Al menos el alto del panel: lo que sobra se lo queda el pad y el control llega al borde de abajo.
            .frame(minHeight: panelHeight, alignment: .top)
            // Abajo, el mismo margen que a los lados: el lugar de la barrita de inicio también es del panel (Fer, 11 dic 2026:
            // «el espacio abajo en la tarjeta del control», Duo abierto; quedaban ~41 pt abajo contra 16 a los lados).
            .padding(.bottom, DS.Space.s4 - panelBottomInset)
        }
        // La columna del panel no llega abajo (iOS le guarda el lugar de la barra de abajo): el panel sí, hasta el margen seguro.
        .ignoresSafeArea(.container, edges: .bottom)
        .onScrollGeometryChange(for: EdgeInsets.self) { $0.contentInsets } action: { _, insets in panelBottomInset = insets.bottom }
        .onScrollGeometryChange(for: CGFloat.self) { $0.containerSize.height - $0.contentInsets.top - DS.Space.s4 } action: { _, height in
            panelHeight = max(0, height)
        }
        // De reposo a sonando (y al revés) solo cambia lo de arriba, con un fundido; el control de abajo no se mueve.
        .animation(DS.Motion.smooth(reduceMotion), value: model.now == nil)
        .animation(DS.Motion.smooth(reduceMotion), value: model.mode)
    }

    /// Lo que hay en la tele: lo que suena con su reproductor, o tus «Seguir viendo» si está en reposo.
    @ViewBuilder private func panelTop(_ model: TVNowModel) -> some View {
        linkLine(model)   // CT-C: qué cree el iPhone que hay en la TV y qué tan al día está
        RemoteStatusCard(tvNow: tvNow)   // solo si la TV ya no reconoce este iPhone
        // Armado por `mode`, como la hoja: lo de arriba es lo que hay en la TV.
        VStack(alignment: .leading, spacing: DS.Remote.groupGap) {
            switch model.mode {
            case .video, .live:
                if let now = model.now {
                    if model.mode == .video {
                        RemoteNowHeader(now: now, fetchedAt: model.fetchedAt, language: env.language, continueHere: { onContinueHere(now) })
                        playerDeck(model, now)
                    } else {
                        RemoteNowHeader(now: now, fetchedAt: model.fetchedAt, language: env.language)
                        liveDeck(model)
                    }
                } else {
                    Text("Abriendo en la TV…").recipe(.footnote, color: DS.textMuted)
                }
            case .game:
                gameDeck(model)
            case .menu, .typing:
                if let now = model.now {
                    // Algo en pausa detrás de un menú de la TV: la tarjeta de siempre (pausa, ±10 y «Seguir aquí» en «Más»).
                    NowPlayingCard(now: now, fetchedAt: model.fetchedAt, busy: model.busy,
                                   onAction: { action, delta in Task { await model.control(action, delta: delta) } },
                                   onContinueHere: { onContinueHere(now) }, framed: false, scares: model.scares ?? [])
                }
            case .idle:
                if model.answered, !model.unreachable, !model.tokenProblem {
                    RemotePanelIdle(hints: model.hints, say: { say(model, $0) })
                }
            }
        }
        .transition(.opacity)
    }

    /// El control, en el orden de siempre y anclado abajo: el pad (`navigation(growing:)`) se estira con lo que sobra.
    private func panelControl(_ model: TVNowModel) -> some View {
        VStack(spacing: DS.Remote.groupGap) {
            if model.remoteOutdated { DSNotice(text: "Actualiza tu Orbital para usar el control completo.", tone: .warn) }
            voice(model)
            volume(model)
            // Con el reproductor arriba, sus botones ya dicen Salir, subtítulos, audio y Versión: aquí no se repiten.
            navigation(model, growing: true, contextKeys: model.mode != .video)
            typing(model, autoFocus: model.mode == .typing || model.textField == true)
        }
        .frame(maxHeight: .infinity, alignment: .bottom)
    }

    /// «0:53 para el siguiente susto» (o que ya no quedan).
    func nextScare(_ scares: [JumpScare], position: Double) -> some View {
        let next = scares.first { $0.time > position }
        let text = next.map { Text("\(Duration.seconds(Int($0.time - position)).formatted(.time(pattern: .minuteSecond))) para el siguiente susto") }
            ?? Text("Ya no quedan sustos")
        return HStack(spacing: DS.Space.s1) {
            text.recipe(.footnote, color: DS.textMuted).monospacedDigit().lineLimit(1)
            Spacer(minLength: DS.Space.s2)
            Image(systemName: "chevron.down").font(DS.TextRecipe.footnote.font).foregroundStyle(DS.textFaint)
        }
    }

    /// En vivo: canal anterior y siguiente, grandes, y silencio.
    func liveDeck(_ model: TVNowModel) -> some View {
        HStack(spacing: DS.Space.s2) {
            RemoteKey(symbol: "chevron.up", title: Text("Canal siguiente")) { Task { await model.control("channel_up") } }
            RemoteKey(symbol: "chevron.down", title: Text("Canal anterior")) { Task { await model.control("channel_down") } }
            RemoteKey(symbol: "list.bullet.rectangle", title: Text("Guía")) {
                Task { await model.control("guide") }
                withAnimation(DS.Motion.smooth(reduceMotion)) { showsPad = true }   // la guía se recorre con el pad
            }
        }
        .fixedSize(horizontal: false, vertical: true)   // las teclas de la fila, del mismo alto
    }

    /// El volumen de la TV y sus avisos (en la hoja y en el panel).
    @ViewBuilder func volume(_ model: TVNowModel) -> some View {
        // El volumen de la TV: − · barra · +, y silencio; con un video, + y − en el orden del mando (V5-B).
        VolumeControl(volume: model.volume,
                      down: { Task { await model.changeVolume(by: -5) } }, up: { Task { await model.changeVolume(by: 5) } },
                      mute: { Task { await model.toggleMute() } })
            .dsFeedback(.impact(weight: .medium), trigger: model.volumeBrakes)   // el + se frena en 100 (V5-B)
        if model.extraOnlyForVideos { DSNotice(text: "El Extra es solo para videos.") }   // V6-A
        if model.volumeOutdated { DSNotice(text: "Actualiza tu Orbital para cambiar el volumen desde aquí.", tone: .warn) }
    }
}

/// La tele en reposo, en el panel: tus «Seguir viendo» (los mismos de Inicio) para mandarlos con un toque («Ver en la TV»).
/// Sin nada a medias, las frases de la voz del momento, que se tocan como si las dijeras.
struct RemotePanelIdle: View {
    let hints: [String]
    let say: (String) -> Void
    var limit = DS.Remote.panelContinueCount
    /// En la hoja del iPhone (CT-C, la tele en reposo): el título sin su línea de arriba y sin las frases de la voz (la voz ya
    /// está arriba), para que el control quepa debajo.
    var compact = false
    @Environment(AppEnvironment.self) private var env
    @Environment(\.titleName) private var titleName
    /// Uno solo para el control (hoja y panel): abrirlo no vuelve a cargar «Seguir viendo» desde cero ni lo hace brincar.
    @State private var home = Self.sharedHome
    @MainActor private static let sharedHome = ModelObserver(HomeModel(AppEnvironment.shared.services))

    var body: some View {
        let items = Array(home.model.continueWatching.prefix(limit))
        VStack(alignment: .leading, spacing: DS.Layout.titleToContent) {
            if !items.isEmpty {
                if compact { DSSectionHead(title: Text("Seguir viendo en la TV")) }
                else { DSSectionHead(title: Text("Seguir viendo"), eyebrow: Text("Un toque y empieza en la TV")) }
                ForEach(items) { item in
                    let name = titleName(item.title, id: item.metaID, kind: item.kind)
                    Button { Task { await env.playOnTV(kind: item.kind, metaID: item.metaID, videoID: item.videoID, title: item.title) } } label: {
                        RemoteSendRow(title: name, art: item.background ?? item.poster,
                                      detail: progressFact(season: item.season, episode: item.episode, leftMinutes: item.leftMinutes, language: env.language),
                                      progress: item.progress, sending: env.isSendingToTV(item.metaID))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text("Ver en la TV: \(name)"))
                    .accessibilityIdentifier("remote-send-\(item.metaID)")
                }
            } else if !hints.isEmpty, !compact {
                DSSectionHead(title: Text("Nada en la TV"), eyebrow: Text("Prueba a decirle"))
                ForEach(hints, id: \.self) { phrase in
                    Button { say(phrase) } label: { DSListRow(lead: .symbol("mic"), title: Text(verbatim: "«\(phrase)»")) }   // una frase para la voz: se toca y va como si la dijeras
                        .buttonStyle(.plain)
                }
            }
        }
        .task { await home.model.showLibrary() }   // lo del teléfono, sin esperar a la red
    }
}

/// El Duo de pie con el control estirado (DU5-A, «control de mesa»): el arte de lo que suena, centrado, en la mitad de arriba; el
/// control empieza después del pliegue (`startsAfterFold`). Antes la mitad de arriba quedaba vacía bajo un renglón. Alto fijo
/// (`DS.Remote.duoArtShare`); con letra de accesibilidad no va (el renglón crece y el control necesita el lugar).
struct DuoNowArt: View {
    let now: OrbitalRemote.NowPlaying
    let name: String
    /// Solo el Duo de pie (abierto o a medio abrir): ahí va este arte en vez del póster chico del renglón.
    static func shown(_ typeSize: DynamicTypeSize) -> Bool { WindowMetrics.foldAcross && !typeSize.isAccessibilitySize }

    var body: some View {
        PosterView(url: now.art, title: name, aspect: DS.Poster.aspect, whole: true, fallback: now.artFallback)
            .frame(height: (WindowMetrics.duoFoldTop * DS.Remote.duoArtShare).rounded())
            .frame(maxWidth: .infinity)
            .accessibilityHidden(true)   // el nombre ya lo dice el renglón de arriba
            .transition(.opacity)
    }
}

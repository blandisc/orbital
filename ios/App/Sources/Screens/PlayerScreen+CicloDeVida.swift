import SwiftUI
import AVFoundation
import OrbitalCore
import OrbitalModels

/// Volver de segundo plano, salir, dónde va el video y el giro de la pantalla. (Parte de `PlayerScreen`, separada por responsabilidad.)
extension PlayerScreen {
    // MARK: volver de segundo plano
    /// Al irse a segundo plano: se guarda el cuadro que se ve (leído de la capa del video, con tiempo prestado por iOS). Si el
    /// motor suelta el video (en pausa, pasado el plazo), al volver se ve ese cuadro en su lugar y no negro.
    func captureFrozenFrame() {
        guard holder.model.phase == .playing else { return }
        let engine = holder.engine
        let app = UIApplication.shared
        var assertion = UIBackgroundTaskIdentifier.invalid
        assertion = app.beginBackgroundTask(withName: "orbital.frozenFrame") { app.endBackgroundTask(assertion); assertion = .invalid }
        frozenTask?.cancel()
        frozenTask = Task {
            let image = await engine.stillFrame(maxSize: DS.PlayerPanel.frozenFrameMax)
            if !Task.isCancelled, let image, !appActive || !engine.showsVideo { frozenFrame = image }
            if assertion != .invalid { app.endBackgroundTask(assertion); assertion = .invalid }
        }
    }

    /// El cuadro guardado, con el mismo zoom que el video.
    @ViewBuilder func frozenCover(_ image: UIImage) -> some View {
        switch engineZoom {
        case .fill: Color.clear.overlay { Image(uiImage: image).resizable().scaledToFill() }.clipped()   // sin crecer más que el video
        case .fit: Image(uiImage: image).resizable().scaledToFit()
        }
    }

    // MARK: salir
    /// Cerrar: la pantalla se va al momento y lo demás (guardar dónde ibas en Stremio y Trakt) sigue por detrás. Antes se
    /// esperaba a la red y había que tocar dos o tres veces.
    func close() async {
        let model = holder.model
        finish()
        await model.close()
    }

    func finish() {
        guard !finished else { return }
        finished = true
        let current = current
        // G7-B: terminaste el último capítulo de una temporada: «¿Qué tal …, temporada 3?» sobre las pestañas.
        let end = holder.model.snapshot
        if current.kind == "series", LibraryRules.finished(position: end.position, duration: end.duration, kind: current.kind),
           let season = RatingsModel.endsSeason(meta: current.meta, videoID: current.videoID), env.services.trakt?.linked == true {
            let name = String(format: Strings.tr("%@, temporada %lld", language: env.services.appSettings.uiLanguage), current.originalTitle, season)
            env.ratings.askSeason(show: current.metaID, season: season, title: name, poster: current.poster ?? "")
        }
        if current.localFile != nil {
            let id = DownloadItem.makeID(metaID: current.metaID, videoID: current.videoID)
            let snapshot = holder.model.snapshot
            if LibraryRules.finished(position: snapshot.position, duration: snapshot.duration, kind: current.kind) {
                Task { if let item = await env.services.downloads.item(id) { await DownloadsModel(env.services, freeSpace: { DiskSpace.freeBytes() }).afterWatching(item) } }
            }
        }
        dismiss()
    }

    /// Sigue en la TV: se guarda dónde ibas (Stremio) y tu Orbital retoma desde ahí.
    /// Pasa a tu Orbital donde vas y avisa en la app: «Pasó a tu Orbital · sigue en 12:34 · Deshacer».
    func continueOnTV() async {
        // El mismo segundo, la misma fuente, el mismo audio y los mismos subtítulos (se leen antes de cerrar).
        let current = current, position = holder.model.snapshot.position, choice = holder.model.currentChoice()
        await holder.model.close()
        finish()
        await env.handOffToTV(current, position: position, choice: choice)
    }

    /// En el iPhone acostado la clase vertical es compacta. En el iPad y la Mac (ancho regular) siempre es regular, así que
    /// ahí cuenta la forma de la ventana: más ancha que alta es horizontal (video a lo ancho y panel a la derecha). Un iPhone
    /// de pie nunca tiene ancho regular: ahí no cambia nada, ni a medio giro.
    /// El iPad de pie (ancho regular, ventana más alta que ancha): «Audio y subtítulos» (y «Episodios») se comportan como en
    /// el iPhone (se abren con su botón, «Listo» o tocar el video los cierra) pero van a todo lo ancho justo bajo el video, que
    /// no se mueve: sobra pantalla. Solo en el iPad: el iPhone Duo abierto de pie también tiene ancho regular, y ahí se abría
    /// solo cada vez (Fernando, 1 dic 2026: «siempre se abre la tarjeta de audio y subtítulos»).
    var dockPinned: Bool { horizontalSize == .regular && !landscape && ipod == nil && !WindowMetrics.phoneLayout && !ThisDevice.isMac }

    var landscape: Bool {
        PlayerLayout.isLandscape(verticalCompact: verticalSize == .compact, horizontalRegular: horizontalSize == .regular,
                                 phone: WindowMetrics.phoneLayout, window: WindowMetrics.size)   // ds-exception: el reproductor va a pantalla completa (el Duo cerrado de lado también)
    }

    /// Dónde va el video. Horizontal: toda la pantalla (o a la izquierda de «Audio y subtítulos»). Vertical: arriba, a todo lo
    /// ancho y en su proporción y de orilla a orilla (no apachurrado), a la altura que lo dejes al arrastrarlo.
    func videoRect(in size: CGSize) -> CGRect {
        if landscape && zoom == .fit && !dockState.subtitleDock {
            // «Completa»: el cuadro entero, nunca bajo la isla ni bajo el indicador de inicio.
            let inset = Self.windowSafeArea
            let free = CGRect(x: inset.left, y: inset.top, width: max(0, size.width - inset.left - inset.right),
                              height: max(0, size.height - inset.top - inset.bottom))
            // Con rayas pintadas (un 4:3 dentro de un 16:9), el cuadro toma la forma de la imagen de verdad y el motor la llena:
            // en una pantalla más angosta que 16:9 (el Duo cerrado acostado, el iPad) la imagen crece en vez de quedar entre
            // rayas negras por los cuatro lados (Fernando, 1 dic 2026, Los Simpson T8 E3). En el iPhone se ve igual que antes.
            guard let picture = pictureAspect, picture > 0, free.height > 0 else { return free }
            let width = min(free.width, free.height * picture), height = width / picture
            return CGRect(x: free.midX - width / 2, y: free.midY - height / 2, width: width, height: height)
        }
        if landscape && dockState.subtitleDock {
            // Con el panel: el cuadro completo, en su proporción y centrado en lo que queda libre a la izquierda (sin
            // pegarse a la orilla ni quedar bajo el panel). El mismo cálculo que coloca el panel (`sideDock`).
            return Self.sideDock(in: size).video
        }
        if landscape { return CGRect(x: 0, y: 0, width: size.width, height: size.height) }
        if ipod != nil { return IPodLayout(in: size, aspect: portraitAspect).video }   // dentro de la pantalla del iPod
        // Donde lo dejaste, con o sin controles (antes, al esconderse los controles, regresaba al centro).
        var band = Self.portraitVideoRect(in: size, center: portraitDrag ?? openingCenter, aspect: portraitAspect)
        // Con «Audio y subtítulos» abierto, el video justo arriba del panel (pegado abajo): sin hueco negro entre los dos si el
        // panel es chico; si no cabe, el video sube hasta la orilla y el panel se desplaza por dentro (`PlayerLayout`, S1).
        // (La vista de sincronizar con una frase no se mide: con la medida de otra página el video subía de más o de menos.)
        if dockState.subtitleDock && !dockPinned && dockState.dockPage != .episodes && dockState.syncLines == nil && dockState.dockNeed > 0 {
            band = PlayerLayout.app.portraitRect(abovePanel: dockState.dockNeed + DS.Space.s2, gap: DS.Space.s4, in: size, aspect: portraitAspect)
        }
        return band
    }

    /// El video en vertical (lo usa también la ruleta de Los Simpson, que crece hasta aquí para que el episodio arranque donde ya
    /// está la imagen). El cálculo vive en `PlayerLayout`, puro y probado.
    static func portraitVideoRect(in size: CGSize, center: Double, aspect: Double = Double(DS.Poster.stillAspect)) -> CGRect {
        PlayerLayout.app.portraitRect(in: size, center: center, aspect: aspect)
    }
    static func portraitLimits(in size: CGSize, aspect: Double = Double(DS.Poster.stillAspect)) -> ClosedRange<Double> {
        PlayerLayout.app.portraitLimits(in: size, aspect: aspect)
    }
    static func resolvedCenter(_ stored: Double, in size: CGSize, aspect: Double = Double(DS.Poster.stillAspect)) -> Double {
        PlayerLayout.app.resolvedCenter(stored, in: size, aspect: aspect)
    }

    /// El video subido hasta tapar la barra de ✕ y el nombre: esa barra pasa abajo, con los demás controles.
    func raisedPortrait(_ rect: CGRect) -> Bool {
        !landscape && ipod == nil && rect.minY < DS.PlayerPanel.portraitTopClearance - 1
    }

    /// La proporción del cuadro que suena (la mide el motor al cargar); 16:9 mientras no se sabe.
    /// Mientras el motor la vuelve a medir (al regresar a la app suelta el video y la olvida un momento), la última que midió de
    /// este video: antes, al volver, un 4:3 se veía como 16:9 y la imagen se hacía más chica.
    var portraitAspect: Double { pictureAspect ?? holder.engine.videoAspect ?? knownAspect ?? Double(DS.Poster.stillAspect) }

    /// Dónde va el video en vertical si no lo has movido: en el iPhone, arriba (`portraitCenter` < 0); en el iPad de pie, a
    /// media pantalla (`DS.PlayerPanel.regularCenter`). Con «Audio y subtítulos» o «Episodios» abiertos sube a donde abre en el
    /// iPhone, para que el panel quepa entero debajo.
    /// DU5-A, «cine de mesa»: el Duo a medio abrir sobre la mesa, de pie. El video va al centro de la mitad de arriba (la que
    /// queda parada, sobre el pliegue) y lo que se toca queda abajo, en la que está acostada. Arrastrarlo lo sigue moviendo.
    var openingCenter: Double {
        if portraitCenter < 0, WindowMetrics.foldAcross, !landscape { return DS.PlayerPanel.duoTableCenter }
        return portraitCenter < 0 && horizontalSize == .regular && !dockState.subtitleDock ? DS.PlayerPanel.regularCenter : portraitCenter
    }

    /// VoiceOver: subir o bajar el video un tramo.
    func stepVideo(_ step: Int, size: CGSize) {
        let limits = Self.portraitLimits(in: size, aspect: portraitAspect)
        let next = min(max(Self.resolvedCenter(openingCenter, in: size, aspect: portraitAspect) + Double(step) * DS.PlayerPanel.voiceOverStep, limits.lowerBound), limits.upperBound)
        withAnimation(DS.Motion.base(reduceMotion)) { portraitCenter = next }
    }

    /// Dónde dejaste el video en vertical (se recuerda entre videos).
    static let portraitCenterKey = "player-portrait-center"


    /// En horizontal con el panel: dónde va el panel (a la derecha, dentro del área segura) y el video (`PlayerLayout.sideDock`),
    /// medidos sobre la pantalla entera (el video y el panel ignoran el área segura y la cuentan aquí).
    static func sideDock(in size: CGSize) -> PlayerLayout.SideDock {
        let safe = windowSafeArea
        return PlayerLayout.app.sideDock(in: size, insets: .init(top: safe.top, left: safe.left, bottom: safe.bottom, right: safe.right),
                                         margin: DS.PlayerPanel.sideGap, aspect: DS.Poster.stillAspect)
    }

    /// El iPod se ve en vertical.
    var ipod: IPodFace? { landscape ? nil : IPodFace(rawValue: ipodFace) }

    /// Los márgenes seguros de la ventana (el video en horizontal ignora el área segura, así que no los trae su `GeometryReader`).
    static var windowSafeArea: UIEdgeInsets { AppWindows.safeArea }

    /// Cómo queda el video en la pantalla, para la bitácora al girar y al cambiar el zoom (2 dic 2026: la «caja negra» de
    /// The Rings of Power en el Duo abierto y acostado no se pudo explicar porque la bitácora no decía dónde iba el cuadro).
    var geometryNote: String {
        let size = layoutSize, rect = videoRect(in: size), inset = Self.windowSafeArea
        return String(format: "horizontal=%@ zoom=%@ pantalla=%.0fx%.0f rect=%.0f,%.0f %.0fx%.0f orillas=%.0f,%.0f,%.0f,%.0f aspecto=%.2f motor=%.2f rayas=%.2f panel=%@",
                      landscape ? "sí" : "no", zoom.rawValue, size.width, size.height, rect.minX, rect.minY, rect.width, rect.height,
                      inset.top, inset.left, inset.bottom, inset.right, portraitAspect, holder.engine.videoAspect ?? 0, pictureAspect ?? 0,
                      dockState.subtitleDock ? "sí" : "no")
    }

    /// «Episodios»: en vertical bajo el video y en horizontal a la derecha (donde va «Audio y subtítulos»); el video sigue.
    func openEpisodes(_ model: PlayerModel) {
        withAnimation(DS.Motion.base(reduceMotion)) {
            moreOpen = false; controlsVisible = false; dockState.dockPage = .episodes; dockState.subtitleDock = true
        }
        guard let meta = holder.model.localizedMeta ?? current.meta else { return }   // en tu idioma, como en la ficha
        let local = current.localFile != nil
        Task {
            if dockState.episodeSeasons.isEmpty {
                dockState.episodeSeasons = await Task.detached(priority: .userInitiated) { CinemetaParsing.seasons(meta).filter { !$0.isSpecials } }.value
            }
            dockState.playableEpisodes = local ? await model.playableEpisodes(dockState.episodeSeasons.flatMap { $0.episodes.map(\.id) }) : nil
        }
    }

    func episodesPage(_ model: PlayerModel) -> some View {
        EpisodesPanel(seasons: dockState.episodeSeasons, current: current.videoID, next: model.nextUp?.videoID, playable: dockState.playableEpisodes,
                      pick: { id in closeEpisodes(); Task { await model.playEpisode(id) } },
                      done: { closeEpisodes() })
    }

    func closeEpisodes() {
        withAnimation(DS.Motion.base(reduceMotion)) { dockState.subtitleDock = false; dockState.dockPage = .media }
    }

    /// Abre «Audio y subtítulos» (todo a la vista: ya no hay renglones que se abren), o directo en «Versión».
    func openDock(version: Bool = false) {
        withAnimation(DS.Motion.base(reduceMotion)) {
            moreOpen = false; controlsVisible = false; dockState.dockPage = version ? .version : .media; dockState.dockSide = .read; dockState.subtitleDock = true
        }
    }

    /// «1080p» de la versión que suena (para el renglón del ⋯).
    func videoVersionShort(_ model: PlayerModel) -> String { model.source?.resolution ?? "" }

    func rateText(_ rate: Float) -> String { rate == 1 ? "1×" : String(format: "%g×", rate) }

    func openInInfuse() async {
        await holder.model.close()
        dismiss()
        await env.playExternal(current, source: holder.model.source)
    }


    /// El giro vive en `Platform/Orientation.swift` (en iPad y Mac no se fuerza: decide el sistema).
    static var openingOrientation: UIInterfaceOrientationMask { Orientation.opening }

    /// Sigue al teléfono, salvo con el bloqueo puesto.
    func followDevice() {
        guard !padlock.locked else { return }
        Orientation.followDevice()
    }

    func unlockPortrait() { rotate(allowed: .portrait, to: .portrait) }
    func rotate(allowed: UIInterfaceOrientationMask, to target: UIInterfaceOrientationMask) { Orientation.rotate(allowed: allowed, to: target) }
    func freezeOrientation() { Orientation.freeze() }
}

extension PlayerScreen {
    /// Si la carga dura más de 10 s, anota cada 15 s en la bitácora cómo está todo (fase, motor, punto, sentido, zoom, el rect del
    /// video y si se ven los controles): para entender desde la Mac una carga que no termina en el iPhone.
    func logLongLoading(_ model: PlayerModel) {
        guard presentation.showsLoading else { loadingSince = nil; return }
        // La carga encima con nada cargando (en pausa, sin pedidos): un cambio que el botón no vio. Pasó al volver a la app y
        // pausar (25 nov 2026, carga 87 s con el video quieto). Se corrige en el siguiente tic.
        if PlayerPresentation.loadKind(model) == .none {
            PlayerModel.note("la carga seguía sin nada cargando: se quita")
            presentation.update(.none, playing: model.wantsToPlay, videoID: current.videoID)
            loadingSince = nil
            return
        }
        let now = Date()
        let since = loadingSince ?? now
        if loadingSince == nil { loadingSince = now }
        guard now.timeIntervalSince(since) > 10, now.timeIntervalSince(loadingLoggedAt) > 15 else { return }
        loadingLoggedAt = now
        let size = layoutSize
        let rect = videoRect(in: size)
        PlayerModel.note(String(format: "carga larga %.0f s: fase=%@ motor=%@ pos=%.0f horizontal=%@ zoom=%@ pantalla=%.0fx%.0f rect=%.0f,%.0f %.0fx%.0f aspecto=%.2f controles=%@ reconectando=%@ esperaPlay=%@ regla=%@ corre=%@",
                                now.timeIntervalSince(since), "\(model.phase)", "\(model.snapshot.state)", model.snapshot.position,
                                landscape ? "sí" : "no", zoom.rawValue, size.width, size.height, rect.minX, rect.minY, rect.width, rect.height, portraitAspect,
                                controlsVisible ? "sí" : "no", model.reconnecting ? "sí" : "no", model.awaitingPlayback ? "sí" : "no",
                                "\(PlayerPresentation.loadKind(model))", model.playbackSettled ? "sí" : "no"))
    }
}

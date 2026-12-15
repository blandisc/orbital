import SwiftUI
import AVFoundation
import OrbitalCore
import OrbitalModels
import OrbitalAddons

/// Guarda el motor y el modelo juntos (el motor se arma una sola vez por reproducción). Vive en un `@State`, que evalúa su
/// valor inicial en cada `init` de la vista: por eso el motor y el modelo se arman la primera vez que se piden, no al crearlo.
@MainActor
final class PlayerHolder {
    var parts: (engine: VideoPlayerEngine, model: PlayerModel)?

    var engine: VideoPlayerEngine { built.engine }
    /// La vista que lee el modelo mientras se pinta se vuelve a pintar con cada cambio suyo (Observation).
    var model: PlayerModel { let model = built.model; model.track(); return model }

    var built: (engine: VideoPlayerEngine, model: PlayerModel) {
        if let parts { return parts }
        let made = Self.make()
        parts = made
        return made
    }

    static func make() -> (engine: VideoPlayerEngine, model: PlayerModel) {
        let services = AppEnvironment.shared.services
        let engine = PlayerEngines.make()
        let library = services.oneDriveLibrary
        let model = PlayerModel(engine: engine, finder: services.finder, watch: services.watch, titlePrefs: services.titlePrefs, settings: services.settings,
                            onCellular: { Connectivity.shared.isCellular }, episodeLabel: services.episodeLabel,
                            localEpisode: { metaID, videoID in
                                // El siguiente episodio ya descargado (para seguir viendo sin conexión).
                                guard let item = await services.downloads.item(DownloadItem.makeID(metaID: metaID, videoID: videoID)), item.state == .done else { return nil }
                                let file = await services.downloads.fileURL(item)
                                return LocalEpisode(file: file, subtitles: item.subtitleFiles.map { file.deletingLastPathComponent().appendingPathComponent($0) },
                                                    saved: item.allSavedSubtitles)
                            },
                            skipSegments: { videoID in await services.introDB.segments(videoID: videoID) },   // saltar intro y resumen (IntroDB, como Infuse)
                            scareMap: { imdb, title in await services.scares(imdb: imdb, fallbackTitle: title) })   // el mapa de sustos
        model.subtitlePicks = SubtitlePicks(services.kv)   // «Este va bien»: el subtítulo que elegiste para la serie
        model.subtitleOffsets = SubtitleOffsets(services.kv)   // la sincronía de cada versión (antes no se conectaba y se perdía)
        model.ownSource = { videoID, preferred in await library.source(videoID, purpose: .watch, preferring: preferred) }   // Mi media: tu copia primero
        let debrid = services.debrid
        model.debridTrouble = { await debrid.refreshAfterTrouble() }
        model.debridSaved = { debrid.saved }   // Torrentio dijo «RD error»: se le pregunta ya a Real-Debrid (B-P1-1)
        model.debridRequests = services.debridRequests   // «Pedirlo y avisarme» (R7), lo pedido al abrir (R6) y el siguiente episodio (R8)
        // Episodios descargados que se encadenan solos: cada uno visto se atiende al pasar al siguiente (borrar / bajar el que sigue).
        model.onFinishedLocal = { finished in
            Task {
                guard let item = await services.downloads.item(DownloadItem.makeID(metaID: finished.metaID, videoID: finished.videoID)) else { return }
                await DownloadsModel(services, freeSpace: { DiskSpace.freeBytes() }).afterWatching(item)
            }
        }
        return (engine, model)
    }
}

/// El reproductor a pantalla completa, con gestos: un toque muestra los controles, doble toque a los lados salta ±10 s.
struct PlayerScreen: View {
    @Environment(\.titleName) var titleName
    let request: PlayRequest
    /// A mano: el que arma Swift solo trae un argumento por cada `@State` y la CI tardaba en elegirlo.
    init(request: PlayRequest) { self.request = request }
    @Environment(AppEnvironment.self) var env
    @Environment(\.dismiss) var dismiss
    @Environment(\.scenePhase) var scenePhase
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    /// Con VoiceOver los controles no se esconden solos (si no, no queda nada que tocar).
    @Environment(\.accessibilityVoiceOverEnabled) var voiceOver
    @State var holder = PlayerHolder()
    @State var controlsVisible = true
    /// Cuándo fue el último toque de un dedo y el último de dos (para que uno de dos dedos no mueva también los controles).
    @State var singleTapAt = Date.distantPast
    @State var twoFingerTapAt = Date.distantPast
    @State var hideTask: Task<Void, Never>?
    /// El «⋯» de la barra horizontal abierto: mientras está, los controles no se esconden (si no, se cerraba solo).
    @State var moreOpen = false
    /// «Descargar» desde el reproductor: si este video (película o episodio) ya está en Descargas (o se está bajando).
    @State var inDownloads = false
    @Environment(\.verticalSizeClass) var verticalSize
    @Environment(\.horizontalSizeClass) var horizontalSize
    @State var scrubbing: Double?
    /// A dónde se pidió ir y el video todavía no llega.
    @State var pendingSeek: Double?
    /// Los sustos marcados en la barra (Ajustes › Reproductor) y cuántas veces ya se avisó qué son.
    @AppStorage("scare-marks") var scareMarks = true
    /// AJ-A (6 dic 2026): quitar solas las franjas negras pintadas a los lados. El mismo valor en Ajustes › Reproducción y en «⋯».
    @AppStorage("strip-painted-bars") var stripPaintedBars = true
    @AppStorage("scare-hint-seen") var scareHintSeen = 0
    @State var finished = false
    @State var pip = PictureInPicture()
    @State var nowPlaying = NowPlaying()
    /// En vertical, a qué altura va el video (lo mueves arrastrándolo; se recuerda) y su valor mientras arrastras.
    @AppStorage(PlayerScreen.portraitCenterKey) var portraitCenter = Double(DS.PlayerPanel.portraitCenter)
    @State var portraitDrag: Double?
    @State var portraitAtDragStart: Double = 0
    /// «Modo iPod» (vertical): "" apagado, "white" o "black". Se queda para la próxima.
    @AppStorage("player-ipod") var ipodFace = ""
    /// Girando la rueda del iPod: a dónde vas (se va al soltar) y cuándo fue la última muesca (rápido = de a minuto).
    @State var wheelTarget: Double?
    /// De vuelta de segundo plano: el cuadro donde ibas, a la vista mientras el motor rearma el video (antes, negro y a esperar).
    @State var frozenFrame: UIImage?
    @State var frozenTask: Task<Void, Never>?
    /// Si la app está al frente. Un `@State` y no `scenePhase`: dentro de una tarea, `scenePhase` es una copia del momento
    /// en que empezó (se quedaba en «segundo plano» para siempre y el cuadro guardado no se quitaba).
    @State var appActive = true
    @State var lastNotch: Date?
    #if DEBUG
    #endif
    /// Parado no hay zoom: llenar recortaba tres cuartas partes de la imagen (Fernando, 21 nov 2026: «hacia arriba no tiene mucho
    /// sentido porque hace como un zoom raro»). El botón y el pellizco son solo de horizontal.
    var zoom: VideoZoom { landscape ? framing.landscapeZoom : .fit }
    /// Lo que se le pide al motor: el zoom, salvo un video con rayas pintadas a los lados, que llena el recuadro de su imagen de
    /// verdad (`pictureAspect`) y así las rayas quedan fuera; acostado, solo con «Completa» (`videoRect` le da esa forma).
    var engineZoom: VideoZoom { pictureAspect != nil && (!landscape || (zoom == .fit && !dockState.subtitleDock)) ? .fill : zoom }
    struct PlayerNotice: Equatable {
        var title: String, detail: String?, tone: DSNotice.Tone
        var showsDownloads = false
        /// «Cambiar a latino»: otra versión que sí trae tu idioma (su índice), en el mismo segundo.
        var switchTo: Int? = nil
        var switchTitle: String? = nil
        /// «Avisos apagados»: el arreglo es «Ajustes» (los avisos de la app en Ajustes del iPhone; P5-A, como en la ficha).
        var opensNotificationSettings = false
        /// «No está en latino al instante»: el arreglo es «Versión» del reproductor (ahí se pide a la nube).
        var opensVersion = false
        let id = UUID()
        var hasAction: Bool { showsDownloads || switchTo != nil || opensNotificationSettings || opensVersion }
    }
    /// Lo que espera turno. Subtítulos y zoom se quedan con el último; los demás, todos, en orden.
    enum QueuedNotice {
        case player(PlayerNotice)
        case subtitle(String)
        case zoom(VideoZoom)
    }
    enum QueuedNoticeKey: Hashable { case subtitle, zoom }
    /// La hoja «Audio y subtítulos» tiene dos páginas: lo de siempre y «Versión» (por idioma o todas las fuentes).
    enum DockPage { case media, version, episodes }
    /// Cuántas veces se ha visto «Arrastra para mover» junto a la agarradera (se deja de decir después de unas pocas).
    @AppStorage("player-move-hint-seen") var moveHintSeen = 0
    /// En esta función se dice (se decide al abrir, para que no aparezca y desaparezca a media película).
    /// En vertical, este arrastre mueve el video (empezó en la agarradera o fuera del video); si no, es brillo o volumen.
    @State var movingVideo = false

    // MARK: gestos como Infuse (brillo, volumen, buscar arrastrando, 2×)
    @GestureState var dragging = false
    @State var systemVolume = SystemVolume()
    /// El estado del arrastre (brillo, volumen, buscar, 2×), aparte de la pantalla: `PlayerDragState`.
    @State var drag = PlayerDragState()
    @State var padlock = PlayerLockState()
    @State var framing = PlayerZoomState()
    @State var dockState = PlayerDockState()
    @State var notices = PlayerNoticeState()
    /// Dobles toques en una orilla: cuántos segundos llevan sumados y de qué lado (la burbuja va de ese lado).
    @State var skipChain: (forward: Bool, seconds: Int, at: Date)?
    @State var skipChainTask: Task<Void, Never>?
    @State var skipHaptic = 0
    @State var skipEdgeHaptic = 0
    /// ×2: lo que lleva lleno el círculo mientras mantienes, antes de quedarse fijo.
    @State var fastForwardProgress: Double = 0
    /// Dónde quedó la hilera de arriba (✕ y botones), en la pantalla, y en qué tamaño de pantalla se midió.
    @State var topRow = PlayerTopButtons()
    /// Lo que mide el aviso del ×2 (para no encimarlo en un botón).
    @State var speedPillSize: CGSize = .zero
    /// Dónde empieza la tarjeta de «Siguiente episodio» en pantalla (los subtítulos quedan sobre ella).
    @State var upNextTop: CGFloat?
    /// Dónde termina la barra de arriba (el nombre, ✕) y empieza lo de abajo (el nombre y la barra de tiempo), en pantalla:
    /// el subtítulo nunca se encima con ellos (`SubtitleClearance`).
    @State var controlsBand = SubtitleClearance.none
    @State var rateBeforeFastForward: Float = 1

    /// Lo que suena ahora: cambia al pasar solo al siguiente episodio (el `request` es solo con el que se abrió).
    var current: PlayRequest { holder.model.request ?? request }
    @State var knownAspect: Double?
    /// La proporción de la imagen de verdad cuando el archivo trae rayas negras pintadas a los lados (`PictureBars`); nil si no.
    @State var pictureAspect: Double?
    @State var aspectTitle: String?
    /// Lo que enseña el botón grande (la carga o el play/pausa): una sola regla, probada en `PlayerPresentationTests`.
    @State var presentation = PlayerPresentation()
    @State var controlsHiddenAt = Date.distantPast
    /// Desde cuándo se ve la carga y cuándo se anotó por última vez en la bitácora (para saber qué pasa en una carga larga).
    @State var loadingSince: Date?
    @State var loadingLoggedAt = Date.distantPast
    /// El tamaño en que se acomoda el video (para la bitácora: si algo lo estira más que la pantalla, ahí se ve).
    @State var layoutSize: CGSize = .zero
    /// Lo que miden los controles de abajo en vertical (para que nunca se salgan de la pantalla).
    @State var controlsNeed: CGFloat = 0

    /// Todo lo que se ve del reproductor, de abajo hacia arriba: el video, los gestos, los controles y lo que flota encima.
    @ViewBuilder private func stage(_ model: PlayerModel) -> some View {
        ZStack {
            if let face = ipod { Rectangle().fill(face.body).ignoresSafeArea() } else { DS.video.ignoresSafeArea() }
            // Fondo negro, también en vertical (ya no la imagen del episodio difuminada detrás: distraía del video).
            GeometryReader { geo in
                let rect = videoRect(in: geo.size)
                ZStack {
                    if ipod != nil { DS.video }   // la pantalla del iPod: negro detrás del video
                    // Bajo el reloj y la isla solo acostado y a pantalla entera: parado (subido hasta arriba) o en un recuadro más
                    // chico (el 4:3 con «Completa», junto al panel) se estiraba bajo las orillas y salía cortado (Duo cerrado, 1 dic).
                    holder.engine.surface.ignoresSafeArea(edges: landscape && rect.size == geo.size ? .all : [])
                    if let frozenFrame { frozenCover(frozenFrame).transition(.opacity) }
                    // Más oscuro que el brillo mínimo del sistema (Fernando, 10 dic 2026): arrastrar el brillo por debajo de 0
                    // oscurece el video con una capa negra; el subtítulo va encima y se sigue leyendo.
                    if drag.extraDim > 0 { DS.backdropDeep.opacity(drag.extraDim).allowsHitTesting(false) }   // el negro más hondo de la paleta atenúa el video
                    if drag.dragAxis != .horizontal {
                        // Mientras buscas arrastrando, el subtítulo se quita: la burbuja ya dice el tiempo y no hay con qué encimarlo.
                        // Sube con los controles solo en horizontal (en vertical los controles van fuera del video: si subía,
                        // quedaba a media imagen).
                        // Nunca encima de la barra de arriba (el nombre del título), de lo de abajo ni de la tarjeta de «Siguiente
                        // episodio» (abajo a la derecha, en horizontal): sube o baja lo justo.
                        holder.engine.subtitleOverlay(lifted: controlsVisible && landscape, speedPill: false, clear: subtitleClear(model),
                                                      look: SubtitleLook(settings: env.services.appSettings), delay: model.subtitleDelay)
                            .transition(.opacity)
                    }
                }
                .modifier(PinchScaled(framing: framing, size: rect.size, staysInside: dockState.subtitleDock))
                // Al arrastrarlo solo se nota con una sombra. Antes además se encogía y redondeaba: al soltar, el motor se quedaba con
                // el cuadro de la animación y el video brincaba hacia arriba, cortado bajo el reloj.
                .shadow(color: movingVideo ? DS.scrimStrong : .clear, radius: DS.PlayerPanel.liftShadow)
                .offset(x: rect.minX, y: rect.minY)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
            .ignoresSafeArea(edges: landscape ? .all : [])   // en vertical el video respeta la isla y el indicador de inicio
            .onGeometryChange(for: CGSize.self) { $0.size } action: { layoutSize = $0 }
            // En horizontal, los gestos llegan hasta las orillas, como el video (antes respetaban el margen de la isla y la orilla
            // curva: presionar pegado a la derecha no ponía el ×2; Fernando, 2 nov 2026).
            if padlock.locked { lockLayer } else {
                gestureLayer(model).ignoresSafeArea(edges: landscape ? .horizontal : [])
                lockNoticeLayer.allowsHitTesting(false)   // «Desbloqueada», un momento antes de irse
            }
            SystemVolumeControl(volume: systemVolume) { showHardwareVolume($0) }
                .frame(width: DS.Gesture.hiddenVolumeSize, height: DS.Gesture.hiddenVolumeSize)
                .allowsHitTesting(false).accessibilityHidden(true)
            // Cargando o reconectando: al centro del video, no de la pantalla (en vertical los controles van bajo el video
            // y el aviso se les encimaba). El error sí va al centro de la pantalla (trae botones y necesita espacio).
            if case .failed = model.phase { statusOverlays(model) } else {
                GeometryReader { geo in
                    let rect = videoRect(in: geo.size)
                    // Todo lo que carga (la búsqueda de versiones y la ruedita) con su centro en el del video, siempre el mismo punto:
                    // antes la búsqueda iba al centro de la pantalla y en vertical la ruedita que seguía brincaba hacia arriba.
                    // Con los controles a la vista la carga va en su botón grande (mismo punto): aquí no se repite.
                    if !(transportShown(model)) { statusOverlays(model).position(x: rect.midX, y: rect.midY) }
                }
                .ignoresSafeArea(edges: landscape ? .all : [])
                .allowsHitTesting(false)
            }
            gestureOverlays
            // En los dos sentidos los controles se esconden solos si no haces nada (un toque los trae); bloqueado, no salen.
            // Abriendo, la barra de arriba (✕ para salir) siempre se ve: antes un toque la escondía y no había cómo cancelar.
            let controlsShown = (controlsVisible || model.phase == .preparing) && !padlock.locked && !failed(model) && (!dockState.subtitleDock || dockPinned) && ipod == nil
            // Los controles y ±10/botón grande en UN solo bloque con una sola transición: antes eran dos y, si el giro o el
            // ocultamiento caían a la vez, podía quedar el ±10 flotando sin las barras.
            if controlsShown {
                ZStack {
                    controls(model)
                    // ±10 y el botón grande, siempre al centro del video (en vertical también, encima de la imagen): el mismo punto
                    // donde está la imagen del episodio al abrir y donde se ve la carga.
                    if model.phase != .preparing { centerPlayPause(model).opacity(seekingByHand ? 0 : 1) }
                }
                .transition(.opacity)
            } else if notices.playPauseFlash, model.phase != .preparing, !padlock.locked, ipod == nil {
                // Sin controles, tras pausar o seguir con un gesto: el mismo botón grande en el mismo punto, un momento (nunca
                // los dos: es la otra rama del mismo `if`). Solo se ve; el toque sigue siendo del video.
                centerPlayPause(model).allowsHitTesting(false).accessibilityHidden(true)
                    .transition(.scale(scale: DS.PlayerPanel.lockScale).combined(with: .opacity))
            }
            // ±10 en las orillas del video, con o sin controles (sin ellos, solo mientras dura el salto del doble toque).
            if model.phase != .preparing, !padlock.locked, !failed(model), !dockState.subtitleDock || dockPinned, ipod == nil { skipLayer(model, shown: controlsShown && !seekingByHand).opacity(seekingByHand && skipChain == nil ? 0 : 1) }
            // El aviso del ×2, arriba sobre la imagen (PO-A): encima de los controles.
            // Con su animación aquí mismo: el cambio llega del reconocedor del dedo y, sin ella, al soltar el aviso se quitaba de
            // un cuadro a otro sin su salida (crítica del 11 dic).
            ZStack { if speedPillVisible { speedPill.transition(speedPillTransition) } }
                .animation(speedPillVisible ? DS.Motion.speedAppear(reduceMotion) : DS.Motion.fast(reduceMotion), value: speedPillVisible)
            // El iPod no se esconde (es el aparato): con la pantalla bloqueada se ve pero no se toca.
            if let face = ipod, !failed(model) { ipodChrome(model, face: face).transition(.opacity) }
            if (controlsShown || (ipod != nil && !padlock.locked)) && moreOpen { moreLayer(model) }
            // El iPad de pie lo abre solo y fijo: si el video no arranca («Todavía no está en la nube»), se quita para que el aviso
            // y sus botones («Pedir a la nube», «Cerrar») queden a la vista; antes los tapaba y no había ✕ (recorrido Mac, 16 nov).
            if dockState.subtitleDock && !padlock.locked && !(dockPinned && failed(model)) { subtitleDockLayer(model).transition(dockTransition) }
            // «Saltar intro» no depende de los controles (se esconden a los pocos segundos y con ellos se iba el botón):
            // con los controles escondidos queda solo, abajo a la derecha, como en Netflix o Infuse. Con los controles a la
            // vista (en pausa, o con la ventana de PiP afuera) ya va dentro de ellos: antes salía dos veces.
            // En vertical va justo debajo del video, a la derecha (donde sale con los controles); antes quedaba al pie de la
            // pantalla, lejos de la imagen. Con un error a la vista, no. Solo se queda unos segundos (`skipFloats`); luego se va y
            // vuelve con los controles al tocar la pantalla.
            else if !controlsShown && !padlock.locked && ipod == nil && !failed(model) && model.skipFloats {
                if landscape {
                    VStack { Spacer(); HStack { Spacer(); skipIntro(model) } }.padding(DS.Space.s6).transition(.opacity)
                } else {
                    GeometryReader { geo in
                        HStack { Spacer(); skipIntro(model) }
                            .padding(.horizontal, DS.Space.gutter)
                            .offset(y: videoRect(in: geo.size).maxY + DS.Space.s4)
                    }
                    .transition(.opacity)
                }
            }
            // Bloqueado no se ve (ni se toca): si llega a cero, pasa solo al siguiente. En vertical va entre el video y la barra
            // (dentro de los controles, o sola si están escondidos); en horizontal, abajo a la derecha sobre la barra.
            // Con el panel de subtítulos abierto, tampoco: se encimaba sobre él (sale al cerrarlo, si aún falta).
            // IOS-16: nunca sobre la pantalla de un pedido o de un error (se encimaba con «Avisarme cuando esté»).
            // Ni mientras carga (Fernando, 6 nov): con la ruedita los controles se ven aunque estén «escondidos» y la tarjeta salía
            // dos veces, la de los controles y esta.
            if let up = model.upNext, !padlock.locked, !dockState.subtitleDock, !model.phase.isFailed, model.phase != .preparing, !model.stillWatchingPrompt {
                if landscape {
                    // Cinta pegada al borde derecho (Fernando, 26 nov 2026, igual que la TV): sin aire a la derecha.
                    VStack { Spacer(); HStack { Spacer(); upNextCard(model, up, edge: true).onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).minY } action: { upNextTop = $0 } } }
                        .padding(.leading, DS.Space.s6)
                        .padding(.bottom, controlsVisible ? DS.Space.s6 + DS.Size.touchTarget * 2 : DS.Space.s6)
                } else if ipod != nil {
                    // En el iPod, sobre lo de abajo de la pantalla (el nombre y el avance), como un aviso del aparato.
                    GeometryReader { geo in
                        let screen = IPodLayout(in: geo.size, aspect: portraitAspect).screen
                        upNextCard(model, up).padding(.horizontal, DS.Space.gutter)
                            .frame(width: geo.size.width, height: screen.maxY - DS.Space.s2, alignment: .bottom)
                    }
                } else if !controlsVisible {
                    GeometryReader { geo in
                        upNextCard(model, up).padding(.horizontal, DS.Space.gutter)
                            .frame(width: geo.size.width)
                            .offset(y: videoRect(in: geo.size).maxY + DS.Space.s4)
                    }
                }
            }
            // «¿Sigues viendo?» y «Real-Debrid aún no tiene esta versión»: tarjetas de la app sobre todo lo demás.
            questionLayer(model)
        }
    }

    /// El escenario con lo que siempre lleva: modo oscuro, gestos del sistema, VoiceOver, animaciones y el aviso de los gestos.
    private func dressed(_ model: PlayerModel) -> some View {
        stage(model)
        .onArt()   // sobre el video siempre se ve como en la sala oscura, aunque la app esté en modo claro
        // Los arrastres verticales (brillo, volumen) que empiezan cerca del borde no abren el Centro de control ni el de
        // notificaciones: iOS pide un segundo deslizamiento, como en cualquier reproductor.
        .defersSystemGestures(on: .vertical)
        // VoiceOver: frotar con dos dedos cierra; el doble toque con dos dedos pausa o sigue (los gestos de siempre de iOS).
        .accessibilityAction(.escape) { Task { await close() } }
        .accessibilityAction(.magicTap) { userTogglePlay(holder.model) }
        .statusBarHidden(true)
        // P4-A: antes de la pregunta de iOS, la misma explicación que en la ficha (una sola vez, la primera).
        .appSheet(item: $notices.askNotify) { ask in DebridNotifyAsk(done: ask.then) }
        .persistentSystemOverlays(.hidden)
        .animation(DS.Motion.base(reduceMotion), value: controlsVisible)
        .animation(DS.Motion.base(reduceMotion), value: drag.dragAxis)
        .animation(DS.Motion.base(reduceMotion), value: ipodFace)
        .onAppear { Perf.mark("player.shown"); Perf.intervalBegin("player.firstFrame"); env.lastLocalEngine = holder.engine; HardwareVolumeButtons.yieldsToPlayer = true; env.tvNow.setLocalPlayerOpen(true) }   // A11: sin sondear la TV
        .onDisappear { HardwareVolumeButtons.yieldsToPlayer = false; env.tvNow.setLocalPlayerOpen(false) }
        .onChange(of: model.snapshot.state) { if model.snapshot.state == .playing { Perf.mark("player.firstFrame"); Perf.intervalEnd("player.firstFrame") } }
        // A1: la primera vez que pausas, el aviso chico de los gestos (nunca encima de una escena que corre).
        .learnCoach(.playerGestures, title: "Doble toque a los lados: 10 s", detail: "Pellizca para llenar la pantalla; el candado está en «Más».",
                    active: model.snapshot.state == .paused)
    }

    /// Lo que pasa al abrir y mientras se ve (la tarea de arranque, la escena, los avisos). Aparte del cuerpo: en una sola
    /// expresión, el Swift de la CI (Xcode 26.3) no alcanzaba a revisarlo.
    private func alive(_ model: PlayerModel) -> some View {
        dressed(model)
        .task {
            // Abre como tienes el teléfono (Los Simpson, siempre vertical); boca arriba o sin saberlo, horizontal.
            #if DEBUG
            let startPortrait = request.startPortrait || Demo.playerPortrait
            #else
            let startPortrait = request.startPortrait
            #endif
            if startPortrait { rotate(allowed: .allButUpsideDown, to: .portrait) } else { rotate(allowed: .allButUpsideDown, to: Self.openingOrientation) }
            Orientation.beginDeviceNotifications()
            // Después, girar el teléfono gira el video como el resto de iOS: UIKit gira solo dentro de `allButUpsideDown`
            // y respeta el candado de rotación del teléfono (con el candado puesto, el video se queda como está).
            // La sesión de video, siempre (la voz del control la deja en otro modo y con el volumen bajado).
            try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback)
            try? AVAudioSession.sharedInstance().setActive(true)
            UIApplication.shared.isIdleTimerDisabled = true
            drag.originalBrightness = ScreenBrightness.value
            // `begin` va aparte: el plazo de arranque (45 s) tiene que seguir corriendo mientras carga.
            let engine = holder.engine
            framing.landscapeZoom = VideoZoom(stored: env.services.appSettings.videoZoom)
            #if DEBUG
            if Demo.isOn, let raw = Demo.value(after: "-demo-zoom") { framing.landscapeZoom = VideoZoom(stored: raw) }   // `-demo-zoom fill`: para capturas
            if Demo.isOn, let face = Demo.value(after: "-demo-ipod") { ipodFace = face == "off" ? "" : face }   // `-demo-ipod black`
            #endif
            pip.onActiveChange = { engine.setPictureInPictureActive($0) }
            nowPlaying.start(model: model)
            Task {
                await model.begin(request); scheduleHide()
                #if DEBUG
                if Demo.isOn, let open = Demo.player {
                    _ = await Task.nap(nanoseconds: DS.Timing.controlsHide)
                    // `-demo-player dock|subtitles|audio|version|subtitle-versions`: la hoja «Audio y subtítulos» (con ese renglón abierto) o «Versión».
                    switch open {
                    case "dock", "subtitles": openDock()
                    case "audio": openDock()   // el renglón «Audio» ya está a la vista
                    case "version": openDock(version: true)
                    case "subtitle-versions": openDock(); dockState.dockVersions = true   // todas las versiones del idioma puesto
                    case "episodes": openEpisodes(model)   // `-demo-player episodes`: la lista de episodios
                    case "near-end": await model.seek(to: model.snapshot.duration * 0.92); hideTask?.cancel(); controlsVisible = true   // con «Siguiente» a la vista
                    case "close": await close()
                    // `-demo-player rd-notify`: la explicación antes de la pregunta de avisos (P4-A); `rd-notify-off`: «Avisos
                    // apagados» con «Ajustes» (P5-A). Nada sale a Real-Debrid.
                    case "rd-notify": notices.askNotify = PlayerNoticeState.NotifyAsk { _ in }
                    case "rd-notify-off": demoNotificationsOff()
                    default: break
                    }
                }
                // `-demo-player-pick es`: como tocar ese idioma en «Subtítulos» (para capturarlo sin tocar la pantalla).
                if Demo.isOn, let code = Demo.playerPick {
                    _ = await Task.nap(nanoseconds: DS.Timing.controlsHide / 4)
                    await pickSubtitleLanguage(code, model)
                }
                if Demo.isOn, let state = Demo.playerState {
                    _ = await Task.nap(nanoseconds: DS.Timing.controlsHide / 4)
                    // `retry-notice`: el aviso «Probando otra versión» mientras carga (para revisar que no se encime en vertical).
                    if state == "retry-notice" {
                        show(PlayerNotice(title: "Probando otra versión (2 de 3)…", detail: "Esa no abrió. Sigue en el mismo punto.", tone: .info))
                    } else if state == "locked" { lock() } else if !demoQuestion(state, model) { model.demoState(state) }
                }
                if Demo.isOn, let gesture = Demo.gesture {
                    _ = await Task.nap(nanoseconds: DS.Timing.controlsHide / 4)
                    simulateGesture(gesture, model: model)
                }
                #endif
            }
            // La pantalla bloqueada: el nombre y la imagen del episodio se buscan solo cuando cambia el episodio, no en cada
            // vuelta (cuatro por segundo); en cada vuelta solo se mueve la posición (rapidez, 9 dic 2026).
            var shown: (videoID: String, label: String, episode: String, art: String?)?
            while !Task.isCancelled {
                guard await Task.nap(nanoseconds: DS.Timing.tick) else { return }
                await model.tick()
                if let aspect = engine.videoAspect, aspect != knownAspect { knownAspect = aspect }   // para cuando el motor la olvide
                logLongLoading(model)
                pip.update(engine.pictureInPicture)
                let now = current
                if shown?.videoID != now.videoID || shown?.label != now.episodeLabel || shown?.episode.isEmpty == true {
                    shown = (now.videoID, now.episodeLabel, model.episodeText(now.videoID).1, model.episodeThumbnail(now.videoID))
                }
                if let shown {
                    nowPlaying.update(title: titleName(now.displayTitle, id: now.metaID, kind: now.kind), subtitle: shown.label, episodeName: shown.episode, art: shown.art, poster: now.poster, snapshot: model.snapshot)
                }
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { Task { await model.appDidEnterBackground() } }
            // De vuelta: el motor soltó el video en segundo plano; se rearma (o se pide otra vez) en vez de quedarse en negro.
            if phase == .background { model.appDidEnterBackgroundFully(); captureFrozenFrame() }
            appActive = phase == .active
            if phase == .active {
                // Si el video siguió vivo (volviste rápido, o seguía sonando), no hace falta el cuadro guardado.
                if holder.engine.showsVideo { frozenTask?.cancel(); frozenFrame = nil }
                Task { await model.appDidBecomeActive() }
            }
        }
        .onChange(of: model.phase) { _, phase in if phase == .closed { finish() } }
        // El cuadro guardado se queda hasta que el video de verdad vuelve a la pantalla (o algo falla y sale el error).
        .task(id: frozenFrame != nil) {
            while frozenFrame != nil, !Task.isCancelled {
                if failed(holder.model) { frozenFrame = nil; break }
                if appActive, holder.engine.showsVideo, holder.model.snapshot.state != .loading {
                    withAnimation(DS.Motion.base(reduceMotion)) { frozenFrame = nil }
                    break
                }
                guard await Task.nap(nanoseconds: DS.Timing.frozenFramePoll) else { return }
            }
        }
        // «Arrastra para mover» junto a la agarradera solo las primeras funciones.
        // Las primeras veces, el video da un brinquito (hacia abajo y de regreso) en cuanto aparece la agarradera: enseña que se
        // mueve sin decirlo con texto.
        .task {
            guard moveHintSeen < DS.PlayerPanel.moveHintTimes, !reduceMotion else { return }
            _ = await Task.nap(nanoseconds: DS.Timing.controlsHide / 3)
            guard !landscape, ipod == nil, controlsVisible else { return }
            moveHintSeen += 1
            withAnimation(DS.Motion.spring(reduceMotion)) { portraitDrag = openingCenter + DS.PlayerPanel.moveNudge }
            _ = await Task.nap(nanoseconds: DS.Timing.controlsHide / 8)
            withAnimation(DS.Motion.spring(reduceMotion)) { portraitDrag = nil }
        }

        // Esta versión no trae tu idioma (o no el latino) y otra sí: se ofrece cambiar sin perder el punto.
        .onChange(of: model.notice) { _, value in
            let ui0 = env.services.appSettings.uiLanguage
            if value == .switchFailedBack {
                return show(PlayerNotice(title: Strings.tr("Esa versión no abrió", language: ui0), detail: Strings.tr("Volviste a la que veías, en el mismo punto.", language: ui0), tone: .warn))
            }
            // Una versión falló y se prueba otra: se dice (antes cambiaba a escondidas y solo se veía la carga más tiempo).
            if case .triedAnotherSource(let attempt, let total)? = value {
                return show(PlayerNotice(title: String(format: Strings.tr("Probando otra versión (%lld de %lld)…", language: ui0), attempt, total),
                                         detail: Strings.tr(model.retriedAfterPlaying ? "La anterior se cortó. Sigue en el mismo punto." : "La anterior no estaba disponible.", language: ui0), tone: .info))
            }
            if value == .notReadyOnRealDebrid {
                return show(PlayerNotice(title: Strings.tr("Todavía no está en la nube", language: ui0), detail: Strings.tr("Mandó su aviso de «descargando». Puede tardar; prueba más tarde u otra versión.", language: ui0), tone: .warn))
            }
            if let other = otherNotice(value, ui0) { return show(other) }   // subtítulos, «No está en latino al instante»
            guard case .otherVersionHasYourLanguage(let want, let have, let index)? = value else { return }
            let ui = env.services.appSettings.uiLanguage, tr = { (k: String) in Strings.tr(k, language: ui) }
            // Corto, para que quepa con su botón: «No trae latino · Sus pistas: inglés y castellano · Cambiar».
            let wanted = want == "es" ? VersionText.spanish(ui) : Streams.versionLanguageName(want, in: ui)
            let tracks = have.map { VersionText.inline(Streams.versionLanguageName($0, in: ui), ui) }.joined(separator: tr(" y "))
            show(PlayerNotice(title: String(format: tr("No trae %@"), VersionText.inline(wanted, ui)),
                              detail: String(format: tr("Sus pistas: %@"), tracks), tone: .warn,
                              switchTo: index, switchTitle: tr("Cambiar")))
        }
        // El video ya llegó (o pasó un momento): el pulgar vuelve a seguir el avance real.
        // (Lo lee una vista aparte: un `onChange` aquí volvería a pintar todo el reproductor con cada avance.)
        .background {
            PlayerTimeReader(time: model.time) { position in
                Color.clear.onChange(of: position) { _, position in
                    if let target = pendingSeek, abs(position - target) < DS.Gesture.seekArrived { pendingSeek = nil }
                }
            }
        }
    }

    /// Lo que sigue al episodio, al giro y al zoom (aparte, por la misma razón).
    private func tracked(_ model: PlayerModel) -> some View {
        alive(model)
        .task(id: current.videoID) {
            // Otro episodio de la misma serie: la proporción se conserva hasta que el motor mida la nueva (antes se borraba y un 4:3
            // brincaba a 16:9 un momento). Otro título: se olvida.
            if aspectTitle != current.metaID { knownAspect = nil; aspectTitle = current.metaID }
            // ×2 fijo no pasa al siguiente episodio: cada episodio empieza a velocidad normal.
            if drag.isFastForwarding { endFastForward(holder.model, force: true) }
            await loadLocalizedEpisodes()
        }
        .task(id: current.videoID) { await watchPictureBars() }   // las rayas pintadas, aparte: tarda hasta medio minuto
        .playerSheetTint(art: current.poster)   // CL-C: las hojas sobre el video, del color de lo que ves
        .onChange(of: PlayerPresentation.loadKind(model), initial: true) { _, kind in
            presentation.update(kind, playing: model.wantsToPlay, videoID: current.videoID)
        }
        // Sonar o llenar el búfer cuentan igual (antes, cada búfer volteaba el glifo a play con el video sonando).
        .onChange(of: model.wantsToPlay) { presentation.engineChanged { holder.model.wantsToPlay } }
        // Al girar, cada sentido con su zoom; y otra vez cuando termina la animación del giro (el motor del iPhone a veces se
        // quedaba con el «Llenar» de horizontal y la imagen seguía agrandada en vertical).
        // El motor recibe el zoom desde un solo lugar: cada vez que cambia el de este sentido (al girar, al pellizcar, desde el «⋯»).
        .onChange(of: engineZoom, initial: true) { holder.engine.setZoom(engineZoom); PlayerModel.note("acomodo: \(engineZoom.rawValue) · \(geometryNote)") }
        .onChange(of: landscape) {
            PlayerModel.note("giro a \(landscape ? "horizontal" : "vertical")")
            framing.rotatedAt = Date()
            fastForwardRotated()
            Task { @MainActor in
                _ = await Task.nap(nanoseconds: DS.Timing.rotationSettle)
                holder.engine.setZoom(engineZoom)
                PlayerModel.note("acomodo tras girar: \(geometryNote)")
            }
        }
        .task(id: pendingSeek) { if pendingSeek != nil, (await Task.nap(nanoseconds: DS.Timing.seekPatience)) != nil { pendingSeek = nil } }
        .onChange(of: moreOpen) { _, open in if !open, controlsVisible, !padlock.locked { scheduleHide() } }   // cerrado el «⋯», vuelve a contar
        .onChange(of: voiceOver) { _, on in if on { controlsVisible = true } }   // con VoiceOver, los controles no se esconden
    }

    var body: some View {
        let _ = BodyCount.tick("player", why: Self._printChanges)   // V9: cuántas veces se pinta y por qué (`-perf-bodies`, `-perf-why`)
        let model = holder.model
        tracked(model)   // en partes (`dressed`, `alive`, `tracked`): de una pieza, el Swift de la CI no la revisaba a tiempo
        // Con «Audio y subtítulos» abierto la tarjeta de «Siguiente» no se ve: su cuenta se detiene (no cambia de episodio a escondidas).
        .onChange(of: dockState.subtitleDock) { _, open in
            holder.model.panelOpen = open
            // Al cerrarlo se olvida su medida: al volver a abrirlo (quizá en otra página) el video ya no se acomodaba primero a la
            // medida vieja y luego brincaba a la nueva.
            if !open { dockState.dockNeed = 0 }
        }
        // Girar el teléfono gira el video: el aviso de giro del sistema no llega con el candado de rotación puesto,
        // así que con el candado el video se queda como abrió. Con «Bloquear» se ignora.
        .onReceive(NotificationCenter.default.publisher(for: Orientation.deviceDidRotate)) { _ in
            followDevice()
        }
        // El teclado y la barra de menús (iPad, Mac): las mismas acciones que los botones; con «Bloquear» no hacen nada.
        // El iPad de pie: «Audio y subtítulos» abre solo y queda fijo; al acostarlo se cierra (ahí va a la derecha, a pedido).
        .onChange(of: dockPinned, initial: true) { _, pinned in
            withAnimation(DS.Motion.base(reduceMotion)) {
                if pinned, !dockState.subtitleDock { dockState.dockPage = .media; dockState.subtitleDock = true }
                else if !pinned, dockState.subtitleDock { dockState.subtitleDock = false; dockState.dockPage = .media }
            }
        }
        .focusedSceneValue(\.playerCommands, PlayerCommands(
            togglePlay: { if !padlock.locked { userTogglePlay(holder.model) } },
            skip: { forward in if !padlock.locked { skip(holder.model, forward: forward) } },
            openDock: { if !padlock.locked { openDock() } },
            close: { if !dismissPlayerQuestion(), !padlock.locked { Task { await close() } } }))   // Esc: primero la pregunta
        .onDisappear {
            // Quitado de la pantalla sin cerrarse (otra pantalla lo reemplazó): el video no sigue sonando por detrás (29 oct: dos
            // episodios de Los Simpson a la vez). `close` no hace nada si ya se cerró.
            if !finished { let model = holder.model; Task { await model.close() } }
            Orientation.endDeviceNotifications()
            UIApplication.shared.isIdleTimerDisabled = false; pip.stop(); nowPlaying.stop(); unlockPortrait()
            ScreenBrightness.value = drag.originalBrightness   // el brillo es del sistema: no se queda en lo que dejó el gesto
            // Ningún reloj de la pantalla sigue vivo al cerrar (antes retenían el motor y podían escribir avisos tarde).
            for task in [hideTask, frozenTask, framing.zoomToastTask, framing.framedToastTask, drag.indicatorHideTask, skipChainTask, notices.flashTask, notices.heldDrain, padlock.unlockHide, drag.fastForwardLockTask, drag.fastForwardLingerTask] { task?.cancel() }
            presentation.cancel()
        }
    }

}

/// Un toque con dos dedos (SwiftUI no lo trae): el reconocedor de UIKit dentro de los gestos de SwiftUI, así convive con el
/// doble toque, el pellizco y los arrastres del reproductor.
extension PlayerLayout {
    /// Las medidas del reproductor, de los tokens de diseño.
    @MainActor static var app: PlayerLayout { PlayerLayout(topClearance: PlayerScreen.portraitTopClearance, controlsReserve: DS.PlayerPanel.portraitControlsReserve,
                                  minAspect: DS.PlayerPanel.portraitMinAspect, wideAspect: DS.Poster.stillAspect,
                                  defaultCenter: Double(DS.PlayerPanel.portraitCenter), panelWidth: DS.PlayerPanel.width,
                                  panelShare: DS.PlayerPanel.widthShare) }
}

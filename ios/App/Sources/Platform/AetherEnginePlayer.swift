// AetherEngine: el motor principal (FFmpeg + VideoToolbox: MKV, HDR10, Dolby Vision, Atmos, PGS/ASS, PiP).
// https://github.com/superuser404notfound/AetherEngine (LGPL-3.0 con excepción de App Store). Fijar la versión exacta.
//
// Revisado contra el código fuente de la versión 7.35.1 (nombres de miembros y tipos), pero NO compilado ni probado en un iPhone.
// Si el nombre de algún miembro cambió, el compilador lo marcará aquí y solo aquí. Se activa con la bandera de compilación
// AETHER_ENGINE (en project.yml); sin ella la app usa AVPlayer y compila igual.
#if AETHER_ENGINE
import AetherEngine
import AVKit
import Combine
import SwiftUI
import OrbitalCore
import OrbitalModels

@MainActor
final class AetherEnginePlayer: VideoPlayerEngine, @unchecked Sendable {
    nonisolated let name = "AetherEngine"
    private let engine: AetherEngine
    private let hub = SnapshotHub()
    private var cancellables = Set<AnyCancellable>()
    private var external: [(url: URL, language: String?)] = []

    nonisolated var snapshots: AsyncStream<EngineSnapshot> { hub.makeStream() }
    var surface: AnyView { AnyView(AetherPlayerSurface(engine: engine)) }

    /// nil si el motor no puede arrancar (entonces se usa AVPlayer, en vez de tronar la app al abrir un video).
    init?() {
        #if DEBUG
        // `-demo-software-path`: todo por la ruta de software del motor (la que usan los MKV raros, como algunos de Los Simpson),
        // para probar en el simulador fallas que antes solo salían en el iPhone.
        if Demo.isOn, Demo.has("-demo-software-path") { AetherEngine.setForceSoftwarePathForTesting(true) }
        #endif
        guard let engine = try? AetherEngine() else { return nil }
        self.engine = engine
        #if DEBUG
        if Demo.isOn, Demo.mute { engine.volume = 0; NSLog("[orbital-demo-mute] AetherEngine volumen=%.1f", engine.volume) }   // `-demo-mute`
        #endif
        // En pausa y en segundo plano el motor suelta el video tras este plazo; al volver hay que rearmarlo (un instante de
        // negro). iOS da ~30 s y soltarlo tarda ~3.5 s: con 25 s casi cualquier vuelta rápida a otra app regresa sin rearmar.
        engine.backgroundTeardownGraceSeconds = PlayerTiming.backgroundGrace
        // Cada cambio relevante vuelve a armar la «foto» completa.
        let changes: [AnyPublisher<Void, Never>] = [
            engine.$state.map { _ in () }.eraseToAnyPublisher(),
            engine.$isBuffering.map { _ in () }.eraseToAnyPublisher(),
            engine.clock.$currentTime.map { _ in () }.eraseToAnyPublisher(),
            engine.$duration.map { _ in () }.eraseToAnyPublisher(),
            engine.$audioTracks.map { _ in () }.eraseToAnyPublisher(),
            engine.$subtitleTracks.map { _ in () }.eraseToAnyPublisher(),
            engine.$activeAudioTrackIndex.map { _ in () }.eraseToAnyPublisher(),
            engine.$activeSubtitleTrackIndex.map { _ in () }.eraseToAnyPublisher(),
            engine.$mediaChapters.map { _ in () }.eraseToAnyPublisher(),
        ]
        // `@Published` avisa ANTES de cambiar el valor: leer `engine.state` en el mismo instante daba el estado viejo
        // (al pausar, la foto seguía diciendo «reproduciendo» y, con el reloj ya quieto, el botón se quedaba en pausa).
        // Se lee en la siguiente vuelta del hilo principal, cuando el valor ya cambió.
        Publishers.MergeMany(changes).receive(on: DispatchQueue.main).sink { [weak self] in self?.publish() }.store(in: &cancellables)
        // ST2: ya se sabe cuánto dura: el colchón del intermediario se mide en segundos (no en un tope fijo de bytes).
        engine.$duration.receive(on: DispatchQueue.main).sink { [weak self] seconds in
            guard let self, seconds > 0, let url = self.proxied, let stream = LocalStreamProxy.shared.stream(for: url) else { return }
            Task { await stream.setDuration(seconds) }
        }.store(in: &cancellables)
    }

    func load(url: URL, startAt: Double) async throws {
        hub.send(EngineSnapshot(state: .loading))
        var options = LoadOptions()
        // Los subtítulos de texto también como pista nativa: así salen en la ventana de PiP y en AirPlay (sin esto, en PiP no
        // había subtítulos).
        options.prepareNativeSubtitles = true
        options.preferredAudioLanguages = preferredAudio
        options.preferredSubtitleLanguages = preferredSubtitles
        // M3: los datos extra que pide el enlace (algunos de MediaFusion y AIOStreams no abren sin ellos), como en AVPlayer.
        options.httpHeaders = PlaybackHeaders.headers(for: url)
        options.externalSubtitles = declaredExternal.map { ExternalSubtitleTrack(url: $0, name: $0.deletingPathExtension().lastPathComponent, language: Self.language(of: $0)) }
        // ST2: el colchón del motor, 2 min con Wi-Fi y ~30 s con datos (segmentos de ~4 s; antes 10, ~40 s).
        let cellular = Connectivity.shared.isCellular
        options.forwardBufferSegments = cellular ? 8 : 30
        // Arranque rápido (6 nov): cada segmento de video se entrega mientras se arma (AVPlayer empieza con el primer medio
        // segundo, no con el segmento entero; medido con un archivo de cuadros clave cada 10 s: de 7.4 a 5.4 s hasta que
        // suena) y la revisión inicial del archivo tiene tope (20 MB / 10 s en vez de 50 MB / 60 s: un MKV con subtítulos
        // PGS la hace leer hasta el tope antes del primer cuadro, ~3 s de más a 15.8 MB/s, según el propio motor).
        options.progressiveSegmentDelivery = true
        options.probesize = 20 << 20
        options.maxAnalyzeDuration = 10_000_000
        releaseProxy()
        // La variante de español que pediste, desde el primer cuadro si ya se sabe en qué pista viene (`AudioVariantMemory`).
        let variant = wantedVariant, keys = [url.absoluteString, titleKey]
        let guess = variant.flatMap { AudioVariantMemory.shared.index(variant: $0, keys: keys) }.map(Int32.init)
        loadedKey = url.absoluteString
        loads += 1
        let mine = loads
        // Saliste mientras cargaba (o cerraste para mandarlo a la TV): ni se cae a «directo» ni se pone a sonar sin pantalla
        // (Fernando, 26 nov: «me salí del reproductor… como si el del iPhone se hubiera seguido reproduciendo»).
        func stillWanted() throws {
            guard !Task.isCancelled, mine == loads else { engine.stop(); releaseProxy(); throw CancellationError() }
        }
        // ST6: el video por el intermediario local, con varias conexiones; si no arranca o el motor no lo abre, directo.
        if let local = parallelURL(for: url, headers: options.httpHeaders, cellular: cellular) {
            proxied = local
            proxiedOrigin = url
            // Con tope: si por el intermediario no abre pronto, se va directo (antes se esperaban los 45 s del reproductor y la
            // versión quedaba tachada aunque sirviera; 3 dic 2026).
            proxyTimedOut = false
            let limit = Task { @MainActor [weak self] in
                try? await Task.sleep(nanoseconds: UInt64(Self.proxyOpenLimit * 1_000_000_000))
                guard !Task.isCancelled, let self, self.loads == mine else { return }
                self.proxyTimedOut = true
                self.engine.stop()
            }
            defer { limit.cancel() }
            do {
                try await engine.load(url: local, startPosition: startAt, options: options, audioSourceStreamIndex: guess)
                if proxyTimedOut { throw ProxyTimeout() }
                try stillWanted()
                pickSpanishVariant(variant, guessed: guess != nil, keys: keys)
                engine.play(); demoMuteAfterLoad()
                return
            } catch {
                releaseProxy()
                limit.cancel()
                if proxyTimedOut, !Task.isCancelled, mine == loads {
                    proxyTimedOut = false
                    LocalStreamProxy.shared.restartListener()
                    PlayerModel.note("varias conexiones no abrió en \(Int(Self.proxyOpenLimit)) s: directo")
                } else {
                    if error is CancellationError || Task.isCancelled || mine != loads { engine.stop(); throw CancellationError() }
                    PlayerModel.note("varias conexiones no abrió (\(error)): directo")
                }
            }
        }
        // Lo que se calentó desde la ficha (los primeros 8 MB y la dirección final): se espera a que termine en vez de pedirlo
        // otra vez a la par (dos conexiones al mismo archivo: Real-Debrid forma la segunda).
        await EnginePrewarm.settle(url)
        try stillWanted()
        try await engine.load(url: url, startPosition: startAt, options: options, audioSourceStreamIndex: guess)
        try stillWanted()
        pickSpanishVariant(variant, guessed: guess != nil, keys: keys)
        engine.play(); demoMuteAfterLoad()
    }

    /// `-demo-mute`: ya abierto, el volumen del motor sigue en 0 (lo repite sobre el reproductor que acaba de armar).
    private func demoMuteAfterLoad() {
        #if DEBUG
        guard Demo.isOn, Demo.mute else { return }
        engine.volume = 0
        NSLog("[orbital-demo-mute] AetherEngine ya abierto, volumen=%.1f", engine.volume)
        #endif
    }

    /// La variante de español que pediste («es-419» o «es-ES»), si pediste una.
    private var wantedVariant: String? {
        guard let want = preferredAudio.first(where: { PlaybackRules.languageCode($0) == "es" || $0.lowercased().hasPrefix("es") }),
              want == "es-419" || want == "es-ES" else { return nil }
        return want
    }

    /// El motor elige el audio solo por el idioma («spa»): con «Castellano» y «Latino» se quedaba con el primero y la app lo
    /// cambiaba segundos después (Fernando, 6 nov: «primero castellano y luego latino»). Antes del primer cuadro, la variante
    /// que pediste, por el nombre de la pista. Cambiarla aquí es volver a abrir el archivo (medido con un origen como
    /// Real-Debrid: +2.4 s), así que se recuerda en qué pista venía y la próxima vez se pide desde el principio. Si lo
    /// recordado no era (otro orden de pistas), se corrige como antes.
    private func pickSpanishVariant(_ want: String?, guessed: Bool, keys: [String]) {
        guard let want else { return }
        let tracks = engine.audioTracks.map { MediaTrack(id: $0.id, kind: .audio, language: $0.language, title: $0.name) }
        let current = tracks.first { $0.id == engine.activeAudioTrackIndex }
        if let current, TrackChooser.audioCode(current) == want { AudioVariantMemory.shared.remember(current.id, variant: want, keys: keys); return }
        let spanish = current.map { TrackChooser.audioCode($0)?.hasPrefix("es") ?? true } ?? true
        if spanish || guessed, let better = tracks.first(where: { TrackChooser.audioCode($0) == want }) {
            PlayerModel.note("audio: \(want) por su nombre, antes de empezar")
            AudioVariantMemory.shared.remember(better.id, variant: want, keys: keys)
            engine.selectAudioTrack(index: better.id)
        } else if guessed, !spanish, let any = tracks.first(where: { TrackChooser.audioCode($0)?.hasPrefix("es") == true }) {
            engine.selectAudioTrack(index: any.id)   // lo recordado cayó en otro idioma y este archivo no trae la variante
        }
    }

    /// Lo que se está sirviendo por el intermediario (se suelta al cambiar de video o detener).
    private var proxied: URL?
    /// Cuánto se espera a que el video abra por el intermediario antes de ir directo (lo normal: 2 a 6 s en 4K).
    static let proxyOpenLimit: Double = 15
    private var proxyTimedOut = false
    private struct ProxyTimeout: Error {}
    private func releaseProxy() { if let proxied { LocalStreamProxy.shared.release(proxied) }; proxied = nil; proxiedOrigin = nil }
    /// El enlace de Real-Debrid detrás de `proxied`, y lo bajado que se guardó al volver de segundo plano (para ese enlace).
    private var proxiedOrigin: URL?
    private var kept: (origin: URL, stream: ParallelStream)?

    /// Solo videos de la red (no tus descargas ni listas HLS): Real-Debrid y las direcciones directas de los complementos.
    private func parallelURL(for url: URL, headers: [String: String], cellular: Bool) -> URL? {
        let reuse = kept
        kept = nil
        guard url.scheme == "https" || url.scheme == "http", !url.pathExtension.lowercased().hasPrefix("m3u"),
              !UserDefaults.standard.bool(forKey: "orbital.single-connection-playback"), ParallelPlayback.wants(url) else {
            if let reuse { Task { await reuse.stream.close() } }
            return nil
        }
        if let reuse {
            if reuse.origin == url, let local = LocalStreamProxy.shared.serve(reuse.stream, name: url.lastPathComponent.isEmpty ? "video" : url.lastPathComponent) {
                PlayerModel.note("varias conexiones: se reusa lo ya bajado")
                return local
            }
            Task { await reuse.stream.close() }
        }
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("stream-\(UUID().uuidString)", isDirectory: true)
        let stream = ParallelStream(url: url, config: cellular ? .cellular : .wifi, folder: folder,
                                    fetch: ParallelStream.urlSessionFetch(headers: headers))
        PlayerModel.note("varias conexiones: \(cellular ? 4 : 8), colchón \(cellular ? 30 : 120) s")
        return LocalStreamProxy.shared.serve(stream, name: url.lastPathComponent.isEmpty ? "video" : url.lastPathComponent)
    }

    private var preferredAudio: [String] = [], preferredSubtitles: [String] = [], declaredExternal: [URL] = []
    /// El título que suena y el enlace abierto (para recordar en qué pista viene cada variante de español).
    private var titleKey = "", loadedKey = ""
    func prepare(titleKey: String) async { self.titleKey = titleKey }

    func prepare(audioLanguages: [String], subtitleLanguages: [String], externalSubtitles: [URL]) async {
        preferredAudio = audioLanguages; preferredSubtitles = subtitleLanguages; declaredExternal = externalSubtitles
    }

    /// «es-1.srt» → «es» (los subtítulos de una descarga empiezan con su idioma).
    private static func language(of url: URL) -> String? {
        let head = url.deletingPathExtension().lastPathComponent.split(separator: "-").first.map(String.init) ?? ""
        return head.count == 2 || head.count == 3 ? head : nil
    }

    var pictureInPicture: PictureInPictureContent? {
        // Vía nativa (MP4, HLS, MKV que AVPlayer abre): su capa. Vía por software (lo demás): la capa de muestras.
        if let layer = engine.nativePlayerLayer { return .playerLayer(layer) }
        if let source = engine.softwarePiPSource { return .sampleBuffer(source.layer, AetherSampleBufferPiP(source: source)) }
        return nil
    }
    func setZoom(_ zoom: VideoZoom) { VideoZoom.withoutLayerAnimation { engine.videoGravity = zoom.gravity }; fills = zoom == .fill }
    /// La vía nativa lo sabe por AVPlayer (ya con la forma del pixel); la de software, por el tamaño del cuadro que pinta.
    @MainActor var videoAspect: Double? {
        engine.nativePlayerLayer?.player?.currentItem?.presentationSize.aspectIfKnown ?? engine.softwareDisplaySize?.aspectIfKnown
    }
    private var fills = false

    /// AetherEngine no pinta subtítulos: entrega las líneas y la app las dibuja encima del video (su README: «your UI paints them»).
    var drawsSubtitles: Bool { true }
    func subtitleOverlay(lifted: Bool, speedPill: Bool, look: SubtitleLook, delay: Double) -> AnyView {
        AnyView(AetherSubtitleOverlay(engine: engine, clock: engine.clock, lifted: lifted, speedPill: speedPill, look: look, fills: fills, delay: delay))
    }
    @MainActor func subtitleLines(from seconds: Double, count: Int) -> [SubtitleLine] {
        engine.subtitleCues.sorted { $0.startTime < $1.startTime }.lazy.filter { $0.startTime >= seconds }.compactMap { cue -> SubtitleLine? in
            let text: String
            switch cue.body {
            case .text(let t): text = t
            case .richText(let runs): text = runs.map(\.text).joined()
            case .image: return nil
            }
            let clean = text.replacingOccurrences(of: "\\N", with: " ").replacingOccurrences(of: "\\n", with: " ").replacingOccurrences(of: "\n", with: " ").replacingOccurrences(of: "|", with: " ").trimmingCharacters(in: .whitespacesAndNewlines)
            return clean.isEmpty ? nil : SubtitleLine(start: cue.startTime, text: clean)
        }.prefix(count).map { $0 }
    }
    @MainActor var shownTime: Double { engine.clock.sourceTime }

    /// El cuadro que está en la pantalla, leído de la capa del video (al instante y sin red: decodificarlo aparte volvía a bajar
    /// el archivo y en segundo plano no alcanzaba). Así lo hace el propio motor para tapar el cambio de pista de audio.
    func stillFrame(maxSize: CGSize) async -> UIImage? {
        var buffer: CVPixelBuffer?
        if let player = engine.nativePlayerLayer?.player, let item = player.currentItem {
            // AVPlayer: una salida de video sobre el elemento, en el tiempo en que está (en pausa responde en ~20 ms).
            let output = AVPlayerItemVideoOutput(pixelBufferAttributes: [kCVPixelBufferIOSurfacePropertiesKey as String: [String: String]()])
            item.add(output)
            defer { item.remove(output) }
            for _ in 0..<PlayerTiming.stillAttempts where buffer == nil {
                let time = player.rate == 0 ? item.currentTime() : output.itemTime(forHostTime: CACurrentMediaTime())
                if time.isNumeric { buffer = output.copyPixelBuffer(forItemTime: time, itemTimeForDisplay: nil) }
                if buffer == nil { try? await Task.sleep(nanoseconds: PlayerTiming.stillRetry) }
            }
        } else if let layer = Self.sampleBufferLayer() {
            // La vía propia del motor (MKV y lo que AVPlayer no abre): el cuadro que la capa tiene puesto.
            buffer = layer.sampleBufferRenderer.displayedPixelBuffer()
        }
        guard let buffer else { return nil }
        // Un 4K se guarda a lo más en 1080p: es solo para verlo un momento y no ocupar memoria de más.
        var image = CIImage(cvPixelBuffer: buffer)
        let scale = min(1, maxSize.width / image.extent.width, maxSize.height / image.extent.height)
        if scale < 1 { image = image.transformed(by: CGAffineTransform(scaleX: scale, y: scale)) }
        guard let cg = Self.stillContext.createCGImage(image, from: image.extent) else { return nil }
        return UIImage(cgImage: cg)
    }
    private static let stillContext = CIContext()

    /// La capa de video de la vía propia del motor, dentro de la ventana (la más grande, por si hay otra de PiP).
    private static func sampleBufferLayer() -> AVSampleBufferDisplayLayer? {
        let windows = AppWindows.all
        var found: [AVSampleBufferDisplayLayer] = []
        func walk(_ layer: CALayer) {
            if let video = layer as? AVSampleBufferDisplayLayer { found.append(video) }
            layer.sublayers?.forEach(walk)
        }
        windows.forEach { walk($0.layer) }
        return found.max { $0.bounds.width * $0.bounds.height < $1.bounds.width * $1.bounds.height }
    }

    /// Hay cuadro en pantalla y el motor no quedó esperando a que lo rearmen.
    var showsVideo: Bool { !rearming && engine.hasFirstFrameReadyForDisplay && !engine.needsForegroundVideoRestore }
    private var rearming = false
    /// Lo último que pediste (play o pausa) mientras se rearmaba: nil si no tocaste nada.
    private var rearmIntent: Bool?
    /// La ventana de PiP se abrió mientras la app estaba fuera: el video siguió dibujándose (no hace falta pedirlo al volver).
    private var pipDuringBackground = false
    func setPictureInPictureActive(_ active: Bool) {
        engine.pictureInPictureActive = active
        if active { pipDuringBackground = true }
        // Nunca se rearma con la ventana abierta: el rearme cambia la capa del video, la ventana de PiP se quedaba sin
        // subtítulos (o se cerraba y se volvía a abrir sola) (Fernando, 25 nov 2026). Se rearma antes, ya en la app
        // (`scheduleNativeSubtitleReload`).
        if active { nativeReload?.cancel() } else if nativeReloadPending { scheduleNativeSubtitleReload() }
        // En la ventana de PiP el subtítulo que dibujamos encima del video no existe: AVKit dibuja el suyo (la pista de
        // texto nativa del motor) mientras la ventana está fuera, y al volver a la app se quita (vuelve el nuestro).
        // No hay equivalente para subtítulos de imagen (PGS); los que se agregan después de cargar entran al rearmar (`addSubtitle`).
        // Encender la pista nativa arranca la lectura de subtítulos del archivo: en el mismo instante en que la ventana se abre
        // sola al salir de la app, el video se trababa (Fernando, 25 nov 2026). Se enciende un momento después, ya abierta;
        // al cerrarla se apaga al instante.
        nativeRendering?.cancel()
        guard active else { engine.setNativeSubtitleRendering(false); return }
        nativeRendering = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: PlayerTiming.pipSubtitleDelay)
            guard let self, !Task.isCancelled, self.engine.pictureInPictureActive else { return }
            self.engine.setNativeSubtitleRendering(true)
        }
    }
    private var nativeRendering: Task<Void, Never>?

    func setRate(_ rate: Float) async { engine.setRate(rate); currentRate = rate }
    private var currentRate: Float = 1

    /// Tocaste play o pausa mientras se rearma el video al volver a la app: eso manda al terminar de rearmarlo.
    func play() async { if rearming { rearmIntent = true }; engine.play() }
    func pause() async { if rearming { rearmIntent = false }; engine.pause() }
    func seek(to seconds: Double) async { await engine.seek(to: seconds) }
    func scrubStill(at seconds: Double, maxWidth: Int) async -> CGImage? {   // descargado sin caché: sin imagen, nunca en blanco
        engine.supportsCacheBackedStills ? await engine.scrubThumbnail(atSeconds: seconds, maxWidth: maxWidth) : nil
    }
    /// Cuántas cargas se han pedido; `stop()` también la mueve, así una carga a medias sabe que ya nadie la quiere.
    private var loads = 0
    func stop() async { loads += 1; engine.stop(); releaseProxy(); hub.send(EngineSnapshot(state: .idle)) }
    // Los ids de pista son los de AetherEngine (`TrackInfo.id`), no la posición en la lista.
    func selectAudio(_ id: Int?) async {
        guard let id else { return }
        // La elegiste tú: si es una variante de español, la próxima vez se abre ya en ella.
        if let track = engine.audioTracks.first(where: { $0.id == id }),
           let code = TrackChooser.audioCode(MediaTrack(id: id, kind: .audio, language: track.language, title: track.name)),
           code == "es-419" || code == "es-ES" {
            AudioVariantMemory.shared.remember(id, variant: code, keys: [loadedKey, titleKey])
        }
        engine.selectAudioTrack(index: id)
    }
    func selectSubtitle(_ id: Int?) async { if let id { engine.selectSubtitleTrack(index: id) } else { engine.clearSubtitle() } }
    /// Un subtítulo sumado a media reproducción: el motor lo dibuja encima al instante. Antes se rearmaba la sesión en cada
    /// uno (para que también saliera en la ventana de PiP) y probar varios trababa y reiniciaba el video; ahora se rearma una
    /// sola vez y solo si abres la ventana de PiP (`setPictureInPictureActive`).
    func addSubtitle(url: URL, language: String?) async {
        let track = engine.addExternalSubtitleTrack(ExternalSubtitleTrack(url: url, name: language ?? "Externo", language: language))
        engine.selectSubtitleTrack(index: track.id)
        scheduleNativeSubtitleReload()
    }
    /// Los subtítulos de internet entran a la pista nativa (la que dibuja la ventana de PiP) rearmando la sesión en el mismo
    /// punto, una sola vez y dentro de la app: cuando dejas de probar versiones unos segundos (probar varias ya no traba el
    /// video) y nunca con la ventana de PiP abierta.
    private var nativeReload: Task<Void, Never>?
    private var nativeReloadPending = false
    private func scheduleNativeSubtitleReload() {
        nativeReload?.cancel()
        nativeReloadPending = true
        nativeReload = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(Self.nativeReloadQuiet))
            guard let self, !Task.isCancelled, !self.engine.pictureInPictureActive, self.engine.sessionReloadRefusal == nil else { return }
            let rate = self.currentRate
            self.nativeReloadPending = false
            try? await self.engine.reloadAtCurrentPosition()
            if rate != 1 { self.engine.setRate(rate) }
        }
    }
    /// Cuánto sin tocar los subtítulos antes de pasarlos a la pista nativa.
    private static let nativeReloadQuiet: Double = 6

    /// En segundo plano y en pausa, pasada la ventana de gracia (la pide de 60 s, pero iOS solo presta ~30 s antes de suspender
    /// la app), AetherEngine suelta el decodificador y la conexión
    /// (`releaseVideoPipelineForBackground`) y deja al anfitrión el rearmado: `needsForegroundVideoRestore` lo avisa y
    /// `reloadAtCurrentPosition` lo hace. Sin esto, al volver la capa quedaba sin video (negro) para siempre.
    func restoreAfterBackground(resume: Bool) async -> Bool {
        var broken = false
        if case .error = engine.state { broken = true }
        guard engine.needsForegroundVideoRestore || broken else {
            if resume, engine.state == .paused { engine.play() }
            // Siguió sonando en segundo plano (sin ventana de PiP): el motor dejó de dibujar y, al volver, esperaba al siguiente
            // cuadro clave para enseñar imagen (en un MKV, varios segundos con la imagen congelada). Pedir el punto actual otra
            // vez la trae al instante desde el cuadro clave anterior.
            let wasInPiP = pipDuringBackground
            pipDuringBackground = false
            if engine.state == .playing, !wasInPiP { await engine.seek(to: engine.currentTime) }
            return true
        }
        pipDuringBackground = false
        guard engine.sessionReloadRefusal == nil else { return false }
        // Iba por el intermediario (4K, varias conexiones): tras la suspensión su servidor ya no contesta y rearmar contra él se
        // quedaba cargando. Se pide otra vez con uno nuevo (el modelo lo hace en el mismo punto; 3 dic 2026).
        if let local = proxied {
            // Lo ya bajado alrededor de donde ibas se guarda: al pedirlo otra vez (el mismo enlace) se sirve desde el iPhone.
            if let origin = proxiedOrigin, let stream = LocalStreamProxy.shared.detach(local) { kept = (origin, stream) }
            proxied = nil
            LocalStreamProxy.shared.restartListener()
            PlayerModel.note("al volver: el video iba por varias conexiones, se pide de nuevo\(kept == nil ? "" : " con lo ya bajado")")
            return false
        }
        // Mientras se rearma, «hay video» es mentira: la marca del primer cuadro se queda puesta de antes (no la baja soltar
        // el video en segundo plano) y la pantalla quitaba el cuadro guardado antes de tiempo (y se veía negro).
        rearming = true
        rearmIntent = nil
        defer { rearming = false; rearmIntent = nil }
        do {
            // Soltado en segundo plano: se rearma como lo dejaste. En pausa ya no arranca solo (antes sonaba un momento, le
            // quitaba el sonido a otra app y luego se pausaba). Si tocas play a media carga, el motor lo guarda y suena al abrir.
            if engine.needsForegroundVideoRestore { try await engine.reloadAtCurrentPosition { $0.autoplay = resume } }
            else { try await engine.reloadAtCurrentPosition() }
        } catch { return false }
        // Ya abrió: un momento para que el primer cuadro llegue a la pantalla. Si tocaste play mientras, suena ya, sin esa espera
        // (Fernando, 25 nov 2026: «al volver a la app, tocar play debe reproducir de inmediato»).
        if rearmIntent != true { try? await Task.sleep(nanoseconds: PlayerTiming.firstFrameSettle) }
        if case .error = engine.state { return false }
        // Lo que tocaste mientras se rearmaba manda (antes se pausaba siempre al terminar y el play se perdía: había que tocar
        // dos veces).
        if rearmIntent ?? resume { engine.play() } else { engine.pause() }
        if currentRate != 1 { engine.setRate(currentRate) }
        return true
    }

    private func publish() {
        let state: EngineState
        switch engine.state {
        case .idle: state = .idle
        case .loading: state = .loading
        case .playing: state = engine.isBuffering ? .buffering : .playing
        case .paused: state = .paused
        case .seeking: state = .buffering
        case .ended: state = .ended
        case .error(let message): state = .failed("\(message)")
        @unknown default: state = .paused
        }
        hub.send(EngineSnapshot(
            state: state, position: engine.clock.currentTime, duration: engine.duration,
            audioTracks: engine.audioTracks.map { MediaTrack(id: $0.id, kind: .audio, language: $0.language, title: $0.name, codec: $0.codec, isDefault: $0.isDefault) },
            subtitleTracks: engine.subtitleTracks.map { MediaTrack(id: $0.id, kind: .subtitle, language: $0.language, title: $0.name, isDefault: $0.isDefault, isForced: $0.isForced) },
            selectedAudio: engine.activeAudioTrackIndex, selectedSubtitle: engine.activeSubtitleTrackIndex,
            chapters: engine.mediaChapters.map { Chapter(title: $0.name, time: $0.startSeconds) }))
    }
}
/// Los subtítulos de AetherEngine dibujados sobre el video: las líneas que tocan según el reloj del cuadro que se ve
/// (`clock.sourceTime`), en texto (con color, negrita y cursiva del archivo) o como imagen (PGS de Blu-ray), colocados
/// sobre el rectángulo real del video (no sobre las franjas negras). Suben con los controles, y más si está la píldora «2×».
struct AetherSubtitleOverlay: View {
    @ObservedObject var engine: AetherEngine
    @ObservedObject var clock: PlaybackClock
    let lifted: Bool
    /// La píldora «2×» está a la vista: la línea sube por encima de ella.
    var speedPill = false
    let look: SubtitleLook
    let fills: Bool
    /// La sincronía elegida (s): con +1 cada línea sale un segundo después.
    var delay: Double = 0

    var body: some View {
        GeometryReader { geo in
            let video = videoRect(in: geo.size)
            let now = clock.sourceTime - delay
            let active = engine.subtitleCues.filter { $0.startTime <= now && now < $0.endTime }
            ZStack(alignment: .topLeading) {
                ForEach(active.filter { if case .image = $0.body { true } else { false } }) { cue in
                    if case .image(let image) = cue.body { bitmap(image, in: video) }
                }
                let texts = active.filter { if case .image = $0.body { false } else { true } }
                if !texts.isEmpty { textBlock(texts, video: video, screen: geo.size) }
            }
            .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
            .animation(nil, value: now)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// Dónde está el video en pantalla: lo mide la capa de AVPlayer (vía nativa) o se calcula con el tamaño del cuadro (software).
    private func videoRect(in size: CGSize) -> CGRect {
        if let layer = engine.nativePlayerLayer, !layer.videoRect.isEmpty { return layer.videoRect }
        guard let picture = engine.softwareDisplaySize, picture.width > 0, picture.height > 0, size.width > 0, size.height > 0 else {
            // Sin saber todavía cómo es el cuadro: 16:9 centrado (antes se tomaba todo el rectángulo y, con un hueco arriba y abajo
            // del video —el panel en vertical de un Pro Max—, la línea quedaba fuera de la imagen).
            guard size.width > 0, size.height > 0 else { return CGRect(origin: .zero, size: size) }
            let scale = fills ? max(size.width, size.height * DS.Poster.stillAspect) : min(size.width, size.height * DS.Poster.stillAspect)
            let w = scale, h = scale / DS.Poster.stillAspect
            return CGRect(x: (size.width - w) / 2, y: (size.height - h) / 2, width: w, height: h)
        }
        let scale = fills ? max(size.width / picture.width, size.height / picture.height) : min(size.width / picture.width, size.height / picture.height)
        let w = picture.width * scale, h = picture.height * scale
        return CGRect(x: (size.width - w) / 2, y: (size.height - h) / 2, width: w, height: h)
    }

    private func textBlock(_ cues: [SubtitleCue], video: CGRect, screen: CGSize) -> some View {
        // La parte del video que se ve (con «llenar pantalla» el video se sale por los lados).
        let visible = video.intersection(CGRect(origin: .zero, size: screen))
        let fontSize = max(DS.Subtitle.minFont, visible.height * look.heightFraction)
        let lift = subtitleLift
        let placement = cues.compactMap(\.placement).first
        let top = placement?.alignment.map { (7...9).contains($0) } ?? false
        return VStack(spacing: fontSize * DS.Subtitle.lineGap) {
            ForEach(cues) { cue in line(cue, size: fontSize) }
        }
        .multilineTextAlignment(.center)
        .padding(.horizontal, fontSize)
        // El margen va por dentro del rectángulo del video (si no, en un video que llena el alto la línea se sale por abajo).
        .padding(top ? .top : .bottom, visible.height * (look.raised && !top ? DS.Subtitle.raisedMargin : DS.Subtitle.edgeMargin) + lift)
        .frame(width: visible.width, height: visible.height, alignment: top ? .top : .bottom)
        .offset(x: visible.minX, y: visible.minY)
    }

    private func line(_ cue: SubtitleCue, size: CGFloat) -> some View {
        styled(cue.body, size: size).subtitleLook(look, size: size)
    }

    private func styled(_ body: SubtitleCue.Body, size: CGFloat) -> Text {
        let base = Font.system(size: size, weight: .semibold)   // ds-exception: la letra se mide con el video, no con Dynamic Type
        switch body {
        case .text(let text):
            return Text(clean(text)).font(base).foregroundStyle(look.text)
        case .richText(let runs):
            var text = AttributedString()
            for run in runs {
                var piece = AttributedString(clean(run.text))
                var font = base
                if run.isBold { font = font.bold() }
                if run.isItalic { font = font.italic() }
                piece.font = font
                if run.isUnderlined { piece.underlineStyle = .single }
                if run.isStruckThrough { piece.strikethroughStyle = .single }
                piece.foregroundColor = run.color.map { Color(red: Double($0.r) / 255, green: Double($0.g) / 255, blue: Double($0.b) / 255) } ?? look.text   // ds-exception: el color lo trae el archivo de subtítulos
                text += piece
            }
            return Text(text)
        case .image:
            return Text("")
        }
    }

    /// Saltos de línea de ASS (`\N`, `\n`) y espacios sobrantes.
    private func clean(_ text: String) -> String {
        // `|` es el salto de línea de MicroDVD (algunos SRT convertidos lo traen tal cual).
        text.replacingOccurrences(of: "\\N", with: "\n").replacingOccurrences(of: "\\n", with: "\n").replacingOccurrences(of: "|", with: "\n")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Una imagen PGS/DVB: su lienzo se acomoda a lo ancho del video, centrado (como lo pide AetherEngine).
    private func bitmap(_ image: SubtitleImage, in video: CGRect) -> some View {
        var canvas = video
        if image.canvasSize.width > 0, image.canvasSize.height > 0 {
            let h = video.width * image.canvasSize.height / image.canvasSize.width
            canvas = CGRect(x: video.minX, y: video.midY - h / 2, width: video.width, height: h)
        }
        let frame = CGRect(x: canvas.minX + image.position.minX * canvas.width, y: canvas.minY + image.position.minY * canvas.height,
                           width: image.position.width * canvas.width, height: image.position.height * canvas.height)
        return Image(decorative: image.cgImage, scale: 1).resizable()
            .frame(width: frame.width, height: frame.height)
            .offset(x: frame.minX, y: frame.minY - subtitleLift)
    }

    /// Con los controles, un poco; con la píldora «2×», lo bastante para que la línea quede por encima de ella.
    private var subtitleLift: CGFloat {
        speedPill ? DS.Subtitle.liftWithSpeedPill : (lifted ? DS.Subtitle.liftWithControls : 0)
    }
}

/// Los botones de la ventana de PiP en la vía por software (pausa, ±10 s y la barra), contestados por AetherEngine.
final class AetherSampleBufferPiP: NSObject, AVPictureInPictureSampleBufferPlaybackDelegate {
    /// Solo se toca dentro de `MainActor.assumeIsolated` (AVKit llama en el hilo principal).
    private let source: SoftwarePiPSource
    init(source: SoftwarePiPSource) { self.source = source }

    func pictureInPictureController(_ controller: AVPictureInPictureController, setPlaying playing: Bool) {
        MainActor.assumeIsolated { [source] in source.setPlaying(playing) }
    }
    func pictureInPictureControllerTimeRangeForPlayback(_ controller: AVPictureInPictureController) -> CMTimeRange {
        MainActor.assumeIsolated { [source] in source.timeRange() }
    }
    func pictureInPictureControllerIsPlaybackPaused(_ controller: AVPictureInPictureController) -> Bool {
        MainActor.assumeIsolated { [source] in source.isPaused }
    }
    func pictureInPictureController(_ controller: AVPictureInPictureController, didTransitionToRenderSize newRenderSize: CMVideoDimensions) {}
    func pictureInPictureController(_ controller: AVPictureInPictureController, skipByInterval skipInterval: CMTime, completion completionHandler: @escaping () -> Void) {
        MainActor.assumeIsolated { [source] in source.skip(by: skipInterval.seconds) }
        completionHandler()
    }
}

/// ST5 con el motor (6 nov): al abrir la ficha, AetherEngine baja los primeros 8 MB del video y resuelve la redirección de
/// Torrentio a Real-Debrid; el «Ver» los toma (`load` del mismo enlace) y arranca sin esos saludos (medido con un origen como
/// Real-Debrid: de 5.2 a 2.8 s hasta que suena). Con datos, el saludo de un byte (no gastar 8 MB por cada ficha que abres).
enum EnginePrewarm {
    @MainActor private static var running: [String: Task<Void, Never>] = [:]
    /// Lo que se espera a que termine lo que va en camino antes de abrir el video; más que eso, se cancela y se abre directo.
    /// 0 (Fernando, 6 nov, en su iPhone): si al dar «Ver» no ha terminado, se cancela y se abre directo. Esperarlo costó 3 s de
    /// más (6.5 s contra ~3.5 s de abrir directo): calentar baja 8 MB y abrir solo necesita el principio.
    static let settleSeconds: Double = 0

    static func install() {
        StreamWarmup.engineWarm = { url, headers in
            Task { @MainActor in
                guard !Connectivity.shared.isCellular else { return }
                if running.count > 8 { running.values.forEach { $0.cancel() }; running = [:] }
                let key = url.absoluteString
                running[key] = Task.detached(priority: .utility) {
                    let report = await AetherEngine.prewarm(url: url, httpHeaders: headers)
                    await MainActor.run {
                        running[key] = nil
                        if let why = report.declined { PlayerModel.note("calentar desde la ficha no pudo: \(why.prefix(80))") }
                    }
                }
            }
        }
    }

    /// Antes de abrir `url`: si se está calentando, se espera (hasta `settleSeconds`) a que termine.
    @MainActor static func settle(_ url: URL) async {
        let key = url.absoluteString
        guard running[key] != nil else { return }
        let deadline = Date().addingTimeInterval(settleSeconds)
        while running[key] != nil, Date() < deadline { try? await Task.sleep(nanoseconds: PlayerTiming.prewarmPoll) }
        if let late = running.removeValue(forKey: key) { late.cancel() }
    }
}
#endif

/// Plazos del motor de video (fuera de la vista: el motor no importa el sistema de diseño).
enum PlayerTiming {
    /// En pausa en segundo plano, cuánto se queda armado el video: volver antes es instantáneo (después hay que pedirlo otra
    /// vez). El motor no pasa de 60 s y iOS da unos 30 s de tiempo en segundo plano sin sonido: más no sirve.
    static let backgroundGrace: Double = 60
    /// Tras rearmar el video al volver de segundo plano: lo que se espera a que el primer cuadro esté en pantalla.
    static let firstFrameSettle: UInt64 = 250_000_000
    /// Con la ventana de PiP recién abierta: cuánto se espera para encender sus subtítulos (que no se trabe al abrir).
    static let pipSubtitleDelay: UInt64 = 1_200_000_000
    /// Leer el cuadro de AVPlayer: cuántas veces y cada cuánto (en pausa sale a la primera; sonando, en unos 300 ms).
    static let stillAttempts = 60
    static let stillRetry: UInt64 = 8_000_000
    /// Al dar «Ver» con el principio del video aún bajando desde la ficha: cada cuánto se revisa si ya terminó.
    static let prewarmPoll: UInt64 = 50_000_000
}

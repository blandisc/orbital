import AVKit
import MediaPlayer
import SwiftUI
import OrbitalCore
import OrbitalModels

/// Lo que un motor ofrece para PiP: la capa del video (AVPlayer) o una capa de muestras con quien la controle
/// (la vía por software de AetherEngine: MKV, PGS…).
enum PictureInPictureContent {
    case playerLayer(AVPlayerLayer)
    case sampleBuffer(AVSampleBufferDisplayLayer, AVPictureInPictureSampleBufferPlaybackDelegate)

    var layer: CALayer {
        switch self { case .playerLayer(let l): l; case .sampleBuffer(let l, _): l }
    }
}

/// Imagen dentro de imagen: el botón del reproductor y, al salir de la app con el video sonando, la ventana sola.
@MainActor
@Observable
final class PictureInPicture: NSObject, AVPictureInPictureControllerDelegate {
    private(set) var isPossible = false
    private(set) var isActive = false
    /// El motor necesita saberlo (AetherEngine mantiene el video vivo en segundo plano y cambia de episodio sin cerrar la ventana).
    @ObservationIgnored var onActiveChange: (Bool) -> Void = { _ in }
    /// Al volver de la ventana a la app: el reproductor vuelve a pantalla completa.
    @ObservationIgnored var onRestore: () -> Void = {}

    @ObservationIgnored private var controller: AVPictureInPictureController?
    @ObservationIgnored private var sampleDelegate: AVPictureInPictureSampleBufferPlaybackDelegate?
    @ObservationIgnored private weak var layer: CALayer?
    @ObservationIgnored private var possible: NSKeyValueObservation?

    static var isSupported: Bool { AVPictureInPictureController.isPictureInPictureSupported() }

    /// Arma (o rearma, si el motor cambió de capa al cambiar de fuente) el controlador para este contenido.
    func update(_ content: PictureInPictureContent?) {
        guard Self.isSupported, !isActive else { return }
        guard let content else { controller = nil; layer = nil; isPossible = false; return }
        if content.layer === layer { return }
        let source: AVPictureInPictureController.ContentSource
        switch content {
        case .playerLayer(let l): source = .init(playerLayer: l); sampleDelegate = nil
        case .sampleBuffer(let l, let delegate): source = .init(sampleBufferDisplayLayer: l, playbackDelegate: delegate); sampleDelegate = delegate
        }
        let pip = AVPictureInPictureController(contentSource: source)
        pip.delegate = self
        pip.canStartPictureInPictureAutomaticallyFromInline = true   // sales de la app con el video sonando: sigue en una ventana
        possible = pip.observe(\.isPictureInPicturePossible, options: [.initial, .new]) { [weak self] pip, _ in
            let value = pip.isPictureInPicturePossible
            Task { @MainActor in self?.isPossible = value }
        }
        controller = pip
        layer = content.layer
    }

    func toggle() {
        guard let controller else { return }
        if controller.isPictureInPictureActive { controller.stopPictureInPicture() } else { controller.startPictureInPicture() }
    }

    func stop() { controller?.stopPictureInPicture() }

    nonisolated func pictureInPictureControllerDidStartPictureInPicture(_ controller: AVPictureInPictureController) {
        Task { @MainActor in isActive = true; onActiveChange(true) }
    }

    nonisolated func pictureInPictureControllerDidStopPictureInPicture(_ controller: AVPictureInPictureController) {
        Task { @MainActor in isActive = false; onActiveChange(false) }
    }

    nonisolated func pictureInPictureController(_ controller: AVPictureInPictureController,
                                                restoreUserInterfaceForPictureInPictureStopWithCompletionHandler completionHandler: @escaping (Bool) -> Void) {
        nonisolated(unsafe) let completionHandler = completionHandler
        Task { @MainActor in onRestore(); completionHandler(true) }
    }
}

/// El botón de AirPlay del sistema (elige el televisor o las bocinas).
struct AirPlayButton: UIViewRepresentable {
    func makeUIView(context: Context) -> AVRoutePickerView {
        let view = AVRoutePickerView()
        view.prioritizesVideoDevices = true
        view.tintColor = UIColor(DS.text)
        view.activeTintColor = UIColor(DS.good)
        return view
    }
    func updateUIView(_ view: AVRoutePickerView, context: Context) {}
}

/// Lo que se ve en la pantalla bloqueada y en el Centro de control, y sus botones (pausa, ±10 s, mover la barra).
@MainActor
final class NowPlaying {
    private var targets: [(MPRemoteCommand, Any)] = []
    private var artworkURL: String?
    private var artwork: MPMediaItemArtwork? { didSet { written = nil } }   // llegó la carátula: se vuelve a escribir
    /// Lo último que se escribió y cuándo: iOS avanza el tiempo solo (con la velocidad), así que no hace falta reescribir cada
    /// segundo (V10, 10 nov 2026); solo si algo cambió o la posición se movió (adelantar, atrasar, un corte).
    private var written: (key: String, position: Double, rate: Double, at: Date)?
    static let driftTolerance: Double = 2

    func start(model: PlayerModel) {
        let center = MPRemoteCommandCenter.shared()
        let skip = NSNumber(value: PlaybackRules.skipSeconds)
        center.skipForwardCommand.preferredIntervals = [skip]
        center.skipBackwardCommand.preferredIntervals = [skip]
        func on(_ command: MPRemoteCommand, _ action: @escaping @MainActor (MPRemoteCommandEvent) async -> Void) {
            command.isEnabled = true
            targets.append((command, command.addTarget { event in Task { @MainActor in await action(event) }; return .success }))
        }
        on(center.playCommand) { _ in if model.snapshot.state != .playing { await model.togglePlay() } }
        on(center.pauseCommand) { _ in if model.snapshot.state == .playing { await model.togglePlay() } }
        on(center.togglePlayPauseCommand) { _ in await model.togglePlay() }
        on(center.skipForwardCommand) { _ in await model.skip(PlaybackRules.skipSeconds) }
        on(center.skipBackwardCommand) { _ in await model.skip(-PlaybackRules.skipSeconds) }
        on(center.changePlaybackPositionCommand) { event in
            if let event = event as? MPChangePlaybackPositionCommandEvent { await model.seek(to: event.positionTime) }
        }
    }

    /// En la pantalla bloqueada, como Apple TV: arriba el nombre del episodio («La cena») y abajo la serie con su lugar
    /// («The Office · T4 · E13»); la imagen, la del capítulo (ancha, como el video) y si no la hay, el póster. Una película:
    /// su nombre y nada más (Fernando, 25 nov 2026: «el reproductor… en la pantalla bloqueada no me gusta»; antes arriba
    /// decía solo «T4 · E13» y abajo la serie, con el póster vertical recortado en cuadro).
    static func lines(show: String, label: String, episode: String) -> (title: String, artist: String?) {
        if label.isEmpty { return (show, nil) }
        // Tras «Siguiente» la etiqueta ya trae el nombre («T2 · E6 · La boda»): no se repite.
        let short = !episode.isEmpty && label.hasSuffix(" · \(episode)") ? String(label.dropLast(episode.count + 3)) : label
        let place = "\(show) · \(short)"
        return episode.isEmpty ? (show, label) : (episode, place)
    }

    func update(title: String, subtitle: String, episodeName: String = "", art: String? = nil, poster: String?, snapshot: EngineSnapshot) {
        loadArtwork(art ?? poster)
        let rate = snapshot.state == .playing ? 1.0 : 0.0
        let key = "\(title)|\(subtitle)|\(episodeName)|\(rate)|\(snapshot.duration)"
        if let written, written.key == key {
            let expected = written.position + written.rate * Date().timeIntervalSince(written.at)
            if abs(snapshot.position - expected) < Self.driftTolerance { return }
        }
        written = (key, snapshot.position, rate, Date())
        let lines = Self.lines(show: title, label: subtitle, episode: episodeName)
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: lines.title,
            MPNowPlayingInfoPropertyMediaType: MPNowPlayingInfoMediaType.video.rawValue,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: snapshot.position,
            MPNowPlayingInfoPropertyPlaybackRate: rate,
        ]
        if let artist = lines.artist { info[MPMediaItemPropertyArtist] = artist }
        if snapshot.duration > 0 { info[MPMediaItemPropertyPlaybackDuration] = snapshot.duration }
        if let artwork { info[MPMediaItemPropertyArtwork] = artwork }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
    }

    static let artworkPixels: CGFloat = 600

    /// El póster para la pantalla bloqueada (una sola descarga por título).
    private func loadArtwork(_ poster: String?) {
        guard let poster, poster != artworkURL, let url = URL(string: poster) else { return }
        artworkURL = poster
        Task {
            // Por la tubería de imágenes (caché y reducida): la carátula de la pantalla bloqueada no necesita más de ~600 px
            // y bajarla entera decodificaba un fondo de 4K en el hilo principal (rapidez, 9 dic 2026).
            guard let image = await ImagePipeline.shared.image(url, maxPixel: Self.artworkPixels) else { return }
            artwork = Self.artwork(image)
        }
    }

    /// iOS pide la imagen desde su propia cola (no el hilo principal): armada aquí, fuera del actor principal, la función que
    /// la entrega no exige el hilo principal. Dentro de la clase (`@MainActor`) heredaba el aislamiento y en modo Swift 6 la
    /// app tronaba al empezar a reproducir con carátula (`dispatch_assert_queue`).
    nonisolated private static func artwork(_ image: UIImage) -> MPMediaItemArtwork {
        MPMediaItemArtwork(boundsSize: image.size) { _ in image }
    }

    func stop() {
        for (command, target) in targets { command.removeTarget(target) }
        targets = []
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
    }
}

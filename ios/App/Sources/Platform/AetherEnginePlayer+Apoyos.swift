import AVKit
import SwiftUI
import OrbitalCore
import OrbitalModels

// Las piezas de apoyo del motor (PiP por software, el calentado desde la ficha, los tiempos), aparte de AetherEnginePlayer
// para que cada archivo se lea de una vez (FileBudgetTests).

#if AETHER_ENGINE
import AetherEngine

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
        HomeWarmup.isCellular = { Connectivity.shared.isCellular }
        ParallelPrewarm.allowed = { !Connectivity.shared.isCellular }   // S2: el principio de un 4K, solo con Wi-Fi   // S1: Inicio solo calienta con Wi-Fi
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
    /// S5: al reanudar con AVPlayer (respaldo), cuánto puede caer antes o después de donde ibas: el cuadro clave más cercano
    /// abre sin decodificar desde el anterior. Un par de segundos no se notan al seguir viendo.
    static let resumeSeekTolerance: Double = 2
}

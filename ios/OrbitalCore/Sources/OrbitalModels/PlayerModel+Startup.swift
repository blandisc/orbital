import Foundation
import OrbitalCore
import os

/// Cuánto tarda cada tramo del arranque, de tocar «Ver» al primer cuadro (23 nov 2026: «que se sienta casi instantáneo»).
/// Sale una línea en la bitácora del reproductor al sonar, sin enlaces ni claves:
/// «arranque: buscar 0.02 · elegir 0.01 · enlace 0.19 · abrir 2.50 · primer cuadro 0.60 · total 3.32 s (ya resuelta)».
/// - buscar: las versiones (de la caché si la ficha ya las pidió).
/// - elegir: cuál suena (lo que pediste, «Continuar», la familia de la serie).
/// - enlace: «dónde ibas», lo de otros aparatos y la dirección final del complemento (`StreamLinks`), a la par.
/// - abrir: el motor abre el archivo (conexión, primeros bytes, revisión del archivo).
/// - primer cuadro: de abierto a que suena.
public struct StartupStages: Sendable, Equatable {
    public enum Stage: String, Sendable, CaseIterable { case found = "buscar", chosen = "elegir", link = "enlace", opened = "abrir", playing = "primer cuadro" }
    public private(set) var began: Date?
    public private(set) var marks: [Stage: Date] = [:]
    /// Cómo se llegó a la dirección que se abrió (`StreamLinks.Outcome`).
    public var link: String?
    /// Versiones que no abrieron antes de la que sonó.
    public var retries = 0

    public init(at began: Date? = nil) { self.began = began }

    /// La primera vez que se llega a cada tramo (un reintento no la mueve: su tiempo cae en el siguiente tramo).
    public mutating func mark(_ stage: Stage, at date: Date) {
        guard began != nil, marks[stage] == nil else { return }
        marks[stage] = date
    }

    /// La línea de la bitácora, cuando ya sonó; nil antes (o si no empezó con «Ver»: un cambio de versión, volver a la app).
    public func summary() -> String? {
        guard let began, let end = marks[.playing] else { return nil }
        var last = began, parts: [String] = []
        for stage in Stage.allCases {
            guard let at = marks[stage] else { continue }
            parts.append("\(stage.rawValue) " + String(format: "%.2f", max(0, at.timeIntervalSince(last))))
            last = max(last, at)
        }
        let extra = [link, retries > 0 ? "\(retries) sin abrir" : nil].compactMap { $0 }
        return "arranque: " + parts.joined(separator: " · ") + " · total " + String(format: "%.2f", end.timeIntervalSince(began)) + " s"
            + (extra.isEmpty ? "" : " (" + extra.joined(separator: ", ") + ")")
    }
}

extension PlayerModel {
    /// Las marcas del arranque también como eventos de Instruments (los «signposts» de la categoría «player»).
    nonisolated static let signposts = OSSignposter(subsystem: "mx.iracheta.orbital", category: "player")

    func markStartup(_ stage: StartupStages.Stage) {
        guard startup.began != nil else { return }
        startup.mark(stage, at: clock())
        Self.signposts.emitEvent("arranque", "\(stage.rawValue, privacy: .public)")
        guard stage == .playing else { return }
        startup.retries = failedSources.count
        if let line = startup.summary() { Self.note(line) }
        startup = StartupStages()   // una vez por «Ver»: lo que siga (cambios de versión, volver a la app) no es el arranque
    }

    /// Ya se eligió la versión: su dirección final se empieza a resolver a la par de «dónde ibas» (`StreamLinks`). Solo las que
    /// arrancan al instante: la redirección de una que la nube aún baja es su video de aviso, y ese no se guarda.
    func chose(_ found: Source) {
        markStartup(.chosen)
        guard found.instant, let url = found.playbackURL else { return }
        links.start(url)
    }

    /// La dirección que se abre: la final si ya se resolvió (o va en camino), si no la del complemento.
    func openable(_ url: URL) async -> URL {
        guard url.isFileURL == false, source?.instant == true, source?.playbackURL == url else { return url }
        let (target, how) = await links.playable(url)
        if startup.began != nil { startup.link = how.rawValue }
        return target
    }
}

extension Double {
    /// Redondeo a décimas (los pasos de la sincronía no acumulan 0.30000000000000004).
    func rounded(toPlaces places: Int) -> Double { let f = pow(10, Double(places)); return (self * f).rounded() / f }
}

/// S1 (6 dic): al aparecer Inicio con Wi-Fi, el primero de «Seguir viendo» se deja listo como si abrieras su ficha: se buscan
/// sus versiones (quedan en la caché del buscador), se resuelve el enlace de la que va a sonar y se bajan sus primeros MB
/// (`StreamWarmup`). Solo el primero, una vez por episodio cada `again` s, y nunca con datos móviles. Tocarlo desde Inicio,
/// Mi Media o la ruleta abre con lo ya calentado (la misma caché y el mismo enlace).
@MainActor public enum HomeWarmup {
    /// ¿Va por datos móviles? Lo pone la app al arrancar; sin él no se calienta nada (no gastar datos por error).
    nonisolated public static var isCellular: (@Sendable () -> Bool)? {
        get { isCellularBox.withLock { $0 } }
        set { isCellularBox.withLock { $0 = newValue } }
    }
    nonisolated private static let isCellularBox = OSAllocatedUnfairLock<(@Sendable () -> Bool)?>(initialState: nil)
    /// Lo mismo no se vuelve a calentar antes de esto (Inicio aparece muchas veces).
    public static let again: TimeInterval = 600
    private static var warmed: [String: Date] = [:]

    /// ¿Toca calentar este? (Pura, para las pruebas.)
    static func shouldWarm(_ item: HomeItem, cellular: Bool, last: Date?, now: Date) -> Bool {
        guard !cellular, item.videoID != nil else { return false }
        if let last, now.timeIntervalSince(last) < again { return false }
        return true
    }

    public static func warmFirst(_ items: [HomeItem], services: Services, now: Date = Date()) {
        guard let item = items.first, let videoID = item.videoID else { return }
        let cellular = isCellular?() ?? true
        let key = item.metaID + "|" + videoID
        guard shouldWarm(item, cellular: cellular, last: warmed[key], now: now) else { return }
        if warmed.count > 50 { warmed.removeAll() }
        warmed[key] = now
        let prefs = services.titlePrefs.languages(for: item.metaID, settings: services.appSettings, onCellular: false).prefs
        let resume = services.titlePrefs.resumeChoice(metaID: item.metaID, videoID: videoID)?.source
        let family = services.titlePrefs.lastChoice(metaID: item.metaID)?.binge
        let finder = services.finder
        Task(priority: .utility) {
            guard let found = try? await finder.find(kind: item.kind, videoID: videoID, prefs: prefs, purpose: .watch),
                  let (url, parallel) = PlayerModel.nextToWarm(found, resume: resume, family: family) else { return }
            StreamWarmup.warm(url, parallel: parallel)
        }
    }
}

/// Dónde empezar: lo que dice Trakt, con su espera corta (separado de `PlayerModel.swift` el 7 dic 2026 por su tope).
extension PlayerModel {
    /// El segundo donde empezar. Si Trakt solo dio un porcentaje (sin duración conocida) se empieza en 0 y se busca ese punto
    /// cuando el motor diga cuánto dura (`seekToPendingResume`).
    /// S4 (6 dic): a Trakt se le espera a lo más `resumeWaitLimit` (un archivo descargado, nada); si tarda, se abre con lo de
    /// este teléfono y, cuando conteste, se salta a su punto (`applyLateResume`).
    func resumeStart(_ resume: Task<ResumePoint, Never>?, request: PlayRequest, generation mine: Int) async -> Double {
        guard let resume else { return 0 }
        let limit = request.localFile != nil ? PlaybackRules.resumeWaitLimitLocalFile : PlaybackRules.resumeWaitLimit
        if let point = await ResumeWait.value(of: resume, within: limit) {
            pendingResumeFraction = point.fraction
            return point.seconds
        }
        let local = watch.localResumePoint(metaID: request.metaID, videoID: request.videoID)
        Self.note("dónde ibas: Trakt tarda más de \(limit) s; abre con lo de aquí")
        pendingResumeFraction = local.fraction
        Task { [weak self] in
            let late = await resume.value
            await self?.applyLateResume(late, opened: local, generation: mine)
        }
        return local.seconds
    }

    /// Trakt contestó después de abrir: si dice otro punto, se salta ahí (una vez, con el mismo mecanismo de la fracción).
    func applyLateResume(_ late: ResumePoint, opened: ResumePoint, generation mine: Int) async {
        guard mine == generation, !closing, late != opened else { return }
        if let fraction = late.fraction { pendingResumeFraction = fraction; pendingResumeSeconds = nil }
        else if abs(late.seconds - opened.seconds) > PlaybackRules.lateResumeMinJump { pendingResumeSeconds = late.seconds; pendingResumeFraction = nil }
        else { return }
        Self.note("dónde ibas: Trakt llegó tarde; se salta a su punto")
        if snapshot.duration > 0, snapshot.state == .playing || snapshot.state == .paused { await seekToPendingResume(snapshot) }
    }
}

import Foundation

/// SL-1 (Fernando, 11 dic 2026: «se está trabando el video»; la TV ya lo hacía, `playback.too_slow`): una versión que se
/// detiene a esperar el búfer `waits` veces en `window` segundos, bajando a menos de `mbps`, es lenta y se cambia sola por otra
/// en el mismo idioma y en el mismo segundo. Una vez por video: si la otra también va lenta, es tu internet. Si no hay otra
/// en tu idioma, se queda la que va (por lenta nunca se cambia de idioma). Las mismas cifras que la TV.
public enum SlowVersion {
    public static let waits = 3
    public static let window: TimeInterval = 120
    public static let mbps: Double = 2
    /// Una espera más corta que esto es el motor parpadeando, no el video trabado.
    public static let minimumWait: TimeInterval = 0.5
    /// Lo que pasa justo después de un salto (lo pediste tú) no cuenta como espera.
    public static let afterSeek: TimeInterval = 3
    /// La velocidad se mide con lo bajado en este tramo (lo más reciente).
    public static let speedWindow: TimeInterval = 10
    /// Lo más que se espera la lista de versiones fresca (los enlaces de Real-Debrid caducan) antes de cambiar con la que hay.
    public static let refreshLimit: TimeInterval = 8

    /// ¿Esta versión va tan lenta que conviene otra? Las esperas recientes y la velocidad a la que baja (sin saberla, no).
    public static func tooSlow(waits: [Date], now: Date, mbps: Double?) -> Bool {
        guard let mbps, mbps.isFinite else { return false }
        return recent(waits, now: now).count >= Self.waits && mbps < Self.mbps
    }

    /// Las esperas que siguen dentro de la ventana.
    public static func recent(_ waits: [Date], now: Date) -> [Date] {
        waits.filter { now.timeIntervalSince($0) <= window && $0 <= now }
    }

    /// Megabits por segundo con lo bajado en los últimos `speedWindow` segundos (cada muestra: cuándo y cuántos bytes llevaba
    /// el motor). nil si no hay dos muestras a más de un segundo, si no llegó nada nuevo, o si el contador volvió a empezar.
    public static func mbps(_ samples: [(at: Date, bytes: Int)], now: Date) -> Double? {
        guard let last = samples.last, let first = samples.first(where: { now.timeIntervalSince($0.at) <= speedWindow }) else { return nil }
        let seconds = last.at.timeIntervalSince(first.at)
        // Sin un byte nuevo en el tramo no hay dato (el contador no se movió: AirPlay, otro motor), no «0 Mbps».
        guard seconds >= 1, last.bytes > first.bytes else { return nil }
        return Double(last.bytes - first.bytes) * 8 / seconds / 1_000_000
    }

    /// ¿Esta versión suena en `language`? Lo comprobado manda (las pistas que se vieron al abrirla); si no, lo que dice su
    /// nombre, su sitio o el original (sin nada, inglés, como la TV); nunca un «tal vez». «es-419» es solo latino; «es» o «en», cualquier variante de ese idioma.
    public static func speaks(_ source: Source, language: String, checked: [AudioLanguage]?) -> Bool {
        func same(_ code: String) -> Bool { code == language || (language.count == 2 && code.split(separator: "-").first.map(String.init) == language) }
        if let checked { return checked.contains { same($0.code) } }
        return source.audio.contains { $0.evidence.solid && same($0.code) }
    }

    /// La otra versión: la primera de la lista (ya va en el orden de la recomendación) que no es esta ni su mismo archivo, no
    /// falló, abre en el iPhone, arranca al instante (nunca le pide otra descarga a Real-Debrid), es del título y suena en
    /// `language`. nil: no hay, y se queda la que va.
    public static func alternative(_ choices: [Source], current: Source, language: String, skip: Set<Int>,
                                   checked: (String) -> [AudioLanguage]?) -> Source? {
        let currentURL = current.playbackURL
        let currentFile = fileName(current)
        return choices.first { choice in
            guard choice.index != current.index, choice.key != current.key, !skip.contains(choice.index), let url = choice.playbackURL, url != currentURL,
                  currentFile == nil || fileName(choice) != currentFile,
                  choice.instant, !choice.isOtherTitle, !choice.tags.contains("CAM"), !choice.tags.contains("Tráiler") else { return false }
            return speaks(choice, language: language, checked: checked(choice.key))
        }
    }

    static func fileName(_ source: Source) -> String? {
        source.stream["behaviorHints"]?["filename"]?.string.map { $0.lowercased() }.flatMap { $0.isEmpty ? nil : $0 }
    }
}

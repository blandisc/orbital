import Foundation

/// SU-A (Fernando, 7 dic 2026): lo mismo que la TV hace con ST2 (`orbital/player/subsync.py`), en el iPhone. Un subtítulo
/// bajado de internet se pone a tiempo solo: se oye dónde hay voz, se compara con los tiempos de las frases y se busca el
/// retraso fijo que mejor empata. Las reglas y los números son los de la TV, uno por uno (los dos leen
/// `tests/fixtures/subsync/casos.json`). Lógica pura: sin AVFoundation, se prueba en Linux.
public enum SubtitleAutoSync {
    public static let step = 0.1          // s por casilla
    public static let maxOffset = 30.0    // s que se corrige como mucho hacia cada lado
    /// 1A (Fernando, 7 dic 2026): se busca más allá de lo que se corrige, para reconocer un desfase fuera de rango. Si el
    /// mejor empate cae fuera de ±`maxOffset` o en la orilla de la búsqueda, no se toca nada (antes, con 40 s de desfase,
    /// dejaba un ajuste a medias de +26,3 s).
    public static let searchOffset = 45.0
    public static let edge = 1.0          // s: un empate a menos de esto de la orilla de la búsqueda no se cree
    public static let listen = 150.0      // s de video oído seguido antes de decidir
    public static let giveUp = 900.0      // s reales sin poder decidir: se deja como venía
    public static let minShift = 0.4      // s: menos que esto ya se ve a tiempo
    public static let minCues = 20        // frases dentro de lo oído, para que el empate valga
    public static let minGain = 0.15      // cuánto mejor que como venía (parte del total)

    /// Un rato (inicio, fin) en segundos de la película.
    public struct Span: Equatable, Sendable {
        public var start: Double, end: Double
        public init(_ start: Double, _ end: Double) { self.start = start; self.end = end }
    }

    /// Las frases de un .srt / .vtt: (inicio, fin) en s.
    public static func cues(_ text: String) -> [Span] {
        let regex = #/(\d{1,2}):(\d{2}):(\d{2})[,.](\d{1,3})\s*-->\s*(\d{1,2}):(\d{2}):(\d{2})[,.](\d{1,3})/#
        func secs(_ h: Substring, _ m: Substring, _ s: Substring, _ ms: Substring) -> Double {
            Double(Int(h) ?? 0) * 3600 + Double(Int(m) ?? 0) * 60 + Double(Int(s) ?? 0)
                + Double(Int(String(ms).padding(toLength: 3, withPad: "0", startingAt: 0)) ?? 0) / 1000
        }
        return text.matches(of: regex).compactMap { m in
            let o = m.output
            let s = secs(o.1, o.2, o.3, o.4), e = secs(o.5, o.6, o.7, o.8)
            return e > s ? Span(s, e) : nil
        }
    }

    /// El retraso (s, lo que se suma a la sincronía) con que las frases caen mejor sobre la voz oída en `heard`, y cuánto
    /// mejor que sin moverlo (0–1). nil si no hay con qué decidir. Igual que `best_offset` de la TV.
    public static func bestOffset(speech: [Span], heard: Span, subs: [Span], maxOffset: Double = searchOffset) -> (shift: Double, gain: Double)? {
        let lo = heard.start, hi = heard.end
        guard hi - lo >= 30 else { return nil }
        let n = Int((hi - lo) / step) + 1
        var voice = [Int](repeating: 0, count: n)
        for s in speech {
            let a = max(0, Int((s.start - lo) / step)), b = min(n, Int((s.end - lo) / step) + 1)
            if a < b { for i in a..<b { voice[i] = 1 } }
        }
        var prefix = [0]
        prefix.reserveCapacity(n + 1)
        for v in voice { prefix.append(prefix[prefix.count - 1] + v) }
        func voiced(_ a: Double, _ b: Double) -> (Int, Int) {
            let i = max(0, Int((a - lo) / step)), j = min(n, Int((b - lo) / step))
            return j > i ? (prefix[j] - prefix[i], j - i) : (0, 0)
        }
        let inside = subs.filter { lo - maxOffset < $0.start && $0.start < hi + maxOffset }
        guard inside.count >= minCues else { return nil }
        func score(_ d: Double) -> Int {
            inside.reduce(0) { total, c in let (v, t) = voiced(c.start + d, c.end + d); return total + 2 * v - t }
        }
        let steps = Int(maxOffset / step)
        var best = -steps, bestScore = Int.min, zero = 0
        for k in -steps...steps {
            let s = score(Double(k) * step)
            if k == 0 { zero = s }
            if s > bestScore { bestScore = s; best = k }   // el primero que empata gana, como `max` de Python
        }
        let span = max(1, inside.reduce(0) { $0 + voiced($1.start, $1.end).1 })
        return ((Double(best) * step * 10).rounded() / 10, Double(bestScore - zero) / Double(span))
    }

    /// Lo que se hace con lo encontrado: el retraso, o nil si no se toca (ya va a tiempo o el empate no es claro).
    public static func decide(_ found: (shift: Double, gain: Double)?) -> Double? {
        guard let found, abs(found.shift) >= minShift, found.gain >= minGain,
              abs(found.shift) <= maxOffset, abs(found.shift) < searchOffset - edge else { return nil }
        return found.shift
    }
}

/// La voz a partir del volumen: lo equivalente al `silencedetect noise=-32dB d=0.35` de la TV. Se mide el volumen (RMS en
/// dBFS) por ventanas; un silencio cuenta si dura al menos 0,35 s por debajo de −32 dB, y lo demás es voz.
public struct VoiceDetector: Sendable {
    public static let thresholdDB: Float = -32
    public static let minSilence = 0.35
    public static let window = 0.02   // s por ventana de volumen
    public let sampleRate: Double
    public private(set) var speech: [SubtitleAutoSync.Span] = []
    private var voiceFrom: Double?
    private var quietSince: Double?
    private var silent = false
    private var pending: [Float] = []
    private var pendingTime: Double?

    public init(sampleRate: Double = 48_000) { self.sampleRate = sampleRate }

    /// El volumen de unas muestras, en dBFS (−∞ si son silencio digital).
    public static func dbfs(_ samples: ArraySlice<Float>) -> Float {
        guard !samples.isEmpty else { return -.infinity }
        var sum: Float = 0
        for x in samples { sum += x * x }
        let rms = (sum / Float(samples.count)).squareRoot()
        return rms > 0 ? 20 * log10(rms) : -.infinity
    }

    /// Unas muestras seguidas que empiezan en `time` (s de la película).
    public mutating func feed(_ samples: [Float], at time: Double) {
        if pendingTime == nil { pendingTime = time }
        if voiceFrom == nil && !silent { voiceFrom = time }
        pending.append(contentsOf: samples)
        let size = max(1, Int(sampleRate * Self.window))
        var offset = 0
        while pending.count - offset >= size, let t = pendingTime {
            let loud = Self.dbfs(pending[offset..<offset + size]) >= Self.thresholdDB
            step(loud: loud, at: t, end: t + Double(size) / sampleRate)
            pendingTime = t + Double(size) / sampleRate
            offset += size
        }
        pending.removeFirst(offset)
    }

    private mutating func step(loud: Bool, at t: Double, end: Double) {
        if loud {
            if silent { voiceFrom = t; silent = false }   // se acabó un silencio: la voz empieza aquí
            quietSince = nil
            if voiceFrom == nil { voiceFrom = t }
            return
        }
        if quietSince == nil { quietSince = t }
        if !silent, let q = quietSince, end - q >= Self.minSilence - 1e-9 {   // ya es silencio de verdad (empezó en `q`)
            if let v = voiceFrom, q > v { speech.append(.init(v, q)) }
            voiceFrom = nil; silent = true
        }
    }
}

/// Una escucha completa (como `listen_and_fix` de la TV, sin el reproductor): se le da el audio que va sonando y dice cuándo
/// decidió. Si adelantas o regresas, vuelve a empezar; se rinde a los 15 minutos reales.
public struct SubtitleSyncListener: Sendable {
    public enum Outcome: Equatable, Sendable {
        case fix(Double)   // ponerle este retraso
        case inSync        // ya iba a tiempo: no se toca
        case unsure        // no pudo decidir (se rindió o no hubo voz suficiente)
    }
    public let subs: [SubtitleAutoSync.Span]
    private var ears: VoiceDetector
    private var start: Double?
    private var last: Double?
    private var began: Double?

    public init(subtitle text: String, sampleRate: Double = 48_000) {
        subs = SubtitleAutoSync.cues(text)
        ears = VoiceDetector(sampleRate: sampleRate)
    }

    /// Hay con qué intentarlo (un subtítulo con muy pocas frases no se toca, como en la TV).
    public var usable: Bool { subs.count >= SubtitleAutoSync.minCues }
    /// Cuánto lleva oído seguido, de 0 a 1 (para la raya de avance).
    public var progress: Double {
        guard let start, let last else { return 0 }
        return min(1, max(0, (last - start) / SubtitleAutoSync.listen))
    }

    /// Un trozo de audio mono: sus muestras, dónde empieza en la película, si no sigue al anterior y la hora real (`now`, s).
    public mutating func feed(_ samples: [Float], at time: Double, discontinuity: Bool, now: Double, sampleRate: Double? = nil) -> Outcome? {
        if began == nil { began = now }
        if let sampleRate, sampleRate != ears.sampleRate { ears = VoiceDetector(sampleRate: sampleRate); start = nil; last = nil }
        if let b = began, now - b >= SubtitleAutoSync.giveUp { return .unsure }
        // Adelantaste o regresaste (como la TV: más de 3 s adelante o hacia atrás). Un traslape mínimo entre trozos del motor
        // (redondeo de sus tiempos) no es regresar.
        if discontinuity || (last.map { !(-0.25...3).contains(time - $0) } ?? false) { restart() }
        if start == nil { start = time }
        ears.feed(samples, at: time)
        last = time + Double(samples.count) / ears.sampleRate
        guard let start, let last, last - start >= SubtitleAutoSync.listen else { return nil }
        let found = SubtitleAutoSync.bestOffset(speech: ears.speech, heard: .init(start, last), subs: subs)
        guard let found else { restart(); return nil }   // una parte sin diálogo: se oye otro rato
        if let shift = SubtitleAutoSync.decide(found) { return .fix(shift) }
        return abs(found.shift) < SubtitleAutoSync.minShift && found.gain < SubtitleAutoSync.minGain ? .inSync : .unsure
    }

    private mutating func restart() {
        ears = VoiceDetector(sampleRate: ears.sampleRate); start = nil; last = nil
    }
}

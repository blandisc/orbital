import Foundation

/// RS-A (Fernando, 3 dic 2026: «una cosa es que se vea bonito y otra que el motor recomiende relevante»): el Índice de
/// relevancia, de 0 a 100. Responde una sola pregunta: ¿lo que Orbital te pone enfrente es lo que terminas viendo?
///
/// - 50 % examen con tu historial (`backtest`): se esconden tus últimos 30 días, el motor recomienda con lo de antes y se
///   cuenta cuántos de sus 10 primeros terminaste viendo, guardando o calificando alto.
/// - 30 % uso real (`RelevanceLog`, solo en el iPhone): de cada recomendación que viste, cuántas tocaste y a cuántas les diste play.
/// - 20 % pocos «No me interesa».
/// Aparte, la frescura: cuánto de lo que ves cada día es nuevo para ti. Lo que falte (sin Trakt, sin uso aún) no cuenta y
/// los demás pesos se reparten.
public struct RelevanceIndex: Sendable, Equatable {
    public var backtest: Double?
    public var use: Double?
    public var keep: Double?
    public var freshness: Double?

    public static let weights = (backtest: 0.5, use: 0.3, keep: 0.2)

    public init(backtest: Double? = nil, use: Double? = nil, keep: Double? = nil, freshness: Double? = nil) {
        self.backtest = backtest; self.use = use; self.keep = keep; self.freshness = freshness
    }

    /// 0 a 100, o nil si todavía no hay nada que medir.
    public var score: Int? {
        let parts: [(Double?, Double)] = [(backtest, Self.weights.backtest), (use, Self.weights.use), (keep, Self.weights.keep)]
        let present = parts.compactMap { value, weight in value.map { (min(max($0, 0), 1), weight) } }
        let total = present.reduce(0) { $0 + $1.1 }
        guard total > 0 else { return nil }
        return Int((present.reduce(0) { $0 + $1.0 * $1.1 } / total * 100).rounded())
    }

    /// El examen: de las `top` primeras recomendaciones de cada semilla anterior al corte, qué parte acertó con lo que pasó
    /// después (visto, guardado o calificado alto). Una semilla sin recomendaciones no cuenta.
    public static func backtest(recommendations: [[String]], hits: Set<String>, top: Int = 10) -> Double? {
        let lists = recommendations.map { Array($0.prefix(top)) }.filter { !$0.isEmpty }
        guard !lists.isEmpty, !hits.isEmpty else { return nil }
        // Acierto por lista: ¿al menos uno de sus diez? (con una sola lista larga, la proporción sería injustamente baja).
        let scored = lists.map { list in list.contains(where: hits.contains) ? 1.0 : 0.0 }
        return scored.reduce(0, +) / Double(scored.count)
    }
}

/// Lo que pasa con las recomendaciones en este aparato: se cuenta aquí y no sale de él.
public struct RelevanceLog: Codable, Sendable, Equatable {
    public var shown = 0, tapped = 0, played = 0, dismissed = 0
    /// Frescura: de lo mostrado al abrir una fila, cuánto no se había mostrado antes.
    public var freshShown = 0, firstShown = 0
    public var seen: Set<String> = []

    public init() {}

    static let key = "relevance:log"
    /// Con menos que esto, el uso todavía no dice nada.
    public static let minimumShown = 30

    public static func load(_ kv: KeyValueStore) -> RelevanceLog {
        guard let data = kv.data(key) else { return RelevanceLog() }
        do { return try JSONDecoder().decode(RelevanceLog.self, from: data) } catch {
            Log.storage.error("relevancia: la cuenta guardada no se pudo leer; empieza de cero: \(error.localizedDescription)")
            return RelevanceLog()
        }
    }
    public func save(_ kv: KeyValueStore) {
        do { kv.set(Self.key, data: try JSONEncoder().encode(self)) } catch {
            Log.storage.error("relevancia: la cuenta no se pudo guardar: \(error.localizedDescription)")
        }
    }

    /// Una fila se abrió con estos títulos al frente.
    public mutating func show(_ imdbs: [String]) {
        shown += imdbs.count
        firstShown += imdbs.count
        freshShown += imdbs.filter { !seen.contains($0) }.count
        seen.formUnion(imdbs)
    }
    public mutating func tap() { tapped += 1 }
    public mutating func play() { played += 1 }
    public mutating func dismiss() { dismissed += 1 }

    /// Uso: tocar cuenta la mitad, dar play la otra mitad (cada uno contra lo mostrado, con techo realista de 1 en 10).
    public var use: Double? {
        guard shown >= Self.minimumShown else { return nil }
        let rate = { (n: Int) in min(Double(n) / Double(shown) / 0.1, 1) }
        return (rate(tapped) + rate(played)) / 2
    }
    /// Pocos descartes: 1 menos la proporción de descartes sobre lo tocado o descartado.
    public var keep: Double? {
        let acted = tapped + dismissed
        return acted == 0 ? nil : 1 - Double(dismissed) / Double(acted)
    }
    public var freshness: Double? { firstShown == 0 ? nil : Double(freshShown) / Double(firstShown) }
}

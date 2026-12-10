import Foundation

/// V2 (Fernando, 13 nov 2026: «vamos con B2»): **el canal no desordena tu serie, pero lo que dejaste a medias siempre se puede
/// retomar.** Un episodio de un canal de Inicio o de la ruleta de Los Simpson que cortas a la mitad sale en «Seguir viendo»
/// («T15 E12 · quedan 12 min») y la ficha ofrece continuarlo; al terminarlo (ahí o desde la ficha) o quitarlo, la serie vuelve
/// a donde ibas en tu orden, sin un «siguiente: T15 E13». El que ves completo queda visto (aquí y en Trakt), sin mover nada.
///
/// Cómo: el título guarda UN solo «dónde vas» (`videoID`, `position`, `nextUp`). El canal lo ocupa con su episodio a medias y
/// aparta el de antes en `detour.before`; terminar o quitar ese episodio lo regresa.
public struct ChannelDetour: Sendable, Equatable, Codable {
    /// El episodio del canal que dejaste a medias más reciente (el que ocupa «dónde vas» del título).
    public var videoID: String
    /// Dónde ibas en tu orden antes del canal.
    public var before: Spot
    /// Otros episodios del canal que también dejaste a medias, el más reciente primero (10 dic 2026: con la ruleta de Los
    /// Simpson cada uno sale en «Seguir viendo»; antes el nuevo borraba al anterior). Junto con `videoID`, a lo más
    /// `LibraryEntry.channelKeep`.
    public var others: [Spot] = []

    public init(videoID: String, before: Spot, others: [Spot] = []) {
        self.videoID = videoID; self.before = before; self.others = others
    }

    /// Lo guardado antes (un solo desvío, sin `others`) se lee como una lista de uno.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: Keys.self)
        videoID = try c.decode(String.self, forKey: .videoID); before = try c.decode(Spot.self, forKey: .before)
        others = try c.decodeIfPresent([Spot].self, forKey: .others) ?? []
    }
    enum Keys: String, CodingKey { case videoID, before, others }

    /// Un «dónde vas» completo de `LibraryEntry`.
    public struct Spot: Sendable, Equatable, Codable {
        public var videoID: String?
        public var position: Double
        public var duration: Double
        public var fraction: Double?
        public var updatedAt: Double
        public var nextUp: Bool
        public var hiddenAt: Double?
    }
}

extension LibraryEntry {
    /// Menos que esto visto de un canal (zapear) no lo pone en «Seguir viendo» ni aparta tu orden.
    public static let channelMinWatched = PlaybackRules.minWatchedToSave

    var spot: ChannelDetour.Spot {
        .init(videoID: videoID, position: position, duration: duration, fraction: fraction, updatedAt: updatedAt, nextUp: nextUp, hiddenAt: hiddenAt)
    }

    mutating func restore(_ s: ChannelDetour.Spot) {
        videoID = s.videoID; position = s.position; duration = s.duration; fraction = s.fraction
        updatedAt = s.updatedAt; nextUp = s.nextUp; hiddenAt = s.hiddenAt
    }

    /// ¿El canal puso justo el episodio que te tocaba en tu orden (el siguiente, o el que ibas a medias)? Entonces cuenta como
    /// verlo en orden: al terminarlo, la serie pasa al que sigue.
    public func isYourTurn(_ video: String) -> Bool { detour == nil && videoID == video && (nextUp || position > 0) }

    /// Cuántos episodios del canal a medias se guardan por serie (los más recientes).
    public static let channelKeep = 3

    /// ¿Es uno de los episodios del canal que dejaste a medias?
    public func isChannelEpisode(_ video: String) -> Bool {
        guard let detour else { return false }
        return detour.videoID == video || detour.others.contains { $0.videoID == video }
    }

    /// Un episodio del canal a medias: ocupa «dónde vas» y aparta tu orden (el de antes del primer desvío, no otro del canal).
    /// El que ocupaba «dónde vas» (si era del canal) pasa a `others`: cada uno sale aparte en «Seguir viendo».
    /// `watched`: segundos que llevas vistos de ese episodio; si zapeaste (menos de `channelMinWatched`) y no lo venías viendo,
    /// no cambia nada.
    public mutating func channelProgress(videoID video: String, position: Double, duration: Double, watched: Double, at: Double) {
        let continuing = isChannelEpisode(video)
        guard continuing || watched >= Self.channelMinWatched else { return }
        var d = detour ?? ChannelDetour(videoID: video, before: spot)
        if detour != nil, d.videoID != video, videoID == d.videoID { d.others.insert(spot, at: 0) }
        d.others.removeAll { $0.videoID == video }
        d.others = Array(d.others.sorted { $0.updatedAt > $1.updatedAt }.prefix(Self.channelKeep - 1))
        d.videoID = video
        videoID = video; self.position = position; self.duration = duration; fraction = nil
        nextUp = false; hiddenAt = nil; updatedAt = at; channelAt = max(channelAt ?? 0, at)
        detour = d
    }

    /// Terminaste un episodio del canal: queda visto y sale de «Seguir viendo» solo ese. Si no queda ninguno, vuelves a tu
    /// orden de antes. Tu orden no pasa al que le sigue.
    public mutating func channelFinished(videoID video: String, at: Double) {
        seen.insert(video); channelAt = max(channelAt ?? 0, at)
        dropChannel(video)
    }

    mutating func channelFinished(videoID video: String, at: Double, restoring d: ChannelDetour?) {
        detour = d
        channelFinished(videoID: video, at: at)
    }

    /// Saca un episodio del canal de la lista: si era el de «dónde vas», lo ocupa el siguiente más reciente o, si no queda
    /// ninguno, tu orden de antes.
    mutating func dropChannel(_ video: String) {
        guard var d = detour else { return }
        if d.videoID == video {
            if let next = d.others.first {
                d.others.removeFirst(); d.videoID = next.videoID ?? video
                restore(next); detour = d
            } else { restore(d.before); detour = nil }
        } else {
            d.others.removeAll { $0.videoID == video }; detour = d
        }
    }

    /// «Quitar de Seguir viendo» con un episodio del canal a medias: sale solo ese (`videoID`; nil = el de «dónde vas»).
    /// Si no queda ninguno, vuelves a tu orden de antes.
    public mutating func dismissDetour(videoID video: String? = nil) {
        guard let d = detour else { return }
        dropChannel(video ?? d.videoID)
    }

    /// Los otros episodios del canal a medias, cada uno como su propio «Seguir viendo».
    public var channelWatchables: [Watchable] {
        guard let d = detour, !hidden else { return [] }
        return d.others.compactMap { s in
            var e = self; e.restore(s); e.detour = nil
            guard e.inContinue else { return nil }
            return e.watchable
        }
    }

    /// Una reproducción a medias que llegó de Trakt (otro aparato): si es de un episodio del canal, lo actualiza; si no,
    /// mueve tu orden de antes. La lista del canal no se borra.
    mutating func traktPlayback(videoID video: String, position: Double, duration: Double, fraction: Double?, at: Double) -> Bool {
        guard var d = detour, d.videoID != video else { return false }
        if let i = d.others.firstIndex(where: { $0.videoID == video }) {
            d.others[i].position = position; d.others[i].duration = duration; d.others[i].fraction = fraction
            d.others[i].updatedAt = at; d.others[i].hiddenAt = nil
        } else {
            d.before = .init(videoID: video, position: position, duration: duration, fraction: fraction, updatedAt: at, nextUp: false, hiddenAt: nil)
        }
        detour = d
        return true
    }
}

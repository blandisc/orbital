import Foundation

/// La firma de las apps de Switch que arma tu Mac (2e, 14 dic 2026): el certificado «Apple Development» del equipo
/// B7KRCF776Z vence el 13 jun 2027 y, con él, esas apps dejan de abrir. Orbital avisa un mes antes en Ajustes › Juegos.
/// Al renovarlo, se cambia aquí la fecha.
public enum SwitchSigning {
    public static let expires: Date = {
        var c = DateComponents(); c.year = 2027; c.month = 6; c.day = 13
        return Calendar(identifier: .gregorian).date(from: c) ?? .distantFuture
    }()
    public static let warnAhead: TimeInterval = 30 * 86_400

    public enum Notice: Equatable, Sendable { case soon, expired }

    /// 7 (revisión del 14 dic 2026): solo si tu Mac te armó al menos un juego (`builtByMac`). Si el último lo armó después de
    /// que venciera (`lastBuilt`), ya va con el certificado nuevo: no se queda avisando para siempre.
    public static func notice(now: Date = .now, expires: Date = expires, builtByMac: Bool = true, lastBuilt: Date? = nil) -> Notice? {
        guard builtByMac else { return nil }
        if let lastBuilt, lastBuilt >= expires { return nil }
        if now >= expires { return .expired }
        return now >= expires.addingTimeInterval(-warnAhead) ? .soon : nil
    }
}

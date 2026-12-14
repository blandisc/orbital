import Foundation

/// DL-3 (2 dic 2026): los guardados rápidos de un juego que se juega dentro. Un momento exacto del juego (el estado del
/// emulador) con su foto, para volver ahí desde la pausa. Viven en `estados/` junto al ROM y no van a la TV: su emulador
/// es otro y no los abre; la partida del juego (`.sav`) sí va. MO-B (Fer, 3 dic 2026): una colección de hasta `keep` por
/// juego; la pausa muestra los últimos `inPause` y «Todos» abre el resto. Al guardar con la colección llena se borra el más
/// viejo (y se avisa).
public enum InsideStates {
    public static let folder = "estados"
    public static let keep = 12
    /// Los que se ven en la fila de la pausa.
    public static let inPause = 3
    /// Los huecos que completan la fila de la pausa: nunca negativo (con 4 momentos o más, ninguno; antes `inPause - count`
    /// daba un rango al revés y la app se cerraba al guardar el 4.º, 14 dic 2026).
    public static func pauseGaps(_ count: Int) -> Int { max(0, inPause - count) }

    /// Un guardado: el estado, su foto y cuándo se tomó (sale del nombre, que es el momento en milisegundos).
    public struct Slot: Equatable, Sendable, Identifiable {
        public let state: URL
        public let photo: URL
        public let date: Date
        public var id: URL { state }
    }

    /// Los guardados que hay en la carpeta, el más nuevo primero. Ignora lo que no tenga nombre de momento.
    public static func slots(in files: [URL]) -> [Slot] {
        files.compactMap { url -> Slot? in
            guard url.pathExtension == "state", let ms = Int64(url.deletingPathExtension().lastPathComponent) else { return nil }
            return Slot(state: url, photo: url.deletingPathExtension().appendingPathExtension("jpg"),
                        date: Date(timeIntervalSince1970: Double(ms) / 1000))
        }
        .sorted { $0.date > $1.date }
    }

    /// El nombre (sin extensión) de un guardado tomado en `date`.
    public static func name(at date: Date) -> String { String(Int64((date.timeIntervalSince1970 * 1000).rounded())) }

    /// Los que sobran después de guardar uno nuevo: los más viejos, pasando de `keep`.
    public static func extra(_ slots: [Slot]) -> [Slot] { Array(slots.dropFirst(keep)) }

    /// ¿Guardar uno más borra el más viejo? (para avisarlo antes de que pase).
    public static func full(_ slots: [Slot]) -> Bool { slots.count >= keep }

    /// MO-B: antes de volver a un momento, dónde ibas («Deshacer» regresa aquí). No es un momento de la lista.
    public static let beforeReturn = "antes-de-volver"

    // MARK: Pausa rápida (pedido de Fer, 2 dic 2026: «que se quede congelado hasta que vuelves a entrar»)

    /// El instante exacto en que dejaste el juego (al volver a Orbital o al mandar la app a segundo plano). No es un
    /// guardado de la lista (su nombre no es un momento) y se reemplaza cada vez.
    public static let resume = "continuar"

    /// ¿Al abrir se sigue desde ese instante? Solo si la partida (`.sav`) es la misma que había al dejarlo: el instante se
    /// marca con la fecha de la partida, y si la TV trajo una más nueva, manda la partida (no se pisa avance de la TV).
    /// Sin partida (un juego que nunca guardó), sí.
    public static func resumes(saveDate: Date?, resumeDate: Date) -> Bool {
        guard let saveDate else { return true }
        return abs(saveDate.timeIntervalSince(resumeDate)) < 1
    }

    /// La huella de la partida con que se marcó el instante (`continuar.huella`, junto a `continuar.state`; séptima revisión
    /// del 14 dic 2026): la base en silencio reescribe los mismos bytes con otra fecha, y con la fecha sola se borraba la
    /// pausa rápida.
    public static let resumeFingerprint = PartidaDelMotor.extensionDeHuella

    /// ¿Se sigue desde el instante? Con huella, si la partida es la misma por dentro (sin partida, sí). Sin huella (los
    /// instantes de antes), por la fecha, como siempre.
    public static func resumes(saveDate: Date?, resumeDate: Date, save: Data?, fingerprint: String?) -> Bool {
        guard let fingerprint else { return resumes(saveDate: saveDate, resumeDate: resumeDate) }
        guard let save else { return true }
        return PartidaDelMotor.huella(save) == fingerprint
    }

    /// Marca el instante con la partida que hay ahora: su fecha y su huella. La huella de antes se borra primero, también si
    /// no hay partida o algo falla (una huella vieja junto a un instante nuevo lo descartaría). true si quedó marcado.
    @discardableResult
    public static func stampResume(_ instant: URL, fingerprint: URL, save: URL) -> Bool {
        let fm = FileManager.default
        guard removeIfPresent(fingerprint), let date = modified(save) else { return false }
        do {
            try fm.setAttributes([.modificationDate: date], ofItemAtPath: instant.path)
            let datos = try Data(contentsOf: save)
            try Data(PartidaDelMotor.huella(datos).utf8).write(to: fingerprint, options: .atomic)
            return true
        } catch { return false }
    }

    /// ¿Se sigue desde el instante? Si no (la TV trajo otra partida), se borran el instante y su huella. Una partida que
    /// existe pero no se puede leer se decide por la fecha, como los instantes de antes (octava revisión del 14 dic 2026).
    public static func keepsResume(_ instant: URL, fingerprint: URL, save: URL) -> Bool {
        guard let date = modified(instant) else { return false }
        var datos: Data?
        var huella = contents(fingerprint).map { String(decoding: $0, as: UTF8.self) }
        if FileManager.default.fileExists(atPath: save.path) {
            datos = contents(save)
            if datos == nil { huella = nil }
        }
        if resumes(saveDate: modified(save), resumeDate: date, save: datos, fingerprint: huella) { return true }
        _ = removeIfPresent(instant)
        _ = removeIfPresent(fingerprint)
        return false
    }

    private static func contents(_ url: URL) -> Data? {
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        do { return try Data(contentsOf: url) } catch { return nil }
    }

    private static func modified(_ url: URL) -> Date? {
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        do { return try FileManager.default.attributesOfItem(atPath: url.path)[.modificationDate] as? Date } catch { return nil }
    }

    /// Borra si existe; false si existía y no se pudo.
    private static func removeIfPresent(_ url: URL) -> Bool {
        guard FileManager.default.fileExists(atPath: url.path) else { return true }
        do { try FileManager.default.removeItem(at: url); return true } catch { return false }
    }
}

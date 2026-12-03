import Foundation

/// Las fechas ISO 8601 («2026-10-23T02:00:00.000Z», con o sin milésimas, o solo el día), con formateadores creados UNA vez.
/// Regla del repo (21 nov 2026): nunca `ISO8601DateFormatter()` por llamada. Crear uno arranca ICU y gasta mucha pila; la
/// ficha de una serie armaba dos en cada dibujo y, al girar el iPhone a horizontal, la app se cerró por pila agotada (2436).
/// `ISO8601DateFormatter` es seguro entre hilos. `ISODatesRuleTests` vigila que nadie vuelva a crearlos sueltos.
public enum ISODates {
    nonisolated(unsafe) public static let precise: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()
    nonisolated(unsafe) public static let plain = ISO8601DateFormatter()
    /// Solo el día («2026-10-23»).
    nonisolated(unsafe) public static let day: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withFullDate]
        return f
    }()

    /// Un día del calendario («2026-10-23», o el día de «2026-10-23T00:00:00.000Z») a mediodía en tu zona: es ese día al
    /// enseñarlo y al mandarlo. Leído como medianoche UTC, en México salía el día anterior (Letterboxd y «El día que salió»,
    /// revisión del 28 nov 2026). Lo vigila `DesignRulesTests.testCalendarDaysAreReadInYourTimeZone`.
    public static func localDay(_ text: String, calendar: Calendar = .current) -> Date? {
        let parts = text.prefix(10).split(separator: "-").compactMap { Int($0) }
        guard text.count >= 10, parts.count == 3 else { return nil }
        return calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2], hour: 12))
    }

    /// El número de día en tu calendario (cambia a tu medianoche, no a las 18:00 de México como el día UTC).
    public static func dayNumber(_ date: Date, calendar: Calendar = .current) -> Int {
        let offset = Double(calendar.timeZone.secondsFromGMT(for: date))
        return Int(floor((date.timeIntervalSince1970 + offset) / 86400))
    }

    /// Con milésimas o sin ellas. La forma de siempre («2026-10-23T02:00:00.000Z» o sin milésimas) se lee a mano, sin ICU:
    /// regla del repo (2 dic 2026, cierre de la 2959 al abrir o cerrar el Duo con la ficha de una serie larga): lo que se
    /// dibuja no lee fechas con ICU por episodio. Cada lectura con `ISO8601DateFormatter` clona un formateador de ICU, y la
    /// ficha lee la fecha de cada episodio en cada dibujo; con cientos de episodios, el cambio de pantalla pasó de 5 s y el
    /// sistema cerró la app. Lo demás (zonas con desfase, otras formas) sigue por el formateador.
    public static func parse(_ text: String) -> Date? { fast(text) ?? precise.date(from: text) ?? plain.date(from: text) }

    /// «AAAA-MM-DDTHH:MM:SSZ» o «AAAA-MM-DDTHH:MM:SS.mmmZ» en UTC, sin ICU (nil si no es exactamente esa forma).
    public static func fast(_ text: String) -> Date? {
        var u = text.utf8.makeIterator()
        var b = [UInt8](); b.reserveCapacity(24)
        while let c = u.next() { b.append(c); if b.count > 24 { return nil } }
        guard b.count == 20 || b.count == 24, b[4] == 45, b[7] == 45, b[10] == 84, b[13] == 58, b[16] == 58,
              b[b.count - 1] == 90 else { return nil }
        func num(_ at: Int, _ len: Int) -> Int? {
            var v = 0
            for i in at..<(at + len) { let d = Int(b[i]) - 48; guard (0...9).contains(d) else { return nil }; v = v * 10 + d }
            return v
        }
        guard let y = num(0, 4), let m = num(5, 2), let d = num(8, 2), let h = num(11, 2), let mi = num(14, 2),
              let s = num(17, 2), (1...12).contains(m), h < 24, mi < 60, s < 60 else { return nil }
        let leap = y % 4 == 0 && (y % 100 != 0 || y % 400 == 0)
        let monthDays = [31, leap ? 29 : 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31][m - 1]
        guard (1...monthDays).contains(d) else { return nil }
        var ms = 0
        if b.count == 24 { guard b[19] == 46, let f = num(20, 3) else { return nil }; ms = f }
        // Días desde 1970 (algoritmo de días civiles de Howard Hinnant).
        let yy = m <= 2 ? y - 1 : y
        let era = (yy >= 0 ? yy : yy - 399) / 400
        let yoe = yy - era * 400
        let doy = (153 * (m + (m > 2 ? -3 : 9)) + 2) / 5 + d - 1
        let days = era * 146097 + yoe * 365 + yoe / 4 - yoe / 100 + doy - 719468
        let seconds = Double(days * 86400 + h * 3600 + mi * 60 + s) + Double(ms) / 1000
        return Date(timeIntervalSince1970: seconds)
    }
    /// «2026-10-23T02:00:00Z».
    public static func string(_ date: Date) -> String { plain.string(from: date) }
}

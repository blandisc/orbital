import XCTest
import OrbitalAddons

/// Regla (21 nov 2026, cierre de la 2436): las fechas ISO se leen con `ISODates`, nunca con un `ISO8601DateFormatter()` nuevo
/// por llamada. Crear uno arranca ICU y gasta mucha pila; la ficha armaba dos en cada dibujo y, al girar a horizontal, la app
/// se cerró. Solo `ISODates.swift` los crea; las pruebas y la demostración pueden.
final class ISODatesRuleTests: XCTestCase {
    var ios: URL {
        var url = URL(fileURLWithPath: #filePath)
        for _ in 0..<4 { url.deleteLastPathComponent() }
        return url
    }

    func testNobodyBuildsAnISOFormatterPerCall() throws {
        var found: [String] = []
        for folder in ["App/Sources", "App/Widgets", "OrbitalCore/Sources"] {
            let base = ios.appendingPathComponent(folder)
            let files = try XCTUnwrap(FileManager.default.enumerator(at: base, includingPropertiesForKeys: nil)).allObjects
            for case let file as URL in files where file.pathExtension == "swift" {
                let name = file.lastPathComponent
                if name == "ISODates.swift" || name.hasPrefix("Demo") { continue }
                for (i, line) in try String(contentsOf: file, encoding: .utf8).components(separatedBy: "\n").enumerated()
                where line.contains("ISO8601DateFormatter()") && !line.trimmingCharacters(in: .whitespaces).hasPrefix("//") {
                    found.append("\(name):\(i + 1)")
                }
            }
        }
        XCTAssertEqual(found, [], "usa ISODates.parse / ISODates.string en lugar de un ISO8601DateFormatter() nuevo")
    }

    func testReadsWithAndWithoutMilliseconds() {
        XCTAssertEqual(ISODates.parse("2026-10-23T02:00:00.000Z"), ISODates.parse("2026-10-23T02:00:00Z"))
        XCTAssertNotNil(ISODates.parse("2026-10-23T02:00:00Z"))
        XCTAssertNil(ISODates.parse("mañana"))
        XCTAssertNotNil(ISODates.day.date(from: "2026-10-23"))
    }

    /// Regla (2 dic 2026, cierre de la 2959 al abrir o cerrar el Duo): la forma de siempre se lee sin ICU y da lo mismo que
    /// el formateador. Si alguien quita la lectura a mano, esta prueba falla.
    func testUsualShapeIsReadWithoutICUAndMatchesTheFormatter() throws {
        let samples = ["2026-10-23T02:00:00.000Z", "2026-10-23T02:00:00Z", "2005-09-20T00:00:00.000Z", "1999-12-31T23:59:59.999Z",
                       "2024-02-29T12:30:45.120Z", "1970-01-01T00:00:00Z", "1969-07-20T20:17:40Z", "2100-03-01T06:00:00.500Z"]
        for text in samples {
            let fast = try XCTUnwrap(ISODates.fast(text), text)
            let icu = try XCTUnwrap(ISODates.precise.date(from: text) ?? ISODates.plain.date(from: text), text)
            XCTAssertEqual(fast.timeIntervalSince1970, icu.timeIntervalSince1970, accuracy: 0.0005, text)
        }
        for bad in ["2023-02-29T00:00:00Z", "2026-13-01T00:00:00Z", "2026-10-23", "2026-10-23T02:00:00+02:00", "2026-10-23T24:00:00Z", "mañana"] {
            XCTAssertNil(ISODates.fast(bad), bad)
        }
        XCTAssertNotNil(ISODates.parse("2026-10-23T02:00:00+02:00"), "lo que no es la forma de siempre sigue por el formateador")
    }

    /// La ficha de una serie de 1 000 episodios decide su estado leyendo cada fecha; a mano son microsegundos.
    func testThousandsOfEpisodeDatesAreCheap() {
        let dates = (0..<5000).map { String(format: "20%02d-%02d-%02dT02:00:00.000Z", $0 % 30, $0 % 12 + 1, $0 % 28 + 1) }
        let start = Date()
        for _ in 0..<4 { for d in dates { _ = ISODates.parse(d) } }
        XCTAssertLessThan(Date().timeIntervalSince(start), 0.5, "20 000 lecturas deben tardar poco: ¿se volvió a ICU?")
    }
}

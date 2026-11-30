import Foundation
import OrbitalCore

/// La TV de mentira para «Buscar más subtítulos» desde el control (SB1-A · SB2-B · SB3-A, 30 nov 2026), con lo que trae «Dune» en
/// los ejemplos de la TV (`tests/fixtures/contract/companion_subtitles.json`). Poner uno, «Este no quedó» y «Ajustar tiempo»
/// cambian de verdad. `-demo-tv-subs`: `none` (no hay en español), `old` (una TV de antes, sin la lista) o `fail` (poner uno
/// falla como sin internet). Poner uno tarda un segundo, para ver «Poniendo…».
final class DemoTVSubtitles: @unchecked Sendable {
    static let shared = DemoTVSubtitles()
    private let lock = NSLock()
    private var selected = "t:3", delay = 0.0, bad: Set<String> = []

    private struct Sub { let id, lang, language, release, badge: String; let downloads: Int?; var sdh = false, forced = false, video = false }
    private static let spanish: [Sub] = [
        Sub(id: "u:0ed77bd7f995", lang: "es", language: "Español", release: "Dune.2021.WEBRip-XYZ", badge: "Coincide con tu copia", downloads: 5000),
        Sub(id: "u:6cee1ffc7c85", lang: "es", language: "Español", release: "Dune.2021.BluRay-SPARKS", badge: "", downloads: 900),
        Sub(id: "u:4cc84a237711", lang: "es", language: "Español", release: "Dune.2021.WEB-DL-NTb", badge: "", downloads: 10),
        Sub(id: "u:fc50bb96c141", lang: "es", language: "Español", release: "otra", badge: "", downloads: 3),
        Sub(id: "t:3", lang: "es", language: "Español", release: "", badge: "", downloads: nil, video: true),
    ]
    private static let more: [Sub] = [
        Sub(id: "u:0a708f950e52", lang: "es", language: "Español", release: "Dune.2021.BluRay.SDH-AAA", badge: "", downloads: 99_999, sdh: true),
        Sub(id: "u:2aecaf6c54db", lang: "es", language: "Español", release: "Dune forced", badge: "", downloads: 1, forced: true),
        Sub(id: "t:4", lang: "en", language: "Inglés", release: "", badge: "", downloads: nil, sdh: true, video: true),
        Sub(id: "u:88c8ede0238e", lang: "en", language: "Inglés", release: "Dune.2021.WEB-DL-NTb", badge: "", downloads: 50),
    ]

    func respond(_ body: JSON?) -> HTTPResponse {
        let mode = Demo.value(after: "-demo-tv-subs")
        if mode == "old" { return HTTPResponse(status: 404, data: JSON.object(["detail": "Not Found"]).serialized()) }
        var message: String?
        switch body?["action"]?.string {
        case "apply":
            Thread.sleep(forTimeInterval: 2)
            if mode == "fail" { return Self.refuse("No pude bajar ese subtítulo (¿sin internet?)") }
            lock.withLock { selected = body?["id"]?.string ?? selected }
        case "reject":
            message = lock.withLock { () -> String? in
                bad.insert(selected)
                guard let next = (Self.spanish + Self.more).first(where: { !bad.contains($0.id) && !$0.sdh && !$0.forced && $0.lang == "es" }) else {
                    return "No hay más en español"
                }
                selected = next.id; return nil
            }
        case "delay":
            let delta = body?["delta"]?.doubleValue ?? 0
            lock.withLock { delay = delta == 0 ? 0 : max(-30, min(30, delay + delta)) }
        default: break
        }
        return HTTPResponse(status: 200, data: list(mode: mode, message: message).serialized())
    }

    private static func refuse(_ detail: String) -> HTTPResponse {
        HTTPResponse(status: 409, data: JSON.object(["detail": .string(detail)]).serialized())
    }

    private func list(mode: String?, message: String?) -> JSON {
        lock.withLock {
            let none = mode == "none"
            let mine = none ? [] : Self.spanish.filter { !bad.contains($0.id) }
            let others = (none ? Self.more.filter { $0.lang == "en" } : Self.more) + Self.spanish.filter { bad.contains($0.id) }
            if none, selected.hasPrefix("u:0") || selected == "t:3" { selected = "no" }
            func row(_ s: Sub, more: Bool) -> JSON {
                ["id": .string(s.id), "origin": .string(s.video ? "video" : "internet"), "lang": .string(s.lang), "language": .string(s.language),
                 "label": .string(s.language), "release": s.release.isEmpty ? .null : .string(s.release), "exact": .bool(!s.badge.isEmpty),
                 "badge": .string(s.badge), "downloads": s.downloads.map { .int($0) } ?? .null, "source": .null, "sdh": .bool(s.sdh),
                 "forced": .bool(s.forced), "selected": .bool(s.id == selected), "bad": .bool(bad.contains(s.id)), "more": .bool(more)]
            }
            let label = delay == 0 ? "A tiempo" : String(format: "%@ s %@", String(format: "%.1f", abs(delay)).replacingOccurrences(of: ".", with: ","),
                                                         delay > 0 ? "después" : "antes")
            var out: [String: JSON] = ["language": "es", "language_name": "Español", "offline": false,
                                       "notice": none ? "No hay en español; hay en inglés" : .null, "selected": .string(selected),
                                       "delay": .double(delay), "delay_label": .string(label), "fallbacks": .array([]),
                                       "candidates": .array(mine.map { row($0, more: false) } + others.map { row($0, more: true) })]
            if let message { out["message"] = .string(message) }
            return .object(out)
        }
    }
}

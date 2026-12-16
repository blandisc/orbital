import Foundation
import Synchronization
import OrbitalCore

/// CT-C en el simulador (14 dic 2026): cómo contesta la TV de mentira y qué pantalla tiene, para ver cada modo del control.
/// - `-demo-tv-link stale`: contesta las primeras veces y luego se calla (cada pregunta se vence): «Sin noticias de la TV hace
///   9 s» con el pad básico y, al rato, «se cayó».
/// - `-demo-tv-link down`: no contesta desde el principio (502: «La TV no contesta: puede estar apagada» con «Intentar ya»).
/// - `-demo-tv-link slow`: cada tecla tarda 1,2 s en su «recibido» (el punto de la línea se pone ámbar).
/// - `-demo-tv-screen menu|typing|idle|opening`: nada sonando y la TV en Ajustes, en su búsqueda, en su Inicio o abriendo el
///   reproductor. Con `-demo-game -demo-game-paused`, el juego en pausa y Orbital al frente.
/// - Con `-demo-tv-focus`, cada tecla mueve el foco al siguiente título (el eco de CT-A en el pad).
final class DemoTVLink: Sendable {
    static let shared = DemoTVLink()
    private let count = Mutex<(answers: Int, keys: Int)>((0, 0))
    static var link: String? { Demo.value(after: "-demo-tv-link") }
    static var screen: String? { Demo.value(after: "-demo-tv-screen") }
    /// Cuántas veces contesta `stale` antes de callarse.
    static let answersBeforeSilence = 2
    static let slowKey = Duration.milliseconds(1200)
    static let titles = ["Dune: Parte dos", "Shōgun", "Severance", "The Office"]
    /// Lo enfocado en la TV de mentira: cambia con cada tecla.
    var visitingMenu: Bool { Self.link == "pad-menu" && count.withLock { !$0.keys.isMultiple(of: 2) } }
    var focusTitle: String { count.withLock { Self.titles[$0.keys % Self.titles.count] } }

    func respond(_ request: HTTPRequest) async throws -> HTTPResponse? {
        let url = request.url, path = url.path
        guard url.host == "tv.demo.invalid", Self.link != nil || Self.screen != nil || Demo.has("-demo-tv-focus") else { return nil }
        if Self.link == "down", path.hasPrefix("/api/companion/") || path == "/api/ping" || path == "/api/system" {
            return HTTPResponse(status: 502, data: Data())
        }
        if Self.link == "stale", path == "/api/companion/now" || path == "/api/ping" || path == "/api/companion/input" {
            let silent = count.withLock { count -> Bool in
                if path == "/api/companion/now" { count.answers += 1 }
                return count.answers > Self.answersBeforeSilence
            }
            if silent {
                try await Task.sleep(for: .seconds(request.timeout))   // Demo: la espera de la red sin respuesta
                throw URLError(.timedOut)
            }
        }
        if path == "/api/companion/input" {
            count.withLock { $0.keys += 1 }
            if Self.link == "slow" { _ = await Task.nap(for: Self.slowKey) }
            return HTTPResponse(status: 200, data: JSON.object(["ok": true]).serialized())
        }
        if path == "/api/companion/now", let ui = Self.screenUI {
            return HTTPResponse(status: 200, data: JSON.object(["playing": .null, "inbox": [], "ui": ui]).serialized())
        }
        return nil
    }

    /// La pantalla de la TV de mentira con nada sonando (`-demo-tv-screen`).
    static var screenUI: JSON? {
        let legend: JSON = ["select": "Elegir", "back": "Atrás", "options": "Más", "menu": "Menú", "search": "Buscar"]
        let volume: JSON = ["level": 40, "muted": false, "extra_max": 200]
        switch screen {
        case "menu": return ["screen": "settings", "text_field": false, "section": "Inicio", "legend": legend, "volume": volume]
        case "typing": return ["screen": "search", "text_field": true, "section": "Inicio", "legend": legend, "volume": volume]
        case "idle": return ["screen": "home", "text_field": false, "section": "Inicio", "legend": legend, "volume": volume]
        case "opening": return ["screen": "player", "text_field": false, "legend": legend, "volume": volume]   // el reproductor, aún sin título
        default: return nil
        }
    }
}

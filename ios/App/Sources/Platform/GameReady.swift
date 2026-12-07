import Foundation
import OrbitalCore
import OrbitalModels
import SwiftUI
import UIKit
@preconcurrency import UserNotifications

/// CD-B (Fernando, 1 dic 2026: «vamos con tu recomendación»; Canvas https://claude.ai/artifact/XTNfD7ED7yXzWX88LCBf5K): cuando
/// un juego termina de bajar, se nota donde estés. En su ficha, la palomita y la vibración de «listo» (`GameDetailView`); en
/// cualquier otra pantalla, el aviso de arriba con su caja y «Jugar», con la misma vibración; con la app cerrada, una
/// notificación del iPhone. Nunca encima de lo que ves (espera a que salgas del reproductor o del juego) y, si terminan varios
/// juntos, un solo aviso. VoiceOver lo dice en voz alta.
@MainActor @Observable
final class GameReady {
    static let shared = GameReady()

    /// Lo que se sabe de un juego que está bajando (por el id de su app de consola), para avisar aunque la app se haya cerrado.
    struct Known: Codable, Equatable { let game: String; let title: String; let cover: URL? }

    /// «Jugar» desde el aviso o la notificación: la pestaña Juegos abre esa ficha y el juego.
    var playRequest: String?

    @ObservationIgnored private var pending: [Known] = []
    @ObservationIgnored private var flushing: Task<Void, Never>?
    private static let knownKey = "game-ready-known"
    nonisolated static let category = "orbital.game.ready"

    /// Se anotan los juegos que van bajando (los pide la ficha o Descargas al leer su avance).
    func watch(_ games: [GameItem]) {
        var known = Self.known
        for game in games { if let phone = game.phoneGame?.id { known[phone] = Known(game: game.id, title: game.title, cover: game.art.cover) } }
        if known != Self.known { Self.known = known }
    }

    /// Quien baja dijo «listo» (`JuegoBajada.cambio`) o la muestra terminó: se celebra.
    func finished(phone: String) {
        guard let game = Self.known[phone] else { return }
        Self.known[phone] = nil
        finished(game)
    }

    func finished(_ game: Known) {
        if UIApplication.shared.applicationState != .active { post(game); return }
        let language = AppEnvironment.shared.services.appSettings.uiLanguage
        UIAccessibility.post(notification: .announcement, argument: String(format: Strings.tr("%@ ya está en tu iPhone", language: language), game.title))
        // JD-A (Fernando, 3 dic 2026): el mismo aviso en todas partes, también en su ficha (ahí, después de su palomita).
        pending.append(game)
        flushing?.cancel()
        flushing = Task { [weak self] in
            do {
                try await Task.sleep(for: DS.Games.readyGather)   // los que terminan juntos, en un aviso
                // Viendo algo o jugando: espera a que salgas.
                while AppEnvironment.shared.playing != nil { try await Task.sleep(for: DS.Games.readyGather) }
            } catch { return }   // otro que terminó después lo reemplazó y avisa por los dos
            self?.flush()
        }
    }

    private func flush() {
        let games = pending
        pending = []
        guard let first = games.first else { return }
        let env = AppEnvironment.shared, language = env.services.appSettings.uiLanguage
        let text = games.count == 1 ? String(format: Strings.tr("%@ ya está en tu iPhone", language: language), first.title)
                                    : String(format: Strings.tr("%lld juegos ya están en tu iPhone", language: language), Int64(games.count))
        let target: String? = games.count == 1 ? first.game : nil
        let perform: () -> Void = { [weak self] in self?.play(target) }
        var notice = Notice(text: text, tone: .success, action: .perform(env.notices.register(perform)),
                            detail: Strings.tr("Sin la TV, cuando quieras", language: language),
                            actionTitle: Strings.tr(games.count == 1 ? "Jugar" : "Ver", language: language), actionSymbol: games.count == 1 ? "play.fill" : nil)
        notice.art = first.cover
        env.notices.show(notice)
    }

    /// Un juego: su ficha y a jugar. Varios: Descargas.
    func play(_ game: String?) {
        AppEnvironment.shared.openTab = GamesTab.tab
        playRequest = game ?? GameReady.downloadsRequest
    }

    static let downloadsRequest = "descargas"

    /// Con la app cerrada (iOS la despierta para terminar la bajada): la notificación del iPhone, si diste permiso.
    private func post(_ game: Known) {
        let language = AppEnvironment.shared.services.appSettings.uiLanguage
        let content = UNMutableNotificationContent()
        content.title = String(format: Strings.tr("%@ ya está en tu iPhone", language: language), game.title)
        content.body = Strings.tr("Sin la TV, cuando quieras", language: language)
        content.threadIdentifier = "juegos"
        content.categoryIdentifier = Self.category
        content.sound = .default
        content.userInfo = ["game": game.game]
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "game-ready.\(game.game)", content: content, trigger: nil))
    }

    /// Tocar la notificación: a su ficha. false: no era de un juego.
    func handle(_ response: UNNotificationResponse) -> Bool {
        guard response.notification.request.identifier.hasPrefix("game-ready."),
              let game = response.notification.request.content.userInfo["game"] as? String else { return false }
        play(game)
        return true
    }

    /// R5: se lee de UserDefaults una vez y vive en memoria; solo se escribe cuando cambia (antes se decodificaba en cada
    /// acceso).
    private static var memory: [String: Known]?
    private static var known: [String: Known] {
        get {
            if let memory { return memory }
            var read: [String: Known] = [:]
            if let data = UserDefaults.standard.data(forKey: knownKey) {
                do { read = try JSONDecoder().decode([String: Known].self, from: data) } catch { read = [:] }   // de otra versión: de cero
            }
            memory = read
            return read
        }
        set {
            guard newValue != memory else { return }
            memory = newValue
            do { UserDefaults.standard.set(try JSONEncoder().encode(newValue), forKey: knownKey) } catch { assertionFailure("\(error)") }
        }
    }
}

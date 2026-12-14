import OrbitalCore
import UIKit
import UserNotifications

/// NT-A (Fernando, 3 dic 2026): «Luigi's Mansion 3 ya está en tu iPhone» llega aunque Orbital esté cerrada. Lo manda la TV
/// por Apple (`orbital/game_alerts.py`) cuando tu Mac termina de preparar un juego de Switch; el iPhone solo le da su buzón.
/// El permiso se pide en contexto, la primera vez que pides un juego de Switch (nunca al abrir la app). Sin permiso, todo
/// sigue igual: el aviso sale al abrir Orbital (AV-A). Tocarlo abre la ficha del juego.
@MainActor enum GameAlerts {
    /// La primera vez que pides un juego de Switch: pide el permiso de avisos y da el buzón a la TV.
    static func askInContext() async {
        let center = UNUserNotificationCenter.current()
        switch await center.notificationSettings().authorizationStatus {
        case .notDetermined:
            do { guard try await center.requestAuthorization(options: [.alert, .sound]) else { return } } catch { return }
        case .authorized, .provisional, .ephemeral: break
        default: return   // dijiste que no: no se vuelve a preguntar
        }
        UIApplication.shared.registerForRemoteNotifications()
    }

    /// Al arrancar: si ya diste permiso, iOS da el buzón de nuevo (puede cambiar) y se le pasa a la TV.
    static func refresh() async {
        let status = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
        guard status == .authorized || status == .provisional, ThisDevice.capabilities.console else { return }
        UIApplication.shared.registerForRemoteNotifications()
    }

    /// iOS dio el buzón: a la TV. Sin TV no pasa nada; se da otra vez en el siguiente arranque.
    static func deliver(_ token: Data) async {
        let env = AppEnvironment.shared
        guard ThisDevice.capabilities.console, env.services.orbital.isConfigured else { return }
        let hex = token.map { String(format: "%02x", $0) }.joined()
        do {
            try await env.services.orbital.registerGameAlerts(token: hex, language: env.services.appSettings.uiLanguage,
                                                              sandbox: TVLiveActivityController.sandbox)
        } catch { return }   // una TV de antes (sin la ruta) o apagada: el aviso sale al abrir Orbital
    }

    /// Los juegos cuyo «ya está en tu iPhone» ya dio Orbital con la app abierta (`applyPreps`).
    static var announced: Set<String> = []

    /// AV-A: llegó el aviso de la TV con la app abierta. Se lee la lista de tu Mac (eso da el aviso de Orbital si acaba de
    /// quedar) y, si Orbital ya lo dijo, el de la TV no sale. Un «no se pudo» sí sale: Orbital no tiene otro aviso para eso.
    static func saidInApp(_ game: String) async -> Bool {
        let catalog = GamesCatalog.shared
        await catalog.loadPreps(from: AppEnvironment.shared.services.orbital)
        return catalog.game(game)?.prep?.step == .ready && announced.contains(game)
    }

    /// Tocar el aviso que mandó la TV: a la ficha del juego. false: no era de un juego.
    static func handle(_ response: UNNotificationResponse) -> Bool {
        guard response.notification.request.trigger is UNPushNotificationTrigger,
              let game = response.notification.request.content.userInfo["game"] as? String else { return false }
        GameReady.shared.play(game)
        return true
    }
}

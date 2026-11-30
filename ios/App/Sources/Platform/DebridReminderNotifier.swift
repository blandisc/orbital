import Foundation
import OrbitalAddons
import OrbitalCore
import OrbitalModels
import UIKit
@preconcurrency import UserNotifications

/// Los avisos de que tu Real-Debrid vence (a 14 días, a 3 días y el día que vence), a las 10 de la mañana. Cada uno se
/// programa una sola vez (`DebridReminderBook`); sin permiso de avisos no se pide nada aquí (lo pide Ajustes).
enum DebridReminderNotifier {
    static let thread = "real-debrid"

    /// Al abrir la app: el estado de tu cuenta (el de hoy o uno nuevo) y los avisos que falten.
    @MainActor static func refresh(_ services: Services) async {
        await services.adoptDebridKeyFromImport()   // tu clave, si solo vive en tu Torrentio importado
        let center = UNUserNotificationCenter.current()
        guard services.debrid.hasToken else {   // desconectaste tu nube: lo que esperaba ya no aplica
            let gone = services.debridReminders.forgetAll()
            if !gone.isEmpty { center.removePendingNotificationRequests(withIdentifiers: gone) }
            return
        }
        guard let status = await services.debrid.status() else { return }   // sin red: se queda como estaba
        let settings = await center.notificationSettings()
        guard settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional else { return }
        let language = services.appSettings.uiLanguage, cloud = services.debrid.service
        let plan = services.debridReminders.plan(status, now: Date(), language: language)
        if !plan.remove.isEmpty { center.removePendingNotificationRequests(withIdentifiers: plan.remove) }
        for reminder in plan.add {
            let content = UNMutableNotificationContent()
            content.title = title(reminder.daysLeft, language: language, service: cloud)
            // «No se renueva solo» es solo de Real-Debrid; con las otras, «Revisa tu plan» (`design/debrid-services.json`).
            content.body = cloud.renewsByHand ? Strings.tr("Renuévalo para no quedarte sin fuentes. No se renueva solo.", language: language)
                : Strings.tr("Renuévalo para no quedarte sin fuentes. Revisa tu plan.", language: language)
            content.threadIdentifier = thread
            content.sound = .default
            let when = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: reminder.fireAt)
            try? await center.add(UNNotificationRequest(identifier: reminder.id, content: content,
                                                                                    trigger: UNCalendarNotificationTrigger(dateMatching: when, repeats: false)))
        }
    }

    /// «Tu TorBox vence hoy»: con el nombre de tu nube.
    static func title(_ daysLeft: Int, language: String, service: DebridService = .realDebrid) -> String {
        service.spoken(daysLeft == 0 ? Strings.tr("Tu Real-Debrid vence hoy", language: language)
            : String(format: Strings.tr("Tu Real-Debrid vence en %lld días", language: language), daysLeft))
    }
}

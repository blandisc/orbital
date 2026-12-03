import Foundation
import OrbitalCore
@preconcurrency import UserNotifications

/// EN5 · «Avísame»: un aviso local el día del estreno, a media mañana. Pedirlo otra vez lo quita.
enum ComingSoonNotifier {
    /// La hora del aviso el día del estreno.
    static let hour = 10

    static func id(_ r: UpcomingRelease) -> String { "coming-soon-\(r.tmdbID)" }

    @MainActor static func schedule(_ r: UpcomingRelease, language: String) async {
        let status = await DebridRequestNotifier.permission()
        guard status == .authorized || status == .provisional else { return }
        let content = UNMutableNotificationContent()
        content.title = String(format: Strings.tr("Hoy se estrena %@", language: language), r.title)
        content.body = Strings.tr("Lo pediste en «Llega pronto»", language: language)
        content.sound = .default
        var when = Calendar.current.dateComponents([.year, .month, .day], from: r.date)
        when.hour = hour
        let trigger = UNCalendarNotificationTrigger(dateMatching: when, repeats: false)
        do { try await UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: id(r), content: content, trigger: trigger)) } catch { /* sin permiso de avisos: «Te aviso ese día» queda guardado igual */ }
    }

    static func cancel(_ r: UpcomingRelease) {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [id(r)])
    }
}

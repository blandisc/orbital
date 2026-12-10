import Foundation
import OrbitalAddons
import OrbitalCore
import OrbitalModels
import UIKit
@preconcurrency import UserNotifications

/// R10 · el aviso «Ya está T1 E2» cuando Real-Debrid termina un pedido (el título, el episodio y su imagen), con «Ver
/// ahora» y «Ver en la TV» (la TV recibe el título y el episodio, nunca el enlace: los enlaces van atados a quien los
/// pidió). Y R13: «Sigue sin bajar» si un pedido lleva 24 h sin avanzar.
///
/// Cómo se entera: con la app abierta pregunta cada 20 s mientras algo baja (`DebridRequestsModel.follow`); al volver a la
/// app, en cuanto se abre; con la app cerrada, cuando iOS la despierta para la bandeja de la TV (`InboxBackgroundTask`,
/// mejor esfuerzo: puede tardar, y nada si la cerraste a la fuerza). Lo dice la hoja «¿Qué es esto?».
///
/// R11-B (Fernando, 3 nov): sin Actividad en vivo de un pedido por ahora. Con la app cerrada nadie le mandaría el avance y se
/// quedaría quieta; se agrega junto con R14-A (la TV manda el avance por Apple), si se decide.
enum DebridRequestNotifier {
    static let category = "orbital.debrid-ready"
    static let prefix = DebridNoticeID.prefix
    static let thread = "real-debrid-pedidos"
    enum Action { static let watch = "debrid.watch", tv = "debrid.tv" }

    /// Los botones del aviso. `tv`: con «Usar con tu Orbital» prendido, «Ver en la TV»; apagado, no sale.
    static func makeCategory(language: String, tv: Bool) -> UNNotificationCategory {
        let actions = [
            UNNotificationAction(identifier: Action.watch, title: Strings.tr("Ver ahora", language: language), options: [.foreground],
                                 icon: UNNotificationActionIcon(systemImageName: "play.fill")),
            UNNotificationAction(identifier: Action.tv, title: Strings.tr("Ver en la TV", language: language), options: [],
                                 icon: UNNotificationActionIcon(systemImageName: "tv.and.mediabox")),
        ].filter { tv || $0.identifier != Action.tv }
        return UNNotificationCategory(identifier: category, actions: actions, intentIdentifiers: [],
                                      hiddenPreviewsBodyPlaceholder: Strings.tr("La nube terminó tu pedido", language: language), options: [])
    }

    /// ¿Ya se pidió permiso de avisos? (`.notDetermined`: la primera vez que pides algo se explica antes, R10).
    static func permission() async -> UNAuthorizationStatus {
        let status = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
        await MainActor.run { canNotify = Self.allows(status) }
        return status
    }

    /// IOS-8 · lo último que se supo del permiso (se pone al día con cada `permission()`): sin él no se promete «Te aviso».
    @MainActor static var canNotify = false
    static func allows(_ status: UNAuthorizationStatus) -> Bool { [.authorized, .provisional, .ephemeral].contains(status) }

    static func requestPermission() async -> Bool {
        let granted = (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])) ?? false
        await MainActor.run { canNotify = granted }
        return granted
    }

    /// Los avisos de la app en Ajustes del iPhone («Avisos apagados · actívalos»).
    @MainActor static func openSystemSettings() {
        if let url = URL(string: UIApplication.openNotificationSettingsURLString) { UIApplication.shared.open(url) }
    }

    /// Conecta los avisos con los pedidos (una vez, al arrancar).
    @MainActor static func connect(_ env: AppEnvironment) {
        let requests = env.services.debridRequests
        requests.onReady = { request in Task { await post(ready: request, language: env.services.appSettings.uiLanguage) } }
        requests.onStalled = { request in Task { await post(stalled: request, language: env.services.appSettings.uiLanguage) } }
        // El pedido se fue (cancelado, borrado): sus avisos también, los que esperaban y los que ya llegaron.
        requests.onGone = { hashes in
            let ids = hashes.flatMap(DebridNoticeID.all)
            UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ids)
            UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: ids)
        }
        requests.onRetried = { request in Task { await post(retried: request, language: env.services.appSettings.uiLanguage) } }
    }

    /// N3-A · «Volví a pedir T1 E2» con «Ya se liberó un lugar en tu Real-Debrid»: «Muchas descargas activas» se volvió a pedir
    /// solo (una vez). Solo con permiso de avisos. Tocarlo abre la ficha.
    @MainActor static func post(retried request: DebridRequest, language: String) async {
        guard await allowed() else { return }
        let content = UNMutableNotificationContent()
        let what = [AppEnvironment.shared.services.titleNames.name(request.title, id: request.metaID, kind: request.kind), episodeName(request, language: language)].compactMap { $0 }.joined(separator: " · ")
        content.title = String(format: Strings.tr("Volví a pedir %@", language: language), what)
        content.body = request.cloud.spoken(Strings.tr("Ya se liberó un lugar en tu Real-Debrid", language: language))
        content.threadIdentifier = thread
        content.userInfo = ["kind": request.kind, "id": request.metaID, "title": request.title, "open": "title"]
        try? await UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: DebridNoticeID.retried(request.hash), content: content, trigger: ReleaseNotifier.quietTrigger(unlessActive: true)))
    }

    /// Con la app cerrada (iOS la despierta un momento): una sola consulta a Real-Debrid por todos los pedidos en camino.
    @MainActor static func checkInBackground() async {
        let requests = AppEnvironment.shared.services.debridRequests
        // R14-B: en el iPhone se mira también la libreta de la TV, aunque aquí no baje nada (lo que pidió la TV con tu cuenta).
        guard !requests.active.isEmpty || requests.notifiesTVRequests else { return }
        await requests.refresh()
    }

    /// «Ya está T1 E2» (o «Ya está Nocturne»): Real-Debrid terminó de bajarlo. R14-B: si lo pidió la TV con tu cuenta, el
    /// iPhone también avisa: «Ya está T1 E2 · Nocturne · Lo pediste desde la TV», con los mismos botones.
    @MainActor static func post(ready request: DebridRequest, language: String) async {
        guard await allowed() else { return }
        let content = UNMutableNotificationContent()
        let what = episodeName(request, language: language) ?? AppEnvironment.shared.services.titleNames.name(request.title, id: request.metaID, kind: request.kind)
        content.title = String(format: Strings.tr("Ya está %@", language: language), what)
        if request.kind == "series" { content.subtitle = AppEnvironment.shared.services.titleNames.name(request.title, id: request.metaID, kind: request.kind) }
        content.body = request.device == DebridRequestsModel.tvDevice ? Strings.tr("Lo pediste desde la TV", language: language)
                                                                      : Strings.tr("La nube terminó de bajarlo · ábrelo para verlo", language: language)
        content.threadIdentifier = thread
        content.categoryIdentifier = category
        content.sound = .default
        content.userInfo = ["kind": request.kind, "id": request.metaID, "video": request.videoIDs.first ?? request.metaID, "title": request.title]
        if let image = await attachment(request) { content.attachments = [image] }
        try? await UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: DebridNoticeID.ready(request.hash), content: content, trigger: ReleaseNotifier.quietTrigger(unlessActive: true)))
    }

    /// «Sigue sin bajar · ¿probar otra versión?» (R13): una vez, a las 24 h sin avance. Tocarlo abre la ficha.
    @MainActor static func post(stalled request: DebridRequest, language: String) async {
        guard await allowed() else { return }
        let content = UNMutableNotificationContent()
        content.title = [AppEnvironment.shared.services.titleNames.name(request.title, id: request.metaID, kind: request.kind), episodeName(request, language: language)].compactMap { $0 }.joined(separator: " · ")
        content.body = Strings.tr("Sigue sin bajar · ¿probar otra versión?", language: language)
        content.threadIdentifier = thread
        content.userInfo = ["kind": request.kind, "id": request.metaID, "title": request.title, "open": "title"]
        try? await UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: DebridNoticeID.stalled(request.hash), content: content, trigger: ReleaseNotifier.quietTrigger(unlessActive: true)))
    }

    /// Tocar el aviso o uno de sus botones. false si no es de los pedidos.
    @MainActor static func handle(_ response: UNNotificationResponse) async -> Bool {
        let info = response.notification.request.content.userInfo
        let identifier = response.notification.request.identifier
        guard identifier.hasPrefix(prefix), let kind = info["kind"] as? String, let id = info["id"] as? String else { return false }
        let video = info["video"] as? String
        let title = info["title"] as? String ?? ""
        let env = AppEnvironment.shared
        // Un pedido que ya no está (lo cancelaste o borraste) abre la ficha: su hoja saldría vacía.
        let hash = requestHash(identifier).flatMap { hash in env.services.debridRequests.requests.contains { $0.hash == hash } ? hash : nil }
        if response.actionIdentifier == UNNotificationDefaultActionIdentifier, let hash {
            // Tocar el aviso (no un botón): Biblioteca › Descargas con la hoja de ese pedido, donde está «Ver ahora» y lo demás.
            // Antes abría el reproductor y, si el enlace aún no estaba, no pasaba nada (Fernando, 4 nov 2026, la 1774: «tocar
            // el aviso no funciona»).
            env.ui.openCloudRequest = hash
            env.openTab = AppEnvironment.downloadsTab
        } else if response.actionIdentifier == Action.tv {
            // La TV busca su propio enlace: solo el título y el episodio.
            await env.playOnTV(kind: kind, metaID: id, videoID: video, title: title)
        } else if info["open"] as? String == "title" || video == nil || (requestHash(identifier) != nil && hash == nil) {
            if let link = WidgetLink.title(kind: kind, id: id) as URL? { await env.handle(url: link) }
        } else if let link = WidgetLink.play(kind: kind, id: id, video: video) as URL? {
            await env.handle(url: link)
        }
        return true
    }

    /// La huella del pedido de un aviso «Ya está…» o «Sigue sin bajar» (nil en «Ya apareció», que es de una ficha).
    static func requestHash(_ identifier: String) -> String? { DebridNoticeID.requestHash(identifier) }

    /// Ya estás viendo Biblioteca › Descargas: los avisos de pedidos que siguen en el Centro de notificaciones se quitan (lo
    /// que decían ya está a la vista).
    static func clearDelivered() async {
        let center = UNUserNotificationCenter.current()
        let ids = await center.deliveredNotifications().map(\.request.identifier).filter { requestHash($0) != nil }
        if !ids.isEmpty { center.removeDeliveredNotifications(withIdentifiers: ids) }
    }

    private static func allowed() async -> Bool {
        let status = await permission()
        return status == .authorized || status == .provisional
    }

    /// «T1 E2» si es un episodio.
    static func episodeName(_ request: DebridRequest, language: String) -> String? {
        guard request.kind == "series", let episode = request.episode else { return nil }
        return Strings.episode(season: request.season, episode: episode, language: language)
    }

    /// La imagen del aviso: el fondo del título (o su póster), reducida a JPEG.
    private static func attachment(_ request: DebridRequest) async -> UNNotificationAttachment? {
        for format in [ForYou.metahubBackground, ForYou.metahubPoster] {
            guard let link = URL(string: String(format: format, request.metaID)),
                  let (data, response) = try? await URLSession.shared.data(for: URLRequest(url: link, timeoutInterval: DS.Timing.releaseImageTimeout)),
                  (response as? HTTPURLResponse)?.statusCode ?? 0 < 400, !data.isEmpty,
                  let jpeg = ImagePipeline.downsample(data, maxPixel: DS.Image.notification)?.jpegData(compressionQuality: DS.Image.notificationQuality) else { continue }
            let file = FileManager.default.temporaryDirectory.appendingPathComponent("debrid-\(request.hash)-\(UUID().uuidString).jpg")
            guard Log.attempt("DebridRequestNotifier póster", { try jpeg.write(to: file, options: .atomic) }) != nil else { continue }
            return try? UNNotificationAttachment(identifier: request.hash, url: file, options: [UNNotificationAttachmentOptionsTypeHintKey: "public.jpeg"])
        }
        return nil
    }
}

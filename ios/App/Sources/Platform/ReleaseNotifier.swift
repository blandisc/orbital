import BackgroundTasks
import Foundation
import OrbitalAddons
import OrbitalCore
import OrbitalModels
import UIKit
@preconcurrency import UserNotifications

/// El aviso de un episodio nuevo en iOS (y en el Apple Watch, que repite el del iPhone) (en cuanto sale, tenga o no fuente): uno por episodio, siempre (antes tres o más se juntaban en una lista sin botones de cada
/// uno, 30 oct). La serie arriba, el episodio y su nombre debajo, y la imagen del episodio (o el fondo de la serie, o su póster)
/// que se ve en grande al mantenerlo presionado; sus tres botones: Ver, Ver en la TV y Descargar. Los de una misma serie se
/// apilan juntos. Se revisa al abrir la app y en segundo plano (mejor esfuerzo de iOS).
enum ReleaseNotifier {
    /// Debe coincidir con `BGTaskSchedulerPermittedIdentifiers` de `project.yml`.
    static let identifier = "mx.iracheta.orbital.releases"
    static let category = "orbital.release"
    /// La de antes para varios juntos: ya no se manda, pero se quita al registrar (los avisos viejos no se quedan con sus botones).
    static let oldGroupCategory = "orbital.release.group"
    /// La pila de cada serie: «estrenos.tt…».
    static func thread(_ metaID: String) -> String { "estrenos.\(metaID)" }
    enum Action { static let watch = "release.watch", tv = "release.tv", download = "release.download", unfollow = "release.unfollow" }

    static func register() {
        BGTaskScheduler.shared.register(forTaskWithIdentifier: identifier, using: nil) { task in
            nonisolated(unsafe) let task = task   // BGTask no está marcado seguro entre hilos; se usa solo desde el hilo principal
            schedule()
            let work = Task { @MainActor in
                await check(origin: "ios-estrenos")
                // De paso, tus listas de Explorar para el widget del mosaico (sin tener que abrir Explorar).
                await WidgetListsPublisher.refreshInBackground(AppEnvironment.shared.services)
                task.setTaskCompleted(success: !Task.isCancelled)
            }
            task.expirationHandler = { work.cancel() }
        }
    }

    /// La siguiente revisión: cada media hora o, si antes sale algo de tu calendario, un rato después de que salga (iOS decide
    /// la hora exacta; esto es lo más pronto que puede ser).
    static func schedule() {
        let request = BGAppRefreshTaskRequest(identifier: identifier)
        request.earliestBeginDate = nextCheck(now: Date(), nextAiring: UserDefaults.standard.object(forKey: nextAiringKey) as? Date)
        try? BGTaskScheduler.shared.submit(request)
    }

    static func nextCheck(now: Date, nextAiring: Date?) -> Date {
        let regular = now.addingTimeInterval(DS.Timing.releaseRefresh)
        guard let nextAiring else { return regular }
        return min(regular, max(now.addingTimeInterval(DS.Timing.releaseSoonest), nextAiring.addingTimeInterval(DS.Timing.releaseAfterAiring)))
    }
    static let nextAiringKey = "release-next-airing"

    /// La bitácora de las revisiones (`Library/Application Support/release-checks.txt`, se lee desde la Mac con `devicectl … copy
    /// from`): cuándo y desde dónde se revisó, qué faltaba avisar y qué se avisó.
    static let logFile = AppFiles.support.appendingPathComponent("release-checks.txt")
    @MainActor private static func log(_ origin: String, _ parts: [String]) {
        let state = switch UIApplication.shared.applicationState { case .active: "abierta"; case .inactive: "inactiva"; default: "fuera" }
        DownloadTimeline.append(([ISODates.string(Date()), origin, state] + parts).joined(separator: " ") + "\n", to: logFile)
    }
    /// Una revisión a la vez (al abrir la app y en segundo plano podían cruzarse y avisar dos veces).
    @MainActor private static var checking = false

    /// Los botones del aviso (se registran con los de los demás avisos: `NotificationButtons.register`).
    /// `tv`: con «Usar con tu Orbital» prendido, el botón «Ver en la TV»; apagado, no sale.
    static func makeCategory(language: String, tv: Bool) -> UNNotificationCategory {
        let actions = [
            UNNotificationAction(identifier: Action.watch, title: Strings.tr("Ver", language: language), options: [.foreground], icon: UNNotificationActionIcon(systemImageName: "play.fill")),
            UNNotificationAction(identifier: Action.tv, title: Strings.tr("Ver en la TV", language: language), options: [], icon: UNNotificationActionIcon(systemImageName: "tv.and.mediabox")),
            UNNotificationAction(identifier: Action.download, title: Strings.tr("Descargar", language: language), options: [], icon: UNNotificationActionIcon(systemImageName: "arrow.down.circle")),
            // Una serie que ya no te interesa: desde el mismo aviso (sin abrir la app).
            UNNotificationAction(identifier: Action.unfollow, title: Strings.tr("Dejar de seguir", language: language), options: [.destructive], icon: UNNotificationActionIcon(systemImageName: "bell.slash")),
        ].filter { tv || $0.identifier != Action.tv }
        return UNNotificationCategory(identifier: category, actions: actions, intentIdentifiers: [],
                                      hiddenPreviewsBodyPlaceholder: Strings.tr("Episodio nuevo", language: language), options: [])
    }

    /// Pide permiso (al encender el aviso en Ajustes). false: no lo diste.
    static func requestPermission() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])) ?? false
    }

    /// Revisa y avisa lo que ya salió. `origin`: quién la pidió (para la bitácora).
    @MainActor static func check(origin: String = "app") async {
        let env = AppEnvironment.shared
        // Apagaste los avisos o desconectaste Trakt: lo que esperaba a las 8 de la mañana ya no sale (30 nov 2026).
        guard env.services.appSettings.releaseAlerts, env.services.trakt?.linked == true else { return await cancelWaiting() }
        guard !checking else { return log(origin, ["ya había una revisión en curso"]) }
        checking = true
        defer { checking = false }
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        guard settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional else { return log(origin, ["sin permiso de avisos"]) }
        let alerts = ReleaseAlerts(env.services)
        let due = await alerts.due()
        let report = alerts.report
        if let next = report.nextAiring { UserDefaults.standard.set(next, forKey: nextAiringKey) } else { UserDefaults.standard.removeObject(forKey: nextAiringKey) }
        // Aunque iOS ya esté por cortar, lo que salió se avisa (sin la imagen, que es lo que tarda).
        let cut = Task.isCancelled
        if !due.isEmpty {
            // Solo lo que iOS sí aceptó queda como avisado: uno que no se pudo poner se intenta en la siguiente revisión
            // (antes quedaba avisado y nunca llegaba; revisión del 28 nov 2026).
            let posted = await post(due, language: env.services.appSettings.uiLanguage, images: !cut)
            alerts.markSent(posted)
        }
        log(origin, [String(format: "%.1fs", report.seconds), "pendientes=\(report.pending)", "avisados=\(due.map(\.id))", cut ? "iOS-cortó" : "",
                     report.nextAiring.map { "siguiente=\(ISODates.string($0))" } ?? ""].filter { !$0.isEmpty })
    }

    /// Cuándo sale un aviso que se pone ahora: ya, o en el horario silencioso (23 a 8) a las 8. Lo usan todos los avisos que se
    /// ponen solos, también los que llegan con la app cerrada de noche.
    /// `unlessActive`: con la app abierta sale ya (un pedido que esperas despierto a las 23:30 no espera a mañana).
    @MainActor static func quietTrigger(now: Date = Date(), unlessActive: Bool = false) -> UNCalendarNotificationTrigger? {
        if unlessActive, UIApplication.shared.applicationState == .active { return nil }
        return ReleaseAlerts.deliverAt(now: now).map { UNCalendarNotificationTrigger(dateMatching: Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: $0), repeats: false) }
    }

    @discardableResult
    @MainActor static func post(_ due: [ReleaseAlerts.Alert], language: String, images: Bool = true) async -> [String] {
        let trigger = quietTrigger()
        var posted: [String] = []
        // Las imágenes a la vez: de una en una, con varios episodios se comían el tiempo que da iOS en segundo plano.
        var art: [String: UNNotificationAttachment] = [:]
        if images {
            await withTaskGroup(of: (String, UNNotificationAttachment?).self) { group in
                for alert in due { group.addTask { (alert.id, await attachment(alert)) } }
                for await (id, image) in group { if let image { art[id] = image } }
            }
        }
        for alert in due {
            let content = UNMutableNotificationContent()
            content.title = AppEnvironment.shared.services.titleNames.name(alert.show, id: alert.metaID, kind: "series")
            let episode = Strings.episode(season: alert.season, episode: alert.episode, language: language)
            content.subtitle = alert.episodeTitle.isEmpty ? episode : "\(episode) · \(alert.episodeTitle)"
            // En cuanto sale (Fernando, 1 nov 2026), aunque Real-Debrid todavía no lo tenga. Neutro (26 nov): «Episodio nuevo»,
            // «Estreno de temporada» o «Estreno de la serie», y lo que dura; en el reloj es la línea que se lee de un vistazo.
            let facts = [alert.minutes.map { "\($0) min" }].compactMap { $0 }
            content.body = ([Strings.tr(headline(alert.kind), language: language)] + facts).joined(separator: " · ")
            // En el resumen programado, un estreno de serie o de temporada pesa más que un episodio suelto.
            content.relevanceScore = alert.kind == .episode ? 0.5 : 0.8
            content.threadIdentifier = thread(alert.metaID)
            content.categoryIdentifier = category
            content.sound = .default
            content.userInfo = ["kind": "series", "id": alert.metaID, "video": alert.id, "title": alert.show]
            if let image = art[alert.id] { content.attachments = [image] }
            if (try? await UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "release.\(alert.id)", content: content, trigger: trigger))) != nil {
                posted.append(alert.id)
            }
        }
        return posted
    }

    /// La primera línea del aviso, sin tono coloquial.
    static func headline(_ kind: ReleaseAlerts.Alert.Kind) -> String {
        switch kind {
        case .seriesPremiere: "Estreno de la serie"
        case .seasonPremiere: "Estreno de temporada"
        case .episode: "Episodio nuevo"
        }
    }

    /// La imagen del aviso, la primera que se pueda bajar: la del episodio, el fondo de la serie o su póster (a dos avisos de
    /// Avatar les faltó la imagen el 30 oct, que no llegó a tiempo en segundo plano).
    private static func attachment(_ alert: ReleaseAlerts.Alert) async -> UNNotificationAttachment? {
        for url in [alert.still, alert.art, alert.poster].compactMap({ $0 }).filter({ !$0.isEmpty }) {
            if let image = await attachment(url, id: alert.id) { return image }
        }
        return nil
    }

    /// La imagen del aviso: se baja a un archivo temporal (iOS la copia a su lado).
    private static func attachment(_ url: String, id: String) async -> UNNotificationAttachment? {
        guard let link = URL(string: url) else { return nil }
        guard let (data, response) = try? await URLSession.shared.data(for: URLRequest(url: link, timeoutInterval: DS.Timing.releaseImageTimeout)),
              (response as? HTTPURLResponse)?.statusCode ?? 0 < 400, !data.isEmpty else { return nil }
        // Siempre como JPEG y reducida: metahub manda algunas en WebP (que el aviso no enseña) y en 1920 px (de más).
        guard let jpeg = ImagePipeline.downsample(data, maxPixel: DS.Image.notification)?.jpegData(compressionQuality: DS.Image.notificationQuality) else { return nil }
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("release-\(id.replacingOccurrences(of: ":", with: "-"))-\(UUID().uuidString).jpg")
        guard Log.attempt("ReleaseNotifier póster", { try jpeg.write(to: file, options: .atomic) }) != nil else { return nil }
        return try? UNNotificationAttachment(identifier: id, url: file, options: [UNNotificationAttachmentOptionsTypeHintKey: "public.jpeg"])
    }

    /// Los avisos de esa serie, fuera: los que ya llegaron y los que esperaban la mañana (al dejar de seguirla o esconderla).
    /// Los avisos de estreno que aún no salen (los del horario silencioso): se quitan todos.
    @MainActor static func cancelWaiting() async {
        let center = UNUserNotificationCenter.current()
        let waiting = await center.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix("release.") }
        if !waiting.isEmpty { center.removePendingNotificationRequests(withIdentifiers: waiting) }
    }

    /// Cambiaste el idioma de la app: lo que esperaba la mañana se vuelve a poner en el idioma nuevo.
    @MainActor static func relanguage() async {
        let center = UNUserNotificationCenter.current()
        let waiting = await center.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix("release.") }
        guard !waiting.isEmpty else { return }
        center.removePendingNotificationRequests(withIdentifiers: waiting)
        ReleaseAlerts(AppEnvironment.shared.services).unmarkSent(waiting.map { String($0.dropFirst("release.".count)) })
        await check(origin: "idioma")
    }

    /// Cualquier camino que deja de seguir una serie quita sus avisos (`FollowModel.stoppedFollowing`). Una vez, al arrancar.
    static func connect() {
        NotificationCenter.default.addObserver(forName: FollowModel.stoppedFollowing, object: nil, queue: .main) { note in
            let ids = note.userInfo?["ids"] as? [String] ?? []
            Task { @MainActor in for id in ids { await forget(id) } }
        }
    }

    @MainActor static func forget(_ metaID: String) async {
        let center = UNUserNotificationCenter.current()
        let delivered = await center.deliveredNotifications().filter { $0.request.content.threadIdentifier == thread(metaID) }.map(\.request.identifier)
        center.removeDeliveredNotifications(withIdentifiers: delivered)
        let waiting = await center.pendingNotificationRequests().filter { $0.content.threadIdentifier == thread(metaID) }.map(\.identifier)
        center.removePendingNotificationRequests(withIdentifiers: waiting)
    }

    /// Tocar el aviso o uno de sus botones.
    @MainActor static func handle(_ response: UNNotificationResponse) async {
        let info = response.notification.request.content.userInfo
        guard response.notification.request.identifier.hasPrefix("release."), let kind = info["kind"] as? String, let id = info["id"] as? String else { return }
        let video = info["video"] as? String
        let title = info["title"] as? String ?? ""
        let env = AppEnvironment.shared
        switch response.actionIdentifier {
        case Action.tv:
            await env.playOnTV(kind: kind, metaID: id, videoID: video, title: title)
        case Action.unfollow:
            _ = await env.follow.setFollowing(id, false)
            await forget(id)
        case Action.download:
            _ = await env.services.queueDownload(kind: kind, metaID: id, videoID: video ?? id, title: title, originalTitle: title, subtitle: "",
                                                 poster: String(format: ForYou.metahubPoster, id))
        default:   // «Ver» o tocar el aviso: ese episodio (antes tocarlo abría la ficha de la serie y había que buscarlo)
            let link: URL? = WidgetLink.play(kind: kind, id: id, video: video)
            if let link { await env.handle(url: link) }
        }
    }
}

/// Los botones de todos los avisos de la app, de una sola vez. Cada aviso registraba los suyos leyendo los de los demás y
/// escribiendo encima; al arrancar, los tres leían «ninguno» y el último borraba a los otros dos: avisos sin «Ver» ni
/// «Reintentar» (revisión del 28 nov 2026). Se vuelve a llamar al cambiar el idioma o «Usar con tu Orbital».
@MainActor enum NotificationButtons {
    static func register(language: String, tv: Bool) {
        UNUserNotificationCenter.current().setNotificationCategories([
            ReleaseNotifier.makeCategory(language: language, tv: tv),
            DownloadFailureNotifier.makeCategory(language: language),
            DebridRequestNotifier.makeCategory(language: language, tv: tv),
        ])
    }
}

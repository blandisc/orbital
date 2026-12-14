import UIKit
import UserNotifications
import WidgetKit   // `ControlCenter`: los botones del Centro de control
import OrbitalCore

/// Lo que iOS le pregunta a la app antes de que exista una vista: arrancar, orientación, avisos y la sesión de descargas.
final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        // Se registra antes de que termine de arrancar la app (lo exige iOS).
        ImagePipeline.shared.preconnect()   // lo primero: la conexión con las imágenes, mientras arranca lo demás
        DS.Mac.styleBarTitles()   // en la Mac, el título de cada pantalla con la escala de la Mac (no el de iPhone)
        InboxBackgroundTask.register()
        ReleaseNotifier.register()
        OpenRemoteIntent.open = { AppEnvironment.shared.ui.openRemote = true }   // el control del Centro de control abre el control
        OpenSimpsonsIntent.open = { AppEnvironment.shared.ui.openSimpsons = true }   // «Un Simpson al azar» del Centro de control
        // Los botones de los widgets: «Aquí» abre el enlace (reproducir donde ibas) y «En la TV» lo manda a tu Orbital sin abrir la app.
        OpenWidgetLinkIntent.open = { url in Task { await AppEnvironment.shared.handle(url: url) } }
        PlayOnTVIntent.send = { kind, metaID, videoID, name in
            guard ThisDevice.capabilities.console else { return false }
            await AppEnvironment.shared.silenceThisDevice()   // lo que va a la TV no suena también aquí (imagen en imagen)
            do { try await AppEnvironment.shared.services.orbital.play(kind: kind, metaID: metaID, videoID: videoID, title: name); return true }
            catch { return false }
        }
        // Los avisos de la app (tu tiempo de juego, la batería de la consola) se ven también con la app abierta. El delegado va
        // aquí (iOS entrega el toque de un aviso que abrió la app); los botones y los avisadores, después del primer cuadro.
        UNUserNotificationCenter.current().delegate = self
        // Abierta por detrás (sin ventana): no habrá primer cuadro, así que los avisadores se conectan ya.
        if application.applicationState == .background { Self.connectNotifiers() }
        return true
    }

    @MainActor private static var notifiersConnected = false
    /// Los botones de los avisos y quien los manda; una sola vez por arranque.
    @MainActor static func connectNotifiers() {
        guard !notifiersConnected else { return }
        notifiersConnected = true
        let services = AppEnvironment.shared.services
        // Los botones de los avisos (estrenos, descargas fallidas y «Ya está T1 E2» de tus pedidos a Real-Debrid, R10).
        NotificationButtons.register(language: services.appSettings.uiLanguage, tv: services.orbitalOn)
        DebridRequestNotifier.connect(AppEnvironment.shared)
        ReleaseNotifier.connect()
        AppearNotifier.connect(AppEnvironment.shared)   // R15: «Ya apareció…»
        Task { await GameAlerts.refresh() }   // NT-A: si ya diste permiso, el buzón al día para la TV
    }

    /// R6: lo que no hace falta para el primer cuadro va después de él (lo llama `RootView` en su primera tarea). Rapidez
    /// (9 dic 2026): los botones de los avisos, los avisadores y el buzón de juegos también, para que Inicio se pinte antes.
    @MainActor static func afterFirstFrame() {
        connectNotifiers()
        SiriPhrases.refresh()   // Siri vuelve a leer los títulos que conoce (Los Simpson, siempre)
        // Que el Centro de control vuelva a pintar nuestros botones con el ícono de esta versión (su galería guardaba los viejos).
        ControlCenter.shared.reloadAllControls()
    }

    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        Task { await GameAlerts.deliver(deviceToken) }
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                            withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        // La batería baja ya la dice el aviso de la app: con la app abierta no sale también el de iOS (salían los dos).
        if notification.request.identifier.hasPrefix(CompanionAlerts.batteryPrefix) { return completionHandler([]) }
        // Un pedido que termina mientras ves Biblioteca › Descargas: ya lo ves cambiar ahí, el aviso no sale (Fernando, 4 nov 2026).
        let identifier = notification.request.identifier
        nonisolated(unsafe) let completionHandler = completionHandler
        // AV-A (14 dic 2026): con la app abierta, un juego que tu Mac dejó listo ya lo avisa Orbital; el de la TV no sale también.
        if notification.request.trigger is UNPushNotificationTrigger,
           let game = notification.request.content.userInfo["game"] as? String {
            Task { @MainActor in completionHandler(await GameAlerts.saidInApp(game) ? [] : [.banner, .sound]) }
            return
        }
        Task { @MainActor in
            let seen = DebridRequestNotifier.requestHash(identifier) != nil && AppEnvironment.shared.ui.seeingDownloads
            completionHandler(seen ? [] : [.banner, .sound])
        }
    }

    /// Tocar un aviso o uno de sus botones («Ya está para ver»: Ver, Ver en la TV, Descargar; «Ya está T1 E2»: Ver ahora, Ver en la TV).
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                            withCompletionHandler completionHandler: @escaping () -> Void) {
        // iOS no marca estos valores como seguros entre hilos; solo se leen una vez en el hilo principal.
        nonisolated(unsafe) let response = response
        nonisolated(unsafe) let completionHandler = completionHandler
        Task { @MainActor in
            if GameReady.shared.handle(response) { completionHandler(); return }   // un juego que terminó de bajar (CD-B)
            if GameAlerts.handle(response) { completionHandler(); return }   // un juego que tu Mac preparó (NT-A)
            if await !DownloadFailureNotifier.handle(response), await !DebridRequestNotifier.handle(response) { await ReleaseNotifier.handle(response) }
            completionHandler()
        }
    }

    func application(_ application: UIApplication, supportedInterfaceOrientationsFor window: UIWindow?) -> UIInterfaceOrientationMask { Orientation.supported }

    func application(_ application: UIApplication, handleEventsForBackgroundURLSession identifier: String, completionHandler: @escaping () -> Void) {
        // Puede llegar antes de que exista ninguna vista: se arma el entorno (que reconecta la sesión de descargas) y se guarda aquí.
        // Solo la sesión de las descargas (la de «Probar la velocidad» se cancela al terminar: no hay nada que entregar).
        if identifier == GameDownloads.identifier {   // NB4: un juego que Orbital baja para XeniOS o Delta
            GameDownloads.local.alTerminarEventos = completionHandler
            return
        }
        guard identifier == BackgroundDownloadTransport.identifier else { return completionHandler() }
        AppEnvironment.shared.transport.backgroundCompletion = completionHandler
    }
}

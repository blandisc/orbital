import SwiftUI
import OrbitalCore
import OrbitalModels

extension AppEnvironment {
    func updateBackgroundWork(for phase: ScenePhase) {
        if phase == .background { InboxBackgroundTask.schedule(); ReleaseNotifier.schedule() }
        // Las descargas en cola se crean antes de irse (en segundo plano iOS las posterga): ver `Downloads.setBackgrounded`.
        if phase == .background || phase == .active {
            let background = phase == .background
            let id: UIBackgroundTaskIdentifier = background ? UIApplication.shared.beginBackgroundTask(withName: "orbital.downloads") : UIBackgroundTaskIdentifier.invalid
            Task {
                // Primero el carril (lo que arranque la cola al irte ya nace en segundo plano), luego la cola.
                await self.setDownloadsBackgrounded(background)
                await self.services.downloads.setBackgrounded(background)
                if id != UIBackgroundTaskIdentifier.invalid { UIApplication.shared.endBackgroundTask(id) }
            }
        }
    }
}

import SwiftUI

extension HomeView {
    /// La ficha de Los Simpson (~650 KB) fuera del arranque: primero Inicio y sus imágenes; si tocas la dona antes, la pide ella.
    /// Aparte de `HomeView.swift` para que no pase de su tope de renglones (30 nov 2026).
    func prefetchSimpsons() async {
        #if DEBUG
        if Demo.isOn, Demo.open?.hasPrefix("simpsons") == true {   // `-demo-open simpsons`: la ruleta sola
            await env.simpsons.prefetch(); rollingSimpsons = true; return
        }
        if Demo.isOn, Demo.widget != nil {   // la galería de widgets: también «Un Simpson del día»
            await SimpsonsWidgetPublisher.publishIfNeeded(env.simpsons, seasons: env.services.appSettings.simpsonsSeasons)
        }
        #endif
        try? await Task.sleep(for: .seconds(DS.Simpsons.prefetchDelay))
        await env.simpsons.prefetch()
        await SimpsonsWidgetPublisher.publishIfNeeded(env.simpsons, seasons: env.services.appSettings.simpsonsSeasons)   // el widget «Un Simpson del día»
    }
}

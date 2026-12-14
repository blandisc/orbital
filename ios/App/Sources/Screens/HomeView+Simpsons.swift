import SwiftUI
import OrbitalCore

extension HomeView {
    /// La dona (o el botón del Centro de control): una tirada nueva. La ruleta la abre la raíz (`AppUI.rollingSimpsons`), sobre
    /// el fondo de Inicio y saliendo de la dona.
    func rollSimpsons() {
        env.simpsons.signOff()   // tú pediste otro: el de antes ya no está al aire
        env.ui.simpsonsTint = tint.colors
        env.ui.simpsonsZoom = simpsonsZoom
        env.ui.rollingSimpsons = true
    }

    /// La ficha de Los Simpson (~650 KB) fuera del arranque: primero Inicio y sus imágenes; si tocas la dona antes, la pide ella.
    /// Aparte de `HomeView.swift` para que no pase de su tope de renglones (30 nov 2026).
    func prefetchSimpsons() async {
        #if DEBUG
        if Demo.isOn, Demo.open?.hasPrefix("simpsons") == true {   // `-demo-open simpsons`: la ruleta sola
            await env.simpsons.prefetch(); rollSimpsons(); return
        }
        if Demo.isOn, Demo.widget != nil {   // la galería de widgets: también «Un Simpson del día»
            await SimpsonsWidgetPublisher.publishIfNeeded(env.simpsons, seasons: env.services.appSettings.simpsonsSeasons)
        }
        #endif
        _ = await Task.nap(for: .seconds(DS.Simpsons.prefetchDelay))
        await env.simpsons.prefetch()
        await SimpsonsWidgetPublisher.publishIfNeeded(env.simpsons, seasons: env.services.appSettings.simpsonsSeasons)   // el widget «Un Simpson del día»
    }
}

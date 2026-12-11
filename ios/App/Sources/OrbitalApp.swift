import CoreSpotlight
import SwiftUI
import AVFoundation
import OrbitalCore

@main
struct OrbitalApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @State private var env = AppEnvironment.shared

    init() {
        // El idioma de Orbital como idioma preferido de la app (cuenta desde el siguiente arranque): así `Locale.current` ya es
        // español y los textos salen de la tabla en memoria. Con un idioma distinto al del sistema, SwiftUI releía y volvía a
        // analizar `Localizable.strings` del disco por cada texto, en el hilo principal: 16 % de cambiar de pestaña en la Mac
        // (Fernando, 22 nov 2026: «le pico en Explorar y se tarda 3 segundos»).
        let language = AppEnvironment.shared.language
        if (UserDefaults.standard.stringArray(forKey: "AppleLanguages") ?? []).first != language {
            UserDefaults.standard.set([language], forKey: "AppleLanguages")
        }
        MacStrings.install()   // en la Mac, los textos dicen «Mac» y «haz clic», no «iPad» y «toca»
        DiskSpace.warm()   // el espacio libre, medido por detrás: la ficha y Descargas nunca esperan al disco
        // Video con sonido aunque el teléfono esté en silencio (como cualquier reproductor).
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback)
        StreamLinks.shared.enable()   // «Ver» abre la dirección final de Torrentio, resuelta desde la ficha (sin otra vuelta)
        #if AETHER_ENGINE
        EnginePrewarm.install()   // «Ver» arranca con el principio del video que se bajó desde la ficha
        #endif
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .overlay { DSCutProbe() }   // A1/A2: el medidor de texto cortado (solo con sus banderas de prueba)
                .environment(env)
                .environment(\.locale, env.uiLocale)
                .environment(\.debridTVNotices, env.services.debridRequests.notifiesTVRequests)   // R14-B: «¿Qué es esto?» lo dice
                .environment(\.shelfWeeklyArt, ShelfWeeklyArt { [env] id in env.repisa.weeklyList(id).map { DS.Collections.art($0.art, id: id) } })   // los íconos de «Esta semana» en la repisa
                .environment(\.titleName, TitleDoor(names: env.services.titleNames))   // un solo nombre por título
                .onAppear { env.applyAppearance() }   // Ajustes › Apariencia (por omisión, la del iPhone), en la ventana
                .tint(DS.primary)
                .toggleStyle(.orbital)   // todo interruptor, prendido en turquesa (`DSSwitchStyle`)
                .tracksWindowSize()   // el tamaño de la ventana para las pantallas (`WindowMetrics`)
                .tracksDuoHalfOpen(Binding(get: { WindowMetrics.shared.halfOpen }, set: { WindowMetrics.shared.updateHalfOpen($0) }))   // DU5-A
                .onAppear { AppWindows.applyMinimumSize() }   // la ventana no se achica más que un iPhone SE (Mac, iPad)
                .onOpenURL { url in Task { await env.handle(url: url) } }
                .onContinueUserActivity(CSSearchableItemActionType) { a in if let url = SpotlightIndex.link(a) { Task { await env.handle(url: url) } } }   // Spotlight
        }
        .commands { AppCommands() }   // la barra de menús del iPad con teclado y de la Mac
        #if targetEnvironment(macCatalyst)
        // AJ-C (11 dic 2026): Ajustes en su propia ventana, como en Mail o Safari (⌘, la abre o la trae al frente).
        WindowGroup(id: SettingsWindow.id) {
            SettingsWindowRoot()
                .environment(env)
                .environment(\.locale, env.uiLocale)
                .environment(\.debridTVNotices, env.services.debridRequests.notifiesTVRequests)
                .environment(\.titleName, TitleDoor(names: env.services.titleNames))
                .tint(DS.primary)
                .toggleStyle(.orbital)
                .macDefaults()
        }
        #endif
    }
}

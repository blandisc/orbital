import SwiftUI
import OrbitalCore
import OrbitalModels

/// Lo que abre la demo de las capturas (`-demo-open`, `-start-tab`); separado de `RootView.swift` el 7 dic 2026 por su tope.
extension MainTabs {
    /// Solo la pestaña (repetible: no abre nada encima dos veces).
    func forceDemoTab() {
        #if DEBUG
        if Demo.isOn { setTab(Demo.tab) } else if let start = Demo.startTab { setTab(start) }
        #endif
    }

    func openDemoScreen() {
        #if DEBUG
        guard Demo.isOn else { return }
        setTab(Demo.tab)
        // `-demo-open settings-avatar` (la hoja del avatar) también vive en Ajustes.
        if Demo.open?.hasPrefix("settings") == true || Demo.open == "year" || Demo.open == "orbital-setup" { paths[currentTab].append(SettingsRoute()) }
        if Demo.open == "repisa" { setTab(1); paths[1].append(RepisaRoute()) }   // `-demo-open repisa`: Colecciones
        if Demo.open == "watching" { setTab(1); paths[1].append(WatchingRoute()) }   // `-demo-open watching`: Lo que ves
        // `-demo-open history` / `vistas`: Guardado › Vistas › Historial o Vistas (capturas; la pestaña la elige `LibrarySavedView`).
        if Demo.open == "history" || Demo.open == "vistas" { setTab(AppEnvironment.downloadsTab) }
        if let id = Demo.repisa { setTab(1); paths[1].append(RepisaRoute()); paths[1].append(id) }   // `-demo-repisa oscar`: una colección
        if let list = Demo.list, let colon = list.firstIndex(of: ":") {   // `-demo-list season:navidad`: una lista por dentro (LI-A)
            let kind = String(list[..<colon]), id = String(list[list.index(after: colon)...])
            let kinds: [String: CollectionRoute.Kind] = ["season": .season, "genre": .genre, "award": .award, "year": .year, "studio": .studio]
            setTab(1)
            if kind == "weekly" { paths[1].append(WeeklyListRoute(id: id)) } else if let k = kinds[kind] { paths[1].append(CollectionRoute(kind: k, id: id)) }
        }
        if let title = Demo.title {
            let route = TitleRoute(kind: title.kind, metaID: title.id, title: "", poster: nil)
            if titleAsPanel { titleHost.show(route) } else { paths[currentTab].append(route) }
        }
        if let id = Demo.mediaTitle { paths[currentTab].append(MiMediaTitleRoute(id: id)) }
        if let id = Demo.playDownload { Task { await env.playDownloaded(metaID: String(id.split(separator: ":").first ?? ""), videoID: id) } }
        #endif
    }
}

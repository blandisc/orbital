@preconcurrency import CoreSpotlight
import OrbitalCore
import OrbitalModels
import AppIntents
import SwiftUI

/// Spotlight (1 dic 2026): lo de «Seguir viendo» y Mi lista aparece al buscar en el iPhone; tocarlo abre su ficha con el
/// mismo enlace que el widget (`WidgetLink.title`). Se reemplaza entero cada vez que cambian (nada viejo se queda).
enum SpotlightIndex {
    private static let domain = "orbital.titles"
    @MainActor private static var last: [SpotlightTitle] = []

    @MainActor static func publish(_ titles: [SpotlightTitle]) {
        var seen = Set<String>()
        let unique = titles.filter { seen.insert($0.id).inserted }
        guard unique != last else { return }
        last = unique
        let items = unique.compactMap { t -> CSSearchableItem? in
            guard let url = WidgetLink.title(kind: t.kind, id: t.id) else { return nil }
            let attributes = CSSearchableItemAttributeSet(contentType: .content)
            attributes.title = t.name
            attributes.alternateNames = t.original == t.name ? nil : [t.original]
            attributes.contentDescription = t.kind == "series" ? String(localized: "Serie") : String(localized: "Película")
            attributes.thumbnailURL = t.poster.flatMap(URL.init(string:))
            let item = CSSearchableItem(uniqueIdentifier: url.absoluteString, domainIdentifier: domain, attributeSet: attributes)
            // El mismo título que Siri conoce (`OrbitalTitle`, por su nombre original): Spotlight los une (AR5, iOS 27).
            #if compiler(>=6.4)
            if #available(iOS 27.0, *) { item.relatedAppEntityIdentifier = EntityIdentifier(for: OrbitalTitle(id: t.original)) }
            #endif
            return item
        }
        let index = CSSearchableIndex.default()
        index.deleteSearchableItems(withDomainIdentifiers: [domain]) { _ in index.indexSearchableItems(items) }
    }

    /// Tocaste un resultado de Spotlight: el enlace de su ficha.
    static func link(_ activity: NSUserActivity) -> URL? {
        (activity.userInfo?[CSSearchableItemActivityIdentifier] as? String).flatMap(URL.init(string:))
    }
}

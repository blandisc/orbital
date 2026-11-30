import Foundation
import OrbitalAddons
import OrbitalCore

/// Favoritos y tus listas de Trakt desde la ficha («Guardar en…»).
extension TitleModel {
    // MARK: favoritos de Trakt
    /// El corazón: lo cambia al instante y lo manda a Trakt. Sin conexión se queda guardado en el iPhone y llega a Trakt en
    /// cuanto se pueda (como la watchlist); si Trakt no lo acepta (ya tienes 100) regresa a como estaba y la ficha dice por qué.
    /// Inicio se entera al momento (`FavoriteChange`). Devuelve si quedó como pediste (para ofrecer «Deshacer»).
    @discardableResult
    public func toggleFavorite() async -> Bool {
        guard let trakt = services.trakt, trakt.linked, metaID.hasPrefix("tt") else { return false }
        // Un segundo toque mientras va el primero no manda «quitar» junto con «agregar» (Trakt quedaba al revés de lo visto).
        guard favoriteWrites == 0 else { return false }
        message = nil
        let want = !isFavorite
        isFavorite = want
        favoriteWrites += 1
        defer { favoriteWrites -= 1 }
        do {
            try await trakt.setFavorite(imdb: metaID, series: kind == "series", add: want)
            services.traktOutbox.settled(target: TraktOutbox.favorites, imdb: metaID)
            // Sin borrar la caché de Para ti: los favoritos no se guardan ahí (los recuerda `Trakt`, con `last_activities`).
        } catch where TraktOutbox.retryable(error) {
            services.traktOutbox.enqueue(.init(target: TraktOutbox.favorites, imdb: metaID, series: kind == "series", add: want))
            message = "Guardado en el iPhone: llega a Trakt en cuanto haya conexión."
            messageTone = .info
        } catch {
            isFavorite = !want
            message = Self.favoriteFailure(error)
            messageTone = .error
            return false
        }
        FavoriteChange.post(Suggestion(kind: kind, imdb: metaID, title: title, poster: poster ?? String(format: ForYou.metahubPoster, metaID),
                                       wide: background ?? "", reason: .inList(ForYou.favoritesName)), add: want)
        return true
    }

    /// Lo que dice la ficha si el corazón no se pudo cambiar: el tope de 100 tal cual (ya dice qué hacer); lo demás, con su causa.
    nonisolated static func favoriteFailure(_ error: Error) -> String {
        if case TraktError.invalid(let text)? = error as? TraktError { return text }
        return "No pude cambiar tus favoritos de Trakt: \(error)"
    }

    // MARK: tus listas de Trakt
    /// Tus listas y en cuáles está este título (una consulta por lista: suelen ser pocas).
    public func loadLists() async {
        guard let trakt = services.trakt, trakt.linked, metaID.hasPrefix("tt") else { lists = []; return }
        loadingLists = true
        defer { loadingLists = false }
        // Sin conexión: las listas que ya conocías (y lo pendiente encima), para poder elegir igual.
        let outbox = services.traktOutbox
        guard let all = try? await trakt.ownLists() else {
            // Se recuerdan ya ordenadas (recientes primero): sin conexión salen en el mismo orden que la última vez.
            let id = metaID
            lists = outbox.cachedLists.map { SavedList(id: $0.id, name: $0.name, contains: outbox.pending(target: $0.id, imdb: id) ?? false) }
            listsFromMemory = true
            return
        }
        let id = metaID
        let found = await withTaskGroup(of: (Int, SavedList).self) { group in
            for (i, l) in all.enumerated() {
                group.addTask { (i, SavedList(id: l.id, name: l.name, contains: ((try? await trakt.listMembers(l.id)) ?? []).contains(id), updatedAt: l.updatedAt)) }
            }
            var out: [(Int, SavedList)] = []
            for await r in group { out.append(r) }
            return out.sorted { $0.0 < $1.0 }.map(\.1)
        }
        let ordered = SaveSheetPlan.order(found)
        outbox.remember(lists: ordered.map { ($0.id, $0.name) })
        lists = ordered
        listsFromMemory = false
    }

    /// Cuántas listas esperar en «Guardar en…» antes de que lleguen (las de la última vez): sus esqueletos apartan su lugar.
    public var expectedListCount: Int { lists?.count ?? services.traktOutbox.cachedLists.count }

    public func toggleList(_ listID: String) async {
        // Un segundo toque mientras va el primero no manda «quitar» en paralelo con «agregar» (Trakt quedaba al revés de lo visto).
        guard !togglingLists.contains(listID) else { return }
        guard let trakt = services.trakt, var all = lists, let i = all.firstIndex(where: { $0.id == listID }) else { return }
        togglingLists.insert(listID)
        defer { togglingLists.remove(listID) }
        message = nil
        let want = !all[i].contains
        all[i].contains = want
        lists = all
        do {
            try await trakt.setListItem(listID: listID, imdb: metaID, series: kind == "series", add: want)
            services.traktOutbox.settled(target: listID, imdb: metaID)
            await services.forYou.clearCache(["trakt:list:\(listID)", "trakt:listkeys"])   // solo esa lista (y «Guardado» de las fichas)
        } catch where TraktOutbox.retryable(error) {
            services.traktOutbox.enqueue(.init(target: listID, imdb: metaID, series: kind == "series", add: want))
            message = "Guardado en el iPhone: llega a Trakt en cuanto haya conexión."
            messageTone = .info
        } catch {
            if var back = lists, let j = back.firstIndex(where: { $0.id == listID }) { back[j].contains = !want; lists = back }
            message = "No pude cambiar tu lista de Trakt: \(error)"
            messageTone = .error
        }
    }

    /// Una lista nueva en Trakt, ya con este título.
    public func createList(named name: String) async {
        guard let trakt = services.trakt, trakt.linked else { return }
        do {
            let made = try await trakt.createList(name: name)
            // Que Guardado › Listas y «Mover a…» la vean ya, no hasta 15 min después (como `SavedModel.createList`).
            services.traktOutbox.remember(lists: services.traktOutbox.cachedLists + [(made.id, made.name)])
            await services.forYou.clearCache(["trakt:lists"])
            // Recién hecha: va arriba de tus listas (las fijas, abajo, no se mueven).
            lists = SaveSheetPlan.order((lists ?? []) + [SavedList(id: made.id, name: made.name, contains: false, updatedAt: Date())])
            await toggleList(made.id)
        } catch { message = "No pude crear la lista: \(error)"; messageTone = .error }
    }
}

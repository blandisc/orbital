import SwiftUI
import OrbitalCore
import OrbitalModels

/// Piezas de Para ti que conocen el entorno de la app: las acciones de una sugerencia, el póster de estante y el filtro por tipo.

/// Las acciones de una sugerencia (mantener el dedo sobre un póster, o «Más» en el destacado): ver, Mi lista, descargar, la TV y «No me interesa».
/// Lee el entorno como opcional: el menú contextual y su vista previa se arman a veces fuera del árbol de la app (R1).
struct SuggestionActions: View {
    @Environment(AppEnvironment.self) private var appEnv: AppEnvironment?
    private var env: AppEnvironment { appEnv ?? .shared }
    let suggestion: Suggestion
    var includeWatch = true
    /// Dentro de una de tus listas (Inicio y su «Ver todo»): en vez de «Guardar» y «No me interesa», «Quitar de …» (eso hace
    /// `onDismiss`); y en una película, «Marcar como vista».
    var list: SaveDestination? = nil
    /// Una película marcada como vista: Trakt la saca sola de tu watchlist (la pantalla la quita ya).
    var onWatched: ((Suggestion) -> Void)? = nil
    /// Su «Deshacer»: regresa a la fila lo que `onWatched` quitó.
    var onUnwatched: ((Suggestion) -> Void)? = nil
    /// En tus favoritos (Para ti › Tuyo › Favoritos): «Quitar de favoritos» (eso hace `onDismiss`) en vez de «No me interesa».
    var favorite = false
    /// En una de tus listas de Trakt (o Mi lista) desde Para ti: «Quitar de esta lista» (eso hace `onDismiss`).
    var ownList = false
    let onDismiss: (Suggestion) -> Void

    var body: some View {
        if includeWatch { Button("Ver", systemImage: "play.fill") { Task { await env.play(suggestion) } } }
        if list == nil { Button("Guardar en Mi lista", systemImage: DS.Symbol.save) { Task { await env.save(suggestion) } } }   // a la lista por omisión (`SaveDestination`)
        Button("Descargar", systemImage: "arrow.down.circle") { Task { await env.download(suggestion) } }
        if env.services.orbital.isConfigured {
            Button("Ver en la TV", systemImage: "tv.and.mediabox") { Task { await env.playOnTV(kind: suggestion.kind, metaID: suggestion.imdb, videoID: env.videoID(for: suggestion), title: suggestion.title) } }
        }
        if list != nil, suggestion.kind == "movie" {
            Button("Marcar como vista", systemImage: "checkmark.circle") {
                Task { if await env.markWatched(suggestion, onUndo: { onUnwatched?(suggestion) }), list != nil { onWatched?(suggestion) } }
            }
        }
        if list != nil {
            Button("Quitar de Mi lista", systemImage: DS.Symbol.removeFromList, role: .destructive) { onDismiss(suggestion) }
        } else if ownList {
            Button("Quitar de esta lista", systemImage: DS.Symbol.removeFromList, role: .destructive) { onDismiss(suggestion) }
        } else if favorite {
            Button("Quitar de favoritos", systemImage: "heart.slash", role: .destructive) { onDismiss(suggestion) }
        } else {
            Button("No me interesa", systemImage: "hand.thumbsdown", role: .destructive) { onDismiss(suggestion) }
        }
    }
}

/// Un póster de un estante: toca para abrir la ficha (con una háptica suave), mantén para el menú.
struct ShelfPoster: View {
    @Environment(\.titleName) var titleName
    let suggestion: Suggestion
    let style: ShelfPlan.Style
    let inList: Bool
    /// El porqué en el póster (cuándo sale, «N.º 3 en Netflix»), si lo hay.
    var badge: PosterBadge? = nil
    /// El ancho del póster (más chico dentro de «Porque viste»).
    var width: CGFloat = DS.Poster.railWidth
    /// En tu lista de Favoritos: su menú ofrece «Quitar de favoritos» (no «No me interesa»).
    var favorite = false
    /// Un estante de una lista tuya: su menú dice «Quitar de esta lista» (no «No me interesa»).
    var ownList = false
    /// Un toque en el marcador de Mi lista lo quita de ahí (con «Deshacer»).
    var unbookmark: (() -> Void)? = nil
    /// Las entradas de Para ti (EN1 póster grande, EN2 paisaje con logo); `.classic`, el póster de siempre.
    var entrada: ShelfEntrada = .classic
    let onDismiss: (Suggestion) -> Void
    @State private var taps = 0

    var body: some View {
        Group {
            let s = suggestion, name = titleName(suggestion.title, id: suggestion.imdb, kind: suggestion.kind)
            if style == .top10, let rank = suggestion.rank {
                TitleNavigationLink(route: s.route) { RankedPosterCard(rank: rank, title: name, poster: s.poster, fallback: s.posterFallback, movement: s.movement, isNew: s.isNew, zoom: s.route) }.buttonStyle(.plain)
            } else if entrada == .poster {
                TitleNavigationLink(route: s.route) { EntradaPoster(title: name, poster: s.poster, isNew: s.isNew) }.buttonStyle(.plain)
            } else if entrada == .landscape {
                TitleNavigationLink(route: s.route) {
                    EntradaLandscape(title: name, wide: s.wide, logo: titleName.logo(s.logo, for: s.title, id: s.imdb, kind: s.kind), reason: Text(badgeKey(s.reason)))
                }
                .buttonStyle(.plain)
            } else {
                TitleLink(route: suggestion.route, badge: badge.flatMap(badgeText), badgeSymbol: badge.flatMap(badgeSymbol), platformRank: platformRank, bookmarked: inList, unbookmark: unbookmark, rank: style == .platform ? suggestion.rank : nil, width: width,
                          detail: yearAndKind(year: suggestion.year.map(String.init) ?? "", kind: suggestion.kind))
            }
        }
        .simultaneousGesture(TapGesture().onEnded { taps += 1 })
        .dsFeedback(.impact(flexibility: .soft), trigger: taps)
        .contextMenu { SuggestionActions(suggestion: suggestion, favorite: favorite, ownList: ownList, onDismiss: onDismiss) }
    }

    /// «N.º 3 en Netflix» no va en texto: es la píldora de la plataforma, con su logo.
    private var platformRank: (rank: Int, platform: String)? {
        if case .rank(let n, let platform) = badge { return (n, platform) }
        return nil
    }
}

/// Cuándo sale, con el calendario antes: «Hoy», «Mañana» o el día completo («Domingo»). Antes «Sale el domingo», que no
/// cabía en un póster y se cortaba («Sale el do…»; Fernando, 2 nov 2026, F2). El puesto en una plataforma va en su píldora
/// (`PlatformBadge`).
@MainActor func badgeText(_ badge: PosterBadge) -> LocalizedStringKey? {
    switch badge {
    case .rank: return nil
    case .airs(let day):
        if Calendar.current.isDateInToday(day) { return "Hoy" }
        if Calendar.current.isDateInTomorrow(day) { return "Mañana" }
        let locale = AppEnvironment.shared.uiLocale
        return "\(day.formatted(.dateTime.weekday(.wide).locale(locale)).capitalized(with: locale))"
    }
}

/// El ícono de la placa de un póster: el calendario cuando dice cuándo sale.
func badgeSymbol(_ badge: PosterBadge) -> String? {
    if case .airs = badge { return "calendar" }
    return nil
}

/// Los nombres de los estantes: los de la consola vienen ya con su texto; los de este iPhone se nombran por su id.
@MainActor func shelfTitle(_ plan: ShelfPlan) -> Text {
    // En español se usa el texto de la TV tal cual; en inglés, las listas conocidas con su nombre traducido (la TV manda español).
    let english = AppEnvironment.shared.services.appSettings.uiLanguage == "en"
    // Mi lista y Favoritos se llaman igual en toda la app, aunque la TV las mande con otro nombre («Tu watchlist»).
    if english || ["watchlist", ForYou.favoritesList].contains(plan.id), let known = knownShelfTitle(plan) { return known }
    if !plan.title.isEmpty { return Text(verbatim: plan.title) }
    if let known = knownShelfTitle(plan) { return known }
    return Text(verbatim: plan.list.brand.flatMap { brand in Tmdb.platforms.first { $0.brand == brand }?.name } ?? plan.id)
}

/// El nombre de una lista que el iPhone conoce (para nombrarla en su idioma); nil si es un catálogo de complemento.
@MainActor private func knownShelfTitle(_ plan: ShelfPlan) -> Text? {
    let brand = plan.list.brand.flatMap { brand in Tmdb.platforms.first { $0.brand == brand }?.name } ?? plan.list.brand
    // Sin marca no se puede nombrar («Top 10 en »): se deja el título de la TV.
    if plan.id.hasPrefix("chart:") { return brand.map { Text("Top 10 en \($0)") } }
    if plan.id.hasPrefix("jw:") { return brand.map { Text("Tendencias en \($0)") } }
    switch plan.id {
    case "mine": return Text("Tus series")
    case "watchlist": return Text("Mi lista")   // el mismo nombre que su renglón en «Tuyo» y que Inicio
    case ForYou.favoritesList: return Text("Favoritos")
    case "recs": return Text("Recomendadas")
    case "trend": return Text("En tendencia")
    case "popular": return Text("Lo más popular")
    case "critics": return Text("Aprobadas por la crítica")
    default: return nil
    }
}

/// El nombre de un estante como texto (el widget «Mosaico de una lista» lo guarda): las mismas reglas que `shelfTitle`.
@MainActor func shelfName(_ plan: ShelfPlan) -> String {
    let english = AppEnvironment.shared.services.appSettings.uiLanguage == "en"
    let brand = plan.list.brand.flatMap { brand in Tmdb.platforms.first { $0.brand == brand }?.name } ?? plan.list.brand
    let language = AppEnvironment.shared.services.appSettings.uiLanguage
    func tr(_ key: String) -> String { Strings.tr(key, language: language) }   // en el idioma de la app, no en el del sistema
    func known() -> String? {
        if plan.id.hasPrefix("chart:") { return brand.map { String(format: tr("Top 10 en %@"), $0) } }
        if plan.id.hasPrefix("jw:") { return brand.map { String(format: tr("Tendencias en %@"), $0) } }
        switch plan.id {
        case "mine": return tr("Tus series")
        case "watchlist": return tr("Mi lista")
        case ForYou.favoritesList: return tr("Favoritos")
        case "recs": return tr("Recomendadas")
        case "trend": return tr("En tendencia")
        case "popular": return tr("Lo más popular")
        case "critics": return tr("Aprobadas por la crítica")
        default: return nil
        }
    }
    if english || ["watchlist", ForYou.favoritesList].contains(plan.id), let name = known() { return name }
    if !plan.title.isEmpty { return plan.title }
    return known() ?? brand ?? plan.id
}

@MainActor func shelfMeta(_ plan: ShelfPlan) -> Text? {
    let english = AppEnvironment.shared.services.appSettings.uiLanguage == "en"
    if !plan.list.meta.isEmpty, !english { return Text(verbatim: plan.list.meta) }
    if plan.id.hasPrefix("chart:") { return Text("Esta semana en México") }
    if plan.id.hasPrefix("jw:") { return Text("Tendencia en JustWatch · México") }
    switch plan.id {
    case "mine": return Text("Las que estás viendo")
    case "watchlist": return Text("Lo que dejaste pendiente")
    case "recs": return Text("Por lo que has visto")
    case "trend": return Text("Lo más visto esta semana en Trakt")
    case "popular": return Text("De todos los tiempos")
    case "critics": return Text("Películas y series recientes con buena crítica")
    default: return plan.style == .platform ? Text("Lo más popular") : plan.id.hasPrefix("addon:") ? addonEyebrow : Text("Una lista para ti")
    }
}

/// Cómo guarda «Para ti › Listas» su filtro (el control es `DSKindFilter`, el de toda la app).
enum KindFilter: String { case all, series, movie }

/// Un póster de un estante de Para ti con su menú, el mismo en la fila y en su «Ver todo»: en tus Favoritos, «Quitar de
/// favoritos» (en Trakt, con «Deshacer»); en los demás, «No me interesa». Una sola pieza para que las dos no se separen.
struct PlanPoster: View {
    @Environment(AppEnvironment.self) private var env
    let suggestion: Suggestion
    let plan: ShelfPlan
    let model: ParaTiModel
    var style: ShelfPlan.Style
    var badge: PosterBadge? = nil
    var width: CGFloat = DS.Poster.railWidth
    var entrada: ShelfEntrada = .classic

    var body: some View {
        let _ = model.track()   // el modelo llega suelto: así se vuelve a pintar cuando cambia
        let favorites = plan.id == ForYou.favoritesList
        let own = TitleActions.isEditable(listID: plan.id)
        // En Mi lista todo está ahí: el marcador sobra.
        ShelfPoster(suggestion: suggestion, style: style, inList: plan.id != "watchlist" && model.watchlistKeys.contains(suggestion.imdb),
                    badge: badge, width: width, favorite: favorites, ownList: own, unbookmark: { unbookmark() }, entrada: entrada) { dismissed in
            Task {
                if favorites { await env.removeFavorite(dismissed) }
                else if own { await removeFromShelf(dismissed) }
                else { await model.dismiss(dismissed) }
            }
        }
    }

    /// Quitar de la lista de este estante (Mi lista o una tuya de Trakt), con «Deshacer».
    private func removeFromShelf(_ s: Suggestion) async {
        await env.edit(s, list: plan.id, name: plan.title, add: false) { shown in model.setShown(s, inList: plan.id, shown: shown) }
    }

    /// El marcador de Mi lista en un póster de otro estante: un toque lo quita de Mi lista (Fernando, 6 nov 2026: «le picaba
    /// donde está el elemento de que está guardado y no hacía nada»).
    private func unbookmark() {
        let s = suggestion, model = model
        Task { await env.edit(s, list: "watchlist", name: "", add: false) { shown in model.setShown(s, inList: "watchlist", shown: shown) } }
    }
}


/// Las listas que traen tus complementos: sin ellos en esta versión (Orbital, App Store), no se nombran.
@MainActor private var addonEyebrow: Text {
    AppEnvironment.shared.services.capabilities.instantStreams ? Text("De tus complementos") : Text("De tus listas")   // edición: el primero solo con instantStreams
}

/// Cómo se pinta un estante de Para ti: el póster de siempre o una de las entradas (plan del motor de recomendación, 3 dic 2026).
enum ShelfEntrada { case classic, poster, landscape }

/// EN8 en Para ti: la banda con atmósfera, hecha con el estante de tendencias (o el segundo). Una por pantalla.
struct ForYouBand: View {
    let model: ParaTiModel
    let plans: [ShelfPlan]
    let reveal: () -> Void
    @Environment(AppEnvironment.self) private var env

    /// Qué entrada lleva cada estante: los Top 10 su cifra (EN4); los demás, EN1 y EN2 alternados.
    static func entrada(_ plan: ShelfPlan, index: Int) -> ShelfEntrada {
        guard plan.style != .top10, plan.style != .platform else { return .classic }
        return index.isMultiple(of: 2) ? .poster : .landscape
    }

    /// Las filas de arriba: las generales menos la que se volvió la banda (EN8), para no salir dos veces.
    static func rows(_ generalShelves: [ShelfPlan], model: ParaTiModel) -> [ShelfPlan] {
        let band = ForYouBand.items(model, plans: generalShelves).count == DS.Entrada.bandCount ? ForYouBand.source(generalShelves)?.id : nil
        let rows = generalShelves.filter { $0.id != band }
        // Al pasar de tendencias a una selección temática, la fuente sigue accesible sin mover la primera fila.
        if let source = generalShelves.first(where: { $0.id == band }),
           rows.isEmpty || model.exploration.journey?.scene != nil {
            return rows + [source]
        }
        return rows
    }

    /// De qué estante sale la banda: tendencias (o el segundo). Ese estante ya no se pinta como fila: la banda lo reemplaza.
    static func source(_ plans: [ShelfPlan]) -> ShelfPlan? { plans.first { $0.id == "trend" } ?? (plans.count > 1 ? plans[1] : nil) }

    /// PV-A (Fernando, 3 dic 2026: «para esta noche viene muy similar a lo que viene en la pantalla principal»): lo de la
    /// banda, sin nada que ya salga en otra fila de aquí, y elegido por estado de ánimo (`Mood`): de las que tienen suficientes,
    /// una distinta cada día. Siempre llena, y bajo un ánimo solo van los suyos (4 dic 2026, con la TV: «De miedo» traía una
    /// comedia navideña de relleno): un ánimo sale si tiene `moodMinimum` nuevos y `bandCount` en total (los repetidos de
    /// otra fila, al final). Sin ánimo («Lo que todos están viendo»), lo que no se repite y, al final, lo que sí.
    ///
    /// Motor fresco (MO, 7 dic 2026): sin lo que ya viste; el ánimo cambia por turno (`Motor.pickMood`, nunca el del turno
    /// anterior) y dentro del ánimo rota con el cansancio (`Motor.bandItems`), no siempre los primeros seis. El turno, el
    /// cansancio y lo visto los calcula el modelo al cargar (con TV, el turno de la TV).
    static func pick(_ model: ParaTiModel, plans: [ShelfPlan]) -> (mood: Mood?, items: [Suggestion]) {
        guard let source = source(plans) else { return (nil, []) }
        let elsewhere = model.visibleShelves.filter { $0.id != source.id }
        let taken = Set(elsewhere.flatMap { model.items(for: $0).prefix(DS.Entrada.bandAvoid).map(\.imdb) })
        var seen = Set<String>()
        let all = model.items(for: source).filter { !$0.wide.isEmpty && !model.motorWatched.contains($0.motorID) && seen.insert($0.imdb).inserted }
        let fresh = all.filter { !taken.contains($0.imdb) }
        let moods = Mood.allCases.filter { m in
            fresh.filter(m.fits).count >= DS.Entrada.moodMinimum && all.filter(m.fits).count >= DS.Entrada.bandCount
        }
        let turn = model.motorTurn.number, fatigue = model.motorFatigue, away = model.platformsAway   // FR-5 A: lo de fuera baja
        if let id = Motor.pickMood(moods.map(\.id), turn: turn), let mood = moods.first(where: { $0.id == id }) {
            return (mood, Motor.bandItems(all.filter(mood.fits), taken: taken, turn: turn, fatigue: fatigue, count: DS.Entrada.bandCount, away: away))
        }
        let extra = all.count < DS.Entrada.bandCount ? elsewhere.flatMap { model.items(for: $0) }.filter {
            !$0.wide.isEmpty && !model.motorWatched.contains($0.motorID) && seen.insert($0.imdb).inserted
        } : []
        return (nil, Motor.bandItems(all + extra, taken: taken, turn: turn, fatigue: fatigue, count: DS.Entrada.bandCount, away: away))
    }
    static func items(_ model: ParaTiModel, plans: [ShelfPlan]) -> [Suggestion] { pick(model, plans: plans).items }

    /// Los estados de ánimo de «Para esta noche»: lo que dice arriba y qué títulos caben.
    enum Mood: CaseIterable {
        case laugh, scare, short, thrill
        /// El id de la TV (laugh, scare, short, thrill): el mismo ánimo en el mismo turno en los dos aparatos.
        var id: String { "\(self)" }
        var eyebrow: Text {
            switch self {
            case .laugh: Text("Para reír")
            case .scare: Text("De miedo")
            case .short: Text("Cortas, de menos de hora y media")
            case .thrill: Text("De acción")
            }
        }
        func fits(_ s: Suggestion) -> Bool {
            let g = Set(s.genres.map { $0.lowercased() })
            switch self {
            case .laugh: return g.contains("comedy")
            case .scare: return g.contains("horror")
            case .short: return s.kind == "movie" && (s.runtime ?? .max) <= DS.Entrada.shortMinutes
            case .thrill: return g.contains("action") || g.contains("thriller")
            }
        }
    }

    var body: some View {
        let _ = model.track()
        let (mood, items) = Self.pick(model, plans: plans)
        JourneyBand(model: model, reveal: reveal, fallback: items, eyebrow: mood?.eyebrow ?? Text("Lo que todos están viendo"))
    }
}

/// EN5 en Explorar: «Llega pronto» (los estrenos de cine de tu país), cada uno con «Avísame». Sin clave de TMDB, nada.
struct ComingSoonShelf: View {
    @State private var model = Self.shared
    @MainActor static let shared = ModelObserver(ComingSoonModel(AppEnvironment.shared.services))
    @Environment(AppEnvironment.self) private var env

    var body: some View {
        let m = model.model
        // Sin estrenos no existe (ni vacío: la pila le daría su aire y el hueco saldría doble); la carga, `ExploreEntradas.load`.
        if !m.items.isEmpty {
            Shelf(title: Text("Llega pronto"), eyebrow: Text("Estrenos en cines")) {
                ForEach(m.items) { r in ComingSoonEntry(release: r, model: m) { toggle(r) } }
            }
        }
    }

    static func load() async {
        let m = shared.model
        await m.load()
        #if DEBUG
        if Demo.isOn {   // la Mac no tiene clave de TMDB: estrenos de ejemplo para ver la fila
            m.showDemo(DemoHTTPClient.demoIMDb.prefix(5).enumerated().map { i, pair in
                UpcomingRelease(tmdbID: 900 + i, title: pair.1, poster: String(format: ForYou.metahubPoster, pair.0), backdrop: nil, date: Date().addingTimeInterval(Double(3 + i * 6) * 86_400))
            })
        }
        #endif
    }

    /// La campana (Fernando, 4 dic 2026): picarla la guarda (vibra leve y se prende en turquesa, sin aviso abajo); picarla otra
    /// vez la saca y abajo sale «Ya no te aviso» con «Deshacer».
    private func toggle(_ r: UpcomingRelease) {
        let language = env.services.appSettings.uiLanguage
        if model.model.toggle(r) {
            Task { await ComingSoonNotifier.schedule(r, language: language) }
            // Que se note que quedó guardado (Fernando, 4 dic 2026: «debería parecer que se guardó, no sale»), con Deshacer.
            env.notify("Te aviso cuando se estrene", detail: r.title, tone: .success, actionTitle: "Deshacer", actionSymbol: "arrow.uturn.backward") { [model] in
                guard model.model.reminds(r), !model.model.toggle(r) else { return }
                ComingSoonNotifier.cancel(r)
            }
        } else {
            ComingSoonNotifier.cancel(r)
            env.notify("Ya no te aviso", detail: r.title, tone: .info, actionTitle: "Deshacer", actionSymbol: "arrow.uturn.backward") { [model] in
                guard !model.model.reminds(r), model.model.toggle(r) else { return }
                Task { await ComingSoonNotifier.schedule(r, language: language) }
            }
        }
    }
}

/// EN5: «Llega pronto» (en Screens: lee el modelo de recordatorios, cosa de pantalla, no del catálogo). Un póster como el de cualquier fila (Fernando, 3 dic 2026: «me gustaría que fueran pósters, no la
/// imagen esta horizontal»); arriba la fecha (EN-5A), la campana de vidrio en la esquina del póster (se prende en turquesa
/// cuando ya te avisamos, con «Te aviso cuando se estrene · Deshacer») y, abajo, el nombre.
struct ComingSoonEntry: View {
    let release: UpcomingRelease
    /// La campana lee el modelo ella misma (Fernando, 4 dic 2026: al picarla se guardaba pero no cambiaba de color, porque
    /// el estante de arriba no se volvía a pintar).
    let model: ComingSoonModel
    let toggle: () -> Void
    private var reminded: Bool { model.track(); return model.reminds(release) }
    @Environment(\.locale) private var locale
    @Environment(\.titleName) private var titleName
    @Environment(AppEnvironment.self) private var env
    @State private var route: TitleRoute?

    var body: some View {
        let language = locale.language.languageCode?.identifier ?? "es"
        let days = release.daysLeft()
        // El mismo nombre que en el resto de la pantalla (15 dic 2026: «Severance» aquí y «Separación» en la fila de abajo): ya con
        // su IMDb, el nombre en tu idioma.
        let name = titleName(release.title, id: route?.metaID, kind: "movie")
        VStack(alignment: .leading, spacing: DS.Space.s1) {
            // EN-5A (7 dic 2026, como la TV): la fecha va arriba del póster («10 dic · en 4 días»; a más de una semana, solo la
            // fecha), en turquesa si ya lo pediste; abajo, solo el nombre.
            Text(verbatim: Self.when(release.date, days: days, language: language)).recipe(.data, color: reminded ? DS.eyebrow : DS.textMuted).lineLimit(1)
            Group {
                // Picarlo abre su ficha (Fernando, 3 dic 2026: «que cuando le piques al contenido te mande a su página»).
                if let route { TitleNavigationLink(route: route) { poster(name) }.buttonStyle(.plain) } else { poster(name) }
            }
                .overlay(alignment: .topTrailing) {
                    // Pedido, la campana se llena y se prende en turquesa y da un saltito: se sabe que sí te vamos a avisar.
                    DSIconButton(symbol: reminded ? "bell.fill" : "bell", label: reminded ? "Te aviso ese día" : "Avísame",
                                 size: .small, kick: reminded ? 1 : 0, tint: reminded ? DS.eyebrow : nil, action: toggle)
                        .padding(DS.Space.s1)
                        .accessibilityIdentifier("coming-remind")
                }
            // En dos renglones, como el momento (antes «Everything Every…»); los de un renglón guardan el lugar y quedan al ras.
            Text(verbatim: name).recipe(.label).lineLimit(2, reservesSpace: true)
        }
        .frame(width: DS.Poster.railWidth)
        .dsFeedback(.impact(weight: .light), trigger: reminded)   // guardar y sacar vibran leve
        .task(id: release.tmdbID) {
            // Su ficha se abre por IMDb: TMDB lo dice una vez y ya.
            guard route == nil else { return }
            do {
                if let imdb = try await env.services.tmdb.details(kind: "movie", tmdbID: release.tmdbID).imdb {
                    route = TitleRoute(kind: "movie", metaID: imdb, title: release.title, poster: release.poster)
                }
            } catch { /* sin red: el póster no abre nada todavía */ }
        }
    }

    private func poster(_ name: String) -> some View {
        // Sin imagen, el póster no repite el nombre: ya va abajo (15 dic 2026, salía dos veces).
        PosterView(url: release.poster, title: "", fallback: release.backdrop).accessibilityHidden(true)
            .clipShape(RoundedRectangle(cornerRadius: DS.Radius.card, style: .continuous))
            .entradaEdge(radius: DS.Radius.card)
    }

    /// «12 dic · en 5 días» («mañana», «hoy»): la fecha y cuánto falta, en un renglón. A más de una semana, solo la fecha
    /// (crítica del 4 dic 2026: «19 dic · en 15 dí…» se cortaba en el póster).
    static func when(_ date: Date, days: Int, language: String) -> String {
        let day = Strings.date(date, .dayMonthShort, language: language)
        if days > 7 { return day }
        let left = switch days {
        case ...0: Strings.tr("hoy", language: language)
        case 1: Strings.tr("mañana", language: language)
        default: String(format: Strings.tr("en %lld días", language: language), days)
        }
        return "\(day) · \(left)"
    }
}

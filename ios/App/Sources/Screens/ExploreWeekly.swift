import SwiftUI
import OrbitalCore
import OrbitalModels

/// «Esta semana» en Explorar (Fernando, 23 nov 2026, ED-B y ED-C): las listas de `listas/explorar.json` que tocan hoy. Primero
/// los especiales de temporada (los de Halloween y Navidad de Los Simpson, el terror en octubre), luego las listas famosas que
/// rotan cada lunes. Cada tarjeta es como las de Premios (abanico de pósters, nombre y de qué se trata debajo) y abre su
/// colección, la misma pantalla que Criterion o el Top 250. Sin tabla ni copia guardada, la sección no sale.
struct ExploreWeekly: View {
    @Environment(AppEnvironment.self) private var env
    /// OE-A (Fernando, 8 dic 2026): Explorar va Temporada, Para hoy, Descubre, el momento, «Ver todas las listas» y Colecciones,
    /// igual en la TV. Cada parte es una de estas: sus entradas de lista (`ListEntry`; la de Navidad en Springfield, su portada
    /// `SeasonCover`, NS-A), con sus películas sin repetir ninguna en la pantalla (`RepisaModel.exploreEntries`).
    let section: RepisaModel.ExploreSection

    var body: some View {
        let model = env.repisa
        let _ = model.track()
        let entries = model.exploreEntries.filter { $0.section == section }
        if !entries.isEmpty {
            VStack(alignment: .leading, spacing: DS.Layout.titleToContent) {
                switch section {
                case .season: EmptyView()   // la de temporada trae su porqué («Cada diciembre», «Para esta temporada»)
                case .today: DSChapterHead(label: Text("Para hoy"), symbol: CollectionSection.weekly.symbol)
                case .discover: DSChapterHead(label: CollectionSection.weekly.title, symbol: CollectionSection.weekly.symbol)
                }
                VStack(alignment: .leading, spacing: DS.Layout.betweenSubsections) {
                    ForEach(entries) { entry in
                        if entry.list.cover == true {
                            SeasonCover(entry: entry, language: env.services.appSettings.uiLanguage, opened: { env.repisa.noteListOpened($0) })
                        } else {
                            ListEntry(entry: entry, language: env.services.appSettings.uiLanguage, opened: { env.repisa.noteListOpened($0) })
                        }
                    }
                }
            }
            // Lo que estuvo en pantalla cansa para el siguiente turno si no lo abres (LR-A).
            .onAppear { model.noteListsShown(entries.map(\.id)) }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("explore-\(String(describing: section))")
        }
    }

    /// LN-A (7 dic 2026): el porqué en turquesa, qué es como título y la fuente como dato gris. Sin porqué (las de temporada),
    /// el nombre y de qué se trata, como antes.
    static func header(_ words: ExploreList.Words?, list: ExploreList?, fallback: String) -> some View {
        VStack(alignment: .leading, spacing: DS.Space.s1) {   // el mismo aire que `DSSectionHead` (iban pegados, 11 dic 2026)
            if let eyebrow = words?.eyebrow, !eyebrow.isEmpty { Text(verbatim: eyebrow).recipe(.eyebrow, color: DS.eyebrow).lineLimit(1).minimumScaleFactor(DS.Size.titleShrink) }
            Text(verbatim: words?.title ?? fallback).recipe(.cardTitle, color: DS.text).lineLimit(2)
            if let source = list?.source, !source.isEmpty { Text(verbatim: source).recipe(.data, color: DS.textMuted).lineLimit(1).minimumScaleFactor(DS.Size.titleShrink) }
            else if let about = words?.about, !about.isEmpty { Text(verbatim: about).recipe(.footnote, color: DS.textMuted).lineLimit(1).minimumScaleFactor(DS.Size.titleShrink) }
        }
    }

    /// La imagen de un capítulo («serie:temporada:episodio»), la misma fuente que el resto de los capítulos.
    static func still(_ item: CanonCollection.Item) -> String? {
        let parts = item.imdb.split(separator: ":")
        guard parts.count == 3 else { return nil }
        return "https://episodes.metahub.space/\(parts[0])/\(parts[1])/\(parts[2])/w780.jpg"
    }
}

/// «Ver todas las listas» (LR-A, 7 dic 2026): las ocho que rotan, con su porqué, qué son y su fuente. Tocar una la abre aunque
/// no toque en este turno.
struct AllListsRoute: Hashable {}

/// «Ver todas las listas» (OE-A: después del momento y antes de Colecciones). El cambio de turno vive en `ListsView`, fuera de
/// la lista perezosa (aquí abajo no corría si no habías bajado hasta él).
struct AllListsLink: View {
    @Environment(AppEnvironment.self) private var env

    var body: some View {
        let model = env.repisa
        let _ = model.track()
        Group {
            if !model.wheelLists.isEmpty {
                NavigationLink(value: AllListsRoute()) {
                    HStack(spacing: DS.Space.s2) {
                        Text("Ver todas las listas").recipe(.label, color: DS.accent)
                        Image(systemName: "chevron.right").font(DS.TextRecipe.label.font).foregroundStyle(DS.accent).accessibilityHidden(true)
                    }
                    .padding(.horizontal, DS.Space.gutter)
                    .frame(minHeight: DS.Size.touchTarget, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("weekly-all-lists")
            }
        }

    }
}

struct AllListsView: View {
    @Environment(AppEnvironment.self) private var env

    var body: some View {
        let model = env.repisa
        let _ = model.track()
        let ui = env.services.appSettings.uiLanguage
        ScrollView {
            LazyVStack(alignment: .leading, spacing: DS.Layout.titleToContent) {
                ForEach(model.wheelLists) { list in
                    let art = DS.Collections.art(list.art, id: list.id)
                    NavigationLink(value: WeeklyListRoute(id: list.id)) {
                        HStack(spacing: DS.Space.s2) {
                            CollectionIconEmblem(slug: art, name: list.words(ui).title, size: DS.Collections.stripEmblem, glow: DS.Collections.artTint(art))
                            ExploreWeekly.header(list.words(ui), list: list, fallback: list.title)
                            Spacer(minLength: DS.Space.s2)
                            Image(systemName: "chevron.right").font(DS.TextRecipe.label.font).foregroundStyle(DS.textMuted).accessibilityHidden(true)
                        }
                        .padding(.horizontal, DS.Space.gutter)
                        .frame(minHeight: DS.Size.touchTarget)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .simultaneousGesture(TapGesture().onEnded { model.noteListOpened(list.id) })
                    .accessibilityIdentifier("all-lists-\(list.id)")
                }
            }
            .padding(.top, DS.Space.s2)
            .padding(.bottom, DS.Layout.screenBottom)
        }
        .background(Backdrop())
        .dsInlineTitle("Todas las listas")
        .task { await model.loadWeekly() }
    }
}

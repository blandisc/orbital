import SwiftUI
import OrbitalCore
import OrbitalModels

/// La entrada de una lista en Explorar (OE-A, Fernando, 8 dic 2026; la misma pieza que `list-entry.js` de la TV): el porqué en
/// turquesa, qué es y su fuente en gris; unas 6 sin ver que eligió el motor (`RepisaModel.exploreEntries`: nunca una que ya
/// enseñó otra entrada de arriba) y, abajo, el botón común «Ver la lista completa ›» con cuántas tiene. Opciones, no conteo: sin
/// lo que falta ni barra (el avance vive solo en Colecciones).
struct ListEntry: View {
    let entry: RepisaModel.ExploreEntry
    /// El idioma de la app (lo pone la pantalla: la pieza no lee el estado de la app).
    let language: String
    /// Abriste la lista completa (la pantalla lo anota en la repisa).
    let opened: (String) -> Void

    var body: some View {
        let ui = language
        let words = entry.list.words(ui)
        let art = DS.Collections.art(entry.list.art, id: entry.list.id)
        VStack(alignment: .leading, spacing: DS.Layout.titleToContent) {
            // EXP-9: el título en el margen de la app, como las demás secciones; el emblema de la lista va a la derecha.
            HStack(spacing: DS.Space.s2) {
                ExploreWeekly.header(words, list: entry.list, fallback: entry.list.title)
                Spacer(minLength: 0)
                CollectionIconEmblem(slug: art, name: words.title, size: DS.Collections.stripEmblem, glow: DS.Collections.artTint(art))
            }
            .padding(.horizontal, DS.Space.gutter)
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(alignment: .top, spacing: DS.Space.s2) {
                    ForEach(entry.picks) { item in
                        if let still = ExploreWeekly.still(item) {
                            TitleNavigationLink(route: RepisaCollectionView.titleRoute(item)) {
                                StillCard(title: item.title, art: still, data: item.year.map { [String($0)] } ?? [], fallback: item.poster)   // no-es-título: el nombre de un capítulo de la lista, no el de la serie
                            }
                            .buttonStyle(.plain)
                        } else {
                            TitleLink(route: RepisaCollectionView.titleRoute(item), detail: item.year.map { Text(verbatim: String($0)) })
                        }
                    }
                }
                .scrollTargetLayout()
                .environment(\.posterCaptions, false)
            }
            .rowEdge(.bleeds)
            .contentMargins(.horizontal, DS.Space.gutter, for: .scrollContent)
            .scrollTargetBehavior(.viewAligned)
            .pagingArrows()
            ListMoreLink(id: entry.list.id, total: entry.total, episodes: entry.picks.allSatisfy { $0.episode != nil }, opened: opened)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("list-entry-\(entry.list.id)")
    }
}

/// El botón común al pie de toda entrada de lista: «Ver la lista completa ›» y, en gris, cuántas tiene. Abre la lista entera.
struct ListMoreLink: View {
    let id: String
    let total: Int
    var episodes = false
    /// En la portada amarilla (NS-A), en tinta: el turquesa no se lee sobre amarillo.
    var color: Color = DS.accent, muted: Color = DS.textMuted
    var inset: CGFloat = DS.Space.gutter
    let opened: (String) -> Void

    var body: some View {
        NavigationLink(value: WeeklyListRoute(id: id)) {
            HStack(spacing: DS.Space.s2) {
                Text("Ver la lista completa").recipe(.label, color: color)
                Image(systemName: "chevron.right").font(DS.TextRecipe.label.font).foregroundStyle(color).accessibilityHidden(true)
                Spacer(minLength: DS.Space.s2)
                Text(episodes ? "\(String(total)) capítulos" : "\(String(total)) películas").recipe(.data, color: muted)
            }
            .padding(.horizontal, inset)
            .frame(minHeight: DS.Size.touchTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .simultaneousGesture(TapGesture().onEnded { opened(id) })
        .accessibilityIdentifier("list-more-\(id)")
    }
}

/// NS-A (Fernando, 8 dic 2026): la portada propia de Navidad en Springfield (y de la Casita del horror): amarilla, con su porqué
/// («Cada diciembre»), su nombre y sus capítulos sin ver en cápsulas que abren el capítulo directo.
struct SeasonCover: View {
    let entry: RepisaModel.ExploreEntry
    let language: String
    let opened: (String) -> Void

    var body: some View {
        let words = entry.list.words(language)
        VStack(alignment: .leading, spacing: DS.Space.s2) {
            if let eyebrow = words.eyebrow { Text(verbatim: eyebrow).recipe(.eyebrow, color: DS.Simpsons.coverInk) }
            Text(verbatim: words.title).recipe(.section, color: DS.Simpsons.coverInk).lineLimit(2)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: DS.Space.s2) {
                    ForEach(entry.picks) { item in
                        TitleNavigationLink(route: RepisaCollectionView.titleRoute(item), identifier: "season-chip-\(item.imdb)") {
                            Text(verbatim: Self.chip(item)).recipe(.label, color: DS.Simpsons.coverInk).lineLimit(1).minimumScaleFactor(DS.Size.titleShrink)   // no-es-título: el nombre de un capítulo
                                .frame(minHeight: DS.Size.touchTarget)
                        }
                        .dsGlassButton()
                    }
                }
            }
            .rowEdge(.inCard)
            .pagingArrows()
            ListMoreLink(id: entry.list.id, total: entry.total, episodes: true, color: DS.Simpsons.coverInk, muted: DS.Simpsons.coverInk, inset: 0, opened: opened)
        }
        .padding(DS.Space.s4)
        .background(DS.Simpsons.amarillo, in: RoundedRectangle(cornerRadius: DS.Radius.xl, style: .continuous))
        .padding(.horizontal, DS.Space.gutter)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("season-cover-\(entry.list.id)")
    }

    /// «T7 · El robo de la Navidad».
    static func chip(_ item: CanonCollection.Item) -> String {
        let parts = item.imdb.split(separator: ":")
        return parts.count == 3 ? "T\(parts[1]) · \(item.title)" : item.title   // no-es-título: el nombre de un capítulo de la lista
    }
}

import SwiftUI
import OrbitalCore
import OrbitalModels

/// La entrada de una lista en Explorar (OE-A, Fernando, 8 dic 2026; la misma pieza que `list-entry.js` de la TV): el porqué en
/// turquesa, qué es y su fuente en gris; unas 6 sin ver que eligió el motor (`RepisaModel.exploreEntries`: nunca una que ya
/// enseñó otra entrada de arriba). El encabezado abre la lista entera, con la flecha de «Ver todo» en el título y cuántas tiene en
/// el dato gris (EX-5, Fer, 15 dic 2026; antes un renglón propio al pie de cada una). Opciones, no conteo: sin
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
            ListOpenLink(id: entry.list.id, opened: opened) {
                HStack(spacing: DS.Space.s2) {
                    CollectionIconEmblem(slug: art, name: words.title, size: DS.Collections.stripEmblem, glow: DS.Collections.artTint(art))
                    ExploreWeekly.header(words, list: entry.list, fallback: entry.list.title,
                                         count: ExploreWeekly.count(entry.total, episodes: entry.picks.allSatisfy { $0.episode != nil }),
                                         editorial: entry.section == .discover)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, DS.Space.gutter)
            }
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
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("list-entry-\(entry.list.id)")
    }
}

/// El encabezado de una entrada de lista que abre la lista entera (EX-5): todo el encabezado es el botón, como «Ver todo».
struct ListOpenLink<Label: View>: View {
    let id: String
    let opened: (String) -> Void
    @ViewBuilder let label: Label

    var body: some View {
        NavigationLink(value: WeeklyListRoute(id: id)) {
            label.frame(minHeight: DS.Size.touchTarget).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .simultaneousGesture(TapGesture().onEnded { opened(id) })
        .accessibilityHint(Text("Ver todo"))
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
            ListOpenLink(id: entry.list.id, opened: opened) {
                VStack(alignment: .leading, spacing: DS.Space.s2) {
                    if let eyebrow = words.eyebrow { Text(verbatim: eyebrow).recipe(.eyebrow, color: DS.Simpsons.coverInk) }
                    Text(verbatim: words.title).withTitleChevron(tint: DS.Simpsons.coverInk).recipe(.section, color: DS.Simpsons.coverInk).fixedSize(horizontal: false, vertical: true).multilineTextAlignment(.leading)
                    ExploreWeekly.count(entry.total, episodes: true).recipe(.data, color: DS.Simpsons.coverInk).fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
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

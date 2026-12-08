import SwiftUI
import OrbitalCore
import OrbitalModels

/// Una lista de «Descubre» abierta (Fernando, 4 dic 2026): se ve como «Lo más popular hoy», una cuadrícula de pósters normal,
/// no como una colección (sin palomitas en blanco y negro ni calificaciones). Si es de capítulos (Navidad Simpson), cada
/// capítulo con su imagen y su nombre, no el póster de la serie repetido. Las colecciones (`RepisaCollectionView`) no cambian.
struct WeeklyListRoute: Hashable { let id: String }

struct WeeklyListView: View {
    let id: String
    @Environment(AppEnvironment.self) private var env

    var body: some View {
        let model = env.repisa
        let _ = model.track()
        let collection = model.weekly.first { $0.id == id } ?? model.extra[id]
        let items = collection?.items ?? []
        // Una receta («hoy-»): su nombre («Para reírte a carcajadas»); una lista, qué es («Las mejores de la historia»).
        let words = model.weeklyList(id)?.words(env.services.appSettings.uiLanguage)
        let name = (id.hasPrefix(RepisaModel.todayPrefix) ? words?.eyebrow : nil) ?? words?.title ?? id
        ScrollView {
            if !items.isEmpty, items.allSatisfy({ ExploreWeekly.still($0) != nil }) {
                // Como «Todo lo que sigues»: dos por renglón (más a lo ancho y nunca sobre el pliegue del Duo).
                LazyVGrid(columns: DS.Poster.pairColumns(spacing: DS.Space.s2, wideMin: DS.Poster.stillWideMin), spacing: DS.Space.s4) {
                    ForEach(items) { item in
                        TitleNavigationLink(route: RepisaCollectionView.titleRoute(item)) {
                            StillCard(title: item.title, art: ExploreWeekly.still(item), data: item.year.map { [String($0)] } ?? [], width: nil, fallback: item.poster)   // no-es-título: el nombre de un capítulo de la lista
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, DS.Space.gutter)
                .padding(.top, DS.Space.s2)
                .padding(.bottom, DS.Layout.screenBottom)
            } else {
                SortableGrid(listID: "weekly-\(id)", items: items.map(Self.suggestion), collections: env.collections, loading: items.isEmpty) { s, width in
                    TitleLink(route: TitleRoute(kind: s.kind, metaID: s.imdb, title: s.title, poster: s.poster), width: width,
                              detail: yearAndKind(year: s.year.map(String.init) ?? "", kind: s.kind))
                }
                .padding(.top, DS.Space.s2)
                .padding(.bottom, DS.Layout.screenBottom)
            }
        }
        .scrollEdgeEffectStyle(.hard, for: .top)   // el título no queda encima de los pósters
        .background(Backdrop())
        .dsInlineTitle(Text(verbatim: name))
        .task { await model.loadWeekly(); await model.loadList(id) }
    }

    static func suggestion(_ item: CanonCollection.Item) -> Suggestion {
        Suggestion(kind: item.kind, imdb: item.imdb, title: item.title, year: item.year, poster: item.poster, wide: "", reason: .popular)
    }
}

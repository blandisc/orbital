import SwiftUI
import OrbitalCore
import OrbitalModels

/// «Retoma tus series» en Explorar (RT-A · RC-1 · RU-1, Fernando, 5 dic 2026): las series que dejaste a medias hace más de
/// dos meses (`DroppedRule`), en una tira con su avance y dónde ibas. Tocar una abre su ficha; mantener, «No me interesa».
struct HomeRetoma: View {
    @State private var model = Self.shared
    @MainActor static let shared = ModelObserver(RetomaModel(AppEnvironment.shared.services))
    @Environment(\.titleName) private var titleName
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        // Sin series no existe (ni vacío: la pila le daría su aire y el hueco saldría doble); la carga, `ExploreEntradas.load`.
        if !model.model.series.isEmpty {
            VStack(alignment: .leading, spacing: DS.Layout.titleToContent) {
                DSSectionHead(title: Text("Retoma tus series"), eyebrow: Text("Las dejaste a medias"))
                    .padding(.horizontal, DS.Space.gutter)
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(alignment: .top, spacing: DS.Space.s2) {
                        ForEach(model.model.series) { card($0) }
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
            .accessibilityIdentifier("home-retoma")
        }
    }

    @Environment(\.dynamicTypeSize) private var typeSize

    private func card(_ s: DroppedSeries) -> some View {
        VStack(alignment: .leading, spacing: DS.Space.s1) {
            TitleLink(route: TitleRoute(kind: "series", metaID: s.id, title: s.name, poster: s.poster), progress: s.progress)
            Text(verbatim: titleName(s.name, id: s.id, kind: "series")).recipe(.footnote).lineLimit(typeSize.isAccessibilitySize ? nil : 1)
            Text(spot(s)).recipe(.caption, color: DS.textMuted).lineLimit(typeSize.isAccessibilitySize ? nil : 1)
        }
        .frame(width: DS.Poster.railWidth, alignment: .leading)
        .contextMenu {
            Button("No me interesa", systemImage: "hand.thumbsdown") { withAnimation(DS.Motion.fold(reduceMotion)) { model.model.dismiss(s.id) } }
        }
    }

    /// «T1 E6 · hace 8 meses».
    private func spot(_ s: DroppedSeries) -> LocalizedStringKey {
        let ago = Date(timeIntervalSince1970: s.lastWatched).formatted(.relative(presentation: .named))
        guard let season = s.season, let episode = s.episode else { return "\(ago)" }
        return "T\(String(season)) E\(String(episode)) · \(ago)"
    }
}

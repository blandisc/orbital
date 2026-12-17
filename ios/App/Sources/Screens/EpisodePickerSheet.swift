import SwiftUI
import OrbitalCore

/// «Elegir episodio» después de una orden de voz: la lista sale en el teléfono (la TV sigue con lo que veían) y tocar uno lo
/// pone en la TV, con su fuente recomendada y donde ibas. Sin especiales ni episodios que aún no salen.
struct EpisodePickerSheet: View {
    let title: String
    /// El que se ve ahora en la TV, para marcarlo.
    let currentVideoID: String?
    let load: () async -> [Season]
    let play: (Season, Episode) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var seasons: [Season]?
    @State private var season: Int?

    var body: some View {
        NavigationStack {
            Group {
                if let seasons, !seasons.isEmpty {
                    List {
                        Section {
                            ForEach(episodes(seasons)) { episode in row(seasons, episode) }
                        } header: {
                            seasonPicker(seasons)
                        }
                    }
                    .listStyle(.plain)
                } else if seasons != nil {
                    DSEmptyState(symbol: "list.bullet", title: Text("No encontré los episodios"), message: Text("Pídelo por voz: «pon The Office temporada 2 episodio 5»."))
                } else {
                    DSLoadingState().frame(maxHeight: .infinity)
                }
            }
            .navigationTitle(Text(verbatim: title)).navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cerrar") { dismiss() } } }
        }
        .task {
            let loaded = await load()
            // Abre en la temporada de lo que se ve ahora (o en la primera).
            season = loaded.first { s in s.episodes.contains { $0.id == currentVideoID } }?.season ?? loaded.first?.season
            seasons = loaded
        }
        .presentationDetents([.large])
    }

    private func episodes(_ seasons: [Season]) -> [Episode] { seasons.first { $0.season == season }?.episodes ?? [] }

    /// Las temporadas en la lista desplegable (la misma pieza que la ficha y Mi media).
    private func seasonPicker(_ seasons: [Season]) -> some View {
        DSSeasonMenu(seasons: seasons.map(\.season), selection: Binding(get: { season ?? seasons.first?.season ?? 1 }, set: { season = $0 }))
            .padding(.vertical, DS.Space.s2)
    }

    private func row(_ seasons: [Season], _ episode: Episode) -> some View {
        let current = episode.id == currentVideoID
        return HStack(spacing: DS.Space.s2) {
            PosterView(url: episode.thumbnail, title: episode.title, aspect: DS.Poster.stillAspect)
                .frame(width: DS.Poster.railWidth)
                .contentShape(Rectangle())
                .onTapGesture { playEpisode(seasons, episode) }
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: DS.Space.s1) {
                Button { playEpisode(seasons, episode) } label: {
                    VStack(alignment: .leading, spacing: DS.Space.s1) {
                        Text(verbatim: "\(episode.episode) · \(episode.title)").recipe(.cardTitle).lineLimit(2)
                        if current { Text("En la TV ahora").recipe(.caption, color: DS.live) }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityHint(Text("Ponerlo en la TV"))
                .accessibilityIdentifier("episode-\(episode.id)")
                if !episode.overview.isEmpty {
                    FoldingText(text: episode.overview, lines: 2, recipe: .caption, color: DS.textMuted,
                                identifier: "episode-synopsis-more", animatesLayout: false, trailingDisclosure: true)
                }
            }
        }
        .listRowBackground(current ? DS.live.opacity(DS.Opacity.selectedFill) : Color.clear)
    }

    private func playEpisode(_ seasons: [Season], _ episode: Episode) {
        guard let selected = seasons.first(where: { $0.season == season }) else { return }
        play(selected, episode)
        dismiss()
    }
}

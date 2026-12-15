import SwiftUI
import OrbitalCore
import OrbitalModels

// Piezas del reproductor: los botones con nombre, «Audio y subtítulos» (`SubtitleDock`) y sus partes.

/// Los episodios de la serie dentro del reproductor.

/// «Episodios» en el reproductor: las temporadas en cápsulas y, debajo, cada episodio con su imagen, su número y su nombre.
/// El que suena dice «Viendo» y el siguiente «Siguiente». Tocar uno lo pone; mientras eliges, el video sigue.
struct EpisodesPanel: View {
    let seasons: [Season]
    let current: String
    let next: String?
    /// Los que se pueden poner (viendo un archivo descargado, solo los bajados); los demás se ven atenuados.
    let playable: Set<String>?
    let pick: (String) -> Void
    let done: () -> Void
    @State private var season: Int?
    /// El renglón más alto y el lugar que hay para la lista: se enseñan solo renglones enteros (en el Duo cerrado se veía uno
    /// con pedacitos arriba y abajo).
    @State private var rowHeight: CGFloat = 0
    @State private var room: CGFloat = 0

    var body: some View {
        let shown = season ?? seasons.first { $0.episodes.contains { $0.id == current } }?.season ?? seasons.first?.season
        VStack(alignment: .leading, spacing: DS.Space.s2) {
            HStack {
                Text("Episodios").recipe(.cardTitle, color: DS.text)
                Spacer()
                Button(action: done) { Text("Listo").font(DS.TextRecipe.label.font) }
                    .dsPrimaryButton(size: .small)
                    .accessibilityIdentifier("episodes-done")
            }
            if seasons.count > 1 {
                // Las cápsulas «T1, T2…» van solo aquí, sobre el video; la ficha usa la lista desplegable (Fernando, 1 nov 2026).
                DSSeasonPicker(seasons: seasons.map(\.season), selection: Binding { shown ?? 0 } set: { season = $0 })
            }
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: DS.Space.s2) {
                        ForEach(seasons.first { $0.season == shown }?.episodes ?? []) { ep in
                            row(ep, season: shown ?? 0).id(ep.id)
                                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { rowHeight = max(rowHeight, $0) }
                        }
                    }
                    .scrollTargetLayout()
                }
                .scrollBounceBehavior(.basedOnSize)
                .scrollTargetBehavior(.viewAligned)   // al soltar, un renglón entero arriba
                .frame(height: wholeRows, alignment: .top)
                .onChange(of: seasons.count, initial: true) { proxy.scrollTo(current, anchor: wholeRows.map { $0 < rowHeight * 3 } == true ? .top : .center) }
                .onChange(of: wholeRows) { proxy.scrollTo(current, anchor: (wholeRows ?? 0) < rowHeight * 3 ? .top : .center) }
            }
            .frame(maxHeight: .infinity, alignment: .top)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { room = $0 }
        }
        .padding(DS.Space.s4)
        .playerSheetGlass(in: RoundedRectangle(cornerRadius: DS.PlayerPanel.radius, style: .continuous))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("episodes-panel")
    }

    /// El alto de la lista en renglones enteros: los que quepan en el lugar que hay (al menos uno).
    private var wholeRows: CGFloat? {
        guard rowHeight > 0, room > 0 else { return nil }
        let step = rowHeight + DS.Space.s2
        let rows = max(1, ((room + DS.Space.s2) / step).rounded(.down))
        return min(room, rows * step - DS.Space.s2)
    }

    private func row(_ ep: Episode, season: Int) -> some View {
        let now = ep.id == current, upcoming = ep.id == next
        let available = playable?.contains(ep.id) ?? true
        return Button { if !now { pick(ep.id) } } label: {
            HStack(spacing: DS.Space.s2) {
                PosterView(url: ep.thumbnail, title: "", aspect: DS.Poster.stillAspect, bleed: true)
                    .frame(width: DS.PlayerPanel.episodeThumb)
                    .clipShape(RoundedRectangle(cornerRadius: DS.Radius.sm, style: .continuous))
                VStack(alignment: .leading, spacing: DS.Space.s1) {
                    Text(verbatim: "E" + String(ep.episode)).recipe(.caption)
                    Text(verbatim: ep.title).recipe(.labelLarge, color: DS.text).lineLimit(2)
                    if now { Text("Viendo").recipe(.badge, color: DS.brandMoon) }
                    else if upcoming { Text("Siguiente").recipe(.badge, color: DS.accent) }   // no es un aviso: sin el ámbar de DS.warning
                    else if !available { Text("No descargado").recipe(.caption) }
                }
                Spacer(minLength: 0)
                // CL-C: el que suena, en turquesa (relleno suave y palomita), como lo elegido en las demás hojas.
                if now { Image(systemName: DS.Symbol.done).font(DS.TextRecipe.label.font).foregroundStyle(DS.brandMoon).accessibilityHidden(true) }
            }
            .padding(DS.Space.s2)
            .playerSheetSelected(now)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!available)
        .opacity(available ? 1 : DS.Opacity.disabled)
        .accessibilityLabel(Text("Temporada \(Int(season)), episodio \(Int(ep.episode)), \(ep.title)"))
        .accessibilityValue(now ? Text("Viendo") : upcoming ? Text("Siguiente") : Text(verbatim: ""))
        .accessibilityAddTraits(now ? .isSelected : [])
    }
}

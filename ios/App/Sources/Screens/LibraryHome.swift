import SwiftUI
import OrbitalCore
import OrbitalModels

/// Una de las partes de Guardado en pantalla completa, desde su fila en Biblioteca de la Mac («Mi lista ›»).
struct LibrarySavedRoute: Hashable { let tab: SavedTab }

/// Biblioteca en todos los aparatos (BI-A del 9 dic 2026 la llevó también al iPhone: una sola pantalla de filas, sin pestañas
/// de texto arriba). Antes, en la Mac y el iPad ancho (BI-A, 22 nov 2026: «replanteamiento completo de biblioteca porque se ve muy mal»): sin la columna de la
/// izquierda, que se comía un cuarto de la ventana, y con filas como Inicio y Explorar (mismo margen, mismo desvanecido). Arriba
/// Descargas y Mi media; luego lo que estás viendo, Mi lista, Vistas y tus listas. El encabezado de cada fila abre su
/// pantalla completa (la cuadrícula con su orden, su buscador y sus pestañas de siempre).
/// Orden (Fernando, 9 y 10 dic 2026): Descargando (solo si algo baja), En este iPhone, Mi media, Mi lista, Viendo, Vistas y
/// Tus listas. Sin Trakt, una fila que lleva a Mi lista, donde se explica y se conecta. La TV no tiene Biblioteca (paridad: pendiente).
struct LibraryHome: View {
    @Environment(\.titleName) var titleName
    @Environment(AppEnvironment.self) private var env
    var saved: ModelObserver<SavedModel>
    /// Cuántas descargas van (en el aparato y en la nube).
    let downloading: Int
    /// Cuántas están listas en este aparato.
    var ready = 0
    let open: (DownloadsView.Part) -> Void
    private var model: SavedModel { saved.model }


    var body: some View {
        let follow = env.follow
        let _ = follow.track()
        let board = model.board(hidden: follow.hidden,
                                hiddenNames: Dictionary(follow.hiddenSeries.map { ($0.imdb, $0.title) }, uniquingKeysWith: { a, _ in a }))
        let ready = model.boardReady
        let onDevice = self.ready
        ScrollView {
            LazyVStack(alignment: .leading, spacing: DS.Layout.betweenSections) {   // al volver, se acomoda solo lo que se ve (como Inicio)
                // En ancho (Mac, iPad, Duo abierto) las puertas van lado a lado: a todo lo ancho, el texto quedaba a la izquierda y
                // su flecha a más de mil puntos (10 dic 2026). Tantas columnas como quepan con el ícono junto al nombre: si no caben
                // todas, dos y dos (15 dic 2026); en el iPhone, una debajo de otra.
                DoorGrid(minWidth: doorMin, spacing: DS.Space.s2) {
                    if downloading > 0 {
                        place(.phone, id: "downloading", symbol: "arrow.down.circle.fill", tint: DS.primary, title: Text("Descargando"),
                              detail: Text("\(downloading) bajando"))
                    }
                    place(.phone, symbol: ThisDevice.symbol, tint: DS.primary, title: Self.deviceTitle,
                          detail: onDevice > 0 ? titles(onDevice) : Text("Lo que bajas para ver sin internet y lo que pides a tu nube"))
                    // Arriba, junto a lo de este aparato (Fernando, 10 dic 2026): Mi media iba hasta abajo, después de las listas.
                    place(.media, symbol: "folder", tint: DS.warning, title: Text("Mi media"), detail: Text("Tus películas y series de OneDrive"))
                    if !model.traktLinked {
                        savedPlace
                    }
                }
                .padding(.horizontal, DS.Space.gutter)
                if model.traktLinked {
                    row(Text("Mi lista"), eyebrow: Text("Lo que dejaste pendiente"), tab: .myList, items: board.inList, ready: ready)
                    row(Text("Viendo"), eyebrow: Text("Lo que tienes a medias"), tab: .watching, items: board.watching, ready: ready, progress: true)
                    row(Text("Vistas"), eyebrow: Text("Lo que ya terminaste"), tab: .watched, items: board.watched, ready: ready)
                    lists
                }
            }
            .padding(.top, DS.Layout.betweenSubsections)   // aire bajo la barra de la Mac, como el primer estante de Inicio
            .padding(.bottom, DS.Layout.screenBottom)
            .refreshOrbitHost()   // la luna de tirar para actualizar (sin ella, jalar actualizaba sin que se viera nada)
        }
        .scrollBounceBehavior(.basedOnSize)
        .orbitalRefreshable(when: model.traktLinked) { [model] in await model.load(list: SavedModel.watchlist) }
        .perfTag("library")
        .holdsMacFocus()   // Mac: sin él, cada fila nueva hacía buscar a quién dar el foco (tirones al bajar)
        .task {   // de vuelta a la pestaña no lo vuelve a pedir todo (`loadIfStale`); jalar hacia abajo sí
            await model.loadIfStale(list: SavedModel.watchlist)
            if follow.available, follow.seriesStale() { await follow.loadSeries() }
        }
        .onAppear { model.refreshProgress() }
    }

    /// Una fila de lo tuyo: su nombre con cuántos hay y, al tocarlo, su pantalla completa. Vacía, no ocupa lugar.
    @ViewBuilder private func row(_ title: Text, eyebrow: Text, tab: SavedTab, items: [Suggestion], ready: Bool, progress: Bool = false) -> some View {
        if !ready || !items.isEmpty {
            Shelf(title: title, loading: !ready && items.isEmpty, eyebrow: eyebrow, trailing: ready ? titles(items.count) : nil,
                  destination: LibrarySavedRoute(tab: tab)) {
                ForEach(items.prefix(DS.Mac.libraryRow)) { s in
                    TitleLink(route: s.route, progress: progress ? model.progress(of: s) : nil)
                }
            }
            .accessibilityIdentifier("library-row-\(tab.rawValue)")
        }
    }

    /// Favoritos y tus listas de Trakt, en sus mosaicos.
    private var lists: some View {
        let own = model.lists.filter { $0.id != SavedModel.watchlist }
        return Shelf(title: Text("Tus listas"), eyebrow: Text("Favoritos y las que armaste en Trakt"), trailing: model.boardReady ? (own.isEmpty ? Text("1 lista") : Text("\(own.count + 1) listas")) : nil,
                     destination: LibrarySavedRoute(tab: .lists)) {
            NavigationLink(value: SavedListRoute(id: SavedModel.favorites)) {
                SavedListTile(name: Text("Favoritos"), detail: detail(SavedModel.favorites, empty: Text("Desde «Guardar en…»")),
                              posters: model.listPosters[SavedModel.favorites] ?? [], symbol: DS.Favorites.symbolFilled)
            }
            .frame(width: DS.Saved.listTileWidth)
            ForEach(own) { list in
                NavigationLink(value: SavedListRoute(id: list.id)) {
                    SavedListTile(name: Text(verbatim: list.name), detail: detail(list.id, empty: Text("Lista de Trakt")), posters: model.listPosters[list.id] ?? [])
                }
                .frame(width: DS.Saved.listTileWidth)
            }
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("library-row-lists")
    }

    /// «En este iPhone», «En este iPad» o «En esta Mac»: lo que bajaste aquí.
    @MainActor static var deviceTitle: Text { ["mac": Text("En esta Mac"), "ipad": Text("En este iPad")][ThisDevice.platform] ?? Text("En este iPhone") }

    /// Sin Trakt: Mi lista, donde se explica qué es y se conecta.
    private var savedPlace: some View {
        NavigationLink(value: LibrarySavedRoute(tab: .myList)) {
            placeCard(symbol: "bookmark", tint: DS.ListTint.bookmark, title: Text("Mi lista"), detail: Text("Lo que guardas, lo que ves y tus listas, con Trakt"))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("library-place-saved")
    }

    private func place(_ part: DownloadsView.Part, id: String? = nil, symbol: String, tint: Color, title: Text, detail: Text) -> some View {
        Button { open(part) } label: { placeCard(symbol: symbol, tint: tint, title: title, detail: detail) }
        .buttonStyle(.plain)
        .accessibilityIdentifier("library-place-\(id ?? part.rawValue)")
    }

    /// Una puerta dice su nombre entero (15 dic 2026, Fer en el Duo abierto: «Descarga / ndo» y «Tus películas…»), con el ícono
    /// junto al nombre: `DoorGrid` le da el ancho que pide. Solo si ni a todo lo ancho cabe (el iPhone con la letra más grande),
    /// el ícono arriba y el texto debajo. Nunca se parte una palabra ni se corta la línea.
    private func placeCard(symbol: String, tint: Color, title: Text, detail: Text) -> some View {
            DSCard {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: DS.Space.s4) {
                        DSIconTile(symbol: symbol, tint: tint)
                        VStack(alignment: .leading, spacing: DS.Space.s1) {
                            title.recipe(.cardTitle).fixedSize()
                            detail.recipe(.footnote, color: DS.textMuted).fixedSize(horizontal: false, vertical: true)
                                .frame(idealWidth: 1, maxWidth: .infinity, alignment: .leading)   // la línea baja de renglón; el nombre manda
                        }
                        placeChevron
                    }
                    VStack(alignment: .leading, spacing: DS.Space.s2) {
                        HStack { DSIconTile(symbol: symbol, tint: tint); Spacer(minLength: 0); placeChevron }
                        title.recipe(.cardTitle).fixedSize(horizontal: false, vertical: true)
                        detail.recipe(.footnote, color: DS.textMuted).fixedSize(horizontal: false, vertical: true)
                    }
                }
                .frame(maxHeight: .infinity, alignment: .top)   // lado a lado, todas del alto de la más alta
            }
            .contentShape(Rectangle())
            .pointerHover(.lift)
    }

    @ScaledMetric(relativeTo: .body) private var doorMin = DS.LibraryDoor.minWidth

    private var placeChevron: some View {
        Image(systemName: "chevron.forward").font(DS.TextRecipe.footnote.font).foregroundStyle(DS.textMuted)
    }

    private func titles(_ count: Int) -> Text { count == 1 ? Text("1 título") : Text("\(count) títulos") }

    private func detail(_ id: String, empty: Text) -> Text {
        guard let count = model.listCounts[id], count > 0 else { return empty }
        return count == 1 ? Text("1 título") : Text("\(count) títulos")
    }
}

/// Las puertas de Biblioteca en columnas parejas: tantas como quepan con cada puerta en su ancho mínimo (`minWidth`) y su nombre
/// junto al ícono (lo que la puerta pide, `sizeThatFits` sin propuesta); las que no caben pasan a la fila de abajo. En cada fila,
/// todas del alto de la más alta.
private struct DoorGrid: Layout {
    let minWidth: CGFloat
    let spacing: CGFloat

    private func columns(_ width: CGFloat, _ doors: Subviews) -> Int {
        let need = doors.map { max(minWidth, $0.sizeThatFits(.unspecified).width) }.max() ?? 0
        var count = max(1, doors.count)
        while count > 1, (width - spacing * CGFloat(count - 1)) / CGFloat(count) < need { count -= 1 }
        return count
    }

    private func rows(_ width: CGFloat, _ doors: Subviews) -> (column: CGFloat, heights: [CGFloat], count: Int) {
        let count = columns(width, doors)
        let column = (width - spacing * CGFloat(count - 1)) / CGFloat(count)
        let heights = stride(from: 0, to: doors.count, by: count).map { start in
            doors[start..<min(start + count, doors.count)].map { $0.sizeThatFits(ProposedViewSize(width: column, height: nil)).height }.max() ?? 0
        }
        return (column, heights, count)
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? subviews.map { $0.sizeThatFits(.unspecified).width }.reduce(0, +)
        let r = rows(width, subviews)
        return CGSize(width: width, height: r.heights.reduce(0, +) + spacing * CGFloat(max(0, r.heights.count - 1)))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let r = rows(bounds.width, subviews)
        var y = bounds.minY
        for (row, height) in r.heights.enumerated() {
            for (i, door) in subviews[(row * r.count)..<min((row + 1) * r.count, subviews.count)].enumerated() {
                door.place(at: CGPoint(x: bounds.minX + CGFloat(i) * (r.column + spacing), y: y),
                           proposal: ProposedViewSize(width: r.column, height: height))
            }
            y += height + spacing
        }
    }
}

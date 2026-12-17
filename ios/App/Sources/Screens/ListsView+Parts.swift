import SwiftUI
import OrbitalCore
import OrbitalModels

/// Una columna de filas: perezosa (solo arma lo que se ve) o, para comparar en las pruebas, toda de una vez.
struct ShelfStack<Content: View>: View {
    let lazy: Bool
    let spacing: CGFloat
    @ViewBuilder let content: Content
    var body: some View {
        if lazy { LazyVStack(alignment: .leading, spacing: spacing) { content } }
        else { VStack(alignment: .leading, spacing: spacing) { content } }
    }
}

/// Qué sección cruza la parte de arriba de Explorar (la escribe `SectionSpy`, la lee solo `SectionMenu`).
@Observable @MainActor final class SectionTracker {
    var active: CollectionSection = .forYou
    /// Las que de verdad están en pantalla (las anota cada sección; `active` también lo pone el índice).
    var onScreen: Set<CollectionSection> = []
}

/// Ir a una sección: cada una con su ícono; la que ves, con la palomita (`DS.Symbol.current`) al lado.
struct SectionMenu: View {
    let tracker: SectionTracker
    let sections: [CollectionSection]
    let pick: (CollectionSection) -> Void

    var body: some View {
        Menu {
            ForEach(sections, id: \.self) { section in
                Button { pick(section) } label: {
                    Label { tracker.active == section ? Text("\(section.title)  \(Image(systemName: DS.Symbol.current))") : section.title } icon: { Image(systemName: section.symbol) }
                }
            }
        } label: {
            // OI-1: responde en 44 × 44 (en la Mac solo respondía el dibujo, 22 × 13; un menú no crece con el aire de fuera).
            Image(systemName: "list.bullet.indent")
                .frame(width: DS.Size.touchTarget, height: DS.Size.touchTarget).contentShape(Rectangle())
        }
        .accessibilityLabel(Text("Ir a una sección"))
        .accessibilityIdentifier("paraTi-sections")
    }
}

/// Saltar a un grupo de Explorar desde el índice (lo pide `ListsView`, lo hace `JumpingScroll`).
@Observable @MainActor final class ScrollJump {
    fileprivate(set) var target: CollectionSection?
    fileprivate(set) var animation: Animation?
    fileprivate(set) var count = 0
    func go(_ section: CollectionSection, animation: Animation? = nil) {
        target = section; self.animation = animation; count += 1
    }
}

/// El `ScrollView` de Explorar con su posición adentro: al deslizar, la posición cambia con cada grupo que pasa y solo vuelve a
/// armarse esta pieza, no toda la pantalla (Mac, 9 dic 2026). Con la lista perezosa, `ScrollViewReader.scrollTo` no encuentra un
/// grupo que aún no se arma; la posición del `ScrollView` sí.
struct JumpingScroll<Content: View>: View {
    let jump: ScrollJump
    /// Dónde quedó cada salto (lo anotan las secciones, `SectionSpy`).
    let tracker: SectionTracker
    @ViewBuilder let content: Content
    @State private var position = ScrollPosition()
    /// El último salto ya revisado: al regresar de una ficha la tarea vuelve a correr y no debe brincar otra vez.
    @State private var checked = 0

    var body: some View {
        ScrollView {
            content   // la lista de adentro trae `.scrollTargetLayout()` (los grupos son destinos de `position`)
        }
        .scrollPosition($position)
        .onChange(of: jump.count) {
            guard let target = jump.target else { return }
            withAnimation(jump.animation) { position.scrollTo(id: target, anchor: .top) }
        }
        // La lista perezosa calcula lo que no ha armado con altos estimados: un salto largo caía en otra sección o en blanco
        // (15 dic 2026). Ya armado, se revisa: si la sección está en pantalla, se vuelve a apuntar en el mismo lugar (ya con su
        // alto de verdad no se mueve, o se acomoda unos puntos); si no, al final real (ahí se arma lo de abajo de verdad) y de ahí
        // a la sección, sin animación, con tope.
        .task(id: jump.count) {
            guard jump.count != checked, let target = jump.target else { return }
            checked = jump.count
            for _ in 0..<DS.Explore.jumpTries {
                guard (try? await Task.sleep(for: DS.Explore.jumpSettle)) != nil else { return }
                if tracker.onScreen.contains(target) { position.scrollTo(id: target, anchor: .top); return }
                position.scrollTo(edge: .bottom)
                guard (try? await Task.sleep(for: DS.Explore.jumpSettle)) != nil else { return }
                position.scrollTo(id: target, anchor: .top)
            }
        }
    }
}

/// Lo que va debajo del muro de Explorar se apaga mientras la puerta del mosaico se abre: abajo el muro se desvanece como el
/// mosaico, y detrás del mosaico solo hay fondo (antes se asomaba «Decide por mí» y desaparecía de golpe al cambiar).
struct DoorFade: ViewModifier {
    @Environment(RefreshPull.self) private var pull: RefreshPull?

    func body(content: Content) -> some View {
        if !MosaicCover.pullOpens { content } else {
            content.opacity(DS.ParaTiB.doorLeft((pull?.entering ?? false) ? 1 : (pull?.doorProgress ?? 0)))
        }
    }
}

/// Si Explorar está arriba de todo (ver `ListsView.top`).
@MainActor @Observable final class ScrollTop { var value = true }

/// La sombra de arriba, solo arriba de todo: lee `ScrollTop` aquí y no en `ListsView`.
struct TopVeil: View {
    let top: ScrollTop
    var body: some View { if top.value { DoorVeil() } }
}

/// La orilla del sistema se esconde arriba de todo (ahí la sombra de UX1-B hace su trabajo).
struct TopEdge: ViewModifier {
    let top: ScrollTop
    func body(content: Content) -> some View { content.scrollEdgeEffectHidden(top.value, for: .top) }
}

/// Accesos frecuentes y las listas completas comparten los destinos de Explorar.
struct ExplorePersonalLists: View {
    let label: Text
    let cards: [ListsView.ListCardItem]
    var personal = false
    var create: (() -> Void)? = nil
    @Environment(\.dynamicTypeSize) private var size

    var body: some View {
        let pinned = personal ? cards.filter { ["watchlist", ForYou.favoritesList].contains($0.id) } : []
        let lists = cards.filter { card in !pinned.contains { $0.id == card.id } }
        let columns = size.isAccessibilitySize ? 1 : DS.Saved.listColumns(forWidth: WindowMetrics.column.width)
        return VStack(alignment: .leading, spacing: DS.Layout.betweenSubsections) {
            VStack(alignment: .leading, spacing: DS.Layout.titleToContent) {
                if let create {
                    DSChapterHead(label: label) {
                        Button(action: create) { Label("Nueva lista", systemImage: "plus").font(DS.TextRecipe.label.font) }
                            .dsSecondaryButton()
                            .accessibilityIdentifier("list-create")
                    }
                } else { DSChapterHead(label: label) }
                if !pinned.isEmpty {
                    LazyVGrid(columns: DS.Fold.grid(pinned.count == 1 ? 1 : columns, spacing: DS.Space.s2), spacing: DS.Space.s2) {
                        ForEach(pinned) { card in
                            NavigationLink(value: card.shelf) {
                                HStack {
                                    Image(systemName: card.id == "watchlist" ? "bookmark" : "heart")
                                    Text(verbatim: card.name).recipe(.cardTitle)   // no-es-título: el nombre de la lista
                                    Spacer(minLength: 0)
                                    Image(systemName: "chevron.forward").foregroundStyle(DS.textMuted)
                                }
                                .padding(DS.Space.s2)
                                .frame(minHeight: DS.Size.touchTarget)
                                .dsCard()
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(DSPressStyle())
                            .accessibilityIdentifier("list-\(card.id)")
                        }
                    }
                    .padding(.horizontal, DS.Space.gutter)
                }
            }
            if !lists.isEmpty {
                VStack(alignment: .leading, spacing: DS.Layout.titleToContent) {
                    if personal, !pinned.isEmpty { Text("Listas personales").recipe(.cardTitle).accessibilityAddTraits(.isHeader) }
                    LazyVGrid(columns: DS.Fold.grid(columns, spacing: DS.Space.s2), alignment: .leading, spacing: DS.Space.s4) {
                        ForEach(lists) { card in
                            let source = card.id.hasPrefix("lb:") ? "Letterboxd" : "Trakt"
                            NavigationLink(value: card.shelf) {
                                SavedListTile(name: Text(verbatim: card.name),   // no-es-título: el nombre de la lista
                                              detail: personal ? Text(verbatim: source) : nil,
                                              posters: card.posters, aspect: DS.Saved.gridAspect, keepsPosterShape: personal)
                            }
                            .buttonStyle(.plain).pointerHover(.lift)
                            .accessibilityIdentifier("list-\(card.id)")
                        }
                    }
                }
                .padding(.horizontal, DS.Space.gutter)
            }
        }
    }
}

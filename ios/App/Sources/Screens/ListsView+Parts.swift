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
    @ViewBuilder let content: Content
    @State private var position = ScrollPosition()
    /// La posición quedó más allá del final (lo que se ve está en blanco).
    @State private var pastEnd = false

    var body: some View {
        ScrollView {
            content   // la lista de adentro trae `.scrollTargetLayout()` (los grupos son destinos de `position`)
        }
        .scrollPosition($position)
        .onChange(of: jump.count) {
            guard let target = jump.target else { return }
            withAnimation(jump.animation) { position.scrollTo(id: target, anchor: .top) }
        }
        // La lista perezosa calcula lo que no ha armado con altos estimados: un salto largo («Temporadas» desde arriba) caía más
        // allá del final y la pantalla quedaba en blanco hasta deslizar (15 dic 2026). Si pasó, baja al final real (ahí se arma lo
        // de abajo con su alto de verdad) y vuelve a apuntar.
        .onScrollGeometryChange(for: Bool.self) { g in
            g.contentOffset.y > g.contentSize.height + g.contentInsets.bottom - g.containerSize.height + DS.Size.touchTarget
        } action: { _, past in pastEnd = past }
        .task(id: jump.count) {
            guard let target = jump.target, (try? await Task.sleep(for: DS.Explore.jumpSettle)) != nil else { return }
            guard pastEnd else { return }
            position.scrollTo(edge: .bottom)
            guard (try? await Task.sleep(for: DS.Explore.jumpSettle)) != nil else { return }
            position.scrollTo(id: target, anchor: .top)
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

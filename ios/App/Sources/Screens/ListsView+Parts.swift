import SwiftUI
import OrbitalCore
import OrbitalModels

/// Una columna de filas: perezosa (solo arma lo que se ve) o, para comparar en las pruebas, toda de una vez.
struct ShelfStack<Content: View>: View {
    let lazy: Bool
    let spacing: CGFloat
    @ViewBuilder let content: Content
    /// Entera (la Mac): cuántas filas ya se armaron. Primero las de arriba y luego una por vuelta, no todas en el primer cuadro:
    /// el arranque de la Mac se congelaba ~1 s armando las ~12 filas de Inicio juntas (11 dic 2026, estándar A1). Lo que llega
    /// después también entra de a una.
    @State private var shown = DS.Mac.stagedRowsFirst
    var body: some View {
        if lazy { LazyVStack(alignment: .leading, spacing: spacing) { content } }
        else {
            Group(subviews: content) { rows in
                VStack(alignment: .leading, spacing: spacing) {
                    ForEach(Array(rows.enumerated()), id: \.element.id) { i, row in if i < shown { row } }
                }
                .task(id: rows.count) { await stage(rows.count) }
            }
        }
    }

    private func stage(_ count: Int) async {
        while shown < count {
            guard (try? await Task.sleep(for: .seconds(DS.Mac.stagedRowGap))) != nil else { return }
            shown += 1
        }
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

    var body: some View {
        ScrollView {
            content   // la lista de adentro trae `.scrollTargetLayout()` (los grupos son destinos de `position`)
        }
        .scrollPosition($position)
        .onChange(of: jump.count) {
            guard let target = jump.target else { return }
            withAnimation(jump.animation) { position.scrollTo(id: target, anchor: .top) }
        }
    }
}


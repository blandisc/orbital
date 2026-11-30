import SwiftUI
import OrbitalCore
import OrbitalModels

/// «Guardar en…»: en qué listas va un título, varias a la vez. Arriba, siempre en el mismo lugar, las principales: Mi lista y
/// Favoritos (con Trakt; I7, la única puerta para guardar); abajo tus listas de Trakt (las recientes primero, y una nueva
/// entra arriba). **Nada salta al llegar las listas** (`SaveSheetPlan`): su zona aparta su alto al abrir, con renglones esqueleto
/// del mismo alto que los de verdad, y las fijas no dependen de la red.
struct SaveView: View {
    @Environment(\.titleName) var titleName
    @Environment(AppEnvironment.self) private var env
    @Environment(\.dynamicTypeSize) private var typeSize
    var observer: ModelObserver<TitleModel>
    @State private var naming = false
    @State private var newName = ""
    /// Cuántos renglones aparta la zona de tus listas: se decide al abrir y ya no cambia.
    @State private var reserved: Int?
    /// El alto de un renglón (se mide en una fija: es la misma pieza), para apartar la zona de listas.
    @State private var rowHeight: CGFloat = DS.Size.touchTarget

    var body: some View {
        let m = observer.model
        ScrollView {
            VStack(alignment: .leading, spacing: DS.Layout.titleToContent) {
                header(m)
                VStack(alignment: .leading, spacing: DS.Space.s2) { rows(m) }
            }
            .dsSheetContent(bottom: false)   // el aire de abajo lo pone fittedScrollSheet
        }
        .scrollBounceBehavior(.basedOnSize)
        .fittedScrollSheet()   // su raíz se desplaza: con `fittedSheet` lo de abajo se cortaba sin poder llegar (Duo cerrado, muchas listas)
        .onAppear { if reserved == nil { reserved = reservedRows(m) } }
        .task { if m.lists == nil || m.listsFromMemory { await m.loadLists() } }   // las de memoria (sin red) se piden otra vez
        .alert("Nueva lista", isPresented: $naming) {   // ds-exception: pide un nombre: el campo de texto del sistema
            TextField("Nombre", text: $newName)
            Button("Crear") { let name = newName.trimmingCharacters(in: .whitespacesAndNewlines); newName = ""; Task { await m.createList(named: name) } }
                .disabled(newName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            Button("Ahora no", role: .cancel) { newName = "" }
        } message: { Text("Se crea en Trakt (privada) y este título entra en ella.") }
    }

    /// Primero las principales (Mi lista y Favoritos, lo que más se usa) y luego tus listas de Trakt (revisión del 11 nov:
    /// antes las fijas iban al final y había que bajar para la más común). Las fijas no dependen de la red, así que arriba
    /// tampoco salta nada cuando llegan tus listas.
    @ViewBuilder private func rows(_ m: TitleModel) -> some View {
        if m.traktAvailable { PanelGroupTitle(title: "Principales") }
        ForEach(Array(m.fixedDestinations.enumerated()), id: \.element) { index, destination in
            DSRow(title: SaveDestinationName.text(destination), symbol: SaveDestinationName.symbol(destination),
                     tint: SaveDestinationName.tint(destination), accessory: .check(m.isSaved(in: destination))) { Task { await m.toggle(destination) } }
                .accessibilityIdentifier("save-fixed-\(destination.rawValue)")
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { if index == 0 { rowHeight = $0 } }
        }
        if m.canFavorite {
            // I7 · Favoritos entra por aquí (antes era un corazón suelto arriba de la ficha): la misma puerta para guardar.
            DSRow(title: Text("Favoritos"), symbol: DS.Favorites.symbol, tint: DS.Favorites.filled, accessory: .check(m.isFavorite)) {
                Task { _ = await m.toggleFavorite() }
            }
            .dsFeedback(.success, trigger: m.isFavorite) { _, now in now }
            .accessibilityIdentifier("save-favorite")
        }
        if m.traktAvailable {
            PanelGroupTitle(title: "Tus listas de Trakt").padding(.top, DS.Space.s2)
            lists(m, reserved: reserved ?? reservedRows(m))
        }
        if let message = m.message { DSNotice(verbatim: env.message(message), tone: m.messageTone) }
    }

    private func reservedRows(_ m: TitleModel) -> Int {
        SaveSheetPlan.reservedRows(loaded: m.lists?.count, cached: m.expectedListCount, fallback: DS.SaveSheet.fallbackRows, cap: DS.SaveSheet.visibleRows)
    }

    /// El título y, a la derecha (debajo con letra grande), «Nueva lista…»: siempre en el mismo lugar, aunque carguen las listas.
    private func header(_ m: TitleModel) -> some View {
        let title = Text("Guardar en…"), subtitle = Text(verbatim: titleName(m.title, id: m.metaID, kind: m.kind))
        let newList = Button { naming = true } label: { Label("Nueva lista…", systemImage: "plus").frame(minHeight: DS.Size.touchTarget) }
            .dsGlassButton().accessibilityIdentifier("save-new-list")
        return Group {
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: DS.Space.s2) { DSSheetHeader(title: title, subtitle: subtitle); if m.traktAvailable { newList } }
            } else {
                DSSheetHeader(title: title, subtitle: subtitle) { if m.traktAvailable { newList } }
            }
        }
    }

    /// Tus listas en su zona de alto fijo: esqueletos mientras llegan, luego las listas (recientes primero) en esos mismos
    /// renglones. Si hay más de las que caben, se desplazan dentro de la zona; las fijas de abajo no se mueven.
    private func lists(_ m: TitleModel, reserved: Int) -> some View {
        let rows = SaveSheetPlan.rows(lists: m.lists, expected: reserved)
        let height = CGFloat(reserved) * rowHeight + CGFloat(max(0, reserved - 1)) * DS.Space.s2
        return ScrollView {
            VStack(spacing: DS.Space.s2) {   // ds-exception: renglones de una lista con alto fijo, no secciones de pantalla
                ForEach(rows) { row in
                    switch row {
                    case .list(let list):
                        DSRow(title: Text(verbatim: list.name), symbol: "list.bullet", tint: DS.ListTint.list, accessory: .check(list.contains)) { Task { await m.toggleList(list.id) } }
                            .accessibilityIdentifier("save-list-\(list.id)")
                    case .skeleton:
                        CheckRowSkeleton()
                    case .empty:
                        Text("Tus listas de Trakt salen aquí").recipe(.footnote)   // TB-37: sin culpa; «Nueva lista…» va arriba
                            .frame(maxWidth: .infinity, minHeight: rowHeight, alignment: .leading)
                    }
                }
            }
        }
        .frame(height: height)
        .scrollBounceBehavior(.basedOnSize)
        .scrollIndicators(rows.count > reserved ? .visible : .hidden)
        // Mientras cargan, VoiceOver lo dice una vez en lugar de leer renglones vacíos.
        .accessibilityElement(children: m.lists == nil ? .ignore : .contain)
        .accessibilityLabel(m.lists == nil ? Text("Cargando tus listas de Trakt") : Text("Tus listas de Trakt"))
        .accessibilityIdentifier(m.lists == nil ? "save-lists-loading" : "save-lists")
        .animation(nil, value: m.lists)   // llegan en su lugar: sin deslizar ni recorrer nada
    }
}

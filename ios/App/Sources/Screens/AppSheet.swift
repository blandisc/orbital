import SwiftUI

/// Toda hoja de la app pasa por aquí: `appSheet` es `.sheet` con la app (`AppEnvironment`) puesta a mano en lo que muestra.
/// En la Mac («Diseñada para iPad») la hoja arma su contenido para leer sus preferencias antes de heredar el entorno de quien
/// la abre, y una vista con `@Environment(AppEnvironment.self)` adentro tronaba la app (la 2491, 23 nov 2026: abrir una hoja
/// con una película puesta). Es lo mismo que pasaba con las cubiertas (`DesignRulesTests+Covers`).
/// También declara las barras del iPhone Duo (`duoBars`): cada hoja es su propia presentación y UIKit le pregunta a ella.
/// `DesignRulesTests+Sheets` falla si vuelve un `.sheet(` suelto.
extension View {
    func appSheet<Sheet: View>(isPresented: Binding<Bool>, onDismiss: (() -> Void)? = nil,
                               @ViewBuilder content: @escaping () -> Sheet) -> some View {
        modifier(FlagSheet(isPresented: isPresented, onDismiss: onDismiss, sheet: content))
    }

    func appSheet<Item: Identifiable, Sheet: View>(item: Binding<Item?>, onDismiss: (() -> Void)? = nil,
                                                   @ViewBuilder content: @escaping (Item) -> Sheet) -> some View {
        modifier(ItemSheet(item: item, onDismiss: onDismiss, sheet: content))
    }
}

private struct FlagSheet<Sheet: View>: ViewModifier {
    @Binding var isPresented: Bool
    let onDismiss: (() -> Void)?
    let sheet: () -> Sheet
    @Environment(AppEnvironment.self) private var env
    /// Hoja o panel se decide al abrir y se queda así hasta cerrarla (`DuoSideLatch`).
    @State private var latched: Bool?

    func body(content: Content) -> some View {
        let aside = latched ?? DuoSideSheet.on
        let side = aside && !SystemPlacement.sheetsAside   // iOS 27: la hoja del sistema ya va a la derecha (`sheetAside`)
        content
            .sheet(isPresented: Binding(get: { isPresented && !side }, set: { isPresented = $0 }), onDismiss: onDismiss) { sheet().environment(env).duoBars().sheetAside(aside) }
            .modifier(DuoSideCover(shown: isPresented && side, close: { isPresented = false }, onDismiss: onDismiss, panel: side && isPresented ? sheet() : nil))
            .onChange(of: isPresented, initial: true) { latched = isPresented ? DuoSideSheet.on : nil }
    }
}

private struct ItemSheet<Item: Identifiable, Sheet: View>: ViewModifier {
    @Binding var item: Item?
    let onDismiss: (() -> Void)?
    let sheet: (Item) -> Sheet
    @Environment(AppEnvironment.self) private var env
    @State private var latched: Bool?

    func body(content: Content) -> some View {
        let aside = latched ?? DuoSideSheet.on
        let side = aside && !SystemPlacement.sheetsAside
        content
            .sheet(item: Binding(get: { side ? nil : item }, set: { item = $0 }), onDismiss: onDismiss) { sheet($0).environment(env).duoBars().sheetAside(aside) }
            .modifier(DuoSideCover(shown: item != nil && side, close: { item = nil }, onDismiss: onDismiss, panel: side ? item.map { sheet($0).id($0.id) } : nil))   // otro elemento, otra hoja (como `.sheet(item:)`)
            .onChange(of: item == nil, initial: true) { latched = item == nil ? nil : DuoSideSheet.on }
    }
}

/// El Duo abierto y acostado: una hoja del sistema sale centrada, justo encima del pliegue, con su botón de abajo partido por
/// él («Ver 24 resultados», «Ver todas las versiones»; 30 nov 2026), y iOS no deja correrla a un lado. Ahí se abre en la mitad
/// derecha, del pliegue a la orilla, como el control de la TV (DU4-A); la izquierda se oscurece y tocarla la cierra, igual que
/// tocar fuera de una hoja. En los demás aparatos y posturas, la hoja de siempre.
///
/// `DuoSideLatch`: se decide al abrir. Si la postura cambia con la hoja abierta (girar, abrir o cerrar el Duo), sigue como
/// abrió; cambiarla a medias cerraba la hoja y abría el panel en el mismo instante, iOS rechazaba lo segundo y quedaba
/// «abierta» sin verse (revisión del 30 nov 2026).
enum DuoSideSheet {
    static var on: Bool { DS.Fold.splits }
    /// El ancho del panel: de después del pliegue (con su aire) a la orilla, con el margen de la app.
    static var width: CGFloat { DS.Fold.half }
}

private struct DuoSideCover<Panel: View>: ViewModifier {
    let shown: Bool
    let close: () -> Void
    let onDismiss: (() -> Void)?
    /// Lo que va en el panel, ya armado (nil mientras no se enseña).
    let panel: Panel?
    @Environment(AppEnvironment.self) private var env
    /// La cubierta se pone sin su animación (subiría todo, la sombra incluida): el panel entra de lado él solo.
    @State private var covered = false

    /// Si la hoja se cierra sola (con `dismiss` desde adentro), se avisa a quien la abrió.
    private var coverShown: Binding<Bool> {
        Binding(get: { covered }, set: { if !$0 { covered = false; close() } })
    }

    func body(content: Content) -> some View {
        content
            .fullScreenCover(isPresented: coverShown, onDismiss: onDismiss) { DuoSidePanel(close: close, panel: panel).environment(env).duoBars() }
            .onChange(of: shown, initial: true) { _, now in
                guard now != covered else { return }
                var still = Transaction(); still.disablesAnimations = true
                withTransaction(still) { covered = now }
            }
    }
}

private struct DuoSidePanel<Panel: View>: View {
    let close: () -> Void
    let panel: Panel?
    @State private var inView = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack(alignment: .trailing) {
            DS.scrim.opacity(inView ? 1 : 0).ignoresSafeArea()
                .contentShape(Rectangle())
                .onTapGesture(perform: leave)
                .accessibilityHidden(true)
            if inView, let panel {
                // A la medida de lo que trae, como la hoja (de alto completo, una hoja corta dejaba un hueco abajo; Fernando,
                // 30 nov 2026); si no cabe, llega al tope y su lista se desplaza.
                FitsItsContent {
                    panel
                        .environment(\.inSidePanel, true)
                        .background { DS.surface.accessibilityElement().accessibilityIdentifier("duo-side-panel") }   // el marco entero, para medir su aire
                        .clipShape(.rect(cornerRadius: DS.Radius.xl))
                }
                .frame(width: DuoSideSheet.width)
                .padding(.trailing, DS.Space.gutter)
                .padding(.vertical, DS.Space.gutter)
                .frame(maxHeight: .infinity)   // al centro de su mitad: una hoja corta no se encima en la barra de pestañas
                .transition(.move(edge: .trailing))
                .accessibilityAction(.escape, leave)
            }
        }
        .escapeCloses()   // Esc, como en las hojas
        .presentationBackground(.clear)   // ds-exception: la cubierta es transparente; el panel trae su fondo y la izquierda, la sombra
        .onAppear { withAnimation(DS.Motion.smooth(reduceMotion)) { inView = true } }
    }

    private func leave() {
        withAnimation(DS.Motion.smooth(reduceMotion)) { inView = false } completion: {
            var still = Transaction(); still.disablesAnimations = true
            withTransaction(still) { close() }
        }
    }
}

/// Su contenido a su alto ideal (el que mide la hoja: `fittedSheet`, `fittedScrollSheet`), nunca más que lo que hay.
private struct FitsItsContent: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let child = subviews.first else { return .zero }
        let ideal = child.sizeThatFits(ProposedViewSize(width: proposal.width, height: nil))
        return CGSize(width: proposal.width ?? ideal.width, height: min(ideal.height, proposal.height ?? .infinity))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: bounds.origin, proposal: ProposedViewSize(bounds.size))
    }
}

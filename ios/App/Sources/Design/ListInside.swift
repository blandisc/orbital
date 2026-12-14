import SwiftUI
import OrbitalCore

/// LI-A «Las listas por dentro» (Fer, 11 dic 2026: «Navidad… muy chico, no había un fondo… una nueva receta para corregir
/// todos a la vez»). Una receta para toda lista abierta, como en la TV (`list-screen.css` § LI-A):
/// 1. Detrás, el arte de la lista (el de su primer título) borroso, oscuro y teñido con su color, que se funde con el fondo.
/// 2. Adelante, su emblema grande, el nombre en letra de título y el dato legible (`DSPageHeader(style: .inside(…))`).
/// 3. Bajo cada póster, el pie en letra de dato: legible, sin partirse y con el año alineado en la fila (`posterCaptionData`).
/// El nombre pasa a la barra de arriba cuando el encabezado sale de la pantalla. `DesignRulesTests+ListInside` lo cuida.
extension DSPageHeader.Style {
    /// LI-A: el estilo de una lista por dentro; un nombre de más de `DS.ListInside.longTitle` caracteres baja un paso.
    static func inside(_ name: String) -> Self { .inside(long: name.count > DS.ListInside.longTitle) }
}

/// El fondo de una lista abierta: el cielo de siempre y, arriba, su arte borroso con el velo de su color.
struct ListInsideArt: View {
    let art: String?
    let tint: Color
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack(alignment: .top) {
            Backdrop()
            GeometryReader { geo in
                ZStack {
                    if let art, !art.isEmpty {
                        PosterView(url: art, title: "", aspect: nil, bleed: true, maxPoints: DS.ListInside.artPoints)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .scaleEffect(DS.ListInside.artScale)   // sin orillas claras por el desenfoque
                            .blur(radius: DS.ListInside.artBlur)
                            .saturation(DS.ListInside.artSaturation)
                            .brightness(scheme == .dark ? DS.ListInside.artDim : 0)
                            .id(art)
                            .transition(.opacity)
                    }
                    // Arriba, donde va el nombre, el fondo con el color de la lista; a media altura se ve el arte y abajo se funde.
                    LinearGradient(stops: [
                        .init(color: tint.mix(with: DS.bg, by: 1 - DS.ListInside.tintShare).opacity(DS.ListInside.veilTop), location: 0),
                        .init(color: DS.bg.opacity(DS.ListInside.veilMid), location: DS.ListInside.veilMidAt),
                        .init(color: DS.bg, location: 1),
                    ], startPoint: .top, endPoint: .bottom)
                    LinearGradient(stops: [.init(color: DS.bg.opacity(DS.ListInside.veilSide), location: 0), .init(color: .clear, location: DS.ListInside.veilSideTo)],
                                   startPoint: .leading, endPoint: .trailing)
                }
                .frame(width: geo.size.width, height: geo.size.height * DS.ListInside.artReach)
                .clipped()
            }
        }
        .ignoresSafeArea()
        .animation(DS.Motion.tint(reduceMotion), value: art)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

extension ListInsideArt {
    /// El arte de una lista: el fondo ancho de su primer título que lo traiga; si ninguno, su primer póster (la TV: `paintArt`).
    static func pick(_ items: [Suggestion]) -> String? {
        items.first { !$0.wide.isEmpty }?.wide ?? items.first { !$0.poster.isEmpty }?.poster
    }
}

/// La pantalla de una lista abierta: su fondo, el nombre en la barra solo cuando el encabezado ya salió y el pie de dato.
private struct ListInsideScreen: ViewModifier {
    let title: Text
    let art: String?
    let tint: Color
    @State private var scrolled = false

    func body(content: Content) -> some View {
        content
            .environment(\.posterCaptionData, true)
            .onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y + $0.contentInsets.top > DS.ListInside.titleAway } action: { _, now in scrolled = now }
            .background(ListInsideArt(art: art, tint: tint))
            .dsInlineTitle(title, shown: scrolled)
    }
}

extension View {
    /// Receta LI-A: va en el `ScrollView` de una lista abierta, en lugar de `.background(Backdrop())` y `.dsInlineTitle(_:)`.
    func listInside(title: Text, art: String?, tint: Color = DS.ListInside.orbital) -> some View {
        modifier(ListInsideScreen(title: title, art: art, tint: tint))
    }
}

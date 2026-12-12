import SwiftUI

// El aire de una hoja según dónde se abre: abajo como hoja (iPhone, iPad, Mac) o en la mitad derecha del Duo abierto
// (`DuoSideSheet`, Screens/AppSheet.swift). Salió de `Projection.swift` (tope de 600 renglones; 30 nov 2026).

extension EnvironmentValues {
    /// La hoja va en la mitad derecha del Duo abierto (`DuoSideSheet`): sin asa ni barra de inicio debajo, su aire de arriba y
    /// de abajo es el de los lados.
    @Entry var inSidePanel = false
}

/// En el panel del Duo el alto lo da su contenido (`FitsItsContent`): el alto medido de la hoja, que trae el aire del asa, dejaba
/// un hueco arriba.
struct FittedFormSizing: ViewModifier {
    let idealHeight: CGFloat?
    @Environment(\.inSidePanel) private var panel

    func body(content: Content) -> some View {
        content.frame(idealHeight: panel ? nil : idealHeight).presentationSizing(.form.fitted(horizontal: false, vertical: true))
    }
}

struct SheetContent: ViewModifier {
    let sides: Bool, bottom: Bool
    var top: CGFloat = DS.Space.sheetTop
    @Environment(\.inSidePanel) private var panel

    func body(content: Content) -> some View {
        // En el panel, el margen de una hoja de iPhone (el de la app en el Duo abierto es mucho más ancho).
        content.padding(.horizontal, sides ? (panel ? DS.Space.s4 : DS.Space.gutter) : 0)
            .padding(.top, panel ? DS.Space.s4 : top)
            .padding(.bottom, bottom ? DS.Space.s4 : 0)
            .escapeCloses()
    }
}

/// Como `FittedSheet` pero para una hoja cuya raíz es un `ScrollView`: la altura sale del contenido de la lista, sin
/// `fixedSize`. Con `fixedSize` la lista larga medía más que la pantalla, la hoja se topaba y lo de abajo quedaba fuera
/// sin poder recorrerse (p. ej. «Fuente» en el reproductor). Así, si no cabe, la hoja llega al tope y la lista se desplaza.
struct FittedScrollSheet: ViewModifier {
    /// El alto del contenido con lo de arriba, sin el aire del pie.
    @State private var natural: CGFloat = DS.Size.touchTarget * 6
    @Environment(\.inSidePanel) private var panel
    private var height: CGFloat { natural + bottomAir }

    func body(content: Content) -> some View {
        content
            // Sin el margen de abajo: es el de la barra de inicio, e iOS ya lo suma al alto que se le pide a la hoja (con él
            // quedaba un hueco al pie: «¿Qué es Real-Debrid?», 3 nov, la 1729). El de arriba sí (la barra de navegación).
            // Aire abajo para lo último: cuando la hoja llega a su alto máximo y se desplaza, lo último quedaba bajo la esquina
            // redonda y la barra de inicio («se come el contenido hasta abajo», «Cómo lo ves», 26 nov). Se suma al alto pedido.
            // Solo si no cabe: con la hoja a su medida, esos 32 pt más la barra de inicio dejaban un hueco al pie («Versión»
            // en el Duo cerrado: 58 pt abajo contra 16 a los lados, 30 nov 2026; `EvenAir`).
            .contentMargins(.bottom, bottomAir, for: .scrollContent)
            .onScrollGeometryChange(for: CGFloat.self) { $0.contentSize.height + $0.contentInsets.top } action: { _, h in natural = h }
            .presentationDetents([.height(min(height, DS.Sheet.maxHeight))])   // con tope: no llega a la hora en el Duo cerrado
            .presentationDragIndicator(.visible)
            .fittedFormSizing(idealHeight: height)
            .escapeCloses()
    }

    /// En el panel del Duo no hay esquina de pantalla ni barra de inicio debajo: el aire de los lados. En una hoja, el pie
    /// solo cuando no cabe y se desplaza; si cabe, iOS ya deja el de la barra de inicio.
    private var bottomAir: CGFloat {
        if panel { return DS.Space.s4 }
        return natural + DS.Space.sheetBottom > DS.Sheet.maxHeight ? DS.Space.sheetBottom : 0
    }
}

/// Receta: un botón o barra fija al pie de algo que se desliza (regla «Un botón fijo abajo no tapa lo que pasa debajo»). Va
/// en `safeAreaBar`, así el último renglón sube por encima; además lo que se desliza se desvanece arriba del botón y no se ve
/// detrás de él (antes «Ver 29» dejaba IMDb, Rotten y TMDB cortadas a la mitad bajo el botón, y lo de abajo se leía a los
/// lados; el borde suave de iOS no aparecía en las hojas). La barra se mide: el desvanecido empieza justo arriba de ella.
struct BottomBar<Bar: View>: ViewModifier {
    let bar: Bar
    @State private var barHeight: CGFloat = 0

    func body(content: Content) -> some View {
        content
            .mask(alignment: .bottom) {
                VStack(spacing: 0) {
                    Rectangle()
                    LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom).frame(height: DS.Size.bottomBarFade)
                    Color.clear.frame(height: barHeight)
                }
                .ignoresSafeArea(.container, edges: .bottom)
            }
            .safeAreaBar(edge: .bottom) {
                bar.onGeometryChange(for: CGFloat.self) { $0.size.height + $0.safeAreaInsets.bottom } action: { barHeight = $0 }
            }
    }
}

extension View {
    /// El botón o la barra fija al pie de una lista o una página que se desliza (ver `BottomBar`).
    func dsBottomBar<Bar: View>(@ViewBuilder _ bar: () -> Bar) -> some View { modifier(BottomBar(bar: bar())) }
}

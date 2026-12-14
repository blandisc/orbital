import SwiftUI
import OrbitalCore

/// La bisagra del iPhone Duo (iOS 27.1): si está medio abierto, los juegos van arriba y los botones abajo (E1-A). En los
/// demás aparatos nunca está medio abierto. En Debug, `-demo-duo-half` lo finge para las capturas sin el aparato.
extension View {
    func tracksDuoHalfOpen(_ halfOpen: Binding<Bool>) -> some View { modifier(DuoHalfOpen(halfOpen: halfOpen)) }
}

private struct DuoHalfOpen: ViewModifier {
    @Binding var halfOpen: Bool

    func body(content: Content) -> some View {
        #if compiler(>=6.4)
        if #available(iOS 27.1, *) {
            content
                .onHingeChange { _, new in halfOpen = new.hinge?.status == .partiallyOpen || demo }
                .onAppear { if demo { halfOpen = true } }
        } else {
            content.onAppear { if demo { halfOpen = true } }
        }
        #else
        content.onAppear { if demo { halfOpen = true } }   // el Xcode de la CI (26.3) no conoce la API: ahí no hay Duo
        #endif
    }

    private var demo: Bool {
        #if DEBUG
        Demo.has("-demo-duo-half")
        #else
        false
        #endif
    }
}

extension WindowMetrics {
    /// La pantalla de afuera del Duo, de pie o acostada (466 × 678): más ancha que un iPhone y más baja. Ahí los juegos se
    /// pueden jugar, con el aviso de que se ven mejor abierto (E5-A). Ningún otro iPhone mide así.
    nonisolated static var duoOuter: Bool {
        #if os(iOS) && !WIDGET_EXTENSION
        let s = size, short = min(s.width, s.height), long = max(s.width, s.height)
        return !ProcessInfo.onMac && short >= 440 && long <= 700
        #else
        return false
        #endif
    }
}

extension View {
    /// DU4-A: el control de la TV en la mitad derecha del Duo abierto y acostado, del pliegue a la orilla. El inspector del
    /// sistema ahí no sirve: sale como capa que oscurece lo de la izquierda, empieza antes del pliegue y aparta una franja para
    /// la hora (medido el 30 nov 2026). Lo de la izquierda se acomoda en su mitad y se sigue usando a la vez.
    func duoHalfPanel<Panel: View>(_ shown: Bool, @ViewBuilder panel: @escaping () -> Panel) -> some View {
        modifier(DuoHalfPanel(shown: shown, panel: panel))
    }
}

private struct DuoHalfPanel<Panel: View>: ViewModifier {
    let shown: Bool
    let panel: () -> Panel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            // La ventana de la izquierda se angosta de verdad (con un margen seguro la barra de pestañas seguía centrada en
            // toda la pantalla, bajo el panel): termina antes del pliegue.
            .frame(width: shown ? WindowMetrics.duoHalf : nil)
            .frame(maxWidth: .infinity, alignment: .leading)
            .overlay(alignment: .trailing) {
                if shown {
                    panel()
                        .frame(width: WindowMetrics.duoHalf)
                        .frame(maxHeight: .infinity)
                        .background(DS.surface.ignoresSafeArea())
                        .transition(.move(edge: .trailing))
                }
            }
            .animation(DS.Motion.smooth(reduceMotion), value: shown)
    }
}

extension View {
    /// El Duo de pie (abierto o a medio abrir, sobre la mesa): esto empieza después del pliegue, con su aire. Mide dónde caería
    /// (en la ventana) y baja lo justo; si ya cae después, no se mueve. En los demás aparatos y acostado, nada. Lo usa el control
    /// de la TV («control de mesa», DU5-A, 30 nov 2026): lo que suena arriba y lo que se toca abajo, sin cruzar el pliegue.
    func startsAfterFold() -> some View { modifier(StartsAfterFold()) }
}

private struct StartsAfterFold: ViewModifier {
    @State private var natural: CGFloat?
    /// La medida vale para un tamaño de ventana: se toma una vez (al deslizar o arrastrar la hoja no se persigue) y se
    /// vuelve a tomar al girar o abrir (revisión técnica, 30 nov 2026).
    @State private var measuredFor: CGSize?
    /// Mientras la hoja sube (o la pantalla gira) la medida sigue a la vista; ya asentada, se fija. Antes se fijaba la primera,
    /// tomada con la hoja todavía abajo, y «Dile a Orbital» se quedaba en el pliegue (revisión del 30 nov 2026).
    @State private var settled = false

    /// Donde caería sin bajarlo (la medida va por fuera del aire que se le suma, así que no se persigue a sí misma).
    private var push: CGFloat {
        guard WindowMetrics.foldAcross, let natural else { return 0 }
        return max(0, WindowMetrics.duoFoldTop + WindowMetrics.foldWidth + DS.TitleAction.duoFoldAir - natural)
    }

    func body(content: Content) -> some View {
        content
            .padding(.top, push)
            .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).minY } action: { y in
                let size = WindowMetrics.shared.size
                if natural == nil || measuredFor != size || !settled { natural = y; measuredFor = size }
            }
            .task(id: WindowMetrics.shared.size) {
                settled = false
                guard await Task.nap(for: DS.Motion.tabSettle) else { return }
                settled = true
            }
    }
}

// MARK: DX2 · arrastrar a la TV

extension EnvironmentValues {
    /// El control está abierto en la mitad derecha del Duo: los carteles de la izquierda se pueden arrastrar hasta él (DX2).
    @Entry var dropsOnTV = false
}

/// Lo que viaja al arrastrar un cartel hasta el control: un texto con marca propia, para no confundirlo con texto soltado de
/// otra app.
enum TVDrag {
    private static let mark = "orbital-tv"
    static func encode(_ route: TitleRoute) -> String { [mark, route.kind, route.metaID, route.title].joined(separator: "\u{1F}") }
    static func decode(_ text: String) -> TitleRoute? {
        let parts = text.components(separatedBy: "\u{1F}")
        guard parts.count == 4, parts[0] == mark else { return nil }
        return TitleRoute(kind: parts[1], metaID: parts[2], title: parts[3], poster: nil)
    }
}

extension View {
    /// DX2 (Fernando, 30 nov 2026): con el control abierto a la derecha, un cartel se arrastra y se suelta en él para verlo en
    /// la TV. Fuera de eso no cambia nada (el toque abre la ficha; «Ver en la TV» sigue en la ficha).
    func dragsToTV(_ route: TitleRoute) -> some View { modifier(DragsToTV(route: route)) }
    /// El control recibe el cartel y lo manda a la TV con la misma acción de «Ver en la TV».
    func takesDropsForTV(_ env: AppEnvironment) -> some View { modifier(TakesDropsForTV(env: env)) }
}

private struct DragsToTV: ViewModifier {
    let route: TitleRoute
    @Environment(\.dropsOnTV) private var on

    func body(content: Content) -> some View {
        if on { content.draggable(TVDrag.encode(route)) } else { content }
    }
}

private struct TakesDropsForTV: ViewModifier {
    let env: AppEnvironment
    @State private var over = false

    func body(content: Content) -> some View {
        content
            .overlay {
                if over {
                    ZStack {
                        Rectangle().fill(DS.scrim)
                        Label("Suéltalo para verlo en la TV", systemImage: "tv.and.mediabox").recipe(.cardTitle)
                    }
                    .overlay { Rectangle().strokeBorder(DS.accent, lineWidth: DS.Stroke.focus) }
                    .allowsHitTesting(false)
                    .transition(.opacity)
                }
            }
            .animation(DS.Motion.fade, value: over)
            .dropDestination(for: String.self) { items, _ in
                guard let route = items.lazy.compactMap(TVDrag.decode).first else { return false }
                Task { await env.playOnTV(kind: route.kind, metaID: route.metaID, videoID: nil, title: route.title) }
                return true
            } isTargeted: { over = $0 }
    }
}

/// Una pantalla que se parte en el pliegue: con el Duo abierto y acostado (`DS.Fold.splits`), lo de adelante en la mitad
/// izquierda y lo de atrás en la derecha, con el hueco del pliegue en medio; fuera de él, una columna. Es la pieza común de las
/// pantallas que se parten (30 nov 2026): nadie arma a mano su `HStack` con `DS.Fold.gap`. Funciona en la pantalla y en una
/// hoja centrada (su centro es el pliegue): las dos mitades miden lo mismo.
struct FoldHalves<Leading: View, Trailing: View>: View {
    /// nil: se parte cuando `DS.Fold.splits`. Una pantalla con más condiciones (letra de accesibilidad) pasa la suya.
    var splits: Bool?
    var alignment: VerticalAlignment = .center
    /// El aire entre las dos partes cuando van una sobre otra.
    var stacked: CGFloat = DS.Layout.titleToContent
    /// Pantallas sin desplazamiento (bienvenida, guía, lección): con el pliegue que da el sistema, las reparte iOS
    /// (`ArrangementView` `.split`, iOS 27.1), con su animación al abrir o girar. Dentro de un `ScrollView`, no.
    var system = false
    @ViewBuilder let leading: Leading
    @ViewBuilder let trailing: Trailing

    @ViewBuilder var body: some View {
        #if compiler(>=6.4)
        if system, WindowMetrics.fold != nil, (splits ?? DS.Fold.splits), #available(iOS 27.1, *) {
            ArrangementView { leading } secondary: { trailing }
                .arrangementViewStyle(.split.axes(.horizontal))
        } else { ours }
        #else
        ours
        #endif
    }

    @ViewBuilder private var ours: some View {
        let on = splits ?? DS.Fold.splits
        let layout = on ? AnyLayout(HStackLayout(alignment: alignment, spacing: DS.Fold.gap))
                        : AnyLayout(VStackLayout(alignment: .leading, spacing: stacked))
        layout {
            leading.frame(maxWidth: on ? .infinity : nil, alignment: .leading)
            trailing.frame(maxWidth: on ? .infinity : nil, alignment: .leading)
        }
    }
}

/// El ancho de un aviso flotante (los avisos, la pastilla de calificar): angosto en el iPad y la Mac, con el margen de la
/// pantalla; con el Duo abierto y acostado, en la mitad derecha (centrado caía encima del pliegue; 30 nov 2026).
struct NoticeWidth: ViewModifier {
    func body(content: Content) -> some View {
        if DS.Fold.splits {
            content.frame(maxWidth: DS.Fold.half).frame(maxWidth: .infinity, alignment: .trailing).padding(.trailing, DS.Space.gutter)
        } else {
            content.frame(maxWidth: DS.Toast.maxWidth).padding(.horizontal, DS.Space.gutter)
        }
    }
}

extension View {
    /// Ver `NoticeWidth`.
    func noticeWidth() -> some View { modifier(NoticeWidth()) }
}

/// FD1-B: el texto de una tarjeta (su nombre, su detalle) se recorre para no quedar en el pliegue del Duo abierto; el arte sí
/// lo cruza. Lo mide el renglón mismo en la ventana (`DS.Fold.textInsets`): vale en toda cuadrícula o fila. Fuera del Duo
/// abierto no mide nada.
struct ClearsFold: ViewModifier {
    @State private var insets = EdgeInsets()

    func body(content: Content) -> some View {
        content.padding(insets)
            .frame(maxWidth: .infinity, alignment: .leading)
            .onGeometryChange(for: EdgeInsets.self) { DS.Fold.splits ? DS.Fold.textInsets(of: $0.frame(in: .global)) : EdgeInsets() } action: {
                insets = $0
            }
    }
}

extension View {
    /// Ver `ClearsFold`.
    func clearsFold() -> some View { modifier(ClearsFold()) }
}

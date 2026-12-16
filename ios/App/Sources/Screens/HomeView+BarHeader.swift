import SwiftUI

extension EnvironmentValues {
    @Entry var homeDownloadActive = false
}

/// LD2-B (Fernando, 27 nov 2026): en la pantalla de afuera del Duo, el encabezado de Inicio va en el renglón de la hora (como
/// Buscar, Biblioteca y la ficha): iOS acomoda el logo, el control y tu foto alrededor de la hora y Inicio gana ~55 puntos de
/// alto. Solo ahí: en el iPhone normal no cambia nada («del 17 Pro no debería cambiar nada»).
extension HomeView {
    /// La pantalla baja y ancha del Duo cerrado (466 × 678): ningún iPhone normal de pie llega a esa proporción. Y la de adentro
    /// del Duo, abierto, de pie o a medio abrir (Fernando, 30 nov 2026: «que estuvieran en el mismo nivel los controles… y hasta
    /// arriba donde está… la señal… y horas, porque si no siento que se desperdicia espacio»).
    static var headerInBar: Bool { WindowMetrics.shortPhone || WindowMetrics.duoInner }
    /// Con una actividad la hora ya no deja el mismo espacio. Fuera de esa franja el nombre
    /// y el mando permanecen juntos, sin depender de la prioridad de la barra del sistema.
    var usesClockRow: Bool {
        if WindowMetrics.duoInner { return true }
        guard WindowMetrics.titleBesideClock else { return Self.headerInBar }
        return tvNow.model.now == nil && tvNow.model.game == nil && !homeDownloadActive && typeSize <= .large
    }

    /// El aire de arriba de la página (el de Para ti y Buscar). La portada de orilla a orilla lo cubre: llega a la barra.
    static let pageTop = DS.Space.s2

    /// El logo a la izquierda y el control y tu foto a la derecha, como en todo iPhone (Fernando, 1 dic 2026: «mantener el
    /// patrón que la gente sabe de que perfil, ajustes está a la derecha… en cualquier modo»). Antes iban junto al logo porque
    /// iOS los mandaba a «…» al lado de la hora; con prioridad alta (iOS 27) se quedan a la vista.
    /// Abierto de pie, el Duo conserva el par junto a la hora incluso con el accesorio de TV abajo.
    private var insidePortrait: Bool { WindowMetrics.duoInner && !WindowMetrics.duoBook }
    var showsRemote: Bool { openRemote != nil && (insidePortrait || WindowMetrics.titleBesideClock || tvNow.model.now == nil || !Self.hasTabAccessory) }

    /// Hay «Seguir viendo» (del tipo que estás viendo) para encimar en el borde de la portada. Sin él, la portada no le guarda
    /// lugar: quedaba un hueco vacío bajo los puntos (Fer, 13 dic 2026, en Clayface: «hay mucho espacio vacío entre eso y lo
    /// más visto esta semana»).
    var railRides: Bool {
        let kind = home.model.spotlightKind
        return home.model.continueWatching.contains { kind == nil || $0.kind == kind }
    }

    var kindBinding: Binding<String> {
        Binding(get: { home.model.spotlightKind ?? "" }, set: { home.model.spotlightKind = $0.isEmpty ? nil : $0 })
    }

    @ToolbarContentBuilder var barHeader: some ToolbarContent {
        // En la pantalla interior vertical cabe el nombre junto al planeta aun con la TV activa.
        ToolbarItem(placement: .topBarLeading) { AppMark(small: true, markOnly: tvNow.model.now != nil && !insidePortrait).fixedSize() }
            .sharedBackgroundVisibility(.hidden)
            .keepsVisible()
        ToolbarItem(placement: .orbitalHeaderActions) {
            HStack(spacing: DS.Space.s2) {   // con más aire ya no cabe junto a la hora: iOS manda el renglón a «…» (probado)
                if showsRemote {
                    Button { openRemote?() } label: {
                        Image(systemName: "av.remote").font(DS.TextRecipe.section.font)
                            .dsGrowTouch()
                    }
                        .accessibilityLabel(Text("Control de tu Orbital")).accessibilityIdentifier("home-remote")
                }
                ProfileButton(avatar: look.avatar)
            }
            .buttonStyle(.plain).foregroundStyle(DS.text)
            .fixedSize()
        }
        .sharedBackgroundVisibility(.hidden)
        .keepsVisible()
    }

    /// HB1-B (Fernando, 27 nov 2026: «vamos con el filtro en la portada»): el filtro de Inicio va recogido (solo lo que ves) en
    /// la esquina de arriba de la portada, a la misma distancia de la orilla que el texto de la portada. Se abre hacia la
    /// izquierda con los tres. Primero en el Duo (no cabía en el renglón de la hora); desde la misma noche en todo iPhone
    /// (Fernando: «que sea lo más posible la misma aplicación… para reducir mantenimiento»). En el iPad y la Mac sigue arriba.
    static var kindOnHero: Bool { headerInBar || WindowMetrics.phoneLayout }

    /// El Duo abierto de pie (o a medio abrir, sobre la mesa): la portada llena la mitad de arriba y termina antes del pliegue;
    /// «Seguir viendo» empieza en la de abajo, después del pliegue, sin encimarse (30 nov 2026). Antes la portada llenaba casi
    /// toda la pantalla, «Ver» quedaba junto a las pestañas y los puntos debajo de ellas.
    var duoStandHome: Bool { WindowMetrics.foldAcross && homeTop > 0 }
    /// La proporción de la portada para que termine antes del pliegue: de la barra de arriba (`homeTop`, más el aire de la página)
    /// al aire antes del pliegue.
    var duoStandAspect: CGFloat {
        WindowMetrics.column.width / max(1, WindowMetrics.duoFoldTop - DS.TitleAction.duoFoldAir - homeTop - DS.Space.s2)
    }

    @ViewBuilder var heroKind: some View {
        if Self.kindOnHero {
            DSKindFilter(kind: kindBinding, menu: true, open: $heroKindOpen).accessibilityIdentifier("home-kind-filter")
                // A la misma distancia de la orilla que el texto de la portada: en claro es tarjeta (su orilla + su margen); en
                // oscuro el arte llega a la orilla (solo el margen).
                .padding(.top, DS.Space.gutter).padding(.trailing, scheme == .dark ? DS.Space.gutter : DS.Space.gutter * 2)
        }
    }
}

extension ToolbarContent {
    /// Que iOS no lo mande a «…» cuando falta espacio junto a la hora (iOS 27; antes, como venga).
    @ToolbarContentBuilder func keepsVisible() -> some ToolbarContent {
        #if compiler(>=6.4)
        if #available(iOS 27.0, *) { visibilityPriority(.high) } else { self }
        #else
        self   // el Xcode de la CI (26.3) no conoce visibilityPriority
        #endif
    }
}

import UIKit
import SwiftUI

/// DU1 · las barras en el iPhone Duo: en la pantalla de afuera (y en la de adentro acostada) iOS manda la barra de pestañas y la
/// de la hora a una franja al costado. `toolbarVerticalBehavior(.disabled)` (iOS 27.1) las regresa abajo y arriba, como en
/// cualquier iPhone. En los demás aparatos no hace nada. La decisión vive en `DuoBars.below`.
enum DuoBars {
    /// ¿Van las barras abajo y arriba? Sí (LD1-B, Fernando, 27 nov 2026: «vamos con LD1B»): la hora arriba y las pestañas
    /// abajo, como en cualquier iPhone. En Debug, `-demo-duo-bars-side` deja la franja del costado para comparar.
    static var below: Bool {
        #if DEBUG
        !(Demo.isOn && Demo.has("-demo-duo-bars-side"))
        #else
        true
        #endif
    }
}

extension View {
    /// UIKit le pregunta la preferencia a lo que está hasta arriba de cada presentación (la ventana, cada hoja, cada pantalla
    /// completa), no a quien la abrió: la raíz (`TabBarFirst`), `appSheet` y cada `fullScreenCover` la declaran. Si una hoja no
    /// lo hace, con DU1-B regresa la franja del costado y deja un hueco de ~90 puntos a la derecha (27 nov 2026, el control
    /// de la TV en el Duo cerrado). Lo cuida `DesignRulesTests+Covers`.
    func duoBars() -> some View { duoBars(below: DuoBars.below) }

    @ViewBuilder func duoBars(below: Bool) -> some View {
        #if compiler(>=6.4)
        if below, #available(iOS 27.1, *) { toolbarVerticalBehavior(.disabled) } else { self }
        #else
        self   // el Xcode de la CI (26.3) no conoce la API: ahí no hay Duo
        #endif
    }
}

/// Las barras del sistema (la de pestañas y la de arriba de Explorar) se desvanecen al ritmo de la puerta del mosaico, sin
/// quitarlas: solo su transparencia. Quitarlas a medio jalón cambiaba los márgenes de la lista, la distancia brincaba y la puerta
/// se cerraba sola. Así, al soltar, la pantalla ya es el mosaico a pantalla completa y el cambio no se nota (Fer, 11 dic 2026:
/// «quiero que el cambio no se note nada»).
@MainActor enum DoorBars {
    /// 1 = barras a la vista; 0 = apagadas (la puerta abierta o el mosaico).
    static func set(_ alpha: CGFloat) {
        for bar in bars() where bar.alpha != alpha { bar.alpha = alpha }
    }

    /// Regresarlas, con un fundido (al volver del mosaico, o para la flecha ‹ del mosaico).
    static func restore(after delay: TimeInterval = 0, duration: TimeInterval) {
        UIView.animate(withDuration: duration, delay: delay, options: [.allowUserInteraction, .beginFromCurrentState]) { set(1) }
    }

    /// Solo la de arriba (la flecha ‹ del mosaico); la de pestañas se queda apagada mientras el mosaico la esconde.
    static func restoreTop(after delay: TimeInterval, duration: TimeInterval) {
        UIView.animate(withDuration: duration, delay: delay, options: [.allowUserInteraction, .beginFromCurrentState]) {
            for bar in bars() where bar is UINavigationBar { bar.alpha = 1 }
        }
    }

    /// La barra de pestañas y la de navegación que se ven ahora (las de las otras pestañas están escondidas).
    private static func bars() -> [UIView] {
        guard let window = AppWindows.keyWindow else { return [] }
        var out: [UIView] = []
        func walk(_ v: UIView) {
            if v.isHidden { return }
            if v is UITabBar || v is UINavigationBar {
                if v.convert(v.bounds, to: window).intersects(window.bounds) { out.append(v) }
                return
            }
            v.subviews.forEach(walk)
        }
        walk(window)
        return out
    }
}

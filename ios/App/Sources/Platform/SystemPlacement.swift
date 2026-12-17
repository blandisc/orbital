import SwiftUI

/// Fase 3 de «espacio, no aparato» (1 dic 2026): dónde van las hojas y los botones de barra lo dice el sistema (iOS 27), no
/// una cuenta nuestra. En iOS 26 y en el Xcode de la CI (26.3) estas envolturas no hacen nada: todo queda como hoy (EN1-A).
enum SystemPlacement {
    /// En el Duo la barra superior mantiene juntos los dos botones y el área del sistema.
    static var pinsDuoHeaderActions: Bool { WindowMetrics.duoInner || WindowMetrics.titleBesideClock }

    /// ¿Puede el sistema poner una hoja a un lado? Desde iOS 27, y no en la Mac (ahí la hoja es ventana).
    static var sheetsAside: Bool {
        #if compiler(>=6.4)
        if #available(iOS 27.0, *) { return !ThisDevice.isMac }
        #endif
        return false
    }
}

extension ToolbarItemPlacement {
    /// En el Duo, Control y Ajustes se anclan al extremo disponible junto al área del sistema.
    /// La hora y las actividades las mide iOS.
    static var orbitalHeaderActions: ToolbarItemPlacement {
        #if compiler(>=6.4)
        if #available(iOS 27.0, *), SystemPlacement.pinsDuoHeaderActions { return .topBarPinnedTrailing }
        #endif
        return .topBarTrailing
    }

    /// «Listo» y «Guardar»: fijo arriba a la derecha; si la barra se llena, lo demás se va al «…» y este botón nunca.
    static var confirm: ToolbarItemPlacement {
        #if compiler(>=6.4)
        if #available(iOS 27.0, *), !ThisDevice.isMac { return .topBarPinnedTrailing }
        #endif
        return .confirmationAction
    }
}

extension View {
    /// Recupera parte del margen de la barra fijada en la pantalla interior del Duo.
    /// Aplica al grupo completo para que los botones conserven su separación y el mismo renglón.
    func duoHeaderEdge() -> some View {
        let inset = WindowMetrics.duoInner ? DS.Space.s2 + DS.Space.s1 : 0
        return padding(.trailing, -inset)
    }

    /// La hoja a la derecha (a medio abrir, del pliegue a la orilla) cuando `aside`; si no, donde el sistema la ponga siempre.
    @ViewBuilder func sheetAside(_ aside: Bool) -> some View {
        #if compiler(>=6.4)
        if #available(iOS 27.0, *) { presentationPlacement(aside ? .trailing : .automatic) } else { self }
        #else
        self
        #endif
    }
}

extension ToolbarContent {
    /// Si la barra se llena, este botón es el primero que se va al «…» (iOS 27). Lo que se hace también de otro modo
    /// (deslizar, el menú) lleva esto; «Listo», el perfil y regresar, nunca.
    @ToolbarContentBuilder func dropsFirst() -> some ToolbarContent {
        #if compiler(>=6.4)
        if #available(iOS 27.0, *) { visibilityPriority(.low) } else { self }
        #else
        self
        #endif
    }
}

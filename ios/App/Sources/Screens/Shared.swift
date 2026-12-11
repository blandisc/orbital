import SwiftUI
import OrbitalCore
import OrbitalModels

/// Arriba a la derecha de cada pestaña: tu avatar, que abre Ajustes (en todas igual: siempre se sabe dónde están).
struct ProfileButton: View {
    /// Opcional a propósito: va en la barra de arriba (ver `ToolbarEnvironmentTests`).
    @Environment(AppEnvironment.self) private var env: AppEnvironment?
    var avatar: String?
    var body: some View {
        NavigationLink(value: SettingsRoute()) { AvatarImage(id: avatar ?? env?.services.appSettings.avatar ?? AppSettings().avatar) }
            .accessibilityLabel(Text("Ajustes"))
    }
}

/// Una lista de Inicio abierta completa desde su encabezado («Mi lista 12 ›»).
struct HomeListRoute: Hashable {
    var id: String
    /// La lista tuya que enseña (para «Quitar de …» al dejar picado un título); «Para ti» y «Seguir viendo» no son una lista.
    var list: SaveDestination? { id == "watchlist" ? .myList : nil }
}

/// El aviso del modo degradado en una pantalla: `DSDegradedNotice` con los textos en el idioma de la app y su salida
/// (Descargas, Ajustes o reintentar lo de esa pantalla).
struct DegradedNotice: View {
    @Environment(AppEnvironment.self) private var env
    let state: Degraded
    var retry: (() -> Void)?
    var dismiss: (() -> Void)?

    var body: some View {
        // OF-B (Fernando, 11 dic 2026): sin red, un solo mensaje, el aviso de arriba (`DSOfflineBanner`). Aquí solo se deja
        // su lugar para que no tape la página. Las demás causas (un servicio caído, algo sin conectar) siguen con su tarjeta.
        if state == .offline {
            Color.clear.frame(height: DS.Offline.room).accessibilityHidden(true)
        } else {
            card
        }
    }

    private var card: some View {
        DSDegradedNotice(state: state, text: { env.message($0) }, act: { env.perform(state.action, retry: retry) }, retry: retry, dismiss: dismiss,
                         service: env.services.debrid.service)
    }
}

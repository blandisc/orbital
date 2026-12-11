import SwiftUI
import OrbitalCore
import OrbitalModels

/// Arriba a la derecha de cada pestaña: tu avatar, que abre Ajustes (en todas igual: siempre se sabe dónde están).
struct ProfileButton: View {
    /// Opcional a propósito: va en la barra de arriba (ver `ToolbarEnvironmentTests`).
    @Environment(AppEnvironment.self) private var env: AppEnvironment?
    var avatar: String?
    var body: some View {
        OpenSettingsLink { AvatarImage(id: avatar ?? env?.services.appSettings.avatar ?? AppSettings().avatar) }
            .accessibilityLabel(Text("Ajustes"))
    }
}

/// Lo que abre Ajustes desde una pantalla (tu foto, «Conectar Trakt», «Abrir Ajustes»). AJ-C (11 dic 2026): en la Mac, Ajustes
/// es su propia ventana (`SettingsWindow`); en iPhone e iPad se empuja en la pestaña como siempre.
struct OpenSettingsLink<Label: View>: View {
    @ViewBuilder var label: Label
    var body: some View {
        if ThisDevice.isMac { Button { AppEnvironment.shared.ui.openSettings = true } label: { label } }   // mismo estilo que tendría el NavigationLink
        else { NavigationLink(value: SettingsRoute()) { label } }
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
        DSDegradedNotice(state: state, text: { env.message($0) }, act: { env.perform(state.action, retry: retry) }, retry: retry, dismiss: dismiss,
                         service: env.services.debrid.service)
    }
}

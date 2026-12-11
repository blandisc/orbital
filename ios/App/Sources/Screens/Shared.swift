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

/// EN-B (Fer, 11 dic 2026): arriba a la derecha, el mismo par en todas las pestañas: el control de tu Orbital y tu foto.
/// Así nada brinca al cambiar de pestaña y la TV siempre está a un toque. Sin control disponible, solo la foto.
struct HeaderTrailing: View {
    @Environment(\.openRemote) private var openRemote
    var body: some View {
        HStack(spacing: DS.Space.s2) {
            if let openRemote {
                Button { openRemote() } label: {
                    Image(systemName: "av.remote").font(DS.TextRecipe.section.font)
                        .padding(DS.Space.s4).contentShape(Rectangle()).padding(-DS.Space.s4)   // ds-exception: crece el toque, no el dibujo (como en Inicio)
                }
                .accessibilityLabel(Text("Control de tu Orbital"))
            }
            ProfileButton()
        }
        .buttonStyle(.plain).foregroundStyle(DS.text)
        .fixedSize()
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

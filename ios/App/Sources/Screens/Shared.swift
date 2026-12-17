import SwiftUI
import OrbitalCore
import OrbitalModels

/// Arriba a la derecha de cada pestaña: tu avatar, que abre Ajustes (en todas igual: siempre se sabe dónde están).
struct ProfileButton: View {
    /// Opcional a propósito: va en la barra de arriba (ver `ToolbarEnvironmentTests`).
    @Environment(AppEnvironment.self) private var env: AppEnvironment?
    var avatar: String?
    var body: some View {
        NavigationLink(value: SettingsRoute()) {
            AvatarImage(id: avatar ?? env?.services.appSettings.avatar ?? AppSettings().avatar, size: DS.Avatar.toolbar - DS.Space.s1)
                .frame(width: DS.Size.touchTarget, height: DS.Size.touchTarget)
                .contentShape(Rectangle())
        }
        .accessibilityLabel(Text("Ajustes"))
        .accessibilityIdentifier("header-settings")
    }
}

/// Control y Ajustes tienen el mismo lugar y el mismo blanco de toque.
struct HeaderTrailing: View {
    @Environment(\.openRemote) private var openRemote
    var showsRemote = true
    var avatar: String?
    var remoteID = "header-remote"

    var body: some View {
        HStack(spacing: 0) {
            if showsRemote, let openRemote {
                Button { openRemote() } label: {
                    Image(systemName: "av.remote").font(DS.TextRecipe.cardTitle.font)
                        .frame(width: DS.Size.touchTarget, height: DS.Size.touchTarget)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel(Text("Control de tu Orbital"))
                .accessibilityIdentifier(remoteID)
            }
            ProfileButton(avatar: avatar)
        }
        .buttonStyle(.plain).foregroundStyle(DS.text)
        .dsChromeType().fixedSize()
        .macTopGlass(Capsule())
    }
}

struct HeaderActionsToolbar: ToolbarContent {
    var showsRemote = true
    var avatar: String?
    var remoteID = "header-remote"

    var body: some ToolbarContent {
        ToolbarItem(placement: .orbitalHeaderActions) {
            HeaderTrailing(showsRemote: showsRemote, avatar: avatar, remoteID: remoteID)
                .duoHeaderEdge()
        }
        .sharedBackgroundVisibility(.hidden)
        .keepsVisible()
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

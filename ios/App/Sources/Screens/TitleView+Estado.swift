import SwiftUI
import OrbitalCore
import OrbitalModels

/// G1-A (Fernando, 9 nov 2026: «me gusta tu sugerencia»): un solo botón dice cómo vas con el título y reemplaza a «Ya la vi»,
/// «Guardar» y «Seguir». Sin estado, un toque la guarda en Mi lista (como «Guardar»); con estado, un toque abre «¿Cómo vas
/// con…?». Mantener el dedo siempre lo abre. docs/producto/live-activity-2026-11-08/gestor-maquetas.html
/// En la TV: la ficha sigue con sus botones; lo que se marca aquí le llega por Trakt (pendiente en el registro de paridad).
extension TitleView {
    func statusAction(_ model: TitleModel) -> some View {
        let follow = env.follow
        let _ = follow.track()
        let status = model.status(dropped: follow.hidden.contains(model.metaID))
        // F1 (Fernando, 12 nov 2026): «Guardar» o, ya en alguna parte, el marcador lleno y el color del arte, en un solo renglón.
        // 5 dic 2026 («abrí Lost y no me queda claro en qué está guardada»): el mosaico dice DÓNDE está («En Mi lista», «Viendo»,
        // «La dejé»), con las mismas palabras del menú, en series y en películas. «Vista» es su propio mosaico (antes «Viendo» y
        // «Vista» se confundían): una vista que sigue en Mi lista dice «En Mi lista»; si no, «Guardada».
        let label = ActionTileLabel(title: Self.tileTitle(status, inList: model.inLibrary),
                                    symbol: status == .none ? DS.Symbol.save : (status == .watching || status == .dropped ? Self.statusSymbol(status) : DS.Symbol.saved),
                                    active: status != .none, tint: artAccent)
        return Group {
            if status == .none {
                Menu { statusMenu(model, status, follow) } label: { label } primaryAction: { Task { await quickSave(model) } }
                    .accessibilityHint(Text("Mantén presionado para ver las opciones"))
            } else {
                Menu { statusMenu(model, status, follow) } label: { label }
            }
        }
        .menuStyle(.button).buttonStyle(.plain)
        .dsFeedback(.success, trigger: saveBuzz)   // solo tu toque (guardar), nunca el estado que llega al cargar la ficha
        .animation(DS.Motion.base(reduceMotion), value: status)
        .accessibilityValue(status == .none ? Text(verbatim: "") : Self.statusTitle(status))
        .accessibilityIdentifier("title-status")
    }

    /// Lo que dice el mosaico de estado: dónde está guardada.
    static func tileTitle(_ status: TitleStatus, inList: Bool) -> Text {
        switch status {
        case .none: Text("Guardar")
        case .inList: Text("En Mi lista")
        case .watching: Text("Viendo")
        case .watched: inList ? Text("En Mi lista") : Text("Guardada")
        case .dropped: Text("La dejé")
        }
    }

    static func statusTitle(_ status: TitleStatus) -> Text {
        switch status {
        case .none: Text("Mi lista")
        case .inList: Text("En Mi lista")
        case .watching: Text("Viendo")
        case .watched: Text("Vista")
        case .dropped: Text("La dejé")
        }
    }

    static func statusSymbol(_ status: TitleStatus) -> String {
        switch status {
        case .none: DS.Symbol.save
        case .inList: DS.Symbol.saved
        case .watching: "play.circle.fill"
        case .watched: "checkmark.circle.fill"
        case .dropped: "eye.slash.fill"   // un estado: relleno, como los demás (GD2: antes el único de contorno)
        }
    }

    /// «¿Cómo vas con…?»: las respuestas (la elegida con la palomita), la campana de una serie y tus listas.
    @ViewBuilder private func statusMenu(_ model: TitleModel, _ status: TitleStatus, _ follow: FollowModel) -> some View {
        let series = model.kind == "series"
        let canDrop = series ? follow.available : (model.inLibrary || model.resumeFraction != nil)
        Section {
            Button { Task { await toggleList(model, status, follow) } } label: {
                Label { Text("En Mi lista") } icon: { Image(systemName: status == .inList ? DS.Symbol.done : DS.Symbol.save) }
            }
            if series, status == .watching || status == .dropped && model.watchedAnyEpisode {
                Button { Task { await showAgain(model, follow) } } label: {
                    Label { Text("Viendo") } icon: { Image(systemName: status == .watching ? "checkmark" : "play.circle") }
                }
            }
            // Marcar como vista vive en su mosaico («Vista», F1): aquí solo si ese mosaico no está.
            if !canMarkWatched(model) {
                Button { marking = series ? .series : .movie } label: {
                    Label { Text("Vista") } icon: { Image(systemName: status == .watched ? "checkmark" : "checkmark.circle") }
                }
            }
            if canDrop {
                Button { Task { status == .dropped ? await showAgain(model, follow) : await drop(model, follow) } } label: {
                    Label { Text("La dejé") } icon: { Image(systemName: status == .dropped ? "checkmark" : "eye.slash") }
                }
            }
        } header: { Text("¿Cómo vas con \(titleName(model.title, id: model.metaID, kind: model.kind))?") }
        if series, follow.available {
            Section {
                // Un renglón como los de arriba (palomita si está prendido): el `Toggle` del sistema dejaba la campana turquesa y sin
                // palomita al apagarlo, y parecía que seguía prendida (5 dic 2026: «le picas que ya no lo haga y no se quita»).
                let following = follow.isFollowing(model.metaID)
                Button { Task { await setBell(model, follow, !following) } } label: {
                    Label { Text("Avisarme de episodios nuevos") } icon: { Image(systemName: following ? "checkmark" : "bell") }
                }
                .accessibilityAddTraits(following ? .isSelected : [])
                .accessibilityIdentifier("title-bell")
                .disabled(status == .dropped)
            }
        }
        if model.traktAvailable {
            // I7 · una sola puerta para guardar: Mi lista, Favoritos y tus listas (el corazón de arriba ya no va).
            Section { Button("Guardar en…", systemImage: DS.Symbol.save) { saving = true } }
        }
    }

    private func toggleList(_ model: TitleModel, _ status: TitleStatus, _ follow: FollowModel) async {
        if status == .dropped { _ = await follow.unhide(model.metaID) }
        let adding = !model.inLibrary
        await model.toggleLibrary()
        if adding { saveBuzz += 1; env.notify(saved: model.saveDestination, undo: true) { Task { await model.toggleLibrary() } } }
        else { env.notify(removed: model.saveDestination) { Task { await model.toggleLibrary() } } }
    }

    /// «Viendo» desde «La dejé»: la serie regresa a Seguir viendo (sin la campana, como estaba al dejarla).
    private func showAgain(_ model: TitleModel, _ follow: FollowModel) async {
        guard follow.hidden.contains(model.metaID) else { return }
        if let problem = await follow.unhide(model.metaID, following: false) { env.notify(problem, tone: .error); return }
        saveBuzz += 1
        env.notify("Otra vez en Seguir viendo", detail: model.title, tone: .info)
    }

    /// «La dejé»: una serie se esconde (sale de Seguir viendo, de tus estrenos y de los avisos) y sale de Mi lista; una película
    /// sale de Mi lista y de Seguir viendo. Lo visto se queda. Con «Deshacer».
    private func drop(_ model: TitleModel, _ follow: FollowModel) async {
        let wasInList = model.inLibrary
        if model.kind == "series" {
            if let problem = await follow.hide(model.metaID) { env.notify(problem, tone: .error); return }
            await ReleaseNotifier.forget(model.metaID)
            if wasInList { await model.toggleLibrary() }
            env.notify("La dejaste", detail: model.title, tone: .info, actionTitle: "Deshacer", actionSymbol: "arrow.uturn.backward") {
                Task {
                    if let problem = await follow.undoHide(model.metaID) { env.notify(problem, tone: .error) }
                    if wasInList, !model.inLibrary { await model.toggleLibrary() }
                }
            }
        } else {
            await model.dropMovie()
            env.notify("La dejaste", detail: "Ya no sale en Mi lista ni en Seguir viendo", tone: .info, actionTitle: "Deshacer", actionSymbol: "arrow.uturn.backward") {
                Task { await model.undoDropMovie(wasInList: wasInList) }
            }
        }
    }

    private func setBell(_ model: TitleModel, _ follow: FollowModel, _ on: Bool) async {
        if let problem = await follow.setFollowing(model.metaID, on) { env.notify(problem, tone: .error); return }
        env.notify(on ? "Te aviso de episodios nuevos" : "Sin avisos de episodios nuevos", detail: model.title, tone: .info,
                   actionTitle: "Deshacer", actionSymbol: "arrow.uturn.backward") { Task { _ = await follow.setFollowing(model.metaID, !on) } }
    }
}

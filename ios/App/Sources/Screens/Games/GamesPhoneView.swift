import OrbitalCore
import SwiftUI

struct GamesPhoneRoute: Hashable {}

/// Descargas de juegos (Fernando, 1 dic 2026: «un solo lugar con todo lo que se baja»): lo que va bajando con su avance y su
/// velocidad, lo que ya está en tu iPhone (con sus extras, como la TV) y, al final, lo que se puede bajar con su tamaño. Se
/// abre desde la portada de Juegos.
struct GamesPhoneView: View {
    @Environment(GamesCatalog.self) private var catalog
    @Environment(AppEnvironment.self) private var env
    /// QJ-A (Fernando, 3 dic 2026: «en juegos descargados que también le puedas dar como a la derecha para eliminarlo»): el
    /// juego que deslizaste para quitar; se pregunta antes, porque volver a bajarlo tarda.
    @State private var removing: GameItem?

    var body: some View {
        let downloading = catalog.downloading + catalog.preparing.filter { $0.place != .phone }   // Switch: lo que tu Mac prepara
        let here = GameOrder.recent.apply(catalog.onPhone)
        // Los de Switch también (Fer, 15 dic 2026: «abajo donde dice vive en la TV para bajar, no aparecen los de Switch»): no se
        // bajan directo, tu Mac los arma (`SwitchPrepActions` en su ficha); lo que ya se prepara va arriba, en «Bajando».
        let cloud = catalog.games.filter { $0.place == .tv && $0.playable && ($0.downloadable || ($0.console == .nintendoSwitch && $0.prep == nil)) }
        ScrollView {
            Group {
                if DS.Fold.splits && !cloud.isEmpty {
                    // A medio abrir y acostado, una mitad cada uno (como Descargas): a la izquierda lo tuyo, a la derecha lo que
                    // se puede bajar; el pliegue cae entre las dos.
                    FoldHalves(splits: true, alignment: .top) {
                        mine(here: here, downloading: downloading)
                    } trailing: {
                        section(Text("Para bajar"), eyebrow: Text("Viven en la TV"), cloud)
                    }
                } else {
                    VStack(alignment: .leading, spacing: DS.Layout.betweenSections) {
                        mine(here: here, downloading: downloading)
                        if !cloud.isEmpty { section(Text("Para bajar"), eyebrow: Text("Viven en la TV"), cloud) }
                    }
                    // Una lista se lee en una columna: en pantallas anchas (el Duo abierto, el iPad) al centro, como Descargas
                    // (Fernando, 4 dic 2026, del Duo abierto y acostado: «no se ve muy bien»; iba pegada a la izquierda).
                    .frame(maxWidth: DS.TitleAction.wideReading)
                    .frame(maxWidth: .infinity)
                }
            }
            .padding(.horizontal, DS.Space.gutter)
            .padding(.top, DS.Layout.screenTop)
            .padding(.bottom, DS.Layout.screenBottom)
            .overlay(alignment: .top) {
                if downloading.isEmpty, here.isEmpty, cloud.isEmpty {
                    DSEmptyState(symbol: "arrow.down.circle", title: Text("Nada bajado todavía"),
                                 message: Text("En la ficha de un juego, «Bajar de la TV»."), fills: false)
                        .padding(.top, DS.Layout.screenTop)
                }
            }
        }
        .swipesRows()
        .background(Backdrop())
        .dsInlineTitle("Juegos en tu iPhone")   // DS-C: «Descargas» ya es la de Biblioteca (películas y series)
        .dsConfirm(askTitle(removing), isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } })) {
            Button("Quitar del iPhone", role: .destructive) { if let game = removing { catalog.perform(.quitar, game.id) }; removing = nil }
            Button("Dejarlo", role: .cancel) { removing = nil }
        } message: {
            askDetail(removing)
        }
    }

    /// La misma pregunta que la ficha («Quitar del iPhone»).
    private func askTitle(_ game: GameItem?) -> Text {
        guard let game else { return Text(verbatim: "") }
        return Text("¿Quitar \(game.title) del iPhone?")
    }

    private func askDetail(_ game: GameItem?) -> Text {
        guard let game else { return Text(verbatim: "") }
        return Text("Liberas \(game.sizeText). Tu partida se queda en la TV; para volver a jugar aquí hay que bajarlo otra vez.")
    }

    /// Lo tuyo: el espacio (como Descargas, por consola en su color), lo que baja y lo que ya está aquí.
    @ViewBuilder private func mine(here: [GameItem], downloading: [GameItem]) -> some View {
        VStack(alignment: .leading, spacing: DS.Layout.betweenSections) {
            if !here.isEmpty { storage(here) }
            if !downloading.isEmpty { section(Text("Bajando"), eyebrow: nil, downloading) }
            if !here.isEmpty { section(Text("En tu iPhone"), eyebrow: Text("Juegas sin la TV"), here) }
        }
    }

    /// La barra de espacio de Descargas (`StorageBar`): tus juegos por consola, cada una en su color (las tres que más
    /// ocupan; el resto, «Otras: » con sus nombres), lo de las otras apps y lo libre.
    private func storage(_ here: [GameItem]) -> some View {
        let gb: Double = 1_000_000_000
        let byConsole = Dictionary(grouping: here, by: \.console.id).map { (id: $0.key, console: $0.value[0].console, bytes: $0.value.reduce(0) { $0 + $1.gigabytes }) }
            .sorted { $0.bytes > $1.bytes }
        var parts = byConsole.prefix(DS.Games.storageConsoles).map {
            StorageBar.Part(id: $0.id, label: Text($0.console.name), bytes: Int64($0.bytes * gb), color: DS.Games.ConsoleTint.color($0.id))
        }
        let others = byConsole.dropFirst(DS.Games.storageConsoles)
        let rest = others.reduce(0) { $0 + $1.bytes }
        // Dice cuáles son (Fernando, 4 dic 2026: «sale “otras consolas”: debería decir cuáles son»): «Otras: GBA, Wii».
        let names = others.map { String(localized: $0.console.dataName) }.formatted(.list(type: .and, width: .narrow).locale(env.uiLocale))
        if rest > 0 { parts.append(.init(id: "otras", label: Text("Otras: \(names)"), bytes: Int64(rest * gb), color: DS.accent)) }
        let free = Int64(catalog.freeGigabytes) * Int64(gb)
        let total = catalog.live ? DiskSpace.totalBytes() : DS.Games.demoDiskBytes
        return StorageBar(parts: parts, free: free, total: total, format: { ByteSize.text($0, locale: env.uiLocale) }, used: { Text("Tus juegos usan \($0)") })
            .padding(.horizontal, DS.Space.s4).padding(.vertical, DS.Space.s4)
            .dsCard(.card)
            .accessibilityIdentifier("games-phone-storage")
    }

    private func section(_ title: Text, eyebrow: Text?, _ games: [GameItem]) -> some View {
        VStack(alignment: .leading, spacing: DS.Layout.titleToContent) {
            DSSectionHead(title: title, count: games.count, eyebrow: eyebrow)
            VStack(alignment: .leading, spacing: DS.Space.s2) { ForEach(games) { row($0) } }
        }
    }

    private func row(_ game: GameItem) -> some View {
        NavigationLink(value: GameRoute(id: game.id)) {
            HStack(spacing: DS.Space.s2) {
                GameArt(title: game.title, url: game.art.cover, showsTitle: false, whole: true, maxPoints: DS.Games.boxArtPoints)
                    .frame(width: DS.Games.listCover, height: DS.Games.listCover / game.console.boxAspect)
                    .clipShape(.rect(cornerRadius: DS.Radius.xs, style: .continuous))
                VStack(alignment: .leading, spacing: DS.Space.s1) {
                    Text(game.title).recipe(.labelLarge, color: DS.text).lineLimit(2)
                    if game.prep != nil, game.place != .phone {
                        SwitchPrepProgress(game: game, reachable: catalog.reachable)
                    } else if case .downloading(let done) = game.place {
                        DSProgress(fraction: done)
                        game.downloadLine(speed: catalog.speeds[game.id]).recipe(.footnote, color: DS.textMuted)
                    } else {
                        game.listDetail.recipe(.footnote, color: DS.textMuted).lineLimit(1).minimumScaleFactor(DS.Games.factShrink)
                    }
                    if let extras = GameDetailView.extrasText(game) {
                        extras.recipe(.footnote, color: DS.textMuted)   // DLC y expansiones, con las palabras de la TV
                    }
                }
                Spacer(minLength: DS.Space.s2)
                trailing(game)
            }
            .padding(DS.Space.s2)
            .frame(minHeight: DS.Size.touchTarget)
            .dsCard(.row, translucent: true)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .contain)
        // QJ-A: deslizar a la izquierda para quitarlo (iOS 27); en iOS 26, al mantener el dedo. La misma pregunta que la ficha.
        .contextMenu { if catalog.removable(game) { Button("Quitar del iPhone", systemImage: "trash", role: .destructive) { removing = game } } }
        .swipeActions {
            if catalog.removable(game) {
                Button("Quitar", systemImage: "trash", role: .destructive) { removing = game }.tint(DS.danger)
            }
        }
        .accessibilityAction(named: Text("Quitar del iPhone")) { if catalog.removable(game) { removing = game } }
    }

    /// Lo que baja se pausa o se reanuda ahí mismo (con tu TV de verdad); lo demás dice dónde está.
    @ViewBuilder private func trailing(_ game: GameItem) -> some View {
        if case .downloading = game.place, catalog.live, game.downloadNote != "preparando" {
            if game.downloadStopped {
                DSIconButton(symbol: "arrow.down", label: "Reanudar", size: .regular, steady: true) { catalog.perform(.seguir, game.id) }
            } else {
                DSIconButton(symbol: "pause.fill", label: "Pausar", size: .regular, steady: true) { catalog.perform(.pausa, game.id) }
            }
        } else {
            GamePlaceGlyph(game: game)
        }
    }
}

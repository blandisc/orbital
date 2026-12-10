import OrbitalCore
import SwiftUI
import UIKit

/// Switch sin emulador (IN-A · MC-A · ES-A · AV-A, Fernando, 2–3 dic 2026): cada juego de Switch es su propia app que tu Mac
/// arma y te instala. «Bajar al iPhone» se lo pide a la Mac por la TV (`SwitchPrep`); la fila y la ficha enseñan los dos
/// tramos lado a lado, «Preparando en tu Mac» y luego «Instalando en este iPhone» (Fernando: «2 progress bars de manera
/// horizontal… para que se vean los múltiples pasos»). Si la Mac está apagada, el pedido se queda anotado y sigue solo
/// (ES-A). Al quedar, el aviso de siempre de un juego listo (AV-A); el aviso de Apple con la app cerrada lo manda la TV (NT-A).
extension GamesCatalog {
    /// Lo que tu Mac prepara y todavía no queda (o falló): va en «Bajando» de Juegos en tu iPhone.
    var preparing: [GameItem] { games.filter { $0.prep.map { $0.active || $0.step == .failed } ?? false } }
    var isPreparing: Bool { games.contains { $0.prep?.active == true } }

    /// Pone en cada juego cómo va lo suyo; un juego que pasa a «lista» con la app abierta da el aviso de juego listo (AV-A).
    func applyPreps(_ preps: [SwitchPrep]) {
        let byID = Dictionary(preps.map { ($0.id, $0) }, uniquingKeysWith: { _, last in last })
        for i in games.indices where games[i].console == .nintendoSwitch {
            let before = games[i].prep, now = byID[games[i].id]
            guard before != now else { continue }
            games[i].prep = now
            if before?.active == true, now?.step == .ready, UIApplication.shared.applicationState == .active {
                GameReady.shared.finished(.init(game: games[i].id, title: games[i].title, cover: games[i].art.cover))
            }
        }
    }

    func loadPreps(from orbital: OrbitalRemote) async {
        guard live, let preps = try? await orbital.switchPreps() else { return }
        applyPreps(preps)
    }

    /// «Bajar al iPhone» de un juego de Switch. En la muestra, recorre los pasos sola.
    func askPrep(_ id: String, orbital: OrbitalRemote) async {
        guard let game = game(id) else { return }
        guard live else { demoPrep(game); return }
        await GameAlerts.askInContext()   // NT-A: el permiso, aquí y no al abrir la app
        guard let entry = try? await orbital.askSwitchPrep(id: id) else { return }
        var all = games.compactMap(\.prep).filter { $0.id != id }
        all.append(entry)
        applyPreps(all)
    }

    /// «Cancelar» lo que tu Mac prepara: el juego vuelve a «Bajar al iPhone». En la muestra, solo se quita.
    func cancelPrep(_ id: String, orbital: OrbitalRemote) async {
        if live {
            do { try await orbital.cancelSwitchPrep(id: id) } catch { return }   // sin la TV no se quita: el pedido sigue allá
        }
        applyPreps(games.compactMap(\.prep).filter { $0.id != id })
    }

    /// La muestra: pedido, en tu Mac (bajar, convertir, compilar) e instalando, hasta quedar.
    private func demoPrep(_ game: GameItem) {
        var steps: [(String, Double?)] = [("pedido", nil)]
        for state in ["bajando", "convirtiendo", "compilando", "instalando"] {
            for quarter in 0...4 { steps.append((state, Double(quarter) / 4)) }
        }
        steps.append(("lista", nil))
        let id = game.id, title = game.title   // solo los textos cruzan a la tarea (concurrencia estricta)
        Task { @MainActor [weak self] in
            for (state, progress) in steps {
                guard let self else { return }
                var all = self.games.compactMap(\.prep).filter { $0.id != id }
                all.append(SwitchPrep(id: id, title: title, state: state, progress: progress))
                self.applyPreps(all)
                guard await Task.nap(for: DS.Games.demoDownloadStep) else { return }
            }
        }
    }

    /// `-demo-switch-prep`: un juego de cada paso, para ver las filas sin la Mac.
    func demoPreps() {
        let switchGames = games.filter { $0.console == .nintendoSwitch && $0.place != .phone }
        let states: [(String, Double?)] = [("convirtiendo", 0.4), ("instalando", 0.6), ("pedido", nil), ("error", nil)]
        applyPreps(zip(switchGames, states).map { game, s in
            SwitchPrep(id: game.id, title: game.title, state: s.0, progress: s.1,
                       detail: s.0 == "error" ? "No cupo en tu iPhone: faltan 4 GB" : nil)
        })
    }
}

extension GameItem {
    /// La línea de un juego que tu Mac prepara: en qué va y cuánto. Sin la TV, espera a la TV.
    func prepLine(reachable: Bool) -> Text? {
        guard let prep else { return nil }
        if prep.active, !reachable { return Text("Esperando a la TV · tu Mac lo baja en cuanto vuelva") }
        let n = Int((prep.step == .phone ? prep.segments.phone : prep.segments.mac) * 100)
        return switch prep.step {
        case .waitsMac: Text("Esperando a tu Mac · se prepara al prenderla")
        case .mac: Text("Preparando en tu Mac · \(n)\u{00A0}%")
        case .phone: Text("Instalando en este iPhone · \(n)\u{00A0}%")
        case .ready: Text("En este iPhone")
        case .failed: prep.detail.map { Text(verbatim: $0) } ?? Text("No se pudo preparar")
        }
    }

    /// El color de su línea: esperando, en ámbar; un problema, en rojo; en camino, el de siempre.
    var prepTone: Color {
        switch prep?.step {
        case .waitsMac?: DS.warning
        case .failed?: DS.danger
        default: DS.textMuted
        }
    }
}

/// Los dos tramos de un juego de Switch, con su línea: lo usan la fila de Juegos en tu iPhone y la ficha.
struct SwitchPrepProgress: View {
    let game: GameItem
    let reachable: Bool

    var body: some View {
        if let prep = game.prep {
            VStack(alignment: .leading, spacing: DS.Space.s1) {
                if prep.active { DSStepsProgress(fractions: [prep.segments.mac, prep.segments.phone]) }
                game.prepLine(reachable: reachable)?.recipe(.footnote, color: reachable ? game.prepTone : DS.warning)
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("switch-prep-" + game.id)
        }
    }
}

/// Lo de abajo de la ficha de un juego de Switch: «Bajar al iPhone» se lo pide a tu Mac; mientras, los dos tramos, en qué va
/// y «Cancelar el pedido» (la Mac deja de armarlo).
struct SwitchPrepActions: View {
    let game: GameItem
    @Environment(GamesCatalog.self) private var catalog
    @Environment(AppEnvironment.self) private var env

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Space.s2) {
            if let prep = game.prep, prep.active {
                SwitchPrepProgress(game: game, reachable: catalog.reachable)
                Button(role: .cancel) { Task { await catalog.cancelPrep(game.id, orbital: env.services.orbital) } } label: {
                    Text("Cancelar el pedido").frame(maxWidth: .infinity)
                }
                .dsGlassButton().dsControlSize(.large)
                .disabled(!catalog.reachable)
                .accessibilityIdentifier("switch-prep-cancel")
            } else {
                if game.prep?.step == .failed { SwitchPrepProgress(game: game, reachable: catalog.reachable) }
                Button { Task { await catalog.askPrep(game.id, orbital: env.services.orbital) } } label: {
                    Label(game.prep?.step == .failed ? "Pedirlo otra vez" : "Bajar al iPhone", systemImage: "arrow.down").frame(maxWidth: .infinity)
                }
                .dsPrimaryButton().dsControlSize(.large)
                .disabled(!catalog.reachable)
                .accessibilityIdentifier("switch-prep-ask")
                Text("Tu Mac lo arma como su propia app y te lo instala; si está apagada, sigue solo al prenderla.")
                    .recipe(.footnote, color: DS.textMuted)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

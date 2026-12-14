import OrbitalCore
import SwiftUI
import UIKit

/// Switch sin emulador (IN-A · MC-A · ES-A · AV-A, Fernando, 2–3 dic 2026): cada juego de Switch es su propia app que tu Mac
/// arma y te instala. «Bajar al iPhone» se lo pide a la Mac por la TV (`SwitchPrep`); la fila y la ficha enseñan los dos
/// tramos lado a lado, «Preparando en tu Mac» y luego «Instalando en tu iPhone» (Fernando: «2 progress bars de manera
/// horizontal… para que se vean los múltiples pasos»). Si la Mac está apagada, el pedido se queda anotado y sigue solo
/// (ES-A). Al quedar, el aviso de siempre de un juego listo (AV-A); el aviso de Apple con la app cerrada lo manda la TV (NT-A).
extension GamesCatalog {
    /// Lo que tu Mac prepara y todavía no queda (o falló): va en «Bajando» de Juegos en tu iPhone.
    var preparing: [GameItem] { games.filter { $0.prep.map { $0.active || $0.finishedBadly } ?? false } }
    var isPreparing: Bool { games.contains { $0.prep?.active == true } }

    /// Pone en cada juego cómo va lo suyo; un juego que pasa a «lista» con la app abierta da el aviso de juego listo (AV-A).
    /// A1 (14 dic 2026): lo que tu Mac dejó «lista» está en este iPhone (Jugar, «Seguir jugando», «Juegos en tu iPhone»),
    /// como lm3, mk8 y mps; volver a pedirlo lo regresa a la TV mientras se arma.
    func applyPreps(_ preps: [SwitchPrep]) {
        let byID = Dictionary(preps.map { ($0.id, $0) }, uniquingKeysWith: { _, last in last })
        // 6: solo en el iPhone (tu Mac instala en tu iPhone); en el iPad y la Mac, el juego sigue en la TV.
        let byMac = !MacPrepared.here ? [] : live ? MacPrepared.update(preps) : MacPrepared.ids.union(SwitchPrep.readyIDs(preps))   // la muestra no se guarda
        for i in games.indices where games[i].console == .nintendoSwitch {
            let before = games[i].prep, now = byID[games[i].id]
            if games[i].phoneGame?.assumedCopiedByHand != true {   // lm3, mk8 y mps ya cuentan como en el iPhone
                let here = byMac.contains(games[i].id)
                if here, games[i].place != .phone { games[i].place = .phone; games[i].downloadable = false }
                // Lo volviste a pedir: mientras tu Mac lo arma otra vez, a la TV (solo lo que estaba aquí por tu Mac).
                if !here, before?.step == .ready, games[i].place == .phone { games[i].place = .tv }
            }
            guard before != now else { continue }
            games[i].prep = now
            if before?.active == true, now?.step == .ready, UIApplication.shared.applicationState == .active {
                GameAlerts.announced.insert(games[i].id)   // AV-A: el de la TV ya no sale también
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

    /// `-demo-switch-prep`: un juego de cada paso, para ver las filas sin la Mac. Con `-demo-switch-prep listo`, los que tu
    /// Mac dejó listos (A1); `nocabe`, uno que no se puede convertir; `callada`, tu Mac sin contestar hace una hora.
    func demoPreps() {
        let switchGames = games.filter { $0.console == .nintendoSwitch && $0.place != .phone }
        let variant = Demo.value(after: "-demo-switch-prep")
        let states: [(String, Double?)] = switch variant {
        case "listo": [("lista", nil), ("lista", nil)]
        case "nocabe": [("no-convertible", nil), ("error", nil)]   // la TV de hoy y una de antes (error con motivo)
        case "callada": [("convirtiendo", 0.4), ("instalando", nil)]
        default: [("convirtiendo", 0.4), ("instalando", 0.6), ("pedido", nil), ("error", nil)]
        }
        let silent = variant == "callada" ? Date.now.addingTimeInterval(-3600) : nil
        applyPreps(zip(switchGames, states).map { game, s in
            SwitchPrep(id: game.id, title: game.title, state: s.0, progress: s.1,
                       detail: s.0 == "no-convertible" ? "Este juego usa algo que tu Mac aún no sabe convertir"
                           : s.0 == "error" ? (variant == "nocabe" ? SwitchPrep.notConvertible : "No cupo en tu iPhone: faltan 4 GB") : nil,
                       motivo: variant == "nocabe" && s.0 == "error" ? "no-convertible" : nil, changed: silent)
        })
    }
}

/// Los juegos de la TV que tu Mac dejó instalados en este iPhone (A1, 14 dic 2026). Se recuerdan aquí para que «Seguir
/// jugando» y la lista de Juegos los cuenten antes de que llegue la lista de la TV (y aunque la TV la limpie).
enum MacPrepared {
    private static let key = "games.preparedByMac", lastKey = "games.preparedByMacAt"
    /// Solo el iPhone tiene lo que tu Mac instala (6, revisión del 14 dic 2026).
    @MainActor static var here: Bool { SwitchPrep.installsHere(platform: ThisDevice.platform) }
    @MainActor static var ids: Set<String> { here ? Set(UserDefaults.standard.stringArray(forKey: key) ?? []) : [] }
    /// Cuándo te armó tu Mac el último (para saber si ya va con el certificado nuevo, `SwitchSigning`).
    static var lastBuilt: Date? {
        let t = UserDefaults.standard.double(forKey: lastKey)
        return t > 0 ? Date(timeIntervalSince1970: t) : nil
    }

    @MainActor @discardableResult
    static func update(_ preps: [SwitchPrep]) -> Set<String> {
        let before = ids, now = SwitchPrep.remember(before, preps)
        if now != before { UserDefaults.standard.set(now.sorted(), forKey: key) }
        if let last = preps.filter({ $0.step == .ready }).compactMap(\.changed).max(), last > (lastBuilt ?? .distantPast) {
            UserDefaults.standard.set(last.timeIntervalSince1970, forKey: lastKey)
        }
        return now
    }
}

extension GameItem {
    /// La línea de un juego que tu Mac prepara: en qué va y cuánto. Sin la TV, espera a la TV; con la Mac callada, lo dice.
    func prepLine(reachable: Bool) -> Text? {
        guard let prep else { return nil }
        if prep.active, !reachable { return Text("Esperando a la TV · tu Mac lo baja en cuanto vuelva") }
        if prep.macSilent() { return Text("Tu Mac no contesta · revisa que esté prendida") }
        let n = Int((prep.step == .phone ? prep.segments.phone : prep.segments.mac) * 100)
        return switch prep.step {
        case .waitsMac: Text("Esperando a tu Mac · se prepara al prenderla")   // las palabras de la TV (`switchPrepWords`)
        case .mac: Text("Preparando en tu Mac · \(n)\u{00A0}%")
        case .phone where prep.waitsPhoneSpace: Text(verbatim: prep.detail ?? "")   // «Tu iPhone no tiene espacio: …», de tu Mac
        case .phone where prep.detail != nil: Text("Esperando a tu iPhone · desbloquéalo cerca de tu Mac")
        case .phone: Text("Instalando en tu iPhone · \(n)\u{00A0}%")
        // 6: siempre «En tu iPhone» (ahí la instala tu Mac), también en el iPad y la Mac: con espacio fijo, para que no
        // tome la versión por aparato de «En tu iPhone» («En tu iPad»).
        case .ready: Text("En tu\u{00A0}iPhone")
        case .failed where prep.macGaveUp: Text("Tu Mac no contestó · revisa que esté prendida y pídelo otra vez")
        case .failed: prep.detailSentence.map { Text("No se pudo preparar · \(Text(verbatim: $0))") } ?? Text("No se pudo preparar")
        case .unconvertible: prep.detailSentence.map { Text("No se puede convertir · \(Text(verbatim: $0))") } ?? Text("No se puede convertir")
        }
    }

    /// El color de su línea: esperando (o la Mac callada), en ámbar; un problema, en rojo; en camino, el de siempre.
    var prepTone: Color {
        if prep?.macSilent() == true { return DS.warning }
        return switch prep?.step {
        case .waitsMac?: DS.warning
        case .failed?, .unconvertible?: DS.danger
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
            } else if game.prep?.unsupported == true {
                // 6b: volvería a fallar; no se ofrece pedirlo otra vez. Se juega en la TV.
                SwitchPrepProgress(game: game, reachable: catalog.reachable)
                Text("Tu Mac no puede armarlo como app de iPhone. Se juega en la TV.").recipe(.footnote, color: DS.textMuted)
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

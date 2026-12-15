import OrbitalCore
import OrbitalPartidas
import os
import SwiftUI
import UIKit

/// D3-A (Fer, 15 dic 2026): por qué un juego de Xbox (o de otra consola con app nuestra) no se puede bajar todavía: su app
/// falta, nunca se ha abierto o es de antes. Antes la ficha decía «Por ahora se juega en la TV» sin más, y un iPhone recién
/// estrenado no ofrecía «Bajar» para ningún juego de Xbox.
enum EngineSetup: Equatable {
    case missing(GameEngine), openOnce(GameEngine), outdated(GameEngine)

    var engine: GameEngine {
        switch self { case .missing(let e), .openOnce(let e), .outdated(let e): e }
    }
}

/// Lo que la ficha de un juego dice de él (`GameDetailView`): por qué va en la TV, la línea de datos y cómo corre.
extension GameItem {
    /// Por qué se juega en la TV (fase 3): sin app para su consola, va dentro de su app y se instala desde la Mac, tiene
    /// demasiados archivos o falta prepararlo en la TV.
    var whyOnTV: (symbol: String, title: Text, detail: Text?) {
        if console == .nintendoSwitch {
            return ("laptopcomputer", Text("Se arma en tu Mac como su propia app"), Text("Sin emulador: tu Mac lo prepara y te lo instala."))
        }
        if phoneGame?.engine.fromMac == true || tvProblem == "mac" {
            return ("laptopcomputer", Text("Se instala desde la Mac"), Text("Va dentro de su propia app; no se baja de la TV."))
        }
        switch tvProblem {
        case "demasiados": return ("exclamationmark.triangle", Text("Tiene demasiados archivos para bajarlo"),
                                   Text("En la TV, «Juegos en tu iPhone» dice cómo juntarlos."))
        case "preparar": return ("wrench.and.screwdriver", Text("Falta prepararlo en la TV"),
                                 Text("En la TV, «Juegos en tu iPhone» dice cómo."))
        default: return ("tv", Text("Por ahora se juega en la TV"), nil)
        }
    }

    /// Lo que le falta a la app de su consola para que este juego se pueda bajar; nil si nada (o si no es de esas apps).
    /// `-demo-engine-setup falta|abrir|vieja` lo finge en el simulador.
    @MainActor var engineSetup: EngineSetup? {
        guard place == .tv, !downloadable, console != .nintendoSwitch, let engine = phoneGame?.engine,
              PhoneGame.enginesReadingShared.contains(engine.id), !engine.opensIn else { return nil }
        if let raw = Demo.value(after: "-demo-engine-setup") {
            return raw == "falta" ? .missing(engine) : raw == "vieja" ? .outdated(engine) : .openOnce(engine)
        }
        guard !engine.readsSharedNow else { return nil }
        let installed = [engine.mailboxScheme, engine.scheme].contains { URL(string: "\($0)://").map(UIApplication.shared.canOpenURL) ?? false }
        guard installed else { return .missing(engine) }
        // Ya se abrió una vez (dejó su versión) y aun así no lee la carpeta compartida: es de antes.
        return MotorInfo.leer(motor: engine.id) == nil ? .openOnce(engine) : .outdated(engine)
    }

    /// «GameCube · 2001 · Aventura · 1.4 GB · con iCube»: lo que se sabe, en la línea de datos de siempre (`DataLine`, como
    /// la ficha de una película); si no cabe, se van primero las partes del final.
    @MainActor var dataParts: [String] {
        var parts = [String(localized: console.dataName)]
        if year > 0 { parts.append(String(year)) }
        if let genre = genres.first { parts.append(genre) }
        if gigabytes > 0 { parts.append(sizeText) }
        if let playedWith { parts.append(playedWith) }   // también antes de bajarlo: la ficha siempre dice con qué app se abre
        return parts
    }

    /// «con Delta»: la app de consola con que se juega, solo si se juega afuera. Dentro de Orbital Ultra el juego es de
    /// Orbital y no se nombra la app (Fer, 2 dic 2026: «que diga Orbital en vez de Delta»). Único lugar que lo escribe.
    @MainActor var playedWith: String? {
        // Lo que es su propia app (Switch, Mario Party) no «se juega con» otra.
        guard let phone = phoneGame, !phone.engine.fromMac, !InsideEngines.plays(phone, console: console.id) else { return nil }
        return String(localized: "con \(phone.engine.name)")   // no-es-título: el nombre de una app del iPhone
    }

    /// «Va bien», «Con fallas», con de dónde sale si es un dato real.
    var runsText: Text {
        if let runsSource { return Text("\(runsShort) (\(Text(runsSource)))") }
        return runsShort
    }

    /// Cómo corre, sin quién lo probó (en la pieza de la ficha eso va en su nombre).
    var runsShort: Text {
        switch runs { case .good: Text("Va bien"); case .issues: Text("Con fallas"); case .notYet: Text("No corre todavía") }
    }
}

/// D3-A: lo que le falta a la app de su consola, con su arreglo (abrirla una vez) o dónde se arregla (tu Mac).
struct EngineSetupNote: View {
    let setup: EngineSetup
    let console: GameConsole
    @Environment(GamesCatalog.self) private var catalog
    @Environment(AppEnvironment.self) private var env
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        let name = Text(verbatim: setup.engine.name)   // no-es-título: la app de consola, como en la pantalla de inicio
        VStack(alignment: .leading, spacing: DS.Space.s2) {
            switch setup {
            case .missing:
                GameStatusLine(symbol: "exclamationmark.circle", text: Text("Falta \(name) en tu iPhone"))
                Text("Se instala desde tu Mac, con el iPhone cerca. Mientras, se juega en la TV.").recipe(.footnote, color: DS.textMuted)
            case .outdated:
                GameStatusLine(symbol: "arrow.triangle.2.circlepath", text: Text("\(name) es de antes"))
                Text("Se actualiza desde tu Mac, con el iPhone cerca. Mientras, se juega en la TV.").recipe(.footnote, color: DS.textMuted)
            case .openOnce(let engine):
                GameStatusLine(symbol: "hand.tap", text: Text("Abre \(name) una vez"))
                Text("Así Orbital sabe que ya está y puedes bajar tus juegos de \(Text(console.name)).").recipe(.footnote, color: DS.textMuted)
                Button { Self.openOnce(engine) } label: {
                    Label { Text("Abrir \(name)") } icon: { Image(systemName: "arrow.up.forward.app") }.frame(maxWidth: .infinity)
                }
                .dsPrimaryButton().dsControlSize(.large)
                .accessibilityIdentifier("game-engine-open-once")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("game-engine-setup")
        // Volviste de abrir su app por primera vez: ahora Orbital sabe que está y la ficha ofrece «Bajar».
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active, catalog.live else { return }
            EngineVersions.refresh()
            Task { await catalog.load(from: env.services.orbital) }
        }
    }

    /// Con buzón, la app se presenta y regresa sola (`OrdenDeJuego.presentarse`); una de antes solo abre.
    @MainActor static func openOnce(_ engine: GameEngine) {
        #if DEBUG
        guard !Demo.isOn else { return }
        #endif
        if let mailbox = URL(string: "\(engine.mailboxScheme)://jugar"), UIApplication.shared.canOpenURL(mailbox) {
            do {
                try Buzon.ordenar(.presentarse, motor: engine.id)
                UIApplication.shared.open(mailbox)
                return
            } catch {
                Logger(subsystem: "mx.iracheta.orbital", category: "juegos").error("no se pudo dejar «presentarse» en el buzón: \(error.localizedDescription, privacy: .public)")
            }
        }
        if let url = URL(string: "\(engine.scheme)://") { UIApplication.shared.open(url) }
    }
}

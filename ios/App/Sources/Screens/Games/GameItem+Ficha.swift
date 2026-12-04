import OrbitalCore
import SwiftUI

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

import SwiftUI
import OrbitalCore
import OrbitalPartidas
import OrbitalModels

/// Lo que puede salir mal al bajar un juego (P7: la TV no responde, no cabe) o al abrirlo (P26: sin la wifi de casa, o se
/// está jugando en la TV).
enum GameProblem: String, Identifiable {
    case tvDown = "tvdown", noSpace = "nospace", offline, tvPlaying = "tvplaying"
    /// Fase 4: estás con datos al tocar «Bajar». Por omisión espera la wifi; con datos, solo si lo eliges.
    case cellular
    var id: String { rawValue }
}

struct GameProblemPrompt: View {
    let problem: GameProblem
    let game: GameItem
    /// Los GB libres de verdad (`GamesCatalog.freeGigabytes`); antes valía 61 si nadie lo pasaba.
    let free: Int
    /// Lo que hace el botón principal (fase 3): reintentar, ver qué quitar o jugar aquí. «Ahora no» siempre regresa a la ficha.
    var act: () -> Void = {}
    /// Una segunda salida, si el problema la tiene (con datos: «Bajar con datos»).
    var other: (() -> Void)?
    let close: () -> Void

    var body: some View {
        DSSheet(title: title) {
            message.recipe(.body, color: DS.textMuted)
            Button(action: act) { Text(action).frame(maxWidth: .infinity) }.dsPrimaryButton().dsControlSize(.large)
            if let other, problem == .cellular {
                Button(action: other) { Text("Bajar con datos").frame(maxWidth: .infinity) }.dsSecondaryButton().dsControlSize(.large)
            }
            Button(action: close) { Text("Ahora no").frame(maxWidth: .infinity) }.dsSecondaryButton().dsControlSize(.large)
        }
        .dsSheetContent()
        .fittedSheet()
    }

    private var title: Text {
        switch problem {
        case .tvDown: Text("La TV no responde")
        case .noSpace: Text("No cabe")
        case .offline: Text("Estás fuera de casa")
        case .tvPlaying: Text("Se está jugando en la TV")
        case .cellular: Text("Estás con datos")
        }
    }
    private var message: Text {
        switch problem {
        case .tvDown: Text("Lo que ya bajó se queda. Prende Orbital en la TV y sigue donde iba.")
        case .noSpace: Text("\(game.title) necesita \(Int(game.neededGigabytes.rounded(.up))) GB y tienes \(Int(free)) libres. Quita juegos que ya no juegas; tus partidas se quedan en la TV.")
        case .offline: Text("Juegas con tu última partida de este iPhone. Si avanzaste en la TV desde entonces, eso no está aquí todavía.")
        case .tvPlaying: Text("Alguien juega \(game.title) en la TV. Si sigues aquí, al final te preguntamos con cuál partida te quedas.")
        case .cellular: Text("\(game.title) pesa \(game.sizeText). Con wifi empieza solo en cuanto te conectes; con datos empieza ya y lo descuenta de tu plan.")
        }
    }
    private var action: LocalizedStringKey {
        switch problem {
        case .tvDown: "Reintentar"
        case .noSpace: "Ver qué quitar"
        case .offline, .tvPlaying: "Jugar aquí"
        case .cellular: "Bajar con wifi"
        }
    }
}

/// Lo que se avisa al volver de un juego (P23) y cómo va tu avance, con el aviso de la app (AV-A, Fernando, 3 dic 2026: antes
/// eran cápsulas propias de la ficha). Lo logrado va en verde con su palomita; lo que espera, neutral; lo que te necesita, ámbar.
enum GameNotice {
    static func exit(_ exit: GameExit) -> (text: String, tone: NoticeTone)? {
        switch exit {
        case .saved(.synced): ("Tu partida ya está en la TV", .success)
        case .saved(.pending): ("Tu partida se manda al llegar a casa", .info)
        case .saved(.failed): ("No se pudo mandar tu partida; sigue aquí", .warn)
        case .saved(.notShared): ("Guardado en este iPhone", .success)
        case .saved(.choose): ("Jugaste aquí y en la TV: elige en Partidas", .warn)
        case .saved(.fromTV): ("Al abrir el juego llega la de la TV", .info)
        case .saved(.notYet): ("Guardado en este iPhone; se junta con la TV después", .info)
        // VE-A (7 dic 2026): sin su archivo no se dice «Guardado»; el emulador solo guarda lo que el juego guardó.
        case .saved(.nothingSaved): ("Este juego no ha guardado; hazlo desde su menú", .warn)
        case .crashed, .handedOff: nil   // se cerró: su hoja; te fuiste a jugar: al volver habla `news`
        }
    }

    /// UJ-5 (3 dic 2026): al volver de la app de la consola, cuánto jugaste, debajo de cómo va tu avance. Menos de un
    /// minuto no se dice (fue entrar y salir).
    static func played(_ seconds: TimeInterval, language: String) -> String? {
        let minutes = Int(seconds / 60)
        guard minutes >= 1 else { return nil }
        if minutes < 60 { return String(format: Strings.tr("Jugaste %lld min", language: language), minutes) }
        return String(format: Strings.tr("Jugaste %lld h %lld min", language: language), minutes / 60, minutes % 60)
    }

    /// Lo que dejó dicho la app de consola al terminar (`SalidaDeJuego`, revisión del 15 dic 2026) manda sobre lo que se
    /// suponía: antes «Tu avance va a la TV» salía aunque el juego se hubiera cerrado de golpe o siguiera abierto allá.
    static func exitState(_ como: SalidaDeJuego.Como) -> (text: String, detail: String?, tone: NoticeTone)? {
        switch como {
        case .jugando: ("Tu avance todavía no va a la TV", "Termina el juego allá para mandarlo", .info)
        case .sucia: ("Tu avance no se mandó a la TV", "El juego se cerró de golpe: al abrirlo otra vez eliges cuál partida se queda", .warn)
        case .pendiente: ("Tu avance se manda la próxima vez que abras el juego", nil, .info)
        case .mandada: ("Tu avance ya está en la TV", nil, .success)
        case .mandando: nil
        }
    }

    static func news(_ news: GameSaveNews) -> (text: String, tone: NoticeTone)? {
        switch news {
        case .reachedTV: ("Tu avance ya está en la TV", .success)
        case .uploading: ("Tu avance va a la TV", .info)
        case .waiting: ("Tu avance va a la TV en cuanto la alcance", .info)
        case .agreed, .unknown: nil
        }
    }
}

/// Si el juego se cierra solo (P24): tu partida está a salvo hasta el último guardado y se puede volver a abrir.
struct GameCrashPrompt: View {
    let game: GameItem
    let done: (_ again: Bool) -> Void

    var body: some View {
        DSSheet(title: Text("\(game.title) se cerró")) {
            Text("Tu partida está a salvo hasta tu último guardado. Si vuelve a pasar, revisa «Qué se sabe» en la ficha.")
                .recipe(.body, color: DS.textMuted)
            Button { done(true) } label: { Text("Volver a abrir").frame(maxWidth: .infinity) }.dsPrimaryButton().dsControlSize(.large)
            Button { done(false) } label: { Text("Ahora no").frame(maxWidth: .infinity) }.dsSecondaryButton().dsControlSize(.large)
        }
        .dsSheetContent()
        .fittedSheet()
    }
}

/// La primera vez que juegas en el iPhone (P10): tres cosas y listo. No se vuelve a mostrar.
struct GameFirstTimeGuide: View {
    let done: () -> Void

    var body: some View {
        DSSheet(title: Text("Antes de tu primer juego")) {
            VStack(alignment: .leading, spacing: DS.Space.s4) {
                point("arrow.left.arrow.right", "Tu partida viaja sola", "Al abrir trae la de la TV; al salir la manda de regreso.")
                point("gamecontroller", "Con tu mando o en la pantalla", "Si conectas un mando, los botones en pantalla se esconden.")
                point("wifi", "Fuera de casa también", "Juegas igual; tu partida se manda cuando vuelvas a la wifi de casa.")
            }
            Button(action: done) { Text("Entendido").frame(maxWidth: .infinity) }.dsPrimaryButton().dsControlSize(.large)
        }
        .dsSheetContent()
        .fittedSheet()
    }

    private func point(_ symbol: String, _ title: LocalizedStringKey, _ text: LocalizedStringKey) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: DS.Space.s4) {
            Image(systemName: symbol).font(DS.TextRecipe.label.font).foregroundStyle(DS.primary).frame(width: DS.Space.s6)
            VStack(alignment: .leading, spacing: DS.Space.s1) {
                Text(title).recipe(.labelLarge)
                Text(text).recipe(.secondary, color: DS.textMuted)
            }
        }
    }
}

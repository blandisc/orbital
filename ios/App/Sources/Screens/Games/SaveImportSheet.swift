import OrbitalCore
import SwiftUI

/// La hoja de una partida que llegó de otra app (`SaveImport`): si no se sabe de qué juego es, «¿De qué juego es?» con tus
/// juegos de adentro; si se sabe, la confirmación (el archivo, su fecha y que la de antes se guarda como anterior).
struct SaveImportSheet: View {
    @Environment(AppEnvironment.self) private var env
    @Bindable var model: SaveImport

    var body: some View {
        if let arriving = model.incoming {
            ScrollView {
                if let game = arriving.game { confirm(arriving, game) } else { choose(arriving) }
            }
            .fittedScrollSheet()
        }
    }

    private func choose(_ arriving: SaveImport.Incoming) -> some View {
        DSSheet(title: Text("¿De qué juego es?"), subtitle: Text(verbatim: arriving.name)) {   // no-es-título: el nombre del archivo
            VStack(spacing: DS.Space.s1) {
                ForEach(arriving.choices) { game in
                    DSRow(title: Text(verbatim: game.title), detail: Text(game.console.dataName), symbol: "gamecontroller",
                          accessory: .chevron) { model.pick(game) }
                }
            }
            Button { model.incoming = nil } label: { Text("Ahora no").frame(maxWidth: .infinity) }.dsSecondaryButton().dsControlSize(.large)
        }
        .dsSheetContent()
    }

    private func confirm(_ arriving: SaveImport.Incoming, _ game: GameItem) -> some View {
        DSSheet(title: Text("¿Usar esta partida?"), subtitle: Text(verbatim: game.title)) {
            DSRowLabel(title: Text(verbatim: arriving.name), detail: arriving.date.map { Text(verbatim: stamp($0)) }, symbol: "doc")   // no-es-título: el archivo
            if let problem = arriving.problem {
                GameStatusLine(symbol: "exclamationmark.circle", text: Text(problem))
            } else {
                GameStatusLine(symbol: "clock.arrow.circlepath", text: Text("La que tienes se guarda como anterior: la regresas en Partidas"))
                GameStatusLine(symbol: "tv", text: Text("Sube a la TV para que allá también sea la más reciente"))
                Button { Task { await model.confirm(env: env) } } label: { Text("Usar esta partida").frame(maxWidth: .infinity) }
                    .dsPrimaryButton().dsControlSize(.large).disabled(model.working)
            }
            Button { model.incoming = nil } label: { Text("Conservar la que tienes").frame(maxWidth: .infinity) }.dsSecondaryButton().dsControlSize(.large)
        }
        .dsSheetContent()
    }

    private func stamp(_ date: Date) -> String {
        let language = env.services.appSettings.uiLanguage
        return "\(Strings.date(date, .dayMonthShort, language: language)) \(Strings.date(date, .time, language: language))"
    }
}

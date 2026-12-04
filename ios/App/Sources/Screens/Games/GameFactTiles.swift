import OrbitalCore
import SwiftUI

/// JF-A (Fernando, 1 dic 2026: «vamos con tus recomendaciones»; Canvas https://claude.ai/artifact/3AT54TQeaSUSzAgvzed2gS): lo
/// que se sabe de un juego en piezas con ícono que se leen de un vistazo (jugadores, género, estudio, tamaño, dónde se juega,
/// cómo corre, año y tu partida), como el hub de un juego en una consola. Lo que la TV no sabe es una pieza menos: no hay huecos.
struct GameFactTiles: View {
    let game: GameItem
    /// A todo lo ancho (de pie): en el Duo abierto, las piezas se parten en el pliegue. Acostado van en un solo lado: sin partir.
    var spansFold = true

    struct Fact: Identifiable {
        let id: String
        let symbol: String
        let tint: Color
        let value: Text
        let label: Text
    }

    var body: some View {
        let facts = Self.facts(game)
        if !facts.isEmpty {
            LazyVGrid(columns: (spansFold ? DS.Fold.columns(minimum: DS.Games.factMin, spacing: DS.Space.s2, alignment: .topLeading) : nil)
                          ?? [GridItem(.adaptive(minimum: DS.Games.factMin), spacing: DS.Space.s2, alignment: .topLeading)],
                      alignment: .leading, spacing: DS.Space.s2) {
                ForEach(facts) { fact in
                    HStack(alignment: .center, spacing: DS.Space.s2) {
                        DSIconTile(symbol: fact.symbol, tint: fact.tint, side: DS.Games.factIcon)
                        VStack(alignment: .leading, spacing: 0) {
                            // Todas las piezas miden lo mismo y sin aire muerto: el dato y su nombre van en un renglón cada uno y
                            // se achican un poco antes de cortarse (Fernando, 3 dic 2026: las piezas tenían «un espacio muerto y
                            // blanco» por apartar dos renglones, y «Dónde se juega» se cortaba). Lo largo de «Cómo corre» (quién
                            // lo probó) va en el nombre de la pieza, no en el dato.
                            fact.value.recipe(.labelLarge, color: DS.text).lineLimit(1).minimumScaleFactor(DS.Games.factShrink)
                            fact.label.recipe(.caption, color: DS.textMuted).lineLimit(1).minimumScaleFactor(DS.Games.factShrink)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(DS.Space.s2)
                    .frame(maxWidth: .infinity, minHeight: DS.Size.touchTarget, alignment: .leading)
                    .background(DS.surface, in: .rect(cornerRadius: DS.Radius.md, style: .continuous))
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text("\(fact.label): \(fact.value)"))
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("game-fact-tiles")
        }
    }

    /// Solo lo que se sabe, en el orden del Canvas.
    static func facts(_ game: GameItem) -> [Fact] {
        var facts: [Fact] = []
        if let players = game.players {
            facts.append(Fact(id: "players", symbol: "person.2.fill", tint: DS.ListTint.series, value: Text(verbatim: players), label: Text("Jugadores")))
        }
        if let genre = game.genres.first {
            facts.append(Fact(id: "genre", symbol: "theatermasks.fill", tint: DS.ListTint.spark, value: Text(verbatim: genre), label: Text("Género")))
        }
        if let developer = game.developer {
            facts.append(Fact(id: "developer", symbol: "building.2.fill", tint: DS.ListTint.library, value: Text(verbatim: developer), label: Text("Estudio")))
        }
        if game.gigabytes > 0 {
            facts.append(Fact(id: "size", symbol: "internaldrive.fill", tint: DS.ListTint.addon, value: Text(verbatim: game.sizeText), label: Text("Tamaño")))
        }
        facts.append(Fact(id: "where", symbol: game.place == .phone ? "iphone" : "tv", tint: DS.ListTint.calendar,
                          value: game.place == .phone ? Text("En tu iPhone") : Text("En la TV"), label: Text("Dónde se juega")))
        if game.playable {
            facts.append(Fact(id: "runs", symbol: game.runs == .good ? "checkmark.seal.fill" : "exclamationmark.triangle.fill",
                              tint: game.runs == .good ? DS.ListTint.list : DS.ListTint.flame, value: game.runsShort,
                              label: game.runsSource.map { Text($0) } ?? Text("Cómo corre")))
        }
        if game.year > 0 {
            facts.append(Fact(id: "year", symbol: "calendar", tint: DS.ListTint.trend, value: Text(verbatim: String(game.year)), label: Text("Salió")))
        }
        if game.minutesPlayed > 0 {
            facts.append(Fact(id: "played", symbol: "gamecontroller.fill", tint: DS.ListTint.watching,
                              value: game.place == .phone ? game.playedText : Text("\(game.playedText) en la TV"), label: Text("Tu partida")))
        }
        return facts
    }
}

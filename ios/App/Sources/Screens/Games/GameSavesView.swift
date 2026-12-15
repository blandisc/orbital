import OrbitalCore
import OrbitalPartidas
import SwiftUI
import UniformTypeIdentifiers

/// Las partidas de un juego (P27), de verdad desde la fase 6 (1 dic 2026, PJ1-A cumplido). JP-1A (Fer, 15 dic 2026): arriba y
/// en grande la que usas ahora (la foto que tomó su app al salir o, sin ella, el arte del juego, con un solo «hace» y cómo va
/// con la TV); debajo, las anteriores que guarda la TV (las últimas 10, E4-A) con de dónde vino cada una, a las que se puede
/// regresar (P29), y traer una de otra app. Los guardados rápidos de cada app no salen: viven dentro de ella y Orbital no los
/// ve. En el Duo abierto, la de ahora a la izquierda y las anteriores a la derecha (nada cruza el pliegue).
struct GameSavesView: View {
    /// Las partidas son reales: la pantalla existe para todos los juegos que juntan partida con la TV.
    static let ready = true
    let id: String
    @Environment(GamesCatalog.self) private var catalog
    @Environment(AppEnvironment.self) private var env
    @State private var saves: GameSaves?
    @State private var restoring: TVPartida.Anterior?
    @State private var choosing = false
    @State private var importing = false

    var body: some View {
        if let game = catalog.game(id), let partida = game.phoneGame?.partida, let engine = game.phoneGame?.engine {
            ScrollView {
                if let saves {
                    DSSheet(title: Text("Partidas"), subtitle: Text(verbatim: game.title), spacing: DS.Layout.betweenSections) {
                        if WindowMetrics.roomy {
                            HStack(alignment: .top, spacing: DS.Space.s6) { now(saves, game); earlier(saves, game) }
                        } else {
                            now(saves, game)
                            earlier(saves, game)
                        }
                    }
                    .dsSheetContent()
                } else {
                    DSSheet(title: Text("Partidas"), subtitle: Text(verbatim: game.title)) { DSInlineProgress(text: Text("Trayendo tus partidas…")) }
                        .dsSheetContent()
                }
            }
            .fittedScrollSheet()
            .appSheet(item: $restoring) { anterior in
                if let saves { GameRestorePrompt(game: game, anterior: anterior, saves: saves) { restoring = nil } }
            }
            .appSheet(isPresented: $choosing) {
                if let saves { GameConflictChoice(game: game, saves: saves) { cual in if let cual { saves.choose(cual) }; choosing = false } }
            }
            .fileImporter(isPresented: $importing, allowedContentTypes: [UTType(importedAs: "mx.iracheta.orbital.partida"), .data]) { result in
                if case .success(let url) = result { SaveImport.shared.receive(url, for: game, env: env) }
            }
            .appSheet(item: SaveImport.shared.binding(fromSaves: true)) { _ in SaveImportView(model: SaveImport.shared).environment(env) }
            .onChange(of: SaveImport.shared.puestas) { Task { await saves?.load() } }   // la que pusiste, y la anterior
            .task(id: partida) {
                let model = saves ?? GameSaves(partida: partida, motor: engine.id, juego: game.phoneGame?.id)
                saves = model
                await model.load()
                if Demo.has("-demo-game-conflict"), model.mustChoose { choosing = true }
                if Demo.has("-demo-game-restore") { restoring = model.tv?.anteriores.first }
            }
        }
    }

    /// La de ahora: su foto (o el arte del juego, del mismo tamaño), «La que usas ahora», cómo va y, si hay que elegir, el botón.
    private func now(_ saves: GameSaves, _ game: GameItem) -> some View {
        let state: GameItem.Save = saves.tvLacksIt ? .notYet : saves.line
        let played = state == .fromTV ? saves.tvDate : saves.phoneDate ?? saves.tvDate
        return VStack(alignment: .leading, spacing: DS.Layout.titleToContent) {
            GameSavePhoto(url: saves.photoIsCurrent ? saves.fotoURL : nil, game: game)
            VStack(alignment: .leading, spacing: DS.Space.s1) {
                Text("La que usas ahora").recipe(.cardTitle)
                GameSaveStatus(save: state, played: played, tvLacksIt: saves.tvLacksIt)
                if saves.photoIsCurrent, let when = saves.phoneDate {
                    Text("En este iPhone · \(saveStamp(when, env))").recipe(.footnote, color: DS.textMuted)
                } else if state != .fromTV, game.place == .phone {
                    Text("La foto llega la próxima vez que salgas del juego en tu iPhone.").recipe(.footnote, color: DS.textMuted)
                }
            }
            if saves.line == .choose, !saves.mustChoose {
                Text("Al abrir el juego, su app te pregunta con cuál sigues.").recipe(.footnote, color: DS.textMuted)
            } else if saves.mustChoose {
                Button { choosing = true } label: { Text("Elegir con cuál sigues").frame(maxWidth: .infinity) }
                    .dsPrimaryButton().dsControlSize(.large)
            } else if let chosen = saves.chosen {
                Text(chosen == .tv ? "Elegiste la de la TV: se pone al abrir el juego." : "Elegiste la de tu iPhone: va a la TV al abrir el juego.")
                    .recipe(.footnote, color: DS.textMuted)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Las anteriores de la TV y, al final, traer una de otra app.
    private func earlier(_ saves: GameSaves, _ game: GameItem) -> some View {
        VStack(alignment: .leading, spacing: DS.Layout.titleToContent) {
            if !saves.tvLacksIt { onTV(saves) }
            if SaveImport.target(game) != nil { fromOtherApp }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Traer una partida de otra app (Delta de la App Store la exporta a Archivos): un renglón con el cómo debajo. Solo en los
    /// juegos de adentro (SaveImport, 14 dic 2026).
    private var fromOtherApp: some View {
        DSRow(title: Text("Traer de otra app"), detail: Text("En Delta: mantén presionado el juego › Exportar archivo de guardado › Archivos"),
              symbol: "folder", accessory: .chevron) { importing = true }
    }

    /// De dónde vino cada anterior (PH-A, TV con `saves_honest`), solo con lo que la TV sabe: una de antes del 14 dic no lo
    /// dice y queda «Anterior». Lo traído de Delta llega a la TV como del iPhone.
    static func origin(_ anterior: TVPartida.Anterior) -> (text: LocalizedStringResource, symbol: String) {
        switch anterior.origin {
        case "tv": ("Jugada en la TV", "tv")
        case "iphone": ("Llegó de tu iPhone", "iphone")
        case "restore": ("La regresaste", "clock.arrow.circlepath")
        default: ("Anterior", "clock.arrow.circlepath")
        }
    }

    /// Las anteriores de la TV: cada una se puede volver a poner.
    private func onTV(_ saves: GameSaves) -> some View {
        VStack(alignment: .leading, spacing: DS.Layout.titleToContent) {
            DSSectionHead(title: Text("Anteriores en la TV"))
            if saves.loading {
                DSInlineProgress(text: Text("Preguntándole a la TV…"))
            } else if saves.tv == nil {
                VStack(alignment: .leading, spacing: DS.Space.s1) {
                    GameStatusLine(symbol: DS.Symbol.saveNotShared, text: Text("La TV no responde"))
                    Text("Tus anteriores se ven con la TV prendida. La de aquí está a salvo.").recipe(.footnote, color: DS.textMuted)
                }
            } else if let tv = saves.tv {
                VStack(spacing: DS.Space.s1) {
                    ForEach(tv.anteriores) { anterior in
                        // PH-A: la fecha de su contenido (`updated`), no la de cuando la TV la guardó; una TV de antes, `saved`.
                        let from = Self.origin(anterior)
                        DSRow(title: Text(verbatim: saveStamp(Date(timeIntervalSince1970: anterior.updated ?? anterior.saved), env)),
                              detail: Text(from.text), symbol: from.symbol, accessory: .chevron) { restoring = anterior }
                    }
                }
                if tv.orphans?.isEmpty == false {
                    // PH-A: otra partida del mismo juego junto a la suya con otro nombre (Kirby: una de octubre sin región).
                    GameStatusLine(symbol: "doc.on.doc", text: Text("Hay otra partida de este juego en la TV con otro nombre"))
                }
                if tv.history == nil {
                    Text("Para ver las anteriores, pon la versión nueva de Orbital en la TV.").recipe(.footnote, color: DS.textMuted)
                } else if tv.anteriores.isEmpty {
                    Text("Todavía no hay anteriores: la TV guarda una cada vez que la cambia.").recipe(.footnote, color: DS.textMuted)
                } else {
                    // Va con las anteriores, no como sección suelta: tenía el aire de una sección y dejaba un hueco (Duo,
                    // 14 dic 2026), y sin anteriores repetía lo de arriba.
                    Text("La TV guarda las últimas 10. Regresar a una no borra las demás.").recipe(.footnote, color: DS.textMuted)
                }
            }
            if let problem = saves.problem { GameStatusLine(symbol: "exclamationmark.circle", text: Text(problem)) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}


/// Día y hora de una partida, en el idioma de la app (no el del teléfono): «30 nov 22:29».
@MainActor func saveStamp(_ date: Date, _ env: AppEnvironment) -> String {
    let language = env.services.appSettings.uiLanguage
    return "\(Strings.date(date, .dayMonthShort, language: language)) \(Strings.date(date, .time, language: language))"
}

/// La foto de dónde te quedaste (la tomó la app de consola al salir), con el ancho de la pantalla y esquinas de tarjeta. Sin
/// foto, el arte del juego en la misma caja (JP-1A: en «¿Con cuál sigues?» las dos miden igual).
struct GameSavePhoto: View {
    let url: URL?
    let game: GameItem
    /// R3: se lee por detrás y reducida; antes se leía del disco cada vez que se pintaba.
    @State private var image: UIImage?

    var body: some View {
        Group {
            if let image {
                Image(uiImage: image).resizable().aspectRatio(contentMode: .fill)
            } else {
                GameArt(title: game.title, url: url == nil ? game.art.hero ?? game.art.cover : nil, showsTitle: false,
                        whole: url == nil && game.art.hero == nil)
            }
        }
        .task(id: url) { image = if let url { await ImagePipeline.thumbnail(file: url, maxPixel: DS.Games.savePhotoPixels) } else { nil } }
        .aspectRatio(DS.Games.tvAspect, contentMode: .fit)
        .frame(maxWidth: .infinity)
        .clipShape(RoundedRectangle(cornerRadius: DSCardLevel.row.radius, style: .continuous))
        .accessibilityLabel(url == nil ? Text(verbatim: game.title) : Text("Dónde te quedaste en \(game.title)"))
    }
}

/// Regresar la TV a una anterior (P29): la de ahora no se pierde, queda en la lista. La app de consola la trae al abrir.
private struct GameRestorePrompt: View {
    @Environment(AppEnvironment.self) private var env
    let game: GameItem
    let anterior: TVPartida.Anterior
    let saves: GameSaves
    let close: () -> Void
    @State private var working = false

    var body: some View {
        DSSheet(title: Text("¿Regresar a esta partida?"),
                subtitle: Text(verbatim: saveStamp(Date(timeIntervalSince1970: anterior.updated ?? anterior.saved), env))) {
            Text("La de ahora no se pierde: queda en la lista. Tu iPhone la trae la próxima vez que juegues.").recipe(.body, color: DS.textMuted)
            Button {
                working = true
                Task { _ = await saves.restore(anterior); working = false; close() }
            } label: { Text("Regresar a esta").frame(maxWidth: .infinity) }
                .dsPrimaryButton().dsControlSize(.large).disabled(working)
            Button(action: close) { Text("Ahora no").frame(maxWidth: .infinity) }.dsSecondaryButton().dsControlSize(.large)
        }
        .dsSheetContent()
        .fittedSheet()
    }
}

/// Cuando el iPhone y la TV avanzaron por separado (P28, S2-A, fase 6). JP-1A (Fer, 15 dic 2026): primero que la otra no se
/// borra; luego las dos a la par, del mismo tamaño (la foto del iPhone y el arte del juego), cada una con un botón que dice qué
/// pasa. La más nueva lo dice en su renglón y lleva el botón claro; si nunca estuvieron juntas, ninguna se sugiere. La del
/// iPhone que no eliges queda guardada aparte en el iPhone; la de la TV, en sus anteriores. En el Duo abierto, una en cada
/// mitad. VoiceOver lee cada tarjeta como un solo botón con el nombre de su lugar.
struct GameConflictChoice: View {
    @Environment(AppEnvironment.self) private var env
    @Environment(\.dynamicTypeSize) private var typeSize
    let game: GameItem
    let saves: GameSaves
    let choose: (Eleccion.Cual?) -> Void

    var body: some View {
        ScrollView {
            DSSheet(title: Text("¿Con cuál sigues?"), subtitle: Text("Jugaste aquí y en la TV")) {
                GameStatusLine(symbol: DS.Symbol.keptApart, text: Text("La otra no se borra: queda guardada aparte."))
                if WindowMetrics.roomy {
                    HStack(alignment: .top, spacing: DS.Space.s6) { phoneOption; tvOption }
                        .fixedSize(horizontal: false, vertical: true)   // las dos miden lo mismo
                } else {
                    phoneOption
                    tvOption
                }
            }
            .dsSheetContent()
        }
        .fittedScrollSheet()
    }

    private var phoneOption: some View {
        option(.aqui, symbol: "iphone", place: Text("En este iPhone"), when: saves.phoneDate, photo: saves.photoIsCurrent ? saves.fotoURL : nil,
               action: Text("Seguir con la del iPhone"))
    }
    private var tvOption: some View {
        option(.tv, symbol: "tv", place: Text("En la TV"), when: saves.tvDate, photo: nil, action: Text("Seguir con la de la TV"))
    }

    /// La más nueva va marcada: es la que sugerimos. Si nunca estuvieron juntas (la primera vez en el iPhone), no se sugiere
    /// ninguna: la del iPhone puede ser una partida recién empezada y la de la TV todo tu avance.
    private var newest: Eleccion.Cual? {
        guard !(saves.estado?.acordada.isEmpty ?? true) else { return nil }
        return (saves.phoneDate ?? .distantPast) >= (saves.tvDate ?? .distantPast) ? .aqui : .tv
    }

    /// «Jugada hace 2 h · 15 dic 19:40 · la más nueva»: un solo «hace».
    private func when(_ date: Date?, newest: Bool) -> Text? {
        guard let date else { return newest ? Text("La más nueva") : nil }
        let ago = Text(date, format: .relative(presentation: .named, unitsStyle: .abbreviated))
        let stamp = Text(verbatim: saveStamp(date, env))
        return newest ? Text("Jugada \(ago) · \(stamp) · la más nueva") : Text("Jugada \(ago) · \(stamp)")
    }

    /// Lo que lee VoiceOver, con las palabras enteras: «Seguir con la del iPhone. Jugada hace 2 horas, la más nueva».
    private func spoken(_ action: Text, _ date: Date?, newest: Bool) -> Text {
        guard let date else { return newest ? Text("\(action). La más nueva") : action }
        let ago = Text(date, format: .relative(presentation: .named, unitsStyle: .wide))
        return newest ? Text("\(action). Jugada \(ago), la más nueva") : Text("\(action). Jugada \(ago)")
    }

    private func option(_ cual: Eleccion.Cual, symbol: String, place: Text, when date: Date?, photo: URL?, action: Text) -> some View {
        let suggested = cual == newest
        let detail = when(date, newest: suggested)
        let words = VStack(alignment: .leading, spacing: DS.Space.s1) {
            Label { place.recipe(.cardTitle) } icon: { Image(systemName: symbol).foregroundStyle(DS.textMuted) }
            if let detail { detail.recipe(.secondary, color: DS.textMuted).fixedSize(horizontal: false, vertical: true) }   // entero, nunca «…»
        }
        return VStack(alignment: .leading, spacing: DS.Space.s2) {
            // Una sobre otra en el iPhone, la foto a la izquierda de su nombre: así las dos se ven sin deslizar (con la foto
            // a todo lo ancho la de la TV quedaba abajo, fuera de la hoja). Lado a lado (Duo abierto) o con letra grande, arriba.
            if WindowMetrics.roomy || typeSize.isAccessibilitySize {
                GameSavePhoto(url: photo, game: game)
                words
            } else {
                HStack(alignment: .top, spacing: DS.Space.s4) {
                    GameSavePhoto(url: photo, game: game).frame(width: DS.Games.choicePhotoWidth)
                    words.frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            Spacer(minLength: 0)
            let button = Button { choose(cual) } label: { action.frame(maxWidth: .infinity) }.dsControlSize(.large)
            if suggested { button.dsPrimaryButton() } else { button.dsSecondaryButton() }
        }
        .padding(DS.Space.s2)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .dsCard(.row)
        // Un solo botón para VoiceOver: «Seguir con la del iPhone. Jugada hace 2 horas, la más nueva».
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken(action, date, newest: suggested))
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { choose(cual) }
        .accessibilityIdentifier(cual == .aqui ? "save-choice-phone" : "save-choice-tv")
    }
}

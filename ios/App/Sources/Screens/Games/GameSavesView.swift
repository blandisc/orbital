import OrbitalCore
import OrbitalPartidas
import SwiftUI
import UniformTypeIdentifiers

/// Las partidas de un juego (P27), de verdad desde la fase 6 (1 dic 2026, PJ1-A cumplido): dónde te quedaste (la foto que
/// tomó su app al salir), si está junta con la TV o hay que elegir, y las anteriores que guarda la TV (las últimas 10, E4-A),
/// a las que se puede regresar (P29). Los guardados rápidos de cada app no salen: viven dentro de ella y Orbital no los ve.
/// En el Duo abierto, la foto y la lista lado a lado.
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
                        VStack(alignment: .leading, spacing: DS.Layout.titleToContent) {   // el estado y su nota, juntos
                            GameSaveLine(save: saves.line)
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
                        if WindowMetrics.roomy {
                            HStack(alignment: .top, spacing: DS.Space.s6) { whereYouLeft(saves, game); onTV(saves) }
                        } else {
                            whereYouLeft(saves, game)
                            onTV(saves)
                        }
                        if SaveImport.target(game) != nil { fromOtherApp }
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
            .appSheet(item: SaveImport.shared.binding(fromSaves: true)) { _ in SaveImportSheet(model: SaveImport.shared).environment(env) }
            .onChange(of: SaveImport.shared.puestas) { Task { await saves?.load() } }   // la que pusiste, y la anterior
            .task(id: partida) {
                let model = saves ?? GameSaves(partida: partida, motor: engine.id, juego: game.phoneGame?.id)
                saves = model
                await model.load()
                if Demo.has("-demo-game-conflict"), model.mustChoose { choosing = true }
                if Demo.has("-demo-game-restore") { restoring = model.tv?.history?.first }
            }
        }
    }

    /// Traer una partida de otra app (Delta de la App Store la exporta a Archivos): cómo, en una línea, y el botón. Solo en los
    /// juegos de adentro (SaveImport, 14 dic 2026).
    private var fromOtherApp: some View {
        VStack(alignment: .leading, spacing: DS.Layout.titleToContent) {
            DSSectionHead(title: Text("De otra app"))
            GameStatusLine(symbol: "hand.tap", text: Text("En Delta: mantén presionado el juego › Exportar archivo de guardado › Archivos"))
            DSRow(title: Text("Traer de Archivos"), symbol: "folder", accessory: .chevron) { importing = true }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// La de ahora en la TV y de dónde vino (PH-A, TV con `saves_honest`; una TV de antes solo dice «La de ahora»).
    static func nowDetail(_ tv: TVPartida) -> LocalizedStringResource {
        if tv.blank == true { return "La de ahora · en blanco" }
        switch tv.origin {
        case "tv": return "La de ahora · jugada en la TV"
        case "iphone": return "La de ahora · llegó de tu iPhone"
        case "restore": return "La de ahora · la regresaste"
        default: return "La de ahora"
        }
    }

    /// Dónde te quedaste: la foto que tomó su app al salir, si lo último fue aquí.
    private func whereYouLeft(_ saves: GameSaves, _ game: GameItem) -> some View {
        VStack(alignment: .leading, spacing: DS.Layout.titleToContent) {
            DSSectionHead(title: Text("Dónde te quedaste"))
            if saves.photoIsCurrent, let url = saves.fotoURL {
                GameSavePhoto(url: url, title: game.title)
                if let when = saves.phoneDate { Text("En tu iPhone · \(stamp(when, env))").recipe(.footnote, color: DS.textMuted) }
            } else if saves.junta == .porTraer, let when = saves.tvDate {
                GameStatusLine(symbol: "tv", text: Text("Lo último lo jugaste en la TV · \(stamp(when, env))"))
            } else {
                Text("La foto llega la próxima vez que salgas del juego en tu iPhone.").recipe(.footnote, color: DS.textMuted)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Las de la TV: la de ahora y las anteriores, cada una se puede volver a poner.
    private func onTV(_ saves: GameSaves) -> some View {
        VStack(alignment: .leading, spacing: DS.Layout.titleToContent) {
            DSSectionHead(title: Text("En la TV"))
            if saves.loading {
                DSInlineProgress(text: Text("Preguntándole a la TV…"))
            } else if saves.tvLacksIt {
                GameStatusLine(symbol: "tv", text: Text("La TV todavía no guarda esta partida: falta agregarla en la TV"))
            } else if saves.tv == nil {
                GameStatusLine(symbol: "tv.slash", text: Text("La TV no responde: tus partidas anteriores se ven con la TV prendida"))
            } else if let tv = saves.tv {
                VStack(spacing: DS.Space.s1) {
                    if let updated = tv.updated {
                        DSRowLabel(title: Text(verbatim: stamp(Date(timeIntervalSince1970: updated), env)),
                                   detail: Text(Self.nowDetail(tv)), symbol: "tv")
                            .frame(maxWidth: .infinity, minHeight: DS.Size.touchTarget, alignment: .leading)
                    }
                    ForEach(tv.history ?? []) { anterior in
                        // PH-A: la fecha de su contenido (`updated`), no la de cuando la TV la guardó; una TV de antes, `saved`.
                        DSRow(title: Text(verbatim: stamp(Date(timeIntervalSince1970: anterior.updated ?? anterior.saved), env)),
                              detail: Text("Anterior"), symbol: "clock.arrow.circlepath", accessory: .chevron) { restoring = anterior }
                    }
                }
                if tv.orphans?.isEmpty == false {
                    // PH-A: otra partida del mismo juego junto a la suya con otro nombre (Kirby: una de octubre sin región).
                    GameStatusLine(symbol: "doc.on.doc", text: Text("Hay otra partida de este juego en la TV con otro nombre"))
                }
                if tv.history == nil {
                    Text("Para ver las anteriores, pon la versión nueva de Orbital en la TV.").recipe(.footnote, color: DS.textMuted)
                } else if tv.history?.isEmpty == true {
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
@MainActor private func stamp(_ date: Date, _ env: AppEnvironment) -> String {
    let language = env.services.appSettings.uiLanguage
    return "\(Strings.date(date, .dayMonthShort, language: language)) \(Strings.date(date, .time, language: language))"
}

/// La foto de dónde te quedaste (la tomó la app de consola al salir), con el ancho de la pantalla y esquinas de tarjeta.
struct GameSavePhoto: View {
    let url: URL
    let title: String
    /// R3: se lee por detrás y reducida; antes se leía del disco cada vez que se pintaba.
    @State private var image: UIImage?

    var body: some View {
        Group {
            if let image {
                Image(uiImage: image).resizable().aspectRatio(contentMode: .fill)
            } else {
                GameArt(title: title, showsTitle: false)
            }
        }
        .task(id: url) { image = await ImagePipeline.thumbnail(file: url, maxPixel: DS.Games.savePhotoPixels) }
        .aspectRatio(DS.Games.tvAspect, contentMode: .fit)
        .frame(maxWidth: .infinity)
        .clipShape(RoundedRectangle(cornerRadius: DSCardLevel.row.radius, style: .continuous))
        .accessibilityLabel(Text("Dónde te quedaste en \(title)"))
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
                subtitle: Text(verbatim: stamp(Date(timeIntervalSince1970: anterior.saved), env))) {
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

/// Cuando el iPhone y la TV avanzaron por separado (P28, S2-A, fase 6): las dos con su foto y su fecha; eliges una y la app
/// de consola la pone al abrir. La que no elegiste se guarda aparte (en la TV, en sus anteriores; en el iPhone, en la app).
struct GameConflictChoice: View {
    @Environment(AppEnvironment.self) private var env
    let game: GameItem
    let saves: GameSaves
    let choose: (Eleccion.Cual?) -> Void

    var body: some View {
        DSSheet(title: Text("¿Con cuál sigues?"), subtitle: Text("Jugaste \(game.title) aquí y en la TV")) {
            HStack(alignment: .top, spacing: DS.Space.s2) {   // las dos opciones miden lo mismo
                option(.aqui, symbol: "iphone", place: Text("En tu iPhone"), when: saves.phoneDate, photo: saves.photoIsCurrent ? saves.fotoURL : nil)
                option(.tv, symbol: "tv", place: Text("En la TV"), when: saves.tvDate, photo: nil)
            }
            .fixedSize(horizontal: false, vertical: true)
            Text("La otra no se borra: queda guardada aparte.").recipe(.footnote, color: DS.textMuted)
        }
        .dsSheetContent()
        .fittedSheet()
    }

    /// La más reciente va marcada: es la que sugerimos. Si nunca estuvieron juntas (la primera vez en el iPhone), no se
    /// sugiere ninguna: la del iPhone puede ser una partida recién empezada y la de la TV todo tu avance.
    private var newest: Eleccion.Cual? {
        guard !(saves.estado?.acordada.isEmpty ?? true) else { return nil }
        return (saves.phoneDate ?? .distantPast) >= (saves.tvDate ?? .distantPast) ? .aqui : .tv
    }

    private func option(_ cual: Eleccion.Cual, symbol: String, place: Text, when: Date?, photo: URL?) -> some View {
        Button { choose(cual) } label: {
            VStack(alignment: .leading, spacing: DS.Space.s2) {
                if let photo { GameSavePhoto(url: photo, title: game.title) }
                else { GameArt(title: game.title, url: game.art.hero ?? game.art.cover, showsTitle: false, whole: game.art.hero == nil).aspectRatio(DS.Games.tvAspect, contentMode: .fit)
                        .clipShape(RoundedRectangle(cornerRadius: DSCardLevel.row.radius, style: .continuous)) }
                Label { place.recipe(.cardTitle).lineLimit(1).minimumScaleFactor(DS.Games.factShrink) } icon: { Image(systemName: symbol).foregroundStyle(DS.textMuted) }
                if let when { Text(verbatim: stamp(when, env)).recipe(.secondary, color: DS.textMuted) }
                if cual == newest { Text("La más reciente").recipe(.caption, color: DS.eyebrow) }
            }
            .padding(DS.Space.s2)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .dsCard(.row)
            .overlay {
                if cual == newest { RoundedRectangle(cornerRadius: DSCardLevel.row.radius, style: .continuous).strokeBorder(DS.accent, lineWidth: DS.Stroke.regular) }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityHint(Text("Sigue con esta partida"))
    }
}

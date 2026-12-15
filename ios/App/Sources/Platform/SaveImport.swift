import Foundation
import Observation
import OrbitalCore
import OrbitalPartidas
import SwiftUI

/// «Traer una partida de otra app» (Fer, 14 dic 2026: su Kirby más reciente estaba en Delta de la App Store). Un `.sav`,
/// `.srm` o `.dsv` que llega a Orbital (Archivos › Compartir, «Abrir con…» o «Traer de Archivos» en Partidas) se reconoce
/// por el nombre, se revisa que sea una partida de verdad y, al confirmar, gana: queda en el juego de adentro y sube a la
/// TV. La de antes se guarda como anterior (`OrbitalPartidas.importar`). Solo para los juegos de adentro (Orbital Ultra en el
/// iPhone): en Plus, la App Store y la Mac no hay a qué ponérsela y se dice.
@MainActor @Observable final class SaveImport {
    static let shared = SaveImport()

    /// La partida que llegó, mientras se decide qué hacer con ella.
    struct Incoming: Identifiable {
        let id = UUID()
        let name: String
        let data: Data
        let date: Date?
        var game: GameItem?
        var choices: [GameItem]
        var problem: LocalizedStringResource?
        /// Lo trajiste desde Partidas (una hoja abierta): la hoja va encima de ella, no desde la raíz.
        var fromSaves = false
    }

    var incoming: Incoming?
    private(set) var working = false
    /// Cuántas partidas se han puesto: Partidas vuelve a preguntarle a la TV al cambiar (antes seguía diciendo la de antes).
    private(set) var puestas = 0
    /// Lo más que pesa una partida que se acepta (la más grande de DS mide 8 MB).
    static let maxBytes = 32 * 1024 * 1024

    /// Un juego de adentro ya bajado al iPhone, con lo que hace falta para ponerle la partida.
    struct Target { let game: GameItem; let phone: PhoneGame; let rom: URL; let console: String }

    static func target(_ game: GameItem) -> Target? {
        guard let phone = game.phoneGame, let rom = InsideLaunch.rom(phone, console: game.console.id) else { return nil }
        return Target(game: game, phone: phone, rom: rom, console: InsideGame.console(of: rom, fallback: game.console.id))
    }

    static var targets: [Target] { GamesCatalog.shared.games.compactMap(target) }

    /// Llegó un archivo. `game`: el juego de la ficha desde la que lo trajiste (no se adivina).
    func receive(_ url: URL, for game: GameItem? = nil, env: AppEnvironment) {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        // Sin `try?` a ciegas (trinquete AR6): si no se puede leer, se dice.
        let data: Data, date: Date?
        do {
            let values = try url.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey])
            guard (values.fileSize ?? 0) <= Self.maxBytes else { env.notify("No pude abrir ese archivo", tone: .warn); return }
            data = try Data(contentsOf: url)
            date = values.contentModificationDate
        } catch {
            env.notify("No pude abrir ese archivo", tone: .warn); return
        }
        let targets = Self.targets
        guard !targets.isEmpty else {
            env.notify("Las partidas de otras apps van en los juegos que juegas dentro de Orbital",
                       detail: "Baja el juego a tu iPhone y vuelve a abrir el archivo", tone: .warn)
            return
        }
        var arriving = Incoming(name: url.lastPathComponent, data: data, date: date, game: game, choices: targets.map(\.game),
                                fromSaves: game != nil)
        if game == nil {
            let found = PartidaDeOtraApp.candidatos(archivo: url.lastPathComponent, juegos: targets.map {
                PartidaDeOtraApp.Juego(id: $0.game.id, titulo: $0.game.title, rom: $0.rom.lastPathComponent, consola: $0.console)
            })
            if found.count == 1 { arriving.game = targets.first { $0.game.id == found[0].id }?.game }
            else if !found.isEmpty { arriving.choices = found.compactMap { f in targets.first { $0.game.id == f.id }?.game } }
        }
        if let chosen = arriving.game { arriving.problem = Self.check(data, for: chosen) }
        incoming = arriving
    }

    /// La partida que llegó, para la hoja de quien la presenta (la raíz o Partidas).
    func binding(fromSaves: Bool) -> Binding<Incoming?> {
        Binding(get: { self.incoming?.fromSaves == fromSaves ? self.incoming : nil }, set: { self.incoming = $0 })
    }

    /// La demo con una TV de partidas de mentira (`-demo-partidas-tv http://127.0.0.1:<puerto>`): el juntar de los juegos
    /// de adentro, «Traer de Archivos» y Partidas le hablan a esa dirección. Sin la bandera, la demo no tiene TV.
    static func demoTV() {
        guard Demo.isOn else { return }
        // La demo no lee ni escribe el llavero que comparten las apps de consola: su TV vive en memoria, y sin la bandera no
        // tiene ninguna (antes, con una TV de verdad guardada, la demo subía a ella).
        EngineLink.publica = false
        TVLink.soloEnMemoria = true
        EngineLink.enMemoria = { TVLink.memoria.map { ($0.key, $0.value) } }
        TVLink.enMemoria = Demo.value(after: "-demo-partidas-tv").map { TVLink(base: $0, key: "demo") }
    }

    /// Respondiste «¿De qué juego es?».
    func pick(_ game: GameItem) {
        guard var arriving = incoming else { return }
        arriving.game = game
        arriving.problem = Self.check(arriving.data, for: game)
        incoming = arriving
    }

    /// Por qué no sirve para ese juego (nil si sirve).
    static func check(_ data: Data, for game: GameItem) -> LocalizedStringResource? {
        guard let target = target(game) else { return "Baja el juego a tu iPhone para ponerle esta partida" }
        switch PartidaDeOtraApp.revisar(data, consola: target.console) {
        case nil: return nil
        case .vacia?: return "Ese archivo está en blanco: no trae avance"
        case .tamano?: return "Ese archivo no es una partida de este juego"
        }
    }

    /// «Usar esta partida»: la pone y la sube a la TV.
    func confirm(env: AppEnvironment) async {
        guard let arriving = incoming, let game = arriving.game, arriving.problem == nil, let target = Self.target(game) else { return }
        guard GameSession.shared.open == nil else { incoming?.problem = "Cierra el juego para ponerle otra partida"; return }
        working = true
        defer { working = false }
        let save = InsideGame.save(for: target.rom, console: target.console)
        let partida = Partida.junto(id: InsideGame.partidaID(target.phone), guardado: save, enTV: InsideGame.tvSave(for: target.rom))
        do {
            let local = Demo.isOn && TVLink.load() == nil   // la muestra sin TV de mentira (`-demo-partidas-tv`)
            let result: PartidaImportada = local ? .soloAqui
                : try await OrbitalPartidas.importar(arriving.data, en: partida, fecha: arriving.date)
            if local { try arriving.data.write(to: save, options: .atomic) }
            incoming = nil
            puestas += 1
            await GameStates.shared.refresh()
            env.notify(format: "Partida puesta en %@", game.title,
                       detail: result == .enLaTV ? Strings.tr("También quedó en la TV", language: env.services.appSettings.uiLanguage)
                                                 : Strings.tr("Sube a la TV la próxima vez que abras el juego", language: env.services.appSettings.uiLanguage),
                       tone: .success)
        } catch {
            incoming?.problem = "No pude poner esa partida"
        }
    }
}

/// Montado una vez en la raíz: la hoja de la partida que llegó.
private struct SaveImportHost: ViewModifier {
    @Environment(AppEnvironment.self) private var env
    @Bindable private var model = SaveImport.shared

    func body(content: Content) -> some View {
        content.appSheet(item: model.binding(fromSaves: false)) { _ in SaveImportSheet(model: model).environment(env) }
            .task {
                // `-demo-save-import <ruta>`: como si la hubieras abierto con Compartir › Orbital (para probarlo sin Archivos).
                guard Demo.isOn, let path = Demo.value(after: "-demo-save-import") else { return }
                for _ in 0..<20 where SaveImport.targets.isEmpty {   // los juegos bajados
                    guard await Task.nap(for: .milliseconds(500)) else { return }
                }
                model.receive(URL(fileURLWithPath: path), env: env)
            }
    }
}

extension View {
    func saveImportHost() -> some View { modifier(SaveImportHost()) }
}

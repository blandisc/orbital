import Foundation
import OrbitalCore
import OrbitalPartidas
import OSLog
import UIKit

/// Un juego abierto dentro, con lo que hace falta para cerrarlo bien.
struct InsideOpen {
    let open: OrbitalJuegoAbierto
    let session: InsideSession
}

/// Lo que se prepara antes de abrir: el ROM ya bajado, la partida junto a él y su juntar con la TV.
struct InsideSession {
    let engine: String
    let game: String
    let console: String
    let rom: URL
    let save: URL
    let partida: Partida
    let partidas: OrbitalPartidas
    var maxSpeed: Double { InsideGame.maxSpeed(console: console) }
    /// Los guardados rápidos de este juego (DL-3), junto al ROM.
    var states: URL { rom.deletingLastPathComponent().appendingPathComponent(InsideStates.folder, isDirectory: true) }
}

@MainActor enum InsideLaunch {
    /// El ROM de este juego en la carpeta compartida, si el motor lo puede abrir aquí.
    /// R1: sin cargar el motor (`InsideEngines.consoles` sale de una lista fija) ni recorrer carpetas: lo que hay junto al
    /// ROM lo leyó `GameStates` por detrás. Se puede llamar al pintar.
    static func rom(_ phone: PhoneGame, console: String) -> URL? {
        guard InsideEngines.plays(phone, console: console),
              let files = GameStates.shared.romFiles["\(phone.engine.id)/\(phone.id)"] else { return nil }
        return InsideGame.rom(in: files, console: console)
    }

    /// ¿Se juega dentro? (motor en la app y juego bajado). Si no, la app de la consola, como antes.
    static func ready(_ phone: PhoneGame, console: String) -> Bool { rom(phone, console: console) != nil }

    /// Arranca el juntar con la TV de este juego: `<ROM>.sav` en la TV es el mismo archivo junto al ROM aquí (mGBA; el DS,
    /// `.dsv` aquí y `.sav` allá).
    static func session(_ phone: PhoneGame, console: String) -> InsideSession? {
        guard let rom = rom(phone, console: console) else { return nil }
        let console = InsideGame.console(of: rom, fallback: console)   // un .gbc en «Game Boy Advance» se abre como GBC
        let save = InsideGame.save(for: rom, console: console)
        let partida = Partida.junto(id: InsideGame.partidaID(phone), guardado: save, enTV: InsideGame.tvSave(for: rom))
        return InsideSession(engine: phone.engine.id, game: phone.id, console: console, rom: rom, save: save,
                             partida: partida,
                             // E1: nada de juntar al abrir ni al ir atrás por su cuenta; «Jugar» trae con plazo y esta pantalla manda
                             partidas: OrbitalPartidas.start([partida], juntarAlAbrir: false, escucharSalida: false))
    }

    static func open(_ s: InsideSession, onPause: @escaping @MainActor () -> Void) -> OrbitalJuegoAbierto? {
        let open = InsideEngines.delta?.jugar(rom: s.rom, consola: s.console, partida: s.save, alPausar: onPause)
        if let open {
            continueFromInstant(s, open: open)
            // UJ-3: los ajustes de jugar de Orbital, los mismos que leen las apps de consola.
            let settings = AjustesDeJuego.leer()
            open.ponerSonido?(settings.sonido)
            open.ponerBotones?(settings.botones, opacidad: settings.opacidad, vibrar: settings.vibracion)
            InsideCheatsModel.applySaved(folder: s.rom.deletingLastPathComponent(), to: open)
            InsideSkinsModel.applySaved(console: s.console, to: open)
        }
        return open
    }

    // MARK: Pausa rápida (pedido de Fer, 2 dic 2026): `estados/continuar.state`, el instante en que dejaste el juego.

    static func instant(_ s: InsideSession) -> URL {
        s.states.appendingPathComponent(InsideStates.resume).appendingPathExtension("state")
    }

    /// Guarda el instante (y, con `saving`, también la partida, como al ir a segundo plano). true si quedó.
    @discardableResult static func keepInstant(_ playing: InsideOpen, saving: Bool = true) -> Bool {
        let url = instant(playing.session)
        // La partida (.sav) primero y siempre: si el instante falla, lo jugado no se pierde con él (revisión del 11 dic 2026).
        if saving { playing.open.guardar() }
        guard playing.open.responds(to: #selector(OrbitalJuegoAbierto.continuarDesde(_:))),
              playing.open.guardarEstado(en: url) else { return false }
        if saving { stampInstant(playing.session) }
        return true
    }

    /// Junto al instante, la huella de la partida con que se dejó (`continuar.huella`).
    static func instantFingerprint(_ s: InsideSession) -> URL {
        s.states.appendingPathComponent(InsideStates.resume).appendingPathExtension(InsideStates.resumeFingerprint)
    }

    /// Marca el instante con la huella de la partida (y su fecha, como antes): así se sabe si la TV trajo otra
    /// (`InsideStates.resumes`). La huella, no la fecha, decide: la base en silencio de un juego nuevo reescribe los mismos
    /// bytes con otra fecha (séptima revisión del 14 dic 2026).
    static func stampInstant(_ s: InsideSession) {
        guard let date = modified(s.save) else { return }
        do {
            try FileManager.default.setAttributes([.modificationDate: date], ofItemAtPath: instant(s).path)
            let save = try Data(contentsOf: s.save)
            try Data(PartidaDelMotor.huella(save).utf8).write(to: instantFingerprint(s), options: .atomic)
        } catch {
            Self.log.error("Pausa rápida: no se marcó el instante (\(error.localizedDescription, privacy: .public))")
        }
    }

    private static func continueFromInstant(_ s: InsideSession, open: OrbitalJuegoAbierto) {
        let url = instant(s)
        guard let date = modified(url) else { return }
        let huella = instantFingerprint(s)
        if InsideStates.resumes(saveDate: modified(s.save), resumeDate: date, save: contents(s.save),
                                fingerprint: contents(huella).map { String(decoding: $0, as: UTF8.self) }) {
            open.continuarDesde?(url)
        } else {   // la TV trajo una partida más nueva: manda ella
            do {
                try FileManager.default.removeItem(at: url)
                if FileManager.default.fileExists(atPath: huella.path) { try FileManager.default.removeItem(at: huella) }
            } catch {
                Self.log.error("Pausa rápida: no se borró un instante viejo (\(error.localizedDescription, privacy: .public))")
            }
        }
    }

    private static func contents(_ url: URL) -> Data? {
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        do { return try Data(contentsOf: url) } catch { return nil }
    }

    private static func modified(_ url: URL) -> Date? {
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        do { return try FileManager.default.attributesOfItem(atPath: url.path)[.modificationDate] as? Date } catch { return nil }
    }

    private static let log = Logger(subsystem: "mx.iracheta.orbital", category: "juegos")
}

import Foundation
import Observation
import OrbitalCore
import OrbitalPartidas
import SwiftUI
import UIKit

/// Qué versión de cada app de consola está instalada: la nueva deja `MotorInfo` en la carpeta compartida al abrir. Con eso
/// Orbital usa el buzón y la carpeta compartida solo con la que ya los lee (`GameEngine.isInstalledNew`), y la elección de
/// partida solo con la que la cumple. Se revisa al arrancar y al volver a Orbital (barato: un archivo chico por app).
enum EngineVersions {
    @MainActor static func refresh() {
        let demo = Demo.isOn
        let nuevas = Set(GameEngine.withMailbox.filter(isNew))
        GameEngine.isInstalledNew = { demo || nuevas.contains($0) }
        // Los juegos que también son app propia (Luigi's Mansion 3, Mario Kart 8): si está instalada, «Jugar» la abre a ella.
        let propias = Set(PhoneGame.ownApps.values.map(\.scheme).filter { URL(string: "\($0)://").map(UIApplication.shared.canOpenURL) ?? false })
        GameEngine.hasApp = { !demo && propias.contains($0) }
    }

    /// La app dijo que lee la carpeta compartida. Que exista su archivo no basta: `anotarRapido` (fase 5) también lo crea,
    /// y una versión vieja reinstalada lo deja. iCube, la primera, lo anunció antes de que hubiera `puede`: le basta su versión.
    static func isNew(_ motor: String) -> Bool {
        guard let info = MotorInfo.leer(motor: motor) else { return false }
        if motor == "icube", info.puede == nil { return !info.version.isEmpty }
        return info.puede?.contains("carpeta") == true
    }

    /// Esta app sabe hacer `cosa` («foto», «eleccion»…): lo dijo al abrir. En la demo, sí.
    static func sabe(_ cosa: String, motor: String) -> Bool { Demo.isOn || MotorInfo.leer(motor: motor)?.sabe(cosa) == true }
}

/// Fase 6, «Tu partida te sigue» (1 dic 2026): una partida vista desde Orbital. Junta lo que dejó la app de consola
/// (`EngineLink.SaveState`: la huella de aquí, la acordada, lo último de la TV), su foto de dónde te quedaste
/// (`FotoDePartida`) y lo que dice la TV ahora (huella, fecha y sus 10 anteriores). Con eso: si están juntas, si hay que
/// elegir, y regresar a una anterior.
@MainActor @Observable
final class GameSaves {
    let partida: String
    let motor: String
    /// El juego de esta ficha: una foto de la misma partida pero de otro juego (el disco de Xbox) no se enseña.
    let juego: String?
    private(set) var estado: EngineLink.SaveState?
    private(set) var foto: FotoDePartida?
    private(set) var fotoURL: URL?
    private(set) var tv: TVPartida?
    /// La TV no contestó a tiempo (apagada, fuera de casa sin Funnel…): se dice, no se inventa su lista.
    private(set) var tvQuiet = false
    /// La TV contestó, pero no tiene este lugar de partidas (`config.yaml › saves`): no es «no responde».
    private(set) var tvLacksIt = false
    private(set) var loading = true
    /// Lo que no se pudo hacer (regresar a una anterior), en palabras.
    var problem: LocalizedStringKey?

    init(partida: String, motor: String, juego: String? = nil) {
        self.partida = partida; self.motor = motor; self.juego = juego
        readLocal()
    }

    /// Lo del iPhone: el estado que dejó la app y la foto (sin red).
    func readLocal() {
        if let demo = DemoSaves.state(partida) { estado = demo.estado; tv = demo.tv; foto = demo.foto; fotoURL = demo.fotoURL; return }
        estado = GameStates.shared.saves[partida]   // en memoria: el llavero se lee por detrás
        foto = FotoDePartida.leer(partida: partida).flatMap { f in juego.map { f.es(de: $0) } ?? true ? f : nil }
        fotoURL = foto == nil ? nil : FotoDePartida.imagen(partida: partida)
    }

    /// Le pregunta a la TV cómo va su partida, esperando como mucho `espera` (al tocar «Jugar» no se queda la pantalla).
    func load(espera: Duration = .seconds(4)) async {
        defer { loading = false }
        readLocal()
        if DemoSaves.state(partida) != nil { tvQuiet = Demo.has("-demo-partida-quiet"); if tvQuiet { tv = nil }; return }
        guard let link = TVLink.load() else { tvQuiet = true; return }
        let id = partida
        let task = Task { try await PartidasTV(link: link).info(id) }
        let timer = Task { try await Task.sleep(for: espera); task.cancel() }
        defer { timer.cancel() }
        do { tv = try await task.value; tvQuiet = false; tvLacksIt = false }
        catch TVFalla.red(404) { tvLacksIt = true; tvQuiet = false }   // ds-exception: TVFalla.red es la red, no un color
        catch { tvQuiet = true }
    }

    /// La huella de la TV: la de ahora si contestó, si no lo último que supo la app.
    var tvHash: String { tv?.hash ?? estado?.tv ?? "" }
    var tvDate: Date? { (tv?.updated ?? estado?.tvFecha).map(Date.init(timeIntervalSince1970:)) }
    /// Cuándo jugaste aquí: la hora de la foto si es de esa vez; si no, la de los archivos.
    var phoneDate: Date? { photoIsCurrent ? foto?.tomada : (estado?.jugada.map(Date.init(timeIntervalSince1970:)) ?? foto?.tomada) }

    var junta: PartidaJunta {
        guard let estado else { return tvHash.isEmpty ? .sinDatos : .porTraer }
        return PartidaJunta.de(aqui: estado.aqui, acordada: estado.acordada, tv: tvHash)
    }

    /// Hay que elegir y la app cumple lo que elijas aquí (las de antes preguntan ellas mismas al abrir).
    var mustChoose: Bool { junta == .elegir && (insideOrbital || EngineVersions.sabe("eleccion", motor: motor)) && chosen == nil }
    /// DL-2: se juega dentro de Orbital, que siempre cumple la elección (OrbitalPartidas la lee al abrir).
    var insideOrbital = false

    /// Lo que elegiste en esta pantalla (observado: la vista cambia al elegir; el archivo de la elección no se observa).
    private var picked: Eleccion?

    /// Ya elegiste para estas dos versiones; se hace al abrir el juego.
    var chosen: Eleccion.Cual? {
        guard let estado, let e = picked ?? (Demo.isOn ? DemoSaves.choice[partida] : Eleccion.pendiente(partida: partida)),
              e.vale(aqui: estado.aqui, tv: tvHash, flexible: true) else { return nil }   // la misma regla que la app al abrir
        return e.cual
    }

    /// La foto dice dónde te quedaste si es de la última vez que jugaste aquí: si los archivos cambiaron bastante después
    /// (la app trajo la de la TV, o la foto de esa vez salió negra y quedó la anterior), ya no; tampoco si la TV va adelante.
    var photoIsCurrent: Bool {
        guard fotoURL != nil, let foto, junta != .porTraer else { return false }
        return foto.fecha >= (estado?.jugada ?? 0) - Self.photoSlack
    }
    /// La app puede escribir la partida un poco después de la foto (DukeX guarda el disco al cerrar el juego).
    static let photoSlack: Double = 5 * 60

    /// La línea de estado de «Partidas», sacada de lo que se sabe ahora (no del catálogo, que puede ir atrasado).
    var line: GameItem.Save {
        switch junta {
        case .juntas: .synced
        case .porMandar: .pending
        case .porTraer: .fromTV
        case .elegir: chosen.map { $0 == .tv ? .fromTV : .pending } ?? .choose
        case .sinDatos: .notYet
        }
    }

    func choose(_ cual: Eleccion.Cual) {
        guard let estado else { return }
        let eleccion = Eleccion(cual: cual, aqui: estado.aqui, tv: tvHash)
        picked = eleccion
        if Demo.isOn { DemoSaves.choice[partida] = eleccion; return }
        try? Eleccion.dejar(eleccion, partida: partida)
    }

    /// Regresar la TV a una anterior (la de ahora queda guardada allá). La app de consola la trae la próxima vez que abras.
    func restore(_ anterior: TVPartida.Anterior) async -> Bool {
        problem = nil
        if Demo.isOn { return true }
        guard let link = TVLink.load() else { problem = "La TV no responde"; return false }
        do {
            _ = try await PartidasTV(link: link).restaurar(partida, nombre: anterior.name)
            await load()
            return true
        } catch TVFalla.jugandoEnTV {
            problem = "Se está jugando en la TV: regresa cuando lo cierres"
        } catch TVFalla.enBlanco {   // la TV no regresa a una en blanco encima de una con avance (PH-A)
            problem = "Esa está en blanco: no trae avance"
        } catch TVFalla.red(404) {   // ds-exception: TVFalla.red es la red, no un color
            problem = "Esa ya no está en la TV"
            await load()
        } catch {
            problem = "La TV no responde"
        }
        return false
    }
}

/// La demo de la fase 6 (`-demo-partida elegir|juntas|tv`, `-demo-partida-quiet`): estado, TV y foto de mentira, para
/// ver y tocar la pantalla en el simulador sin apps de consola ni TV.
@MainActor
enum DemoSaves {
    static var choice: [String: Eleccion] = [:]

    struct Fake { let estado: EngineLink.SaveState; let tv: TVPartida?; let foto: FotoDePartida?; let fotoURL: URL? }

    static func state(_ partida: String) -> Fake? {
        guard Demo.isOn, let mode = Demo.value(after: "-demo-partida") else { return nil }
        let now = Date().timeIntervalSince1970
        let tvHash = mode == "juntas" ? "a" : "t"
        let estado = EngineLink.SaveState(aqui: mode == "tv" ? "x" : "a", acordada: mode == "elegir" ? "x" : (mode == "tv" ? "x" : "a"),
                                          nota: "", fecha: now - 600, tv: tvHash, tvFecha: now - 26 * 3600, jugada: now - 2 * 3600)
        // JP-1A: de dónde vino cada una, como la manda una TV con `saves_honest`; la última, de antes del 14 dic (sin decirlo).
        let origins: [String?] = ["tv", "iphone", "restore", nil]
        let previas = (1...4).map { n in
            var a = TVPartida.Anterior(name: "demo-\(n).zip", hash: "h\(n)", saved: now - Double(n) * 30 * 3600)
            a.origin = origins[n - 1]
            return a
        }
        let url = photo()
        return Fake(estado: estado, tv: TVPartida(hash: tvHash, updated: now - 26 * 3600, history: previas),
                    foto: url == nil ? nil : FotoDePartida(fecha: Date(timeIntervalSince1970: now - 2 * 3600), motor: "icube"), fotoURL: url)
    }

    /// Una «foto» para la demo: un degradado con el control, dibujado con UIKit (no con SwiftUI, que congelaba la pantalla
    /// al pintarse en medio de otra vista) y guardado en temporales una vez.
    private static func photo() -> URL? {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("demo-foto-partida.png")
        if FileManager.default.fileExists(atPath: url.path) { return url }
        let size = CGSize(width: 640, height: 360)   // ds-exception: la foto de mentira de la demo mide como una real
        let image = UIGraphicsImageRenderer(size: size).image { ctx in
            let colors = [UIColor(DS.accent).cgColor, UIColor(DS.backdropDeep).cgColor] as CFArray
            if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: nil) {
                ctx.cgContext.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: size.width, y: size.height), options: [])
            }
            let symbol = UIImage(systemName: "gamecontroller.fill", withConfiguration: UIImage.SymbolConfiguration(pointSize: size.height / 3))?
                .withTintColor(UIColor(DS.paper), renderingMode: .alwaysOriginal)
            if let symbol { symbol.draw(at: CGPoint(x: (size.width - symbol.size.width) / 2, y: (size.height - symbol.size.height) / 2)) }
        }
        guard let data = image.pngData(), Log.attempt("GameSaves ícono", { try data.write(to: url, options: .atomic) }) != nil else { return nil }
        return url
    }
}

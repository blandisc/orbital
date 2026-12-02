import UIKit
import AVFoundation
import DeltaCore
import GBADeltaCore
import GBCDeltaCore
import MelonDSDeltaCore

/// El motor de Delta dentro de Orbital (DL-A): DeltaCore (pantalla, pieles, mandos) con los núcleos de GBA, GB/GBC y DS.
/// Es la clase principal del framework (`NSPrincipalClass`); Orbital la crea con `init()` tras `Bundle.load()`.
@objc(OrbitalDeltaMotor) public final class OrbitalDeltaMotor: NSObject, OrbitalMotorJuego {
    private static let registrado: Void = {
        Delta.register(GBA.core)
        Delta.register(GBC.core)
        Delta.register(MelonDS.core)
    }()

    public override init() {
        super.init()
        _ = Self.registrado
    }

    public var version: String {
        Bundle(for: OrbitalDeltaMotor.self).object(forInfoDictionaryKey: "OrbitalMotorVersion") as? String ?? "Delta"
    }
    public var consolas: [String] { ["gb", "gbc", "gba", "nds"] }

    static func tipo(_ consola: String) -> GameType? {
        switch consola {
        case "gba": return .gba
        case "gb", "gbc": return .gbc
        case "nds", "ds": return .ds
        default: return nil
        }
    }

    public func jugar(rom: URL, consola: String, partida: URL, alPausar: @escaping @MainActor () -> Void) -> OrbitalJuegoAbierto? {
        guard let tipo = Self.tipo(consola), Delta.core(for: tipo) != nil,
              FileManager.default.fileExists(atPath: rom.path) else { return nil }
        try? FileManager.default.createDirectory(at: partida.deletingLastPathComponent(), withIntermediateDirectories: true)
        return JuegoAbiertoDelta(juego: JuegoDeOrbital(fileURL: rom, gameSaveURL: partida, type: tipo), alPausar: alPausar)
    }
}

/// El ROM tal como Orbital lo bajó, con la partida donde Orbital diga (no junto al ROM, como haría Delta).
struct JuegoDeOrbital: GameProtocol {
    var fileURL: URL
    var gameSaveURL: URL
    var type: GameType
}

/// La pantalla de DeltaCore con el botón de menú conectado a la pausa de Orbital, y quién es el jugador 1: la piel táctil
/// o, si hay un mando (Bluetooth o teclado), el mando, con la piel escondida (como Delta: `updateControllers`).
final class PantallaDelta: GameViewController, GameViewControllerDelegate {
    var alPausar: (@MainActor () -> Void)?
    private static let vigilando: Void = { ExternalGameControllerManager.shared.startMonitoring() }()

    override func viewDidLoad() {
        super.viewDidLoad()
        _ = Self.vigilando
        let centro = NotificationCenter.default
        for nombre in [Notification.Name.externalGameControllerDidConnect, .externalGameControllerDidDisconnect] {
            centro.addObserver(self, selector: #selector(acomodarMandos), name: nombre, object: nil)
        }
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        acomodarMandos()
    }

    /// Sin un jugador asignado, DeltaCore ignora todo lo que se aprieta (ni la piel llegaba al juego).
    @objc func acomodarMandos() {
        let mandos = ExternalGameControllerManager.shared.connectedControllers
        for var control in mandos where control.playerIndex == nil { control.playerIndex = 0 }   // un teclado también juega
        // Solo un mando de verdad esconde la piel; el teclado (el de la Mac en el simulador, uno Bluetooth) no.
        // `-demo-skin`: la piel aunque haya mando (el simulador trae uno, «Gamepad»), para probar los toques.
        let conMando = mandos.contains { $0.inputType == .mfi } && !ProcessInfo.processInfo.arguments.contains("-demo-skin")
        controllerView.playerIndex = conMando ? nil : 0
        controllerView.isHidden = conMando
        guard let core = emulatorCore else { return }
        for control in [controllerView as GameController] + mandos {
            if control.playerIndex != nil {
                control.addReceiver(self, inputMapping: control.defaultInputMapping)
                control.addReceiver(core, inputMapping: control.defaultInputMapping)
            } else {
                control.removeReceiver(self)
                control.removeReceiver(core)
            }
        }
        view.setNeedsLayout()
    }

    /// Siempre con Metal (en Delta es «Metal Renderer»): con OpenGL ES, DeltaCore se caía al girar el iPhone a media partida
    /// (SIGSEGV en su hilo «Delta - Rendering» al cambiar el tamaño, 2 dic 2026), y OpenGL ES ya está en desuso.
    func gameViewController(_ gameViewController: GameViewController, optionsFor game: GameProtocol) -> [EmulatorCore.Option: Any] {
        [.metal: true]
    }

    func gameViewController(_ gameViewController: GameViewController, handleMenuInputFrom gameController: GameController) {
        MainActor.assumeIsolated { alPausar?() }
    }
}

@objc final class JuegoAbiertoDelta: NSObject, OrbitalJuegoAbierto {
    private let vista = PantallaDelta()
    private let juego: JuegoDeOrbital

    init(juego: JuegoDeOrbital, alPausar: @escaping @MainActor () -> Void) {
        self.juego = juego
        super.init()
        vista.alPausar = alPausar
        vista.delegate = vista
        vista.game = juego
    }

    var pantalla: UIViewController { vista }
    func pausar() { vista.pauseEmulation() }
    func seguir() { vista.resumeEmulation() }
    func guardar() { vista.emulatorCore?.save() }

    func terminar() {
        guard let core = vista.emulatorCore else { return }
        core.save()
        core.stop()
    }

    func guardarEstado(en url: URL) -> Bool {
        guard let core = vista.emulatorCore else { return false }
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let estado = core.saveSaveState(to: url)
        return FileManager.default.fileExists(atPath: estado.fileURL.path)
    }

    func cargarEstado(de url: URL) -> Bool {
        guard let core = vista.emulatorCore, FileManager.default.fileExists(atPath: url.path) else { return false }
        do { try core.load(SaveState(fileURL: url, gameType: juego.type)); return true } catch { return false }
    }

    var velocidad: Double {
        get { vista.emulatorCore?.rate ?? 1 }
        set { vista.emulatorCore?.rate = min(max(1, newValue), velocidadMaxima) }
    }

    /// Los topes de Delta (`DeltaCoreProtocol+Delta.swift`); el DS ×3 pide un A15 o mejor, y todo iPhone con iOS 26 lo tiene.
    var velocidadMaxima: Double {
        switch juego.type {
        case .gbc: return 4
        case .gba, .ds: return 3
        default: return 1
        }
    }

    func foto() -> UIImage? { vista.emulatorCore?.videoManager.snapshot() }
}

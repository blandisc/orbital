import UIKit
import AVFoundation
import Compression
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

    /// El catálogo de trucos del DS: viene comprimido en el motor (`trucos-ds.lzfse`, 3 MB; abierto pesa 23 MB) y se abre
    /// una vez en Caches. Lo arma `motor-delta.sh` desde el CheatBase de Delta. Orbital lo pide fuera del hilo principal
    /// (R4) y se abre por partes de `parte` bytes, sin tener los 23 MB en memoria. Con otra versión del motor, la copia
    /// abierta de antes se borra primero (L2): si abrir la nueva falla no se queda ocupando espacio.
    public var catalogoDeTrucos: URL? {
        guard let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first,
              let comprimido = Bundle(for: OrbitalDeltaMotor.self).url(forResource: "trucos-ds", withExtension: "lzfse")
        else { return nil }
        let fm = FileManager.default
        let abierto = caches.appendingPathComponent("trucos-ds.sqlite")
        let marca = caches.appendingPathComponent("trucos-ds.version")
        let version = version
        if fm.fileExists(atPath: abierto.path), (try? String(contentsOf: marca, encoding: .utf8)) == version {
            return abierto
        }
        try? fm.removeItem(at: abierto)
        try? fm.removeItem(at: marca)
        let temporal = caches.appendingPathComponent("trucos-ds.\(UUID().uuidString).parcial")
        do {
            guard fm.createFile(atPath: temporal.path, contents: nil) else { return nil }
            let salida = try FileHandle(forWritingTo: temporal)
            defer { try? salida.close() }
            let entrada = try FileHandle(forReadingFrom: comprimido)
            defer { try? entrada.close() }
            let filtro = try OutputFilter(.decompress, using: .lzfse) { datos in if let datos { try salida.write(contentsOf: datos) } }
            while let parte = try entrada.read(upToCount: Self.parte), !parte.isEmpty { try filtro.write(parte) }
            try filtro.finalize()
            try fm.moveItem(at: temporal, to: abierto)
            try version.write(to: marca, atomically: true, encoding: .utf8)
            return abierto
        } catch {
            try? fm.removeItem(at: temporal)
            return nil
        }
    }

    /// De a cuánto se lee el catálogo comprimido al abrirlo.
    static let parte = 1 << 20

    static func tipo(_ consola: String) -> GameType? {
        switch consola {
        case "gba": return .gba
        case "gb", "gbc": return .gbc
        case "nds", "ds": return .ds
        default: return nil
        }
    }

    public func leerPiel(_ url: URL) -> [String]? {
        guard let piel = ControllerSkin(fileURL: url) else { return nil }
        let consola: String
        switch piel.gameType {
        case .gba: consola = "gba"
        case .gbc: consola = "gbc"
        case .ds: consola = "nds"
        default: return nil
        }
        return [piel.name, piel.identifier, consola]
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
    /// La piel importada que elegiste (DL-5); nil, la estándar.
    var pielElegida: ControllerSkin?

    /// La elegida si trae acomodo para la pantalla de ahora; si no, la estándar (como Delta cuando una piel no trae
    /// horizontal). Solo cambia la piel si hace falta: ponerla de nuevo rehace toda la vista de controles.
    func acomodarPiel() {
        guard let window = view.window, let tipo = game?.type else { return }
        let traits = ControllerSkin.Traits.defaults(for: window)
        let quiere: ControllerSkin? = [pielElegida, Self.pielDeOrbital(tipo)].compactMap { $0 }
            .first { $0.supportedTraits(for: traits) != nil } ?? ControllerSkin.standardControllerSkin(for: tipo)
        // Al girar también se pone de nuevo (7 dic 2026): dentro de SwiftUI, DeltaCore no recibe `viewWillTransition` y se
        // quedaba con el dibujo de la postura anterior (acostado, la piel de parado encima del juego; parado, la de acostado),
        // aunque los toques ya fueran los de la nueva.
        let giro = traits != postura
        postura = traits
        guard let quiere, giro || controllerView.controllerSkin?.identifier != quiere.identifier else { return }
        controllerView.controllerSkin = quiere
        view.setNeedsLayout()
    }
    /// La pantalla para la que se puso la piel la última vez (dispositivo, tipo de pantalla y postura).
    private var postura: ControllerSkin.Traits?

    /// La piel estándar de Orbital (dice «Orbital», no «Delta»; su botón de menú es la marca): la arma motor-delta.sh con
    /// Piel/hacer-piel.swift desde la estándar de cada núcleo. Sin ella (un motor viejo), la de Delta.
    private static var pieles: [GameType: ControllerSkin] = [:]
    static func pielDeOrbital(_ tipo: GameType) -> ControllerSkin? {
        if let piel = pieles[tipo] { return piel }
        let nombre: String
        switch tipo {
        case .gba: nombre = "Orbital-gba"
        case .gbc: nombre = "Orbital-gbc"
        case .ds: nombre = "Orbital-nds"
        default: return nil
        }
        guard let url = Bundle(for: PantallaDelta.self).url(forResource: nombre, withExtension: "deltaskin"),
              let piel = ControllerSkin(fileURL: url) else { return nil }
        pieles[tipo] = piel
        return piel
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        acomodarPiel()
        librarEsquinas()
    }

    /// Regla (11 dic 2026, Fer: con el Duo abierto y de pie «se corta un poquito las esquinas»): la imagen del juego nunca
    /// toca las esquinas redondas de la pantalla. Si llega de orilla a orilla y pegada arriba, se achica lo justo, sin
    /// cambiar su forma, para que las esquinas no se coman el juego.
    static let margenDeEsquina: CGFloat = 16
    private func librarEsquinas() {
        // La DS no: su pantalla de abajo se toca, y el área de toque de la piel no se mueve con la imagen.
        guard game?.type != .ds, let juego = gameView, juego.frame.width >= view.bounds.width - 1,
              juego.frame.minY < 56 || juego.frame.maxY > view.bounds.height - 56 else { return }
        let m = Self.margenDeEsquina, f = juego.frame
        let w = f.width - 2 * m, h = f.height * w / f.width
        juego.frame = CGRect(x: f.minX + m, y: f.minY + m * f.height / f.width, width: w, height: h)
    }

    /// Cuando el juego ya corre (DeltaCore lo arranca en `viewDidAppear`): los trucos se activan hasta entonces.
    var alEmpezar: (() -> Void)?
    /// UJ-3: «Botones en pantalla» apagado en Orbital los esconde aunque no haya mando.
    var botonesVisibles = true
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
        alEmpezar?()
    }

    /// Sin un jugador asignado, DeltaCore ignora todo lo que se aprieta (ni la piel llegaba al juego).
    @objc func acomodarMandos() {
        let mandos = ExternalGameControllerManager.shared.connectedControllers
        for var control in mandos where control.playerIndex == nil { control.playerIndex = 0 }   // un teclado también juega
        // Solo un mando de verdad esconde la piel; el teclado (el de la Mac en el simulador, uno Bluetooth) no.
        // `-demo-skin`: la piel aunque haya mando (el simulador trae uno, «Gamepad»), para probar los toques.
        let conMando = mandos.contains { $0.inputType == .mfi } && !ProcessInfo.processInfo.arguments.contains("-demo-skin")
        controllerView.playerIndex = conMando ? nil : 0
        controllerView.isHidden = conMando || !botonesVisibles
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

    // MARK: PM5: sostener «Orbital» acelera; un toque corto pausa.

    var acelerarAlSostener = true
    /// La velocidad a la que va mientras lo sostienes (la máxima de la consola).
    var velocidadAlSostener: Double = 1
    /// Cuánto hay que sostenerlo para que acelere en vez de pausar.
    static let sostener: TimeInterval = 0.35
    private var esperandoSostener: DispatchWorkItem?
    private var acelerando = false
    private var velocidadAntes: Double = 1
    /// HB-B: a quién decirle la velocidad al sostener y al soltar.
    var avisarAcelerar: (@MainActor (Double) -> Void)?

    override func gameController(_ gameController: GameController, didActivate input: Input, value: Double) {
        super.gameController(gameController, didActivate: input, value: value)
        guard acelerarAlSostener, StandardGameControllerInput(input: input) == .menu, let core = emulatorCore else { return }
        esperandoSostener?.cancel()
        let trabajo = DispatchWorkItem { [weak self] in
            guard let self else { return }
            acelerando = true
            velocidadAntes = core.rate
            core.rate = max(velocidadAlSostener, core.rate)
            MainActor.assumeIsolated { self.avisarAcelerar?(core.rate) }
        }
        esperandoSostener = trabajo
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.sostener, execute: trabajo)
    }

    override func gameController(_ gameController: GameController, didDeactivate input: Input) {
        guard StandardGameControllerInput(input: input) == .menu else { return super.gameController(gameController, didDeactivate: input) }
        esperandoSostener?.cancel()
        esperandoSostener = nil
        if acelerando {   // lo sostuviste: regresa a la velocidad de antes y no pausa
            acelerando = false
            emulatorCore?.rate = velocidadAntes
            MainActor.assumeIsolated { self.avisarAcelerar?(self.velocidadAntes) }
            return
        }
        super.gameController(gameController, didDeactivate: input)
    }
}

@objc final class JuegoAbiertoDelta: NSObject, OrbitalJuegoAbierto {
    private let vista = PantallaDelta()
    private let juego: JuegoDeOrbital
    /// Los trucos activos (código → formato). DeltaCore no los vuelve a poner al arrancar el núcleo, así que los que llegan
    /// antes se activan en `alEmpezar`.
    private var trucos: [String: String] = [:]
    /// El estado desde el que arranca (pausa rápida); se carga en `alEmpezar`.
    private var continuar: URL?

    init(juego: JuegoDeOrbital, alPausar: @escaping @MainActor () -> Void) {
        self.juego = juego
        super.init()
        vista.alPausar = alPausar
        vista.alEmpezar = { [weak self] in
            guard let self else { return }
            // Suena aunque el iPhone esté en silencio, como un video (Fer, 11 dic 2026). DeltaCore, por omisión, respeta el
            // interruptor de silencio (categoría «ambient»).
            vista.emulatorCore?.audioManager.respectsSilentMode = false
            if let url = continuar {   // pausa rápida: el instante en que lo dejaste
                continuar = nil
                // DeltaCore arranca el núcleo aparte (viewWillAppear, en su cola); cargar antes de que arranque tumbaba la
                // app (SIGSEGV). Pausar espera en esa misma cola a que arranque; luego se carga y sigue.
                vista.pauseEmulation()
                _ = cargarEstado(de: url, borrarSiFalla: true)
                vista.resumeEmulation()
            }
            for (codigo, formato) in trucos { _ = activar(codigo, formato: formato) }
            if !sonido { ponerSonido(false) }
            vigilarPartida()
        }
        vista.delegate = vista
        vista.game = juego
        vista.velocidadAlSostener = velocidadMaxima
    }

    var pantalla: UIViewController { vista }
    func pausar() { vista.pauseEmulation() }
    func seguir() { vista.resumeEmulation() }
    func guardar() { vista.emulatorCore?.save() }

    // MARK: La partida del juego (Fer, 13 dic 2026: «no es claro el guardado», «no funciona con Kirby»)

    /// Lo que hay en el `.sav` (lo último que se escribió o se leyó): así se sabe si el juego guardó algo nuevo y nunca se
    /// escribe una partida más chica encima de una más grande.
    private let partidaLock = NSLock()
    nonisolated(unsafe) private var partidaConocida: Data?
    private var avisarPartida: (@MainActor () -> Void)?

    func alGuardarPartida(_ avisar: @escaping @MainActor () -> Void) { avisarPartida = avisar }

    /// Cada vez que el núcleo escribe la partida (el juego guardó, o Orbital la escribe al salir): si cambió, se avisa.
    private func vigilarPartida() {
        let url = juego.gameSaveURL
        partidaLock.withLock { partidaConocida = try? Data(contentsOf: url) }
        vista.emulatorCore?.saveHandler = { [weak self] _ in
            guard let self else { return }
            let nueva = Self.cuidarTamano(url, antes: self.partidaLock.withLock { self.partidaConocida })
            let cambio = self.partidaLock.withLock { () -> Bool in
                defer { if let nueva { self.partidaConocida = nueva } }
                return nueva != nil && nueva != self.partidaConocida
            }
            if cambio { DispatchQueue.main.async { MainActor.assumeIsolated { self.avisarPartida?() } } }
        }
    }

    /// Regla (14 dic 2026): una partida nunca se encoge al guardar. VBA-M sabe que un cartucho trae EEPROM de 8 KB (Kirby y
    /// la Amazing Mirror, por ejemplo) hasta que el juego la lee; si se escribe antes, salían 512 bytes y se perdía el resto
    /// de la partida que vino de la TV. Si el núcleo escribió menos, se completa con lo que ya había.
    nonisolated static func cuidarTamano(_ url: URL, antes: Data?) -> Data? {
        guard let ahora = try? Data(contentsOf: url) else { return nil }
        guard let antes, ahora.count < antes.count else { return ahora }
        let completa = ahora + antes.suffix(from: antes.startIndex + ahora.count)
        do { try completa.write(to: url, options: .atomic) } catch { return ahora }
        return completa
    }

    func terminar() {
        guard let core = vista.emulatorCore else { return }
        core.save()
        core.stop()
    }

    /// Guardar un momento sin trabar la pantalla: con el juego en pausa (desde la pausa de Orbital) el estado se escribe por
    /// detrás; corriendo, aquí mismo (el núcleo no se puede leer mientras avanza).
    func guardarEstadoPorDetras(_ url: URL, alTerminar: @escaping @MainActor (Bool) -> Void) {
        guard let core = vista.emulatorCore else { alTerminar(false); return }
        guard core.state == .paused else { alTerminar(guardarEstado(en: url)); return }
        DispatchQueue.global(qos: .userInitiated).async { [self] in
            let bien = Self.escribirEstado(core, en: url)
            DispatchQueue.main.async { MainActor.assumeIsolated { alTerminar(bien) } }
        }
    }

    /// E5: se escribe a un temporal y luego se cambia por el de antes de un golpe; si iOS cierra la app a la mitad queda el
    /// instante anterior entero, nunca uno a medias.
    func guardarEstado(en url: URL) -> Bool {
        guard let core = vista.emulatorCore else { return false }
        return Self.escribirEstado(core, en: url)
    }

    nonisolated private static func escribirEstado(_ core: EmulatorCore, en url: URL) -> Bool {
        let fm = FileManager.default
        try? fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let temporal = url.deletingLastPathComponent().appendingPathComponent(".\(UUID().uuidString).\(url.pathExtension)")
        let estado = core.saveSaveState(to: temporal)
        guard fm.fileExists(atPath: estado.fileURL.path) else { return false }
        do {
            if fm.fileExists(atPath: url.path) { _ = try fm.replaceItemAt(url, withItemAt: estado.fileURL) }
            else { try fm.moveItem(at: estado.fileURL, to: url) }
            return true
        } catch {
            try? fm.removeItem(at: estado.fileURL)
            return false
        }
    }

    /// Si el instante para seguir (`borrarSiFalla`) no se deja cargar (roto o de otra versión del núcleo) se borra: la próxima
    /// vez se abre la partida, sin tropezar otra vez con él. Un momento que guardaste tú nunca se borra solo (11 dic 2026: un
    /// error pasajero lo desaparecía sin avisar).
    func cargarEstado(de url: URL) -> Bool { cargarEstado(de: url, borrarSiFalla: false) }

    func cargarEstado(de url: URL, borrarSiFalla: Bool) -> Bool {
        guard let core = vista.emulatorCore, FileManager.default.fileExists(atPath: url.path) else { return false }
        do { try core.load(SaveState(fileURL: url, gameType: juego.type)); return true } catch {
            if borrarSiFalla { try? FileManager.default.removeItem(at: url) }
            return false
        }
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

    func continuarDesde(_ url: URL) { continuar = url }

    /// UJ-3: los botones de la pantalla como los dejaste en Orbital › Ajustes › Juegos.
    func ponerBotones(_ visibles: Bool, opacidad: Double, vibrar: Bool) {
        // Orbital los pone antes de mostrar el juego: los controles de DeltaCore nacen al cargar la vista (antes, un nil
        // que cerraba Orbital al tocar «Jugar»).
        vista.loadViewIfNeeded()
        vista.botonesVisibles = visibles
        vista.controllerView.alpha = CGFloat(min(1, max(0.2, opacidad)))
        vista.controllerView.isButtonHapticFeedbackEnabled = vibrar
        vista.controllerView.isThumbstickHapticFeedbackEnabled = vibrar
        vista.acomodarMandos()
    }

    /// PM1: sin sonido, el núcleo no le pasa audio a DeltaCore (su volumen lo decide DeltaCore cada vez que cambia algo, así
    /// que bajarlo no dura). DeltaCore lo vuelve a conectar al arrancar, por eso también se aplica en `alEmpezar`.
    private var sonido = true
    func ponerSonido(_ prendido: Bool) {
        sonido = prendido
        guard let core = vista.emulatorCore else { return }
        core.deltaCore.emulatorBridge.audioRenderer = prendido ? core.audioManager : nil
    }

    var acelerarAlSostener: Bool {
        get { vista.acelerarAlSostener }
        set { vista.acelerarAlSostener = newValue }
    }

    func alAcelerar(_ avisar: @escaping @MainActor (Double) -> Void) { vista.avisarAcelerar = avisar }

    func foto() -> UIImage? { vista.emulatorCore?.videoManager.snapshot() }

    /// DL-5: la piel de esta consola, o la estándar con nil.
    func ponerPiel(_ url: URL?) -> Bool {
        if let url {
            guard let piel = ControllerSkin(fileURL: url), piel.gameType == juego.type else { return false }
            vista.pielElegida = piel
        } else {
            vista.pielElegida = nil
        }
        vista.acomodarPiel()
        return true
    }

    /// DL-4: el formato por su nombre, como lo dice el núcleo de esta consola (`supportedCheatFormats`).
    func activarTruco(_ codigo: String, formato: String) -> Bool {
        trucos[codigo] = formato
        // Sin núcleo todavía, se guarda para cuando arranque (antes contaba como corriendo, fallaba y el truco se perdía).
        guard let core = vista.emulatorCore, core.state != .stopped else { return true }
        let bien = activar(codigo, formato: formato)
        if !bien { trucos[codigo] = nil }
        return bien
    }

    private func activar(_ codigo: String, formato: String) -> Bool {
        guard let core = vista.emulatorCore,
              let tipo = Delta.core(for: juego.type)?.supportedCheatFormats.first(where: { $0.name == formato })?.type
        else { return false }
        do { try core.activate(Cheat(code: codigo, type: tipo)); return true } catch { return false }
    }

    func desactivarTruco(_ codigo: String) {
        trucos[codigo] = nil
        guard let core = vista.emulatorCore,
              let tipo = Delta.core(for: juego.type)?.supportedCheatFormats.first?.type else { return }
        core.deactivate(Cheat(code: codigo, type: tipo))   // DeltaCore lo busca por el código
    }
}

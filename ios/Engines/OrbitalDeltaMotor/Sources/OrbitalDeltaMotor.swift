import UIKit
import AVFoundation
import Compression
import DeltaCore
import GBADeltaCore
import GBCDeltaCore
import MelonDSDeltaCore
import os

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

    /// La pausa de Orbital está puesta, o un momento se escribe: DeltaCore no reanuda el juego por su cuenta (al volver la
    /// app a estar activa, al cambiar el foco del teclado o con un toque), que si no corría debajo de la pausa (revisión del
    /// 14 dic 2026). DeltaCore pregunta desde su cola: se lee con candado.
    private let candadoDePausa = NSLock()
    nonisolated(unsafe) private var enPausaDeOrbital = false
    nonisolated(unsafe) var escribiendo: (@Sendable () -> Bool)?
    var pausaDeOrbital: Bool {
        get { candadoDePausa.withLock { enPausaDeOrbital } }
        set { candadoDePausa.withLock { enPausaDeOrbital = newValue } }
    }

    nonisolated func gameViewControllerShouldResumeEmulation(_ gameViewController: GameViewController) -> Bool {
        let pausa = candadoDePausa.withLock { enPausaDeOrbital }
        return ReanudarDelta.puede(pausado: gameViewController.emulatorCore?.state == .paused, pausaDeOrbital: pausa,
                                   escribiendo: escribiendo?() ?? false)
    }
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
        ponerOpacidad(acostado: traits.orientation == .landscape)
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
    /// «Qué tanto se ven» (JC-B, Fer, 15 dic 2026): acostado, los botones flotan sobre el juego y se ven así de fuerte; de pie
    /// van sobre el cuerpo de la consola, entero, porque esa transparencia lavaba su color.
    var opacidadAcostado: CGFloat = 1
    func ponerOpacidad(acostado: Bool) { controllerView.alpha = acostado ? opacidadAcostado : 1 }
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
        let momentos = momentos
        vista.escribiendo = { momentos.escribiendo }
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
            distinguirLoQueGuardaElJuego()
            if base.armar() { tomarBaseEnSilencio() }
        }
        vista.delegate = vista
        vista.game = juego
        vista.velocidadAlSostener = velocidadMaxima
        // Antes de que arranque el núcleo (lo crea `game`): así ninguna escritura de la partida pasa sin mirarse.
        vigilarPartida()
    }

    var pantalla: UIViewController { vista }
    /// La tarjeta de pausa: la única que bloquea a DeltaCore (`PausaDeOrbital`).
    func pausar() {
        vigia.tarjetaDePausa()   // antes de que la pausa escriba la partida
        pausa.tarjeta()
        vista.pausaDeOrbital = pausa.puesta
        vista.pauseEmulation()
    }
    /// En silencio (la app inactiva o en segundo plano, una llamada): se congela sin la marca, y DeltaCore lo sigue solo al
    /// volver (revisión del 14 dic 2026: las pausas en silencio bloqueaban el juego como si fueran la tarjeta).
    func congelar() { vista.pauseEmulation() }
    /// Cerrar la tarjeta (Seguir, Esc, tocar el juego, volver a un momento). Con un momento escribiéndose no espera: sigue en
    /// cuanto termina, salvo que hayas vuelto a pausar. Nunca queda congelado sin tarjeta.
    func seguir() {
        switch pausa.seguir(escribiendo: momentos.escribiendo) {
        case .ahora:
            vista.pausaDeOrbital = false
            _ = vista.resumeEmulation()
        case .alTerminar(let turno):
            momentos.porDetras({ true }, alTerminar: { [weak self] _ in
                DispatchQueue.main.async { MainActor.assumeIsolated { self?.siguioAlTerminar(turno) } }
            })
        }
    }
    private func siguioAlTerminar(_ turno: Int) {
        guard pausa.termino(turno: turno) else { return }
        vista.pausaDeOrbital = false
        _ = vista.resumeEmulation()
    }
    private var pausa = PausaDeOrbital()
    func guardar() {
        if momentos.despues({ vista.emulatorCore?.save(); return true }) != true { Self.log.error("Guardar: un momento seguía escribiéndose") }
    }
    private static let log = Logger(subsystem: "mx.iracheta.orbital", category: "motor-delta")

    /// Los momentos que se escriben por detrás, uno a la vez; seguir, salir, cargar y guardar esperan a lo pendiente
    /// (revisión del 14 dic 2026: DeltaCore no toma su candado al escribir un estado y chocaba con seguir o salir).
    private let momentos = FilaDeMomentos()

    // MARK: La partida del juego (Fer, 13 dic 2026: «no es claro el guardado», «no funciona con Kirby»)

    /// Lo que hay en el `.sav` (lo último que se escribió o se leyó): así se sabe si el juego guardó algo nuevo y nunca se
    /// escribe una partida más chica encima de una más grande.
    private var vigia = VigiaDePartida(conocida: nil, avisaElNucleo: false)
    private var avisarPartida: (@MainActor (Data) -> Void)?

    func alGuardarPartida(datos avisar: @escaping @MainActor (Data) -> Void) { avisarPartida = avisar }

    /// Cada vez que el núcleo escribe la partida (el juego guardó, o Orbital la escribe al salir): si cambió lo de adentro,
    /// se avisa con lo que quedó (en un juego nuevo, si no es un búfer vacío). Una EEPROM de 8 KB escrita como de 512 B se completa
    /// (`PartidaDelMotor.cuidarTamano`); si no se pudo escribir, lo conocido no baja.
    private func vigilarPartida() {
        let url = juego.gameSaveURL
        let gba = juego.type == .gba
        // Solo VBA-M (GBA) avisa cuando el juego guarda; Gambatte y melonDS, nunca (cuarta revisión del 14 dic 2026).
        let vigia = VigiaDePartida(conocida: try? Data(contentsOf: url), avisaElNucleo: gba)
        self.vigia = vigia
        // Completar la EEPROM y decidir si avisar no depende de `self`: DeltaCore puede escribir con el juego ya cerrado.
        vista.emulatorCore?.saveHandler = { [weak self] _ in
            guard let nueva = vigia.alEscribir(url, gba: gba, juegoPendiente: gba && Self.gbaTieneGuardadoPendiente()) else { return }
            DispatchQueue.main.async { MainActor.assumeIsolated { self?.avisarPartida?(nueva) } }
        }
    }

    /// Lo escribe el juego (DeltaCore avisa con `saveUpdateHandler`) o lo escribe Orbital al pausar, salir o con DeltaCore
    /// al irse la app: en un juego nuevo solo cuenta lo primero como «Partida guardada» (revisión del 14 dic 2026).
    /// DeltaCore pone su aviso al arrancar el núcleo (en su cola): se envuelve cuando ya corre. Solo en GBA: los otros
    /// núcleos nunca lo llaman.
    /// VBA-M cuenta 300 cuadros (unos 5 s) desde que el juego escribe hasta avisar (`systemSaveUpdateCounter`, en
    /// `system10Frames`); si Orbital pausa o sale antes, lo que escribe Orbital trae ese guardado y cuenta.
    nonisolated private static func gbaTieneGuardadoPendiente() -> Bool {
        guard let simbolo = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "systemSaveUpdateCounter") else { return false }
        return simbolo.assumingMemoryBound(to: Int32.self).pointee > 0
    }
    /// GB/GBC y DS con un juego nuevo: a los ~12 s de juego, la partida se escribe una vez en silencio y esa es la base (el
    /// juego ya puso su firma al arrancar). Solo avisa lo que cambie después (quinta revisión del 14 dic 2026: la primera
    /// pausa decía «Partida guardada» sin guardar). Un solo temporizador por apertura; solo con la app activa y el núcleo
    /// corriendo, y con `pause()` y `resume()` del núcleo, que guarda bajo su propio candado sin tocar la pausa de Orbital
    /// (sexta revisión del 14 dic 2026). Si no se puede, se intenta en un rato (`BaseEnSilencio`).
    private var base = BaseEnSilencio()
    private var temporizadorBase: DispatchWorkItem?
    private func tomarBaseEnSilencio(en segundos: TimeInterval = BaseEnSilencio.primera) {
        guard vigia.esperaBase else { return }
        temporizadorBase?.cancel()
        let item = DispatchWorkItem { [weak self] in MainActor.assumeIsolated { self?.sonoLaBase() } }
        temporizadorBase = item
        DispatchQueue.main.asyncAfter(deadline: .now() + segundos, execute: item)
    }
    private func sonoLaBase() {
        temporizadorBase = nil
        guard let core = vista.emulatorCore, core.state != .stopped else { return }
        switch BaseEnSilencio.paso(esperaBase: vigia.esperaBase, activa: UIApplication.shared.applicationState == .active,
                                   corriendo: core.state == .running, escribiendo: momentos.escribiendo) {
        case .nada: return
        case .reintentar: tomarBaseEnSilencio(en: BaseEnSilencio.reintento)
        // Por la fila de DeltaCore (séptima revisión del 14 dic 2026): pausar guarda bajo su candado y sigue igual que siempre.
        case .tomar: vigia.siguienteSinAviso { if vista.pauseEmulation() { _ = vista.resumeEmulation() } }
        }
    }
    private func distinguirLoQueGuardaElJuego(intento: Int = 0) {
        guard juego.type == .gba, let core = vista.emulatorCore else { return }
        guard core.state != .stopped else {
            if intento < 50 {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { [weak self] in
                    MainActor.assumeIsolated { self?.distinguirLoQueGuardaElJuego(intento: intento + 1) }
                }
            }
            return
        }
        let puente = core.deltaCore.emulatorBridge
        let delJuego = puente.saveUpdateHandler
        let vigia = self.vigia
        puente.saveUpdateHandler = { vigia.delJuego { delJuego?() } }
    }

    /// Salir: guarda la partida y para el núcleo. Si un momento sigue escribiéndose pasado el tope, el cierre se encola detrás
    /// de él (parar el núcleo a media escritura lo rompía) y la vista sale sin esperar; la partida queda en el iPhone al
    /// terminar y sube a la TV la próxima vez.
    func terminar() { terminar(despues: {}) }

    /// `despues`: cuando la partida ya quedó escrita (Orbital marca ahí su pausa rápida; octava revisión del 14 dic 2026).
    func terminar(despues: @escaping @MainActor () -> Void) {
        temporizadorBase?.cancel()
        guard let core = vista.emulatorCore else { despues(); return }
        // El juego y su vista siguen vivos hasta que el cierre encolado termina, aunque la pantalla ya se haya ido.
        if !momentos.cerrar(manteniendo: [self, vista], { core.save(); core.stop() },
                            alCerrar: { MainActor.assumeIsolated { despues() } }) {
            Self.log.error("Salir: un momento seguía escribiéndose; se cierra en cuanto termine")
        }
    }

    /// Guardar un momento sin trabar la pantalla: con el juego en pausa (desde la pausa de Orbital) el estado se escribe por
    /// detrás; corriendo, aquí mismo (el núcleo no se puede leer mientras avanza).
    func guardarEstadoPorDetras(_ url: URL, alTerminar: @escaping @MainActor (Bool) -> Void) {
        guard let core = vista.emulatorCore else { alTerminar(false); return }
        guard core.state == .paused else { alTerminar(guardarEstado(en: url)); return }
        momentos.porDetras({ Self.escribirEstado(core, en: url) }, alTerminar: { bien in
            DispatchQueue.main.async { MainActor.assumeIsolated { alTerminar(bien) } }
        })
    }

    /// E5: se escribe a un temporal y luego se cambia por el de antes de un golpe; si iOS cierra la app a la mitad queda el
    /// instante anterior entero, nunca uno a medias.
    func guardarEstado(en url: URL) -> Bool {
        guard let core = vista.emulatorCore else { return false }
        return momentos.despues { Self.escribirEstado(core, en: url) } ?? false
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
        guard let core = vista.emulatorCore, FileManager.default.fileExists(atPath: url.path),
              momentos.esperar(tope: .now() + FilaDeMomentos.tope) else { return false }
        do { try core.load(SaveState(fileURL: url, gameType: juego.type)); return true } catch {
            if borrarSiFalla {   // el estado y su huella (octava revisión del 14 dic 2026)
                try? FileManager.default.removeItem(at: url)
                try? FileManager.default.removeItem(at: url.deletingPathExtension().appendingPathExtension(PartidaDelMotor.extensionDeHuella))
            }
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
        vista.controllerView.isButtonHapticFeedbackEnabled = vibrar
        vista.controllerView.isThumbstickHapticFeedbackEnabled = vibrar
        vista.opacidadAcostado = CGFloat(min(1, max(0.2, opacidad)))
        vista.ponerOpacidad(acostado: vista.view.bounds.width > vista.view.bounds.height)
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

import CoreHaptics
import GameController
import OrbitalCore
import OrbitalPartidas
import SwiftUI

/// ¿Hay un mando conectado (tu GameSir por Bluetooth)? Con mando no hay botones en la pantalla; si se desconecta, aparecen
/// solos (E2-A). En Debug, `-demo-game-pad` finge uno para las capturas.
///
/// Un solo criterio de «mando» para la ficha, Ajustes y la piel (10 dic 2026: antes la ficha contaba cualquier
/// `extendedGamepad` y la piel solo los MFi, y podían contradecirse): un `GCController` con `extendedGamepad` que no sea
/// una foto (`isSnapshot`). Cada mando recibe su número de jugador en el orden en que se conectó, para que dos mandos no
/// muevan los dos al jugador 1.
@MainActor @Observable
final class GamePads {
    private(set) var connected = false
    /// El nombre del mando («GameSir-T4»), para la ficha y Ajustes › Juegos.
    private(set) var name: String?
    /// Cuántos mandos hay (el multijugador local lo necesita; la ficha dice «2 mandos»).
    private(set) var count = 0
    @ObservationIgnored private var watchers: [NSObjectProtocol] = []

    init() {
        refresh()
        let center = NotificationCenter.default
        for note in [Notification.Name.GCControllerDidConnect, .GCControllerDidDisconnect] {
            watchers.append(center.addObserver(forName: note, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.refresh() }
            })
        }
    }

    isolated deinit { watchers.forEach(NotificationCenter.default.removeObserver) }

    /// Si la piel del juego de dentro está escondida por un mando, con el mismo criterio del motor (`acomodarMandos` de
    /// OrbitalDeltaMotor: un mando de verdad la esconde salvo con `-demo-skin`). En el modo demo `connected` lo dice la
    /// bandera, pero el simulador trae su propio mando («Gamepad») y el motor esconde la piel: sin esto no quedaba ningún
    /// botón de Orbital a la vista (14 dic 2026).
    var hidesSkin: Bool {
        if connected { return !Demo.has("-demo-skin") }
        return Demo.isOn && !Demo.has("-demo-skin") && !Self.pads.isEmpty
    }

    /// Los mandos de verdad, en orden de jugador.
    static var pads: [GCController] { GCController.controllers().filter { $0.extendedGamepad != nil && !$0.isSnapshot } }

    private func refresh() {
        #if DEBUG
        // En el modo demo manda la bandera: el simulador ve el mando conectado a la Mac.
        if Demo.isOn { connected = Demo.has("-demo-game-pad"); name = connected ? "GameSir" : nil; count = connected ? 1 : 0; return }
        #endif
        let pads = Self.assignPlayers()
        connected = !pads.isEmpty
        count = pads.count
        name = pads.first?.vendorName
    }

    /// Reparte los números de jugador en orden de conexión (lo usa también el juego, aunque no haya un `GamePads` vivo).
    @discardableResult static func assignPlayers() -> [GCController] {
        let pads = pads
        let indexes: [GCControllerPlayerIndex] = [.index1, .index2, .index3, .index4]
        // Quien ya tenía número lo conserva (antes, al conectar un segundo mando, el jugador 1 podía pasar a ser el 2 a media
        // partida); los nuevos toman el primer número libre.
        var libres = indexes.filter { i in !pads.contains { $0.playerIndex == i } }
        for pad in pads where !indexes.contains(pad.playerIndex) {
            pad.playerIndex = libres.isEmpty ? .indexUnset : libres.removeFirst()
        }
        // Si se fue el jugador 1, el mando que queda con el número más bajo pasa a ser el 1 (antes nadie lo era hasta
        // reiniciar, y en un juego de uno no respondía nada).
        if !pads.isEmpty, !pads.contains(where: { $0.playerIndex == .index1 }),
           let next = pads.filter({ $0.playerIndex != .indexUnset }).min(by: { $0.playerIndex.rawValue < $1.playerIndex.rawValue }) ?? pads.first {
            next.playerIndex = .index1
        }
        return pads
    }

    /// El botón de inicio del mando (el del logotipo) abre la pausa del juego, como el botoncito y como en las apps de consola
    /// (Fer, 13 dic 2026: «que le piques y te saque el menú de pausa»). Devuelve el dibujo del botón para el aviso («pica ⌂»);
    /// nil si el mando no trae ese botón.
    ///
    /// Con Xbox, PlayStation o Switch Pro ya es el «menú» de Delta (la pausa; sostenido, acelerar): no se vigila, porque el
    /// mismo apretón pausaba y salía del juego a la vez (revisión del 13 dic 2026). Con los MFi (GameSir, Backbone…) Delta no
    /// lo usa: lo mira `VigiaDeInicio` (OrbitalPartidas), que no depende del manejador que el motor pisaba. El vigía es uno
    /// para todos los mandos y decide por cada uno en cada vuelta (revisión del 14 dic 2026: con uno de Xbox y uno MFi a la
    /// vez tomaba los dos, y si el primero era de Xbox no se creaba y el MFi no hacía nada).
    @discardableResult static func onHome(_ pad: GCController, pause: @escaping @MainActor () -> Void) -> String? {
        guard let home = pad.extendedGamepad?.buttonHome else { return nil }
        if homeWatch == nil {
            homeWatch = VigiaDeInicio(toma: { !InsideGame.deltaUsesHome(productCategory: $0) }, alApretar: pause)
        }
        return home.sfSymbolsName ?? "house.circle"
    }

    /// Al salir del juego: deja de mirar el botón de inicio y vuelve a ser de iOS, haya o no mandos conectados (antes, si el
    /// mando se desconectaba antes de salir, el vigía seguía vivo).
    static func stopHome() {
        homeWatch?.soltar()
        homeWatch = nil
    }

    /// Quien mira el botón de inicio mientras hay un juego abierto dentro de Orbital (uno solo para todos los mandos).
    private static var homeWatch: VigiaDeInicio?

    /// El mando del jugador 1 (la vibración y la luz van a él, no al primero que conoce iOS).
    static var playerOne: GCController? { pads.first { $0.playerIndex == .index1 } ?? pads.first }

    // MARK: - Lo que el mando te devuelve

    enum Pulse { case pause, resume, saved, connected }

    /// Un golpe corto en el mando (si vibra): al pausar, al seguir, al guardar un momento. Nunca mientras juegas: el juego
    /// manda su propia vibración. Sin mando, nada (el iPhone no vibra mientras juegas, como el reproductor).
    @MainActor private static var vivos: [ObjectIdentifier: CHHapticEngine] = [:]

    @MainActor static func rumble(_ pulse: Pulse) {
        guard let pad = playerOne, let haptics = pad.haptics,
              let engine = haptics.createEngine(withLocality: .default) else { return }
        let (intensity, length): (Float, TimeInterval) = switch pulse {
        case .pause: (0.6, 0.08)
        case .resume: (0.4, 0.05)
        case .saved: (0.8, 0.12)
        case .connected: (1.0, 0.18)
        }
        // El motor se guarda mientras vibra: si se soltaba al salir de la función, el golpe a veces no llegaba.
        vivos[ObjectIdentifier(engine)] = engine
        play(engine, intensity: intensity, length: length)
    }

    /// Se arma fuera de la pantalla: el aviso de «terminó» llega por el hilo de la vibración, y un cierre escrito dentro
    /// de `rumble` (que corre en la pantalla) tronaba al llegar (la 3934, 15 dic 2026: Fer tocó Orbital en Game Boy
    /// Advance con el mando conectado y la app se cerró). Regla «Las respuestas del sistema se arman fuera de la pantalla».
    nonisolated private static func play(_ engine: CHHapticEngine, intensity: Float, length: TimeInterval) {
        let id = ObjectIdentifier(engine)
        do {
            try engine.start()
            let event = CHHapticEvent(eventType: .hapticContinuous,
                                      parameters: [CHHapticEventParameter(parameterID: .hapticIntensity, value: intensity)],
                                      relativeTime: 0, duration: length)
            let player = try engine.makePlayer(with: CHHapticPattern(events: [event], parameters: []))
            engine.notifyWhenPlayersFinished { _ in
                Task { @MainActor in vivos[id] = nil }
                return .stopEngine
            }
            try player.start(atTime: CHHapticTimeImmediate)
        } catch {
            engine.stop()
            Task { @MainActor in vivos[id] = nil }
        }
    }

    /// La luz del mando (DualSense, DualShock) con el color del arte del juego; al salir vuelve a la de Orbital.
    static func light(_ color: UIColor?) {
        guard let light = playerOne?.light else { return }
        light.color = GCColor(luz: color ?? UIColor(DS.accent))
    }
}

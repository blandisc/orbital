import Foundation
import OrbitalCore
import UIKit

/// Los motores de juego que vienen dentro de la app (DL-A). No se enlazan: el paso «Motores de juego dentro» de project.yml
/// los copia a `Frameworks/` solo en Ultra y en el iPhone, y aquí se cargan la primera vez que hacen falta. Sin el motor
/// (Plus, App Store, la Mac, la CI) `delta` es nil y «Jugar» abre la app Delta, como antes.
@MainActor enum InsideEngines {
    /// En qué quedó la carga, para el diagnóstico de Ajustes › Juegos.
    enum State: Equatable { case notIncluded, ready(String), failed(String) }

    private static var loaded: (motor: OrbitalMotorJuego?, state: State)?

    static var delta: OrbitalMotorJuego? { load().motor }
    static var state: State { load().state }

    /// Las consolas que abre el motor de Delta, sin cargarlo (R1: la ficha preguntaba esto al pintarse y cargaba 40 MB de
    /// motor). Debe ser igual a su `consolas` (`OrbitalDeltaMotor.swift`); DesignRulesTests lo compara.
    static let deltaConsoles: Set<String> = ["gb", "gbc", "gba", "nds"]

    /// Las consolas que abre el motor si viene en la app (vacío sin motor). Mirar que venga no lo carga.
    static var consoles: Set<String> { included("OrbitalDeltaMotor") ? deltaConsoles : [] }

    private static var present: [String: Bool] = [:]
    private static func included(_ name: String) -> Bool {
        if let known = present[name] { return known }
        let found = frameworkURL(name).map { FileManager.default.fileExists(atPath: $0.path) } ?? false
        present[name] = found
        return found
    }

    /// La piel de Orbital de una consola, la que trae el motor (JC2-A la usa de base para acomodar los botones).
    static func standardSkin(console: String) -> URL? {
        frameworkURL("OrbitalDeltaMotor")?.appendingPathComponent("Orbital-\(InsideSkins.skinConsole(console)).deltaskin")
    }

    /// La piel estándar de Delta de la que sale la de Orbital: el editor dibuja desde ella, como el script de la Mac.
    static func drawingSkin(console: String) -> URL? {
        let core = ["gba": "GBADeltaCore", "gbc": "GBCDeltaCore", "nds": "MelonDSDeltaCore"][InsideSkins.skinConsole(console)]
        return core.flatMap { frameworkURL($0) }?.appendingPathComponent("Standard.deltaskin")
    }

    private static func frameworkURL(_ name: String) -> URL? {
        guard Edition.bundled() == .ultra, !ProcessInfo.onMac else { return nil }
        return Bundle.main.privateFrameworksURL?.appendingPathComponent("\(name).framework")
    }

    /// Carga el código del motor por detrás (al tocar «Jugar», mientras llega la partida): así crear su clase principal
    /// en el hilo principal ya no espera a leer el framework del disco.
    static func preload(_ name: String = "OrbitalDeltaMotor") async {
        guard principals[name] == nil, let url = frameworkURL(name) else { return }
        await loadBundle(url)
    }

    /// Lee el framework del disco fuera del hilo principal.
    @concurrent nonisolated private static func loadBundle(_ url: URL) async { _ = Bundle(url: url)?.load() }

    static func plays(_ phone: PhoneGame, console: String) -> Bool {
        InsideGame.plays(engine: phone.engine.id, console: console, edition: Edition.bundled(),
                         catalyst: ProcessInfo.onMac, motorConsoles: consoles)
    }

    private static func load() -> (motor: OrbitalMotorJuego?, state: State) {
        if let loaded { return loaded }
        let result = attempt()
        loaded = result
        return result
    }

    private static func attempt() -> (motor: OrbitalMotorJuego?, state: State) {
        switch principal(of: "OrbitalDeltaMotor") {
        case .none: return (nil, .notIncluded)
        case .failure(.failed(let why)): return (nil, .failed(why))
        case .success(let object):
            guard let motor = object as? OrbitalMotorJuego else { return (nil, .failed("El motor no trae el contrato de Orbital")) }
            return (motor, .ready(motor.version))
        }
    }

    enum LoadError: Error { case failed(String) }

    /// El registro de motores (uno solo para todos): carga `Frameworks/<nombre>.framework` y crea su clase principal. Nil si
    /// no viene en esta app (otra edición, la Mac, sin armar); cada motor castea a su propio contrato `@objc`
    /// (`OrbitalMotorJuego` para los de juego; JT-B agrega el suyo). Se carga una vez por proceso.
    static func principal(of name: String) -> Result<NSObject, LoadError>? {
        if let cached = principals[name] { return cached }
        guard let dir = frameworkURL(name), let bundle = Bundle(url: dir) else { return nil }
        let result: Result<NSObject, LoadError>
        do {
            try bundle.loadAndReturnError()
            if let type = bundle.principalClass as? NSObject.Type { result = .success(type.init()) }
            else { result = .failure(.failed("\(name) no trae clase principal")) }
        } catch { result = .failure(.failed(error.localizedDescription)) }
        principals[name] = result
        return result
    }

    private static var principals: [String: Result<NSObject, LoadError>] = [:]
}

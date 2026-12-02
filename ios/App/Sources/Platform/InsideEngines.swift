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

    /// Las consolas que abre el motor cargado (vacío sin motor).
    static var consoles: Set<String> { Set(delta?.consolas ?? []) }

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
        guard Edition.bundled() == .ultra, !ProcessInfo.onMac,
              let dir = Bundle.main.privateFrameworksURL?.appendingPathComponent("\(name).framework"),
              let bundle = Bundle(url: dir) else { return nil }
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

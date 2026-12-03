import Foundation
import OrbitalCore
import os
import UIKit

/// JT-B: abrir una app de consola (DukeX) ya con el modo rápido, sin pasar por StikDebug. El motor OrbitalJIT (solo en Ultra y
/// en el iPhone, lo carga `InsideEngines`) la abre en pausa con `ORBITAL_JUGAR=1`, se le pega como depurador y la atiende
/// hasta que se suelta (~20 s con DukeX). La app, al ver la variable, toma el pedido del buzón y abre el juego. Mientras,
/// Orbital queda atrás: lo sostiene una tarea de segundo plano (unos 30 s).
/// `-demo-jit ok|sin-vpn|tiempo` finge el motor en el simulador para el telón y sus pruebas.
@MainActor enum RapidLaunch {
    enum Outcome: Equatable {
        /// La app quedó lista con el juego.
        case ready
        /// No llegó a abrirla (sin VPN, emparejamiento, motor): se sigue como antes, con StikDebug.
        case fallback(String)
        /// La abrió pero no terminó (tiempo, se cerró): la app quedó a medias; el telón lo dice al volver.
        case failed(String)
    }

    static var engine: OrbitalModoRapido? {
        guard case .success(let object)? = InsideEngines.principal(of: "OrbitalJIT") else { return nil }
        return object as? OrbitalModoRapido
    }

    /// Si este juego se abre con el modo rápido de Orbital: su app lo admite, el motor vino y el modo rápido está listo.
    static func applies(_ phone: PhoneGame) async -> Bool {
        // Un solo camino para todas: lo decide el motor (necesita el modo rápido y su app ya lee `ORBITAL_JUGAR`), no una
        // rama por consola.
        guard phone.engine.needsJIT, phone.engine.rapidBundleID != nil else { return false }
        if Demo.value(after: "-demo-jit") != nil { return true }
        guard engine != nil else { return false }
        return await RapidModeProbe.state() == .ready
    }

    static func prepare(_ phone: PhoneGame) async -> Outcome {
        if let demo = Demo.value(after: "-demo-jit") { return await fake(demo) }
        guard let bundle = phone.engine.rapidBundleID, let engine, let pairing = RapidMode.pairingFile() else {
            return .fallback("fallo: sin motor o sin emparejamiento")
        }
        let opened = OSAllocatedUnfairLock(initialState: false)
        keep = UIApplication.shared.beginBackgroundTask(withName: "orbital.modoRapido") { endKeep() }
        defer { endKeep() }
        let error: String? = await withCheckedContinuation { done in
            engine.preparar(bundleID: bundle, entorno: ["ORBITAL_JUGAR": "1"], emparejamiento: pairing, tope: 90,
                            paso: { @Sendable paso in if paso == "abierta" { opened.withLock { $0 = true } } },
                            terminado: { @Sendable error in done.resume(returning: error) })
        }
        guard let error else { return .ready }
        return opened.withLock { $0 } ? .failed(error) : .fallback(error)
    }

    private static func fake(_ demo: String) async -> Outcome {
        do { try await Task.sleep(for: .seconds(2)) } catch { return .fallback("cancelado") }
        switch demo {
        case "sin-vpn": return .fallback("sin-vpn")
        case "tiempo": return .failed("tiempo")
        default: return .ready
        }
    }

    /// La tarea de segundo plano que sostiene a Orbital mientras la app de consola se prepara al frente.
    private static var keep = UIBackgroundTaskIdentifier.invalid

    private static func endKeep() {
        guard keep != .invalid else { return }
        UIApplication.shared.endBackgroundTask(keep)
        keep = .invalid
    }
}

import Foundation
import OrbitalAddons
import OrbitalCore
import OrbitalPartidas
import os
import UIKit

/// JT-B: abrir una app de consola (DukeX) ya con el modo rápido, sin pasar por StikDebug. El motor OrbitalJIT (solo en Ultra y
/// en el iPhone, lo carga `InsideEngines`) la abre en marcha con `ORBITAL_JUGAR=1`, se le pega como depurador y la atiende
/// hasta que se suelta (~20 s con DukeX). La app, al ver la variable, toma el pedido del buzón y abre el juego. Mientras,
/// Orbital queda atrás: lo sostiene una tarea de segundo plano (unos 30 s).
///
/// Un juego nunca deja la pantalla negra esperando (3 dic 2026; la 3004 abría en pausa y colgó el iPhone de Fer): solo se usa
/// un motor con vigilante (5 s sin respuesta del depurador y cierra la app), Orbital no espera al motor más de su tope y,
/// si algo falla, dice «No se pudo activar el modo rápido; abriendo como antes» y abre por StikDebug. Hoy va por aquí solo
/// DukeX (`GameEngine.rapidBundleID`, probada en el iPhone de Fer el 3 dic); otra app, solo tras probarla igual. `RapidLaunchGuardTests` lo cuida.
/// `-demo-jit ok|sin-vpn|tiempo|vigilante` finge el motor en el simulador (con cualquier app que necesite el modo rápido).
@MainActor enum RapidLaunch {
    enum Outcome: Equatable {
        /// La app quedó lista con el juego.
        case ready
        /// No quedó (sin VPN, emparejamiento, el vigilante la cerró, tiempo): el telón lo dice y se abre como antes, con StikDebug.
        case fallback(String)
    }

    /// El vigilante más largo que se acepta: más que esto, la pantalla se queda demasiado tiempo esperando.
    nonisolated static let longestWatch: TimeInterval = 5
    /// Lo más que Orbital espera al motor; pasado esto sigue como antes aunque el motor no haya contestado.
    nonisolated static let longestWait: TimeInterval = 90

    /// El motor, solo si trae vigilante (`watched`): uno sin él podría dejar la app detenida al frente.
    static var engine: OrbitalModoRapido? {
        guard case .success(let object)? = InsideEngines.principal(of: "OrbitalJIT"),
              let engine = object as? OrbitalModoRapido, watched(engine.vigilante) else { return nil }
        return engine
    }

    /// Si el vigilante del motor cuida la pantalla: existe y corta en 5 s o menos.
    nonisolated static func watched(_ seconds: TimeInterval?) -> Bool {
        guard let seconds else { return false }
        return seconds > 0 && seconds <= longestWatch
    }

    /// Si este juego se abre con el modo rápido de Orbital: su app lo admite, el motor vino y el modo rápido está listo.
    static func applies(_ phone: PhoneGame) async -> Bool {
        // Un solo camino para todas: lo decide el motor (necesita el modo rápido y su app ya lee `ORBITAL_JUGAR`), no una
        // rama por consola.
        guard phone.engine.needsJIT else { return false }
        if Demo.value(after: "-demo-jit") != nil { return true }
        guard phone.engine.rapidBundleID != nil else { return false }
        guard engine != nil else { return false }
        return await RapidModeProbe.state() == .ready
    }

    /// El paso con que el motor avisa que va a abrir la app otra vez (no se soltó): el pedido vuelve al buzón antes, porque la
    /// app lo tomó la primera vez y la segunda abría sin saber qué juego (revisión del 14 dic 2026).
    nonisolated static let reopenStep = "reabrir"

    /// Hay una preparación del motor en curso. El motor no se puede detener: si cerraste el telón y volviste a picar «Jugar»,
    /// la nueva espera a que la anterior termine (revisión del 15 dic 2026: corrían dos a la vez y se pisaban la app).
    private(set) static var busy = false

    /// `request`: el pedido que se dejó en el buzón (vuelve a dejarse si el motor reabre la app).
    static func prepare(_ phone: PhoneGame, request: PedidoDeJuego?) async -> Outcome {
        let waitUntil = ContinuousClock.now + .seconds(longestWait)
        while busy {
            guard !Task.isCancelled, ContinuousClock.now < waitUntil else { return .fallback("ocupado") }
            guard await Task.nap(for: .milliseconds(200)) else { return .fallback("cancelado") }
        }
        busy = true
        defer { busy = false }
        if let demo = Demo.value(after: "-demo-jit") { return await fake(demo) }
        guard let bundle = phone.engine.rapidBundleID, let engine, let pairing = RapidMode.pairingFile() else {
            return .fallback("fallo: sin motor o sin emparejamiento")
        }
        await DeveloperImage.ensure()   // tras un reinicio el motor la monta; si falta, la baja aquí (una vez, ~20 MB)
        // Cada preparación tiene su propia tarea (antes una sola compartida: la segunda pisaba la primera y nunca se cerraba).
        let tarea = TareaDeFondo(nombre: "orbital.modoRapido")
        // VP-2: sin VPN prendida, Orbital prende la suya solo mientras prepara el juego (ya no hace falta LocalDevVPN).
        let ownTunnel = !RapidModeProbe.vpnUp() && LocalTunnel.available
        trace("inicio \(bundle) vpn-ajena=\(RapidModeProbe.vpnUp()) vpn-propia=\(ownTunnel)")
        // La configuración tiene que existir de antes: si no, iOS pregunta en pleno telón (ver `LocalTunnel.install`).
        if ownTunnel, !(await LocalTunnel.installed()) { trace("VPN de Orbital sin instalar"); tarea.terminar(); return .fallback("sin-vpn") }
        if ownTunnel, !(await LocalTunnel.up()) { trace("la VPN de Orbital no prendió"); tarea.terminar(); return .fallback("sin-vpn") }
        if ownTunnel { trace("VPN de Orbital prendida") }
        // Se apaga al terminar, ya con el juego abierto; `up()` espera si la encuentra apagándose (antes chocaban).
        // La tarea de fondo dura hasta que la VPN quedó apagada: si iOS suspendía antes, la VPN de Orbital se quedaba prendida
        // y la siguiente vez parecía ajena (y ya no se apagaba).
        defer { Task { if ownTunnel { await LocalTunnel.down() }; tarea.terminar() } }
        // Si la app sabe latir, el motor confirma con su latido que de verdad siguió tras soltarla (revisión del 14 dic 2026).
        var environment = ["ORBITAL_JUGAR": "1"]
        let motor = phone.engine.id
        if MotorInfo.leer(motor: motor)?.sabe("latido") == true, let beat = LatidoDeApp.ruta(motor: motor) {
            environment[LatidoDeApp.variable] = beat
        }
        // Cerraste el telón mientras tanto (15 dic 2026): el motor no se puede detener, pero el pedido se quita del buzón y ya
        // no se vuelve a dejar al reabrir; la app que abra de todos modos no arranca el juego y regresa sola a Orbital.
        let cancelled = OSAllocatedUnfairLock(initialState: false)
        let answered = OSAllocatedUnfairLock(initialState: false)
        let timer = OSAllocatedUnfairLock<Task<Void, Never>?>(initialState: nil)
        defer { timer.withLock { $0?.cancel() } }   // el motor contestó: el reloj de los 90 s ya no hace falta
        let error: String? = await withTaskCancellationHandler { await withCheckedContinuation { done in
            @Sendable func finish(_ error: String?) {
                guard answered.withLock({ was in defer { was = true }; return !was }) else { return }
                done.resume(returning: error)
            }
            engine.preparar(bundleID: bundle, entorno: environment, emparejamiento: pairing, tope: longestWait - 10,
                            paso: { @Sendable paso in
                                // En el hilo del motor y antes de que reabra: el pedido tiene que estar cuando la app lo busque.
                                // Bajo el mismo candado que cerrar el telón: o se deja antes de cerrar (y cerrar lo quita) o no
                                // se deja; nunca reaparece después.
                                if paso == reopenStep, let request {
                                    cancelled.withLock { was in if !was { try? Buzon.dejar(request, motor: motor) } }
                                }
                                Task { @MainActor in trace("paso \(paso)") }
                            },
                            terminado: { @Sendable error in Task { @MainActor in trace("terminó \(error ?? "bien")") }; finish(error) })
            // Si el motor nunca contesta, Orbital no se queda esperando: sigue como antes.
            timer.withLock { $0 = Task { @MainActor in
                do { try await Task.sleep(for: .seconds(longestWait)) } catch { return }
                trace("se acabó el tiempo"); finish("tiempo")
            } }
        } } onCancel: {
            cancelled.withLock { was in was = true; Buzon.quitar(motor: motor) }
        }
        guard let error else { return .ready }
        return .fallback(error)
    }

    /// Rastro del modo rápido (`Library/Caches/modo-rapido.log`; se lee desde la Mac con `devicectl`). Se recorta a 64 KB.
    static func trace(_ text: String) {
        guard let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first else { return }
        let file = caches.appendingPathComponent("modo-rapido.log")
        if let size = (try? file.resourceValues(forKeys: [.fileSizeKey]))?.fileSize, size > 64 << 10 { try? FileManager.default.removeItem(at: file) }
        let line = Data("\(ISODates.string(Date())) \(text)\n".utf8)
        if let handle = try? FileHandle(forWritingTo: file) { _ = try? handle.seekToEnd(); try? handle.write(contentsOf: line); try? handle.close() }
        else { try? line.write(to: file) }
    }

    private static func fake(_ demo: String) async -> Outcome {
        do { try await Task.sleep(for: .seconds(2)) } catch { return .fallback("cancelado") }
        switch demo {
        case "ok": return .ready
        default: return .fallback(demo)   // sin-vpn, tiempo, vigilante…
        }
    }

}

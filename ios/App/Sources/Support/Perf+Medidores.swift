import SwiftUI
import Darwin
import os
import Synchronization
import OrbitalCore

#if DEBUG
/// Cuánto se traba el hilo de la pantalla, aunque la ventana esté tapada (ahí la Mac no dibuja y no hay cuadros que contar):
/// desde otro hilo le pide algo cada 8 ms y mide cuánto tarda en atenderlo. `worst`: la traba más larga (ms); `total`: lo que
/// sumaron las trabas de más de 50 ms; `lastBlock`: cuándo fue la última de más de 50 ms.
final class MainPing: Sendable {
    private struct State { var running = true, worst = 0.0, total = 0.0, last: CFTimeInterval = 0 }
    private let state = Mutex(State())
    var worst: Double { state.withLock { $0.worst } }
    var total: Double { state.withLock { $0.total } }
    var lastBlock: CFTimeInterval { state.withLock { $0.last } }

    func start() {
        Thread.detachNewThread { [self] in
            while state.withLock({ $0.running }) {
                let t = CACurrentMediaTime()
                DispatchQueue.main.sync {}
                let ms = (CACurrentMediaTime() - t) * 1000
                state.withLock {
                    $0.worst = max($0.worst, ms)
                    if ms > 50 { $0.total += ms; $0.last = CACurrentMediaTime() }
                }
                Thread.sleep(forTimeInterval: 0.008)
            }
        }
    }

    func stop() { state.withLock { $0.running = false } }
}

/// Cuántas imágenes de la red faltan y cuándo llegó la última (para `MacSelfCheck.load`).
@MainActor enum ImageWait {
    static var pending = 0, arrived = 0
    static var lastArrival: CFTimeInterval = 0
    static func reset() { arrived = 0; lastArrival = 0 }
    static func begin() { pending += 1 }
    static func end(_ got: Bool) { pending = max(0, pending - 1); if got { arrived += 1; lastArrival = CACurrentMediaTime() } }
}

/// Cuenta los cuadros de la pantalla: el más largo y cuánto se atrasaron (más de cuadro y medio). `step` mueve algo en cada
/// cuadro (de 0 a 1 en 6 s), como un dedo que desplaza.
@MainActor final class FrameMeter: NSObject {
    struct Result { let worst: Double; let lostPerSecond: Double; var frames = 0 }
    /// Cuándo fue el último cuadro atrasado (`CACurrentMediaTime`), o 0.
    private(set) var lastLongFrame: CFTimeInterval = 0
    private var link: CADisplayLink?, first: CFTimeInterval = 0, last: CFTimeInterval = 0
    private var worst: CFTimeInterval = 0, lost: CFTimeInterval = 0, frames = 0
    private var step: ((Double) -> Void)?

    func start(step: ((Double) -> Void)? = nil) {
        self.step = step
        let link = CADisplayLink(target: self, selector: #selector(tick(_:)))
        link.add(to: .main, forMode: .common)
        self.link = link
    }

    @objc private func tick(_ link: CADisplayLink) {
        if first == 0 { first = link.timestamp }
        if last > 0 {
            let gap = link.timestamp - last
            worst = max(worst, gap)
            lost += max(0, gap - link.duration * 1.5)
            if gap > link.duration * 2.5 { lastLongFrame = CACurrentMediaTime() }
        }
        last = link.timestamp
        frames += 1
        step?(min(1, (link.timestamp - first) / 6))
    }

    func stop() -> Result {
        link?.invalidate(); link = nil
        let span = max(0.001, last - first)
        return Result(worst: worst * 1000, lostPerSecond: lost * 1000 / span, frames: frames)
    }
}
#endif

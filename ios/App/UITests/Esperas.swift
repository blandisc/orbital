import XCTest

/// Esperar a que aparezca lo que importa, no un tiempo fijo (PR4-B, 15 dic 2026: las esperas fijas sumaban ~24 min).
/// Una espera fija (`sleep(`, `Thread.sleep`, `usleep(`) solo se queda si la prueba de verdad mide un tiempo (p. ej. «el aviso
/// se esconde a los 3 s», «la ruleta gira cada 30 s») y lleva la marca `espera-fija: <porqué>` en el mismo renglón.
/// `UITestFixedWaitTests` (OrbitalCore) falla si vuelve una sin la marca.

/// Revisa `check` cada décima de segundo hasta que sea verdad o se acabe `timeout`. Devuelve si llegó a tiempo.
@discardableResult
func waitUntil(_ timeout: TimeInterval = 5, _ check: () -> Bool) -> Bool {
    let end = Date().addingTimeInterval(timeout)
    while Date() < end {
        if check() { return true }
        RunLoop.current.run(until: Date().addingTimeInterval(0.1))
    }
    return check()
}

extension XCUIElement {
    /// Espera a que exista y se pueda tocar.
    @discardableResult
    func waitForHittable(timeout: TimeInterval = 5) -> Bool {
        waitUntil(timeout) { self.exists && self.isHittable }
    }

    /// Espera a que deje de moverse: el mismo marco en dos vistazos seguidos (un cuarto de segundo entre uno y otro).
    @discardableResult
    func waitForStillFrame(timeout: TimeInterval = 5) -> Bool {
        var last = CGRect.null
        let end = Date().addingTimeInterval(timeout)
        while Date() < end {
            let now = exists ? frame : .null
            if !now.isNull, now == last { return true }
            last = now
            RunLoop.current.run(until: Date().addingTimeInterval(0.25))
        }
        return false
    }

    /// Espera a que se vaya (deje de existir).
    @discardableResult
    func waitForDisappearance(timeout: TimeInterval = 5) -> Bool {
        waitUntil(timeout) { !self.exists }
    }
}

extension XCUIApplication {
    /// Espera a que la pantalla deje de cambiar: el árbol (cuántos elementos y cuáles) igual en dos vistazos seguidos, con
    /// algo a la vista. Para después de abrir la app o de cambiar de pantalla cuando no hay un elemento único que esperar.
    @discardableResult
    func waitForSettled(timeout: TimeInterval = 15) -> Bool {
        func signature() -> String {
            guard let root = try? snapshot() else { return "" }
            var count = 0, ids = ""
            func walk(_ e: XCUIElementSnapshot) { count += 1; if count < 400 { ids += e.identifier + e.label.prefix(8) }; e.children.forEach(walk) }
            walk(root)
            return count > 8 ? "\(count)|\(ids.hashValue)" : ""
        }
        let end = Date().addingTimeInterval(timeout)
        var last = signature()
        while Date() < end {
            RunLoop.current.run(until: Date().addingTimeInterval(0.4))
            let now = signature()
            if !now.isEmpty, now == last { return true }
            last = now
        }
        return false
    }
}

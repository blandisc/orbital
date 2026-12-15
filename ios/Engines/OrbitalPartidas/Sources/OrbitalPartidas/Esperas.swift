import Foundation

/// Una respuesta que llega una sola vez y nunca se espera para siempre: pasado el tope, o si quien pregunta ya no la
/// necesita (la tarea se cancela: `detener`, `alSalir`), nil, y lo que se puso en pantalla se quita (`UnaVez.alCortar`).
enum Respuesta {
    static func conTope<T: Sendable>(_ tope: Duration, _ pedir: @escaping @Sendable @MainActor (UnaVez<T?>) -> Void) async -> T? {
        let caja = UnaVez<T?>()
        return await withTaskCancellationHandler {
            await withCheckedContinuation { (fin: CheckedContinuation<T?, Never>) in
                caja.esperar { fin.resume(returning: $0) }
                Task { try? await Task.sleep(for: tope); caja.cortar(nil) }
                Task { @MainActor in pedir(caja) }
            }
        } onCancel: { caja.cortar(nil) }
    }
}

/// Lo primero que llega gana; lo demás se ignora (la respuesta, el tope y la cancelación compiten).
final class UnaVez<T>: @unchecked Sendable {
    private let lock = NSLock()
    private var resultado: [T] = []   // vacío hasta que llega (T puede ser opcional)
    private var alTerminar: ((T) -> Void)?
    /// Lo que quita la pregunta de la pantalla cuando se corta sin respuesta.
    @MainActor var alCortar: (() -> Void)?

    var terminada: Bool { lock.withLock { !resultado.isEmpty } }

    @discardableResult func dar(_ valor: T) -> Bool {
        let fin: ((T) -> Void)?? = lock.withLock {
            guard resultado.isEmpty else { return nil }
            resultado = [valor]
            return .some(alTerminar)
        }
        guard let fin else { return false }
        fin?(valor)
        return true
    }

    /// Quien espera; si ya llegó, se le da en ese momento.
    func esperar(_ fin: @escaping (T) -> Void) {
        let ya: [T] = lock.withLock {
            if resultado.isEmpty { alTerminar = fin }
            return resultado
        }
        if let valor = ya.first { fin(valor) }
    }

    /// Se acabó el tiempo o ya no hace falta: si nadie contestó, `valor` y se quita lo que se puso en pantalla.
    func cortar(_ valor: T) {
        guard dar(valor) else { return }
        Task { @MainActor in self.alCortar?(); self.alCortar = nil }
    }
}

/// Una marca que se pone una vez, para esperar sin quedarse atorado.
final class Bandera: @unchecked Sendable {
    private let lock = NSLock()
    private var valor = false
    func poner() { lock.withLock { valor = true } }
    var puesta: Bool { lock.withLock { valor } }
}

/// El tiempo de segundo plano de una salida, que se suelta una sola vez aunque lo suelten el final de `alSalir` y el aviso
/// de iOS de que se acabó, en cualquier orden y desde cualquier hilo (`NSLock`).
final class TiempoDeFondo: @unchecked Sendable {
    private let cerrojo = NSLock()
    private var soltarlo: (@Sendable () -> Void)?
    private var pedido = false
    private var suelto = false
    private var _vencido = false

    /// iOS quitó este tiempo: lo que falta de esta salida ya no empieza ni escribe (la app se va a suspender).
    var vencido: Bool { cerrojo.lock(); defer { cerrojo.unlock() }; return _vencido }

    /// El aviso de iOS de que se acabó: se marca y se suelta.
    func vencer() {
        cerrojo.lock(); _vencido = true; cerrojo.unlock()
        soltar()
    }

    /// Con qué se suelta. Si ya se pidió soltarlo (iOS lo quitó al instante), se suelta ya.
    func poner(_ soltar: @escaping @Sendable () -> Void) {
        cerrojo.lock()
        guard pedido, !suelto else { soltarlo = soltar; cerrojo.unlock(); return }
        suelto = true
        cerrojo.unlock()
        soltar()
    }

    func soltar() {
        cerrojo.lock()
        pedido = true
        guard !suelto, let soltar = soltarlo else { cerrojo.unlock(); return }
        suelto = true; soltarlo = nil
        cerrojo.unlock()
        soltar()
    }
}

import Foundation

/// La app de consola late mientras Orbital la prepara con el modo rápido (revisión del 14 dic 2026), desde su propia cola:
/// el hilo principal puede estar ocupado arrancando el juego y eso no es estar trabada (tercera revisión). Lo que el motor
/// quiere saber es si el depurador la dejó detenida, y entonces se detienen todos sus hilos, también esta cola.
/// El motor OrbitalJIT, después de soltarla («D»), espera un latido nuevo: si no llega, la app quedó trabada (como DukeX
/// el 12 dic, detenida en `jit26_detach` hasta que iOS la mató) y la abre otra vez. Antes preguntaba al depurador «?», pero
/// tras «D» el depurador cierra la conexión y la pregunta no decía nada.
///
/// Solo late si Orbital lo pidió (`ORBITAL_LATIDO` en su entorno): el motor lo pide solo a una app que sabe latir
/// (`MotorInfo.sabe("latido")`). El archivo dice los segundos desde 1970 de la última vez (`Soltar.leerLatido` lo lee).
public enum LatidoDeApp {
    public static let variable = "ORBITAL_LATIDO"
    public static let cadaCuanto: TimeInterval = 0.5
    /// Lo que dura: la preparación más larga que Orbital espera (90 s) y un poco más.
    public static let dura: TimeInterval = 120

    static func lugar(_ motor: String, raiz: URL?) -> URL? {
        raiz?.deletingLastPathComponent().appendingPathComponent("Latidos", isDirectory: true).appendingPathComponent(motor)
    }

    /// Orbital: dónde late la app de este motor (va en `ORBITAL_LATIDO` al abrirla con el modo rápido).
    public static func ruta(motor: String, raiz: URL? = CarpetaCompartida.juegos) -> String? { lugar(motor, raiz: raiz)?.path }

    /// Si esta app debe latir: Orbital la abrió con el modo rápido y se lo pidió.
    static func pedido(_ entorno: [String: String]) -> Bool { entorno[variable] != nil }

    /// Un latido: ahora, en el archivo de este motor.
    static func latir(motor: String, raiz: URL?, ahora: Date = Date()) {
        guard let url = lugar(motor, raiz: raiz) else { return }
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? String(ahora.timeIntervalSince1970).write(to: url, atomically: true, encoding: .utf8)
    }

    /// La última vez que latió (para las pruebas y para Orbital).
    static func ultimo(motor: String, raiz: URL?) -> Date? {
        guard let url = lugar(motor, raiz: raiz), let texto = try? String(contentsOf: url, encoding: .utf8),
              let segundos = Double(texto) else { return nil }
        return Date(timeIntervalSince1970: segundos)
    }

    private static let cola = DispatchQueue(label: "orbital.latido", qos: .userInitiated)
    private static let cerrojo = NSLock()
    nonisolated(unsafe) private static var reloj: DispatchSourceTimer?

    /// La app, al arrancar (lo hace `MotorInfo.anunciar`): late cada `cadaCuanto` desde su cola, durante `dura`. Una vez.
    static func empezar(motor: String, raiz: URL? = CarpetaCompartida.juegos,
                        entorno: [String: String] = ProcessInfo.processInfo.environment,
                        cadaCuanto: TimeInterval = cadaCuanto, dura: TimeInterval = dura) {
        guard pedido(entorno) else { return }
        cerrojo.lock(); defer { cerrojo.unlock() }
        guard reloj == nil else { return }
        let fin = Date().addingTimeInterval(dura)
        let t = DispatchSource.makeTimerSource(queue: cola)
        t.schedule(deadline: .now(), repeating: cadaCuanto, leeway: .milliseconds(50))
        t.setEventHandler {
            guard Date() < fin else { parar(); return }
            latir(motor: motor, raiz: raiz)
        }
        reloj = t
        t.resume()
    }

    /// Deja de latir (al pasar `dura`, o en las pruebas).
    static func parar() {
        cerrojo.lock(); defer { cerrojo.unlock() }
        reloj?.cancel(); reloj = nil
    }

    /// Para las pruebas: si está latiendo.
    static var latiendo: Bool { cerrojo.lock(); defer { cerrojo.unlock() }; return reloj != nil }
}

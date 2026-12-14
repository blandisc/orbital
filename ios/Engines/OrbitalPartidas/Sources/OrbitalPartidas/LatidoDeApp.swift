import Foundation

/// La app de consola late desde su hilo principal mientras Orbital la prepara con el modo rápido (revisión del 14 dic 2026).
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

    @MainActor private static var reloj: Timer?

    /// La app, al arrancar (lo hace `MotorInfo.anunciar`): late cada medio segundo desde el hilo principal. Si el hilo
    /// principal se traba, no late: eso es lo que el motor quiere saber.
    @MainActor static func empezar(motor: String, raiz: URL? = CarpetaCompartida.juegos,
                                   entorno: [String: String] = ProcessInfo.processInfo.environment) {
        guard reloj == nil, pedido(entorno) else { return }
        let fin = Date().addingTimeInterval(dura)
        latir(motor: motor, raiz: raiz)
        let t = Timer(timeInterval: cadaCuanto, repeats: true) { t in
            guard Date() < fin else { t.invalidate(); return }
            latir(motor: motor, raiz: raiz)
        }
        RunLoop.main.add(t, forMode: .common)
        reloj = t
    }
}

import Foundation

/// Fase 4 (IN5-A, 1 dic 2026): la carpeta que Orbital comparte con las apps de consola. Orbital baja ahí cada juego, en la
/// carpeta de su app (`Juegos/<motor>/<juego>/…`), y cada app solo lee la suya: ninguna otra app aparece al bajar, el
/// avance se ve en vivo en Orbital y «Quitar» borra de verdad. La prueba 0 (1 dic) confirmó que la firma automática del
/// equipo le da este grupo a cada app sin pedirlo a mano.
public enum CarpetaCompartida {
    public static let grupo = "group.mx.iracheta.orbital.juegos"

    /// `Juegos/` dentro del grupo; nil si esta app no lo tiene (una versión de antes).
    /// En la demostración de Orbital (`TVLink.soloEnMemoria`), una carpeta propia: la demo no escribe donde leen iCube y Delta
    /// (ajustes, buzón, juegos y partidas, elecciones; ronda 5 de la revisión del 14 dic 2026). Este es el único lugar.
    public static var juegos: URL? {
        if TVLink.soloEnMemoria {
            let demo = TVLink.carpetaDeLaDemo
            try? FileManager.default.createDirectory(at: demo, withIntermediateDirectories: true)
            return demo
        }
        return FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: grupo)?
            .appendingPathComponent("Juegos", isDirectory: true)
    }

    /// Lo que lee una app de consola: `Juegos/<motor>` («icube», «dukex», «melonx»…, el id de `GameEngine`).
    public static func de(motor: String) -> URL? { juegos?.appendingPathComponent(motor, isDirectory: true) }
}

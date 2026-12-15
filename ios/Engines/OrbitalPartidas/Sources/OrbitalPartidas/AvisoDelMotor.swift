import Foundation
#if canImport(UIKit)
import UIKit
#endif

/// Lo que dice una app de consola cuando algo no salió (regla 16 de Juegos, 15 dic 2026: «Juego no encontrado… ponlo en
/// ROMs» y «Falta el JIT» dejaban a la persona dentro de la app, sin camino de vuelta y con palabras de programador). Todo
/// aviso del motor trae primero «Volver a Orbital»: el arreglo siempre empieza allá (bajar el juego, el modo rápido). Las
/// palabras de la persona, nunca «ROM», «JIT» ni «Title ID». `AvisoDelMotorTests` lo cuida.
public struct AvisoDelMotor: Equatable, Sendable {
    public let titulo: String
    public let texto: String

    public init(titulo: String, texto: String) { self.titulo = titulo; self.texto = texto }

    /// Los botones, en orden: «Volver a Orbital» siempre primero; quedarse en la app, después.
    public var botones: [String] { [Textos.volver, Textos.quedarmeAqui] }

    /// Abierta por Orbital, el modo rápido no llegó y sin él la consola no arranca.
    public static var faltaModoRapido: AvisoDelMotor {
        AvisoDelMotor(titulo: Textos.ingles ? "The game couldn't get ready" : "No se pudo preparar el juego",
                      texto: Textos.ingles ? "Fast mode didn't arrive. Go back to Orbital and open it again."
                                           : "Le faltó el modo rápido. Vuelve a Orbital y ábrelo otra vez.")
    }

    /// Orbital pidió un juego que no está en este iPhone (lo quitaste, o se bajó a medias).
    public static func noEsta(_ nombre: String) -> AvisoDelMotor {
        AvisoDelMotor(titulo: Textos.ingles ? "\(nombre) isn't on this iPhone" : "«\(nombre)» no está en este iPhone",
                      texto: Textos.ingles ? "Go back to Orbital and download it from its page."
                                           : "Vuelve a Orbital y bájalo desde su ficha.")
    }

    /// El juego no arrancó.
    public static func noArranco(_ nombre: String) -> AvisoDelMotor {
        AvisoDelMotor(titulo: Textos.ingles ? "\(nombre) didn't start" : "«\(nombre)» no arrancó",
                      texto: Textos.ingles ? "Go back to Orbital and open it again in a few seconds."
                                           : "Vuelve a Orbital y ábrelo otra vez en unos segundos.")
    }

    /// La consola ya corrió en esta apertura de la app y otro juego necesita una nueva.
    public static func cerrarLaApp(_ app: String) -> AvisoDelMotor {
        AvisoDelMotor(titulo: Textos.ingles ? "Close \(app) first" : "Primero cierra \(app)",
                      texto: Textos.ingles ? "To open another game, close \(app) from the app switcher and open it again from Orbital."
                                           : "Para abrir otro juego, cierra \(app) desde el selector de apps y vuelve a abrirlo desde Orbital.")
    }

    /// Abierta por Orbital, el modo rápido no llegó a tiempo: el juego se abre como antes (con StikDebug), o vuelves.
    public static var rapidoNoLlego: AvisoDelMotor {
        AvisoDelMotor(titulo: Textos.ingles ? "Fast mode didn't arrive" : "No llegó el modo rápido",
                      texto: Textos.ingles ? "The game opens the usual way, with StikDebug. You can also go back to Orbital."
                                           : "El juego se abre como antes, con StikDebug. También puedes volver a Orbital.")
    }

    /// No se pudo abrir StikDebug, que prepara el modo rápido sin Orbital Ultra.
    public static var sinStikDebug: AvisoDelMotor {
        AvisoDelMotor(titulo: Textos.ingles ? "StikDebug didn't open" : "No se pudo abrir StikDebug",
                      texto: Textos.ingles ? "It makes games run fast. Check that it's installed, or go back to Orbital and set up fast mode in Settings › Games."
                                           : "Es la que hace que los juegos corran rápido. Revisa que esté instalada, o vuelve a Orbital y prepara el modo rápido en Ajustes › Juegos.")
    }

    #if canImport(UIKit)
    /// Encima de lo que esté en pantalla (el juego incluido). `volver` por omisión abre Orbital.
    @MainActor public func mostrar(volver: @escaping @MainActor () -> Void = { PausaOrbital.abrirOrbital() }) {
        guard let escena = Escena.actual,
              var arriba = (escena.windows.first(where: \.isKeyWindow) ?? escena.windows.first)?.rootViewController else { return }
        while let encima = arriba.presentedViewController, !encima.isBeingDismissed { arriba = encima }
        let aviso = UIAlertController(title: titulo, message: texto, preferredStyle: .alert)
        let regreso = UIAlertAction(title: botones[0], style: .default) { _ in MainActor.assumeIsolated { volver() } }
        aviso.addAction(regreso)
        aviso.addAction(UIAlertAction(title: botones[1], style: .cancel))
        aviso.preferredAction = regreso
        arriba.present(aviso, animated: true)
    }
    #endif
}

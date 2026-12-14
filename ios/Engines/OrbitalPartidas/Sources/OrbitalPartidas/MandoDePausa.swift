#if canImport(GameController)
import GameController

/// PM-A (Fer, 14 dic 2026): con la pausa abierta, B la cierra (y el botón de inicio, que la abrió). Se cierra al SOLTAR la B,
/// así el juego sigue ya con la B arriba y nunca la recibe (ni el apretón ni la B «pegada»). Lo usan la pausa de Orbital y la
/// de las apps de consola (`PausaOrbital`). Al cerrar, cada mando recupera lo que tenía su B.
@MainActor public enum MandoDePausa {
    private static var antes: [ObjectIdentifier: GCControllerButtonValueChangedHandler?] = [:]
    private static var cerrar: (() -> Void)?

    /// Con la pausa abierta: la B de cada mando (los que ya están y los que se conecten) llama `cerrar` al soltarla.
    public static func tomar(cerrar accion: @escaping @MainActor () -> Void) {
        soltar()
        cerrar = accion
        for mando in GCController.controllers() { poner(mando) }
    }

    /// Al cerrar la pausa: las B vuelven a ser del juego.
    public static func soltar() {
        for mando in GCController.controllers() {
            guard let b = mando.extendedGamepad?.buttonB, let previo = antes[ObjectIdentifier(mando)] else { continue }
            b.pressedChangedHandler = previo
        }
        antes = [:]
        cerrar = nil
    }

    /// Si la pausa está tomando la B (para las pruebas).
    static var tomando: Bool { cerrar != nil }

    /// Lo que hace la B: nada al apretar; al soltar, cierra.
    nonisolated static func alCambiar(apretada: Bool) -> Bool { !apretada }

    private static func poner(_ mando: GCController) {
        guard let b = mando.extendedGamepad?.buttonB, !mando.isSnapshot else { return }
        antes[ObjectIdentifier(mando)] = .some(b.pressedChangedHandler)
        b.pressedChangedHandler = { _, _, apretada in
            guard alCambiar(apretada: apretada) else { return }
            Task { @MainActor in MandoDePausa.cerrar?() }
        }
    }
}
#endif

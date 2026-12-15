import CoreGraphics

/// Los botones de arriba de una pantalla completa sin barra de estado (el reproductor, los juegos) nunca quedan pegados a la
/// orilla. El área segura sin barra de estado empieza en la orilla misma en el Duo y el SE, así que el aire se mide desde la
/// pantalla: lo que falte para `edge` desde la orilla, y nunca menos que `minimum` desde el área segura (con la isla del
/// 17 Pro el área segura ya deja más y queda igual). Fer, 14 dic 2026, en el Duo abierto: «muy poco espacio hacia arriba».
public enum TopBarInset {
    /// El `padding` de arriba, medido desde el área segura.
    /// - Parameters:
    ///   - safeTop: el margen seguro de arriba de la ventana.
    ///   - edge: lo menos que queda el botón de la orilla de la pantalla.
    ///   - minimum: lo menos que queda del área segura.
    public static func padding(safeTop: CGFloat, edge: CGFloat, minimum: CGFloat) -> CGFloat {
        max(minimum, edge - max(0, safeTop))
    }
}

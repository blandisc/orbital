import Foundation

/// Lo que el subtítulo no puede tapar en el reproductor: la barra de arriba (el nombre del título, ✕) y lo de abajo (el nombre,
/// la barra de tiempo, «Siguiente episodio»). Son alturas en pantalla, medidas, no supuestas: `top` es dónde termina lo de
/// arriba y `bottom` dónde empieza lo de abajo (sin controles, `none`). Solo números, para probarlo sin un reproductor.
public struct SubtitleClearance: Sendable, Equatable {
    public var top: Double
    public var bottom: Double
    public init(top: Double = -.infinity, bottom: Double = .infinity) { self.top = top; self.bottom = bottom }
    public static let none = SubtitleClearance()

    /// La misma franja vista desde una capa que empieza en `origin` (de pantalla a coordenadas locales).
    public func local(origin: Double) -> SubtitleClearance { SubtitleClearance(top: top - origin, bottom: bottom - origin) }
    /// Añade otra pieza de abajo (la tarjeta de «Siguiente episodio»): manda la que empieza más arriba.
    public func below(_ y: Double?) -> SubtitleClearance { SubtitleClearance(top: top, bottom: min(bottom, y ?? .infinity)) }

    /// Dónde va la parte de arriba de un bloque de alto `height` que quería empezar en `y`: baja lo justo para quedar `gap`
    /// bajo lo de arriba y sube lo justo para quedar `gap` sobre lo de abajo. Si no cabe entre los dos, gana no tapar el título.
    public func place(y: Double, height: Double, gap: Double) -> Double {
        var out = min(y, bottom - gap - height)
        out = max(out, top + gap)
        return out
    }

    /// El margen de un subtítulo pegado arriba (`edge` es su orilla de arriba, `margin` el que ya traía): nunca menos que el que
    /// lo deja bajo la barra de arriba.
    public func topMargin(_ margin: Double, edge: Double, gap: Double) -> Double { max(margin, top + gap - edge) }
    /// El margen de un subtítulo pegado abajo (`edge` es la orilla de abajo de su recuadro): nunca menos que el que lo deja
    /// sobre lo de abajo.
    public func bottomMargin(_ margin: Double, edge: Double, gap: Double) -> Double { max(margin, edge - (bottom - gap)) }
}

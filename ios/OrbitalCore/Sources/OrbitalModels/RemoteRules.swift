import CoreGraphics
import Foundation

/// Lo que decide el control de la TV (la hoja del iPhone y el panel del iPad), en cuentas puras probadas con valores
/// (`RemoteRulesTests`). Antes vivían dentro de las vistas y las pruebas solo revisaban que su texto siguiera igual
/// (15 dic 2026: «una regla cuida lo que la persona nota»).
public enum RemoteRules {
    /// Abajo, el panel termina a `margin` del borde, como a los lados (CT2; Fer, 11 dic 2026, Duo abierto): el lugar de la
    /// barrita de inicio (`homeInset`, lo que el `ScrollView` aparta abajo) es del control.
    public static func panelBottomPadding(margin: CGFloat, homeInset: CGFloat) -> CGFloat { margin - homeInset }

    /// La hoja completa cabe si lo que mide (medido, o lo estimado mientras no se mide) queda bajo el tope. La corta no cuenta.
    public static func fullFits(large: Bool, measured: CGFloat?, estimate: CGFloat, limit: CGFloat) -> Bool {
        large && (measured ?? estimate) < limit
    }

    /// La hoja completa que no cabe (letra grande) se desliza y deja su pie al final: lo último no queda pegado a la orilla.
    public static func scrollFoot(large: Bool, fullFits: Bool, foot: CGFloat) -> CGFloat { large && !fullFits ? foot : 0 }

    /// El pad: en la hoja conserva su alto; en el panel del iPad (`growing`) crece con lo que sobra.
    public static func padMaxHeight(growing: Bool, fitted: CGFloat) -> CGFloat { growing ? .infinity : fitted }

    /// Un «Buscar» repetido antes de `window` segundos (un doble toque) no se manda otra vez.
    public static func sendsSearch(last: Date, now: Date, window: TimeInterval = 1) -> Bool { now.timeIntervalSince(last) > window }
}

extension TVNowModel.Mode {
    /// Lo que enseña el control: con el teclado arriba, un menú o la TV en reposo siguen en «escribir» (el control no cambia
    /// de forma bajo los dedos); con video, canales o un juego, manda la TV.
    public func shown(editing: Bool) -> Self { editing && (self == .menu || self == .idle) ? .typing : self }
}

/// Un aviso que se va solo te deja tocarlo (`docs/ios-interfaz.md` § «Un aviso que se va solo te deja tocarlo»): su tiempo
/// corre solo si se ve y nadie lo está usando.
public enum NoticeClock {
    /// - Parameters:
    ///   - shown: está a la vista (hay algo que decir y no se ha ido).
    ///   - open: abriste lo que ofrece (la fila de «¿Qué tal…?»).
    ///   - busy: estás calificando en la pastilla.
    ///   - inUse: el dedo o el puntero están encima.
    ///   - covered: otro aviso o una barra de abajo lo tapan.
    ///   - voiceOver: con VoiceOver nada se va solo.
    public static func runs(shown: Bool, open: Bool, busy: Bool, inUse: Bool, covered: Bool, voiceOver: Bool) -> Bool {
        shown && !open && !busy && !inUse && !covered && !voiceOver
    }
}

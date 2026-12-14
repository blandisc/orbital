import Foundation

/// Avisos que llegan mientras otro ocupa su sitio. Se encolan y salen en el orden en que llegaron.
/// `hold()` retiene: `next` no entrega y lo que falte sigue en la cola. `resume` suelta esa retención
/// para ir sacándolos de uno en uno. `release` suelta y devuelve todo de una vez.
/// Con clave (subtítulos, zoom) solo se queda el último de esa clase, en el mismo puesto.
public struct HeldNotices<Element> {
    private struct Slot {
        var key: AnyHashable?
        var element: Element
        var urgent = false
    }

    private var slots: [Slot] = []
    /// Mientras es cierto, `next` no entrega. La cola no se vacía.
    public private(set) var isHolding = false

    public init() {}

    /// Empieza a retener. Lo que ya estaba encolado se queda.
    public mutating func hold() {
        isHolding = true
    }

    /// Encola al final. Si `key` ya está, ese puesto se queda con el nuevo y no se mueve.
    public mutating func hold(_ element: Element, key: AnyHashable? = nil) {
        if let key, let index = slots.firstIndex(where: { $0.key == key }) {
            slots[index].element = element
            return
        }
        slots.append(Slot(key: key, element: element))
    }

    /// Lo urgente («Ninguna versión funcionó», «Probando otra versión»): pasa delante de lo que solo informa (detrás de otro
    /// urgente) y la cola deja de esperar al aviso que está a la vista (`HeldNoticeWait`).
    public mutating func holdUrgent(_ element: Element) {
        let at = slots.firstIndex { !$0.urgent } ?? slots.endIndex
        slots.insert(Slot(key: nil, element: element, urgent: true), at: at)
    }

    /// Un aviso con botón que lo urgente cortó («Deshacer»): vuelve detrás de lo urgente y antes de lo demás, para no perderse.
    public mutating func holdBack(_ element: Element) {
        let at = slots.firstIndex { !$0.urgent } ?? slots.endIndex
        slots.insert(Slot(key: nil, element: element), at: at)
    }

    /// Hay algo urgente esperando su turno.
    public var hasUrgent: Bool { slots.contains { $0.urgent } }

    /// Suelta la retención y devuelve la cola entera, en orden. Queda vacía.
    public mutating func release() -> [Element] {
        isHolding = false
        let waiting = slots.map(\.element)
        slots.removeAll()
        return waiting
    }

    /// Suelta la retención sin vaciar: a partir de aquí `next` entrega. Un `hold()` posterior
    /// vuelve a frenar lo que todavía no se haya sacado.
    public mutating func resume() {
        isHolding = false
    }

    /// El siguiente, si no se está reteniendo. nil si se retiene o no queda nada.
    public mutating func next() -> Element? {
        guard !isHolding, !slots.isEmpty else { return nil }
        return slots.removeFirst().element
    }

    public var isEmpty: Bool { slots.isEmpty }
}

/// Cuánto espera la cola a que se cierre el aviso que está a la vista: mientras siga ahí (con el dedo encima, o con VoiceOver,
/// su tiempo no corre), hasta un tope de unas veces su duración, y nada si detrás llegó algo urgente. Antes contaba el tiempo
/// del aviso por su lado y el siguiente lo quitaba con el dedo encima; sin tope, con VoiceOver nadie oía los que seguían.
/// El que te necesita (duración nil: «Ninguna versión funcionó · Reintentar») no tiene tope, y lo urgente no corta a otro
/// urgente: espera su turno (antes el primero de dos duraba 0 s y VoiceOver no alcanzaba a leerlo).
public enum HeldNoticeWait {
    /// Cuántas veces su duración, como mucho.
    public static let limitTimes = 3.0

    /// nil: sin tope (se queda hasta que lo toques o lo deslices).
    public static func limit(duration: Double?) -> Double? { duration.map { $0 * limitTimes } }

    public static func keepsWaiting(showing: Bool, waited: Double, limit: Double?, showingUrgent: Bool, urgentBehind: Bool) -> Bool {
        showing && (limit.map { waited < $0 } ?? true) && !cutsIn(showingUrgent: showingUrgent, urgentBehind: urgentBehind)
    }

    /// Lo urgente que espera corta al aviso a la vista solo si este no es urgente.
    public static func cutsIn(showingUrgent: Bool, urgentBehind: Bool) -> Bool { urgentBehind && !showingUrgent }

    /// El aviso que lo urgente cortó vuelve a la fila (`HeldNotices.holdBack`) si traía botón: si no, su salida se perdía.
    public static func comesBack(stillShowing: Bool, showingUrgent: Bool, urgentBehind: Bool, hasAction: Bool) -> Bool {
        stillShowing && hasAction && cutsIn(showingUrgent: showingUrgent, urgentBehind: urgentBehind)
    }
}

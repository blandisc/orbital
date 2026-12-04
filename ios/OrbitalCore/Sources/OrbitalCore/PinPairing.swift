import Foundation

/// SD-A (4 dic 2026): emparejar el iPhone con un PIN dentro de Orbital, sin StikDebug. La app se anuncia en la red local como
/// una computadora; Fer la toca en Ajustes › Privacidad y seguridad › Modo desarrollador y escribe el PIN de 6 cifras.
/// Aquí vive solo lo que se decide sin el aparato: en qué paso va, qué le dice la pantalla y cómo se traduce lo que contesta
/// el motor. Quien habla con el motor y con iOS (tarea continua, notificación) es la app.
public enum PinPairing {
    /// Los segundos que Orbital espera a que el iPhone se conecte (lo mismo que el motor) y lo que dura la tarea continua.
    public static let waitLimit = 300

    public enum Step: Equatable, Sendable {
        case idle
        /// Preparando el anuncio en la red local (unos segundos).
        case starting
        /// Anunciada: Fer debe ir a Ajustes y tocar «Orbital».
        case waitingForSettings
        /// El iPhone ya se conectó y mostró su PIN: Fer lo escribe en Ajustes.
        case pin(String)
        case saving
        case done
        case failed(Failure)

        /// Si hay un emparejamiento en curso (la pantalla no debe dejar empezar otro ni cerrarse sola).
        public var isRunning: Bool {
            switch self {
            case .starting, .waitingForSettings, .pin, .saving: true
            case .idle, .done, .failed: false
            }
        }
    }

    public enum Failure: Equatable, Sendable {
        /// Pasaron 5 minutos sin que el iPhone se conectara.
        case timedOut
        case cancelled
        /// iOS no dejó el permiso de la red local o el anuncio no arrancó.
        case network
        /// El archivo salió pero no se pudo guardar o no es válido.
        case notSaved
        /// El motor no existe en esta instalación (Plus, App Store, simulador).
        case noEngine
        case other(String)
    }

    /// Lo que contesta el motor al terminar: nil + datos = bien; si no, el problema en una palabra
    /// («tiempo», «cancelado», «red», «fallo: …»).
    public static func failure(forEngineError error: String?) -> Failure {
        switch error {
        case "tiempo": .timedOut
        case "cancelado": .cancelled
        case "red": .network
        case let other?: .other(other)
        case nil: .notSaved
        }
    }

    /// El PIN de iOS son 6 cifras; cualquier otra cosa no se enseña como PIN.
    public static func isPin(_ text: String) -> Bool { text.count == 6 && text.allSatisfy(\.isNumber) }

    /// Las seis cifras con un espacio en medio para leerlas fácil («123 456»).
    public static func spaced(_ pin: String) -> String {
        guard isPin(pin) else { return pin }
        return pin.prefix(3) + " " + pin.suffix(3)
    }

    /// El siguiente paso cuando el motor da un PIN. Un PIN raro no cambia nada.
    public static func step(afterPin pin: String, from step: Step) -> Step {
        guard step.isRunning, isPin(pin) else { return step }
        return .pin(pin)
    }

    /// El siguiente paso cuando el motor termina: con datos válidos se guarda; si no, falla con su razón. `cancelledByUser`
    /// gana: si Fer tocó «Cancelar», lo que conteste el motor después ya no importa.
    public static func step(afterFinish data: Data?, error: String?, cancelledByUser: Bool) -> Step {
        if cancelledByUser { return .failed(.cancelled) }
        if let data, error == nil { return RapidMode.isPairingFile(data) ? .saving : .failed(.notSaved) }
        return .failed(failure(forEngineError: error))
    }

    /// Lo que dicen la tarea continua (la burbuja de arriba) y la notificación: claves de texto (la app las traduce) y el PIN
    /// que va en el título cuando ya lo hay.
    public struct TaskText: Equatable, Sendable {
        public var titleKey: String
        public var pin: String?
        public var subtitleKey: String
    }

    public static func taskText(for step: Step) -> TaskText {
        switch step {
        case .pin(let pin): TaskText(titleKey: "PIN %@", pin: spaced(pin), subtitleKey: "Escríbelo en Modo desarrollador")
        case .saving: TaskText(titleKey: "Guardando el emparejamiento", pin: nil, subtitleKey: "Ya casi")
        default: TaskText(titleKey: "Emparejando Orbital", pin: nil, subtitleKey: "Toca «Orbital» en Modo desarrollador")
        }
    }
}

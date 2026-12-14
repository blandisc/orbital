import CryptoKit
import Foundation
import os

// Lo que el motor de Delta (GBA, GB/GBC y DS dentro de Orbital) hace con la partida del juego y con los momentos que se
// guardan por detrás. Vive aquí para probarlo con pruebas de verdad (PartidaDelMotorTests); `ios/scripts/motor-delta.sh`
// copia este mismo archivo al motor al armarlo, así que el motor y las pruebas usan el mismo código.

/// La partida del juego (el `.sav` que va y viene de la TV).
public enum PartidaDelMotor {
    /// Los tamaños de partida que VBA-M (el núcleo de GBA de Delta) sabe leer. Otro tamaño (el `.sav` de mGBA con reloj, 128
    /// KB + 16) no se toca: VBA-M no lo lee y completarlo lo dejaría pegado para siempre encima de la partida de la TV.
    public static let tamanosDeVBAM: Set<Int> = [512, 8 * 1024, 32 * 1024, 64 * 1024, 128 * 1024]
    static let eepromChica = 512
    static let eepromGrande = 8 * 1024

    /// Regla (14 dic 2026, Kirby y la Amazing Mirror): VBA-M sabe que un cartucho trae EEPROM de 8 KB hasta que el juego la
    /// lee; si escribe antes, salen 512 bytes y se perdía la partida que vino de la TV. Solo ese caso se completa con lo
    /// que había: de 512 B a 8 KB, y solo si la de antes es de 8 KB. Cualquier otro encogimiento se deja pasar (en GB/GBC,
    /// Gambatte guarda el reloj del MBC3 en su propio `.rtc`, así que el `.sav` de la TV con reloj al final se encoge a la
    /// RAM, que es lo que Gambatte lee). Devuelve la partida completa, o nil si no hay que completar.
    public static func completar(ahora: Data, antes: Data?, gba: Bool) -> Data? {
        guard gba, let antes, ahora.count == eepromChica, antes.count == eepromGrande,
              tamanosDeVBAM.contains(antes.count) else { return nil }
        return ahora + antes.suffix(from: antes.startIndex + ahora.count)
    }

    /// Lee lo que escribió el núcleo y lo completa si hace falta. Devuelve lo que quedó en el archivo, o nil si no se pudo
    /// leer o no se pudo escribir: entonces lo que se conocía de la partida no baja.
    public static func cuidarTamano(_ url: URL, antes: Data?, gba: Bool,
                                    escribir: (Data, URL) throws -> Void = { try $0.write(to: $1, options: .atomic) }) -> Data? {
        guard let ahora = try? Data(contentsOf: url) else { return nil }
        guard let completa = completar(ahora: ahora, antes: antes, gba: gba) else { return ahora }
        do { try escribir(completa, url) } catch { return nil }
        return completa
    }

    /// La huella del contenido de una partida, para anotar cuál era (`UltimoGuardado`).
    public static func huella(_ datos: Data) -> String {
        SHA256.hash(data: datos).map { String(format: "%02x", $0) }.joined()
    }

    /// Si avisar «Partida guardada»: si cambió lo de adentro. En un juego nuevo (sin partida antes), la primera escritura
    /// cuenta solo si trae algo: un búfer vacío (todo 0x00 o todo 0xFF) es el núcleo creando el archivo, no tú guardando
    /// (revisión del 14 dic 2026: el primer guardado de verdad de un juego nuevo no avisaba). En un juego nuevo, lo que
    /// escribe Orbital al pausar o salir (`deOrbital`) tampoco es «guardar»: solo cuenta lo que guarda el juego. Y una
    /// partida que solo se acorta (lo nuevo es el principio de lo de antes) no cambió: Gambatte escribe sin el reloj que
    /// trae la de la TV (revisión del 14 dic 2026: «Partida guardada» salía sin guardar en GB/GBC).
    public static func huboCambio(antes: Data?, nueva: Data?, deOrbital: Bool = false) -> Bool {
        guard let nueva else { return false }
        guard let antes else { return !deOrbital && !vacia(nueva) }
        if nueva.count < antes.count, antes.starts(with: nueva) { return false }
        return antes != nueva
    }

    /// Una partida sin nada: sin bytes, o todos 0x00 o todos 0xFF (así nace la memoria de un cartucho).
    public static func vacia(_ datos: Data) -> Bool {
        guard let primero = datos.first else { return true }
        return (primero == 0x00 || primero == 0xFF) && !datos.contains { $0 != primero }
    }
}

/// Lo que el motor sabe de la partida mientras el juego corre: lo último que vio en el archivo y si quien escribe ahora es el
/// juego. Todo bajo un solo candado que nunca se toma dos veces (revisión del 14 dic 2026: la primera versión lo pedía otra
/// vez desde adentro y el juego se congelaba en la primera pausa, sin tarjeta). El núcleo escribe desde su cola y Orbital
/// desde la pantalla, por eso el candado.
public final class VigiaDePartida: Sendable {
    private struct Estado { var conocida: Data?; var escribeElJuego = false }
    private let estado: OSAllocatedUnfairLock<Estado>

    public init(conocida: Data?) { estado = OSAllocatedUnfairLock(initialState: Estado(conocida: conocida)) }

    public var conocida: Data? { estado.withLock { $0.conocida } }

    /// Lo que escribe `escribir` lo escribe el juego (su propio «guardar»), no Orbital.
    public func delJuego(_ escribir: () -> Void) {
        estado.withLock { $0.escribeElJuego = true }
        escribir()
        estado.withLock { $0.escribeElJuego = false }
    }

    /// Lo nuevo que quedó en el archivo: lo recuerda y dice si hay que avisar «Partida guardada».
    public func escribio(_ nueva: Data) -> Bool {
        estado.withLock { e in
            defer { e.conocida = nueva }
            return PartidaDelMotor.huboCambio(antes: e.conocida, nueva: nueva, deOrbital: !e.escribeElJuego)
        }
    }
}

/// Cuándo DeltaCore puede reanudar el juego por su cuenta (al volver la app a estar activa, al cambiar el foco del teclado,
/// con un toque en la pantalla): nunca con la pausa de Orbital puesta ni con un momento escribiéndose (revisión del 14 dic
/// 2026: el juego corría debajo de la pausa). Arrancar (el núcleo detenido) siempre se puede.
/// La pausa de Orbital (la tarjeta) en el motor: qué la pone, qué la quita y cuándo seguir. Solo la tarjeta la pone: las
/// pausas en silencio (la app inactiva o en segundo plano, una llamada) congelan el juego sin ella, y DeltaCore lo sigue
/// solo al volver. Seguir con un momento escribiéndose no espera: se encola y sigue al terminar, salvo que hayas vuelto a
/// pausar mientras (revisión del 14 dic 2026: un juego congelado sin tarjeta).
public struct PausaDeOrbital: Sendable, Equatable {
    public enum Seguir: Equatable, Sendable { case ahora, alTerminar(turno: Int) }

    public private(set) var puesta = false
    private var turno = 0

    public init() {}

    /// Abriste la tarjeta.
    public mutating func tarjeta() { puesta = true; turno += 1 }

    /// Cerraste la tarjeta: si nada se escribe, se quita ya; si no, se quita y sigue al terminar lo que se escribe.
    public mutating func seguir(escribiendo: Bool) -> Seguir {
        guard escribiendo else { puesta = false; return .ahora }
        return .alTerminar(turno: turno)
    }

    /// Terminó de escribirse el momento: sigue solo si no volviste a pausar desde que pediste seguir.
    public mutating func termino(turno pedido: Int) -> Bool {
        guard pedido == turno else { return false }
        puesta = false
        return true
    }
}

public enum ReanudarDelta {
    public static func puede(pausado: Bool, pausaDeOrbital: Bool, escribiendo: Bool) -> Bool {
        !pausado || (!pausaDeOrbital && !escribiendo)
    }
}

/// Los momentos que se escriben por detrás, en fila y uno a la vez. Seguir, salir, cargar o guardar otro esperan a que
/// termine lo pendiente: el núcleo no se puede leer y mover a la vez (DeltaCore no toma su candado al escribir un estado).
public final class FilaDeMomentos: @unchecked Sendable {
    private let cola = DispatchQueue(label: "mx.iracheta.orbital.momentos", qos: .userInitiated)
    private let grupo = DispatchGroup()
    private let candado = NSLock()
    private var pendientes = 0

    public init() {}

    /// Si hay un momento escribiéndose.
    public var escribiendo: Bool { candado.withLock { pendientes > 0 } }

    /// Escribe por detrás; `alTerminar` corre en la misma cola, al terminar.
    public func porDetras(_ trabajo: @escaping @Sendable () -> Bool, alTerminar: @escaping @Sendable (Bool) -> Void) {
        candado.withLock { pendientes += 1 }
        cola.async(group: grupo) { [self] in
            let bien = trabajo()
            candado.withLock { pendientes -= 1 }
            alTerminar(bien)
        }
    }

    /// Espera a lo pendiente. Devuelve false si se acabó el tope antes.
    @discardableResult
    public func esperar(tope: DispatchTime = .distantFuture) -> Bool { grupo.wait(timeout: tope) == .success }

    /// Lo más que se espera en el hilo principal a un momento que se escribe (revisión del 14 dic 2026: sin tope, un núcleo
    /// trabado dejaba la app congelada).
    public static let tope: DispatchTimeInterval = .seconds(4)

    /// Hace `accion` cuando ya no hay nada escribiéndose. Si pasa `tope` y sigue escribiendo, no la hace y devuelve nil
    /// (quien llama decide: salir para el núcleo de todos modos).
    public func despues<T>(tope: DispatchTimeInterval = FilaDeMomentos.tope, _ accion: () throws -> T) rethrows -> T? {
        guard esperar(tope: .now() + tope) else { return nil }
        return try accion()
    }

    /// Cerrar (guardar y parar el núcleo): aquí mismo si lo pendiente termina dentro del tope; si no, se encola detrás de
    /// ello y quien llama sigue sin esperar. Nunca a la mitad de un momento (revisión del 14 dic 2026: parar el núcleo con
    /// un estado a medio escribir). Devuelve si ya quedó cerrado.
    @discardableResult
    public func cerrar(tope: DispatchTimeInterval = FilaDeMomentos.tope, _ cierre: @escaping @Sendable () -> Void) -> Bool {
        if despues(tope: tope, { cierre() }) != nil { return true }
        porDetras({ cierre(); return true }, alTerminar: { _ in })
        return false
    }
}

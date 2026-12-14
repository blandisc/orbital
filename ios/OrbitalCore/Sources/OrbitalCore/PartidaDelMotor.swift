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

    /// La extensión de la huella que acompaña a la pausa rápida (`continuar.huella`, junto a `continuar.state`).
    public static let extensionDeHuella = "huella"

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

    /// Una partida sin nada: sin bytes, o solo 0x00 y 0xFF (así nace la memoria de un cartucho), sin contar el reloj del
    /// cartucho al final (`PartidaDeOtraApp.tamanos`; de `consola`, o de cualquiera si no se sabe). Igual que la TV
    /// (`orbital/saves.py › is_blank`) y que `PartidaHash.enBlanco` (revisión del 14 dic 2026).
    public static func vacia(_ datos: Data, consola: String? = nil) -> Bool {
        PartidaDeOtraApp.sinReloj(datos, consola: consola).allSatisfy { $0 == 0x00 || $0 == 0xFF }
    }
}

/// Lo que el motor sabe de la partida mientras el juego corre: lo último que vio en el archivo y si quien escribe ahora es el
/// juego. Todo bajo un solo candado que nunca se toma dos veces (revisión del 14 dic 2026: la primera versión lo pedía otra
/// vez desde adentro y el juego se congelaba en la primera pausa, sin tarjeta). El núcleo escribe desde su cola y Orbital
/// desde la pantalla, por eso el candado.
///
/// Quién avisa que el juego guardó depende del núcleo (cuarta revisión del 14 dic 2026): VBA-M (GBA) llama a
/// `saveUpdateHandler` unos 5 s después de que el juego escribe (`systemSaveUpdateCounter`, 300 cuadros); Gambatte (GB/GBC)
/// y melonDS (DS) nunca lo llaman. Por eso «lo escribió Orbital al pausar» solo se descarta en GBA, y ahí cuenta si el juego
/// escribió en esos 5 s y el aviso todavía no llegaba (`juegoPendiente`). En GB/GBC y DS no hay otra manera de enterarse que
/// comparar, y un juego nuevo pone su firma en la memoria al arrancar (quinta revisión del 14 dic 2026: la primera pausa
/// decía «Partida guardada» sin guardar). Por eso, con un juego nuevo en esos núcleos, lo que se escribe antes de la base
/// (`siguienteSinAviso`, que el motor toma a los ~12 s de juego) solo se recuerda; avisa lo que cambie después. Si la base no
/// escribió nada (melonDS no crea el archivo hasta que el juego escribe), se sigue esperando: la base es la siguiente escritura
/// de verdad, al pausar o al salir (sexta revisión del 14 dic 2026). Eso solo vale antes de la primera tarjeta de pausa y en
/// el primer minuto desde que se intentó la base (`ventanaDeBase`; la base espera a que la app esté activa, así que se mide
/// desde ese intento y no desde que se abrió): después, lo que escribas es tuyo y avisa (séptima y octava revisión).
public final class VigiaDePartida: Sendable {
    private struct Estado {
        var conocida: Data?
        var escribeElJuego = false
        /// Falta la base: lo que se escribe solo se recuerda.
        var sinBase: Bool
        /// Se está tomando la base, y si ya escribió algo.
        var tomando = false, escribioTomando = false
        /// La base se intentó sin escribir nada: la siguiente escritura es la base.
        var laSiguienteEsBase = false
        /// Cuándo se intentó la base sin escribir nada.
        var intentoDeBase: Date?
    }
    private let estado: OSAllocatedUnfairLock<Estado>
    /// Si el núcleo avisa cuando el juego guarda (solo GBA).
    public let avisaElNucleo: Bool
    /// Hasta cuándo, desde que se intentó la base, «la siguiente escritura es la base» todavía vale.
    public static let ventanaDeBase: TimeInterval = 60

    public init(conocida: Data?, avisaElNucleo: Bool) {
        let nuevo = conocida.map { PartidaDelMotor.vacia($0) } ?? true
        estado = OSAllocatedUnfairLock(initialState: Estado(conocida: conocida, sinBase: !avisaElNucleo && nuevo))
        self.avisaElNucleo = avisaElNucleo
    }

    /// Abriste la tarjeta de pausa: si la base se intentó sin escribir nada, ya no se espera; lo que escriba la pausa se
    /// compara como cualquier guardado.
    public func tarjetaDePausa() {
        estado.withLock { e in
            guard e.laSiguienteEsBase else { return }
            e.sinBase = false; e.laSiguienteEsBase = false
        }
    }

    public var conocida: Data? { estado.withLock { $0.conocida } }

    /// Si falta tomar la base en silencio: un juego nuevo en un núcleo que no avisa (GB/GBC y DS).
    public var esperaBase: Bool { estado.withLock { $0.sinBase } }

    /// Lo que escribe `escribir` se recuerda sin avisar: es la base de un juego nuevo, con la firma que pone al arrancar. Lo
    /// que cambie después sí avisa.
    /// Solo deja de esperar la base si de verdad quedó algo escrito; si no, la base es la siguiente escritura.
    public func siguienteSinAviso(en momento: Date = Date(), _ escribir: () -> Void) {
        let esperaba = estado.withLock { e in
            defer { e.sinBase = true; e.tomando = true; e.escribioTomando = false }
            return e.sinBase
        }
        escribir()
        estado.withLock { e in
            e.tomando = false
            if e.escribioTomando { e.sinBase = false; e.laSiguienteEsBase = false }
            else if esperaba { e.laSiguienteEsBase = true; e.intentoDeBase = momento }
            else { e.sinBase = false }
        }
    }

    /// Lo que escribe `escribir` lo escribe el juego (su propio «guardar»), no Orbital. Solo lo llama el núcleo que avisa.
    public func delJuego(_ escribir: () -> Void) {
        estado.withLock { $0.escribeElJuego = true }
        escribir()
        estado.withLock { $0.escribeElJuego = false }
    }

    /// Lo nuevo que quedó en el archivo: lo recuerda y dice si hay que avisar «Partida guardada».
    public func escribio(_ nueva: Data, juegoPendiente: Bool = false, en momento: Date = Date()) -> Bool {
        let avisa = avisaElNucleo
        return estado.withLock { e in
            defer { e.conocida = nueva }
            if e.laSiguienteEsBase, let intento = e.intentoDeBase, momento.timeIntervalSince(intento) > Self.ventanaDeBase { e.sinBase = false; e.laSiguienteEsBase = false }
            if e.sinBase {
                if e.tomando { e.escribioTomando = true }
                else if e.laSiguienteEsBase { e.sinBase = false; e.laSiguienteEsBase = false }
                return false
            }
            let deOrbital = avisa && !e.escribeElJuego && !juegoPendiente
            return PartidaDelMotor.huboCambio(antes: e.conocida, nueva: nueva, deOrbital: deOrbital)
        }
    }

    /// Lo que hace el motor cada vez que el núcleo escribe la partida, sin depender de quién lo pidió (el `saveHandler` de
    /// DeltaCore puede llegar con el juego ya cerrado): completa la EEPROM de 512 B a 8 KB si hace falta (Kirby) y devuelve
    /// la partida si hay que avisar «Partida guardada».
    public func alEscribir(_ url: URL, gba: Bool, juegoPendiente: Bool = false,
                           escribir: (Data, URL) throws -> Void = { try $0.write(to: $1, options: .atomic) }) -> Data? {
        guard let nueva = PartidaDelMotor.cuidarTamano(url, antes: conocida, gba: gba, escribir: escribir) else { return nil }
        return escribio(nueva, juegoPendiente: juegoPendiente) ? nueva : nil
    }
}

/// Cuándo tomar la base en silencio de un juego nuevo en GB/GBC y DS (sexta revisión del 14 dic 2026). Un solo temporizador
/// por apertura, a los 12 s; solo con la app activa y el núcleo corriendo (en segundo plano reescribir la partida dejaría
/// más vieja la pausa rápida que ya se guardó, y se borraría), y nunca a media escritura de un momento. Si no se puede, se
/// vuelve a intentar en un rato, hasta que se pueda o ya no haga falta.
public struct BaseEnSilencio: Sendable, Equatable {
    public enum Paso: Sendable, Equatable { case tomar, reintentar, nada }
    public static let primera: TimeInterval = 12
    public static let reintento: TimeInterval = 3

    public private(set) var armada = false
    public init() {}

    /// Al abrir el juego: true solo la primera vez (un temporizador por apertura).
    public mutating func armar() -> Bool {
        guard !armada else { return false }
        armada = true
        return true
    }

    /// Lo que toca cuando suena el temporizador.
    public static func paso(esperaBase: Bool, activa: Bool, corriendo: Bool, escribiendo: Bool) -> Paso {
        guard esperaBase else { return .nada }
        return activa && corriendo && !escribiendo ? .tomar : .reintentar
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
    /// `vivos`: lo que el cierre necesita hasta terminar (el juego y su vista): se guarda aquí hasta entonces, aunque la
    /// pantalla ya se haya ido (cuarta revisión del 14 dic 2026). `alCerrar` corre en el hilo principal cuando el cierre
    /// terminó (aquí mismo si no tuvo que esperar).
    @discardableResult
    public func cerrar(tope: DispatchTimeInterval = FilaDeMomentos.tope, manteniendo vivos: [AnyObject] = [],
                       _ cierre: @escaping @Sendable () -> Void, alCerrar: @escaping @Sendable () -> Void = {}) -> Bool {
        if despues(tope: tope, { cierre() }) != nil { alCerrar(); return true }
        // Retenidos a mano y pasados como direcciones (los objetos no son Sendable); se sueltan al terminar el cierre.
        let guardados = vivos.map { UInt(bitPattern: Unmanaged.passRetained($0).toOpaque()) }
        // Se sueltan en el hilo principal: el juego y su vista son de la pantalla (quinta revisión del 14 dic 2026).
        porDetras({ cierre(); return true }, alTerminar: { _ in
            DispatchQueue.main.async {
                alCerrar()   // ya escrita la partida: quien sale marca su pausa rápida (octava revisión del 14 dic 2026)
                for d in guardados { UnsafeRawPointer(bitPattern: d).map { Unmanaged<AnyObject>.fromOpaque($0).release() } }
            }
        })
        return false
    }
}


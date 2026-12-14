import UIKit

// El contrato entre Orbital y un motor de juego que vive dentro de la app (DL-A, 2 dic 2026). Este mismo archivo lo compilan
// la app y el motor; lo que los une al cargar el motor (`Bundle.load()`) es el nombre de Objective-C de cada protocolo, así
// que no se renombran. La app nunca enlaza el motor: sin él (Plus, App Store, Mac, la CI) todo sigue como antes.

/// Un motor: arma la pantalla de un juego de las consolas que sabe abrir.
@MainActor @objc(OrbitalMotorJuego) public protocol OrbitalMotorJuego: NSObjectProtocol {
    /// Versión del motor y de sus núcleos, para el diagnóstico («Delta 2.0 · DeltaCore 869042a…»).
    var version: String { get }
    /// Las consolas que abre, con los ids de Orbital («gb», «gbc», «gba», «nds»).
    var consolas: [String] { get }
    /// Abre `rom` con su partida en `partida` (el .sav o .dsv que lee al empezar y escribe al guardar). `alPausar` se llama con
    /// el botón de menú del mando o de la piel. Nil si no puede abrirlo.
    func jugar(rom: URL, consola: String, partida: URL, alPausar: @escaping @MainActor () -> Void) -> OrbitalJuegoAbierto?
    /// DL-4: el catálogo de trucos del DS (CheatBase de Delta, tablas `juegos` y `trucos`), ya abierto en Caches. Opcional:
    /// un motor armado antes de DL-4 no lo trae y Orbital solo ofrece escribirlos a mano.
    @objc optional var catalogoDeTrucos: URL? { get }
    /// DL-5: lee una piel `.deltaskin`: [nombre, identificador, consola de Orbital («gba», «gbc», «nds»)], o nil si no es
    /// una piel que el motor sepa abrir.
    @objc optional func leerPiel(_ url: URL) -> [String]?
}

/// Un juego abierto dentro de Orbital.
@MainActor @objc(OrbitalJuegoAbierto) public protocol OrbitalJuegoAbierto: NSObjectProtocol {
    /// La pantalla del juego con sus controles (la piel); Orbital la pone a pantalla completa.
    var pantalla: UIViewController { get }
    func pausar()
    func seguir()
    /// Congela el juego en silencio (la app inactiva o en segundo plano, una llamada), sin la pausa de Orbital: al volver,
    /// sigue solo. Sin él (un motor viejo), `pausar`.
    @objc optional func congelar()
    /// Escribe la partida en su archivo, sin detener el juego.
    func guardar()
    /// Guarda la partida y detiene el juego (y su audio).
    func terminar()
    /// Como `terminar`, y `despues` corre en el hilo principal cuando la partida ya quedó escrita (aunque el cierre haya
    /// esperado a un momento que se escribía). Opcional para los motores de antes.
    @objc optional func terminar(despues: @escaping @MainActor () -> Void)
    /// Guardado rápido: una foto de todo el estado, solo en este aparato.
    func guardarEstado(en url: URL) -> Bool
    func cargarEstado(de url: URL) -> Bool
    /// 1 es normal; hasta `velocidadMaxima` (GBC ×4, GBA ×3, DS ×3).
    var velocidad: Double { get set }
    var velocidadMaxima: Double { get }
    /// El cuadro actual del juego, sin controles (la foto de dónde te quedaste).
    func foto() -> UIImage?
    /// DL-4: activa un truco (`codigo` con su forma, una línea por código; `formato` como «Action Replay»). false si el
    /// núcleo no lo acepta. Opcional para que un motor anterior no tumbe la app: sin él, Orbital no muestra «Trucos».
    @objc optional func activarTruco(_ codigo: String, formato: String) -> Bool
    @objc optional func desactivarTruco(_ codigo: String)
    /// DL-5: pone una piel importada (nil: la estándar, que es la de Orbital). false si no es de esta consola. En una postura que la piel no trae
    /// (acostado, el Duo abierto) se ve la estándar.
    @objc optional func ponerPiel(_ url: URL?) -> Bool
    /// Pausa rápida: el juego arranca en este estado (el instante en que lo dejaste) en vez del principio de su partida.
    /// Se llama antes de que el juego corra; el motor lo carga en cuanto arranca.
    @objc optional func continuarDesde(_ url: URL)
    /// PM1: el sonido del juego, prendido o apagado (no toca el del iPhone ni el del reproductor).
    @objc optional func ponerSonido(_ prendido: Bool)
    /// PM5: mantener apretado el botón «Orbital» de la piel acelera mientras lo sostienes; soltarlo regresa a la velocidad
    /// normal sin abrir la pausa. Un toque corto sigue abriendo la pausa.
    @objc optional var acelerarAlSostener: Bool { get set }
    /// HB-B: avisa la velocidad al empezar a sostener «Orbital» (la máxima) y al soltarlo (la de antes), para que Orbital
    /// diga «×3» solo mientras lo sostienes.
    @objc optional func alAcelerar(_ avisar: @escaping @MainActor (Double) -> Void)
    /// UJ-3: los ajustes de jugar de Orbital (los mismos que leen las apps de consola): si se ven los botones de la pantalla,
    /// qué tanto y si vibran. Con un mando conectado se esconden de todos modos.
    @objc optional func ponerBotones(_ visibles: Bool, opacidad: Double, vibrar: Bool)
    /// Avisa cuando el juego escribe su partida (la de su menú, la que va a la TV) y esta cambió: Orbital dice «Partida
    /// guardada» en ese momento (Fer, 13 dic 2026: «no es claro el guardado»). Le pasa lo que quedó escrito, para no volver
    /// a leerlo (selector nuevo: un motor viejo, sin él, solo no avisa).
    @objc optional func alGuardarPartida(datos avisar: @escaping @MainActor (Data) -> Void)
    /// Guarda un momento sin trabar la pantalla: con el juego en pausa se escribe por detrás y luego se avisa.
    @objc optional func guardarEstadoPorDetras(_ url: URL, alTerminar: @escaping @MainActor (Bool) -> Void)
}

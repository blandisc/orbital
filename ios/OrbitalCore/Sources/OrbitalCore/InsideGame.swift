import Foundation

/// DL-A (2 dic 2026): Game Boy, Game Boy Color, GBA y DS se juegan dentro de Orbital con el motor de Delta, sin abrir la app
/// Delta. Solo en Ultra, solo en el iPhone (el motor no compila para la Mac y el iPad nunca es Ultra) y solo si el motor
/// viene en la app (lo copia el paso «Motores de juego dentro» de project.yml). Si falta algo, «Jugar» abre la app Delta
/// como antes: es el respaldo.
public enum InsideGame {
    /// Qué motor de juego dentro sirve a cada app de consola. Hoy solo el de Delta.
    public static let engines: Set<String> = ["delta"]

    /// ¿Este juego se abre dentro? `motorConsoles`: lo que dice el motor cargado (vacío si no hay motor).
    public static func plays(engine: String, console: String, edition: Edition, catalyst: Bool, motorConsoles: Set<String>) -> Bool {
        edition == .ultra && !catalyst && engines.contains(engine) && motorConsoles.contains(console.lowercased())
    }

    /// Las extensiones de ROM de cada consola que el motor abre. En Orbital, Game Boy y Game Boy Color viven dentro de
    /// «Game Boy Advance» (`GameConsole.of(system:)`), así que esa consola también acepta `.gb` y `.gbc` (DL-6).
    public static let romExtensions: [String: Set<String>] = [
        "gba": ["gba", "gbc", "gb"], "gb": ["gb", "gbc"], "gbc": ["gbc", "gb"], "nds": ["nds"],
    ]

    /// La consola de verdad de un ROM, por su extensión: es la que decide el núcleo (VBA-M, Gambatte o melonDS), los topes
    /// de acelerar, los trucos y las pieles. Sin extensión conocida, la de la ficha.
    public static func console(of rom: URL, fallback: String) -> String {
        switch rom.pathExtension.lowercased() {
        case "gba": "gba"
        case "gbc": "gbc"
        case "gb": "gb"
        case "nds": "nds"
        default: fallback.lowercased()
        }
    }

    /// El ROM dentro de la carpeta del juego (la que llena «Bajar»): el primero, por nombre, con extensión de su consola.
    public static func rom(in files: [URL], console: String) -> URL? {
        let exts = romExtensions[console.lowercased()] ?? []
        return files.filter { !$0.lastPathComponent.hasPrefix(".") && exts.contains($0.pathExtension.lowercased()) }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }.first
    }

    /// Dónde vive la partida: junto al ROM, con su nombre, como la guarda la TV (mGBA: `<ROM>.sav`; el DS, `.dsv`).
    public static func save(for rom: URL, console: String) -> URL {
        rom.deletingPathExtension().appendingPathExtension(console.lowercased() == "nds" ? "dsv" : "sav")
    }

    /// Cómo se llama esa partida en la TV: `<ROM>.sav` en todas (mGBA y melonDS la dejan así junto al ROM, `phone_games.auto_saves`).
    /// El DS de aquí la guarda como `.dsv` (los mismos bytes): sin esto la partida de la TV no se podía poner aquí (no
    /// coincidía con ningún archivo de la partida) y la de aquí nunca era «la misma» que la de la TV (13 dic 2026).
    public static func tvSave(for rom: URL) -> String { rom.deletingPathExtension().appendingPathExtension("sav").lastPathComponent }

    /// Si Delta ya usa el botón de inicio de este mando como su «menú» (la pausa; sostenido, acelerar): lo hace con todos
    /// los que no son MFi ni Joy-Con sueltos ni los de NES/SNES (`MFiGameController`: Xbox, PlayStation, Switch Pro…). Con
    /// esos Orbital no lo vigila: antes el mismo apretón pausaba y salía del juego a la vez (revisión del 13 dic 2026).
    public static func deltaUsesHome(productCategory: String) -> Bool {
        !["MFi", "Nintendo Switch Joy-Con (L)", "Nintendo Switch Joy-Con (R)",
          "Switch NES Controller", "Switch SNES Controller"].contains(productCategory)
    }

    /// Si «Partida guardada» se avisa en el momento en que el juego guarda (GS-A, Fer, 14 dic 2026: «Vamos con tus
    /// sugerencias»). En Game Boy y GBC no: Gambatte reescribe la partida sin que guardes (el reloj, la base) y Pokémon
    /// avisaba de más; ahí solo se dice al salir («Partida en el iPhone»). GBA y DS, sí.
    public static func announcesSaveAtOnce(console: String) -> Bool { !["gb", "gbc"].contains(console) }

    /// La línea de la partida en la pausa. `saved`: ✓ «se guardó hace…»; `pending`: ⓘ «guárdala desde el menú del juego»;
    /// `onExit`: neutra, sin marca, «Se guarda al salir · va a la TV». En GB y GBC siempre es la neutra: el núcleo reescribe
    /// la partida solo, así que no se puede afirmar que guardaste, ni decir que falta (revisión de 998859c69).
    /// PZM-A (14 dic 2026): `savedUntimed`, ✓ sin hora: hay partida (la que trajo la TV) pero no se sabe cuándo se guardó.
    public enum SaveLine: Equatable, Sendable { case saved, savedUntimed, pending, onExit }
    public static func saveLine(console: String, savedAt: Date?, hasSave: Bool = false) -> SaveLine {
        guard announcesSaveAtOnce(console: console) else { return .onExit }
        if savedAt != nil { return .saved }
        return hasSave ? .savedUntimed : .pending
    }

    /// Cuánto se espera la partida de la TV antes de abrir el juego de dentro (Fer, 14 dic 2026: «no funciona muy bien
    /// cuando escoges de qué partida traer… a eso me refiero con lo de no está funcionando con Kirby»). Sin elegir, lo que
    /// queda del telón (JR: abrir no espera 5 s), nunca menos de 0.3 s. Si elegiste la de la TV, lo que haga falta para
    /// traerla, hasta `chosenTVWait`: antes se le daba lo mismo (con la pregunta y la elección el telón ya se había ido y
    /// quedaban 0.3 s), la bajada no llegaba, el juego abría con la del iPhone y la elección quedaba para la próxima vez.
    ///
    /// Regla (14 dic 2026, Kirby otra vez, ya sin elegir): nunca se abre en silencio con una partida más vieja que la de la TV.
    /// Si la TV contesta (`tvAnswers`: la ficha le acaba de preguntar), se espera lo mismo que al elegirla, hasta
    /// `chosenTVWait`; con la partida ya junta la espera acaba en cuanto compara las huellas. Con la TV callada, la espera corta
    /// de JR, y aun así se alarga hasta `chosenTVWait` si la TV contesta a tiempo que trae una (`antesDeJugar(traer:)`). Si de
    /// plano no llega, el juego lo dice («Tu partida de la TV llegó tarde»). Antes: la ficha gastaba hasta 3 s preguntando, al
    /// telón le quedaban 0.3 s, la de la TV no alcanzaba y el núcleo creaba una en blanco que al salir subía (2–12 dic 2026).
    public static func saveWait(curtainLeft: Duration, choseTV: Bool, tvAnswers: Bool = false) -> Duration {
        choseTV || tvAnswers ? max(chosenTVWait, curtainLeft) : max(.milliseconds(300), curtainLeft)
    }
    public static let chosenTVWait: Duration = .seconds(8)

    /// Los topes de acelerar, como Delta: GB y GBC ×4, GBA y DS ×3.
    public static func maxSpeed(console: String) -> Double {
        switch console.lowercased() {
        case "gb", "gbc": 4
        case "gba", "nds": 3
        default: 1
        }
    }

    /// Cómo quedó tu partida al salir, según la nota de `OrbitalPartidas.ultimo` (el texto que deja al juntar con la TV):
    /// el nombre del caso de `GameItem.Save` que dice el aviso de la ficha.
    /// Qué se puede hacer en la pausa mientras pasa algo: con un momento escribiéndose o saliendo no se cierra la tarjeta por
    /// ningún camino (Seguir, Esc, tocar el juego, bajarla) ni se abre otro momento (revisión del 14 dic 2026).
    public struct PauseGate: Equatable, Sendable {
        public var leaving = false, writing = false
        public init(leaving: Bool = false, writing: Bool = false) { self.leaving = leaving; self.writing = writing }
        public var canClose: Bool { !leaving && !writing }
        public var canOpenMoment: Bool { !leaving && !writing }
    }

    public static func saveOutcome(note: String?, saveOnDisk: Bool) -> String {
        // VE-A (7 dic 2026): sin archivo de partida no hay nada que decir «guardado» ni que juntar con la TV.
        saveOnDisk ? saveOutcome(note: note) : "nothingSaved"
    }

    public static func saveOutcome(note: String?) -> String {
        guard let note else { return "pending" }   // no hubo con quién juntar: va al llegar a casa
        if ["al día", "mandada a la TV", "elegiste la de aquí", "traída de la TV", "elegiste la de la TV"].contains(note) { return "synced" }
        if note.hasPrefix("sin TV") || note.hasPrefix("se está jugando en la TV") { return "pending" }
        if note.hasPrefix("la TV todavía no guarda") { return "notShared" }
        if note.contains("se pregunta") { return "choose" }
        return "notYet"
    }

    /// La partida de un juego con la TV: la que Orbital ya conoce o, si no, el id del juego (como la app Delta).
    public static func partidaID(_ phone: PhoneGame) -> String { phone.partida ?? phone.id }
}

/// Cómo abre el juego de adentro según cómo tienes el iPhone (Fer, 13 dic 2026: «la pantalla bloqueada en modo horizontal
/// cerrado se quede así»). Primero cómo está la pantalla; si no está de lado, cómo lo sostienes; boca arriba, boca abajo o
/// sin saber (revisión del 14 dic 2026), como lo tenías la última vez que se supo; si nunca, parado.
public enum InsidePosture: String, Equatable, Sendable {
    case portrait, landscapeLeft, landscapeRight

    static let key = "games.inside.lastPosture"

    /// Anota cómo lo tenías, para la próxima vez aunque la app se cierre (revisión del 14 dic 2026: en frío no se sabía).
    public static func remember(_ posture: InsidePosture, defaults: UserDefaults = .standard) {
        defaults.set(posture.rawValue, forKey: key)
    }

    public static func remembered(defaults: UserDefaults = .standard) -> InsidePosture? {
        defaults.string(forKey: key).flatMap(InsidePosture.init(rawValue:))
    }

    /// `pantalla`: la orientación de la interfaz si está de lado. `teléfono`: la del teléfono si está de lado (ya traducida
    /// a la de la interfaz), `.portrait` si está parado, nil si está plano o no se sabe.
    /// Al abrir el juego: anota cómo tienes el teléfono (si se sabe) y decide con `opening` y lo último que se supo.
    public static func holding(screen: InsidePosture?, device: InsidePosture?, defaults: UserDefaults = .standard) -> InsidePosture {
        if let device { remember(device, defaults: defaults) }
        return opening(screen: screen, device: device, lastKnown: remembered(defaults: defaults))
    }

    public static func opening(screen: InsidePosture?, device: InsidePosture?, lastKnown: InsidePosture?) -> InsidePosture {
        if let screen, screen != .portrait { return screen }
        if let device { return device }
        return lastKnown ?? .portrait
    }
}

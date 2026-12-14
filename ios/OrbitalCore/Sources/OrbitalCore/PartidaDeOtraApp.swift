import Foundation

/// «Traer una partida de otra app» (Fer, 14 dic 2026: la partida más reciente de Kirby estaba en Delta de la App Store, que
/// guarda en su propia carpeta y no se junta con la TV). Delta la exporta como `<nombre del juego>.sav` (melonDS: `.dsv`;
/// SNES: `.srm`) y Orbital la recibe desde Archivos o «Abrir con…»: se reconoce el juego por el nombre, se revisa que sea una
/// partida de verdad y, al confirmar, se pone en el juego de adentro y sube a la TV. La de antes se guarda como anterior.
public enum PartidaDeOtraApp {
    /// Las extensiones de partida que se aceptan.
    public static let extensions: Set<String> = ["sav", "srm", "dsv"]

    public static func acepta(_ url: URL) -> Bool { extensions.contains(url.pathExtension.lowercased()) }

    /// Un juego de adentro al que se le puede poner la partida: el id de la TV, su nombre, el nombre de su ROM y su consola.
    public struct Juego: Equatable, Sendable {
        public let id: String
        public let titulo: String
        public let rom: String
        public let consola: String
        public init(id: String, titulo: String, rom: String, consola: String) {
            self.id = id; self.titulo = titulo; self.rom = rom; self.consola = consola
        }
    }

    /// El nombre para comparar: sin extensión, sin lo que va entre paréntesis o corchetes (región, versión), sin acentos,
    /// minúsculas y solo letras y números («Kirby & The Amazing Mirror (USA).sav» → «kirbytheamazingmirror»).
    public static func llave(_ nombre: String) -> String {
        var base = nombre.replacingOccurrences(of: #"\.[A-Za-z0-9]{1,4}$"#, with: "", options: .regularExpression)
        base = base.replacingOccurrences(of: #"\([^)]*\)|\[[^\]]*\]"#, with: " ", options: .regularExpression)
        return base.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en_US"))
            .filter { $0.isLetter || $0.isNumber }.lowercased()
    }

    /// Los juegos que pueden ser de este archivo, el más probable primero. Igual al nombre del ROM o del juego: ese. Si no,
    /// los que contienen el nombre del archivo o están contenidos en él (de 4 letras para arriba). Uno solo: es ese; varios
    /// o ninguno: se pregunta «¿De qué juego es?».
    public static func candidatos(archivo: String, juegos: [Juego]) -> [Juego] {
        let llaveArchivo = llave(archivo)
        guard !llaveArchivo.isEmpty else { return [] }
        let exactos = juegos.filter { llave($0.rom) == llaveArchivo || llave($0.titulo) == llaveArchivo }
        if !exactos.isEmpty { return exactos }
        guard llaveArchivo.count >= 4 else { return [] }
        return juegos.filter { juego in
            [llave(juego.rom), llave(juego.titulo)].contains { $0.count >= 4 && ($0.contains(llaveArchivo) || llaveArchivo.contains($0)) }
        }
    }

    public enum Falla: Equatable, Sendable {
        /// Sin nada adentro (todo 0x00 o 0xFF): es una memoria recién creada, no tu avance.
        case vacia
        /// No mide como una partida de esa consola: otro archivo, o de otra consola.
        case tamano(Int)
    }

    /// Los tamaños de la memoria de cada consola. GBA: EEPROM, SRAM y Flash; GB/GBC: la RAM del cartucho; DS: las de sus
    /// cartuchos. Cada uno puede traer el reloj al final: 16 bytes en GBA (mGBA), 44 o 48 en GB/GBC, 122 en DS (DeSmuME).
    /// `PartidaHash.tamanos` (OrbitalPartidas) es copia de esta tabla, y `PartidaDeOtraAppTests` lo comprueba.
    static let tamanos: [String: (base: Set<Int>, reloj: Set<Int>)] = [
        "gba": ([512, 2 * 1024, 8 * 1024, 32 * 1024, 64 * 1024, 128 * 1024], [0, 16]),
        "gb": ([512, 2 * 1024, 8 * 1024, 32 * 1024, 64 * 1024, 128 * 1024], [0, 44, 48]),
        "nds": ([512, 8 * 1024, 32 * 1024, 64 * 1024, 256 * 1024, 512 * 1024, 1024 * 1024, 2048 * 1024, 4096 * 1024, 8192 * 1024],
                [0, 122]),
    ]

    /// La partida sin la cola del reloj, si mide como una partida con reloj de `consola` (o de cualquiera, sin consola); si
    /// no, tal cual.
    static func sinReloj(_ datos: Data, consola: String? = nil) -> Data {
        let medidas = consola.map { tamanos[clave($0)].map { [$0] } ?? [] } ?? Array(tamanos.values)
        for medida in medidas {
            for extra in medida.reloj where extra > 0 && medida.base.contains(datos.count - extra) {
                return datos.prefix(datos.count - extra)
            }
        }
        return datos
    }

    static func clave(_ consola: String) -> String { ["gbc": "gb"][consola.lowercased()] ?? consola.lowercased() }

    /// nil si es una partida que esa consola puede leer; si no, por qué no.
    public static func revisar(_ datos: Data, consola: String) -> Falla? {
        let clave = clave(consola)
        if let medidas = tamanos[clave] {
            let cabe = medidas.reloj.contains { extra in medidas.base.contains(datos.count - extra) }
            guard cabe else { return .tamano(datos.count) }
        } else if datos.isEmpty || datos.count > 32 * 1024 * 1024 {
            return .tamano(datos.count)
        }
        return PartidaDelMotor.vacia(datos, consola: consola) ? .vacia : nil
    }
}

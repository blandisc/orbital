import Foundation

/// UJ-3 (Fernando, 3 dic 2026: «aplica a todas»): los ajustes de jugar se eligen una vez, en Orbital › Ajustes › Juegos, y
/// cada app de consola los lee de la carpeta compartida (`Juegos/Ajustes.json`), como lee el buzón. Cada app aplica lo que su
/// motor sabe hacer; lo muy propio de un motor (la resolución de Xbox, por ejemplo) se queda en esa app.
public struct AjustesDeJuego: Codable, Equatable, Sendable {
    /// Los botones dibujados en la pantalla (sin mando). Con un mando conectado se esconden solos, se diga lo que se diga.
    public var botones: Bool
    /// Qué tanto se ven los botones de la pantalla sobre el juego: 0.2 casi invisibles, 1 sólidos.
    public var opacidad: Double
    /// Vibrar al tocar un botón de la pantalla.
    public var vibracion: Bool
    /// El sonido del juego.
    public var sonido: Bool
    /// El idioma de los juegos que lo dejan elegir (el de la consola): «es» o «en».
    public var idioma: String

    public static let deSiempre = AjustesDeJuego(botones: true, opacidad: 0.7, vibracion: true, sonido: true, idioma: "es")

    public init(botones: Bool, opacidad: Double, vibracion: Bool, sonido: Bool, idioma: String) {
        self.botones = botones; self.opacidad = min(1, max(0.2, opacidad)); self.vibracion = vibracion; self.sonido = sonido
        self.idioma = idioma == "en" ? "en" : "es"
    }

    /// Un ajuste que falta (de un Orbital de antes, o uno nuevo que este no conoce) toma el de siempre: nunca se pierden todos.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let base = Self.deSiempre
        self.init(botones: (try? c.decode(Bool.self, forKey: .botones)) ?? base.botones,
                  opacidad: (try? c.decode(Double.self, forKey: .opacidad)) ?? base.opacidad,
                  vibracion: (try? c.decode(Bool.self, forKey: .vibracion)) ?? base.vibracion,
                  sonido: (try? c.decode(Bool.self, forKey: .sonido)) ?? base.sonido,
                  idioma: (try? c.decode(String.self, forKey: .idioma)) ?? base.idioma)
    }

    static func lugar(raiz: URL?) -> URL? { raiz?.appendingPathComponent("Ajustes.json") }

    /// La app de consola (y Orbital, para enseñarlos): los de la carpeta, o los de siempre si no hay o no se leen.
    public static func leer(raiz: URL? = CarpetaCompartida.juegos) -> AjustesDeJuego {
        guard let url = lugar(raiz: raiz), let data = FileManager.default.contents(atPath: url.path),
              let ajustes = try? JSONDecoder().decode(AjustesDeJuego.self, from: data) else { return .deSiempre }
        return ajustes
    }

    /// Orbital: los guarda al cambiar uno.
    public func guardar(raiz: URL? = CarpetaCompartida.juegos) throws {
        guard let url = Self.lugar(raiz: raiz) else { throw CocoaError(.fileNoSuchFile) }
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(self).write(to: url, options: .atomic)
    }
}

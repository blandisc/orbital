import Foundation

/// Cuándo guardó el juego su partida por última vez de verdad (revisión del 14 dic 2026): la pausa lo dice. No es la fecha
/// del archivo, que cambia también al traer la de la TV o cuando el núcleo vuelve a escribir lo mismo: se anota la hora con
/// la huella de lo que quedó y solo vale mientras la partida siga siendo esa.
public enum UltimoGuardado {
    static func clave(_ partida: String) -> String { "games.inside.saved.\(partida)" }

    /// La hora del último guardado de verdad, si la partida de ahora es la que se anotó.
    public static func leer(_ partida: String, ahora: Data?, defaults: UserDefaults = .standard) -> Date? {
        guard let ahora, let anotado = defaults.dictionary(forKey: clave(partida)),
              let huella = anotado["huella"] as? String, let fecha = anotado["fecha"] as? Date,
              huella == PartidaDelMotor.huella(ahora) else { return nil }
        return fecha
    }

    /// El juego guardó algo nuevo: se anota la hora con lo que quedó.
    public static func anotar(_ partida: String, datos: Data, fecha: Date = .now, defaults: UserDefaults = .standard) {
        defaults.set(["huella": PartidaDelMotor.huella(datos), "fecha": fecha], forKey: clave(partida))
    }
}

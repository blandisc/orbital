import Foundation

/// El país de Orbital (para lo popular de tus plataformas): el de tu zona horaria, o el que elijas en Ajustes.
extension AppSettings {
    /// Los países de «País» en Ajustes, más el tuyo si no está entre ellos (30 nov 2026: un iPhone de Guatemala o Brasil
    /// veía el renglón en blanco, porque su país no era una opción).
    public static func regionChoices(including current: String) -> [String] {
        let base = ["MX", "US", "ES", "AR", "CO", "CL", "PE"]
        return base.contains(current) || current.isEmpty ? base : base + [current]
    }
    /// Dónde estás: el país de tu zona horaria si se sabe (una Mac en inglés de EE. UU. en Monterrey pedía el Top 10 de
    /// Estados Unidos; Fernando, 17 nov 2026: «el top 10 de Netflix sigue sin seguir el top 10»); si no, el país del idioma y
    /// región del aparato; si no, México.
    public static var phoneRegion: String {
        if let zone = zoneRegion(TimeZone.current.identifier) { return zone }
        let code = Locale.current.region?.identifier ?? ""
        return code.count == 2 && code.allSatisfy(\.isLetter) ? code.uppercased() : "MX"
    }

    /// El país de una zona horaria de América Latina o España («America/Monterrey» → MX); nil si no es una de ellas (Estados
    /// Unidos y Canadá comparten zonas: ahí manda el idioma y región).
    public static func zoneRegion(_ identifier: String) -> String? {
        let city = identifier.split(separator: "/").dropFirst().joined(separator: "/")
        guard identifier.hasPrefix("America/") || identifier.hasPrefix("Europe/") else { return nil }
        for (code, cities) in zoneCities where cities.contains(city) { return code }
        return nil
    }

    static let zoneCities: [(String, Set<String>)] = [
        ("MX", ["Mexico_City", "Monterrey", "Tijuana", "Cancun", "Merida", "Chihuahua", "Hermosillo", "Mazatlan", "Matamoros",
                "Ojinaga", "Bahia_Banderas", "Ciudad_Juarez"]),
        ("AR", ["Buenos_Aires", "Argentina/Buenos_Aires", "Argentina/Cordoba", "Argentina/Mendoza", "Cordoba"]),
        ("CO", ["Bogota"]), ("CL", ["Santiago"]), ("PE", ["Lima"]), ("VE", ["Caracas"]), ("EC", ["Guayaquil"]),
        ("GT", ["Guatemala"]), ("CR", ["Costa_Rica"]), ("PA", ["Panama"]), ("SV", ["El_Salvador"]), ("HN", ["Tegucigalpa"]),
        ("NI", ["Managua"]), ("DO", ["Santo_Domingo"]), ("UY", ["Montevideo"]), ("PY", ["Asuncion"]), ("BO", ["La_Paz"]),
        ("ES", ["Madrid"]),
    ]
}

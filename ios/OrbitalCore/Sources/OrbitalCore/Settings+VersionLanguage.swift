import Foundation

extension TitlePreferences {
    /// El idioma de una pista como lo conocen las versiones (banderas, palabras y nombres de idioma): «yue» y «cmn» → «zh»,
    /// «fil» → «tl», «cn» (como lo dice TMDB) → «zh»; nil si las versiones no lo conocen (revisión 8, 14 dic 2026). Para guardar el del título y para la órbita
    /// del panel; el reproductor sigue con el de la pista («yue»).
    public static func versionLanguage(_ raw: String?) -> String? {
        guard let code = SubtitleLanguage.code(raw) else { return nil }
        let normalized = ["yue": "zh", "cmn": "zh", "cn": "zh", "nan": "zh", "hak": "zh", "wuu": "zh", "fil": "tl", "nob": "nb"][code] ?? code
        return knownVersionLanguages.contains(normalized) ? normalized : nil
    }

    static let knownVersionLanguages: Set<String> = Set(
        (Streams.flagLanguages.map(\.1) + Streams.wordLanguages.map(\.1) + Array(LanguageFlags.country.keys))
            .map { String($0.split(separator: "-").first ?? "") }.filter { !$0.isEmpty })
}

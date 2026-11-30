import Foundation

/// Lo que se elige solo: las versiones cuyo nombre no tiene nada que ver con el título quedan fuera.
extension Streams {
    /// Para lo que se elige solo («Ver», «Continuar», lo pedido): si alguna menciona el título, las que no lo mencionan
    /// quedan fuera. Pesaban solo −500 y tu idioma más: «Porrada 2026 DUAL» (otra película, «español tal vez») salió en vez
    /// de «You Can See Everything» (Fernando, 28 nov 2026). A mano, en «Versión», se siguen pudiendo elegir.
    /// Solo las que no comparten ni una palabra con el título (`unrelatedName`): «Dexter Resurreccion» (latino, sin acento ni
    /// TMDB) sigue siendo la recomendada de «Dexter: Resurrection» (escenario 27 de Real-Debrid).
    public static func namingTheTitle(_ found: [Source]) -> [Source] {
        found.contains { !$0.unrelatedName } ? found.filter { !$0.unrelatedName } : found
    }

    /// ¿Comparte el nombre alguna palabra de 4 letras o más de algún título? (más flojo que `mentionsTitle`).
    public static func sharesATitleWord(_ titles: [String], _ text: String) -> Bool {
        if titles.isEmpty || matches(scriptFree, text) { return true }
        let words = Set(plain(text).split(separator: " ").map(String.init))
        let significant = titles.flatMap { plain($0).split(separator: " ").map(String.init).filter { $0.count >= 4 && !stopwords.contains($0) } }
        return significant.isEmpty || significant.contains(where: words.contains)
    }
}

import XCTest

/// DS-2 (Fernando, 7 dic 2026): una esquina por papel. `DS.Radius.card` (8) para pósters, tarjetas y renglones;
/// `DS.Radius.sheet` (16) para hojas, portadas y arte grande. xs/sm/md y lg/xl/xxl siguen como alias de design/tokens.json
/// (compartido con la TV) hasta coordinar el renombre. Antes un póster usaba `sm` o `md` al azar (valían lo mismo) y la escena
/// de Trakt de la guía escribía 12 a mano. Regla en `docs/ios-interfaz.md` § «Esquinas».
extension DesignRulesTests {
    func testUnaEsquinaPorPapel() throws {
        let files = try sources()
        // Los pósters y las entradas: siempre `card` (o `sheet` en el arte grande), nunca los alias.
        let roles = ["Posters.swift", "Entradas.swift", "Entradas+ParaTi.swift", "Saga.swift", "HomeMoment.swift"]
        check(hits(#"DS\.Radius\.(xs|sm|md|lg|xl|xxl)\b"#, in: files, skip: { !roles.contains($0.name) }),
              "Los pósters y las entradas usan DS.Radius.card o DS.Radius.sheet")
        // Ninguna esquina escrita a mano fuera de los tokens; los dibujos de aparatos (la guía, Aprende) llevan las de su aparato.
        let drawing = { (f: Source) in f.name.hasPrefix("BrandGuide") && !f.name.hasPrefix("BrandGuideTrakt") || f.path.contains("Lessons/") }
        check(hits(#"cornerRadius:\s*[0-9]"#, in: files, skip: { self.isTokens($0) || drawing($0) }, unless: #"cornerRadius:\s*4,"#),
              "Una esquina sale de DS.Radius, no de un número")
        let tokens = try String(contentsOf: repo.appendingPathComponent("ios/App/Sources/Design/Tokens.swift"), encoding: .utf8)
        XCTAssertTrue(tokens.contains("static let card = md, sheet = lg"), "card = 8 y sheet = 16")
    }
}

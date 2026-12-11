import XCTest

/// DS-3 (Fernando, 7 dic 2026): las animaciones usan `DS.Motion.*` / `DesignTokens.Motion.*` (fast 0,14 · base 0,22 · slow
/// 0,32 · enter 0,52 · tint 0,7), no duraciones sueltas. Antes 0,22, 0,32 y 0,14 aparecían repetidas con otro nombre (el
/// cartel que se va, la carta que vuela) y 0,42 estaba escrito a mano junto a `growDuration`. Las opacidades no cuentan.
/// Regla en `docs/ios-interfaz.md` § «Al tocar».
extension DesignRulesTests {
    /// Las coreografías con su propio rebote (la guía, la bienvenida, la luna), cada una con su motivo.
    static let allowedTimings: [String: String] = [
        "Tokens+Guide.swift": "la guía: rebotes propios de su coreografía (avatar, insignia, la cuenta que sube)",
        "Tokens+Learn.swift": "Aprende: el saltito del ícono de cada renglón, parte de la escena",
        "Tokens+Screens.swift:131": "la bienvenida: cada letra entra con su retraso",
        "Tokens+Screens.swift:133": "la bienvenida: el planeta y su anillo entran con un resorte corto",
        "Tokens+Screens.swift:134": "la bienvenida: la luna rebota al llegar",
        "Tokens+Screens.swift:135": "la bienvenida: lo que se va, con su propio resorte",
        "Tokens+Screens.swift:137": "la bienvenida: el fondo se abre un poco después del vuelo",
    ]

    func testLasDuracionesSalenDeDesignTokens() throws {
        let files = try sources()
        let loose = hits(#"(spring|easeOut|easeIn|easeInOut|linear|smooth|snappy|bouncy)\(duration:\s*[0-9]"#, in: files)
            .filter { hit in !Self.allowedTimings.keys.contains { hit.hasPrefix("Design/\($0):") } }
        check(loose, "Una animación usa DS.Motion.* o DesignTokens.Motion.*; si de verdad necesita otra, va en allowedTimings con su motivo")
    }

    /// Un valor, un nombre: una duración igual a la de un token se escribe con el token (antes 220 ms, 0,22 y `base` eran tres).
    func testUnValorUnNombre() throws {
        let tokens = try sources(["Design"]).filter(isTokens)
        let ms = hits(#"Duration\s*=\s*\.milliseconds\((140|220|320|520)\)"#, in: tokens)
        let seconds = hits(#"\b\w*([dD]uration|[fF]ly|[tT]hrow|[lL]eave)\w*\s*(:\s*Double)?\s*=\s*0\.(14|22|32|52)\b"#, in: tokens)
        check(ms + seconds, "Esa duración ya tiene nombre en DesignTokens.Motion: úsalo")
        let motion = try String(contentsOf: repo.appendingPathComponent("ios/App/Sources/Design/Tokens.swift"), encoding: .utf8)
        XCTAssertNil(motion.range(of: #"spring\(duration: 0\.(36|42)"#, options: .regularExpression), "speedAppear / speedMorph usan slow y growDuration")
    }
}

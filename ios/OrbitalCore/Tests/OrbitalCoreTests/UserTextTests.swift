import XCTest
@testable import OrbitalCore
import OrbitalAddons

/// F10: los errores con tipo (red, Trakt, Real-Debrid, descargas) se traducen por su clave, sin reconocer el texto por su forma.
/// Esta prueba cuida que cada clave exista en el catálogo con su traducción, que el español sea el de siempre, y lista lo que
/// todavía se traduce por la forma (lo que falta pasar a tipos).
final class UserTextTests: XCTestCase {
    var catalog: [String: Any] {
        get throws {
            var url = URL(fileURLWithPath: #filePath)
            for _ in 0..<4 { url.deleteLastPathComponent() }
            let data = try Data(contentsOf: url.appendingPathComponent("App/Resources/Localizable.xcstrings"))
            return try XCTUnwrap((try JSONSerialization.jsonObject(with: data) as? [String: Any])?["strings"] as? [String: Any])
        }
    }

    func english(_ key: String, in strings: [String: Any]) -> String? {
        let entry = strings[key] as? [String: Any]
        let en = (entry?["localizations"] as? [String: Any])?["en"] as? [String: Any]
        return (en?["stringUnit"] as? [String: Any])?["value"] as? String
    }

    /// Los textos fijos de cada familia (los de datos libres, como lo que dice el sistema, no tienen clave propia).
    var typed: [UserFacingError] {
        [TraktError.network("x"), TraktError.http(503),
         DebridError.malformedToken, DebridError.invalidToken, DebridError.network("x"), DebridError.unexpected, DebridError.notEnoughPoints,
         DownloadError.notEnoughSpace(needed: 2_500_000_000, free: 1_000_000_000), DownloadError.alreadyDownloaded, DownloadError.noURL,
         DownloadError.unsafePath,
         CinemetaError.network("x"), CinemetaError.unexpected, CinemetaError.notFound]
    }

    /// Textos con esa forma que nunca pasan por `Strings.message`: los arma una vista con `Text("…\(x)")` y SwiftUI los busca
    /// en el catálogo directo (AddonPieces: quién no contestó a tiempo).
    static let builtByAView = ["No contestaron a tiempo: %@", "No contestó a tiempo: %@"]

    func testEveryTypedKeyIsInTheCatalogWithItsTranslation() throws {
        let strings = try catalog
        let missing = typed.map(\.userText.key).filter { english($0, in: strings) == nil }
        XCTAssertEqual(missing, [], "una clave de error sin traducción en el catálogo")
    }

    func testTheSpanishIsTheSameAsBefore() {
        XCTAssertEqual("\(TraktError.network("sin red"))", "No pude conectar con Trakt: sin red")
        XCTAssertEqual("\(TraktError.http(503))", "Trakt respondió HTTP 503")
        XCTAssertEqual("\(TraktError.auth("Vuelve a conectar Trakt."))", "Vuelve a conectar Trakt.")
        XCTAssertEqual("\(DownloadError.notEnoughSpace(needed: 2_500_000_000, free: 1_000_000_000))", "Faltan 1.5 GB")
        XCTAssertEqual("\(DownloadError.noURL)", "Esta versión no tiene un enlace para descargar.")
        XCTAssertEqual("\(DebridError.network("x"))", "No pude hablar con Real-Debrid. Revisa tu conexión.")
        XCTAssertEqual("\(NetworkError("Tiempo agotado"))", "Tiempo agotado")
        XCTAssertEqual(UserText("No pude conectar con Trakt: %@", .nested(UserText("Tiempo agotado"))).description,
                       "No pude conectar con Trakt: Tiempo agotado")
    }

    /// Lo que la app todavía traduce reconociendo el texto por su forma (`Strings.message`): los errores con causa que arman
    /// los modelos en español («No pude …: <la causa>»). Cada uno que pase a un tipo sale de esta lista; uno nuevo con esa
    /// forma tiene que entrar aquí a propósito (mejor: que nazca con tipo).
    func testWhatIsStillTranslatedByItsShape() throws {
        let strings = try catalog
        let byType = Set(typed.map(\.userText.key))
        let shapes = strings.keys.filter { key in
            key.hasSuffix(": %@") && english(key, in: strings) != nil
                && ["No pude", "No contest", "Infuse no pudo"].contains(where: key.hasPrefix)
        }
        XCTAssertEqual(shapes.filter { !byType.contains($0) && !Self.builtByAView.contains($0) }.sorted(), Self.stillByShape)
        XCTAssertTrue(byType.contains("No pude conectar con Trakt: %@"), "lo de las familias ya no depende de la forma")
        XCTAssertTrue(byType.contains("No pude leer el catálogo: %@"), "Cinemeta, con tipo desde el 11 nov 2026")
    }

    /// Revisión del 11 nov 2026: de 10 a 4. Salieron Cinemeta (ya con tipo), tres textos que nadie armaba ya («No pude
    /// marcarlo», «No pude pedir las fuentes», «Infuse no pudo reproducirlo»: fuera del catálogo) y los dos de una vista.
    static let stillByShape = [
        "No pude cambiar tu lista de Trakt: %@",
        "No pude cambiar tus favoritos de Trakt: %@",
        "No pude crear la lista: %@",
        "No pude guardar el archivo: %@",
    ]
}

/// Lo que devuelve `UserMessages.humanize` (sin red, servicio caído, sesión cerrada, error del código) también sale en inglés:
/// cada salida, fija o con lo que se intentaba adelante («%@. Revisa tu conexión…»), tiene su traducción en el catálogo
/// (30 nov 2026: «No pude cambiar tu lista. Revisa tu conexión e intenta de nuevo.» salía en español con la app en inglés).
final class HumanizedInEnglishTests: XCTestCase {
    func testEveryHumanizedOutputHasItsTranslation() throws {
        let strings = try UserTextTests().catalog
        let lead = "No pude cambiar tu lista"
        let samples = ["HTTP 503", "HTTP 401", "The Internet connection appears to be offline.", "Optional(x) DecodingError",
                       "no space left on device"]
        var missing: [String] = []
        for sample in samples {
            for raw in [sample, "\(lead): \(sample)"] {
                let out = UserMessages.humanize(raw)
                let key = out.hasPrefix(lead + ". ") ? "%@." + out.dropFirst(lead.count + 1) : out
                let byDevice = ((strings[key] as? [String: Any])?["localizations"] as? [String: Any])?["en"] as? [String: Any]
                if UserTextTests().english(key, in: strings) == nil, byDevice?["variations"] == nil { missing.append(key) }
            }
        }
        XCTAssertEqual(Set(missing), [], "una salida de humanize sin traducción (agrégala a RUNTIME_KEYS en scripts/ios_strings.py)")
    }
}

/// La actividad en vivo y la de descargas arman su frase pegando un Text detrás de otro (`Text("\(parts)En pausa")`) o con
/// enteros: SwiftUI busca «%@En pausa» o «Orbital · %lld de %lld listas», no las piezas. Sin esas claves salían en español con
/// la app en inglés (30 nov 2026).
final class LiveActivityWordsTests: XCTestCase {
    func testTheJoinedPhrasesHaveTheirEnglish() throws {
        let t = UserTextTests(), strings = try t.catalog
        let keys = ["%@En pausa", "%@En vivo", "%@termina a las %@", "Orbital · %lld de %lld listas", "%lld de %lld listas",
                    "Todos tus momentos, %lld de %lld", "Se borró el más viejo (caben %lld)", "%@ conectado"]
        XCTAssertEqual(keys.filter { t.english($0, in: strings) == nil }, [])
        for wrong in ["Orbital · %@ de %@ listas", "Todos tus momentos, %@ de %@", "Se borró el más viejo (caben %@)"] {
            XCTAssertNil(strings[wrong], "con enteros la clave lleva %lld; la de %@ nunca coincide («\(wrong)»)")
        }
    }
}

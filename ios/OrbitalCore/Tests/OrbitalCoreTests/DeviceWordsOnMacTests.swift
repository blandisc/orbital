import XCTest

/// IOS-12 · en la Mac la app de iPad («Diseñada para iPad») se presenta como iPad: la variante por aparato del catálogo de
/// textos le diría «Solo de este iPad». Las frases de «este iPhone» que también ve la Mac (Real-Debrid) eligen la palabra en el
/// código con `ThisDevice.platform` (que sí sabe que es «mac») y cada versión de Mac está en el catálogo, en inglés también.
final class DeviceWordsOnMacTests: XCTestCase {
    private var ios: URL {
        var url = URL(fileURLWithPath: #filePath)
        for _ in 0..<4 { url.deleteLastPathComponent() }
        return url
    }

    private func source(_ path: String) throws -> String {
        try SourceCache.text(ios.appendingPathComponent("App/Sources/\(path)"))
    }

    static let macPairs = [
        ("Solo de este iPhone", "Solo de esta Mac"),
        ("Seguir con la de este iPhone", "Seguir con la de esta Mac"),
        ("Sale de real-debrid.com/apitoken. Se guarda en este iPhone y, si usas el llavero de iCloud, también lo ven tus otros aparatos Apple.",
         "Sale de real-debrid.com/apitoken. Se guarda en esta Mac y, si usas el llavero de iCloud, también lo ven tus otros aparatos Apple."),
    ]

    func testTheMacWordIsChosenInCode() throws {
        let device = try source("Platform/DeviceInfo.swift")
        XCTAssertTrue(device.contains(#"ThisDevice.platform == "mac" ? Text(mac) : Text(key)"#), "la palabra de la Mac la elige el código")
        let screens = try source("Screens/DebridAccountView.swift") + source("Screens/DebridSharedSection.swift")
        for (iphone, mac) in Self.macPairs {
            XCTAssertTrue(screens.contains("DeviceWords.text(\"\(iphone)\"") && screens.contains("mac: \"\(mac)\""), "«\(iphone)» sin su versión de Mac en el código")
        }
    }

    func testEveryMacSentenceIsTranslated() throws {
        let data = try Data(contentsOf: ios.appendingPathComponent("App/Resources/Localizable.xcstrings"))
        let strings = try XCTUnwrap((try JSONSerialization.jsonObject(with: data) as? [String: Any])?["strings"] as? [String: Any])
        for (_, mac) in Self.macPairs {
            let entry = try XCTUnwrap(strings[mac] as? [String: Any], "«\(mac)» no está en el catálogo")
            let english = ((entry["localizations"] as? [String: Any])?["en"] as? [String: Any])?["stringUnit"] as? [String: Any]
            XCTAssertNotNil(english?["value"], "«\(mac)» sin inglés")
        }
    }

    /// La Mac lee su propia versión de cada texto (26 nov 2026). Una app del iPad en la Mac recibía la variante «ipad» del
    /// catálogo: «Como el iPad» en Apariencia, «Toca uno» en Complementos. `MacStrings` (solo en la Mac) busca primero la
    /// variante «mac»; aquí se cuida que esté instalado y que todo texto por aparato tenga su versión de Mac, que diga «haz
    /// clic» y no «toca». (Antes, MT1 pedía que la variante del iPad dijera «dispositivo» porque era la que veía la Mac.)
    func testTheMacReadsItsOwnVariant() throws {
        XCTAssertTrue(try source("OrbitalApp.swift").contains("MacStrings.install()"), "la app instala los textos de la Mac al arrancar")
        let mac = try source("Platform/MacStrings.swift")
        XCTAssertTrue(mac.contains("guard ProcessInfo.onMac"), "solo en la Mac")
        XCTAssertTrue(mac.contains(#"device["mac"]"#), "lee la variante «mac» del catálogo")
        let data = try Data(contentsOf: ios.appendingPathComponent("App/Resources/Localizable.xcstrings"))
        let strings = try XCTUnwrap((try JSONSerialization.jsonObject(with: data) as? [String: Any])?["strings"] as? [String: Any])
        var missing: [String] = [], touch: [String] = []
        for (key, entry) in strings {
            for (language, loc) in ((entry as? [String: Any])?["localizations"] as? [String: Any]) ?? [:] {
                guard let device = ((loc as? [String: Any])?["variations"] as? [String: Any])?["device"] as? [String: Any] else { continue }
                guard let value = ((device["mac"] as? [String: Any])?["stringUnit"] as? [String: Any])?["value"] as? String else {
                    missing.append("\(language): \(key)"); continue
                }
                if value.range(ofRegex: #"\b([Tt]oca|[Tt]ocas|[Tt]ap)\b"#) != nil { touch.append(value) }
            }
        }
        XCTAssertEqual(missing, [], "todo texto por aparato trae su versión de Mac")
        XCTAssertEqual(touch, [], "en la Mac se hace clic, no se toca")
    }

    /// La Mac no ofrece lo que no tiene: datos móviles («Con datos móviles», «Solo con Wi‑Fi») ni cambiar el ícono de la app.
    func testTheMacOffersNoCellular() throws {
        let settings = try source("Screens/SettingsView.swift"), downloads = try source("Screens/DownloadsView.swift")
        for (code, row) in [(settings, "SettingsChoiceRow(title: \"Con datos móviles\""), (settings, "DSToggleRow(\"Solo con Wi‑Fi\""),
                            (downloads, "DSToggleRow(\"Solo con Wi‑Fi\""), (settings, "Section(\"Ícono de la app\")")] {
            let lines = code.components(separatedBy: "\n")
            for (i, line) in lines.enumerated() where line.contains(row) {
                let before = lines[max(0, i - 2)...i].joined(separator: "\n")
                XCTAssertTrue(before.contains("!ThisDevice.isMac"), "«\(row)» no sale en la Mac")
            }
        }
    }

    /// Un texto que dice «este iPhone» o «tu iPhone» lleva su versión de iPad y de Mac en el catálogo (9 dic 2026: en la Mac el
    /// reproductor decía «No cabe en tu iPhone»). Solo se quedan sin ella los de juegos y de la TV, que la Mac y el iPad no ven
    /// (no se conectan a la TV).
    static let onlyOnThePhone: Set<String> = [
        "Listo para jugar en tu iPhone sin la TV.", "%@ en tu iPhone", "%@ ya está en tu iPhone", "%@, en tu iPhone", "%lld en tu iPhone", "%lld juegos ya están en tu iPhone",
        "Actualiza Orbital en este iPhone para usar esto.", "Bajar al iPhone",
        "En este aparato, Orbital no controla la TV. Usa tu iPhone.", "En este iPhone",
        "Esperando a tu iPhone · desbloquéalo cerca de tu Mac",   // Switch: tu Mac lo instala en tu iPhone, también desde el iPad
        "En la TV, «Juegos en tu iPhone» dice cómo juntarlos.", "En la TV, «Juegos en tu iPhone» dice cómo.",
        "En su ficha, «Bajar al iPhone»: tu Mac lo arma y te lo instala. Tu partida se queda en la TV.",
        "Falta %@ en tu iPhone", "Falta StikDebug en tu iPhone", "Juegos en tu iPhone",
        "La foto llega la próxima vez que salgas del juego en tu iPhone.",
        "No se pudo abrir el archivo. Cópialo a «En mi iPhone» en Archivos y elígelo de ahí.",   // modo rápido de Juegos
        "Baja el juego a tu iPhone para ponerle esta partida", "Baja el juego a tu iPhone y vuelve a abrir el archivo",   // partida de otra app (PO-A): solo Ultra en el iPhone
        "La de ahora · llegó de tu iPhone",   // Partidas de un juego de dentro
        "Se borra la copia de tu OneDrive. El juego se queda en la TV y en tu iPhone. Fuera de casa no se podrá bajar.",
        "La TV ya no reconoce este iPhone",   // el control de la TV: la Mac y el iPad no se conectan a ella
        "Solo en este iPhone",   // los momentos del juego de dentro (solo hay en el iPhone)
        "Solo tu iPhone o la TV pueden quitar otro aparato.", "Uno de tu iPhone", "Y tu iPhone ya es el control de tu TV.",
        "en tu iPhone", "en tu iPhone, revisa tu partida", "síguela en mi iPhone",
        // Xbox (15 dic 2026): la app de la consola se instala desde tu Mac en tu iPhone; la Mac y el iPad no juegan Xbox.
        "Se instala desde tu Mac, con el iPhone cerca. Mientras, se juega en la TV.",
        "Se actualiza desde tu Mac, con el iPhone cerca. Mientras, se juega en la TV.",
        "Su permiso de Apple se acabó: se reinstala desde tu Mac, con el iPhone cerca. Tu partida se queda en la TV.",
    ]

    func testEveryIPhoneSentenceHasItsMacVersion() throws {
        let data = try Data(contentsOf: ios.appendingPathComponent("App/Resources/Localizable.xcstrings"))
        let strings = try XCTUnwrap((try JSONSerialization.jsonObject(with: data) as? [String: Any])?["strings"] as? [String: Any])
        let mentions = try NSRegularExpression(pattern: "(este|tu|al|del|el|mi) iPhone")
        var missing: [String] = []
        for (key, entry) in strings where !Self.onlyOnThePhone.contains(key) && !key.hasPrefix("Instalando en tu iPhone") {   // juegos: lo instala tu Mac en tu iPhone, también desde el iPad o la Mac
            guard mentions.firstMatch(in: key, range: NSRange(key.startIndex..., in: key)) != nil else { continue }
            let es = ((entry as? [String: Any])?["localizations"] as? [String: Any])?["es"] as? [String: Any]
            let device = (es?["variations"] as? [String: Any])?["device"] as? [String: Any]
            if device?["mac"] == nil || device?["ipad"] == nil { missing.append(key) }
        }
        XCTAssertTrue(missing.isEmpty, "Sin su versión de Mac y de iPad (o, si es de juegos o de la TV, en onlyOnThePhone):\n" + missing.sorted().joined(separator: "\n"))
    }
}

import XCTest

/// Cambiar de pantalla no relee nada ni vuelve a pintar lo que no cambió (Fernando, 22 nov 2026: «le pico en Explorar y se
/// tardan 3 segundos en cambiar pantalla… es inaceptable»). Una muestra del cambio de pestaña en la Mac: 16 % releyendo
/// `Localizable.strings` del disco por cada texto (el idioma de la app no era el del sistema) y cada póster repintado porque
/// un valor del entorno llevaba acciones dentro. Regla en `docs/ios-interfaz.md` § «Revisión pantalla por pantalla en la Mac».
extension DesignRulesTests {
    func testSwitchingScreensRereadsNothingAndRepaintsOnlyWhatChanged() throws {
        // 1 · Lo que viaja por el entorno lleva solo datos; lo que hace vive aparte (V9, como `RemoteOpener`). La tira de
        // pestañas de la Mac (`MacTabs`) es una caja que no cambia: ver la parte 7.
        // Tampoco cuentan los que pone una sola pantalla para lo suyo (Ajustes, una historia, el reproductor): no los lee
        // cada póster de las cuatro pestañas.
        let files = try sources(["Design", "Screens"])
        let entry = try NSRegularExpression(pattern: #"@Entry var \w+: (\w+)\?"#)
        let closure = try NSRegularExpression(pattern: #"^\s*(let|var) \w+: (@Sendable )?\("#)
        var types = Set<String>()
        for file in files { for line in file.lines {
            let range = NSRange(line.startIndex..., in: line)
            if let m = entry.firstMatch(in: line, range: range), let r = Range(m.range(at: 1), in: line) { types.insert(String(line[r])) }
        } }
        types.subtract(["MacTabs", "SettingsPane", "SettingsSubPane", "StoryTurn", "PlayerCommands"])
        var offenders: [String] = []
        for file in files {
            var inside: String?
            for line in file.lines {
                if let name = types.first(where: { line.hasPrefix("struct \($0)") && line.contains("{") }) { inside = name; continue }
                if inside != nil, line.hasPrefix("}") { inside = nil; continue }
                if let name = inside, closure.firstMatch(in: line, range: NSRange(line.startIndex..., in: line)) != nil {
                    offenders.append("\(file.name) · \(name): \(line.trimmingCharacters(in: .whitespaces))")
                }
            }
        }
        XCTAssertEqual(offenders, [], "Un valor del entorno con acciones dentro se da por cambiado en cada pasada y repinta todo lo que lo lee")

        // 2 · El idioma de Orbital es el preferido de la app y su `Locale` es el del sistema cuando coinciden: con otro, cada
        // texto se resolvía leyendo la tabla del disco en el hilo principal.
        let app = try String(contentsOf: repo.appendingPathComponent("ios/App/Sources/OrbitalApp.swift"), encoding: .utf8)
        XCTAssertTrue(app.contains(#"forKey: "AppleLanguages")"#), "OrbitalApp ya no pone el idioma de Orbital como preferido de la app")
        let env = try String(contentsOf: repo.appendingPathComponent("ios/App/Sources/AppEnvironment.swift"), encoding: .utf8)
        XCTAssertTrue(env.contains("? Locale.current : Locale(identifier: language)"), "uiLocale debe ser Locale.current cuando ya habla el idioma de Orbital")

        // 3 · Desplazarse no vuelve a armar la pantalla: lo que se anota al pasar (qué sección ves en Explorar) va a una caja
        // que lee solo quien lo enseña. Como estado de la pantalla entraba en un ciclo (98 % sin tocar nada, 22 nov 2026).
        let spy = try XCTUnwrap(files.first { $0.name == "CollectionsView.swift" })
        let body = spy.lines.drop { !$0.contains("struct SectionSpy") }.prefix(14)
        XCTAssertFalse(body.contains { $0.contains("@Binding") }, "SectionSpy no escribe un estado de la pantalla: usa SectionTracker")

        // 4 · Nada que se pinta le pregunta al disco cuánto espacio queda: lo sabe `DiskSpace`, que lo mide por detrás (abrir la
        // ficha de una serie tardaba 125 ms en la Mac por esa pregunta en su menú de descargas, 22 nov 2026).
        let asking = try sources(["Design", "Screens", "App", "Platform"]).filter { file in
            file.name != "DeviceInfo.swift" && file.lines.contains { $0.contains(".volumeAvailableCapacity") }
        }.map(\.name)
        XCTAssertEqual(asking, [], "Pide el espacio libre con DiskSpace.freeBytes(): no le preguntes al disco al pintar")

        // 5 · Lo que llega de a poco no compara todo lo que ya llegó: un diccionario de listas (estantes, estudios, temporadas)
        // avisa sin comparar y se escribe con `put`, que mira solo su llave. Comparar todo en cada llegada costaba 0.3 s de la
        // primera visita a Explorar en la Mac (22 nov 2026).
        let models = repo.appendingPathComponent("ios/OrbitalCore/Sources/OrbitalModels")
        let whole = try NSRegularExpression(pattern: #"var (\w+): \[[\w.]+: \[[^\]]+\]\] = \[:\] \{ didSet \{ if (\1 != oldValue|oldValue != \1)"#)
        var comparing: [String] = []
        for case let file as URL in try XCTUnwrap(FileManager.default.enumerator(at: models, includingPropertiesForKeys: nil)).allObjects
        where file.pathExtension == "swift" {
            let text = try String(contentsOf: file, encoding: .utf8)
            for m in whole.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
                if let r = Range(m.range(at: 1), in: text) { comparing.append("\(file.lastPathComponent) · \(text[r])") }
            }
        }
        XCTAssertEqual(comparing, [], "Un diccionario de listas no se compara entero en su didSet: escríbelo con put(&cache, llave, valor)")

        // 7 · Cambiar de pestaña no cambia el entorno de toda la app: la pestaña en que estás va en una caja (`MacTabs`, una
        // clase observable que la raíz crea una vez) que leen solo la tira y «Buscar». Como valor, cada clic hacía que SwiftUI
        // revisara las cuatro pestañas enteras (22 nov 2026).
        let strip = try XCTUnwrap(try sources(["Design"]).first { $0.name == "MacTabStrip.swift" })
        XCTAssertTrue(strip.lines.contains { $0.contains("@Observable @MainActor final class MacTabs") }, "MacTabs es una caja, no un valor que cambia")
        let root = try XCTUnwrap(try sources(["Screens"]).first { $0.name == "RootView.swift" })
        XCTAssertFalse(root.lines.contains { $0.contains("MacTabs(current:") }, "La raíz no arma una MacTabs nueva en cada pasada")

        // 6 · Lo que señala un aviso de la guía lo dice solo lo señalado, en una caja (`CoachTarget`): ni un diccionario que
        // armaba cada vista (0.2 s de la primera visita a Explorar en la Mac) ni una preferencia que la raíz juntaba de toda la
        // pantalla en cada fila nueva al deslizar (Explorar se atoraba; Fer, 11 dic 2026).
        let coach = try XCTUnwrap(try sources(["Design"]).first { $0.name == "CoachMark.swift" })
        XCTAssertTrue(coach.lines.contains { $0.contains("final class CoachTarget") }, "lo señalado escribe en CoachTarget")
        XCTAssertFalse(coach.lines.contains { $0.contains("PreferenceKey") || $0.contains("overlayPreferenceValue") },
                       "sin preferencias que recorran toda la pantalla")
        // 9 · Deslizar Explorar no vuelve a calcular la pantalla entera: «arriba de todo» vive en su caja (`ScrollTop`) y lo
        // leen solo la sombra y la orilla (Fer, 11 dic 2026: «le das scroll para abajo y se atora»).
        let lists = try XCTUnwrap(try sources(["Screens"]).first { $0.name == "ListsView.swift" })
        XCTAssertTrue(lists.lines.contains { $0.contains("@State private var top = ScrollTop()") }, "arriba de todo, en su caja")
        XCTAssertFalse(lists.lines.contains { $0.contains("@State private var atTop") }, "no como estado de toda la pantalla")
    
        // 8 · Juegos (R1–R3, 6 dic 2026): nada que se pinta lee el llavero, recorre carpetas, carga un motor ni decodifica una
        // foto entera. Lo lee `GameStates` por detrás (llavero y ROM) y las fotos llegan como miniaturas
        // (`ImagePipeline.thumbnail`). La ficha de un juego cargaba los 40 MB del motor al pintarse.
        let banned = ["EngineLink.saveStates", "EngineLink.downloadStates", "EngineLink.states", "SecItem",
                      "InsideEngines.principal", "UIImage(contentsOfFile", "UIImage(data:"]
        var painting: [String] = []
        for file in try sources(["Screens", "Design"]) {
            for line in file.lines where !line.trimmingCharacters(in: .whitespaces).hasPrefix("//") {
                for word in banned where line.contains(word) { painting.append("\(file.name): \(word)") }
                if ["GameDetailView.swift", "GameLaunchView.swift", "GamesView.swift", "GameSavesView.swift",
                    "GameItem+Ficha.swift", "GameDetailPieces.swift"].contains(file.name), line.contains("FileManager") {
                    painting.append("\(file.name): FileManager")
                }
            }
        }
        XCTAssertEqual(painting, [], "Léelo una vez por detrás (GameStates, ImagePipeline.thumbnail): las pantallas solo consultan")
        // Las consolas del motor se saben sin cargarlo: la lista fija de la app es la misma que dice el motor.
        let engines = try String(contentsOf: repo.appendingPathComponent("ios/App/Sources/Platform/InsideEngines.swift"), encoding: .utf8)
        let motor = try String(contentsOf: repo.appendingPathComponent("ios/Engines/OrbitalDeltaMotor/Sources/OrbitalDeltaMotor.swift"), encoding: .utf8)
        XCTAssertTrue(engines.contains(#"static let deltaConsoles: Set<String> = ["gb", "gbc", "gba", "nds"]"#)
                      && motor.contains(#"public var consolas: [String] { ["gb", "gbc", "gba", "nds"] }"#),
                      "InsideEngines.deltaConsoles debe decir lo mismo que OrbitalDeltaMotor.consolas")
    }
}

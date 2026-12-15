import XCTest

/// OE-A y NS-A (Fernando, 8 dic 2026), con toques: el orden de Explorar (Temporada, Para hoy, Descubre, el momento, «Ver todas
/// las listas», Colecciones), ninguna película repetida en la pantalla, la portada de Navidad en Springfield (sus cápsulas
/// abren el capítulo), el cambio de turno con `-demo-turn-ends-in` y «Ver la lista completa ›».
final class ExplorarUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = true
        app = XCUIApplication()
    }

    private func launch(_ extra: [String] = []) {
        app.launchArguments = ["-demo", "-demo-tmdb", "-demo-mute", "-demo-tab", "1", "-demo-mode", "lists", "-demo-appearance", "dark",
                               "-demo-no-idle", "-demo-section", "weekly"] + extra
        app.launch()
        // «-demo-section weekly» abre Explorar en Descubre: se sube hasta arriba para empezar en Temporada.
        _ = any("explore-discover").waitForExistence(timeout: 40)
        for _ in 0..<6 where !(any("explore-season").exists && any("explore-season").frame.minY > 0) { app.swipeDown(velocity: .slow) }
    }

    private func report(_ s: String) {
        print("EXPLORAR> " + s)
        let a = XCTAttachment(string: s); a.name = "dato"; a.lifetime = .keepAlways; add(a)
    }

    private func any(_ id: String) -> XCUIElement { app.descendants(matching: .any)[id].firstMatch }

    /// Las películas de cada entrada y del momento, bajando por Explorar (lo perezoso solo existe en pantalla).
    private func collect() -> (order: [String: CGFloat], picks: [String: [String]]) {
        var order: [String: CGFloat] = [:], picks: [String: [String]] = [:]
        let parts = ["explore-season", "explore-today", "explore-discover", "home-moment"]
        let entries = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'list-entry-' OR identifier BEGINSWITH 'season-cover-' OR identifier == 'home-moment' OR identifier == 'explore-season'"))
        var offset: CGFloat = 0
        for _ in 0..<14 {
            for p in parts where order[p] == nil { let e = any(p); if e.exists, e.frame.height > 0 { order[p] = e.frame.minY + offset } }
            let colecciones = app.staticTexts["Colecciones"].firstMatch
            if order["colecciones"] == nil, colecciones.exists, colecciones.frame.height > 0 { order["colecciones"] = colecciones.frame.minY + offset }
            for e in entries.allElementsBoundByIndex where e.exists && picks[e.identifier] == nil {
                let names = e.buttons.allElementsBoundByIndex.map(\.label).filter { !$0.isEmpty && !$0.hasPrefix("Ver la lista") }
                if !names.isEmpty { picks[e.identifier] = names }
            }
            let tracked = parts.filter { any($0).exists && any($0).frame.height > 0 }
            let before = Dictionary(uniqueKeysWithValues: tracked.map { ($0, any($0).frame.minY) })
            app.swipeUp(velocity: .slow)
            // El desplazamiento se mide con una pieza que se ve antes y después del deslizamiento.
            if let anchor = tracked.first(where: { any($0).exists && any($0).frame.height > 0 }), let y = before[anchor] {
                offset += max(0, y - any(anchor).frame.minY)
            }
        }
        return (order, picks)
    }

    func test1_ElOrdenYSinRepetir() {
        launch()
        app.waitForSettled()
        let (order, picks) = collect()
        report("orden: \(order.sorted { $0.value < $1.value }.map(\.key))")
        report("películas: \(picks)")
        let sequence = ["explore-season", "explore-today", "explore-discover", "home-moment", "colecciones"].filter { order[$0] != nil }
        XCTAssertEqual(sequence, sequence.sorted { order[$0]! < order[$1]! }, "OE-A: el orden")
        XCTAssertTrue(sequence.contains("explore-discover"), "Descubre sale")
        XCTAssertFalse(any("weekly-all-lists").exists, "sin «Ver todas las listas» (Fer, 14 dic 2026)")
        let all = picks.values.flatMap { $0 }
        var seen = Set<String>(), repeated: [String] = []
        for n in all where !seen.insert(n).inserted { repeated.append(n) }
        XCTAssertEqual(repeated, [], "una película repetida en Explorar")
        XCTAssertFalse(app.staticTexts.containing(NSPredicate(format: "label BEGINSWITH 'Te faltan'")).firstMatch.exists, "sin «Te faltan»")
        let a = XCTAttachment(screenshot: app.screenshot()); a.lifetime = .keepAlways; add(a)
    }

    /// La de temporada rota por turno: la portada de Navidad en Springfield sale en uno de dos turnos; sus cápsulas abren el capítulo.
    func test2_PortadaDeNavidadYCambioDeTurno() {
        launch(["-demo-turn-ends-in", "25"])
        // La de temporada es la única entrada de su parte: se reconoce por su botón «Ver la lista completa ›».
        func seasonList() -> XCUIElement { any("explore-season").buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'list-more-'")).firstMatch }
        XCTAssertTrue(seasonList().waitForExistence(timeout: 40), "sale la de temporada")
        let before = seasonList().identifier
        report("temporada antes: \(before)")
        // El turno se acaba a los 25 s (`-demo-turn-ends-in`): se espera a que cambie, no un tiempo fijo.
        waitUntil(45) { seasonList().exists && seasonList().identifier != before }
        XCTAssertTrue(seasonList().waitForExistence(timeout: 20))
        let after = seasonList().identifier
        report("temporada después: \(after)")
        XCTAssertNotEqual(before, after, "NS-A: la de temporada cambia de turno")
        if after != "list-more-simpsons-navidad" {   // la portada sale en uno de los dos turnos
            waitUntil(40) { seasonList().identifier == "list-more-simpsons-navidad" }
            report("temporada, otro turno: \(seasonList().identifier)")
        }
        let cover = any("explore-season")
        XCTAssertTrue(cover.waitForExistence(timeout: 10), "la portada de Navidad en Springfield sale en uno de los dos turnos")
        XCTAssertTrue(cover.staticTexts["Cada diciembre"].exists && cover.staticTexts["Navidad en Springfield"].exists)
        let a = XCTAttachment(screenshot: app.screenshot()); a.lifetime = .keepAlways; add(a)
        let chip = cover.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'season-chip-'")).firstMatch
        XCTAssertTrue(chip.exists, "trae capítulos")
        report("cápsula: \(chip.identifier) \(chip.label) \(chip.frame)")
        chip.tap()
        XCTAssertTrue(waitUntil(5) { !cover.isHittable }, "la cápsula abre el capítulo")
        let b = XCTAttachment(screenshot: app.screenshot()); b.lifetime = .keepAlways; add(b)
    }

    func test3_VerLaListaCompleta() {
        launch()
        let more = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'list-more-' AND NOT identifier CONTAINS 'simpsons'")).firstMatch
        _ = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'list-more-'")).firstMatch.waitForExistence(timeout: 40)
        for _ in 0..<6 where !more.exists { app.swipeUp(velocity: .slow) }
        XCTAssertTrue(more.waitForExistence(timeout: 5), "está «Ver la lista completa ›»")
        for _ in 0..<4 where !more.isHittable { app.swipeUp(velocity: .slow) }
        report("botón: \(more.identifier) · \(more.label) · alto \(more.frame.height)")
        XCTAssertGreaterThanOrEqual(more.frame.height, 44, "se toca con el dedo")
        XCTAssertTrue(more.staticTexts.containing(NSPredicate(format: "label ENDSWITH 'películas'")).firstMatch.exists, "dice cuántas tiene")
        more.tap()
        XCTAssertTrue(waitUntil(5) { !more.isHittable }, "abre la lista entera")
        let a = XCTAttachment(screenshot: app.screenshot()); a.lifetime = .keepAlways; add(a)
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(more.waitForExistence(timeout: 5), "vuelve a Explorar")
    }
}

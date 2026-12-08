import XCTest

/// Descubre por turno (LR-A, LN-A) y el momento que rota (ME-A), con toques: 2 listas con sus tres renglones, el aire entre
/// ellas, «Ver todas las listas» con las 8, el cambio de turno con `-demo-turn-ends-in` y el año en Tu perfil.
final class DescubreTurnoUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = true
        app = XCUIApplication()
    }

    private func launch(_ extra: [String] = []) {
        app.launchArguments = ["-demo", "-demo-mute", "-demo-tab", "1", "-demo-mode", "lists", "-demo-appearance", "dark",
                               "-demo-no-idle", "-demo-section", "weekly"] + extra
        app.launch()
    }

    private func shot(_ name: String) {
        let a = XCTAttachment(screenshot: app.screenshot()); a.name = name; a.lifetime = .keepAlways; add(a)
    }

    private var strips: XCUIElementQuery {
        // OE-A (8 dic 2026): las de Descubre son entradas de lista (`list-entry-<id>`); sin las de temporada ni las de «Para hoy».
        app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'list-entry-' AND NOT identifier CONTAINS 'navidad' AND NOT identifier CONTAINS 'hoy-'"))
    }

    private func stripIDs() -> [String] {
        var seen: [String] = []
        for e in strips.allElementsBoundByIndex where !seen.contains(e.identifier) { seen.append(e.identifier) }
        return seen
    }

    private func report(_ s: String) {
        print("DESCUBRE> " + s)
        let a = XCTAttachment(string: s); a.name = "dato"; a.lifetime = .keepAlways; add(a)
    }

    func test1_DosListasYElAire() {
        launch()
        XCTAssertTrue(strips.firstMatch.waitForExistence(timeout: 30), "sale Descubre")
        sleep(3)
        let ids = stripIDs()
        report("tiras: \(ids)")
        XCTAssertEqual(ids.filter { !$0.contains("simpsons") }.count, 2, "2 listas famosas por turno (más la de temporada)")
        for id in ids {
            let s = app.descendants(matching: .any)[id].firstMatch
            let texts = s.staticTexts.allElementsBoundByIndex.map { "\($0.label) [\(Int($0.frame.minX)),\(Int($0.frame.width))]" }
            report("\(id) frame=\(s.frame) textos=\(texts.prefix(5))")
        }
        let frames = ids.map { app.descendants(matching: .any)[$0].firstMatch.frame }
        for i in 1..<max(1, frames.count) { report("hueco tira \(i-1)→\(i): \(frames[i].minY - frames[i-1].maxY) pt (\((frames[i].minY - frames[i-1].maxY) * 3) px)") }
        let all = app.buttons["weekly-all-lists"]
        if all.exists, let last = frames.last { report("hueco tira→Ver todas: \(all.frame.minY - last.maxY) pt; alto botón \(all.frame.height)") }
        let head = app.staticTexts["Descubre"].firstMatch
        if head.exists, let first = frames.first { report("rótulo Descubre maxY \(head.frame.maxY) → primera tira \(first.minY): \(first.minY - head.frame.maxY) pt") }
        shot("descubre")
        if let first = ids.first { let s = app.descendants(matching: .any)[first].firstMatch; add(XCTAttachment(screenshot: s.screenshot())) }
    }

    func test2_VerTodasLasListas() {
        launch()
        let all = app.buttons["weekly-all-lists"]
        for _ in 0..<6 where !(all.exists && all.isHittable) { app.swipeUp(velocity: .slow) }
        XCTAssertTrue(all.waitForExistence(timeout: 20), "está «Ver todas las listas»")
        all.tap()
        let rows = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'all-lists-'"))
        XCTAssertTrue(rows.firstMatch.waitForExistence(timeout: 15))
        sleep(2)
        var ids: [String] = []
        for _ in 0..<3 { for r in rows.allElementsBoundByIndex where !ids.contains(r.identifier) { ids.append(r.identifier) }; app.swipeUp() }
        report("todas: \(ids.count) \(ids)")
        XCTAssertEqual(ids.count, 8, "son 8")
        shot("todas")
        for id in ids {
            for _ in 0..<4 where !(app.buttons[id].exists && app.buttons[id].isHittable) { app.swipeUp() }
            if !app.buttons[id].isHittable { for _ in 0..<4 where !app.buttons[id].isHittable { app.swipeDown() } }
            app.buttons[id].tap()
            sleep(2)
            let opened = !app.buttons[id].exists || !app.buttons[id].isHittable
            report("\(id) abre: \(opened) · título: \(app.navigationBars.firstMatch.identifier)")
            XCTAssertTrue(opened, "\(id) abre")
            app.navigationBars.buttons.element(boundBy: 0).tap()
            XCTAssertTrue(app.buttons[id].waitForExistence(timeout: 5), "volvió a la lista")
        }
    }

    func test3_CambiaElTurno() {
        launch(["-demo-turn-ends-in", "25"])
        XCTAssertTrue(strips.firstMatch.waitForExistence(timeout: 30))
        sleep(2)
        let before = stripIDs()
        let momentBefore = app.descendants(matching: .any)["home-moment"].value as? String
        report("antes: \(before) momento=\(momentBefore ?? "-")")
        shot("turno-antes")
        sleep(32)
        let after = stripIDs()
        // el momento está debajo de Descubre
        let moment = app.descendants(matching: .any)["home-moment"]
        for _ in 0..<4 where !moment.exists { app.swipeUp(velocity: .slow) }
        let momentAfter = moment.value as? String
        report("después: \(after) momento=\(momentAfter ?? "-")")
        shot("turno-despues")
        XCTAssertEqual(after.filter { !$0.contains("simpsons") }.count, 2)
        XCTAssertTrue(Set(before.filter { !$0.contains("simpsons") }).isDisjoint(with: after), "ninguna repetida: \(before) → \(after)")
        XCTAssertNotEqual(momentBefore, momentAfter, "el momento cambia")
    }

    /// Varios turnos seguidos con el momento: qué sale en cada uno.
    func test4_MomentosEnVariosTurnos() {
        var seen: [String] = []
        for i in 0..<4 {
            app.terminate()
            launch(["-demo-turn-ends-in", "12"])
            let moment = app.descendants(matching: .any)["home-moment"]
            for _ in 0..<6 where !moment.exists { app.swipeUp(velocity: .slow) }
            _ = moment.waitForExistence(timeout: 15)
            let a = moment.value as? String ?? "-"
            sleep(15)
            let b = moment.value as? String ?? "-"
            report("vuelta \(i): \(a) → \(b) · tiras \(stripIDs())")
            seen += [a, b]
            if i == 0 { shot("momento") }
        }
        report("momentos vistos: \(seen)")
    }

    /// Tu perfil › Tu año: con él, «Lo que veías a los 15» puede salir.
    func test5_AnoEnTuPerfil() {
        launch(["-demo-open", "settings-avatar", "-demo-turn-ends-in", "20"])
        let picker = app.descendants(matching: .any)["settings-birth-year"]
        XCTAssertTrue(picker.waitForExistence(timeout: 20), "está «Año en que naciste»")
        shot("perfil")
        picker.tap()
        sleep(1)
        let year = app.buttons["1997"]
        for _ in 0..<12 where !(year.exists && year.isHittable) { app.swipeUp(velocity: .slow) }
        shot("menu-anos")
        XCTAssertTrue(year.exists, "está 1997 en el menú")
        year.tap()
        sleep(1)
        report("picker: \(picker.value as? String ?? "-") label \(picker.label)")
        shot("perfil-con-ano")
        app.buttons["Listo"].firstMatch.tap()
        sleep(1)
        app.navigationBars.buttons.element(boundBy: 0).tap()
        sleep(2)
        let moment = app.descendants(matching: .any)["home-moment"]
        var seen: [String] = []
        for _ in 0..<8 where !moment.exists { app.swipeUp(velocity: .slow) }
        seen.append(moment.value as? String ?? "-")
        sleep(25)
        for _ in 0..<4 where !moment.exists { app.swipeUp(velocity: .slow) }
        seen.append(moment.value as? String ?? "-")
        let texts = moment.staticTexts.allElementsBoundByIndex.prefix(4).map(\.label)
        report("con año: momentos \(seen) · textos \(texts)")
        shot("momento-con-ano")
    }

    /// Con el año ya guardado (test5), al abrir de nuevo: qué momentos salen en dos turnos.
    func test6_AnoGuardadoAlAbrir() {
        launch(["-demo-turn-ends-in", "15"])
        let moment = app.descendants(matching: .any)["home-moment"]
        for _ in 0..<8 where !moment.exists { app.swipeUp(velocity: .slow) }
        _ = moment.waitForExistence(timeout: 15)
        let a = moment.value as? String ?? "-"
        sleep(20)
        let b = moment.value as? String ?? "-"
        report("año guardado: \(a) → \(b) · textos \(moment.staticTexts.allElementsBoundByIndex.prefix(4).map(\.label))")
        shot("momento-ano-guardado")
    }
}

import XCTest

/// Kirby, caso 3 (14 dic 2026, rondas 3–7): «Traer de Archivos» con una partida de antes distinta, contra una TV de mentira
/// (`scripts/tv_partidas_falsa`, en TEST_RUNNER_TVFALSA, que cuenta en `/control` lo que le llega). La de antes sube primero
/// (queda entre las anteriores de la TV) y la que llega gana. Sin la TV de mentira se salta. Las capturas van a `CAPTURAS`
/// (TEST_RUNNER_CAPTURAS) con el prefijo `PREFIJO` (TEST_RUNNER_PREFIJO).
final class PartidasKirbyUITests: XCTestCase {
    let tv = ProcessInfo.processInfo.environment["TVFALSA"] ?? "http://127.0.0.1:8791"
    let carpeta = ProcessInfo.processInfo.environment["CAPTURAS"] ?? NSTemporaryDirectory()
    let prefijo = ProcessInfo.processInfo.environment["PREFIJO"] ?? "r7"

    private func shot(_ name: String) {
        try? XCUIScreen.main.screenshot().pngRepresentation
            .write(to: URL(fileURLWithPath: carpeta).appendingPathComponent("\(prefijo)-\(name).png"))
    }

    /// Lo que la TV de mentira dice que recibió: cada subida (con `force`) y sus anteriores. Un JSON distinto falla.
    @MainActor
    private func control() async throws -> (puts: [[String: Any]], history: [String], hash: String) {
        let (data, _) = try await URLSession.shared.data(from: URL(string: "\(tv)/control")!)
        let json = try XCTUnwrap(try JSONSerialization.jsonObject(with: data) as? [String: Any], "JSON de /control")
        return (try XCTUnwrap(json["puts"] as? [[String: Any]], "puts"), try XCTUnwrap(json["history"] as? [String], "history"),
                try XCTUnwrap(json["hash"] as? String, "hash"))
    }

    /// Los errores que quieren decir «la TV de mentira no está corriendo» (solo esos saltan la prueba; ronda 8).
    static let sinTV: Set<URLError.Code> = [.cannotConnectToHost, .cannotFindHost, .timedOut, .networkConnectionLost]

    private func text(_ app: XCUIApplication, _ part: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", part)).firstMatch
    }

    @MainActor
    func test3BringFromFilesKeepsTheDifferentEarlierOne() async throws {
        continueAfterFailure = true
        // Sin la TV de mentira (scripts/tv_partidas_falsa) no hay contra qué probar: se salta. Cualquier otro error (o un
        // `/control` que contesta otra cosa) falla.
        let antes: (puts: [[String: Any]], history: [String], hash: String)
        do { antes = try await control() } catch let error as URLError where Self.sinTV.contains(error.code) {
            throw XCTSkip("Sin TV de mentira en \(tv): python3 scripts/tv_partidas_falsa/tv_partidas_falsa.py 8791")
        }
        XCTAssertTrue(antes.puts.isEmpty, "la TV de mentira empieza sin subidas")
        let app = XCUIApplication()
        app.launchArguments = ["-demo", "-demo-mute", "-demo-no-idle", "-demo-games", "-demo-tab", "4", "-demo-game", "emerald",
                               "-demo-partidas-tv", tv]
        app.launch()
        let row = app.buttons["game-saves-row"]
        XCTAssertTrue(row.waitForExistence(timeout: 20))
        row.tap()
        XCTAssertTrue(app.staticTexts["En la TV"].waitForExistence(timeout: 10))
        app.waitForSettled(timeout: 8)
        shot("3a-partidas-antes")
        let bring = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Traer de Archivos")).firstMatch
        for _ in 0..<4 where !(bring.exists && bring.isHittable) { app.staticTexts["En la TV"].swipeUp(); _ = bring.waitForHittable(timeout: 1) }
        XCTAssertTrue(bring.waitForExistence(timeout: 5), "Traer de Archivos")
        bring.tap()
        let file = text(app, "Pokemon Esmeralda delta")
        if !file.waitForExistence(timeout: 12) {
            let onMy = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@ OR label CONTAINS %@", "On My", "En mi")).firstMatch
            if !onMy.waitForExistence(timeout: 3) {
                // La pestaña «Explorar» del selector de Archivos, por su nombre (no por un punto de la pantalla).
                let explorar = app.buttons.matching(NSPredicate(format: "label IN %@ OR identifier IN %@",
                                                                ["Explorar", "Browse"], ["Explorar", "Browse"])).firstMatch
                if explorar.waitForExistence(timeout: 5) { explorar.tap(); _ = onMy.waitForExistence(timeout: 5) }
            }
            if onMy.waitForExistence(timeout: 5) { onMy.tap() }
        }
        XCTAssertTrue(file.waitForExistence(timeout: 8), "el .sav en Archivos")
        shot("3b-archivos")
        file.tap()
        XCTAssertTrue(app.staticTexts["¿Usar esta partida?"].waitForExistence(timeout: 8))
        shot("3c-usar-esta-partida")
        app.buttons["Usar esta partida"].tap()
        XCTAssertTrue(text(app, "llegó de tu iPhone").waitForExistence(timeout: 15), "la de ahora vino del iPhone")
        XCTAssertEqual(app.state, .runningForeground, "la app sigue abierta (antes se cerraba aquí)")
        app.waitForSettled(timeout: 5)
        shot("3d-gano")
        // La TV recibió dos: primero la de antes (distinta) y luego la que llega; la de antes queda entre sus anteriores.
        let despues = try await control()
        XCTAssertEqual(despues.puts.count, 2, "la de antes y la que llega")
        XCTAssertEqual(despues.puts.compactMap { $0["force"] as? String }, ["true", "true"])
        if despues.puts.count == 2, let deAntes = despues.puts[0]["hash"] as? String, let nueva = despues.puts[1]["hash"] as? String {
            XCTAssertNotEqual(deAntes, nueva)
            XCTAssertEqual(despues.hash, nueva, "la que llega es la de ahora")
            XCTAssertEqual(despues.history.first, deAntes, "la de antes, la anterior más nueva")
        }
        let anterior = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Anterior")).firstMatch
        for _ in 0..<4 where !(anterior.exists && anterior.isHittable) { app.staticTexts["En la TV"].swipeUp(); _ = anterior.waitForHittable(timeout: 1) }
        XCTAssertTrue(anterior.waitForExistence(timeout: 5), "la de antes se puede regresar desde Partidas")
        shot("3e-anteriores")
    }
}

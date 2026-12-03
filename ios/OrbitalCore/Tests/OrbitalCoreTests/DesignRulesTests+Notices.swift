import XCTest

/// Un solo aviso en el iPhone (AV-A, Fernando, 3 dic 2026: «que todos tengan una misma identidad… misma entrada y salida, mismo
/// tono»). Había 14 piezas: la ficha de un juego pintaba su propia cápsula encima de la barra «Jugando en la consola», «Ya está
/// descargada» salía con ⓘ y «Jugando Pikmin» se quedaba en la pantalla bloqueada después de cerrar el juego.
extension DesignRulesTests {
    func testEveryFloatingNoticeIsTheSameNotice() throws {
        var offenders: [String] = []
        // Solo la raíz pinta el aviso de la app; el reproductor, el suyo sobre el video.
        let toastHosts: Set<String> = ["RootView.swift", "RootView+Parts.swift", "PlayerScreen+Gestos.swift", "ComponentPreviews.swift"]
        // La cápsula sin botón es la de encima del video o del juego (la variante «sobre video» que pule DL-A).
        let pillHosts: Set<String> = ["PlayerIndicators.swift", "PlayerTopNotice.swift", "GamePlayView.swift", "GameInsideView.swift",
                                      "ComponentPreviews.swift"]
        for source in try sources([""]) {
            for (i, line) in source.lines.enumerated() {
                let code = line.components(separatedBy: "//").first ?? line
                if code.contains("Toast(tone:"), !toastHosts.contains(source.name) {
                    offenders.append("\(source.name):\(i + 1) un aviso armado en la pantalla (usa env.notify)")
                }
                if code.contains("DSToastPill("), !pillHosts.contains(source.name) {
                    offenders.append("\(source.name):\(i + 1) una cápsula de aviso propia (usa env.notify)")
                }
                // Lo logrado se dice en verde con su palomita.
                if code.contains("notify(\"Ya está descargada\""), !code.contains("tone: .success") {
                    offenders.append("\(source.name):\(i + 1) «Ya está descargada» sin el tono de logrado")
                }
                if code.contains("Hacen falta") {
                    offenders.append("\(source.name):\(i + 1) el espacio en dos cifras de MB (di lo que falta, en GB)")
                }
                // JG-A: nada de «Jugando» en la pantalla bloqueada.
                if code.contains("Activity.request(attributes: GameActivityAttributes") || code.contains("GameLiveActivity()") {
                    offenders.append("\(source.name):\(i + 1) «Jugando» en la pantalla bloqueada (se quedaba pegada)")
                }
            }
        }
        let widgets = try String(contentsOf: repo.appendingPathComponent("ios/App/Widgets/OrbitalWidgets.swift"), encoding: .utf8)
        XCTAssertFalse(widgets.contains("GameLiveActivity()"), "«Jugando» no vuelve a la pantalla bloqueada")
        let detail = try XCTUnwrap(try sources().first { $0.name == "GameDetailView.swift" }).lines.joined(separator: "\n")
        XCTAssertFalse(detail.contains(".glassEffect(.regular, in: Capsule())"), "la ficha de un juego no pinta su propio aviso")
        let prompts = try XCTUnwrap(try sources().first { $0.name == "GamePrompts.swift" }).lines.joined(separator: "\n")
        XCTAssertTrue(prompts.contains("(\"Tu partida ya está en la TV\", .success)"), "lo logrado de una partida, en verde")
        XCTAssertEqual(offenders, [], "todo aviso flotante es el mismo aviso")
    }

    /// El aviso queda a `DS.Toast.gap` de lo que tenga abajo en cada iPhone: lo que suma «Jugando en la consola» o «Viendo en
    /// la TV» se mide (`AppUI.barsTop`), no se supone. Con una altura supuesta, en el iPhone Duo quedaba pegado a la barra
    /// (revisión del 3 dic 2026).
    func testNoticesSitAboveWhatIsMeasuredBelow() throws {
        let all = try sources([""])
        let code = { (name: String) in try XCTUnwrap(all.first { $0.name == name }).lines.joined(separator: "\n") }
        for source in all where source.lines.contains(where: { ($0.components(separatedBy: "//").first ?? $0).contains("accessoryLift") }) {
            XCTFail("\(source.name): una altura supuesta del accesorio (mídela con tracksBarsTop)")
        }
        let parts = try code("RootView+Parts.swift")
        XCTAssertTrue(parts.contains("max(0, barsTop - DS.Toast.tabBarTop)"), "la subida sale de lo medido")
        let root = try code("RootView.swift")
        XCTAssertTrue(root.contains("dsNoticePlacement(lift: Self.reminderLift(barsTop: ui.barsTop)"), "el aviso usa lo medido")
        XCTAssertTrue(root.contains("FloatingRatingReminder(lift: Self.reminderLift(barsTop: ui.barsTop))"), "la pastilla de calificar también")
        // Cada pestaña lo mide (Inicio, Explorar, Juegos, Biblioteca, Buscar).
        let tabs = root.components(separatedBy: "\n").filter { $0.contains("Tab(\"") && $0.contains("value:") }
        let measured = root.components(separatedBy: ".tracksBarsTop()").count - 1
        XCTAssertGreaterThanOrEqual(measured, tabs.count, "cada pestaña mide lo de abajo (\(measured) de \(tabs.count))")
    }
}

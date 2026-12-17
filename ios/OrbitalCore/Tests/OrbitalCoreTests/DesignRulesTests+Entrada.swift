import XCTest

/// La entrada de la app (EN-A, Fer, 14 dic 2026: «quiero que me ayudes a pulir la animación de entrada»): la marca posa
/// entera antes de volar y aterriza encima del logotipo de Inicio, que ya no se mueve. Medido el 14 dic: Inicio se armaba a
/// la par y se comía la primera mitad, el logotipo aterrizaba ~40 pt abajo y saltaba, Inicio se reacomodaba después y el
/// logotipo de Inicio repetía su luna justo al aparecer.
extension DesignRulesTests {
    private func appFile(_ path: String) throws -> String {
        try SourceCache.text(repo.appendingPathComponent("ios/App/Sources/" + path))
    }

    /// Un número de `DS.Splash` (`name = 0.25`).
    private func splash(_ name: String, in text: String) throws -> Double {
        let body = try XCTUnwrap(text.range(of: "enum Splash {").map { String(text[$0.upperBound...].prefix(4000)) })
        let match = try XCTUnwrap(body.range(ofRegex: "\\b\(name)(: Duration)? = [0-9.]+"), "falta DS.Splash.\(name)")
        return try XCTUnwrap(Double(body[match].split(separator: "=").last!.trimmingCharacters(in: .whitespaces)))
    }

    /// Lo que se ve en orden: la luna cae después del planeta, la palabra y la luna se asientan antes del vuelo, el cruce es corto
    /// y la compuerta tiene su tope de 1.2 s (más, y una red lenta deja la marca en pantalla).
    func testTheEntrancePosesWholeBeforeItFlies() throws {
        let tokens = try appFile("Design/Tokens+Screens.swift")
        let start = try splash("start", in: tokens), moonAt = try splash("moonAt", in: tokens), leaveAt = try splash("leaveAt", in: tokens)
        let lastLetter = try splash("letterDelay", in: tokens) + 6 * splash("letterStagger", in: tokens) + splash("letterSeconds", in: tokens)
        XCTAssertLessThan(start, moonAt, "la luna cae después de que entra el planeta")
        XCTAssertLessThanOrEqual(moonAt + (try splash("moonSeconds", in: tokens)), leaveAt, "la luna se asienta antes del vuelo")
        XCTAssertLessThanOrEqual(start + lastLetter, leaveAt, "la última letra llega antes del vuelo")
        XCTAssertEqual(try splash("waitMax", in: tokens), 1.2, "el tope de la compuerta de Inicio")
        XCTAssertLessThanOrEqual(try splash("contentWait", in: tokens), 1.2)
        let handoff = try splash("handoff", in: tokens)
        XCTAssertTrue((0.08...0.2).contains(handoff), "el cruce con el logotipo de Inicio es corto: \(handoff)")
        XCTAssertEqual(try splash("still", in: tokens), 0.5)
        XCTAssertEqual(try splash("fade", in: tokens), 0.3)
        XCTAssertTrue(tokens.contains("moonSpring = Spring(duration: moonSeconds, bounce: 0.3), moon = Animation.spring(moonSpring)"), "la luna rebota poco (0.3)")
    }

    /// Las compuertas en su lugar: el reloj espera a Inicio armado antes de mover nada, el vuelo espera a Inicio con lo suyo, el
    /// destino se lee al despegar (y sigue al logotipo si se mueve) y el de Inicio aparece antes de que el que voló se vaya.
    func testTheEntranceWaitsForHomeAndLandsOnIt() throws {
        let brand = try appFile("Design/BrandSplash.swift")
        let run = try XCTUnwrap(brand.range(of: "private func run() async {").map { String(brand[$0.upperBound...]) })
        func at(_ s: String, in text: String? = nil) throws -> String.Index {
            let t = text ?? run
            return try XCTUnwrap(t.range(of: s)?.lowerBound, "falta «\(s)» en LaunchSplash.run")
        }
        let firstGate = try at("await wait(until: { ui.homeLogoFrame != nil }, upTo: DS.Splash.waitMax)")
        XCTAssertLessThan(firstGate, try at("markIn = true"), "el reloj arranca con el destino medido mientras se cargan las imágenes")
        XCTAssertLessThan(firstGate, try at("if reduceMotion"), "también con «Reducir movimiento»")
        let motion = String(run[try at("withAnimation(DS.Splash.markIn)")...])
        let contentGate = try at("await wait(until: { ui.homeReady", in: motion)
        XCTAssertLessThan(contentGate, try at("goal = ui.homeLogoFrame", in: motion), "el destino se lee al despegar, con Inicio ya quieto")
        XCTAssertLessThan(try at("goal = ui.homeLogoFrame", in: motion), try at("leaving = true", in: motion))
        XCTAssertLessThan(try at("ui.splashing = false", in: motion), try at("handedOff = true", in: motion), "el de Inicio aparece debajo antes del cruce")
        XCTAssertTrue(brand.contains(".onChange(of: ui.homeLogoFrame)"), "si Inicio se mueve en el vuelo, el destino lo sigue")
        XCTAssertTrue(brand.contains("let still = reduceMotion"), "con «Reducir movimiento», todo puesto desde el primer cuadro")
        XCTAssertTrue(brand.contains("quiet >= DS.Splash.quietFrames"), "las compuertas esperan a la app desocupada: si no, la marca se mueve a tirones")
        // Inicio no se pinta debajo del fondo opaco: pintarlo ahí, sin que se viera, le quitaba ~400 ms de cuadros a la pose
        // (medido en Release el 15 dic, 3 de 3 en el 17 Pro). Se destapa al despegar, todavía bajo el fondo que se abre.
        XCTAssertLessThan(try at("ui.splashCovers = false", in: motion), try at("leaving = true", in: motion), "Inicio se pinta al despegar")
        XCTAssertTrue(run.contains("ui.splashCovers = false; ui.splashing = false"), "con «Reducir movimiento», antes del fundido")
        let root = try appFile("Screens/RootView.swift")
        XCTAssertTrue(root.contains("MainTabs().opacity(splashing && ui.splashCovers ? 0 : 1)"), "Inicio tapado no se pinta (y sin entrada vuelve solo)")
        XCTAssertTrue(root.contains("env.ui.splashCovers = true"))
        // La pieza no lee el estado de la app (DesignBoundaryTests): la raíz le conecta la tapa.
        XCTAssertTrue(try appFile("Design/Entrance.swift").contains("|| EntranceCover.active()"), "lo que llega tapado ya está: Inicio no se mueve al abrirse")
        XCTAssertTrue(root.contains("EntranceCover.active = { env.ui.splashCovers }"), "la raíz le dice a la entrada de los estantes si la tapa está")
    }

    func testSearchWarmupWaitsForTheEntrance() throws {
        let root = try appFile("Screens/RootView.swift")
        let deferred = try XCTUnwrap(root.range(of: ".task(id: splashing, priority: .utility)"))
        let work = root[deferred.upperBound...].prefix(1300)
        let gate = try XCTUnwrap(work.range(of: "guard !splashing else { return }"))
        let catalog = try XCTUnwrap(work.range(of: "await env.catalog.load()"))
        XCTAssertLessThan(gate.lowerBound, catalog.lowerBound)
        let browse = try appFile("Screens/BrowseView.swift")
        XCTAssertTrue(browse.contains("await catalog.model.load()"), "al abrir Buscar se carga su catálogo")
    }

    /// El logotipo de Inicio no repite la entrada si ya se vio, dice dónde está también sin el planeta (iPhone angosto) y qué
    /// partes lleva, e Inicio avisa cuando ya tiene lo suyo.
    func testHomeLogoHandsOverWithoutItsOwnEntrance() throws {
        let mark = try appFile("Screens/HomeMark.swift")
        XCTAssertTrue(mark.contains("animated: ui?.brandEntered != true"), "el logotipo de Inicio no repite la entrada")
        XCTAssertTrue(mark.contains("ui.homeLogoParts"), "dice qué partes lleva (sin el planeta en un iPhone angosto)")
        XCTAssertFalse(mark.contains("!compact, let ui"), "en un iPhone angosto también dice dónde está: la entrada aterriza ahí")
        XCTAssertTrue(try appFile("Screens/RootView.swift").contains("env.ui.brandEntered = true"))
        XCTAssertTrue(try appFile("Screens/HomeView.swift").contains("env.ui.homeReady = true"), "Inicio avisa que ya tiene lo suyo")
    }
}

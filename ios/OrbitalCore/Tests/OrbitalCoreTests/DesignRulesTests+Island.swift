import XCTest
import OrbitalCore

/// Regla (26 nov 2026, Fernando: «esto se corta y no se ve bien»): lo de la isla abierta cabe entero en el alto que da iOS.
/// La isla abierta mide como mucho ~160 pt y iOS se queda con unos 40 de orillas; lo que pasa de ahí se corta por abajo (la
/// pausa de «Viendo en la TV» salía a la mitad). Cada actividad en vivo usa en la isla sus medidas propias, no las de la
/// pantalla bloqueada.
extension DesignRulesTests {
    func testTheOpenIslandFitsWhole() throws {
        let tokens = try SourceCache.text(repo.appendingPathComponent("ios/App/Sources/Design/Tokens.swift"))
        func value(_ name: String) throws -> Double {
            let pattern = try NSRegularExpression(pattern: "\\b\(name): CGFloat = ([0-9.]+)")
            let match = try XCTUnwrap(pattern.firstMatch(in: tokens, range: NSRange(tokens.startIndex..., in: tokens)), "falta DS.Widget.\(name)")
            return try XCTUnwrap(Double(tokens[Range(match.range(at: 1), in: tokens)!]))
        }
        let usable = 160.0 - 40.0, line = 20.0, gap = 4.0
        // «Viendo en la TV»: arriba el póster (2:3) junto a nombre y hora; abajo la línea de tiempo y los botones.
        let tv = try value("islandTVPoster") * 1.5 + line + gap + (try value("islandKey"))
        XCTAssertLessThanOrEqual(tv, usable, "«Viendo en la TV» en la isla mide \(tv) pt (caben \(usable))")
        // Descargas: arriba el póster; abajo la barra y una línea.
        let downloads = try value("islandPoster") * 1.5 + gap + 6 + gap + line
        XCTAssertLessThanOrEqual(downloads, usable, "Descargas en la isla mide \(downloads) pt (caben \(usable))")

        let widget = try SourceCache.text(repo.appendingPathComponent("ios/App/Widgets/TVActivityWidget.swift"))
        let island = try XCTUnwrap(widget.range(of: "DynamicIsland {").map { widget[$0.upperBound...] }?.components(separatedBy: "compactLeading").first)
        XCTAssertTrue(island.contains("TVButtons(state: context.state, size: DS.Widget.islandKey, wide: true)"), "en la isla, botones anchos y bajos con su medida de isla")
        let right = try XCTUnwrap(island.components(separatedBy: "DynamicIslandExpandedRegion(.trailing)").dropFirst().first?.components(separatedBy: "DynamicIslandExpandedRegion(").first)
        XCTAssertTrue(right.contains("TVSymbol(") && right.contains(".padding(.trailing, DS.Space.s2)"))
        let symbol = try XCTUnwrap(widget.components(separatedBy: "private struct TVSymbol:").dropFirst().first)
        XCTAssertTrue(symbol.contains(".resizable().scaledToFit()") && symbol.contains(".frame(width: DS.Widget.compactRing, height: DS.Widget.compactRing)"))
        XCTAssertLessThanOrEqual(try value("compactRing") + gap * 3, try value("islandTVPoster") * 1.5)
        XCTAssertTrue(island.contains("DS.Widget.islandTVPoster"), "en la isla, el póster con su medida de isla")
    }
}

/// Regla (15 dic 2026, Fer: «tenemos dos notificaciones… una aparece en espera»): una descarga tiene un solo aviso en la
/// pantalla bloqueada y nunca dice «En espera» mientras baja. Desde que se pide la tarea continua de iOS (que enseña su propio
/// aviso), la actividad de Orbital se quita; y con la app en segundo plano, donde ya no se puede corregir, «En espera» es
/// solo la pausa.
extension DesignRulesTests {
    func testOneDownloadNoticeThatNeverSaysWaitingWhileItDownloads() throws {
        let app = repo.appendingPathComponent("ios/App/Sources")
        let continuation = try SourceCache.text(app.appendingPathComponent("Platform/DownloadContinuation.swift"))
        let submit = try XCTUnwrap(continuation.components(separatedBy: "try BGTaskScheduler.shared.submit(request)").dropFirst().first)
        XCTAssertTrue(submit.prefix(200).contains("onRequested()"), "al pedir la tarea continua se avisa en seguida (onRequested)")
        let environment = try SourceCache.text(app.appendingPathComponent("AppEnvironment.swift"))
        XCTAssertTrue(environment.contains("downloadContinuation.onRequested = { await activity.setSuppressed(true) }"),
                      "al pedirla, la actividad de Orbital se quita: un solo aviso")
        let activity = try SourceCache.text(app.appendingPathComponent("Platform/DownloadLiveActivityController.swift"))
        XCTAssertTrue(activity.contains("waiting: Self.saysWaiting(pending, backgrounded: backgrounded)"), "«En espera» pasa por saysWaiting")
        XCTAssertTrue(activity.contains("(backgrounded || !$0.waitingForNetwork)"), "en segundo plano, «En espera» es solo la pausa")
    }

    /// Una descarga no se traba al final ni deja a iOS avisando «error» (Fer, 15 dic 2026: «siempre aparece un error
    /// descargando… a veces se traba en los últimos segundos»): un pedazo sin datos se vuelve a pedir solo, desde lo que trae (no
    /// se tiran todos), y cuando iOS vence su tarea se le contesta en ese momento, antes de mover nada de carril.
    func testADownloadDoesNotStallAtTheEndNorLeaveAnError() throws {
        let app = repo.appendingPathComponent("ios/App/Sources")
        let lane = try SourceCache.text(app.appendingPathComponent("Platform/BackgroundDownloadTransport+Carril.swift"))
        let finish = try XCTUnwrap(lane.components(separatedBy: "func finishStream(").dropFirst().first?.components(separatedBy: "\n    func ").first)
        let timeout = try XCTUnwrap(finish.range(of: "NSURLErrorTimedOut"), "un pedazo sin datos tiene su camino")
        let retry = try XCTUnwrap(finish.range(of: "return retryPart(id, part: part"), "se reintenta solo ese pedazo")
        let fail = try XCTUnwrap(finish.range(of: "failParts("))
        XCTAssertTrue(timeout.lowerBound < retry.lowerBound && retry.lowerBound < fail.lowerBound, "antes de tirar todos los pedazos")
        let continuation = try SourceCache.text(app.appendingPathComponent("Platform/DownloadContinuation.swift"))
        let expiry = try XCTUnwrap(continuation.components(separatedBy: "task.expirationHandler = {").dropFirst().first?.prefix(400))
        let done = try XCTUnwrap(expiry.range(of: "task.setTaskCompleted(success: false)"))
        let moves = try XCTUnwrap(expiry.range(of: "onExpired()"))
        XCTAssertLessThan(done.lowerBound, moves.lowerBound, "a iOS se le contesta antes de cambiar de carril")
        XCTAssertTrue(expiry.contains("self.submitted = false"), "vencida, la próxima tanda puede pedir otra")
        // Al terminar, el aviso de iOS dice 100 %, no el avance de antes («340 MB / 342 MB»).
        let ending = try XCTUnwrap(continuation.components(separatedBy: "private func finish(success: Bool) {").dropFirst().first?.prefix(700))
        let last = try XCTUnwrap(ending.range(of: "report(lastItems, to: task)"))
        let clears = try XCTUnwrap(ending.range(of: "batch = []"))
        XCTAssertLessThan(last.lowerBound, clears.lowerBound, "el texto final del aviso se pone al día antes de cerrarlo")
        // El atoro se nota antes de que iOS corte la tarea (con 30 s la cortaba y avisaba «error»), y se reintenta ya.
        XCTAssertLessThanOrEqual(DownloadPlan.stallSeconds, 10)
        let transport = try SourceCache.text(app.appendingPathComponent("Platform/BackgroundDownloadTransport.swift"))
        XCTAssertTrue(transport.contains("fast.timeoutIntervalForRequest = DownloadPlan.stallSeconds"), "el carril rápido usa esa medida")
        // Fuera de la app no baja a prioridad de fondo (caía a ~1 MB/s y el aviso de iOS parecía trabado).
        XCTAssertTrue(transport.contains("queue.qualityOfService = .userInitiated"), "fuera de la app, la escritura sigue al frente")
        XCTAssertEqual(transport.components(separatedBy: "task.priority = URLSessionTask.highPriority").count - 1,
                       transport.components(separatedBy: "foregroundSession.dataTask(with:").count - 1, "cada conexión rápida va al frente")
        XCTAssertTrue(finish.contains("message: DownloadMessages.stalled, now: true)"), "un pedazo atorado no espera para reintentar")
        // Un pedazo que gotea (0,1 MB/s cuando la descarga fue a 40) se vuelve a pedir; con toda la red lenta, no.
        XCTAssertTrue(DownloadPlan.isDripping(rate: 100_000, siblings: [], peak: 40_000_000), "el último pedazo, solo")
        XCTAssertTrue(DownloadPlan.isDripping(rate: 100_000, siblings: [], peak: 2_000_000), "al reabrir la app: 0,1 contra 2 MB/s por conexión")
        XCTAssertTrue(DownloadPlan.isDripping(rate: 100_000, siblings: [5_000_000, 4_000_000, 90_000], peak: 6_000_000), "uno lento entre rápidos")
        XCTAssertFalse(DownloadPlan.isDripping(rate: 300_000, siblings: [], peak: 400_000), "red lenta pareja: no se toca")
        XCTAssertFalse(DownloadPlan.isDripping(rate: 3_000_000, siblings: [], peak: 80_000_000), "rápido aunque menos que el mejor: no se toca")
        // Al salir de la app iOS frena todos a la vez: antes se cortaban los 8 cada 6 s y la descarga se quedaba a la mitad.
        XCTAssertFalse(DownloadPlan.isDripping(rate: 90_000, siblings: [100_000, 120_000, 80_000, 150_000], peak: 5_000_000),
                       "todos lentos a la vez: no se toca")
        XCTAssertTrue(lane.contains("if dripping { return restartDripping("), "el carril rápido mide cada pedazo")
    }

    /// Una descarga, un solo aviso aunque iOS empiece su tarea mientras el de Orbital se arma (Fer, 15 dic 2026: «las 2
    /// notificaciones», la de Orbital congelada en «En espera 0 %»): justo antes de pedirlo se vuelve a mirar si ya se quitó.
    func testOrbitalsDownloadActivityNeverJoinsIOSOne() throws {
        let source = try SourceCache.text(repo.appendingPathComponent("ios/App/Sources/Platform/DownloadLiveActivityController.swift"))
        let guardLine = try XCTUnwrap(source.range(of: "guard !dismissedByUser, !suppressed else { return }"))
        let request = try XCTUnwrap(source.range(of: "Activity.request(attributes: DownloadActivityAttributes()"))
        XCTAssertLessThan(guardLine.lowerBound, request.lowerBound)
        XCTAssertTrue(source.contains("for live in Activity<DownloadActivityAttributes>.activities where"), "al quitarla, ninguna se queda viva")
    }

    /// Lo que baja se ve al momento en la pantalla donde estás: cada destino de Descargas sigue la cola (la portada, al entrar,
    /// se queda detrás y deja de seguirla; lo terminado se quedaba en 99 %, Fer, 15 dic 2026).
    func testEveryDownloadsScreenFollowsTheQueue() throws {
        let source = try SourceCache.text(repo.appendingPathComponent("ios/App/Sources/Screens/DownloadsView.swift"))
        for route in ["DownloadSeriesRoute", "DownloadSeasonRoute", "Part"] {
            let start = try XCTUnwrap(source.range(of: ".navigationDestination(for: \(route).self)"), route)
            let rest = source[start.upperBound...]
            let end = rest.range(of: ".navigationDestination(for:")?.lowerBound ?? rest.endIndex
            XCTAssertTrue(rest[..<end].contains("await observer.model.run()"), "\(route): sigue la cola mientras está a la vista")
        }
    }
}

extension DesignRulesTests {
    func testOrbitalPanelAndDownloads() throws {
        func read(_ path: String) throws -> String {
            try SourceCache.text(repo.appendingPathComponent("ios/App/Sources/" + path + ".swift"))
        }
        let top = try read("Screens/HomeTopTen")
        XCTAssertTrue(top.contains("poster: g.poster") && top.contains("LazyHStack(alignment: .top"))
        XCTAssertTrue(try read("Design/Tokens+Entradas").contains("bandCount = 6"))
        XCTAssertTrue(try read("Design/VersionList").contains("DSListRow(lead: .flag(option.showsLanguage ? code"))
        XCTAssertTrue(try read("Screens/SourcesSheet").contains(".playerSheetTint(art: cover)"))
        XCTAssertTrue(try read("Screens/RootView").contains("env.resumeMediaDownloads()"))
        XCTAssertTrue(try read("Platform/DownloadContinuation").contains("guard downloadContinuation.mediaActivity, playing == nil"))
        let ui = try read("App/AppUI")
        XCTAssertTrue(ui.contains("if openRemote { cancelDownloadReturn() }") && ui.contains("downloadReturn?.cancel()"))
        XCTAssertTrue(try read("AppEnvironment").contains("ui.cancelDownloadReturn()"))
        XCTAssertTrue(try read("Platform/DownloadContinuation").contains("!ui.remotePresented, !ui.seeingDownloads"))
        let line = try read("Screens/HomeTimeline")
        XCTAssertTrue(line.contains(".pagingArrows(position: $position)") && !line.contains(".scrollPosition("),
                      "El carrusel y las flechas comparten la posición inicial de Hoy")
        XCTAssertTrue(try read("Screens/TitleView+Version").contains("[LanguageFlags.flag(code) ?? languageName, quality.first]"))
    }
}

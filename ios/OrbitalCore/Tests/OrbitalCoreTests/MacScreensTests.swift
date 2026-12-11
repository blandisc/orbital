import XCTest

/// Pantallas hechas para la Mac (Fernando, 10 dic 2026: «que las pantallas… hagan sentido para la plataforma Mac»).
final class MacScreensTests: XCTestCase {
    private func source(_ path: String) throws -> String {
        var url = URL(fileURLWithPath: #filePath)
        for _ in 0..<5 { url.deleteLastPathComponent() }
        return try String(contentsOf: url.appendingPathComponent("ios/App/Sources/\(path)"), encoding: .utf8)
    }

    /// En la Mac toda lista deja aire entre sus grupos: el rótulo de uno no se pega a la explicación del anterior
    /// (Real-Debrid y Torrentio lo tenían pegado fuera del panel de Ajustes).
    func testEveryMacListLeavesRoomBetweenGroups() throws {
        let root = try source("Screens/RootView.swift")
        XCTAssertTrue(root.contains(".listSectionSpacing(ThisDevice.isMac ? .custom(DS.Mac.settingsSectionGap)"),
                      "la raíz de la app pone el aire entre grupos en la Mac, para todas las listas")
    }

    /// En la Mac los seis atajos de Búsqueda avanzada van en un solo renglón y responden al puntero.
    func testSearchShortcutsFitOneRowOnTheMac() throws {
        let door = try source("Design/FilterDoorQuiet.swift")
        XCTAssertTrue(door.contains("ThisDevice.isMac ? 6 : 3"), "seis por renglón en la Mac")
        XCTAssertTrue(door.contains(".pointerHover(.highlight)"), "el puntero ilumina el atajo")
    }

    /// DM-A: en la Mac «Decide por mí» es una hoja ancha cuyos carteles caben en el alto de la ventana, y se usa con teclas.
    func testDecideIsWideAndUsesKeysOnTheMac() throws {
        let decide = try source("Screens/DecideView.swift")
        XCTAssertTrue(decide.contains("DecideView.macDecideWidth"), "la hoja ancha en la Mac")
        XCTAssertTrue(decide.contains("Self.macTrioWidth"), "los carteles no empujan los botones fuera de la ventana")
        XCTAssertTrue(decide.contains("BareKeys(keys: [\"1\", \"2\", \"3\", \" \"])"), "1, 2, 3 y espacio")
    }

    /// En la Mac nada se corta con espacio de sobra ni sale repetido: las notas de Voz y Siri se leen completas y una tarjeta
    /// que ya trae su flecha no recibe otra de `PaneLink`.
    func testVoiceGuideReadsWholeOnTheMac() throws {
        let voice = try source("Screens/VoiceGuideView.swift")
        XCTAssertTrue(voice.contains("typeSize.isAccessibilitySize || ThisDevice.isMac ? nil : 1"), "notas completas en la Mac")
        XCTAssertTrue(voice.contains("PaneLink(Text(\"Más frases, por tema\"), chevron: false)"), "una sola flecha")
        XCTAssertTrue(try source("Design/SettingsParts.swift").contains("if chevron {"), "PaneLink puede omitir su flecha")
    }

    /// La bienvenida en una ventana de Mac apaisada va en dos mitades y la escena cabe a lo ancho (10 dic 2026).
    func testWelcomeSplitsInAWideMacWindow() throws {
        let w = try source("Screens/Onboarding/OnboardingWelcome.swift")
        XCTAssertTrue(w.contains("ThisDevice.isMac && window.width > window.height * DS.Welcome.macSplitAspect"), "mitades en la Mac")
        XCTAssertTrue(w.contains("geo.size.width / DS.Welcome.sceneWidth"), "la escena cabe a lo ancho")
    }

    /// En la Mac, con la ventana atrás, el botón principal se sigue leyendo (10 dic 2026).
    func testPrimaryButtonsReadInABackWindow() throws {
        XCTAssertTrue(try source("Design/Buttons.swift").contains("ThisDevice.isMac && !active ? DS.text : DS.onPrimary"), "botón principal")
        XCTAssertTrue(try source("Design/Surfaces.swift").contains("ThisDevice.isMac && !active ? DS.text : DS.onPrimary"), "temporada elegida")
    }

    /// «No se pudo ver» va en columna salvo que falte alto: en una ventana de Mac apenas más ancha que alta, «Cerrar» quedaba
    /// suelto a un lado (10 dic 2026).
    func testPlayerFailureStacksUnlessShort() throws {
        XCTAssertTrue(try source("Design/PlayerFailureView.swift").contains("geo.size.width > geo.size.height && geo.size.height <"))
    }

    /// Explorar: «Decide por mí» es la primera fila debajo del mosaico, no encima del muro (DP-C, Fernando, 11 dic 2026: «no
    /// arriba perdido… como estaba antes»).
    func testDecideDoorIsTheFirstRowBelowTheMosaic() throws {
        let list = try source("Screens/ListsView.swift")
        let mosaic = try XCTUnwrap(list.range(of: "MosaicCover(posters:")), door = try XCTUnwrap(list.range(of: "DecideDoor(posters:"))
        let today = try XCTUnwrap(list.range(of: "CollectionSection.forYou.title"))
        XCTAssertTrue(mosaic.lowerBound < door.lowerBound && door.lowerBound < today.lowerBound, "mosaico, luego «Decide por mí», luego «Lo que se ve hoy»")
        XCTAssertFalse(list.contains("doorLayer"), "ya no va encima del muro")
    }

    /// La entrada de la Saga no lleva ▶ junto a su nombre (PL, Fernando, 11 dic 2026): la que sigue se abre desde su póster.
    func testSagaHasNoPlayNextToItsName() throws {
        let saga = try source("Design/Saga.swift")
        XCTAssertFalse(saga.contains("playButton"), "sin el ▶ redondo junto al nombre de la saga")
    }

    /// La Mac abre la ventana ya activa: lo de «al volver a la app» (tus estrellas, la pastilla de calificar) corre también al
    /// arrancar (10 dic 2026).
    func testLaunchRunsTheBecameActiveWorkOnTheMac() throws {
        XCTAssertTrue(try source("Screens/RootView.swift").contains(".onChange(of: scenePhase, initial: true)"))
    }
}

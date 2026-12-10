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
}

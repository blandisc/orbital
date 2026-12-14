import XCTest

/// «El control dice qué tan al día está» (CT-C, 14 dic 2026; `docs/ios-interfaz.md`): la hoja y el panel del control llevan
/// la línea de arriba, y un control de juego que la TV no oye no se pinta como vivo.
extension DesignRulesTests {
    func testTheRemoteSaysHowFreshItIs() throws {
        let screens = try sources(["Screens"])
        for name in ["RemoteSheet.swift", "RemoteSheet+Panel.swift"] {
            let file = try XCTUnwrap(screens.first { $0.name == name }, "falta \(name)")
            XCTAssertTrue(file.lines.contains { $0.contains("linkLine(model)") && !$0.trimmingCharacters(in: .whitespaces).hasPrefix("//") },
                          "\(name): el control dice arriba qué tan al día está (`linkLine`)")
        }
        let design = try sources(["Design"])
        let controllers = try XCTUnwrap(design.first { $0.name == "RemoteControllers.swift" }).lines.joined(separator: "\n")
        XCTAssertTrue(controllers.contains("player.live ?"), "Un control que la TV no oye va atenuado, no como vivo")
        XCTAssertFalse(controllers.contains("\"powerplug"), "«wired» no se pinta como cable: puede ser el receptor")
    }
}

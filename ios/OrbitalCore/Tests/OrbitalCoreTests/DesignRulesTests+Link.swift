import XCTest

/// «El control dice qué tan al día está» (CT-C, 14 dic 2026; `docs/ios-interfaz.md`). Lo que dice la línea lo decide
/// `TVNowModel.link` (sus pruebas, en `TVNowLinkTests`); aquí, que la hoja y el panel la enseñen arriba y que la línea la
/// arme de ese estado y no de sus propias cuentas.
extension DesignRulesTests {
    func testTheRemoteSaysHowFreshItIs() throws {
        let screens = try sources(["Screens"])
        for name in ["RemoteSheet.swift", "RemoteSheet+Panel.swift"] {
            let file = try XCTUnwrap(screens.first { $0.name == name }, "falta \(name)")
            XCTAssertTrue(file.lines.contains { $0.contains("linkLine(model)") && !$0.trimmingCharacters(in: .whitespaces).hasPrefix("//") },
                          "\(name): el control dice arriba qué tan al día está (`linkLine`)")
        }
        let modes = try XCTUnwrap(screens.first { $0.name == "RemoteSheet+Modes.swift" }).lines.joined(separator: "\n")
        XCTAssertTrue(modes.contains("switch model.link"), "la línea sale de `TVNowModel.link`, no de sus propias cuentas")
        for field in ["model.heardAt", "model.catchingUp", "model.unconfirmed"] {
            XCTAssertFalse(modes.contains(field), "la línea no decide sola con `\(field)`: lo decide `TVNowModel.link`")
        }
    }
}

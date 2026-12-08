import XCTest

/// Los pasos ‹ › y − + de «Audio y subtítulos» van un poco más chicos que un botón suelto (SP-A, 8 dic 2026). Regla en
/// `docs/ios-interfaz.md` § «Opciones que se eligen».
extension DesignRulesTests {
    func testSubtitleStepsAreNotLarge() throws {
        let file = try XCTUnwrap(try sources(["Design"]).first { $0.name == "SubtitlePanel+Rows.swift" })
        let code = file.lines.joined(separator: "\n")
        let start = try XCTUnwrap(code.range(of: "struct SubtitleSteps"))
        let body = code[start.lowerBound...]
        let buttons = body.components(separatedBy: "DSIconButton(").dropFirst().prefix(2)
        XCTAssertEqual(buttons.count, 2)
        for b in buttons {
            let call = b.prefix { $0 != "{" }
            XCTAssertTrue(call.contains("size: .regular") || call.contains("size: .small"),
                          "Los pasos de «Audio y subtítulos» no van en `.large`: \(call)")
        }
    }
}

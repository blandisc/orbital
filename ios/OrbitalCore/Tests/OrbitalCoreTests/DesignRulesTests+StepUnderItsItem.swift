import XCTest

/// Lo que marca algo va pegado a lo que marca (Fernando, 7 dic 2026, la saga en el Duo abierto: el ✓ caía a media película y el
/// ▶ fuera de su póster). Regla en `docs/ios-interfaz.md` § «Lo que acompaña a un control va en su misma línea».
extension DesignRulesTests {
    func testProgressStepLivesUnderItsItem() throws {
        let all = try sources()
        let saga = try XCTUnwrap(all.first { $0.name == "Saga.swift" }).lines.joined(separator: "\n")
        // El paso se pone dentro de la columna de cada póster, no aparte con anchos calculados.
        let part = try XCTUnwrap(saga.range(of: "private func part(_ p: SagaPart)"), "SagaRow.part arma cada columna")
        let column = saga[part.upperBound...].prefix(900)
        XCTAssertTrue(column.contains("SagaStep("), "El punto de la saga va dentro de la columna de su póster")
        // Ninguna línea de pasos se dibuja aparte de lo que marca: ni `.position(x:` ni anchos de póster calculados.
        for file in all {
            let text = file.lines.joined(separator: "\n")
            for name in ["struct SagaStep", "struct SagaSteps"] where text.contains(name) {
                let body = text[text.range(of: name)!.lowerBound...].prefix(2500)
                XCTAssertFalse(body.contains(".position(x:"), "\(file.path): un paso no se coloca a mano; vive en la columna de lo que marca")
                XCTAssertFalse(body.contains("GeometryReader"), "\(file.path): un paso no calcula dónde cae su póster")
            }
            XCTAssertFalse(text.contains("SagaSteps("), "\(file.path): la línea de pasos aparte ya no existe; usa SagaStep en cada columna")
        }
    }
}

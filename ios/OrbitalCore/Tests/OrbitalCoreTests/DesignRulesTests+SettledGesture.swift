import XCTest

/// Lo que dejas con un gesto se queda donde lo dejaste: nada se reacomoda solo al soltar (Fernando, 1 dic 2026, en su Duo: al
/// pellizcar «se vuelve a hacer chica y se vuelve a hacer grande»). La capa del video anima sola su `videoGravity` (¼ s): el
/// pellizco ya llevó la imagen a su tamaño y, al cambiar el modo, la capa la encogía y la volvía a crecer. Todo cambio de
/// `videoGravity` va dentro de `VideoZoom.withoutLayerAnimation`. (El pellizco de punta a punta: `PlayerPinchUITests`.)
extension DesignRulesTests {
    func testVideoModeChangesDoNotAnimateOnTheirOwn() throws {
        var offenders: [String] = []
        for source in try sources(["Platform", "Screens", "Design"]) {
            for (i, line) in source.lines.enumerated() where line.contains("videoGravity = ") && !line.contains("withoutLayerAnimation") {
                // Al crear la capa (aún sin nada en pantalla) no hay qué animar.
                if line.contains("override init(") { continue }
                offenders.append("\(source.name):\(i + 1)")
            }
        }
        XCTAssertEqual(offenders, [], "cambia el modo del video dentro de `VideoZoom.withoutLayerAnimation` (si no, la imagen rebota)")
    }
}

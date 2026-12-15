import XCTest
@testable import OrbitalCore

/// CL-C: las hojas del reproductor teñidas del color de lo que ves se leen con cualquier arte, y cada serie se siente distinta.
final class PlayerSheetTintTests: XCTestCase {
    /// Todos los tonos del arte (uno cada 3°, saturación baja, media y alta): el nombre, la segunda línea y el turquesa
    /// («Viendo», la palomita), en la hoja y sobre lo elegido, ≥ 4.5:1 con el vidrio sobre una escena negra y sobre una clara.
    func testPlayerSheetTintKeepsTextReadable() {
        var worstText = Double.infinity, worstGraphic = Double.infinity, worstSelected = Double.infinity
        for hue in stride(from: 0.0, to: 360, by: 3) {
            for saturation in [0.2, 0.55, 1.0] {
                let art = ArtPalette.palette(for: (hue, saturation)).tint
                guard let sheet = PlayerSheetTint.color(fromArtTint: art) else { return XCTFail("un arte con color tiñe (\(hue)°)") }
                let backs = PlayerSheetTint.backgrounds(sheet)
                for back in backs.plain {
                    for text in PlayerSheetTint.texts { worstText = min(worstText, PlayerSheetTint.contrast(text, onSheet: back)) }
                    worstGraphic = min(worstGraphic, PlayerSheetTint.contrast(PlayerSheetTint.teal, onSheet: back))
                }
                for back in backs.selected {
                    for text in PlayerSheetTint.texts + [PlayerSheetTint.teal] { worstSelected = min(worstSelected, PlayerSheetTint.contrast(text, onSheet: back)) }
                }
            }
        }
        XCTAssertGreaterThanOrEqual(worstText, 4.5, "el texto blanco y el gris en la hoja teñida, en AA")
        XCTAssertGreaterThanOrEqual(worstGraphic, 3, "la palomita y la raya turquesa se distinguen en la hoja")
        XCTAssertGreaterThanOrEqual(worstSelected, 4.5, "sobre lo elegido, el nombre, el gris y «Viendo» en AA")
    }

    /// Lo elegido se lee turquesa sobre cualquier tinte: su relleno es un turquesa propio casi opaco, no el fondo teñido.
    func testSelectedReadsTurquoiseOnAnyTint() {
        // El aclarado del vidrio se midió en el 17 Pro: la hoja roja salió #b32b23 y lo elegido sobre ella #205f59.
        XCTAssertGreaterThanOrEqual(PlayerSheetTint.glassLift, 1.55, "con el aclarado medido del vidrio, no con la mezcla sola")
        let fill = ArtPalette.rgbToHsl(rgb255(PlayerSheetTint.selectedFill))
        XCTAssertTrue((165...185).contains(fill.h) && fill.s >= 0.6, "el relleno es turquesa")
        XCTAssertGreaterThanOrEqual(PlayerSheetTint.selectedAlpha, 0.85, "casi opaco: no lo apaga el tinte de abajo")
        for hue in [0.0, 30, 60, 120, 240, 280] {
            let sheet = PlayerSheetTint.color(hue: hue, saturation: 0.6)
            for back in PlayerSheetTint.backgrounds(sheet).selected {
                let h = ArtPalette.rgbToHsl(rgb255(back))
                XCTAssertTrue((150...200).contains(h.h), "lo elegido sigue turquesa sobre \(hue)° (\(back))")
            }
        }
    }

    private func rgb255(_ hex: String) -> ArtPalette.RGB {
        let c = rgb(hex: hex)!
        return (Int((c.r * 255).rounded()), Int((c.g * 255).rounded()), Int((c.b * 255).rounded()))
    }

    /// Sin miedo al color: cada tono conserva su color (saturación ≥ 0.5) y se distinguen entre sí; un arte gris no tiñe.
    func testPlayerSheetTintIsColorful() {
        XCTAssertNil(PlayerSheetTint.color(fromArtTint: ArtPalette.neutralTint), "un arte gris deja el vidrio de siempre")
        let reds = PlayerSheetTint.color(hue: 0, saturation: 0.4), blues = PlayerSheetTint.color(hue: 220, saturation: 0.4)
        XCTAssertGreaterThanOrEqual(ArtPalette.rgbToHsl(reds).s, 0.79, "saturado: se ve de color, no gris cálido")
        // Rojo, azul, verde, morado y amarillo: cada uno con luz suficiente para verse de color (no casi negro).
        for (hue, minLight) in [(0.0, 0.28), (220, 0.28), (120, 0.15), (280, 0.28), (60, 0.12)] {
            XCTAssertGreaterThanOrEqual(ArtPalette.rgbToHsl(PlayerSheetTint.color(hue: hue, saturation: 0.6)).l, minLight, "\(hue)° con luz")
        }
        XCTAssertGreaterThan(reds.r, reds.b + 60, "un rojo se ve rojo")
        XCTAssertGreaterThan(blues.b, blues.r + 40, "un azul se ve azul")
    }
}

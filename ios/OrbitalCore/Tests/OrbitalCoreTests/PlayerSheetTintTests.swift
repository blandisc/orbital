import XCTest
@testable import OrbitalCore

/// CL-C: las hojas del reproductor teñidas del color de lo que ves se leen con cualquier arte, y cada serie se siente distinta.
final class PlayerSheetTintTests: XCTestCase {
    /// Todos los tonos del arte (uno cada 3°, saturación baja, media y alta): el nombre, la segunda línea y el turquesa
    /// («Viendo», la palomita), en la hoja y sobre lo elegido, ≥ 4.5:1 con el vidrio sobre una escena negra y sobre una clara.
    func testPlayerSheetTintKeepsTextReadable() {
        var worstText = Double.infinity
        for hue in stride(from: 0.0, to: 360, by: 3) {
            for saturation in [0.2, 0.55, 1.0] {
                let art = ArtPalette.palette(for: (hue, saturation)).tint
                guard let sheet = PlayerSheetTint.color(fromArtTint: art) else { return XCTFail("un arte con color tiñe (\(hue)°)") }
                let backs = PlayerSheetTint.backgrounds(sheet)
                for back in backs.plain + backs.selected {
                    for text in PlayerSheetTint.texts { worstText = min(worstText, DesignTokens.contrast(text, back)) }
                }
            }
        }
        XCTAssertGreaterThanOrEqual(worstText, 4.5, "el texto de las hojas teñidas en AA")
        XCTAssertTrue(PlayerSheetTint.texts.contains(DesignTokens.Role.live.hex.dark), "el turquesa también se mide")
    }

    /// Sin miedo al color: cada tono conserva su color (saturación ≥ 0.5) y se distinguen entre sí; un arte gris no tiñe.
    func testPlayerSheetTintIsColorful() {
        XCTAssertNil(PlayerSheetTint.color(fromArtTint: ArtPalette.neutralTint), "un arte gris deja el vidrio de siempre")
        let reds = PlayerSheetTint.color(hue: 0, saturation: 0.4), blues = PlayerSheetTint.color(hue: 220, saturation: 0.4)
        XCTAssertGreaterThanOrEqual(ArtPalette.rgbToHsl(reds).s, 0.49)
        XCTAssertGreaterThan(reds.r, reds.b + 60, "un rojo se ve rojo")
        XCTAssertGreaterThan(blues.b, blues.r + 40, "un azul se ve azul")
    }
}

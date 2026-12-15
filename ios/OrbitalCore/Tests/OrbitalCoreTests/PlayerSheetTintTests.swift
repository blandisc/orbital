import XCTest
@testable import OrbitalCore

/// CL-C: las hojas del reproductor teñidas del color de lo que ves se leen con cualquier arte, lo elegido se distingue, y
/// cada serie se siente distinta.
final class PlayerSheetTintTests: XCTestCase {
    /// Todos los tonos del arte (uno cada 3°, saturación baja, media y alta), con el vidrio sobre una escena negra y una blanca
    /// y con lo que el vidrio aclara: el nombre, la segunda línea y el ámbar ≥ 4.5:1; el turquesa, el verde y el ámbar como
    /// gráficos ≥ 3:1; sobre lo elegido, el texto y «Viendo» ≥ 4.5:1.
    func testPlayerSheetTintKeepsTextReadable() {
        var worstText = Double.infinity, worstGraphic = Double.infinity, worstSelected = Double.infinity
        for hue in stride(from: 0.0, to: 360, by: 3) {
            for saturation in [0.2, 0.55, 1.0] {
                let art = ArtPalette.palette(for: (hue, saturation)).tint
                guard let colors = PlayerSheetTint.colors(fromArtTint: art) else { return XCTFail("un arte con color tiñe (\(hue)°)") }
                let backs = PlayerSheetTint.backgrounds(colors)
                for back in backs.plain {
                    for text in PlayerSheetTint.texts { worstText = min(worstText, PlayerSheetTint.contrast(text, onSheet: back)) }
                    for mark in PlayerSheetTint.graphics { worstGraphic = min(worstGraphic, PlayerSheetTint.contrast(mark, onSheet: back)) }
                }
                for back in backs.selected {
                    for text in PlayerSheetTint.texts + [PlayerSheetTint.teal] { worstSelected = min(worstSelected, PlayerSheetTint.contrast(text, onSelected: back)) }
                }
            }
        }
        XCTAssertGreaterThanOrEqual(worstText, 4.5, "el blanco, el gris y el ámbar en la hoja teñida, en AA")
        XCTAssertGreaterThanOrEqual(worstGraphic, 3, "la palomita turquesa, el rayo verde y los íconos ámbar se distinguen")
        XCTAssertGreaterThanOrEqual(worstSelected, 4.5, "sobre lo elegido, el nombre, el gris, el ámbar y «Viendo» en AA")
        XCTAssertTrue(PlayerSheetTint.texts.contains(DesignTokens.Role.warning.hex.dark), "el ámbar de «Todas las fuentes» se mide")
        XCTAssertTrue(PlayerSheetTint.graphics.contains(DesignTokens.PhoneRole.success.hex.dark), "el verde de «Al instante» se mide")
        XCTAssertTrue(PlayerSheetTint.bases.contains("#ffffff"), "con una escena blanca de verdad detrás del vidrio")
    }

    /// Todo el círculo, cada 15°: lo elegido se distingue de la hoja (≥ 1.3 de luminancia) y es turquesa; un arte turquesa
    /// corre su hoja de tono (con el cian solo se veía la palomita).
    func testSelectedStandsApartOnEveryHue() {
        for hue in stride(from: 0.0, to: 360, by: 15) {
            let colors = PlayerSheetTint.colors(hue: hue, saturation: 0.6)
            let backs = PlayerSheetTint.backgrounds(colors)
            for (plain, chosen) in zip(backs.plain, backs.selected) {
                XCTAssertGreaterThanOrEqual(PlayerSheetTint.apart(sheet: plain, selected: chosen), 1.3, "\(hue)°: lo elegido (\(chosen)) se parece a la hoja (\(plain))")
            }
            let fill = ArtPalette.rgbToHsl(rgb255(colors.selected))
            XCTAssertTrue((165...185).contains(fill.h) && fill.s >= 0.6, "\(hue)°: lo elegido es turquesa (\(colors.selected))")
            let sheet = ArtPalette.rgbToHsl(rgb255(colors.sheet)).h
            let distance = abs((sheet - fill.h + 540).truncatingRemainder(dividingBy: 360) - 180)
            XCTAssertGreaterThanOrEqual(distance, 20, "\(hue)°: la hoja no es del tono de lo elegido (\(colors.sheet))")
        }
    }

    /// Sin miedo al color: un arte con poco color sale saturado; un arte gris no tiñe; rojo, azul, verde, morado y amarillo
    /// con luz suficiente para verse de color (no casi negro).
    func testPlayerSheetTintIsColorful() {
        XCTAssertNil(PlayerSheetTint.colors(fromArtTint: ArtPalette.palette(for: nil).tint), "un arte gris deja el vidrio de siempre")
        let reds = rgb255(PlayerSheetTint.colors(hue: 0, saturation: 0.4).sheet), blues = rgb255(PlayerSheetTint.colors(hue: 220, saturation: 0.4).sheet)
        XCTAssertGreaterThanOrEqual(ArtPalette.rgbToHsl(reds).s, 0.79, "saturado: se ve de color, no gris cálido")
        XCTAssertGreaterThan(reds.r, reds.b + 60, "el rojo se ve rojo")
        XCTAssertGreaterThan(blues.b, blues.r + 40, "el azul se ve azul")
        for (hue, minLight) in [(0.0, 0.2), (220, 0.2), (120, 0.1), (280, 0.2), (60, 0.08)] {
            let l = ArtPalette.rgbToHsl(rgb255(PlayerSheetTint.colors(hue: hue, saturation: 0.6).sheet)).l
            XCTAssertGreaterThanOrEqual(l, minLight, "\(hue)° con luz")
        }
    }

    private func rgb255(_ hex: String) -> ArtPalette.RGB {
        let c = rgb(hex: hex)!
        return (Int((c.r * 255).rounded()), Int((c.g * 255).rounded()), Int((c.b * 255).rounded()))
    }
}

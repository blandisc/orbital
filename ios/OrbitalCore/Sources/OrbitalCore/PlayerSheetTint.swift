import Foundation

/// CL-C (Fer, 14 dic 2026: «un poco más de color, de diferentes colores… con tu sensibilidad artística»): las hojas que salen
/// sobre el video («Audio y subtítulos», «Episodios», el «⋯» con la velocidad y, después, la pausa de los juegos) se tiñen del
/// color de lo que ves, y lo elegido va en turquesa (relleno suave y palomita). Cada serie se siente distinta, pero todo el
/// texto se lee (≥ 4.5:1): el tono se saca del arte (`ArtPalette`) con su saturación subida y su luz bajada hasta donde el
/// texto atenuado y el turquesa sobre lo elegido siguen en AA. Los amarillos y verdes, que pesan más a la vista, quedan más hondos (oliva,
/// bosque); los rojos, morados y azules, más vivos. `PlayerSheetTintTests` lo mide en todo el
/// círculo de tonos.
public enum PlayerSheetTint {
    /// Cuánto pesa el color en el vidrio (`.glassEffect(.regular.tint(color.opacity(alpha)))`).
    public static let alpha = 0.75
    /// El relleno turquesa de lo elegido (sobre la hoja ya teñida).
    public static let selectedAlpha = 0.16
    /// Contra qué se mide: el vidrio sobre una escena negra y sobre una clara (lo que deja ver el vidrio del sistema).
    public static let bases = ["#000000", "#55555d"]
    /// La saturación del tono: nunca deslavado ni chillón.
    static let saturation = (min: 0.5, max: 0.85)
    /// La luz más alta que se prueba (rojos y morados) y la más honda (amarillos).
    static let light = (max: 0.32, min: 0.1, step: 0.01)
    /// Un arte casi gris (el neutro de `ArtPalette`) no tiñe: la hoja queda en el vidrio de siempre.
    static let grayBelow = 0.1

    /// El color de la hoja para el tono oscuro del arte (`ArtPalette.palette(for:).tint`), o nil si el arte es casi gris.
    public static func color(fromArtTint tint: ArtPalette.RGB) -> ArtPalette.RGB? {
        let hsl = ArtPalette.rgbToHsl(tint)
        guard hsl.s >= grayBelow else { return nil }
        return color(hue: hsl.h, saturation: hsl.s)
    }

    /// El tono con la luz más alta en que el texto atenuado sobre lo elegido, en la base más clara, sigue en AA.
    public static func color(hue: Double, saturation: Double) -> ArtPalette.RGB {
        let s = min(max(saturation, Self.saturation.min), Self.saturation.max)
        var l = light.max
        while l > light.min {
            let c = ArtPalette.hslToRgb(hue, s, l)
            if readable(c) { return c }
            l -= light.step
        }
        return ArtPalette.hslToRgb(hue, s, light.min)
    }

    /// Lo que se ve detrás del texto: la hoja (y lo elegido) sobre cada base.
    public static func backgrounds(_ sheet: ArtPalette.RGB) -> (plain: [String], selected: [String]) {
        let teal = rgb(hex: DesignTokens.Role.live.hex.dark)!
        var plain: [String] = [], selected: [String] = []
        for base in bases {
            let b = rgb(hex: base)!
            let tinted = mix((Double(sheet.r) / 255, Double(sheet.g) / 255, Double(sheet.b) / 255), alpha, over: b)
            plain.append(hex(tinted))
            selected.append(hex(mix(teal, selectedAlpha, over: tinted)))
        }
        return (plain, selected)
    }

    /// Los textos que van encima: el nombre (`label`), el gris de la segunda línea (`mutedOnArt`) y el turquesa de lo que pasa
    /// ahora («Viendo», sobre lo elegido).
    public static let texts = [DesignTokens.Role.label.hex.dark, DesignTokens.PhoneRole.mutedOnArt.hex.dark, DesignTokens.Role.live.hex.dark]

    static func readable(_ sheet: ArtPalette.RGB) -> Bool {
        let backs = backgrounds(sheet)
        return (backs.plain + backs.selected).allSatisfy { back in texts.allSatisfy { DesignTokens.contrast($0, back) >= 4.6 } }
    }

    private typealias Unit = (r: Double, g: Double, b: Double)
    private static func mix(_ top: Unit, _ a: Double, over bottom: Unit) -> Unit {
        (top.r * a + bottom.r * (1 - a), top.g * a + bottom.g * (1 - a), top.b * a + bottom.b * (1 - a))
    }
    private static func hex(_ c: Unit) -> String {
        String(format: "#%02x%02x%02x", Int((c.r * 255).rounded()), Int((c.g * 255).rounded()), Int((c.b * 255).rounded()))
    }
}

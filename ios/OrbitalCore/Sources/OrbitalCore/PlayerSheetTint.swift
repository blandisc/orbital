import Foundation

/// CL-C (Fer, 14 dic 2026: «un poco más de color, de diferentes colores… con tu sensibilidad artística»): las hojas que salen
/// sobre el video («Audio y subtítulos», «Episodios», el «⋯» con la velocidad y, después, la pausa de los juegos) se tiñen del
/// color de lo que ves, y lo elegido va en turquesa (relleno suave y palomita). Cada serie se siente distinta, pero todo el
/// texto se lee (≥ 4.5:1): el tono se saca del arte (`ArtPalette`) con su saturación subida y su luz tan alta como lo deje
/// el AA del texto blanco y gris. Los amarillos y verdes, que pesan más a la vista, quedan más hondos (oliva,
/// bosque); los rojos, morados y azules, más vivos. `PlayerSheetTintTests` lo mide en todo el
/// círculo de tonos.
public enum PlayerSheetTint {
    /// Cuánto pesa el color en el vidrio (`.glassEffect(.regular.tint(color.opacity(alpha)))`): alto, para que la hoja se lea
    /// de color y no como un gris cálido (revisión de 95abbfb10, punto 1).
    public static let alpha = 0.85
    /// Lo elegido: un turquesa hondo propio, casi opaco, igual sobre cualquier tinte (antes un turquesa claro al 16 % que sobre
    /// el café salía oliva; revisión de 95abbfb10, punto 2). El nombre, el gris, «Viendo» y la palomita se leen encima.
    public static let selectedFill = "#0a453f", selectedAlpha = 0.9
    /// Contra qué se mide: el vidrio sobre una escena negra y sobre una clara (lo que deja ver el vidrio del sistema).
    public static let bases = ["#000000", "#55555d"]
    /// El vidrio de iOS 27 aclara lo que tiñe: medido en el 17 Pro (15 dic 2026, cinco tonos), la hoja y lo elegido salen
    /// hasta 1.55 veces más luminosos que la mezcla de arriba. Se mide con ese aclarado, con margen.
    public static let glassLift = 1.6
    /// La saturación del tono: siempre de color, sin miedo.
    static let saturation = (min: 0.8, max: 0.95)
    /// La luz más alta que se prueba (azules y morados llegan alto) y la más honda (amarillos).
    static let light = (max: 0.55, min: 0.1, step: 0.01)
    /// Un arte casi gris (el neutro de `ArtPalette`) no tiñe: la hoja queda en el vidrio de siempre.
    static let grayBelow = 0.1
    /// Lo mínimo: el texto 4.6:1 (AA con margen) y la palomita y la raya turquesa 3:1 (gráficos).
    static let textContrast = 4.6, graphicContrast = 3.0

    /// El color de la hoja para el tono oscuro del arte (`ArtPalette.palette(for:).tint`), o nil si el arte es casi gris.
    public static func color(fromArtTint tint: ArtPalette.RGB) -> ArtPalette.RGB? {
        let hsl = ArtPalette.rgbToHsl(tint)
        guard hsl.s >= grayBelow else { return nil }
        return color(hue: hsl.h, saturation: hsl.s)
    }

    /// El tono con la luz más alta en que el texto y el turquesa, en la base más clara, siguen legibles.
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

    /// Lo que se ve detrás del texto: la hoja sobre cada base, y lo elegido encima de ella.
    public static func backgrounds(_ sheet: ArtPalette.RGB) -> (plain: [String], selected: [String]) {
        let fill = rgb(hex: selectedFill)!
        var plain: [String] = [], selected: [String] = []
        for base in bases {
            let b = rgb(hex: base)!
            let tinted = mix((Double(sheet.r) / 255, Double(sheet.g) / 255, Double(sheet.b) / 255), alpha, over: b)
            plain.append(hex(tinted))
            selected.append(hex(mix(fill, selectedAlpha, over: tinted)))
        }
        return (plain, selected)
    }

    /// Los textos que van encima: el nombre (`label`) y el gris de la segunda línea (`mutedOnArt`).
    public static let texts = [DesignTokens.Role.label.hex.dark, DesignTokens.PhoneRole.mutedOnArt.hex.dark]
    /// El turquesa: texto sobre lo elegido («Viendo»), gráfico en la hoja (la palomita, la raya de la pestaña).
    public static let teal = DesignTokens.Role.live.hex.dark

    /// El contraste de un texto claro sobre un fondo de la hoja, ya con el aclarado del vidrio (`glassLift`).
    public static func contrast(_ text: String, onSheet back: String) -> Double {
        func luminance(_ hex: String) -> Double {
            guard let c = rgb(hex: hex) else { return 0 }
            func channel(_ v: Double) -> Double { v <= 0.03928 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
            return 0.2126 * channel(c.r) + 0.7152 * channel(c.g) + 0.0722 * channel(c.b)
        }
        let (t, b) = (luminance(text), min(1, luminance(back) * glassLift))
        return (max(t, b) + 0.05) / (min(t, b) + 0.05)
    }

    static func readable(_ sheet: ArtPalette.RGB) -> Bool {
        let backs = backgrounds(sheet)
        return backs.plain.allSatisfy { back in
            texts.allSatisfy { contrast($0, onSheet: back) >= textContrast } && contrast(teal, onSheet: back) >= graphicContrast
        } && backs.selected.allSatisfy { back in
            (texts + [teal]).allSatisfy { contrast($0, onSheet: back) >= textContrast }
        }
    }

    private typealias Unit = (r: Double, g: Double, b: Double)
    private static func mix(_ top: Unit, _ a: Double, over bottom: Unit) -> Unit {
        (top.r * a + bottom.r * (1 - a), top.g * a + bottom.g * (1 - a), top.b * a + bottom.b * (1 - a))
    }
    private static func hex(_ c: Unit) -> String {
        String(format: "#%02x%02x%02x", Int((c.r * 255).rounded()), Int((c.g * 255).rounded()), Int((c.b * 255).rounded()))
    }
}

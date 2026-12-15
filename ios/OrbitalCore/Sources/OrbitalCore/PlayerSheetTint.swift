import Foundation

/// CL-C (Fer, 14 dic 2026: «un poco más de color, de diferentes colores… con tu sensibilidad artística»): las hojas que salen
/// sobre el video («Audio y subtítulos», «Episodios», el «⋯» con la velocidad y, después, la pausa de los juegos) se tiñen del
/// color de lo que ves, y lo elegido va en turquesa (relleno hondo y palomita). Cada serie se siente distinta, pero todo el
/// texto se lee (≥ 4.5:1): el tono se saca del arte (`ArtPalette`) con su saturación subida y su luz tan alta como lo deje
/// el AA del texto blanco, gris y ámbar, con el vidrio sobre una escena negra o blanca. Los amarillos y verdes, que pesan más
/// a la vista, quedan más hondos (oliva, bosque); los rojos, morados y azules, más vivos. Lo elegido siempre se distingue de
/// la hoja (`selectedApart`), y un arte turquesa corre su hoja de tono para no confundirse con él. `PlayerSheetTintTests` lo
/// mide en todo el círculo de tonos.
public enum PlayerSheetTint {
    /// Cuánto pesa el color en el vidrio (`.glassEffect(.regular.tint(color.opacity(alpha)))`): alto, para que la hoja se lea
    /// de color y no como un gris cálido (revisión de 95abbfb10, punto 1).
    public static let alpha = 0.85
    /// Lo elegido: un relleno turquesa casi opaco sobre la hoja (no se mezcla con el tinte: sobre el café salía oliva).
    public static let selectedAlpha = 0.9
    /// El turquesa de lo elegido (el tono de `teal-300`) y las luces que se prueban, de la más clara a la más honda.
    static let selectedHue = 174.0, selectedSaturation = 0.75
    static let selectedLights = Array(stride(from: 0.24, through: 0.06, by: -0.01))
    /// Sin tinte (arte gris, vidrio de siempre): el turquesa hondo de lo elegido.
    public static let plainSelected = "#0a453f"
    /// Contra qué se mide: el vidrio sobre una escena negra y sobre una blanca de verdad (revisión final, punto 4).
    public static let bases = ["#000000", "#ffffff"]
    /// Lo que de la escena pasa por el vidrio: el vidrio de iOS 27 deja ver la escena al 40 % sobre su gris (`glassVeil`).
    /// Medido en el 17 Pro (15 dic 2026: rojo, verde, azul y morado, con la escena negra y con `-demo-sheet-white`).
    static let sceneThroughGlass = 0.4, glassVeil = "#55555d"
    /// Y además aclara lo que tiñe: la hoja salió hasta 1.52 veces más luminosa que esa mezcla, y lo elegido hasta 1.88.
    /// Se mide con esos aclarados, con margen.
    public static let glassLift = 1.6, selectedLift = 2.0
    /// La saturación del tono: siempre de color, sin miedo.
    static let saturation = (min: 0.8, max: 0.95)
    /// La luz más alta que se prueba (azules y morados llegan alto) y la más honda.
    static let light = (max: 0.55, min: 0.04, step: 0.01)
    /// Un arte casi gris (el neutro de `ArtPalette`) no tiñe: la hoja queda en el vidrio de siempre.
    static let grayBelow = 0.1
    /// Lo mínimo: el texto 4.6:1 (AA con margen); la palomita, la raya, el rayo verde y los íconos ámbar 3:1 (gráficos); y
    /// lo elegido, 1.3 veces más claro u oscuro que la hoja (si no, con un arte turquesa solo se veía la palomita).
    static let textContrast = 4.6, graphicContrast = 3.0, selectedApart = 1.3
    /// Un arte a menos de esto del turquesa corre su hoja hasta aquí (cian 180° → petróleo 199°).
    static let tealApart = 25.0

    /// La hoja y lo elegido, en «#rrggbb».
    public struct Colors: Equatable, Sendable {
        public let sheet: String
        public let selected: String
    }

    /// Los colores de la hoja para el tono oscuro del arte (`ArtPalette.palette(for:).tint`), o nil si el arte es casi gris.
    public static func colors(fromArtTint tint: ArtPalette.RGB) -> Colors? {
        let hsl = ArtPalette.rgbToHsl(tint)
        guard hsl.s >= grayBelow else { return nil }
        return colors(hue: hsl.h, saturation: hsl.s)
    }

    /// El tono con la luz más alta en que todo se lee y lo elegido se distingue, y el turquesa más claro que lo cumple.
    public static func colors(hue: Double, saturation: Double) -> Colors {
        let s = min(max(saturation, Self.saturation.min), Self.saturation.max)
        let h = awayFromTeal(hue)
        var l = light.max
        while l >= light.min {
            let sheet = hex(ArtPalette.hslToRgb(h, s, l))
            if let selected = selectedLights.lazy.map({ hex(ArtPalette.hslToRgb(selectedHue, selectedSaturation, $0)) }).first(where: { readable(sheet, $0) }) {
                return Colors(sheet: sheet, selected: selected)
            }
            l -= light.step
        }
        return Colors(sheet: hex(ArtPalette.hslToRgb(h, s, light.min)), selected: plainSelected)
    }

    /// Un tono cerca del turquesa se corre hasta `tealApart` (al lado que le toca).
    static func awayFromTeal(_ hue: Double) -> Double {
        let d = (hue - selectedHue + 540).truncatingRemainder(dividingBy: 360) - 180
        guard abs(d) < tealApart else { return hue }
        return (selectedHue + (d >= 0 ? tealApart : -tealApart) + 360).truncatingRemainder(dividingBy: 360)
    }

    /// Lo que se ve detrás del texto: la hoja sobre cada base, y lo elegido encima de ella.
    public static func backgrounds(_ colors: Colors) -> (plain: [String], selected: [String]) {
        let sheet = rgb(hex: colors.sheet)!, fill = rgb(hex: colors.selected)!
        var plain: [String] = [], selected: [String] = []
        for scene in bases {
            let tinted = mix(sheet, alpha, over: mix(rgb(hex: scene)!, sceneThroughGlass, over: rgb(hex: glassVeil)!))
            plain.append(hex(tinted))
            selected.append(hex(mix(fill, selectedAlpha, over: tinted)))
        }
        return (plain, selected)
    }

    /// Los textos que van encima: el nombre (`label`), el gris de la segunda línea (`mutedOnArt`) y el ámbar de los avisos
    /// («Grabada en el cine», «¿Otro episodio?» en «Todas las fuentes»).
    public static let texts = [DesignTokens.Role.label.hex.dark, DesignTokens.PhoneRole.mutedOnArt.hex.dark, DesignTokens.Role.warning.hex.dark]
    /// El turquesa: texto sobre lo elegido («Viendo»), gráfico en la hoja (la palomita, la raya de la pestaña).
    public static let teal = DesignTokens.Role.live.hex.dark
    /// Los gráficos de color en la hoja (3:1): el turquesa, el rayo verde de «Al instante» y los íconos ámbar.
    public static let graphics = [teal, DesignTokens.PhoneRole.success.hex.dark, DesignTokens.Role.warning.hex.dark]

    /// El contraste de un color claro sobre la hoja, ya con el aclarado del vidrio (`glassLift`).
    public static func contrast(_ text: String, onSheet back: String) -> Double {
        ratio(luminance(text), min(1, luminance(back) * glassLift))
    }

    /// El contraste de un color claro sobre lo elegido, con su aclarado (`selectedLift`).
    public static func contrast(_ text: String, onSelected back: String) -> Double {
        ratio(luminance(text), min(1, luminance(back) * selectedLift))
    }

    /// Cuánto se distingue lo elegido de la hoja, cada uno con su aclarado.
    public static func apart(sheet: String, selected: String) -> Double {
        ratio(min(1, luminance(sheet) * glassLift), min(1, luminance(selected) * selectedLift))
    }

    static func ratio(_ a: Double, _ b: Double) -> Double { (max(a, b) + 0.05) / (min(a, b) + 0.05) }

    static func readable(_ sheet: String, _ selected: String) -> Bool {
        let backs = backgrounds(Colors(sheet: sheet, selected: selected))
        return zip(backs.plain, backs.selected).allSatisfy { plain, chosen in
            texts.allSatisfy { contrast($0, onSheet: plain) >= textContrast }
                && graphics.allSatisfy { contrast($0, onSheet: plain) >= graphicContrast }
                && (texts + [teal]).allSatisfy { contrast($0, onSelected: chosen) >= textContrast }
                && apart(sheet: plain, selected: chosen) >= selectedApart
        }
    }

    static func luminance(_ hex: String) -> Double {
        guard let c = rgb(hex: hex) else { return 0 }
        func channel(_ v: Double) -> Double { v <= 0.03928 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
        return 0.2126 * channel(c.r) + 0.7152 * channel(c.g) + 0.0722 * channel(c.b)
    }

    private typealias Unit = (r: Double, g: Double, b: Double)
    private static func mix(_ top: Unit, _ a: Double, over bottom: Unit) -> Unit {
        (top.r * a + bottom.r * (1 - a), top.g * a + bottom.g * (1 - a), top.b * a + bottom.b * (1 - a))
    }
    private static func hex(_ c: Unit) -> String {
        String(format: "#%02x%02x%02x", Int((c.r * 255).rounded()), Int((c.g * 255).rounded()), Int((c.b * 255).rounded()))
    }
    static func hex(_ c: ArtPalette.RGB) -> String { String(format: "#%02x%02x%02x", c.r, c.g, c.b) }
}

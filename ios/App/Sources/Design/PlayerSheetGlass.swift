import SwiftUI
import OrbitalCore

/// CL-C (Fer, 14 dic 2026: «un poco más de color, de diferentes colores… con tu sensibilidad artística»): las hojas que salen
/// sobre el video («Audio y subtítulos», su página «Versión», «Episodios», el «⋯» con la velocidad y las preguntas) se tiñen
/// del color de lo que ves, y lo elegido va en turquesa: un relleno suave y la palomita. El color se saca del arte
/// (`ArtTint` → `ArtColors.sheet`, la cuenta de `PlayerSheetTint`, que cuida el AA del texto) y lo pone el reproductor una
/// vez en el entorno (`playerSheetTint(art:)`); un arte gris deja el vidrio de siempre. El color tiñe el vidrio mismo
/// (`.regular.tint`), nunca un relleno debajo: así llega hasta la orilla (la regla del vidrio teñido). Es pieza del sistema:
/// la pausa de los juegos la usará igual.
struct PlayerSheetGlass<S: Shape>: ViewModifier {
    let shape: S
    @Environment(\.playerSheetTint) private var tint

    func body(content: Content) -> some View {
        content.glassEffect(tint.map { .regular.tint($0.opacity(PlayerSheetTint.alpha)) } ?? .regular, in: shape)
    }
}

/// CL-C: lo elegido en una hoja del reproductor, un relleno turquesa hondo detrás del renglón, igual sobre cualquier tinte (la
/// palomita la pone el renglón).
struct PlayerSheetSelected: ViewModifier {
    let on: Bool

    func body(content: Content) -> some View {
        content.background(on ? (DS.Palette.color(hex: PlayerSheetTint.selectedFill) ?? .clear).opacity(PlayerSheetTint.selectedAlpha) : .clear,
                           in: RoundedRectangle(cornerRadius: DS.PlayerPanel.rowRadius, style: .continuous))
    }
}

/// CL-C: saca el color del arte de lo que ves (`ArtTint`, con caché) y lo pone en el entorno para las hojas de adentro.
struct PlayerSheetTintFromArt: ViewModifier {
    let art: String?
    @State private var tint = ArtTint()

    func body(content: Content) -> some View {
        content
            .task(id: art) { await tint.load(art) }
            .environment(\.playerSheetTint, Self.demoTint ?? tint.colors?.sheet)
    }

    /// `-demo-sheet-hue 120`: la demo comparte un solo arte entre las series; para ver la hoja en otro tono (capturas y
    /// pruebas), el tono a mano.
    private static var demoTint: Color? {
        guard Demo.isOn, let hue = Demo.value(after: "-demo-sheet-hue").flatMap(Double.init) else { return nil }
        let c = PlayerSheetTint.color(hue: hue, saturation: 0.6)
        return Color(.sRGB, red: Double(c.r) / 255, green: Double(c.g) / 255, blue: Double(c.b) / 255)   // ds-exception: el color sale de PlayerSheetTint, no es un valor de diseño
    }
}

extension View {
    /// El reproductor: tiñe sus hojas del color de este arte (un arte gris deja el vidrio de siempre).
    func playerSheetTint(art: String?) -> some View { modifier(PlayerSheetTintFromArt(art: art)) }
    /// El vidrio de una hoja del reproductor, teñido del color de lo que ves (CL-C).
    func playerSheetGlass<S: Shape>(in shape: S) -> some View { modifier(PlayerSheetGlass(shape: shape)) }
    /// Lo elegido en una hoja del reproductor: relleno turquesa suave (CL-C).
    func playerSheetSelected(_ on: Bool) -> some View { modifier(PlayerSheetSelected(on: on)) }
}

extension EnvironmentValues {
    /// CL-C: el color de lo que ves para las hojas del reproductor (`ArtColors.sheet`); nil: el vidrio de siempre.
    @Entry var playerSheetTint: Color? = nil
}

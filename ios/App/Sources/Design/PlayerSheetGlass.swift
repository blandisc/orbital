import SwiftUI
import OrbitalCore

/// CL-C (Fer, 14 dic 2026: «un poco más de color, de diferentes colores… con tu sensibilidad artística»): las hojas que salen
/// sobre el video («Audio y subtítulos», su página «Versión», «Episodios», el «⋯» con la velocidad y las preguntas) se tiñen
/// del color de lo que ves. U1 usa una mezcla tenue para las listas de idioma y versión. El color se saca del arte
/// (`ArtTint` → `ArtColors.sheet`, la cuenta de `PlayerSheetTint`, que cuida el AA del texto) y lo pone el reproductor una
/// vez en el entorno (`playerSheetTint(art:)`); un arte gris deja el vidrio de siempre. El color tiñe el vidrio mismo
/// (`.regular.tint`), nunca un relleno debajo: así llega hasta la orilla (la regla del vidrio teñido). Es pieza del sistema:
/// la pausa de los juegos la usará igual.
struct PlayerSheetGlass<S: Shape>: ViewModifier {
    let shape: S
    let choice: Bool
    @Environment(\.accessibilityReduceTransparency) private var solid

    private var material: Glass {
        if choice {
            return .regular.tint((tint?.glass ?? DS.bg).mix(with: DS.bg, by: DS.PlayerPanel.neutralMix)
                .opacity(solid ? 1 : DS.PlayerPanel.artWash))
        }
        return tint.map { .regular.tint($0.glass.opacity(PlayerSheetTint.alpha)) } ?? .regular
    }
    @Environment(\.playerSheetTint) private var tint

    func body(content: Content) -> some View {
        content
            .environment(\.inPlayerSheet, true)
            .environment(\.choiceSheet, choice)
            .glassEffect(material, in: shape)
            // `-demo-sheet-white`: una escena blanca detrás del vidrio, para medir el peor caso (revisión final, punto 4).
            .background(Demo.sheetOnWhite ? DS.text : .clear, in: shape)
    }
}

/// CL-C: los dos colores de una hoja del reproductor: el del vidrio y el turquesa de lo elegido (`PlayerSheetTint.colors`).
struct PlayerSheetColors: Equatable {
    let glass: Color
    let selected: Color
}

/// CL-C: lo elegido en una hoja del reproductor, un relleno suave en U1 y más profundo en el resto de la
/// hoja (la palomita la pone el renglón). Fuera de una hoja del reproductor (Ajustes, el control remoto) no pinta nada.
struct PlayerSheetSelected: ViewModifier {
    let on: Bool
    @Environment(\.playerSheetTint) private var tint
    @Environment(\.inPlayerSheet) private var inSheet

    @Environment(\.choiceSheet) private var choice
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        let fill = choice ? DS.text.mix(with: DS.brandMoon, by: DS.PlayerPanel.moonMix).opacity(DS.PlayerPanel.selectionLight) : (tint?.selected ?? Self.plain).opacity(PlayerSheetTint.selectedAlpha)
        content.background {
            RoundedRectangle(cornerRadius: DS.PlayerPanel.rowRadius, style: .continuous)
                .fill(fill)
                .opacity(on && inSheet ? 1 : 0)
                .animation(DS.Motion.fast(reduceMotion), value: on)
        }
    }

    private static let plain = DS.Palette.color(hex: PlayerSheetTint.plainSelected) ?? .clear
}

/// CL-C: saca el color del arte de lo que ves (`ArtTint`, con caché) y lo pone en el entorno para las hojas de adentro.
struct PlayerSheetTintFromArt: ViewModifier {
    let art: String?
    @State private var tint = ArtTint()

    func body(content: Content) -> some View {
        content
            .task(id: art) { await tint.load(art) }
            .environment(\.playerSheetTint, Demo.sheetHue.map { ArtColors.sheetColors(hue: $0) } ?? tint.colors?.sheet)
    }
}

extension View {
    /// El reproductor: tiñe sus hojas del color de este arte (un arte gris deja el vidrio de siempre).
    func playerSheetTint(art: String?) -> some View { modifier(PlayerSheetTintFromArt(art: art)) }
    /// El vidrio de una hoja del reproductor, teñido del color de lo que ves (CL-C).
    func playerSheetGlass<S: Shape>(in shape: S, choice: Bool = false) -> some View { modifier(PlayerSheetGlass(shape: shape, choice: choice)) }
    /// Lo elegido en una hoja del reproductor (CL-C y U1).
    func playerSheetSelected(_ on: Bool) -> some View { modifier(PlayerSheetSelected(on: on)) }
}

extension EnvironmentValues {
    /// CL-C: el color de lo que ves para las hojas del reproductor (`ArtColors.sheet`); nil: el vidrio de siempre.
    @Entry var playerSheetTint: PlayerSheetColors? = nil
    /// Dentro de una hoja del reproductor (lo pone `playerSheetGlass`): ahí lo elegido lleva su relleno turquesa.
    @Entry var inPlayerSheet = false
    @Entry var choiceSheet = false
}

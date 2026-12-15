import SwiftUI
import OrbitalCore

/// CL-C (Fer, 14 dic 2026: «un poco más de color, de diferentes colores… con tu sensibilidad artística»): las hojas que salen
/// sobre el video («Audio y subtítulos», su página «Versión», «Episodios», el «⋯» con la velocidad y las preguntas) se tiñen
/// del color de lo que ves, y lo elegido va en turquesa: un relleno hondo y la palomita. El color se saca del arte
/// (`ArtTint` → `ArtColors.sheet`, la cuenta de `PlayerSheetTint`, que cuida el AA del texto) y lo pone el reproductor una
/// vez en el entorno (`playerSheetTint(art:)`); un arte gris deja el vidrio de siempre. El color tiñe el vidrio mismo
/// (`.regular.tint`), nunca un relleno debajo: así llega hasta la orilla (la regla del vidrio teñido). Es pieza del sistema:
/// la pausa de los juegos la usará igual.
struct PlayerSheetGlass<S: Shape>: ViewModifier {
    let shape: S
    @Environment(\.playerSheetTint) private var tint

    func body(content: Content) -> some View {
        content
            .environment(\.inPlayerSheet, true)
            .glassEffect(tint.map { .regular.tint($0.glass.opacity(PlayerSheetTint.alpha)) } ?? .regular, in: shape)
            // `-demo-sheet-white`: una escena blanca detrás del vidrio, para medir el peor caso (revisión final, punto 4).
            .background(Demo.sheetOnWhite ? DS.text : .clear, in: shape)
    }
}

/// CL-C: los dos colores de una hoja del reproductor: el del vidrio y el turquesa de lo elegido (`PlayerSheetTint.colors`).
struct PlayerSheetColors: Equatable {
    let glass: Color
    let selected: Color
}

/// CL-C: lo elegido en una hoja del reproductor, un relleno turquesa hondo detrás del renglón que siempre se distingue de la
/// hoja (la palomita la pone el renglón). Fuera de una hoja del reproductor (Ajustes, el control remoto) no pinta nada.
struct PlayerSheetSelected: ViewModifier {
    let on: Bool
    @Environment(\.playerSheetTint) private var tint
    @Environment(\.inPlayerSheet) private var inSheet

    func body(content: Content) -> some View {
        content.background(on && inSheet ? (tint?.selected ?? Self.plain).opacity(PlayerSheetTint.selectedAlpha) : .clear,
                           in: RoundedRectangle(cornerRadius: DS.PlayerPanel.rowRadius, style: .continuous))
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
    func playerSheetGlass<S: Shape>(in shape: S) -> some View { modifier(PlayerSheetGlass(shape: shape)) }
    /// Lo elegido en una hoja del reproductor: relleno turquesa hondo (CL-C).
    func playerSheetSelected(_ on: Bool) -> some View { modifier(PlayerSheetSelected(on: on)) }
}

extension EnvironmentValues {
    /// CL-C: el color de lo que ves para las hojas del reproductor (`ArtColors.sheet`); nil: el vidrio de siempre.
    @Entry var playerSheetTint: PlayerSheetColors? = nil
    /// Dentro de una hoja del reproductor (lo pone `playerSheetGlass`): ahí lo elegido lleva su relleno turquesa.
    @Entry var inPlayerSheet = false
}

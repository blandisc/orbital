import SwiftUI

/// A2 de la TV (7 dic 2026): el medidor de texto cortado. Con `-ds-medir-cortes` (solo Debug, como toda bandera de `Demo`)
/// cada texto con receta (`Text.recipe`) compara el alto que pediría a su ancho real, sin tope de renglones ni achique, contra
/// el alto que le dieron: si pide más, se cortó («…» o un renglón de menos). Lo que se achica (`minimumScaleFactor`) se
/// mide con su achique. Los cortes se publican como JSON en el valor de accesibilidad de `ds-cortes` (un elemento invisible
/// sobre la ventana) para `TextoCortadoUITests`. Con `-ds-autoprueba-cortes` se pintan tres cortes conocidos y uno que cabe.
/// Con `-ds-sin-texto` las recetas pintan su texto transparente (y sin sombra): A1 mide el arte que queda debajo.
enum DSCutMeter {
    static let isOn = Demo.has("-ds-medir-cortes") || Demo.has("-ds-autoprueba-cortes")
    static let selfTest = Demo.has("-ds-autoprueba-cortes")
    static let hideText = Demo.has("-ds-sin-texto")
    /// B1: `-ds-galeria-glifos` pinta cada glifo solo, en su celda, para medir dónde cae su tinta (`TeclasCentradasUITests`).
    static let glyphGallery = Demo.has("-ds-galeria-glifos")
}

extension EnvironmentValues {
    /// Un texto cortado a propósito (`dsClamp`): el medidor no lo cuenta.
    @Entry var dsClamped = false
}

@MainActor @Observable final class DSCutStore {
    static let shared = DSCutStore()
    /// Cada corte: su cuadro en la ventana y cuánto le faltó (pt), por un identificador de la vista.
    private(set) var cuts: [String: (frame: CGRect, missing: CGFloat)] = [:]

    func report(_ id: String, frame: CGRect, missing: CGFloat?) {
        if let missing { cuts[id] = (frame, missing) } else if cuts[id] != nil { cuts[id] = nil }
    }

    var json: String {
        let rows = cuts.values.sorted { ($0.frame.minY, $0.frame.minX) < ($1.frame.minY, $1.frame.minX) }.map { c in
            String(format: #"{"x":%.1f,"y":%.1f,"w":%.1f,"h":%.1f,"falta":%.1f}"#, c.frame.minX, c.frame.minY, c.frame.width, c.frame.height, c.missing)
        }
        return "[" + rows.joined(separator: ",") + "]"
    }
}

/// Lo que agrega `Text.recipe` con el medidor prendido: una copia invisible del texto, a su mismo ancho, que dice cuánto alto pide.
struct DSCutMeasure: ViewModifier {
    let text: Text
    @Environment(\.minimumScaleFactor) private var scale
    @Environment(\.dsClamped) private var clamped
    /// Sin medidor no se crea nada (es la receta de todo texto): el identificador se pide al aparecer.
    @State private var id = ""

    func body(content: Content) -> some View {
        if DSCutMeter.isOn, !clamped {
            content.background {
                GeometryReader { real in
                    text.lineLimit(nil).environment(\.minimumScaleFactor, 1).fixedSize(horizontal: false, vertical: true)
                        .frame(width: real.size.width / max(scale, 0.01), alignment: .leading)   // con achique, cabe en lo que se achica
                        .hidden()
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { ideal in
                            let missing = ideal * scale - real.size.height
                            let key = id.isEmpty ? UUID().uuidString : id; if id.isEmpty { id = key }
                            DSCutStore.shared.report(key, frame: real.frame(in: .global), missing: missing > 1 && real.size.width > 4 ? missing : nil)
                        }
                }
                .hidden()
            }
            .onDisappear { DSCutStore.shared.report(id, frame: .zero, missing: nil) }
        } else {
            content
        }
    }
}

/// El elemento invisible con los cortes, y la autoprueba (`-ds-autoprueba-cortes`).
struct DSCutProbe: View {
    var body: some View {
        if DSCutMeter.isOn {
            ZStack(alignment: .top) {
                Color.clear
                    .accessibilityElement()
                    .accessibilityIdentifier("ds-cortes")
                    .accessibilityValue(Text(verbatim: DSCutStore.shared.json))
                if DSCutMeter.selfTest {
                    VStack(alignment: .leading, spacing: DS.Space.s2) {
                        Text(verbatim: "Corte uno: un renglón demasiado largo para su ancho").recipe(.body).lineLimit(1).frame(width: DS.Space.s4 * 8, alignment: .leading)
                        Text(verbatim: "Corte dos: tres renglones que no caben en dos de ninguna manera posible").recipe(.body).lineLimit(2).frame(width: DS.Space.s4 * 9, alignment: .leading)
                        Text(verbatim: "Corte tres: alto fijo y chico").recipe(.body).frame(width: DS.Space.s4 * 6, height: DS.Space.s4, alignment: .leading)
                        Text(verbatim: "Cabe").recipe(.body).lineLimit(1)
                    }
                    .padding(DS.Space.s4)
                    .background(DS.bg)
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier("ds-cortes-autoprueba")
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
            .allowsHitTesting(false)
        } else if DSCutMeter.glyphGallery {
            DSGlyphGallery()
        }
    }
}

/// B1: los glifos con placa o círculo, cada uno en una celda con su identificador (`glyph-<nombre>`). La prueba mide la tinta
/// de adentro (el número, el ícono) contra su placa: al centro ±0,5 pt.
struct DSGlyphGallery: View {
    private static let cell: CGFloat = 96

    var body: some View {
        let items: [(String, AnyView)] = [
            ("count", AnyView(DSCountBadge(count: 3).offset(x: -DS.Space.s1, y: DS.Space.s2))),
            ("count-2", AnyView(DSCountBadge(count: 12).offset(x: -DS.Space.s1, y: DS.Space.s2))),
            ("rank-1", AnyView(DSRankBadge(rank: 1))),
            ("rank-10", AnyView(DSRankBadge(rank: 10))),
            ("player-circle", AnyView(PlayerCircleGlyph(symbol: "xmark"))),
            ("list-filter", AnyView(ListFilterGlyph(active: false).font(DS.TextRecipe.section.font).foregroundStyle(DS.text))),
            ("mosaic-door", AnyView(MosaicDoorBadge(count: 96, action: {}).fixedSize())),
        ]
        ScrollView {
            VStack(spacing: DS.Space.s4) {
                ForEach(items, id: \.0) { name, glyph in
                    glyph.accessibilityElement(children: .ignore).accessibilityIdentifier("glyph-\(name)")
                        .frame(minWidth: Self.cell, minHeight: Self.cell)
                }
            }
            .padding(DS.Space.s4)
        }
        .background(DS.bg)
    }
}

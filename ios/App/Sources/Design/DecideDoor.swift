import SwiftUI
import OrbitalModels
import OrbitalCore


/// «Decide por mí»: la única puerta (DE2, Fernando, 13 nov 2026). Tres pósters en abanico (en Inicio, el dado), «Para cuando
/// no sabes qué ver» y las dos maneras de adentro, «Elige entre tres · Desliza y guarda». Antes eran dos puertas: el dado de la barra
/// y la tarjeta «¿Qué vemos hoy?».
struct DecideDoor: View {
    /// Sin pósters (Inicio, o sin red): el dado.
    var posters: [String] = []
    /// Sin red y sin pósters: lo dice en vez de prometer opciones.
    var offline = false
    var id = "paraTi-decide"
    /// Más carteles para la tira de la derecha (solo en la Mac, `DS.ParaTiB.stripCount`).
    var more: [String] = []
    /// Su margen a los lados: 0 cuando va como tarjeta dentro de una fila o del panel del tablero (C6).
    var inset: CGFloat?
    let onOpen: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize
    /// El ancho de la tarjeta (sin su aire) y lo que mide su texto en un renglón, con y sin el dado junto al nombre: así
    /// se elige cómo se acomoda con la letra que tengas (se mide, no se adivina: el nombre mide ~240 pt con su letra).
    @State private var width: CGFloat = 0
    @State private var need = Need()
    struct Need: Equatable { var withDice: CGFloat = 0; var plain: CGFloat = 0 }

    /// El dado y el nombre de la puerta, en un renglón.
    private func doorName(dice: Bool) -> some View {
        HStack(spacing: DS.Space.s2) {
            if dice { Image(systemName: DS.Symbol.decide).foregroundStyle(DS.brandMoon).accessibilityHidden(true) }
            Text("Decide por mí").recipe(.title)
        }
        .font(DS.TextRecipe.title.font)
    }

    var body: some View {
        Button(action: onOpen) {
            if split { splitRow } else { fitted }
        }
        .buttonStyle(.plain)
        .onGeometryChange(for: CGFloat.self) { $0.size.width - DS.Space.s4 * 2 } action: { width = $0 }
        .background { if !split && !typeSize.isAccessibilitySize { measure } }
        .padding(.horizontal, inset ?? DS.Space.gutter)
        .accessibilityIdentifier(id)
    }

    /// El Duo abierto (`DS.Fold.splits`): el abanico y el nombre llenan la mitad izquierda hasta el aire del pliegue y la tira
    /// empieza después (en Inicio dejaba vacía la mitad derecha; en Explorar la tira caía donde tocara). Fernando, 30 nov 2026.
    private var split: Bool { DS.Fold.splits && !more.isEmpty && !typeSize.isAccessibilitySize }

    private var splitRow: some View {
        HStack(spacing: 0) {
            HStack(spacing: DS.Space.s4) { fan(DS.ParaTiB.doorPoster); name(wraps: false, dice: true) }
                .frame(width: DS.Fold.half - DS.Space.s4, alignment: .leading)
            Color.clear.frame(width: DS.Fold.seam)   // FD1-B: el texto esquiva el pliegue; la tira (arte) lo cruza
            HStack(spacing: DS.Space.s4) { DecideStrip(posters: more, from: .leading); chevron }   // la tira arranca en la columna de la derecha
        }
        .doorCard()
    }

    /// Regla de las puertas (15 dic 2026, el SE decía «Decide po…» y «Desliza y g…»): el texto va con la letra de su receta,
    /// entero y sin achicarse. Lo que se acomoda es la tarjeta, según lo que mide el texto (`measure`): junto al abanico de
    /// siempre; si no cabe, junto a un abanico más chico (`doorPosterCompact`, el 17 Pro); si tampoco, sin el dado junto al
    /// nombre (el SE); y si ni así (letra grande), el abanico arriba y el texto debajo, a todo lo ancho, donde puede bajar de
    /// renglón. Se cuenta con el ancho, sin `ViewThatFits` (medir tres tarjetas con pósters en cada pasada). Con
    /// letra de accesibilidad, de una vez arriba y abajo (al lado ensanchaba toda la página de Explorar: ChaosRegressionUITests).
    @ViewBuilder private var fitted: some View {
        let stacked = AnyLayout(VStackLayout(alignment: .leading, spacing: DS.Space.s4))
        let beside = AnyLayout(HStackLayout(spacing: DS.Space.s4))
        if typeSize.isAccessibilitySize {
            row(stacked, poster: DS.ParaTiB.doorPoster, wraps: true, dice: true)
        } else if width == 0 || need.withDice == 0 || room(DS.ParaTiB.doorPoster) >= need.withDice {
            row(beside, poster: DS.ParaTiB.doorPoster, wraps: false, dice: true)
        } else if room(DS.ParaTiB.doorPosterCompact) >= need.withDice {
            row(beside, poster: DS.ParaTiB.doorPosterCompact, wraps: false, dice: true)   // el 17 Pro
        } else if room(DS.ParaTiB.doorPosterCompact) >= need.plain {
            row(beside, poster: DS.ParaTiB.doorPosterCompact, wraps: false, dice: false)   // el SE: el abanico ya dice qué es
        } else {
            row(stacked, poster: DS.ParaTiB.doorPoster, wraps: true, dice: true)
        }
    }

    /// Lo que mide el texto en un renglón, con y sin el dado (invisible, detrás de la tarjeta).
    private var measure: some View {
        VStack(alignment: .leading, spacing: 0) {
            name(wraps: false, dice: true).fixedSize()
                .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { need.withDice = $0 }
            name(wraps: false, dice: false).fixedSize()
                .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { need.plain = $0 }
        }
        .hidden()
        .accessibilityHidden(true)
        .allowsHitTesting(false)
        .environment(\.dsClamped, true)   // el medidor de cortes no cuenta esta copia
    }

    /// Cuánto le queda al texto junto a un abanico de ese tamaño (sin pósters, el dado mide un toque). Con la tira de la Mac,
    /// también el aire hacia la tira y hacia la flecha, y la flecha (~16). Cada aire de la fila cuenta: el 15 dic 2026 la cuenta
    /// olvidaba el de un `Spacer` tras el texto y en el 17 Pro salía «Decide por…» con 16 pt de menos.
    private func room(_ poster: CGFloat) -> CGFloat {
        let fan = posters.isEmpty ? DS.Size.touchTarget : poster + DS.ParaTiB.doorShift * CGFloat(DS.ParaTiB.matchFan - 1)
        let strip = more.isEmpty ? 0 : DS.Space.s4 * 3
        return width - fan - DS.Space.s4 - strip
    }

    private func row(_ layout: AnyLayout, poster: CGFloat, wraps: Bool, dice: Bool) -> some View {
        layout {
            fan(poster)
            name(wraps: wraps, dice: dice)
            // Sin `Spacer` tras el texto: la fila le pondría 16 de aire que `room` no cuenta (la tarjeta ya alinea a la izquierda).
            if !more.isEmpty, !wraps {
                DecideStrip(posters: more)
                chevron
            }
        }
        .doorCard()
    }

    private var chevron: some View {
        Image(systemName: "chevron.right").font(DS.TextRecipe.section.font).foregroundStyle(DS.textMuted).accessibilityHidden(true)
    }

    @ViewBuilder private func fan(_ poster: CGFloat) -> some View {
                if posters.isEmpty {
                    Image(systemName: DS.Symbol.decide).font(DS.TextRecipe.title.font).foregroundStyle(DS.accent)
                        .frame(width: DS.Size.touchTarget, height: DS.Size.touchTarget)
                } else {
                    PosterFan(posters: posters, width: poster, shift: DS.ParaTiB.doorShift)
                }
    }

    /// El porqué, el nombre y sus dos maneras, cada uno con la letra de su receta y entero: un renglón cada uno junto al
    /// abanico (`wraps` en falso) o, debajo del abanico, los renglones que hagan falta. `dice`: el dado junto al nombre (en
    /// el SE no cabe con el abanico: el abanico ya dice qué es).
    private func name(wraps: Bool, dice: Bool) -> some View {
                let lines: Int? = wraps ? nil : 1
                return VStack(alignment: .leading, spacing: DS.Space.s1) {
                    Eyebrow(text: Text("Para cuando no sabes qué ver"), reason: true, lines: lines)
                    // El dado una sola vez: junto al nombre si hay pósters; si no, ya es el ícono de la izquierda.
                    // Más grande y con su color (Fernando, 17 nov 2026: «Decide por mí, hazlo más vistoso en ambos, un poquito
                    // más grande»): el nombre en tamaño de título y el dado en turquesa. DM-A (18 nov 2026): en un renglón.
                    if posters.isEmpty { Text("Decide por mí").recipe(.title).lineLimit(lines) }
                    else { doorName(dice: dice).lineLimit(lines) }
                    if offline && posters.isEmpty {
                        Text("Sin conexión por ahora.").recipe(.secondary, color: DS.textMuted).lineLimit(lines)
                    } else {
                        // Las dos maneras de adentro, una por renglón (en uno, «Elige entre tres · Desliza y guarda», no cabía
                        // junto al abanico ni en el 17 Pro sin achicarse). La tarjeta no crece: el abanico es más alto.
                        Text("Elige entre tres").recipe(.secondary, color: DS.textMuted).lineLimit(lines)
                        Text("Desliza y guarda").recipe(.secondary, color: DS.textMuted).lineLimit(lines)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                .layoutPriority(1)
    }
}

private extension View {
    /// La tarjeta de la puerta: su aire y su brillo de acento desde el abanico.
    func doorCard() -> some View {
        self
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(DS.Space.s4)   // DM-A: 16, el mismo aire que el margen de la pantalla (antes 20: le quitaba ancho al nombre)
            .background {
                // Un brillo del color de acento desde el abanico, como el color de «La temporada»: la puerta se ve como puerta.
                Color.clear.dsCard(.card)
                    .overlay(LinearGradient(colors: [DS.accent.opacity(DS.ParaTiB.doorGlow), .clear], startPoint: .leading, endPoint: .trailing)
                        .clipShape(RoundedRectangle(cornerRadius: DS.Radius.xl, style: .continuous)))
            }
            .contentShape(Rectangle())
    }
}

/// La tira de carteles de la puerta de «Decide por mí» en la Mac: de lo que sale en la hoja, cada vez más claros hacia el
/// texto (los de la derecha, nítidos).
/// Muestra solo los que caben (los más nítidos, los de la derecha): en el iPad la tira de ocho aplastaba el título a una letra
/// por renglón (17 nov 2026). El texto de al lado lleva `layoutPriority(1)` y la tira toma lo que sobra.
/// Cuántos caben se cuenta con el ancho libre (cada cartel mide lo mismo), no se prueba: antes un `ViewThatFits` armaba hasta
/// ocho tiras de pósters cada vez que se dibujaba Explorar (revisión de velocidad de la Mac, 22 nov 2026).
struct DecideStrip: View {
    let posters: [String]
    /// De qué lado se acomodan: a la derecha (junto a la flecha); en el Duo abierto, desde la orilla de la mitad derecha, para
    /// alinear con las columnas de «Seguir viendo» y Canales.
    var from: HorizontalAlignment = .trailing
    @State private var width: CGFloat = 0

    var body: some View {
        let step = DS.ParaTiB.stripPoster + DS.Space.s2
        let fits = max(0, min(posters.count, Int(((width + DS.Space.s2) / step).rounded(.down))))
        Color.clear
            .frame(maxWidth: .infinity)
            .frame(height: (DS.ParaTiB.stripPoster / DS.Poster.aspect).rounded(.up))   // el alto de un cartel: no estira la fila
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
            .overlay(alignment: Alignment(horizontal: from, vertical: .center)) { if fits > 0 { row(Array(posters.suffix(fits))) } }
            .accessibilityHidden(true)
    }

    private func row(_ shown: [String]) -> some View {
        HStack(spacing: DS.Space.s2) {
            ForEach(Array(shown.enumerated()), id: \.offset) { i, url in
                PosterView(url: url, title: "", decorative: true)
                    .frame(width: DS.ParaTiB.stripPoster)
                    .opacity(DS.ParaTiB.stripFadeFrom + (1 - DS.ParaTiB.stripFadeFrom) * Double(i + 1) / Double(shown.count))
            }
        }
        .fixedSize()
    }
}

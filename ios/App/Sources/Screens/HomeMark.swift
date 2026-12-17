import SwiftUI

/// Arriba de Inicio: el logotipo de la app como en la TV y la computadora (el planeta, «orbital» y su luna), en lugar del
/// saludo. Al abrir, el anillo se dibuja y la luna cae en su lugar.
struct AppMark: View {
    /// Opcional a propósito: va en la barra de arriba (ver `ToolbarEnvironmentTests`).
    @Environment(AppEnvironment.self) private var env: AppEnvironment?
    /// EH1: un poco más chico (con su planeta) para que quepan «Todo ▾» y la cápsula en el mismo renglón.
    var small = false
    /// Solo el logo de Inicio dice dónde está (ahí termina la entrada de la app). Una segunda copia que también lo dijera (la barra
    /// de la Mac en Explorar) se peleaba con la de Inicio y la app se trababa redibujando (16 nov 2026).
    var reportsFrame = true
    /// Solo el planeta, sin la palabra: junto a la hora del Duo cerrado, cuando una actividad en vivo (lo que reproduce la TV)
    /// ocupa el renglón. Antes iOS quitaba el logo entero (Fer, 13 dic 2026: «se oculta el nombre de la aplicación… que
    /// solamente aparezca el logo o algo, pero que no desaparezca completamente»).
    var markOnly = false

    var body: some View {
        let compact = WindowMetrics.column.width < DS.Size.compactWidth   // el encabezado va en la columna (sin el panel del control)
        let ui = env?.ui
        // La Mac en una ventana angosta: solo el planeta (con la palabra, el logo, «Buscar», las pestañas y tu foto no cabían y
        // la barra se salía por los dos lados; 17 nov 2026).
        let markOnly = self.markOnly || ThisDevice.isMac && WindowMetrics.column.width < DS.Mac.markOnlyBelow
        // Sin repetir la entrada: si la de la app ya se vio, el anillo y la luna llegan puestos (EN-A, 14 dic 2026; antes su
        // luna caía escondida y a medio camino justo cuando el logotipo se volvía visible).
        OrbitalWordmark(size: ThisDevice.isMac ? DS.Size.headerWordmark * DS.Mac.markScale : compact || small ? DS.Size.headerWordmarkCompact : DS.Size.headerWordmark,
                        animated: ui?.brandEntered != true, showsMark: !compact || markOnly, showsWord: !markOnly)   // la Mac: el logo de la barra crece con la letra (17 nov 2026)
            .foregroundStyle(DS.text).fixedSize()
            // La entrada de la app termina justo aquí, también sin el planeta (iPhone angosto) o solo con él: dice qué partes lleva.
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: {
                guard reportsFrame, let ui else { return }
                let parts: LogoParts = markOnly ? .mark : compact ? .word : .full
                if ui.homeLogoParts != parts { ui.homeLogoParts = parts }
                ui.homeLogoFrame = $0
            }
            .onDisappear { if reportsFrame { ui?.homeLogoFrame = nil } }
            .opacity(ui?.splashing == true ? 0 : 1)
    }
}

/// El logo de un estudio al frente de su tarjeta, sobre una cápsula clara (muchos logos son oscuros); sin logo, su nombre.
struct StudioEmblem: View {
    let name: String
    var logo: String?

    var body: some View {
        Group {
            if let url = logo.flatMap(URL.init(string:)) {
                RemoteImage(url: url, maxPoints: DS.Collections.studioLogoWidth) { phase in
                    switch phase {
                    // El logo en blanco (como la TV: brightness(0) invert(1)), sin cápsula.
                    case .success(let image): image.resizable().scaledToFit().brightness(-1).colorInvert()
                    default: nameText.padding(.horizontal, DS.Space.s2).padding(.vertical, DS.Space.s2).background(DS.paper, in: Capsule())   // ds-exception: va sobre el arte de la tarjeta del estudio (cápsula clara fija, letra oscura)
                    }
                }
                .frame(width: DS.Collections.studioLogoWidth, height: DS.Collections.studioLogoHeight)
            } else {
                // Sin logo, el nombre en cápsula.
                nameText.padding(.horizontal, DS.Space.s2).padding(.vertical, DS.Space.s2).background(DS.paper, in: Capsule())   // ds-exception: va sobre el arte de la tarjeta del estudio
            }
        }
        .shadow(DS.Elevation.high.drop(0))
        .padding(.horizontal, DS.Space.s2)
        .accessibilityHidden(true)
    }

    private var nameText: some View {
        Text(verbatim: name).recipe(.cardTitle, color: DS.backdropDeep).lineLimit(1).minimumScaleFactor(DS.Size.statScale)
    }
}

/// El emblema de una temporada o un género al pie de su tarjeta: su ícono blanco (Grok Imagine, en `Assets.xcassets/Collections`)
/// y su nombre debajo, con el mismo trato que el logo de un estudio. Al abrir la lista, solo el ícono en grande con el halo de su color.
struct CollectionIconEmblem: View {
    let slug: String
    let name: String
    var size: CGFloat = DS.Collections.iconEmblem
    var glow: Color?

    var body: some View {
        VStack(spacing: DS.Space.s1) {
            // A color (estilo de Grok Imagine): se leen en claro y en oscuro.
            Image("Discovery/" + slug).resizable().scaledToFit().saturation(DS.ExploreCover.artSaturation)
                .frame(width: size, height: size)
                // Un resplandor del color del fondo detrás: se lee aunque caiga sobre los pósters.
                .background { Circle().fill(DS.bg).opacity(DS.Collections.iconBackdrop).blur(radius: DS.Collections.glow).scaleEffect(DS.Collections.iconBackdropScale) }
                .glow(glow ?? .clear, .strong)
            if glow == nil { Self.name(Text(verbatim: name)) }
        }
        .shadow(DS.Elevation.high.drop(0))
        .padding(.horizontal, DS.Space.s2)
        .accessibilityHidden(true)
    }

    /// El nombre al pie del emblema, dentro de la tarjeta: el mismo en temporadas, géneros y premios (EX-4, 15 dic 2026).
    static func name(_ text: Text) -> some View {
        text.recipe(.badge, color: DS.text).lineLimit(1).minimumScaleFactor(DS.Size.statScale)
    }
}

/// Una tira de tarjetas (Plataformas, Premios, Estudios, Por año) desde la orilla izquierda: las que van saliendo por los
/// lados se encogen y oscurecen un poco.
struct CenteredCarousel<Item, ID: Hashable, Card: View>: View {
    let items: [Item]
    let id: KeyPath<Item, ID>
    let cardWidth: CGFloat
    /// Lo que va arriba de cada tarjeta sin encogerse con ella (la línea de tiempo de «Próximas temporadas»: si se encogía, el
    /// punto y la línea de las de los lados quedaban más abajo y adentro que los de la primera).
    var header: ((Item) -> AnyView)? = nil
    @ViewBuilder var card: (Item) -> Card

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            LazyHStack(alignment: .top, spacing: DS.Space.s2) {
                ForEach(items, id: id) { item in
                    VStack(alignment: .leading, spacing: DS.Space.s2) {
                        header?(item)
                        card(item)
                            .scrollTransition(.interactive, axis: .horizontal) { content, phase in
                                content.scaleEffect(1 - abs(phase.value) * DS.Collections.sideShrink)
                                    .brightness(-abs(phase.value) * DS.Collections.sideFade)   // más oscuras, como en el carrusel de Inicio
                            }
                    }
                }
            }
            .scrollTargetLayout()
        }
        // Desde la orilla izquierda, como el resto de las tiras (sin espacio muerto antes de la primera).
        .contentMargins(.horizontal, DS.Space.gutter, for: .scrollContent)
        .scrollTargetBehavior(.viewAligned)
        .rowEdge(.bleeds)
        .pagingArrows()   // C4: ‹ › con el puntero
        .edgeBump()
    }
}

extension View {
    /// El peso de una tarjeta de colección: una sombra de su color solo bajo la tarjeta (Plataformas, Estudios, Premios).
    /// Antes iba junto con el reflejo; los reflejos se quitaron de toda la app (Fernando, 2 nov 2026).
    func cardWeight(_ tint: Color?) -> some View {
        shadow(DS.Elevation.floating.color((tint ?? .clear).opacity(DS.Collections.weightTint)))
    }
}

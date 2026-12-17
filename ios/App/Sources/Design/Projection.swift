import SwiftUI
import OrbitalCore

// Piezas de Proyección (el sistema visual del iPhone; ver docs/ios-interfaz.md y el canvas de diseño).
// Todas se arman con tokens (`DS.*`) y recetas de texto (`DS.TextRecipe`); las pantallas solo las componen.

extension Text {
    /// Aplica una receta de texto con su color por omisión.
    func recipe(_ recipe: DS.TextRecipe, color: Color? = nil) -> some View {
        // Con `-ds-sin-texto` (A1) el texto queda transparente; con `-ds-medir-cortes` (A2), medido (`DSCutMeter`).
        font(recipe.font).foregroundStyle(DSCutMeter.hideText ? Color.clear : color ?? recipe.defaultColor)
            .modifier(DSCutMeasure(text: font(recipe.font)))
    }
}

extension View {
    /// Un texto de un renglón que se corta a propósito, sin achicarse (un nombre de archivo, una ruta): el motivo queda escrito
    /// junto al corte y `DesignRulesTests.testOneLineTextsShrinkOrSayWhyTheyCut` lo acepta. No cambia nada de lo que se ve.
    /// Con el medidor de cortes (`-ds-medir-cortes`), ese texto no cuenta como cortado.
    func dsClamp(_ reason: String) -> some View { environment(\.dsClamped, true) }
}

extension DS.TextRecipe {
    var defaultColor: Color {
        switch self {
        case .display, .title, .section, .sectionQuiet, .cardTitle, .body, .stat: DS.text
        case .secondary, .footnote, .caption, .eyebrow, .data, .label, .labelLarge, .badge, .groupLabel: DS.textMuted
        }
    }
}

/// Una línea de datos con números tabulares (como `tabular-nums` en la TV): «T2 · E5 · quedan 20 min · termina a las 23:21».
/// Si no cabe completa, quita partes del final antes de cortar un número.
struct DataLine: View {
    let parts: [String]
    var color: Color?
    /// La calificación de Trakt (0 a 10) con su marca, después de `traktAfter` partes («Película · 2024 · ⦿ 81 % · Drama»),
    /// como la TV. Si no cabe todo, se van primero las partes del final; la calificación se queda.
    var trakt: Double?
    var traktAfter = 2

    var body: some View {
        let shown = parts.filter { !$0.isEmpty }
        ViewThatFits(in: .horizontal) {
            ForEach(Array((1...max(1, shown.count)).reversed()), id: \.self) { count in
                line(Array(shown.prefix(count)))
            }
        }
        .id(shown)   // con otras partes, uno nuevo (DesignRulesTests+Sheets: la Mac tronaba al cambiar cuántas opciones hay)
    }

    @ViewBuilder private func line(_ parts: [String]) -> some View {
        if let trakt, trakt > 0 {
            let cut = min(traktAfter, parts.count)
            HStack(spacing: DS.Space.s1) {
                if cut > 0 { text(parts.prefix(cut).joined(separator: " · ") + " ·") }
                RatingMark(service: .trakt)
                text("\(TraktRatings.percent(trakt))\u{00A0}%" + (parts.count > cut ? " · " + parts.dropFirst(cut).joined(separator: " · ") : ""))
                    .accessibilityLabel(Text("Trakt \(TraktRatings.percent(trakt)) %"))
            }
            .fixedSize()
        } else {
            text(parts.joined(separator: " · "))
        }
    }

    private func text(_ string: String) -> some View {
        Text.withFlagImages(string).recipe(.data, color: color).lineLimit(1)
    }
}

/// El rótulo pequeño sobre un título («Seguir viendo», «N.º 2 en Netflix esta semana»). Con `accent`, en el color de acento.
struct Eyebrow: View {
    let text: Text
    var accent = false
    /// Sobre el arte: más claro que el secundario de siempre.
    var onArt = false
    /// Es el porqué del título (la portada de Inicio): en el turquesa de los porqués, como el de cada sección.
    var reason = false
    /// Un renglón; nil: los que haga falta (una puerta con el texto debajo del arte, `DecideDoor`).
    var lines: Int? = 1

    var body: some View {
        text.recipe(.eyebrow, color: reason ? DS.eyebrow : accent ? DS.accent : onArt ? DS.onArtSecondary : nil).lineLimit(lines)
            .shadow(DS.Elevation.low.color(onArt ? DS.scrim : .clear))   // sobre la parte clara del arte, como el logo
    }
}



/// Una pieza ancha 16:9 de un riel (lo que tenías a medias, episodios nuevos): el arte con su avance y, debajo, el nombre y
/// una línea de datos.
struct StillCard: View {
    let title: String
    let art: String?
    var data: [String] = []
    var progress: Double?
    /// `nil`: el ancho de su columna (la cuadrícula de «Todo lo que sigues»).
    var width: CGFloat? = DS.Poster.stillWidth
    /// Si `art` no carga (`PosterView.fallback`).
    var fallback: String? = nil

    var body: some View { bodyContent.pointerHover(.lift) }
    @ViewBuilder private var bodyContent: some View {
        VStack(alignment: .leading, spacing: DS.Space.s2) {
            // UX-1: el avance es una línea clara bajo el fotograma, no encima.
            VStack(alignment: .leading, spacing: DS.Space.s1) {
                PosterView(url: art, title: title, aspect: DS.Poster.stillAspect, fallback: fallback).accessibilityHidden(true)
                    .entradaEdge()
                if let progress { WatchedLine(fraction: progress) }
            }
            VStack(alignment: .leading, spacing: DS.Space.s1) {
                Text(title).recipe(.cardTitle).lineLimit(1)
                if !data.isEmpty { DataLine(parts: data) }
            }
        }
        .frame(width: width)
        .accessibilityElement(children: .combine)
    }
}

/// Los puntos de un carrusel: dónde estás (una gota alargada que brinca de punto a punto) y cuántas hay. Con `select`, cada
/// punto lleva a su página y, con puntero (Mac, iPad con trackpad), ‹ › a los lados pasan a la anterior o la siguiente (Fernando,
/// 22 nov 2026: «el selector de diferentes películas en la principal no funciona… los puntitos que vienen abajo»; en la Mac
/// no había cómo pasar de portada sin trackpad).
struct PageDots: View {
    let count: Int
    let index: Int
    var select: ((Int) -> Void)?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Los puntos que se ven: todos si son pocos; si no, `DS.Size.pageDotsMax` alrededor del activo.
    private var window: [Int] {
        let shown = min(count, DS.Size.pageDotsMax)
        let start = min(max(0, index - shown / 2), count - shown)
        return Array(start..<(start + shown))
    }

    var body: some View {
        if count > 1 {
            HStack(spacing: DS.Space.s1) {
                if let select, WindowMetrics.roomy {
                    DSIconButton(symbol: "chevron.left", label: "Ver el anterior", size: .small, steady: true) { select((index - 1 + count) % count) }
                        .accessibilityIdentifier("dots-back")
                }
                // El activo es una gota alargada (como el de la TV) que brinca de punto a punto con un resorte: se estira al
                // salir y se asienta al llegar.
                HStack(spacing: select == nil ? DS.Space.s2 : 0) {
                    // PU5-A (Fernando, 10 dic 2026): como mucho cinco puntos a la vista, una ventana que se recorre con el
                    // activo (como Fotos); nueve puntos eran ruido bajo el destacado.
                    ForEach(window, id: \.self) { i in
                        let dot = Capsule().fill(i == index ? DS.text : DS.fillStrong)
                            .frame(width: i == index ? DS.Size.pageDot * DS.Size.pageDotStretch : DS.Size.pageDot, height: DS.Size.pageDot)
                        if let select {
                            Button { select(i) } label: {
                                dot.padding(.horizontal, DS.Space.s1)
                                    .frame(minHeight: DS.Size.touchTarget).contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .pointerHover(.highlight)
                            .accessibilityLabel(Text("\(i + 1) de \(count)"))
                            .accessibilityAddTraits(i == index ? .isSelected : [])
                        } else { dot }
                    }
                }
                .animation(DS.Motion.spring(reduceMotion), value: index)
                if let select, WindowMetrics.roomy {
                    DSIconButton(symbol: "chevron.right", label: "Ver el siguiente", size: .small, steady: true) { select((index + 1) % count) }
                        .accessibilityIdentifier("dots-next")
                }
            }
            .accessibilityElement(children: select == nil ? .ignore : .contain)
            .accessibilityLabel(Text("\(index + 1) de \(count)"))
            .accessibilityIdentifier("page-dots")
            .accessibilityAdjustableAction { direction in
                guard let select else { return }
                switch direction {
                case .increment: select(min(count - 1, index + 1))
                case .decrement: select(max(0, index - 1))
                @unknown default: break
                }
            }
        }
    }
}

/// ▲ 2 · ▼ 1 · Nuevo (sin cambio, nada): cuánto se movió un título en su lista desde la foto anterior (el Top 10 real de la TV).
struct MovementBadge: View {
    let movement: Int?
    var isNew = false

    var body: some View {
        Group {
            if isNew { DSFreshMark(text: "Nuevo") }   // el punto turquesa y «Nuevo» en gris (2 nov 2026, D3)
            // Sin cambio: nada a la vista (un «=» suelto bajo el póster parecía un error); el renglón guarda su alto.
            else if let movement, movement == 0 { Text("Nuevo").recipe(.eyebrow).hidden().accessibilityHidden(true) }
            // «▲ 2» a la vista; con VoiceOver dice qué es (I13, revisión del 10 nov: el triángulo solo no se explicaba).
            else if let movement, movement > 0 {
                Label { Text(verbatim: "\(movement)") } icon: { Image(systemName: "arrowtriangle.up.fill") }.recipe(.data, color: DS.accent)
                    .accessibilityLabel(Text("Sube \(movement) esta semana"))
            } else if let movement {
                Label { Text(verbatim: "\(-movement)") } icon: { Image(systemName: "arrowtriangle.down.fill") }.recipe(.data)
                    .accessibilityLabel(Text("Baja \(-movement) esta semana"))
            }
        }
        .labelStyle(.titleAndIcon)
    }
}

extension Label where Title == Text, Icon == Image {
    func recipe(_ recipe: DS.TextRecipe, color: Color? = nil) -> some View {
        font(recipe.font).foregroundStyle(color ?? recipe.defaultColor)
    }
}

/// Lo que suena en tu Orbital, en el accesorio de la barra de pestañas (como el MiniPlayer de Música): el póster, el nombre,
/// «En la TV · T1 E5» y pausa / reanudar. Vive en toda la app mientras la TV reproduce algo.
struct TVAccessory: View {
    @Environment(\.titleName) var titleName
    let now: OrbitalRemote.NowPlaying
    var busy = false
    let toggle: () -> Void
    /// Abre el control remoto completo (también con VoiceOver: es un botón).
    let openRemote: () -> Void
    /// El año (o los años) de un título por su IMDb, para el segundo renglón: la TV no lo manda (lo busca la raíz).
    var yearOf: (@MainActor (_ kind: String, _ imdb: String) async -> String?)?
    @Environment(\.tabViewBottomAccessoryPlacement) private var placement
    /// El año (o los años de una serie, «2019–2023»), de Cinemeta: la TV no lo manda.
    @State private var year: String?

    /// Abajo del nombre: el año de una película, el capítulo y los años de una serie, o «En vivo».
    private var detail: Text {
        if now.live { return Text("En vivo") }
        let parts = [now.kind == "movie" || now.episodeLabel.isEmpty ? nil : now.episodeLabel, year].compactMap { $0 }
        return parts.isEmpty ? Text("En la TV") : Text(verbatim: parts.joined(separator: " · "))
    }

    /// El arte y el nombre (lo que se toca para abrir el control remoto). Del tamaño del de Música: el arte chico, el nombre
    /// en un renglón que se recorre si no cabe y, debajo, el año.
    private var info: some View {
        HStack(spacing: DS.Space.s2) {
            // El póster como póster (vertical, esquinas suaves); el logo de un canal en vivo, cuadrado. Nunca en círculo.
            // Completo, con su propia forma: el arte de la TV no siempre es vertical y antes se recortaba.
            PosterView(url: now.art, title: titleName(now.title, id: now.metaID, kind: now.kind), aspect: now.live ? 1 : DS.Poster.aspect, whole: true, fallback: now.artFallback)
                .frame(height: DS.Size.accessoryArt)
            VStack(alignment: .leading, spacing: 0) {
                MarqueeText(text: Text(verbatim: now.live ? (now.channel ?? now.title) : now.title), recipe: .labelLarge)
                if placement != .inline { detail.recipe(.footnote, color: now.live ? DS.live : DS.textMuted).lineLimit(1) }
            }
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .task(id: now.metaID) {
            year = nil
            guard !now.live, let id = now.metaID, id.hasPrefix("tt"), let yearOf else { return }
            year = await yearOf(now.kind == "movie" ? "movie" : "series", id)
        }
    }

    var body: some View {
        HStack(spacing: DS.Space.s2) {
            Button(action: openRemote) { info }.buttonStyle(.plain).accessibilityHint(Text("Control remoto")).accessibilityIdentifier("tv-dock-remote")
            Spacer(minLength: DS.Space.s2)
            if !now.live {
                Button(action: toggle) { Image(systemName: now.paused ? "play.fill" : "pause.fill") }
                    .buttonStyle(.plain).frame(width: DS.Size.touchTarget, height: DS.Size.touchTarget)
                    .disabled(busy)
                    .accessibilityLabel(now.paused ? Text("Seguir viendo") : Text("Pausa"))
            }
        }
        .padding(.horizontal, DS.Space.s2)
        .accessibilityElement(children: .contain)
    }
}

extension View {
    /// El accesorio de la barra de pestañas solo mientras hay algo que enseñar (`isEnabled` es de iOS 26.1; en 26.0 no se pone).
    @ViewBuilder func bottomAccessory<Content: View>(isEnabled: Bool, @ViewBuilder content: @escaping () -> Content) -> some View {
        // Es una barra fija: su alto no crece, así que su letra tampoco pasa del tope de las barras (con letra muy grande
        // «Elden Ring · Jugando en la consola» se salía y se encimaba sobre «Jugar»; 15 dic 2026).
        // Y dice cuánto ocupa (`tabAccessoryRoom`): lo que en reposo va arriba de las barras le aparta su alto (15 dic 2026).
        if #available(iOS 26.1, *) { environment(\.tabAccessoryRoom, isEnabled ? DS.Toast.accessoryRoom : 0).tabViewBottomAccessory(isEnabled: isEnabled) { content().dsChromeType() } } else { self }
    }
}

extension EnvironmentValues { @Entry var tabAccessoryRoom: CGFloat = 0 }   // lo que ocupa el accesorio de las pestañas (0 sin él)

// MARK: Póster → ficha con la transición de zoom nativa

/// El nombre de un póster en el zoom: el título y de cuál enlace sale. Un mismo título puede estar en varias filas (Top 10,
/// Mi lista, Sugerencias): con el título como único nombre, el zoom salía (y regresaba) a veces de otro póster.
struct TitleZoomID: Hashable { let route: TitleRoute; let slot: UUID }

private struct TitleZoomKey: EnvironmentKey { static let defaultValue: Namespace.ID? = nil }

extension EnvironmentValues {
    /// El espacio de la transición de zoom de la pantalla (lo pone `titleDestinations()`).
    var titleZoom: Namespace.ID? {
        get { self[TitleZoomKey.self] }
        set { self[TitleZoomKey.self] = newValue }
    }
    /// De cuál enlace es el póster de adentro (lo pone `TitleNavigationLink`).
    @Entry var titleZoomSlot: UUID? = nil
}

/// La receta de cada pantalla que abre fichas: la navegación a `TitleRoute` y el zoom desde el póster que se tocó.
private struct TitleDestinations: ViewModifier {
    @Namespace private var zoom

    func body(content: Content) -> some View {
        content
            .environment(\.titleZoom, zoom)
            // Desde un póster: el zoom sale de ese póster y regresa a él.
            .navigationDestination(for: TitleZoomID.self) { z in
                TitleView(route: z.route).navigationTransition(.zoom(sourceID: z, in: zoom))
            }
            // Sin póster (la portada, Siri, un aviso): la ficha entra como siempre.
            .navigationDestination(for: TitleRoute.self) { TitleView(route: $0) }
            .navigationDestination(for: TmdbRoute.self) { TmdbTitleView(title: $0.title) }   // recomendaciones, saga, filmografía
            .navigationDestination(for: PersonRoute.self) { PersonView(route: $0) }
    }
}

private struct TitleZoomSource: ViewModifier {
    #if MAC_DRIVE
    static var lite: Bool { MacDrive.litePoster }
    #else
    static let lite = false
    #endif
    let route: TitleRoute
    @Environment(\.titleZoom) private var zoom
    @Environment(\.titleZoomSlot) private var slot

    func body(content: Content) -> some View {
        if let zoom, let slot, !Self.lite {
            content
                // Con la esquina y la sombra del póster: el zoom crece desde la tarjeta y regresa a ella, no desde un
                // rectángulo de esquinas rectas.
                .matchedTransitionSource(id: TitleZoomID(route: route, slot: slot), in: zoom) { source in
                    source.clipShape(RoundedRectangle(cornerRadius: DS.Radius.md, style: .continuous))
                        .shadow(DS.Elevation.floating)
                }
        } else { content }
    }
}

extension View {
    /// Abre fichas desde esta pantalla, con zoom desde el póster.
    func titleDestinations() -> some View { modifier(TitleDestinations()) }
    /// Este póster es el origen del zoom al abrir su ficha.
    func titleZoomSource(_ route: TitleRoute) -> some View { modifier(TitleZoomSource(route: route)) }
}

/// La pieza enfocada del mosaico, contada bajo él (el mosaico solo enseña pósters del mismo tamaño): por qué te la sugiere
/// (en el acento), su nombre, sus datos en SF Mono y Ver / Más. Aparece y se va con el foco (en ambiente no hay).
struct MosaicCaption<More: View>: View {
    let reason: Text
    let title: String
    /// El logo del título (como en la pieza enfocada de la TV); si no carga, su nombre.
    var logo: String?
    let data: [String]
    /// Una serie abre su ficha («Ver la serie»).
    var isSeries = false
    /// Tocar el logo o los datos abre la ficha (serie o película).
    var open: (() -> Void)?
    let watch: () -> Void
    @Environment(\.colorScheme) private var scheme
    @ViewBuilder var more: More
    @State private var opened = 0

    var body: some View {
        HStack(alignment: .center, spacing: DS.Space.s2) {
            VStack(alignment: .leading, spacing: DS.Space.s1) {
                Eyebrow(text: reason, accent: true)
                // Los logos de metahub son claros: sobre el papel del modo claro, el nombre en texto.
                TitleLogo(url: scheme == .dark ? logo : nil, title: title).frame(maxHeight: DS.Size.captionLogo, alignment: .leading)
                if !data.isEmpty { DataLine(parts: data) }
            }
            // Un toque, no un arrastre: arrastrar desde el pie sigue moviendo el mosaico de atrás.
            .onTapGesture { opened += 1; open?() }
            .dsFeedback(.impact(flexibility: .soft), trigger: opened)
            .accessibilityAddTraits(open == nil ? [] : .isButton)
            .accessibilityHint(open == nil ? Text(verbatim: "") : Text("Abre la ficha"))
            .accessibilityIdentifier("mosaic-caption-open")
            Spacer(minLength: DS.Space.s2)
            DSMoreMenu {
                // La ficha también a la vista en «Más» (tocar el nombre la abre, pero no se adivinaba).
                if let open { Button("Ver la ficha", systemImage: "info.circle", action: open) }
                more
            }
            Button(action: watch) { Image(systemName: "play.fill") }   // como en toda la app (antes, una flecha en las series)
                .dsPrimaryButton(shape: .circle).dsControlSize(.large)   // el principal de la app (A3): claro y sólido, nunca del color del arte
                .accessibilityLabel(isSeries ? Text("Ver la serie") : Text("Ver"))
        }
        .accessibilityElement(children: .contain)
    }
}

/// Da a su contenido los colores del arte de una URL (`ArtPalette`, con caché): para que cada botón tome el color de su propio
/// título, no el del que está al frente.
struct WithArtColors<Content: View>: View {
    let url: String?
    @ViewBuilder let content: (ArtColors?) -> Content
    @State private var tint = ArtTint()

    var body: some View { content(tint.colors).task(id: url) { await tint.load(url) } }
}

/// Las acciones de un destacado (el botón principal y los secundarios): en un renglón; si no caben (letra grande, iPhone
/// chico), una debajo de la otra, sin cortar «Continuar» a media palabra.
struct HeroActions<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: DS.Space.s2) { content }
            VStack(alignment: .leading, spacing: DS.Space.s2) { content }
        }
        // Todas las pastillas de una portada miden lo mismo: «Jugar» o «Ver» (cápsula) y los de ícono (círculo) en grande. Antes
        // «Jugar» iba en normal junto a un círculo grande (Fernando, 2 dic 2026: «todas sus pastillas deben medir lo mismo»).
        .dsControlSize(.large)
        .macHeroButtons()
    }
}

extension View {
    /// La Mac: «Ver» y sus botones de la portada más grandes (17 nov 2026, Fernando: «los botones muy pequeños»). Iban con la
    /// letra de un botón normal sobre un arte de media ventana.
    @ViewBuilder func macHeroButtons() -> some View {
        if ThisDevice.isMac { font(DS.TextRecipe.section.font).dsControlSize(.large) } else { self }
    }
}

/// Una hoja tan alta como lo que trae (el control remoto de la TV, avisos cortos): mide su contenido y lo usa de alto, en
/// vez de media pantalla con un hueco abajo. Si el contenido cambia de alto, la hoja lo sigue.
/// Un botón invisible con Esc (`cancelAction`) que cierra la presentación de su hoja. Ver `escapeCloses()`.
private struct EscapeCloses: ViewModifier {
    @Environment(\.dismiss) private var dismiss

    func body(content: Content) -> some View {
        content.background {
            Button("Cerrar") { dismiss() }.keyboardShortcut(.cancelAction)
                .opacity(0).accessibilityHidden(true).allowsHitTesting(false)   // ds-exception: atajo Esc sin botón visible (como ⌘A al elegir)
        }
    }
}

private struct FittedSheet: ViewModifier {
    @State private var height: CGFloat = DS.Size.touchTarget * 6

    func body(content: Content) -> some View {
        // Con tope (`DS.Sheet.maxHeight`): en el Duo cerrado una hoja alta («Guardar en…» con muchas listas) llegaba a la
        // hora. Si no cabe, se desliza (antes lo de abajo quedaba fuera, sin poder llegar).
        ScrollView {
            content
                .fixedSize(horizontal: false, vertical: true)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
        }
        .scrollBounceBehavior(.basedOnSize)   // cabe: no rebota. Sin `scrollDisabled`: bajaría a los carruseles de adentro
        .presentationDetents([.height(min(height, DS.Sheet.maxHeight))])
        .presentationDragIndicator(.visible)
        .fittedFormSizing(idealHeight: height)   // el `ScrollView` solo diría «casi nada» en el iPad y la Mac
        .escapeCloses()
    }
}

extension View {
    /// En ventanas anchas (iPad, Mac) iOS no usa las alturas de la hoja (`presentationDetents`): la muestra como tarjeta
    /// centrada. Con esto la tarjeta mide lo que trae, como la hoja del iPhone. En el iPhone no cambia nada.
    /// `idealHeight`: el alto medido de una hoja cuya raíz se desplaza (lista, `NavigationStack`), que sola diría «casi nada».
    func fittedFormSizing(idealHeight: CGFloat? = nil) -> some View {
        modifier(FittedFormSizing(idealHeight: idealHeight))
    }
    /// Receta: hoja a la medida de su lista, que se desplaza si no cabe (ver `FittedScrollSheet`). Va sobre el `ScrollView`.
    func fittedScrollSheet() -> some View { modifier(FittedScrollSheet()) }
    /// Receta: hoja a la medida de su contenido (ver `FittedSheet`).
    func fittedSheet() -> some View { modifier(FittedSheet()) }
    /// Receta: el aire de una hoja con encabezado propio (sin barra de navegación): `DS.Space.sheetTop` arriba, para que el
    /// título no se pegue al asa, y el margen de siempre a los lados y abajo. `sides: false` si su contenido llega a las
    /// orillas (un carrusel) y pone su propio margen. DesignTests lo exige en toda hoja sin barra.
    /// `bottom: false` si la hoja mide justo lo que trae (`fittedSheet`): el margen de abajo del iPhone ya separa lo último.
    func dsSheetContent(sides: Bool = true, bottom: Bool = true, top: CGFloat = DS.Space.sheetTop) -> some View {
        modifier(SheetContent(sides: sides, bottom: bottom, top: top))
    }
    /// Receta: Esc cierra la hoja (iPad con teclado y Mac). iPadOS no lo hace solo en las hojas de SwiftUI: sin esto, quien usa
    /// teclado se quedaba atrapado en «Guardar en…» o «Versión» (10 nov 2026). Ya va dentro de `dsSheetContent`,
    /// `fittedSheet` y `fittedScrollSheet`; en el iPhone sin teclado no hace nada.
    func escapeCloses() -> some View { modifier(EscapeCloses()) }
}

extension View {
    /// Receta: el subtítulo de la barra solo cuando dice algo («3 cambios por subir», el espacio de Descargas). Sin él, el
    /// título se queda grande y todas las pestañas arrancan igual (con subtítulo iOS lo encoge).
    @ViewBuilder func subtitle(_ text: Text?) -> some View {
        if let text { navigationSubtitle(text) } else { self }
    }
}

/// Cómo responde una pieza tocable al puntero (mouse o trackpad en el iPad y la Mac). En el iPhone no hay puntero: no hace nada.
enum PointerHover {
    /// Tarjetas y pósters: se elevan un poco, como en tvOS.
    case lift
    /// Teclas, renglones y chips: se iluminan.
    case highlight
}

extension View {
    /// Receta: la respuesta al puntero de las piezas del catálogo (`PosterCard`, `RemoteKey`…), con su esquina redondeada.
    /// `radius`: la esquina de la pieza (un póster recorta a `md`); por omisión, la de siempre de cada tipo.
    @ViewBuilder func pointerHover(_ kind: PointerHover, radius: CGFloat? = nil) -> some View {
        switch kind {
        // Sin `focusable` aquí: hacía tronar la app en iOS 26.3 al dibujar los pósters (29 oct) y en el simulador no movía
        // el foco del teclado de todos modos.
        case .lift: contentShape(.hoverEffect, .rect(cornerRadius: radius ?? DS.Radius.lg, style: .continuous)).hoverEffect(.lift)
        case .highlight: contentShape(.hoverEffect, .rect(cornerRadius: radius ?? DS.Radius.md, style: .continuous)).hoverEffect(.highlight)
        }
    }
}

extension EnvironmentValues {
    /// El ancho de lectura de las listas (`readableListWidth`): el de la ficha, salvo donde una pantalla pide otro.
    @Entry var readableWidth: CGFloat = DS.TitleAction.readableWidth
}

/// Listas y formularios a un ancho de lectura en ventanas anchas (iPad, Mac): el contenido al centro, el fondo y la barra
/// de desplazamiento a todo lo ancho. Solo actúa cuando la pantalla mide más que el ancho de lectura de la ficha
/// (`DS.TitleAction.readableWidth`): en el iPhone nunca se activa y quedan los márgenes de siempre.
private struct ReadableListWidth: ViewModifier {
    /// El ancho visible y lo que tapa la barra lateral del iPad (en horizontal se dibuja encima: cuenta como área segura).
    @State private var visible: CGFloat = 0
    @State private var sidebar: CGFloat = 0
    /// El ancho de lectura de aquí (AJ-A: la página de Ajustes de la Mac llena lo que deja la barra lateral).
    @Environment(\.readableWidth) private var width

    func body(content: Content) -> some View {
        let margin = (visible - width) / 2
        Group {
            // El margen de la izquierda no se suma al de la barra lateral (queda el mayor): se le agrega a mano para que
            // la lista quede al centro de lo visible y no cargada a un lado.
            if margin > 0 {
                content.contentMargins(.leading, sidebar + margin, for: .scrollContent)
                    .contentMargins(.trailing, margin, for: .scrollContent)
            } else if width != DS.TitleAction.readableWidth {
                // Una página que pide más ancho (Ajustes en la Mac, AJ-A): sus orillas a mano; si no, el formulario de iOS
                // se queda en su propio ancho de lectura y la página se veía como una columna angosta.
                content.contentMargins(.horizontal, DS.Space.gutter, for: .scrollContent)
            } else { content }
        }
        .onGeometryChange(for: CGSize.self) { CGSize(width: $0.size.width, height: $0.safeAreaInsets.leading) } action: {
            visible = $0.width; sidebar = $0.height
        }
    }
}

extension View {
    /// Receta: lista o formulario a un ancho de lectura en ventana ancha (ver `ReadableListWidth`).
    func readableListWidth() -> some View { modifier(ReadableListWidth()) }
}

/// Un texto en unos renglones con «más» para leerlo completo, que solo sale si de verdad se corta: mide el texto completo
/// (invisible) contra el que se ve. Antes la ficha decidía por número de letras y salía «más» bajo sinopsis cortas que ya se
/// leían enteras; al picarlo no salía nada nuevo (Fernando, 17 nov 2026: «que sea inteligente»). Regla: ningún «más» por
/// conteo de letras; todo texto plegable usa esta pieza.
struct FoldingText: View {
    let text: String
    let lines: Int
    var recipe: DS.TextRecipe = .secondary
    var color: Color = DS.text
    var tint: Color = DS.accent
    var alignment: HorizontalAlignment = .leading
    var identifier = "fold-more"
    var animatesLayout = true
    var trailingDisclosure = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var open = false
    @State private var full: CGFloat = 0
    @State private var shown: CGFloat = 0

    /// Medio punto de holgura: el redondeo del texto no cuenta como corte.
    private var cut: Bool { full > shown + 1 }

    var body: some View {
        VStack(alignment: alignment, spacing: DS.Space.s1) {
            Text(verbatim: text).recipe(recipe, color: color).lineLimit(open ? nil : lines)
                .dsClamp("se pliega a propósito; «más» la abre")
                .multilineTextAlignment(alignment == .center ? .center : .leading)
                .background(alignment: .topLeading) {
                    Text(verbatim: text).recipe(recipe).fixedSize(horizontal: false, vertical: true).hidden()
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { full = $0 }
                }
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { if !open { shown = $0 } }
            if cut || open {
                Button(open ? "menos" : "más") {
                    if animatesLayout {
                        withAnimation(DS.Motion.base(reduceMotion)) { open.toggle() }
                    } else {
                        var transaction = Transaction(animation: nil)
                        transaction.disablesAnimations = true
                        withTransaction(transaction) { open.toggle() }
                    }
                }
                    .font(DS.TextRecipe.label.font).foregroundStyle(tint).buttonStyle(.plain)
                    .accessibilityIdentifier(identifier)
                    .frame(maxWidth: trailingDisclosure ? .infinity : nil, alignment: .trailing)
            }
        }
        .onChange(of: text) { open = false }
    }
}

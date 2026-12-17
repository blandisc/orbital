import SwiftUI
import OrbitalCore

/// Una colección (Explorar: Estudios, Temporadas, Géneros, Premios): la tarjeta en abanico con su emblema al frente y su nombre
/// al pie, dentro de la tarjeta. Nada debajo (EX-4, Fer, 15 dic 2026: Premios lo llevaba debajo y las demás adentro).
struct CollectionCard<Emblem: View>: View {
    let title: Text
    /// Lo que es («Mejor película», «Lo más visto»): solo para VoiceOver.
    let detail: Text
    let name: String
    let posters: [String?]
    let tint: Color
    @ViewBuilder var emblem: Emblem

    var body: some View { bodyContent.pointerHover(.lift) }
    @ViewBuilder private var bodyContent: some View {
        FanCard(name: name, posters: posters, tint: tint) { emblem }.cardWeight(tint)
            .frame(width: DS.PlatformFan.width, alignment: .leading)
            // VoiceOver dice el nombre y la categoría («Óscar, Mejor película»), no el id interno del premio («palm»).
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text("\(title)\(Text(verbatim: ", "))\(detail)"))
    }
}

/// La estatuilla de un premio, recortada, con el halo de su color (el emblema de su colección).
struct AwardEmblem: View {
    let id: String
    var height: CGFloat = DS.Collections.emblem
    var body: some View {
        Image("Awards/" + id).resizable().scaledToFit()
            .frame(height: height)
            .glow(DS.Collections.tint(id), .strong)
            .accessibilityHidden(true)
    }
}

/// Un premio en Colecciones: su estatuilla al frente, sobre sus tres ganadores más recientes, y su nombre al pie, dentro de la
/// tarjeta como en Plataformas, Estudios, Géneros y Temporadas (EX-4, Fer, 15 dic 2026: antes iba debajo, con su categoría).
struct AwardCard: View {
    let award: AwardCollection

    var body: some View { bodyContent.pointerHover(.lift) }
    @ViewBuilder private var bodyContent: some View {
        CollectionCard(title: AwardNames.title(award.id), detail: AwardNames.category(award.id), name: award.id,
                       posters: award.suggestions.prefix(3).map { Optional($0.poster) }, tint: DS.Collections.tint(award.id)) {
            VStack(spacing: DS.Space.s1) {
                AwardEmblem(id: award.id)
                CollectionIconEmblem.name(AwardNames.title(award.id))
            }
        }
    }
}

/// Cómo se llama cada premio y qué categoría es la colección.
enum AwardNames {
    static func title(_ id: String) -> Text {
        switch id {
        case "oscar": Text("Óscar"); case "emmy": Text("Emmy"); case "globe": Text("Globos de Oro"); case "palm": Text("Cannes")
        case "bafta": Text(verbatim: "BAFTA"); case "ariel": Text("Ariel"); default: Text(verbatim: id)
        }
    }

    static func category(_ id: String) -> Text {
        switch id {
        case "emmy": Text("Mejor serie de drama"); case "globe": Text("Mejor película dramática"); case "palm": Text("Palma de Oro")
        case "ariel": Text("Cine mexicano"); default: Text("Mejor película")
        }
    }
}

/// El arranque de una parte grande de Para ti, como en una revista (Fernando, 30 oct 2026, opción S2): un rótulo chico en
/// mayúsculas con su línea fina hasta la orilla («GÉNEROS ———») y debajo un título que dice algo («Del terror a la
/// comedia»). Sin colores ni íconos: el aire y la línea separan. Pone su propio margen a los lados.
/// X1 (Fernando, 13 nov 2026: el selector de Explorar «está ahí como volando»): el control de la sección (`accessory`, el
/// selector de tipo de «Lo que se ve hoy») va en el renglón del rótulo, a la derecha y centrado con él, al final de su línea
/// fina (EX-A, 19 nov 2026). Si no cabe (SE, letra grande), baja entero a su propio renglón bajo el rótulo con su línea; nunca cortado.
struct DSChapterHead<Accessory: View>: View {
    let label: Text
    /// El ícono de la sección (el mismo del índice de arriba), en el azul de Orbital, a la izquierda del rótulo.
    var symbol: String? = nil
    /// Sin título, solo el rótulo con su línea (Fernando, 31 oct 2026: en Para ti basta el rótulo).
    var title: Text? = nil
    let accessory: Accessory

    init(label: Text, symbol: String? = nil, title: Text? = nil, @ViewBuilder accessory: () -> Accessory) {
        self.label = label; self.symbol = symbol; self.title = title; self.accessory = accessory()
    }

    /// EC-A (Fernando, 3 dic 2026: «vamos con tus recomendaciones»): un solo encabezado en Inicio y Explorar. El capítulo se
    /// escribe como cualquier fila (receta `section`), sin mayúsculas chicas ni línea hasta la orilla: cada sección se lee igual.
    /// `line: false` y `ViewThatFits` se quedan: el control va a la derecha del título y, si no cabe, baja entero.
    private var heading: some View {
        label.recipe(.title).lineLimit(2).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
    }

    /// Con mucho ancho (el Duo abierto, el iPad, la Mac), el control va junto a su título y no en la otra orilla: allá quedaba
    /// lejos, del otro lado de las pestañas que flotan abajo, y no se leía como suyo (15 dic 2026, «Lo que se ve hoy»).
    static var besideTitle: Bool { WindowMetrics.column.width >= WindowMetrics.largeSide }

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Space.s2) {
            if Accessory.self == EmptyView.self {
                heading
            } else {
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .center, spacing: Self.besideTitle ? DS.Space.s4 : DS.Space.s2) {
                        heading.fixedSize().accessibilityElement(children: .combine)
                        // El control con su alto de verdad y al centro del título: el mismo aire arriba y abajo. Antes se asomaba 9
                        // sobre el aire de arriba (y los reponía solo abajo) y casi tocaba el póster de encima (Fer, 15 dic 2026).
                        if !Self.besideTitle { Spacer(minLength: DS.Space.s2) }
                        accessory
                        if Self.besideTitle { Spacer(minLength: 0) }
                    }
                    VStack(alignment: .leading, spacing: DS.Layout.titleToContent) {
                        heading.accessibilityElement(children: .combine)
                        accessory
                    }
                }
            }
            if let title { title.recipe(.title).lineLimit(2).accessibilityAddTraits(.isHeader) }
        }
        // Solo el rótulo (y su título) se leen juntos; un control al lado se toca por su cuenta. Antes del margen: el cuadro
        // que lee RitmoUITests empieza donde empieza el rótulo (B7), no en la orilla.
        .accessibilityElement(children: Accessory.self == EmptyView.self ? .combine : .contain)
        .accessibilityIdentifier("row-head")
        .padding(.horizontal, DS.Space.gutter)
    }
}

extension DSChapterHead where Accessory == EmptyView {
    init(label: Text, symbol: String? = nil, title: Text? = nil) {
        self.init(label: label, symbol: symbol, title: title) { EmptyView() }
    }
}

/// El rótulo de una sección: el ícono azul (si lo hay), el nombre en mayúsculas chicas y una línea fina hasta la orilla.
/// Lo usan `DSChapterHead` (con su margen) y `DSSectionHead(level: .section)` (con lo de la derecha).
struct DSChapterLabel: View {
    let label: Text
    var symbol: String?
    /// La línea fina hasta la orilla; sin ella cuando un control de la sección ocupa su lugar (X1).
    var line = true

    var body: some View {
        HStack(spacing: DS.Space.s2) {
            // El ícono en el gris del rótulo (2 nov 2026): el color lo ponen los pósters de abajo.
            if let symbol { Image(systemName: symbol).font(DS.TextRecipe.label.font).foregroundStyle(DS.textMuted).accessibilityHidden(true) }
            // Sin `fixedSize`: con letra de accesibilidad el rótulo en mayúsculas era más ancho que la pantalla y ensanchaba toda
            // la página (Explorar). Gana el lugar a la línea y, si no cabe, baja a un segundo renglón.
            DSGroupLabel(title: label).lineLimit(2).fixedSize(horizontal: false, vertical: true).layoutPriority(1)
            if line { Rectangle().fill(DS.hairline).frame(height: DS.Size.hairline) }
        }
    }
}

/// De dónde viene una lista: su sello junto al título (Trakt, uno de tus complementos, Rotten Tomatoes o tu Orbital).
enum ListSource: Hashable {
    case trakt, addon, critics, orbital
    /// Cómo dice la consola que una lista viene de Rotten Tomatoes (vía MDBList).
    static let criticsOrigin = "Rotten Tomatoes"
    /// El nombre del servicio tal cual; «Complemento», en el idioma de la app.
    var name: Text {
        switch self {
        case .trakt: Text(verbatim: "Trakt"); case .addon: Text("Complemento"); case .critics: Text(verbatim: "Rotten Tomatoes"); case .orbital: Text(verbatim: "Orbital")  // edición: solo con complementos (instantStreams), que la versión Orbital no trae
        }
    }
    /// Rotten Tomatoes y Trakt se dicen con su ícono, no con su nombre: caben junto a cualquier título (Fernando, 30 oct
    /// 2026: el cuadro rojo «TRAKT» se leía como un botón).
    var icon: String? {
        switch self { case .critics: "rating-rotten-tomatoes"; case .trakt: "rating-trakt"; default: nil }
    }
    var isIcon: Bool { icon != nil }
    var color: Color {
        switch self {
        case .trakt: DS.RatingBrand.trakt; case .addon: DS.Collections.addon; case .critics: DS.Collections.critics; case .orbital: DS.Collections.orbital
        }
    }
}

/// El sello de origen: el nombre del servicio en mayúsculas sobre su color. Rotten Tomatoes y Trakt, con su ícono (como los
/// logos de calificación).
struct SourceBadge: View {
    let source: ListSource
    var body: some View {
        if let icon = source.icon {
            // El jitomate o el círculo de Trakt, a la altura de las mayúsculas del título (`DS.Size.markSmall`, como la marca de Orbital).
            Image(icon).resizable().scaledToFit().frame(height: DS.Size.markSmall)
                .accessibilityLabel(Text("De \(source.name)"))
        } else { label }
    }

    private var label: some View {
        source.name
            .font(DS.TextRecipe.badge.font)   // negrita, en letra normal (2 nov 2026)
            .foregroundStyle(DS.paper)
            .padding(.horizontal, DS.Space.s1 + DS.Size.hairline).padding(.vertical, DS.Size.hairline)
            .lineLimit(1).fixedSize()   // un sello no se parte en dos renglones («COMPLE / MENTO»)
            .background(source.color, in: RoundedRectangle(cornerRadius: DS.Radius.tag, style: .continuous))
            .accessibilityLabel(Text("De \(source.name)"))
    }
}

/// Un título de lo que viste, para elegir «Porque vi…».
struct BecauseSeed: Identifiable, Equatable {
    let id: String
    let title: String
    let poster: String?
    /// Qué es y de qué año: «Serie · 2005».
    var detail: String = ""
    /// «movie» o «series»: tocar la carta abre su ficha.
    var kind: String = "series"
    var route: TitleRoute { TitleRoute(kind: kind, metaID: id, title: title, poster: poster) }
}

/// Las relacionadas del título de arriba: ya están, vienen en camino (el mazo ya cambió) o Trakt no tiene ninguna.
enum BecauseRelated: Equatable { case ready, loading, none }

/// «Porque viste X, te recomendamos»: el mazo de cartas de lo último que viste (la de arriba es el título elegido; se
/// avienta a un lado o con ‹ › para pasar al siguiente; tocarla abre su ficha) y abajo lo que Trakt relaciona con él. Sin
/// elegir, cambia solo cada día.
struct BecauseCard<Related: View>: View {
    @Environment(\.titleName) var titleName
    let seeds: [BecauseSeed]
    let selected: String
    var state: BecauseRelated = .ready
    var choose: (String) -> Void = { _ in }
    /// La versión de Inicio: de fondo, el póster del título de arriba desenfocado (la tarjeta toma su color) y todo encima
    /// como en la sala oscura. Sin ella, la superficie de siempre (Para ti).
    var artBackdrop = false
    /// «No recomendar por esta» (mantener el dedo sobre el mazo): el título de arriba ya no sirve de base. Sin ella, sin menú.
    var stopSeeding: ((String) -> Void)? = nil
    @ViewBuilder var related: Related
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var relatedFocus: String?

    private var index: Int { seeds.firstIndex { $0.id == selected } ?? 0 }
    private var current: BecauseSeed? { seeds.indices.contains(index) ? seeds[index] : seeds.first }

    var body: some View { bodyContent.pointerHover(.lift) }
    @ViewBuilder private var bodyContent: some View {
        // En ventana ancha el mazo a la izquierda y las relacionadas a su lado, hasta la orilla, como los renglones de arriba;
        // apiladas, en el ultrawide quedaba una tarjeta enorme con el mazo solo y las flechas al otro lado (Fernando, 17 nov 2026).
        let side = WindowMetrics.column.width >= DS.Collections.becauseSideFrom
        let layout = side ? AnyLayout(HStackLayout(alignment: .center, spacing: DS.Space.s6))
                          : AnyLayout(VStackLayout(alignment: .leading, spacing: DS.Space.s2))
        layout {
            deckHeader.frame(width: side ? DS.Collections.becauseHeaderWidth : nil)
            // Siempre del mismo alto: mientras llegan, unos pósters vacíos en su lugar (la tarjeta no brinca ni parece trabada).
            Group {
                switch state {
                case .ready:
                    ScrollView(.horizontal, showsIndicators: false) {
                        LazyHStack(spacing: DS.Space.s2) { related }
                            .environment(\.posterCaptions, false)
                            .scrollTargetLayout()
                    }
                    .scrollPosition(id: $relatedFocus, anchor: .leading)
                    .pagingArrows()   // C4: ‹ › con el puntero
                    .rowEdge(.inCard)   // dentro de la tarjeta: los pósters no se salen a los lados (Mac, 22 nov 2026)
                case .loading:
                    HStack(spacing: DS.Space.s2) {
                        ForEach(0..<DS.Collections.relatedPlaceholders, id: \.self) { _ in
                            RoundedRectangle(cornerRadius: DS.Radius.md, style: .continuous).fill(DS.fill)
                                .frame(width: DS.Collections.relatedPoster, height: DS.Collections.relatedPoster / DS.Poster.aspect)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .clipped()
                    .accessibilityElement().accessibilityLabel(Text("Buscando recomendaciones"))
                case .none:
                    Text("Trakt aún no relaciona nada con este título. Prueba con otro.").recipe(.footnote)
                        .frame(maxWidth: .infinity, minHeight: DS.Collections.relatedPoster / DS.Poster.aspect, alignment: .leading)
                }
            }
            .id(selected)   // otro título: las relacionadas entran desde el principio
            .transition(.opacity)
        }
        .padding(DS.Space.s2)
        .modifier(BecauseBackdrop(poster: artBackdrop ? current?.poster : nil))
        .animation(DS.Motion.snap(reduceMotion), value: selected)
        .dsFeedback(.selection, trigger: selected)
    }

    // MARK: mazo
    private var deckHeader: some View {
        HStack(alignment: .center, spacing: DS.Space.s4) {
            // Tocar la carta abre la ficha de ese título; solo aventarla o las flechas pasan a otro (Fernando, 1 dic 2026: tocar
            // «Porque viste Mike Tyson Mysteries» saltaba al siguiente).
            TitleNavigationLink(route: current?.route ?? TitleRoute(kind: "series", metaID: selected, title: "", poster: nil), identifier: "because-deck") {
                BecauseDeck(seeds: seeds, index: index) { step in
                    guard !seeds.isEmpty else { return }
                    choose(seeds[(index + step + seeds.count) % seeds.count].id)
                }
            }
            .buttonStyle(.plain)
            .disabled(current == nil)
            // VoiceOver: el nombre de la carta, tocar dos veces la abre y deslizar arriba o abajo cambia de título.
            .accessibilityLabel(Text(verbatim: current.map { titleName($0.title, id: $0.id) } ?? ""))
            .accessibilityHint(Text("Toca dos veces para abrirla. Desliza hacia arriba o abajo para cambiar el título"))
            .accessibilityAdjustableAction { direction in
                guard !seeds.isEmpty else { return }
                choose(seeds[(index + (direction == .increment ? 1 : -1) + seeds.count) % seeds.count].id)
            }
            .contextMenu {
                if let stopSeeding, let current {
                    Button(role: .destructive) { stopSeeding(current.id) } label: {
                        Label("No recomendar por esta", systemImage: "hand.thumbsdown")
                    }
                }
            }
            // La columna mide siempre lo del mazo (el nombre tiene su lugar de dos renglones): antes un nombre largo la estiraba y
            // la tarjeta, con todo lo de abajo, cambiaba de alto al pasar de un título a otro.
            VStack(alignment: .leading, spacing: DS.Space.s1) {
                // Arriba, en qué carta vas y las flechas: lejos del botón de Inicio de la barra, que tapaba las de abajo
                // (Fernando, 2 nov 2026, C4).
                if seeds.count > 1 {
                    HStack(spacing: DS.Space.s2) {
                        Text("\(index + 1) de \(seeds.count)").recipe(.data, color: DS.textMuted).lineLimit(1)
                        Spacer(minLength: 0)
                        DSIconButton(symbol: "chevron.left", label: "Anterior", size: .regular, steady: true) { choose(seeds[(index - 1 + seeds.count) % seeds.count].id) }
                        DSIconButton(symbol: "chevron.right", label: "Siguiente", size: .regular, steady: true) { choose(seeds[(index + 1) % seeds.count].id) }
                    }
                    .padding(.bottom, DS.Space.s2)
                }
                Text("Porque viste").recipe(.footnote, color: DS.textMuted).lineLimit(1)
                Text(verbatim: current.map { titleName($0.title, id: $0.id) } ?? "").recipe(.title)
                    .lineLimit(2, reservesSpace: true).minimumScaleFactor(DS.Collections.becauseTitleScale).allowsTightening(true)
                    .contentTransition(.opacity)
                // Qué es y de qué año.
                Text(verbatim: current?.detail ?? "").recipe(.footnote).lineLimit(1)
                    .contentTransition(.opacity)
            }
            .frame(minHeight: DS.Collections.deckHeight, alignment: .topLeading)
            Spacer(minLength: 0)
        }
    }
}

/// El fondo de `BecauseCard`: la superficie de siempre o, en Inicio, el póster del título de arriba desenfocado con un velo
/// (y lo de encima como en la sala oscura, que se lee sobre cualquier arte).
private struct BecauseBackdrop: ViewModifier {
    let poster: String?

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: DS.Radius.xl, style: .continuous)
        if let poster {
            content.onArt()
                .background {
                    ZStack {
                        DS.scrimStrong
                        PosterView(url: poster, title: "", aspect: nil, bleed: true)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .scaleEffect(DS.Collections.becauseArtScale)   // sin orillas claras por el desenfoque
                            .blur(radius: DS.Collections.becauseBlur)
                            .opacity(DS.Collections.becauseArtOpacity)
                            .id(poster)
                            .transition(.opacity)
                        // Un velo parejo (arriba van «Porque viste · 3 de 8» y el nombre) y más firme abajo, donde van los pósters.
                        ArtVeil(kind: .full)
                    }
                    .clipShape(shape)
                    // El arte va agrandado (sin orillas claras por el desenfoque) y `clipShape` solo recorta el dibujo: sin esto
                    // se subía encima de la fila de arriba y se comía sus toques («Sugerencias para ti» no se deslizaba).
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                }
        } else {
            content.dsCard(.card)
        }
    }
}

/// El mazo de «Porque viste»: la carta de arriba es el título elegido y debajo se asoman los siguientes. Arrastrarla a un
/// lado la avienta y queda la siguiente; el toque es de quien la contiene (`BecauseCard` abre la ficha).
struct BecauseDeck: View {
    @Environment(\.titleName) var titleName
    let seeds: [BecauseSeed]
    let index: Int
    let step: (Int) -> Void
    @State private var drag: CGFloat = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let count = min(DS.Collections.deckDepth, seeds.count)
        let shown = (0..<count).map { seeds[(index + $0) % max(1, seeds.count)] }
        ZStack {
            ForEach(Array(shown.enumerated()).reversed(), id: \.element.id) { depth, seed in
                let top = depth == 0
                PosterView(url: seed.poster, title: titleName(seed.title, id: seed.id))
                    .frame(width: DS.Collections.deckPoster)
                    .shadow(DS.Elevation.medium)
                    .scaleEffect(1 - CGFloat(depth) * DS.Collections.deckShrink)
                    .rotationEffect(.degrees(Double(depth) * DS.Collections.deckTurn + (top ? Double(drag) / Double(DS.Collections.deckThrow) * DS.Collections.deckTurn * 2 : 0)))
                    .offset(x: CGFloat(depth) * DS.Collections.deckShift + (top ? drag : 0), y: CGFloat(depth) * DS.Collections.deckShift)
                    .transition(.asymmetric(insertion: .opacity, removal: .opacity))
            }
        }
        .frame(width: DS.Collections.deckPoster + DS.Collections.deckShift * CGFloat(DS.Collections.deckDepth), alignment: .topLeading)
        .contentShape(Rectangle())
        .gesture(DragGesture(minimumDistance: DS.Space.s2)
            .onChanged { drag = $0.translation.width }
            .onEnded { value in
                // Se avienta si pasó el umbral o si el dedo iba rápido (como en una pila de cartas real).
                let thrown = abs(value.translation.width) > DS.Collections.deckThrow || abs(value.predictedEndTranslation.width) > DS.Collections.deckThrow * 3
                if thrown { fly(value.translation.width < 0 ? -1 : 1) }
                else { withAnimation(DS.Motion.snap(reduceMotion)) { drag = 0 } }
            })
        .accessibilityElement()
        .accessibilityLabel(Text(verbatim: seeds.indices.contains(index) ? seeds[index].title : ""))
    }

    /// La carta de arriba sale volando hacia ese lado y las de abajo suben (−1: a la izquierda, pasa a la siguiente).
    private func fly(_ direction: CGFloat) {
        guard !reduceMotion else { step(direction < 0 ? 1 : -1); return }
        withAnimation(DS.Motion.base(reduceMotion)) { drag = direction * DS.Collections.deckFlyDistance }
        Task { @MainActor in
            _ = await Task.nap(for: .seconds(DS.Collections.deckFly))   // lo que dura `DS.Motion.base`
            withAnimation(DS.Motion.snap(reduceMotion)) {
                drag = 0
                step(direction < 0 ? 1 : -1)
            }
        }
    }
}

/// Un año en «Por año»: cuatro pósters de ese año en mosaico y el número grande encima.
struct YearCard: View {
    let year: Int
    let posters: [String]

    var body: some View { bodyContent.pointerHover(.lift) }
    @ViewBuilder private var bodyContent: some View {
        ZStack(alignment: .bottomLeading) {
            let half = DS.Collections.yearWidth / 2
            LazyVGrid(columns: [GridItem(.fixed(half), spacing: 0), GridItem(.fixed(half), spacing: 0)], spacing: 0) {
                ForEach(0..<4, id: \.self) { i in
                    PosterView(url: i < posters.count ? posters[i] : nil, title: String(year), aspect: nil, bleed: true, maxPoints: DS.Image.card).accessibilityHidden(true)
                        .frame(width: half, height: DS.Collections.yearHeight / 2)
                }
            }
            ArtVeil()
            Text(verbatim: String(year))
                .font(DS.TextRecipe.stat.font).fontDesign(.rounded)
                .foregroundStyle(DS.paper)
                .padding(.horizontal, DS.Space.s2).padding(.bottom, DS.Space.s1)
        }
        .frame(width: DS.Collections.yearWidth, height: DS.Collections.yearHeight)
        .clipShape(RoundedRectangle(cornerRadius: DS.Radius.lg, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: String(year)))
    }
}

/// Una parada de la línea de tiempo de «Próximas temporadas»: el punto, cuánto falta («en 24 días», «en 4 meses») y la línea
/// que sigue hasta la siguiente (sale de la tarjeta para unirlas).
struct SeasonTimelineStop: View {
    let days: Int
    /// La última de la línea: la línea termina en la orilla de su tarjeta con otro punto, como empieza (Fernando, 22 nov 2026:
    /// «que acabe en el mismo punto que con el que empieza»). Antes seguía hacia la nada.
    var last = false

    var body: some View {
        HStack(spacing: DS.Space.s2) {
            dot
            when.font(DS.TextRecipe.badge.font).foregroundStyle(DS.text).lineLimit(1).fixedSize()
            // En turquesa a propósito (Fernando, 2 nov 2026).
            Rectangle().fill(DS.orbitalBlue.opacity(DS.Collections.timelineLine)).frame(height: DS.Collections.timelineStroke)
                .padding(.trailing, last ? 0 : -DS.Space.s2)   // hasta la siguiente tarjeta
            if last { dot }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(when)
    }

    private var dot: some View { Circle().fill(DS.orbitalBlue).frame(width: DS.Collections.timelineDot, height: DS.Collections.timelineDot) }

    private var when: Text {
        if days <= 1 { return Text("mañana") }
        if days < DS.Collections.timelineMonths { return Text("en \(days) días") }
        let months = Int((Double(days) / 30).rounded())
        return months == 1 ? Text("en 1 mes") : Text("en \(months) meses")
    }
}

/// «La temporada»: la de ahora (o la siguiente en llegar) en grande, con su ícono, su color, cuándo, su frase y sus más
/// vistos (tres en abanico; en la Mac, también una tira que se desvanece hacia el texto). Toda la tarjeta abre la colección
/// (sin flecha ni cápsula).
/// Pulida (Fernando, 17 nov 2026: «pulir el elemento Navidad, la temporada que está en marcha»): en la Mac era una franja
/// delgada con un abanico diminuto en la orilla; ahora lleva el ícono de la temporada, el nombre en grande, más color y altura.
struct SeasonFeature: View {
    let slug: String
    let name: String
    let blurb: String
    let days: Int
    let posters: [String]
    let tint: Color

    /// El ancho mínimo para ir en un renglón (ícono, texto y abanico): crece con la letra.
    @ScaledMetric(relativeTo: .largeTitle) private var rowMin = DS.ParaTiB.seasonRowMin
    @State private var stacked = false

    var body: some View {
        // Regla de las puertas (18 nov 2026, la de «Decide por mí»): el nombre no se parte ni se corta. El abanico va junto
        // (`doorPoster`) y el aire es de 16, para dejarle al texto lo que necesita. Con letra muy grande el abanico sube al renglón
        // del ícono y el texto toma todo el ancho (15 dic 2026: en el SE salía «Navid…» y, con letra grande, «Navi…» y «en fa…»).
        Group {
            if stacked {
                VStack(alignment: .leading, spacing: DS.Space.s4) {
                    HStack(alignment: .center, spacing: DS.Space.s4) {
                        icon
                        Spacer(minLength: 0)
                        if !posters.isEmpty { PosterFan(posters: posters, width: DS.ParaTiB.doorPoster, shift: DS.ParaTiB.doorShift) }
                    }
                    words
                }
            } else {
                HStack(alignment: .center, spacing: DS.Space.s4) {
                    icon
                    words.layoutPriority(1)
                    Spacer(minLength: 0)
                    if posters.count > DS.ParaTiB.matchFan, WindowMetrics.roomy {
                        DecideStrip(posters: Array(posters.dropFirst(DS.ParaTiB.matchFan).prefix(DS.ParaTiB.seasonStrip)))
                    }
                    if !posters.isEmpty { PosterFan(posters: posters, width: DS.ParaTiB.doorPoster, shift: DS.ParaTiB.doorShift) }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onGeometryChange(for: Bool.self) { $0.size.width < rowMin } action: { stacked = $0 }
        .padding(DS.Space.s4)
        .frame(minHeight: DS.ParaTiB.seasonHeight)
        .background {
            Color.clear.dsCard(.card)
                .overlay(LinearGradient(colors: [tint.opacity(DS.ParaTiB.seasonGlow), tint.opacity(DS.ParaTiB.seasonGlow / 3)],
                                        startPoint: .leading, endPoint: .trailing)
                    .clipShape(RoundedRectangle(cornerRadius: DS.Radius.xl, style: .continuous)))
                .overlay(RoundedRectangle(cornerRadius: DS.Radius.xl, style: .continuous)
                    .strokeBorder(tint.opacity(DS.ParaTiB.seasonRing), lineWidth: DS.Stroke.regular))
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private var icon: some View {
        Image("Discovery/" + slug).resizable().scaledToFit().saturation(DS.ExploreCover.artSaturation)
            .frame(width: DS.ParaTiB.seasonIcon, height: DS.ParaTiB.seasonIcon)
            .glow(tint, .strong)
            .accessibilityHidden(true)
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: DS.Space.s2) {
            Eyebrow(text: when, reason: true).minimumScaleFactor(DS.Size.statScale)   // antes «La tempo…»
            // Toda la tarjeta abre la colección, sin cápsula «Ver la colección» (H3) y sin flecha: la temporada de ahora es la
            // portada de la sección, no una fila (Fernando, 2 nov 2026).
            // Un nombre de una palabra va en un renglón y se achica (antes «Navi-dad», partido con guion); de varias, hasta dos.
            Text(verbatim: name).recipe(.display).lineLimit(name.contains(" ") ? 2 : 1).minimumScaleFactor(DS.ParaTiB.seasonNameShrink)
            Text(verbatim: blurb).recipe(.secondary, color: DS.textMuted)   // la frase nunca se corta: baja de renglón
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    /// «La temporada · ahora», «… · mañana» o «… · en 12 días».
    private var when: Text {
        switch days {
        case 0: Text("La temporada · ahora")
        case 1: Text("La temporada · mañana")
        default: Text("La temporada · en \(days) días")
        }
    }
}

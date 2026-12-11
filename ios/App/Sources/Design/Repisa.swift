import SwiftUI
import OrbitalCore

// Piezas de Colecciones, la repisa (docs/producto/muvy-busqueda-premios/prototipo-repisa.html): la estatuilla o el objeto de
// cada colección, la repisa (una línea fina con su sombra) y el póster que está en gris hasta que lo ves.

extension EnvironmentValues {
    /// Para cada colección, el ícono de su lista de «Esta semana» si lo es (nil: es un premio o una lista famosa).
    @Entry var shelfWeeklyArt = ShelfWeeklyArt { _ in nil }
}

/// La búsqueda de `shelfWeeklyArt` envuelta para que el entorno la compare: siempre es la misma regla (lo que cambia lo lee
/// adentro, de la repisa observada), así que dos son iguales y no repinta a quien la usa en cada cambio del entorno.
struct ShelfWeeklyArt: Equatable {
    let lookup: (String) -> String?
    func callAsFunction(_ id: String) -> String? { lookup(id) }
    static func == (_: ShelfWeeklyArt, _: ShelfWeeklyArt) -> Bool { true }
}

/// La estatuilla de un premio (Óscar, Palma, Ariel…) completa, o el objeto de una lista famosa (el disco de Criterion, la
/// placa del Top 250). Con una luz tenue encima, como en una vitrina.
struct ShelfEmblem: View {
    let id: String
    var height: CGFloat = DS.Repisa.emblem
    /// El ícono de una lista de «Esta semana» (lo pone la app desde arriba: la pieza no lee el estado de la app).
    @Environment(\.shelfWeeklyArt) private var weeklyArt

    var body: some View {
        Group {
            switch id {
            case "criterion": CriterionEmblem(height: height)
            case "top250": IMDbEmblem(height: height)
            // Las 100 mejores del NYT: una claqueta y una tele de oro (Grok Imagine, 31 oct 2026; `Assets/Shelf`).
            case "nyt-movies", "nyt-series":
                Image("shelf-" + id).resizable().scaledToFit()
                    .shadow(DS.Elevation.high)
            default:
                // Una lista de «Esta semana»: su ícono con el halo de su color (no tiene estatuilla; antes quedaba el hueco).
                if let art = weeklyArt(id) {
                    Image("Collections/" + art).resizable().scaledToFit().glow(DS.Collections.artTint(art), .strong)
                } else {
                    Image("Awards/" + id).resizable().scaledToFit()
                        .shadow(DS.Elevation.high)
                }
            }
        }
        .frame(height: height, alignment: .bottom)
        .background(alignment: .top) {
            // La luz de la vitrina: un halo cálido muy tenue arriba de cada objeto.
            Ellipse().fill(DS.Repisa.lamp).frame(width: height * DS.Repisa.lampWidth, height: height * DS.Repisa.lampHeight)
                .blur(radius: DS.Space.s6).offset(y: -DS.Space.s4)
        }
        .accessibilityHidden(true)
    }
}

/// Criterion: un disco plateado que sale de su estuche negro de coleccionista, con su brillo.
private struct CriterionEmblem: View {
    let height: CGFloat
    var body: some View {
        let box = height * DS.Repisa.caseSize
        ZStack(alignment: .leading) {
            // El disco, asomando a la derecha del estuche.
            Circle()
                .fill(AngularGradient(colors: [DS.paper, DS.textMuted, DS.paper, DS.textFaint, DS.paper], center: .center))
                .overlay(Circle().fill(DS.backdropDeep).padding(box * DS.Repisa.discHole))
                .overlay(Circle().strokeBorder(DS.paper.opacity(DS.Repisa.sheen), lineWidth: DS.Size.hairline))
                .frame(width: box * DS.Repisa.discRatio, height: box * DS.Repisa.discRatio)
                .offset(x: box * DS.Repisa.discOut)
            // El estuche, negro mate, con su «C» y el canto claro.
            RoundedRectangle(cornerRadius: DS.Radius.xs, style: .continuous)
                .fill(DS.Repisa.objectFill)
                .overlay(alignment: .leading) { DS.paper.opacity(DS.Repisa.sheen).frame(width: DS.Stroke.regular) }
                .overlay {
                    Text(verbatim: "C").font(.system(size: box * DS.Repisa.caseLetter, weight: .black, design: .serif))   // ds-exception: la letra crece con el estuche
                        .foregroundStyle(DS.paper)
                }
                .frame(width: box * DS.Repisa.caseWidth, height: box)
        }
        .frame(width: box * (DS.Repisa.caseWidth + DS.Repisa.discOut), alignment: .leading)
        .shadow(DS.Elevation.high)
    }
}

/// El Top 250 de IMDb: una placa de oro con «IMDb» en su sello amarillo y «250» grabado.
private struct IMDbEmblem: View {
    let height: CGFloat
    var body: some View {
        VStack(spacing: DS.Space.s1) {
            Text(verbatim: "IMDb").font(.system(size: height * DS.Repisa.seal, weight: .black))   // ds-exception: el sello crece con la placa
                .foregroundStyle(DS.backdropDeep)
                .padding(.horizontal, DS.Space.s1)
                .background(DS.warning, in: RoundedRectangle(cornerRadius: DS.Radius.xs, style: .continuous))
            Text(verbatim: "250").font(.system(size: height * DS.Repisa.plaqueNumber, weight: .black, design: .serif)).monospacedDigit()   // ds-exception: el número crece con la placa
                .foregroundStyle(LinearGradient(colors: [DS.paper, DS.warning], startPoint: .top, endPoint: .bottom))
        }
        .lineLimit(1).minimumScaleFactor(DS.Size.statScale)
        .frame(width: height * DS.Repisa.plaqueWidth, height: height * DS.Repisa.plaqueHeight)
        .background(
            RoundedRectangle(cornerRadius: DS.Radius.sm, style: .continuous)
                .fill(DS.Repisa.objectFill)
                .overlay(RoundedRectangle(cornerRadius: DS.Radius.sm, style: .continuous)
                    .strokeBorder(LinearGradient(colors: [DS.warning, DS.warning.opacity(DS.Repisa.sheen)], startPoint: .top, endPoint: .bottom), lineWidth: DS.Repisa.frame))
        )
        .shadow(DS.Elevation.high)
    }
}


/// La repisa: lo que va encima y, abajo, una línea fina que se desvanece en las orillas con su sombra.
struct ShelfLedge<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        content
            .padding(.bottom, DS.Space.s2)
            .overlay(alignment: .bottom) {
                LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: DS.Repisa.line, location: DS.Repisa.lineFade),
                                       .init(color: DS.Repisa.line, location: 1 - DS.Repisa.lineFade), .init(color: .clear, location: 1)],
                               startPoint: .leading, endPoint: .trailing)
                    .frame(height: DS.Stroke.regular)
                    .padding(.horizontal, -DS.Space.gutter)
            }
    }
}

/// Un título en su repisa: en gris y apagado mientras no lo ves; a color (y con sombra) cuando ya lo viste. Una línea ámbar
/// abajo si le diste 5 estrellas. Debajo, su año (o su lugar).
struct CanonPoster: View {
    let url: String
    let title: String
    let label: String
    let seen: Bool
    var favorite = false
    var rank: Int?

    var body: some View {
        VStack(spacing: DS.Space.s1) {
            PosterView(url: url, title: title)
                .saturation(seen ? 1 : 0)
                .brightness(seen ? 0 : DS.Repisa.unseenDim)
                .overlay(alignment: .bottom) { if favorite, seen { DS.warning.frame(height: DS.Repisa.favoriteLine) } }
                .overlay(alignment: .topLeading) {
                    if let rank {
                        Text(verbatim: "\(rank)").font(DS.TextRecipe.badge.font).foregroundStyle(DS.paper)
                            .shadow(DS.Elevation.low.color(DS.scrimStrong)).padding(DS.Space.s1)
                    }
                }
                .shadow(DS.Elevation.high.color(seen ? DS.scrimStrong : .clear))
                .animation(DS.Motion.fade, value: seen)
            Text(verbatim: label).font(DS.TextRecipe.badge.font).monospacedDigit()
                .foregroundStyle(seen ? DS.textMuted : DS.textFaint).lineLimit(1)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: title))
        .accessibilityValue(seen ? Text("Vista") : Text("Te falta"))
    }
}

/// La entrada a Colecciones en Para ti (Fernando, 31 oct 2026): las listas famosas (Criterion, IMDb Top 250…), cada una
/// con sus primeros pósters en abanico y su nombre; sin las estatuillas, que ya salen arriba en Premios.
/// La vitrina de Colecciones en Para ti (decisión 5A, 31 oct 2026): los objetos de cada colección sobre su repisa, cada uno
/// con su nombre y una barra de cuánto llevas («5/26»); las que quepan a lo ancho y, si sobran, «Ver todas». Debajo, la frase de la más cercana a completarse.
/// A dónde lleva cada uno lo dice quien la usa (`route` por colección, `all` para la repisa completa).
struct CollectionsShowcase<Route: Hashable, AllRoute: Hashable>: View {
    struct Entry: Identifiable { let id: String; let name: Text; let seen: Int; let total: Int }
    let entries: [Entry]
    var hint: Text?
    let route: (String) -> Route
    let all: AllRoute

    /// Cuántos lugares caben a lo ancho (Fernando, 22 nov 2026: «hay más espacio y todavía sale ver todas… si reduzco la
    /// ventana, se empiezan a comer y aparezca ver todas»): caben todas → sin «Ver todas»; si no, las que quepan y el último
    /// lugar es «Ver todas». Nunca se desliza ni corta una a la mitad.
    @State private var slots = 0

    private var shown: ArraySlice<Entry> { entries.count <= slots ? entries[...] : entries.prefix(max(slots - 1, 0)) }

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Space.s2) {
            HStack(alignment: .bottom, spacing: DS.Space.s4) {
                ForEach(shown) { e in
                    NavigationLink(value: route(e.id)) { item(e) }.buttonStyle(.plain).accessibilityIdentifier("showcase-\(e.id)")
                }
                if shown.count < entries.count {
                    NavigationLink(value: all) { seeAll }.buttonStyle(.plain).accessibilityIdentifier("showcase-all")
                }
            }
            .padding(.top, DS.Space.s2)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, DS.Space.gutter)
            .onGeometryChange(for: Int.self) { proxy in
                Int((proxy.size.width - 2 * DS.Space.gutter + DS.Space.s4) / (DS.Repisa.showcaseWidth + DS.Space.s4))
            } action: { slots = $0 }
            if let hint { hint.recipe(.footnote, color: DS.textMuted).padding(.horizontal, DS.Space.gutter) }
        }
    }

    private func item(_ e: Entry) -> some View {
        VStack(spacing: DS.Space.s1) {
            ShelfEmblem(id: e.id, height: DS.Repisa.showcaseEmblem)
            e.name.font(DS.TextRecipe.badge.font).foregroundStyle(DS.text).lineLimit(1)
            Capsule().fill(DS.fillStrong)
                .overlay(alignment: .leading) {
                    GeometryReader { geo in Capsule().fill(DS.warning).frame(width: geo.size.width * CGFloat(e.seen) / CGFloat(max(e.total, 1))) }
                }
                .frame(height: DS.Repisa.showcaseBar)
            Text(verbatim: "\(e.seen)/\(e.total)").font(DS.TextRecipe.caption.font).foregroundStyle(DS.textMuted).monospacedDigit()
        }
        .frame(width: DS.Repisa.showcaseWidth)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(e.name)
        .accessibilityValue(Text("\(e.seen) de \(e.total)"))
    }

    /// Con las mismas medidas que cada colección (el círculo a la altura de los objetos, «Ver todas» en el renglón de sus
    /// nombres y el hueco de la barra y la cuenta): antes flotaba suelto, más alto que los nombres (11 dic 2026).
    private var seeAll: some View {
        VStack(spacing: DS.Space.s1) {
            Image(systemName: "chevron.forward").font(DS.TextRecipe.cardTitle.font).foregroundStyle(DS.text)
                .frame(width: DS.Size.touchTarget, height: DS.Size.touchTarget)
                .background(DS.surfaceRaised, in: Circle())
                .frame(height: DS.Repisa.showcaseEmblem)
            Text("Ver todas").font(DS.TextRecipe.badge.font).foregroundStyle(DS.textMuted)
            Color.clear.frame(height: DS.Repisa.showcaseBar)
            Text(verbatim: " ").font(DS.TextRecipe.caption.font).hidden()
        }
        .frame(width: DS.Repisa.showcaseWidth)
        .contentShape(Rectangle())
    }
}


/// El momento de «Ya la vi» en una colección (Fernando, 31 oct 2026: «que sea un momento más bonito, memorable»). Como un
/// ritual corto, no un aviso: sobre su fondo desenfocado, el póster aparece en gris (como los que te faltan en la repisa),
/// se revela a color con un destello que lo cruza, baja a su repisa con un rebote y un golpecito en la mano, la estatuilla se
/// enciende y el número sube con su barra. Debajo, si completaste su década, «Completaste…».
/// Sin confeti. Con «Reducir movimiento», todo aparece de una vez. Tocar cierra; se va solo.
struct ShelfMoment: View {
    let poster: String
    let backdrop: String
    let title: String
    let emblem: String
    /// Cuántas llevas ya con esta y de cuántas.
    let seen: Int
    let total: Int
    /// «Completaste Los 2010» (nil si aún no).
    let next: Text?
    let completed: Bool
    let onClose: () -> Void
    @State private var step = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            PosterView(url: backdrop, title: "", aspect: nil, bleed: true, maxPoints: DS.Image.wide)
                .blur(radius: DS.Repisa.momentBlur).opacity(DS.Repisa.momentBackdrop)
                .ignoresSafeArea().accessibilityHidden(true)
            DS.bg.opacity(DS.Repisa.momentVeil).ignoresSafeArea()
            VStack(spacing: DS.Space.s4) {
                Text(completed ? "¡Década completa!" : "A tus Colecciones").recipe(.label, color: completed ? DS.warning : DS.textMuted)
                ShelfLedge {
                    PosterView(url: poster, title: title).accessibilityHidden(true).frame(width: DS.Repisa.momentPoster)
                        .clipShape(RoundedRectangle(cornerRadius: DS.Radius.md, style: .continuous))
                        .saturation(step >= 1 ? 1 : 0)
                        .brightness(step >= 1 ? 0 : DS.Repisa.unseenDim)
                        .overlay { shine }
                        .shadow(DS.Elevation.floating.color(step >= 2 ? DS.scrimStrong : .clear))
                        .offset(y: step >= 2 ? 0 : -DS.Repisa.momentDrop)
                        .scaleEffect(step >= 2 ? 1 : DS.Repisa.momentLift)
                }
                Text(verbatim: title).recipe(.title).multilineTextAlignment(.center).lineLimit(2)
                HStack(spacing: DS.Space.s2) {
                    ShelfEmblem(id: emblem, height: DS.Repisa.momentEmblem)
                        .glow(step >= 3 ? DS.warning.opacity(DS.Repisa.momentGlow) : .clear, .strong)
                        .scaleEffect(step >= 3 ? 1 : DS.Repisa.momentEmblemStart)
                    VStack(alignment: .leading, spacing: DS.Space.s1) {
                        Text("\(Int(step >= 3 ? seen : max(seen - 1, 0))) de \(Int(total))")   // «3 of 10» en inglés.recipe(.cardTitle).monospacedDigit()
                            .contentTransition(.numericText(value: Double(step >= 3 ? seen : seen - 1)))
                        Capsule().fill(DS.fillStrong)
                            .overlay(alignment: .leading) {
                                GeometryReader { geo in
                                    Capsule().fill(DS.warning)
                                        .frame(width: geo.size.width * CGFloat(step >= 3 ? seen : max(seen - 1, 0)) / CGFloat(max(total, 1)))
                                }
                            }
                            .frame(width: DS.Repisa.momentBar, height: DS.Repisa.showcaseBar)
                    }
                }
                if let next { next.recipe(.footnote, color: completed ? DS.warning : DS.textMuted).multilineTextAlignment(.center).opacity(step >= 3 ? 1 : 0) }
            }
            .padding(DS.Space.s8)
        }
        .contentShape(Rectangle())
        .onTapGesture(perform: onClose)
        .dsFeedback(.impact(weight: .light), trigger: step == 1)
        .dsFeedback(.success, trigger: step == 3)
        .task {
            if reduceMotion { step = 3 } else {
                // El ritual: aparece en gris, se revela, baja a la repisa, se enciende la estatuilla.
                _ = await Task.nap(for: DS.Repisa.momentBeat)
                withAnimation(DS.Motion.reveal(reduceMotion)) { step = 1 }
                _ = await Task.nap(for: DS.Repisa.momentBeat * 2)
                withAnimation(DS.Motion.spring(reduceMotion)) { step = 2 }
                _ = await Task.nap(for: DS.Repisa.momentBeat)
                withAnimation(DS.Motion.reveal(reduceMotion)) { step = 3 }
            }
            _ = await Task.nap(for: DS.Repisa.momentHold)
            onClose()
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isModal)
        .accessibilityLabel(Text("\(title) a tus Colecciones: \(seen) de \(total)"))
    }

    /// El destello que cruza el póster al revelarse (de izquierda a derecha, una vez).
    private var shine: some View {
        GeometryReader { geo in
            LinearGradient(colors: [.clear, DS.paper.opacity(DS.Repisa.momentShine), .clear], startPoint: .leading, endPoint: .trailing)
                .frame(width: geo.size.width * DS.Repisa.momentShineWidth)
                .rotationEffect(.degrees(DS.Repisa.momentShineTilt))
                .offset(x: step >= 1 ? geo.size.width * (1 + DS.Repisa.momentShineWidth) : -geo.size.width * DS.Repisa.momentShineWidth)
                .animation(DS.Motion.reveal(reduceMotion), value: step >= 1)
        }
        .clipped()
        .allowsHitTesting(false)
    }
}

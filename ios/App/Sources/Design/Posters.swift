import SwiftUI
import UIKit
import CoreImage
import OrbitalCore
import OrbitalModels

// Las piezas del catálogo de Orbital para iPhone. Una pantalla se arma con estas; si falta una, se agrega aquí.
// Equivalencias con la TV: Chip, Badge, Progress, SectionHead, Card (PosterCard), FeatureTile (HeroCard), Mosaic (`Design/Mosaic.swift` ↔ `foryou-mosaic`), Button, Sheet.


/// El póster (con su avance e insignias) y la tarjeta de póster.
/// El póster de un título: la imagen, o su nombre sobre un fondo si no carga. La imagen llena su marco y se recorta:
/// nunca agranda la vista (con `aspect: nil` ocupa el espacio que le den, como el destacado).
struct PosterView: View {
    let url: String?
    let title: String
    var aspect: CGFloat? = DS.Poster.aspect
    /// Arte a sangre (`BleedArt`): sin esquinas ni borde, solo recortado al marco.
    var bleed = false
    /// El lado más largo, en puntos, al que se reduce la imagen al bajarla (no se decodifica a tamaño completo).
    var maxPoints: CGFloat = DS.Image.card
    /// La imagen completa, con su propia forma (sin recortar): el arte que manda la TV no siempre es un póster vertical.
    /// `aspect` queda solo para el lugar que ocupa mientras carga.
    var whole = false
    /// Otra imagen si la primera no carga (la ficha y «Seguir viendo»: el fondo, y si metahub no lo tiene, el póster), en vez del
    /// nombre sobre el degradado.
    var fallback: String? = nil
    /// Solo de adorno (el muro de Explorar, la tira de «Decide por mí»): la imagen recortada y nada más, sin borde, sin el
    /// marco del puntero, sin buscar al sujeto ni nombre para VoiceOver. Son cientos a la vez y cada pieza de más se pagaba
    /// al abrir la pantalla (Explorar trababa ~0.5 s; 17 nov 2026).
    var decorative = false
    /// Aún no se sabe qué imagen va (el destacado decide entre su póster alto y su fondo): el marco quieto, no el nombre sobre
    /// color. Sin esto, el destacado de Inicio enseñaba el nombre hasta 1.5 s y luego brincaba a la imagen (23 nov 2026).
    var waiting = false
    /// En un marco alto, un fondo ancho completo arriba y fundido hacia abajo, no recortado a los lados (`ArtFit.wholeTop`):
    /// el panel de la ficha en la Mac.
    var keepsWide = false
    /// El ícono cuando no hay arte (`DS.Symbol.missingGame` en los juegos).
    var missingSymbol = DS.Symbol.missingTitle
    /// PU1-A: sin arte, esta foto (la de la consola) difuminada en vez del ícono.
    var standInPhoto: String? = nil
    var previewFallback = false
    var loadingArt: String? = nil
    @State private var primaryFailed = false

    private var shownURL: String? { primaryFailed ? fallback : url }

    var body: some View {
        // Los toques se quedan en su marco: el arte que llena (`scaledToFill`) se recorta a la vista, pero sin esto seguía
        // recibiendo toques fuera de él. El «Mejor resultado» de Buscar, ancho en el Duo, se llevaba el toque del filtro
        // Todo · Películas · Series de arriba (Fer, 15 dic 2026: «toca el póster»).
        content.contentShape(Rectangle()).onChange(of: url) { primaryFailed = false }
    }

    @ViewBuilder private var content: some View {
        if decorative, Self.lightDecor { decorativeArt }
        else if whole { wholeArt.accessibilityLabel(Text(title)) }
        else if bleed { art.clipped().accessibilityLabel(Text(title)) }
        else {
            art
                .clipShape(RoundedRectangle(cornerRadius: DS.Radius.card, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: DS.Radius.card, style: .continuous).stroke(DS.hairline))
                .macPosterBounds()   // RP2: su enlace le dibuja el marco del foco de la TV y ▶ ＋ al pasar el puntero (solo Mac)
                .accessibilityLabel(Text(title))
        }
    }

    private var art: some View {
        frame
            .overlay {
                if let url = shownURL, let u = URL(string: url) {
                    // Nunca se baja más chica de lo que se ve (Fer, 15 dic 2026: la imagen grande de «Para esta noche» medía
                    // ~370 pt y se pedía a 200, la de un póster chico, y se veía borrosa): lo que pida la pieza o su marco.
                    GeometryReader { box in
                        RemoteImage(url: u, maxPoints: Self.decodePoints(maxPoints, box: box.size)) { phase, source in
                            switch phase {
                            case .success(let image): filled(image, source: source, key: url)
                            case .failure where !primaryFailed && fallback != nil: Color.clear.onAppear { primaryFailed = true }
                            case .failure: PosterStandIn(title: title, missingSymbol: missingSymbol, named: !bleed, photo: standInPhoto)
                            default:
                                if previewFallback, !primaryFailed, let fallback, let poster = URL(string: fallback), poster != u {
                                    RemoteImage(url: poster, maxPoints: DS.Image.card) { preview, original in
                                        if case .success(let image) = preview {
                                            filled(image, source: original, key: fallback)
                                        }
                                    }
                                } else { lightweightArt }   // mientras llega, el marco quieto (sin nombre que luego brinca a la imagen)
                            }
                        }
                        .frame(width: box.size.width, height: box.size.height)
                    }
                } else if waiting { lightweightArt }
                else { PosterStandIn(title: title, missingSymbol: missingSymbol, named: !bleed, photo: standInPhoto) }
            }
    }

    @ViewBuilder private var lightweightArt: some View {
        if let loadingArt, loadingArt != shownURL, let preview = Artwork.preview(loadingArt), let url = URL(string: preview.url) {
            RemoteImage(url: url, maxPoints: CGFloat(preview.pixels) / ImagePipeline.screenScale) { phase, image in
                if case .success(let rendered) = phase { filled(rendered, source: image, key: loadingArt) }
            }
        }
    }

    /// Llena el marco y se recorta (hacia el sujeto si el recorte es grande, `FocusedFill`); si la imagen es mucho más angosta
    /// que el marco (un póster en un lugar ancho), va completa sobre su copia difuminada: se ve el póster entero, no una tira
    /// del medio (`ArtFit`). A sangre (la portada de Inicio, la ficha ancha) va a la derecha y se funde hacia la izquierda en
    /// esa copia, sin orillas duras: ahí queda el texto (Fernando, 17 nov 2026: en el monitor ultrawide salía al centro, con
    /// dos cortes a los lados).
    private func filled(_ image: Image, source: UIImage?, key: String) -> some View {
        GeometryReader { box in
            let fit = source.map { ArtFit.choose(image: $0.size, box: box.size, keepsWide: keepsWide) } ?? .fill
            if fit == .wholeTop {
                ZStack(alignment: .top) {
                    image.resizable().scaledToFill().frame(width: box.size.width, height: box.size.height).clipped()
                        .blur(radius: DS.Image.wholeBlur, opaque: true).overlay(DS.scrim)
                    image.resizable().scaledToFit()
                        .mask(LinearGradient(stops: [.init(color: .black, location: 0), .init(color: .black, location: DS.Image.wholeTopFade),
                                                     .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom))
                }
                .frame(width: box.size.width, height: box.size.height)
            } else if fit == .fillTop {
                image.resizable().scaledToFill().frame(width: box.size.width, height: box.size.height, alignment: .top).clipped()
            } else if fit == .whole {
                // A la derecha solo en un marco ancho (ahí va el texto); en uno alto (el mazo de «Decide por mí», el mosaico)
                // va al centro: corrido se veía chueco (P4, 25 nov 2026).
                let side = bleed && box.size.width > box.size.height
                ZStack(alignment: side ? .trailing : .center) {
                    image.resizable().scaledToFill().frame(width: box.size.width, height: box.size.height).clipped()
                        .blur(radius: DS.Image.wholeBlur, opaque: true).overlay(DS.scrim)
                    image.resizable().scaledToFit()
                        .mask(LinearGradient(stops: [.init(color: side ? .clear : .black, location: 0), .init(color: .black, location: side ? DS.HomeHero.sideFade : 0)],
                                             startPoint: .leading, endPoint: .trailing))
                }
                .frame(width: box.size.width, height: box.size.height)
            } else {
                FocusedFill(image: image, source: source, key: key, box: box.size)
            }
        }
    }

    /// A qué tamaño se baja: lo que pidió la pieza o el lado más largo de su marco, lo que sea mayor (redondeado a 50 pt para que
    /// un marco que se acomoda un punto no vuelva a pedirla).
    static func decodePoints(_ asked: CGFloat, box: CGSize) -> CGFloat {
        let shown = max(box.width, box.height)
        guard shown.isFinite, shown > asked else { return asked }
        return (shown / 50).rounded(.up) * 50
    }

    /// En las pruebas de la Mac, `off decor` pinta los de adorno completos, para comparar.
    private static var lightDecor: Bool {
        #if DEBUG
        if MacSelfCheck.off.contains("decor") { return false }
        #endif
        return true
    }

    /// Sin caja gris mientras llega: de adorno, un hueco vacío se veía roto (la tira de «Decide por mí» con cajas sin póster);
    /// la imagen entra con su fundido cuando llega.
    private var decorativeArt: some View {
        Color.clear.aspectRatio(aspect ?? DS.Poster.aspect, contentMode: .fit)
            .overlay {
                if let url, let u = URL(string: url) {
                    RemoteImage(url: u, maxPoints: maxPoints) { phase in
                        if case .success(let image) = phase { image.resizable().scaledToFill() }
                    }
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: DS.Radius.card, style: .continuous))
            .accessibilityHidden(true)
    }

    @ViewBuilder private var wholeArt: some View {
        if let url = shownURL, let u = URL(string: url) {
            RemoteImage(url: u, maxPoints: maxPoints) { phase in
                switch phase {
                case .success(let image): image.resizable().scaledToFit()   // sin redondear: las esquinas del arte se ven completas
                case .failure where !primaryFailed && fallback != nil:   // el arte de la TV no cargó: el póster de siempre
                    frame.clipShape(RoundedRectangle(cornerRadius: DS.Radius.card, style: .continuous)).onAppear { primaryFailed = true }
                default: frame.clipShape(RoundedRectangle(cornerRadius: DS.Radius.card, style: .continuous))
                }
            }
        } else { frame.clipShape(RoundedRectangle(cornerRadius: DS.Radius.card, style: .continuous)) }
    }

    /// El fondo marca el tamaño: con proporción, la del póster; sin ella, todo lo que le den.
    @ViewBuilder private var frame: some View {
        let fill = LinearGradient(colors: [DS.surfaceRaised, DS.surface], startPoint: .topLeading, endPoint: .bottomTrailing)
        if let aspect { fill.aspectRatio(aspect, contentMode: .fit) } else { fill }
    }

}

/// El póster de un título sin imagen: el resplandor de su color, la película tenue y su nombre completo abajo, legible.
/// En una caja ancha (un episodio, «Seguir viendo», un tráiler) solo la película, centrada: su nombre ya va al lado o abajo.
struct PosterStandIn: View {
    let title: String
    var missingSymbol = DS.Symbol.missingTitle
    /// De fondo (un destacado, el encabezado de una ficha), sin nombre: lo de encima ya lo dice y saldría dos veces.
    var named = true
    var photo: String? = nil

    var body: some View {
        if let photo {
            // PU1-A (Fernando, 10 dic 2026): un juego sin arte enseña su consola, difuminada; nunca un mando gris gigante.
            // Sobre el resplandor del color de su consola (el de su vitrina): sola sobre gris, en el destacado de Juegos y la
            // ficha quedaba una franja gris (15 dic 2026).
            Image(photo).resizable().scaledToFill().blur(radius: DS.Poster.standInBlur).opacity(DS.Poster.standInPhoto)
                .frame(maxWidth: .infinity, maxHeight: .infinity).clipped()
                .background { glow(DS.Games.ConsoleTint.color(String(photo.split(separator: "/").last ?? ""))) }
                .accessibilityHidden(true)
        } else { generic }
    }

    /// El resplandor de color de un póster sin arte: fuerte arriba a la izquierda y tenue abajo, sobre la superficie.
    private func glow(_ tint: Color) -> some View {
        EllipticalGradient(colors: [tint.opacity(DS.Poster.missingGlow), tint.opacity(DS.Poster.missingBase)],
                           center: UnitPoint(x: 0.25, y: 0.15), startRadiusFraction: 0, endRadiusFraction: 1)
            .background(DS.surface)
    }

    private var generic: some View {
        GeometryReader { box in
            ZStack(alignment: .bottomLeading) {
                glow(hue)
                if box.size.width > box.size.height {
                    film.frame(height: box.size.height * DS.Poster.missingWideIconShare)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
                } else {
                    film.frame(width: box.size.width * DS.Poster.missingIconShare)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
                        .padding(.bottom, box.size.height * DS.Poster.missingIconShare)
                    if named {
                        Text(title)
                            .recipe(.cardTitle, color: DS.text)
                            .lineLimit(4).minimumScaleFactor(DS.Poster.missingTextShrink)
                            .multilineTextAlignment(.leading)
                            .padding(DS.Space.s2)
                    }
                }
            }
        }
        .background(DS.surface)
        .accessibilityHidden(true)   // el póster ya dice su nombre a VoiceOver
    }

    private var hue: Color { DS.Poster.missingHue(title) }

    private var film: some View {
        Image(systemName: missingSymbol).resizable().scaledToFit().foregroundStyle(DS.text.opacity(DS.Opacity.faint))
    }
}

/// Portada con sus etiquetas y su barra de avance.
struct PosterCard: View {
    let title: String
    let poster: String?
    var badge: LocalizedStringKey?
    /// El ícono de la placa (el calendario de cuándo sale).
    var badgeSymbol: String?
    /// Su puesto en una plataforma («N.º 1» en la píldora de Disney+, con su logo): gana a `badge`.
    var platformRank: (rank: Int, platform: String)?
    /// En tu watchlist: un marcador (ícono) en la esquina.
    var bookmarked = false
    /// El puesto en un Top 10: sustituye a `badge` en la esquina (una sola pieza, no dos encimadas).
    var rank: Int?
    var progress: Double?
    var width: CGFloat = DS.Poster.railWidth
    /// Otro póster si el primero no carga (Buscar: el de TMDB cuando metahub no tiene el suyo).
    var fallback: String? = nil

    var body: some View {
        #if MAC_DRIVE
        if MacDrive.litePoster { bodyContent } else { bodyContent.pointerHover(.lift, radius: DS.Radius.card) }
        #else
        bodyContent.pointerHover(.lift, radius: DS.Radius.card)
        #endif
    }   // el realce sigue la esquina del póster (D14)
    @ViewBuilder private var bodyContent: some View {
        ZStack(alignment: .topLeading) {
            PosterView(url: poster, title: title, fallback: fallback)
            if let rank { DSRankBadge(rank: rank).padding(DS.Space.s2) }
            else if let platformRank { PlatformBadge(name: platformRank.platform, rank: platformRank.rank).padding(DS.Space.s2) }
            else if let badge { DSBadge(text: badge, symbol: badgeSymbol).padding(DS.Space.s2) }
            else if bookmarked { DSIconBadge(symbol: DS.Symbol.saved, label: "En Mi lista").padding(DS.Space.s2) }
            if let progress { VStack { Spacer(); DSProgress(fraction: progress) } }
        }
        .frame(width: width)
        .accessibilityElement(children: .combine)
    }
}

/// La imagen llenando su marco. Si el recorte es grande (un fondo 16:9 en un marco alto, un póster en la portada de la ficha),
/// se corre hacia el sujeto (`FocalPoint`: caras, o lo que llama la atención) en vez de quedarse en el centro. Mientras lo busca
/// (una fracción de segundo, una sola vez por imagen) no se ve: así no brinca de lugar.
private struct FocusedFill: View {
    let image: Image
    let source: UIImage?
    let key: String
    let box: CGSize
    @State private var focus: CGPoint?
    @State private var gaveUp = false
    @Environment(\.artCentered) private var centered
    @Environment(\.artFromTop) private var fromTop

    var body: some View {
        let size = source?.size ?? .zero
        let drawn = ArtFit.filled(image: size, box: box)
        // La portada de Inicio en marco ancho: siempre busca al sujeto (solo arriba-abajo; a lo ancho sigue al centro).
        let needed = source != nil && (fromTop ? drawn.height > box.height + 1 : !centered && ArtFit.needsFocus(image: size, box: box))
        let point = focus ?? FocalPoint.cached(key)
        Group {
            if needed && fromTop {
                // Mientras se busca, recortada desde arriba (como antes, sin esconderla); al hallarlo, el sujeto en
                // `DS.HomeHero.subjectAt` (Fer, 11 dic 2026: «que un motor automáticamente lo ajuste»).
                image.resizable().frame(width: drawn.width, height: drawn.height)
                    .offset(y: ArtFit.offset(image: size, box: box, focus: point ?? CGPoint(x: 0.5, y: 0), target: DS.HomeHero.subjectAt).height)
                    .animation(DS.Motion.fade, value: point)
            } else if needed {
                image.resizable().frame(width: drawn.width, height: drawn.height)
                    .offset(ArtFit.offset(image: size, box: box, focus: point ?? CGPoint(x: 0.5, y: 0.5)))
                    .opacity(point == nil && !gaveUp ? 0 : 1)
            } else {
                image.resizable().scaledToFill()
            }
        }
        // El arte llega entero a la orilla de arriba, sin bajarse ni desvanecerse: la portada del Duo empieza bajo la barra, no
        // detrás de ella, y ese aire quedaba como un hueco entre la barra y el póster (Fer, 13 dic 2026: «se queda un espacio
        // vacío entre el póster y la parte de arriba»; antes, en Duna, «el fade out empieza muy abajo»).
        .frame(width: box.width, height: box.height, alignment: fromTop && !needed ? .top : .center)
        // Con `needed` en el id: el primer cuadro mide el marco en cero y la búsqueda no arrancaba nunca.
        .task(id: needed ? key : nil) {
            guard needed, point == nil, let source else { return }
            focus = await FocalPoint.find(source, key: key)
        }
        .task(id: needed ? key : nil) {
            guard needed, point == nil else { return }
            guard (await Task.nap(for: DS.Image.focusWait)) != nil else { return }
            gaveUp = true   // si tarda, al centro (y si lo encuentra después, se corre)
        }
    }
}

extension EnvironmentValues {
    /// El recorte va al centro, sin buscar al sujeto: la portada de Inicio en un marco ancho (la pantalla de afuera del Duo).
    /// Corrida hacia las caras se veía descentrada junto a las demás tarjetas del carrusel (Fernando, 27 nov 2026: «fíjate que
    /// las imágenes del carrusel estén centradas»).
    @Entry var artCentered = false
    /// Solo la portada de Inicio en un marco ancho: el recorte desde arriba. La ficha
    /// sigue al centro (Fer, 11 dic 2026).
    @Entry var artFromTop = false
}

extension DS.Image {
    /// Lo más que se espera a encontrar al sujeto antes de mostrar la imagen al centro.
    static let focusWait: Duration = .milliseconds(350)
}


import SwiftUI
import OrbitalCore

// Piezas de la dirección «Editorial» (A + una portada): la portada de una sección (lo más importante, en grande, con su
// porqué en ámbar) y la pieza panorámica con su dato en la esquina (lo que sale pronto).

/// La portada de una sección: el arte ancho, el logo del título y, debajo, por qué está aquí («Hoy · 21:00 · T2 E5»).
struct CoverCard: View {
    let art: String?
    let logo: String?
    let title: String
    let why: Text
    var detail: Text?
    /// Su alto (¿Qué vemos? la achica al elegir; Buscar, para el mejor resultado).
    var height: CGFloat = DS.Editorial.coverHeight
    /// Aún se decide qué fondo lleva: el marco quieto, sin «sin imagen» (el «Mejor resultado» de Buscar).
    var waiting = false

    var body: some View { bodyContent.pointerHover(.lift) }
    @ViewBuilder private var bodyContent: some View {
        ZStack(alignment: .bottomLeading) {
            PosterView(url: art, title: title, aspect: nil, bleed: true, maxPoints: DS.Image.wide, waiting: waiting)
                .frame(maxWidth: .infinity, maxHeight: .infinity).clipped()
            ArtVeil(at: DS.Editorial.veilStart)
            VStack(alignment: .leading, spacing: DS.Space.s2) {
                TitleLogo(url: logo, title: title, size: .tile)
                    .frame(maxWidth: DS.Editorial.coverLogo.width, maxHeight: DS.Editorial.coverLogo.height, alignment: .bottomLeading)
                Text("\(why)\(detail.map { Text("\(Text(verbatim: " · "))\($0)") } ?? Text(verbatim: ""))").recipe(.label, color: DS.accent).lineLimit(1)
            }
            .padding(DS.Space.s4)
            .onArt()
        }
        .frame(height: height)
        .clipShape(RoundedRectangle(cornerRadius: DS.Radius.xl, style: .continuous))
        .contentShape(RoundedRectangle(cornerRadius: DS.Radius.xl, style: .continuous))   // solo su tarjeta recibe el toque
        .accessibilityElement(children: .combine)
    }
}

/// Una pieza panorámica: el arte con el logo abajo, un dato corto en la esquina («Mañana») y una línea debajo.
struct WideCard: View {
    let art: String?
    let logo: String?
    let title: String
    let badge: Text
    /// La línea de abajo; nunca repite la placa de arriba (sin nada que agregar, no va).
    let caption: Text?
    /// De una plataforma («En Netflix»): la píldora va en su color y con su logo.
    var platform: String? = nil

    var body: some View { bodyContent.pointerHover(.lift) }
    @ViewBuilder private var bodyContent: some View {
        VStack(alignment: .leading, spacing: DS.Space.s1) {
            ZStack(alignment: .bottomLeading) {
                PosterView(url: art, title: title, aspect: DS.Poster.stillAspect)
                ArtVeil(at: DS.Editorial.veilStart)
                TitleLogo(url: logo, title: title, size: .tile)
                    .frame(maxWidth: DS.Editorial.wideLogo.width, maxHeight: DS.Editorial.wideLogo.height, alignment: .bottomLeading)
                    .padding(DS.Space.s2).onArt()
            }
            .overlay(alignment: .topTrailing) {
                if let platform { PlatformBadge(name: platform).padding(DS.Space.s2) }
                else {
                    // La placa oscura de lo que va sobre el arte, como `DSBadge` (sin vidrio: una placa sobre arte no es una capa
                    // que flota, D20).
                    badge.recipe(.badge, color: DS.paper)
                        .padding(.horizontal, DS.Space.s2).padding(.vertical, DS.Space.s1)
                        .background(DS.badgeBackground, in: Capsule()).padding(DS.Space.s2)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: DS.Radius.lg, style: .continuous))
            if let caption { caption.recipe(.footnote).lineLimit(1) }
        }
        .frame(width: DS.Editorial.wideWidth)
        .accessibilityElement(children: .combine)
    }
}

/// Un pendiente de tu watchlist: el póster chico y, a su lado, año y género, el nombre y el arranque de la sinopsis (te
/// recuerda por qué lo guardaste). Van en dos renglones que se deslizan juntos: distinto de los pósters de «Mi lista».
struct WatchlistCard: View {
    let title: String
    let poster: String?
    var facts: String = ""
    var overview: String = ""

    var body: some View { bodyContent.pointerHover(.lift) }
    @ViewBuilder private var bodyContent: some View {
        HStack(alignment: .top, spacing: DS.Space.s2) {
            PosterView(url: poster, title: title).accessibilityHidden(true).frame(width: DS.Editorial.watchlistPoster)
            VStack(alignment: .leading, spacing: DS.Space.s1) {
                if !facts.isEmpty { Text(verbatim: facts).recipe(.badge, color: DS.warning).lineLimit(1) }
                Text(verbatim: title).recipe(.cardTitle).lineLimit(2)
                if !overview.isEmpty { Text(verbatim: overview).recipe(.caption, color: DS.textMuted).lineLimit(3) }
            }
            Spacer(minLength: 0)
        }
        .padding(DS.Space.s2)
        .frame(width: DS.Editorial.watchlistWidth, alignment: .topLeading)
        .frame(maxHeight: .infinity, alignment: .top)
        .dsCard(translucent: true)
        .accessibilityElement(children: .combine)
    }
}

/// «En Netflix», «En Disney+»: la placa oscura de las etiquetas sobre el arte, con el logo chico de la plataforma (el ícono de
/// la app) y el texto en blanco. Con `rank`, su puesto en esa plataforma: el logo ya dice dónde, así que solo lleva «N.º 1»
/// (en un póster, chica). Si no es una plataforma conocida, la misma placa sin logo: «En Max» o, con `rank`, solo «N.º 3» (el texto completo
/// no cabía en un póster y se cortaba en «N.º 3 e…»); VoiceOver sí dice de dónde.
struct PlatformBadge: View {
    let name: String
    var rank: Int? = nil

    var body: some View {
        if let brand = Charts.brand(named: name), let logo = Charts.platformLogo(brand).flatMap(URL.init(string:)) {
            HStack(spacing: DS.Space.s1) {
                RemoteImage(url: logo, maxPoints: DS.PlatformBadge.logo) { phase in
                    if case .success(let image) = phase { image.resizable().scaledToFit() } else { Color.clear }
                }
                .frame(width: DS.PlatformBadge.logo, height: DS.PlatformBadge.logo)
                .clipShape(RoundedRectangle(cornerRadius: DS.Radius.logo(DS.PlatformBadge.logo), style: .continuous))
                styled(short)
            }
            .padding(.leading, DS.Space.s1).padding(.trailing, DS.Space.s2).padding(.vertical, DS.Space.s1)
            // La placa oscura de las demás etiquetas sobre el arte, con el logo chico: el color de la plataforma ya lo pone su
            // logo (Fernando, 2 nov 2026, G1: antes una cápsula roja de Netflix que gritaba sobre el póster).
            .background(DS.badgeBackground, in: RoundedRectangle(cornerRadius: DS.Radius.sm, style: .continuous))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(spoken)
        } else {
            styled(short)
                .padding(.horizontal, DS.Space.s2).padding(.vertical, DS.Space.s1)
                .background(DS.badgeBackground, in: RoundedRectangle(cornerRadius: DS.Radius.sm, style: .continuous))   // sin vidrio (D20)
                .accessibilityLabel(spoken)
        }
    }

    /// «N.º 1» o «En Netflix».
    private var short: Text { if let n = rank { Text("N.º \(n)") } else { Text("En \(name)") } }
    private var spoken: Text { if let n = rank { Text("Número \(n) en \(name)") } else { Text("En \(name)") } }
    private func styled(_ text: Text) -> some View { text.recipe(.badge, color: DS.paper).lineLimit(1) }
}

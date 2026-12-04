import SwiftUI
import OrbitalCore

// Entradas de Para ti (EN1 y EN8, plan del motor de recomendación, 3 dic 2026). Las reglas comunes, en `Entradas.swift`.

/// EN1: póster grande. «Nuevo» con el listón de la esquina (NV-A, Fernando, 3 dic 2026: el de siempre, igual que la TV).
struct EntradaPoster: View {
    let title: String
    let poster: String?
    var isNew = false
    var width: CGFloat = DS.Entrada.posterLarge

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Space.s2) {
            PosterView(url: poster, title: title).accessibilityHidden(true)
                .overlay(alignment: .topLeading) { if isNew { DSCornerRibbon(text: "Nuevo") } }
                .clipShape(RoundedRectangle(cornerRadius: DS.Radius.md, style: .continuous))
                .entradaEdge()
            VStack(alignment: .leading, spacing: DS.Space.s1) {
                Text(verbatim: title).recipe(.label).lineLimit(1)
            }
        }
        .frame(width: width)
        .accessibilityElement(children: .combine)
    }
}

/// EN8 en el Móvil (BM-1): la película enfocada grande arriba en 16:9 con su logo, «Ver» y «Termina a las…»; abajo, los cinco
/// pósters chicos para pasar con el pulgar. El fondo es esa película borrosa y oscura (sin color agregado). Una por pantalla.
struct AtmosphereBand: View {
    let items: [Suggestion]
    let eyebrow: Text
    let title: Text
    /// «Ver» de una película (una serie abre su ficha).
    let watch: (Suggestion) -> Void
    @State private var index = 0
    @Environment(\.titleName) private var titleName
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let shown = Array(items.prefix(DS.Entrada.bandCount))
        if let current = shown.indices.contains(index) ? shown[index] : shown.first {
            VStack(alignment: .leading, spacing: DS.Space.s4) {
                DSSectionHead(title: title, eyebrow: eyebrow)
                hero(current)
                // Los cinco llenan el ancho (Fernando, 3 dic 2026: «solamente aparecen 1, 2, 3, 4, 5 abajo, no se llena todo»).
                HStack(spacing: DS.Space.s2) {
                    ForEach(Array(shown.enumerated()), id: \.element.id) { i, s in
                        Button { index = i } label: {
                            PosterView(url: s.poster, title: titleName(s.title, id: s.imdb, kind: s.kind)).accessibilityHidden(true)
                                .frame(maxWidth: .infinity)
                                .entradaEdge()
                                .opacity(i == index ? 1 : DS.Opacity.dimmed)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(Text(verbatim: titleName(s.title, id: s.imdb, kind: s.kind)))
                        .accessibilityAddTraits(i == index ? .isSelected : [])
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(DS.Space.gutter)
            .padding(.vertical, DS.Entrada.bandFadeRoom)   // FR-A: el aire donde se desvanece, sin tapar el contenido
            .onArt()   // la banda siempre es oscura: letras claras también con la app en claro
            .background {
                // La atmósfera: la misma película, borrosa y oscura. El velo es suave y lo pone la pieza del velo.
                ZStack {
                    PosterView(url: current.wide, title: "", aspect: nil, decorative: true).blur(radius: DS.Entrada.bandBlur)
                    ArtVeil(kind: .full, strength: .deep)
                }
                .clipped()
                // FR-A (Fernando, 3 dic 2026): la orilla de arriba y la de abajo se desvanecen en la página, como bajar a una
                // sala de cine; antes era un bloque de orillas duras que partía la página en dos.
                .verticalFade(DS.Entrada.bandFade)
                .accessibilityHidden(true)
            }
            .animation(DS.Motion.base(reduceMotion), value: index)
            .dsFeedback(.selection, trigger: index)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("atmosphere-band")
        }
    }

    private var watchLabel: some View { Label { Text("Ver ahora") } icon: { Image(systemName: "play.fill") }.frame(maxWidth: .infinity) }

    private func hero(_ s: Suggestion) -> some View {
        let name = titleName(s.title, id: s.imdb, kind: s.kind)
        return VStack(alignment: .leading, spacing: DS.Space.s2) {
            TitleNavigationLink(route: s.route) {
                ZStack(alignment: .bottomLeading) {
                    PosterView(url: s.wide, title: name, aspect: DS.Poster.stillAspect, fallback: s.poster).accessibilityHidden(true)
                    ArtVeil(kind: .bottom, at: 0.5, strength: .soft)
                    TitleLogo(url: titleName.logo(s.logo, for: s.title, id: s.imdb, kind: s.kind), title: name)
                        .frame(maxWidth: DS.Entrada.landscapeWidth * DS.Entrada.logoWidthShare, maxHeight: DS.Entrada.logoHeight, alignment: .bottomLeading)
                        .onArt()   // sin logo, el nombre va claro sobre el arte
                        .padding(DS.Space.s2)
                }
                .clipShape(RoundedRectangle(cornerRadius: DS.Radius.md, style: .continuous))
                .entradaEdge()
                .id(s.id)
                .transition(.opacity)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(verbatim: name))
            HStack(spacing: DS.Space.s2) {
                Group {
                    if s.kind == "movie" { Button { watch(s) } label: { watchLabel } }
                    else { TitleNavigationLink(route: s.route) { watchLabel } }
                }
                .dsPrimaryButton().dsControlSize(.regular)
                .accessibilityIdentifier("band-watch")
            }
        }
        // El marco con los colores de la que está al frente (cambia con ella): esta noche se siente como un plan, no otra fila.
        .artFrame(s.wide)
    }
}

/// EN5: «Llega pronto». Un póster como el de cualquier fila (Fernando, 3 dic 2026: «me gustaría que fueran pósters, no la
/// imagen esta horizontal»); la campana en la esquina del póster (se prende en turquesa cuando ya te avisamos) y, abajo, el
/// nombre y la fecha en un solo renglón: «12 dic · en 9 días».
struct ComingSoonEntry: View {
    let release: UpcomingRelease
    let reminded: Bool
    let toggle: () -> Void
    @Environment(\.locale) private var locale
    @Environment(\.titleName) private var titleName
    @Environment(AppEnvironment.self) private var env
    @State private var route: TitleRoute?

    var body: some View {
        let language = locale.language.languageCode?.identifier ?? "es"
        let days = release.daysLeft()
        let name = titleName(release.title, id: nil, kind: "movie")
        VStack(alignment: .leading, spacing: DS.Space.s1) {
            Group {
                // Picarlo abre su ficha (Fernando, 3 dic 2026: «que cuando le piques al contenido te mande a su página»).
                if let route { TitleNavigationLink(route: route) { poster(name) }.buttonStyle(.plain) } else { poster(name) }
            }
                .overlay(alignment: .topTrailing) {
                    // Pedido, la campana se llena y se prende en turquesa y da un saltito: se sabe que sí te vamos a avisar.
                    DSIconButton(symbol: reminded ? "bell.fill" : "bell", label: reminded ? "Te aviso ese día" : "Avísame",
                                 size: .small, kick: reminded ? 1 : 0, tint: reminded ? DS.eyebrow : nil, action: toggle)
                        .padding(DS.Space.s1)
                        .accessibilityIdentifier("coming-remind")
                }
            Text(verbatim: name).recipe(.label).lineLimit(1)
            Text(verbatim: Self.when(release.date, days: days, language: language)).recipe(.data, color: reminded ? DS.eyebrow : DS.textMuted).lineLimit(1)
        }
        .frame(width: DS.Poster.railWidth)
        .task(id: release.tmdbID) {
            // Su ficha se abre por IMDb: TMDB lo dice una vez y ya.
            guard route == nil else { return }
            do {
                if let imdb = try await env.services.tmdb.details(kind: "movie", tmdbID: release.tmdbID).imdb {
                    route = TitleRoute(kind: "movie", metaID: imdb, title: release.title, poster: release.poster)
                }
            } catch { /* sin red: el póster no abre nada todavía */ }
        }
    }

    private func poster(_ name: String) -> some View {
        PosterView(url: release.poster, title: name, fallback: release.backdrop).accessibilityHidden(true)
            .clipShape(RoundedRectangle(cornerRadius: DS.Radius.md, style: .continuous))
            .entradaEdge()
    }

    /// «12 dic · en 9 días» («mañana», «hoy»): la fecha y cuánto falta, en un renglón.
    static func when(_ date: Date, days: Int, language: String) -> String {
        let day = Strings.date(date, .dayMonthShort, language: language)
        let left = switch days {
        case ...0: Strings.tr("hoy", language: language)
        case 1: Strings.tr("mañana", language: language)
        default: String(format: Strings.tr("en %lld días", language: language), days)
        }
        return "\(day) · \(left)"
    }
}

import SwiftUI
import OrbitalCore

/// MO-A (Fernando, 3 dic 2026: «nos faltan más entradas que se sientan distintas… nostalgia de tu niñez, aquí te pongo las
/// películas viejitas de Disney y con un marco personalizado»): un «momento» en Inicio. Uno a la vez, cada uno bien hecho,
/// dentro del marco de recuerdo (`artFrame(.keepsake)`) con los colores de su primera película. Para sumar otro momento
/// basta agregarlo a `Moment.all`.
struct Moment: Identifiable {
    let id: String
    let eyebrow: LocalizedStringKey
    let heading: LocalizedStringKey
    /// (IMDb, nombre, año), en orden.
    let titles: [(String, String, Int)]

    @MainActor static let all: [Moment] = [
        Moment(id: "disney-childhood", eyebrow: "Tu infancia", heading: "Los clásicos de Disney", titles: [
            ("tt0097757", "La sirenita", 1989), ("tt0101414", "La bella y la bestia", 1991), ("tt0103639", "Aladdín", 1992),
            ("tt0110357", "El rey león", 1994), ("tt0114709", "Toy Story", 1995), ("tt0114148", "Pocahontas", 1995),
            ("tt0116583", "El jorobado de Notre Dame", 1996), ("tt0119282", "Hércules", 1997), ("tt0120762", "Mulán", 1998),
            ("tt0120855", "Tarzán", 1999),
        ]),
    ]

    /// El de hoy: cambia cada semana ISO entre los que hay (la misma cuenta que la TV, `Motor.isoWeek`).
    @MainActor static func current(week: Int = Motor.isoWeek(AppEnvironment.shared.services.now())) -> Moment? {
        all.isEmpty ? nil : all[week % all.count]
    }

    /// «1989–1999».
    var span: String {
        let years = titles.map(\.2)
        guard let a = years.min(), let b = years.max() else { return "" }
        return a == b ? String(a) : "\(a)–\(b)"
    }
}

struct HomeMoment: View {
    @Environment(\.titleName) private var titleName
    var moment: Moment? = Moment.current()
    /// Al verse: lo anota como impresión «moment» (como la TV), para que canse en el siguiente turno.
    var onShown: ([String]) -> Void = { _ in }

    var body: some View {
        if let moment, let first = moment.titles.first {
            // CR-3: el título afuera del marco, como la saga (la misma familia); adentro, solo los pósters.
            VStack(alignment: .leading, spacing: DS.Layout.titleToContent) {
                DSSectionHead(title: Text(moment.heading), trailing: Text(verbatim: moment.span).monospacedDigit(), eyebrow: Text(moment.eyebrow), quiet: true)
                    .padding(.horizontal, DS.Space.gutter)
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(alignment: .top, spacing: DS.Space.s2) {
                        ForEach(moment.titles, id: \.0) { imdb, title, year in
                            let name = titleName(title, id: imdb, kind: "movie")
                            let poster = String(format: ForYou.metahubPoster, imdb)
                            TitleNavigationLink(route: TitleRoute(kind: "movie", metaID: imdb, title: name, poster: poster)) {
                                VStack(alignment: .leading, spacing: DS.Space.s1) {
                                    PosterView(url: poster, title: name).accessibilityHidden(true)
                                        .clipShape(RoundedRectangle(cornerRadius: DS.Radius.card, style: .continuous))
                                        .entradaEdge(radius: DS.Radius.card)
                                    // EN-4A (7 dic 2026, como la TV): el nombre siempre en dos renglones, así los años quedan al ras.
                                    Text(verbatim: name).recipe(.caption, color: DS.text).lineLimit(2, reservesSpace: true)
                                    Text(verbatim: String(year)).recipe(.data, color: DS.textMuted)
                                }
                                .frame(width: DS.Entrada.momentPoster)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(Text(verbatim: "\(name), \(year)"))
                        }
                    }
                    .scrollTargetLayout()
                }
                .scrollTargetBehavior(.viewAligned)
                // EN-4A: el último póster se desvanece dentro del marco (invita a deslizar).
                .mask(LinearGradient(stops: [.init(color: .black, location: 0), .init(color: .black, location: 1 - DS.Entrada.momentFade),
                                             .init(color: .clear, location: 1)], startPoint: .leading, endPoint: .trailing))
                .rowEdge(.inCard)
                .pagingArrows()   // C4: ‹ › con el puntero
                .onArt()
                .artFrame(String(format: ForYou.metahubBackground, first.0), style: .keepsake)
                .clipShape(RoundedRectangle(cornerRadius: DS.ArtFrame.radius, style: .continuous))
                .padding(.horizontal, DS.Space.gutter)
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("home-moment")
            .onAppear { onShown(moment.titles.map(\.0)) }
        }
    }
}

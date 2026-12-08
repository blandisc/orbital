import SwiftUI
import OrbitalCore
import OrbitalModels

/// «Tu año» (Ajustes, bajo tu perfil): lo que viste este año según tu historial de Trakt — horas, racha más larga, tu
/// género, el mapa de calor día por día (películas, series o las dos) y lo que más viste.
struct YearView: View {
    @Environment(\.titleName) var titleName
    /// «Miércoles, 28 de octubre» / «Wednesday, October 28»: solo la primera letra en mayúscula (`capitalized` ponía «De Octubre»).
    static func dayTitle(_ day: Date, _ locale: Locale) -> String {
        let text = day.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(locale))
        return text.prefix(1).uppercased(with: locale) + text.dropFirst()
    }
    @Environment(AppEnvironment.self) private var env
    /// El año lo trae el modelo (antes, esta vista le pedía a Para ti directo).
    @State private var observer: ModelObserver<YearReviewModel> = {
        #if DEBUG
        if Demo.isOn { return ModelObserver(YearReviewModel(AppEnvironment.shared.services, preset: Demo.yearInReview)) }
        #endif
        return ModelObserver(YearReviewModel(AppEnvironment.shared.services))
    }()
    private var review: YearInReview? { observer.model.review }
    private var loading: Bool { observer.model.loading }
    /// El día que tocaste en el mapa (al abrir: el último con algo visto).
    @State private var selectedDay: Date?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DS.Layout.betweenSections) {
                if let r = review {
                    HStack(spacing: DS.Space.s2) {
                        stat(Text(verbatim: "\(r.hours) h"), Text("vistas"))
                        stat(r.longestStreak == 1 ? Text("1 día") : Text("\(r.longestStreak) días"), Text("racha más larga"))
                        stat(Text(verbatim: genreName(r.topGenre)), Text("tu género"))
                    }
                    VStack(alignment: .leading, spacing: DS.Layout.titleToContent) {
                        // La cuenta bajo el título, no a su lado: a la derecha se cortaba («272 episodi…», revisión 2 del 11 nov).
                        VStack(alignment: .leading, spacing: DS.Space.s1) {
                            DSSectionHead(title: Text("Día por día"), level: .section, symbol: "calendar")
                            Text("\(r.movies == 1 ? Text("1 película") : Text("\(r.movies) películas")) · \(r.episodes == 1 ? Text("1 episodio") : Text("\(r.episodes) episodios"))").recipe(.footnote, color: DS.textMuted)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        heatMap(r)   // abre en lo de hoy, con semanas enteras (`DSWeekStrip`)
                        HStack(spacing: DS.Space.s4) {
                            legend(DS.YearMap.movies, Text("Películas")); legend(DS.YearMap.series, Text("Series")); legend(DS.YearMap.both, Text("Las dos"))
                        }
                        dayDetail(r)
                    }
                    .padding(DS.Space.s4)
                    .dsCard(.card)
                    if !r.top.isEmpty {
                        VStack(alignment: .leading, spacing: DS.Layout.titleToContent) {
                            DSSectionHead(title: "Lo que más viste", level: .section, symbol: "flame")
                            ScrollView(.horizontal, showsIndicators: false) {
                                LazyHStack(alignment: .top, spacing: DS.Space.s2) {
                                    ForEach(r.top) { t in
                                        TitleLink(route: TitleRoute(kind: t.kind, metaID: t.imdb, title: t.title, poster: String(format: ForYou.metahubPoster, t.imdb)),
                                                  detail: t.kind == "movie" ? Text("Película") : t.plays == 1 ? Text("1 episodio") : Text("\(t.plays) episodios"))
                                    }
                                }
                            }
                            .rowEdge(.bleeds)   // lo que crece al picarlo (o al dejarlo apretado) no se corta en la orilla del listón
                            .pagingArrows()   // C4: ‹ › con el puntero
                            .padding(.horizontal, -DS.Space.gutter).contentMargins(.horizontal, DS.Space.gutter, for: .scrollContent)
                        }
                    }
                } else if loading {
                    DSLoadingState()
                } else if observer.model.failed {
                    DSErrorState(offline: !env.isOnline) { Task { await observer.model.load() } }
                } else {
                    DSEmptyState(symbol: "calendar", title: Text("Conecta Trakt"), message: Text("Conecta Trakt (en tu Orbital o en Ajustes) para ver tu año."))
                }
            }
            .padding(.horizontal, DS.Space.gutter).padding(.vertical, DS.Space.s4).padding(.bottom, DS.Layout.screenBottom)
        }
        .background(Backdrop())
        .dsInlineTitle(Text("Tu \(String(review?.year ?? Calendar.current.component(.year, from: Date())))"))
        .task {
            await observer.model.load()
            if selectedDay == nil { selectedDay = observer.model.lastDay }
        }
    }

    private func stat(_ value: Text, _ label: Text) -> some View {
        VStack(alignment: .leading, spacing: DS.Space.s1) {
            value.recipe(.section).lineLimit(1).minimumScaleFactor(DS.Size.statScale)
            label.recipe(.caption)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(DS.Space.s2)
        .dsCard()
    }

    private func legend(_ color: Color, _ text: Text) -> some View {
        HStack(spacing: DS.Space.s1) {
            RoundedRectangle(cornerRadius: DS.YearMap.radius, style: .continuous).fill(color).frame(width: DS.WeekStrip.swatch, height: DS.WeekStrip.swatch)
            text.recipe(.caption)
        }
    }

    /// Una columna por semana (de lunes a domingo), del 1 de enero a hoy, en un `DSWeekStrip` (abre en lo de hoy).
    private func heatMap(_ r: YearInReview) -> some View {
        let cal: Calendar = { var c = Calendar.current; c.firstWeekday = 2; return c }()
        let today = cal.startOfDay(for: Date())
        let start = cal.date(from: DateComponents(year: r.year, month: 1, day: 1)) ?? today
        let firstWeekday = (cal.component(.weekday, from: start) + 5) % 7   // lunes = 0
        let days = (cal.dateComponents([.day], from: start, to: today).day ?? 0) + 1
        let weeks = (firstWeekday + days + 6) / 7
        let locale = env.uiLocale
        let monday = { (w: Int) in cal.date(byAdding: .day, value: w * 7 - firstWeekday, to: start) ?? start }
        // La tarjeta lleva su relleno dentro de los márgenes de la pantalla.
        return DSWeekStrip(weeks: weeks, available: WindowMetrics.column.width - 2 * (DS.Space.gutter + DS.Space.s4),
                           weekdays: DSWeekStrip<EmptyView>.weekdayLetters(locale: locale),
                           label: { DSWeekStrip<EmptyView>.monthLabel(monday($0), calendar: cal, locale: locale) }) { w, d, _ in
            let offset = w * 7 + d - firstWeekday
            let day = cal.date(byAdding: .day, value: offset, to: start) ?? start
            let inside = offset >= 0 && day <= today
            RoundedRectangle(cornerRadius: DS.YearMap.radius, style: .continuous)
                .fill(inside ? color(r.days[day]) : Color.clear)
                .overlay { if day == today { DSWeekStripToday() } }
                .dsSelectionRing(inside && selectedDay.map { cal.isDate(day, inSameDayAs: $0) } == true, radius: DS.YearMap.radius, width: DS.YearMap.ring)
                .contentShape(Rectangle())
                .onTapGesture { if inside { selectedDay = day } }
        }
        .dsFeedback(.selection, trigger: selectedDay)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(r.days.count == 1 ? Text("1 día con algo visto") : Text("\(r.days.count) días con algo visto"))
        .accessibilityHint(Text("Desliza hacia arriba o abajo para ir de un día con algo visto a otro"))
        .accessibilityAdjustableAction { direction in step(r, forward: direction == .increment) }
    }

    /// Al día con algo visto anterior o siguiente.
    private func step(_ r: YearInReview, forward: Bool) {
        let days = r.plays.keys.sorted()
        guard !days.isEmpty else { return }
        guard let current = selectedDay else { selectedDay = days.last; return }
        selectedDay = forward ? days.first { $0 > current } ?? current : days.last { $0 < current } ?? current
    }

    /// Lo que viste el día elegido: cada título una vez (con sus episodios de ese día), y flechas para ir al día anterior o
    /// siguiente con algo visto.
    @ViewBuilder private func dayDetail(_ r: YearInReview) -> some View {
        if let day = selectedDay {
            let plays = r.plays[Calendar.current.startOfDay(for: day)] ?? []
            VStack(alignment: .leading, spacing: DS.Space.s2) {
                HStack {
                    Text(verbatim: Self.dayTitle(day, env.uiLocale)).recipe(.cardTitle)   // en el idioma de la app
                    Spacer()
                    DSIconButton(symbol: "chevron.left", label: "Día anterior con algo visto", size: .regular, steady: true) { step(r, forward: false) }
                    DSIconButton(symbol: "chevron.right", label: "Día siguiente con algo visto", size: .regular, steady: true) { step(r, forward: true) }
                }
                if plays.isEmpty {
                    Text("Ese día no viste nada.").recipe(.footnote)
                } else {
                    ForEach(WatchingDay.groups(plays, language: env.services.appSettings.uiLanguage), id: \.imdb) { g in
                        TitleNavigationLink(route: TitleRoute(kind: g.kind, metaID: g.imdb, title: g.title, poster: String(format: ForYou.metahubPoster, g.imdb))) {
                            HStack(spacing: DS.Space.s2) {
                                PosterView(url: String(format: ForYou.metahubPoster, g.imdb), title: titleName(g.title, id: g.imdb, kind: g.kind)).frame(width: DS.YearMap.dayPoster)
                                VStack(alignment: .leading, spacing: DS.Space.s1) {
                                    Text(verbatim: titleName(g.title, id: g.imdb, kind: g.kind)).recipe(.cardTitle).lineLimit(1)
                                    Text(verbatim: g.detail).recipe(.footnote).lineLimit(2)
                                }
                                Spacer(minLength: 0)
                                Image(systemName: "chevron.right").foregroundStyle(DS.textMuted)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(.top, DS.Space.s2)
            .animation(nil, value: selectedDay)
        }
    }

    private func color(_ day: YearInReview.Day?) -> Color {
        switch day { case .movies?: DS.YearMap.movies; case .series?: DS.YearMap.series; case .both?: DS.YearMap.both; case nil: DS.fill }
    }

    private func genreName(_ trakt: String?) -> String {
        guard let trakt else { return "—" }
        let map = ["science-fiction": "Sci-Fi", "drama": "Drama", "comedy": "Comedy", "action": "Action", "thriller": "Thriller", "horror": "Horror",
                   "romance": "Romance", "animation": "Animation", "crime": "Crime", "documentary": "Documentary", "fantasy": "Fantasy", "adventure": "Adventure"]
        let english = map[trakt] ?? trakt.capitalized
        return Vocabulary.genres([english], language: env.services.appSettings.uiLanguage).first ?? english
    }
}

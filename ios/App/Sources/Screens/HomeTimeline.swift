import SwiftUI
import OrbitalCore
import OrbitalModels

/// «Lo nuevo de lo tuyo» (Inicio, docs/producto/inicio-benchmark/): lo que ya salió de tus series en los últimos días y lo
/// que viene, en una sola línea de tiempo con la píldora «Hoy» entre los dos (por hora: lo de hoy más tarde va después). Cada serie
/// una vez por lado. Lo que ya salió va con su punto turquesa (`DS.fresh`) junto al día; lo que viene, apagado pero legible. Abre en HOY (lo de antes a la izquierda). El calendario del mes
/// completo, en el botón del encabezado.
struct ReleaseTimeline: View {
    @Environment(\.titleName) var titleName
    let airings: [Airing]
    let onOpen: (TitleRoute) -> Void
    let onCalendar: () -> Void
    /// En el panel del tablero (MI2), sin margen propio: el panel ya trae el suyo.
    var inset: CGFloat?
    @Environment(AppEnvironment.self) private var env
    @Environment(\.dynamicTypeSize) private var typeSize
    /// Con letra grande la tarjeta crece con su texto (revisión 2: «Severa…», «8:00 p…» cortados), hasta `maxGrowth`.
    @ScaledMetric(relativeTo: .footnote) private var scaledWidth = DS.HomeTimeline.width
    @ScaledMetric(relativeTo: .caption) private var scaledLabelRow = DS.HomeTimeline.labelRow
    /// C5: con espacio y en su fila (no en el panel del tablero), del ancho de un póster de las tiras.
    private var cardWidth: CGFloat {
        let base = min(scaledWidth, DS.HomeTimeline.width * DS.HomeTimeline.maxGrowth)
        return WindowMetrics.roomy && inset == nil ? max(base, DS.Poster.railWidth) : base
    }

    var body: some View {
        // Cada minuto: lo que sale hoy a las 21:00 pasa a «Nuevo» a esa hora, y a medianoche «Hoy» se vuelve «Ayer».
        TimelineView(.everyMinute) { context in line(now: context.date) }
    }

    private func line(now: Date) -> some View {
        // Una misma serie puede tener un estreno reciente y otro por venir.
        let airings = HomeModel.onePerSeries(airings, now: now)
        let nowIndex = HomeModel.nowIndex(in: airings, now: now)
        let start = CGFloat(max(0, nowIndex - 1)) * (cardWidth + DS.Space.s2) - (inset ?? DS.Space.gutter)
        return VStack(alignment: .leading, spacing: DS.Space.s2) {
            // Con letra de accesibilidad el mes baja bajo el título (al lado no cabía y se salía de la pantalla).
            let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: DS.Space.s2))
                                                      : AnyLayout(HStackLayout(alignment: .sectionTitle))
            layout {
                DSSectionHead(title: Text("Lo nuevo de lo tuyo"), eyebrow: Text("Disponible y lo que viene"))
                if !typeSize.isAccessibilitySize { Spacer(minLength: DS.Space.s2) }
                // El calendario es un ícono redondo, como el «+» de Canales (Fernando, 2 nov 2026, B3: sin la cápsula «Noviembre»;
                // el mes ya se ve al abrirlo).
                DSIconButton(symbol: "calendar", label: "Calendario del mes", size: .selector, action: onCalendar)   // SZ1: del tamaño de los demás selectores
                    .alignmentGuide(.sectionTitle) { $0[VerticalAlignment.center] }
                    .accessibilityIdentifier("release-calendar")
            }
            .padding(.horizontal, inset ?? DS.Space.gutter)
            Group {
                ScrollView(.horizontal, showsIndicators: false) {
                    // En el panel del tablero, una fila simple (no perezosa): el panel la mide con `ViewThatFits` y una fila
                    // perezosa medida así se volvía a acomodar sin parar (Inicio quieto gastaba un núcleo entero en la Mac,
                    // 22 nov 2026).
                    if inset == nil {
                        LazyHStack(alignment: .top, spacing: DS.Space.s2) { items(airings, nowIndex: nowIndex, now: now) }.scrollTargetLayout()
                    } else {
                        HStack(alignment: .top, spacing: DS.Space.s2) { items(airings, nowIndex: nowIndex, now: now) }.scrollTargetLayout()
                    }
                }
                // Suelta, llega a la orilla de la pantalla; en el panel, nada se sale de sus lados.
                .rowEdge(inset == nil ? .bleeds : .inCard)
                .contentMargins(.horizontal, inset ?? DS.Space.gutter, for: .scrollContent)
                .scrollTargetBehavior(.viewAligned)
                .pagingArrows(position: $position)   // Una sola posición para las flechas y la apertura en Hoy.
                // Esperar a que la fila tenga ancho real. Una posición por ID se perdía al medir las dos listas.
                .onScrollGeometryChange(for: CGFloat.self) { $0.contentSize.width } action: { _, width in
                    if !movedByUser && width > 0 { position.scrollTo(x: start) }
                }
                .onScrollPhaseChange { _, phase in
                    if phase == .interacting { movedByUser = true }
                }
                .onChange(of: start, initial: true) { _, entry in
                    if !movedByUser { position.scrollTo(x: entry) }
                }
                .onAppear {
                    guard !Self.settled, !reduceMotion else { return }
                    Self.settled = true
                    pulse += 1   // la marca de hoy late una vez, la primera vez en la sesión
                }
            }
        }
    }

    @ViewBuilder private func items(_ airings: [Airing], nowIndex: Int, now: Date) -> some View {
        // Una vista por identificador para que el ancla de apertura mida también la marca de hoy.
        ForEach(airings.prefix(nowIndex)) { a in
            card(a, moment: a.moment(now: now), aired: true).id(a.id)
        }
        todayMark.id(Self.today)
        ForEach(airings.dropFirst(nowIndex)) { a in
            card(a, moment: a.moment(now: now), aired: false).id(a.id)
        }
    }

    @State private var position = ScrollPosition(edge: .leading)
    @State private var movedByUser = false
    private static let today = "hoy"
    /// Ya se deslizó hasta HOY en esta sesión.
    @MainActor private static var settled = false
    @State private var pulse = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// La marca de hoy: una línea delgada con «Hoy» arriba.
    private var todayMark: some View {
        VStack(spacing: DS.Space.s1) {
            DSBadge(text: "Hoy", tone: .fresh)
                .keyframeAnimator(initialValue: CGFloat(1), trigger: pulse) { badge, scale in badge.scaleEffect(scale) } keyframes: { _ in
                    SpringKeyframe(DS.HomeTimeline.pulseScale, duration: DesignTokens.Motion.base)
                    SpringKeyframe(1, duration: DesignTokens.Motion.slow)
                }
            Capsule().fill(LinearGradient(colors: [DS.fresh, .clear], startPoint: .top, endPoint: .bottom))
                .frame(width: DS.HomeTimeline.markLine)
                .frame(maxHeight: .infinity)
        }
        .frame(height: cardWidth / DS.Poster.aspect + scaledLabelRow)
        .accessibilityHidden(true)
    }

    private func card(_ a: Airing, moment: ReleaseMoment, aired: Bool) -> some View {
        let soon = moment.isSoon
        let episode = a.episodeLabel(env.services.episodeLabel)
        return Button { onOpen(a.series.route) } label: {
            VStack(alignment: .leading, spacing: DS.Space.s2) {
                HStack(spacing: DS.Space.s1) {
                    Circle().fill(soon ? DS.ink500 : DS.fresh).frame(width: DS.HomeTimeline.dot, height: DS.HomeTimeline.dot)
                    when(a, aired: aired).recipe(.badge, color: soon ? DS.textMuted : DS.text).lineLimit(1).minimumScaleFactor(DS.HomeTimeline.labelShrink)
                }
                .frame(minHeight: scaledLabelRow, alignment: .leading)
                PosterView(url: a.series.poster, title: titleName(a.series.title, id: a.series.imdb, kind: "series"))
                    // EN-3A (7 dic 2026): lo de hoy no lleva «Nuevo» ni punto: «Nuevo» es solo para lo que llega (entra al Top
                    // 10, llega a tu OneDrive); «Hoy» es una fecha y ya lo dice la píldora del hilo. Nada encima del arte.
                    // Sin «en 3 días» encima del póster: la línea de arriba ya dice el día («Miércoles») y la placa tapaba media
                    // portada (Fernando, 22 nov 2026: «el texto en 3 días se ve muy grande»).
                    .opacity(soon ? DS.Opacity.dimmed : 1)
                VStack(alignment: .leading, spacing: 0) {
                    Text(verbatim: titleName(a.series.title, id: a.series.imdb, kind: "series")).recipe(.label).lineLimit(typeSize.isAccessibilitySize ? 2 : 1)   // uno: en dos el pie se salía del panel (vuelta final, 10 dic 2026)
                    Text(verbatim: episode).recipe(.caption, color: DS.textMuted).lineLimit(1)
                }
            }
            .frame(width: cardWidth)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
    }

    /// «Ayer», «Mañana» o el día de la semana. Lo de hoy dice su hora («21:00»): «Hoy» ya lo dice la marca de la línea, y
    /// repetido en cada tarjeta sobraba (I13, revisión del 10 nov). Sin hora conocida (medianoche o de madrugada), «Hoy»: antes
    /// quedaba en blanco y parecía que no tenía fecha (Fernando, 25 nov 2026, con El Señor de los Anillos).
    private func when(_ a: Airing, aired: Bool) -> Text {
        let calendar = Calendar.current
        if calendar.isDateInToday(a.day) {
            let parts = calendar.dateComponents([.hour, .minute], from: a.aired)
            // Sin hora y ya salido, junto a la marca «Hoy» decía «Hoy» otra vez (Mac, 10 dic 2026): «Disponible» (la frase coloquial
            // de estreno no se usa en ninguna parte desde el 26 nov; ReleaseAlertsTests).
            guard !a.atDawn, calendar.isDateInToday(a.aired), parts.hour != 0 || parts.minute != 0 else { return aired ? Text("Disponible") : Text("Hoy") }
            return Text(verbatim: Strings.date(a.aired, .time, language: env.services.appSettings.uiLanguage))
        }
        return calendar.isDateInYesterday(a.day) ? Text("Ayer") : dayName(a.day, locale: env.uiLocale)
    }
}

/// «Hoy», «Mañana» o el día de la semana («Jueves»).
func dayName(_ day: Date, locale: Locale, calendar: Calendar = .current) -> Text {
    if calendar.isDateInToday(day) { return Text("Hoy") }
    if calendar.isDateInTomorrow(day) { return Text("Mañana") }
    return Text(verbatim: day.formatted(.dateTime.weekday(.wide).locale(locale)).capitalized(with: locale))
}

import SwiftUI
import OrbitalCore
import OrbitalModels

/// MO-A (Fernando, 3 dic 2026: «nos faltan más entradas que se sientan distintas… nostalgia de tu niñez, aquí te pongo las
/// películas viejitas de Disney y con un marco personalizado»): un «momento». Uno a la vez, cada uno bien hecho, dentro del
/// marco de recuerdo (`artFrame(.keepsake)`) con los colores de su primera película.
/// ME-A (7 dic 2026): ya no hay uno fijo. Los momentos se arman solos con lo tuyo y rotan con el motor (`Motor.pickMoment`,
/// la misma cuenta que la TV y `tests/fixtures/motor/momento.json`): uno por turno, nunca el del turno anterior y sin repetir
/// uno en dos semanas mientras haya otro. Disney es un candidato más.
struct Moment: Identifiable {
    let id: String
    let eyebrow: LocalizedStringKey
    let heading: LocalizedStringKey
    /// (IMDb, nombre, año), en orden.
    let titles: [(String, String, Int)]
    /// Lo de la derecha del título: el avance («12 de 100») o, sin él, los años.
    var progress: String?

    /// Uno armado con TMDB (MO-A dinámico) o el que mandó la TV: sus textos ya vienen hechos.
    init(id: String, eyebrowText eyebrow: String, headingText heading: String, titles: [(String, String, Int)], progress: String? = nil) {
        self.init(id: id, eyebrow: LocalizedStringKey(eyebrow), heading: LocalizedStringKey(heading), titles: titles, progress: progress)
    }

    init(id: String, eyebrow: LocalizedStringKey, heading: LocalizedStringKey, titles: [(String, String, Int)], progress: String? = nil) {
        self.id = id; self.eyebrow = eyebrow; self.heading = heading; self.titles = titles; self.progress = progress
    }

    /// El de la TV (`/api/foryou/moment`); Disney llega solo con su id. nil si no se puede pintar.
    @MainActor init?(console c: ConsoleMoment) {
        if c.titles.isEmpty, let own = Moment.all.first(where: { $0.id == c.id }) { self = own; return }
        guard !c.titles.isEmpty, let eyebrow = c.eyebrow, let heading = c.heading else { return nil }
        self.init(id: c.id, eyebrowText: eyebrow, headingText: heading, titles: c.titles.map { ($0.imdb, $0.title, $0.year) }, progress: c.progress)
    }

    @MainActor static let all: [Moment] = [
        Moment(id: "disney-childhood", eyebrow: "Tu infancia", heading: "Los clásicos de Disney", titles: [
            ("tt0097757", "La sirenita", 1989), ("tt0101414", "La bella y la bestia", 1991), ("tt0103639", "Aladdín", 1992),
            ("tt0110357", "El rey león", 1994), ("tt0114709", "Toy Story", 1995), ("tt0114148", "Pocahontas", 1995),
            ("tt0116583", "El jorobado de Notre Dame", 1996), ("tt0119282", "Hércules", 1997), ("tt0120762", "Mulán", 1998),
            ("tt0120855", "Tarzán", 1999),
        ]),
    ]

    /// «1989–1999».
    var span: String {
        let years = titles.map(\.2).filter { $0 > 0 }
        guard let a = years.min(), let b = years.max() else { return "" }
        return a == b ? String(a) : "\(a)–\(b)"
    }
}

/// ME-A: los momentos que se pueden armar ahora y el del turno. Uno para toda la app (`AppEnvironment.moments`).
@MainActor
@Observable
final class HomeMoments {
    static let shown = 10
    static let key = "momento:"
    private(set) var current: Moment? = Moment.all.first
    private(set) var turn: Motor.Turn?
    @ObservationIgnored private unowned let env: AppEnvironment
    @ObservationIgnored private var director: (day: Int, moment: Moment?)?

    init(_ env: AppEnvironment) { self.env = env }

    private var services: Services { env.services }
    private func now() -> Double { services.now().timeIntervalSince1970 }

    var secondsToTurnEnd: TimeInterval { max(0, (turn?.ends ?? 0) - now()) }

    /// Arma los candidatos (lo que haga falta de red queda guardado) y elige el del turno. Con TV, el que eligió la TV
    /// (`/api/foryou/moment`, Fernando, 7 dic 2026, 2A); si no contesta, el del iPhone.
    func load() async {
        let zone = Motor.zone()
        let turn = Motor.turn(of: now(), zone: zone)
        if services.orbital.isConfigured, let c = try? await services.forYouRemote.moment(), let m = Moment(console: c) {
            self.turn = turn
            if m.id != current?.id || m.titles.map(\.0) != current?.titles.map(\.0) { current = m }
            pool = nil
            return
        }
        let previousStart = Motor.turn(of: turn.start - 1, zone: zone).start
        let watched = await env.collections.knownWatchedIDs() ?? env.repisa.watched
        func unseen(_ items: [CanonCollection.Item]) -> [(String, String, Int)] {
            items.filter { !watched.contains($0.imdb) && $0.imdb.hasPrefix("tt") }.map { ($0.imdb, $0.title, $0.year ?? 0) }
        }
        var found: [String: Moment] = [:]
        if let disney = Moment.all.first { found[disney.id] = disney }
        // «Las que nunca fallan · Las mejores de la historia»: Sight & Sound sin lo visto. OE-A (8 dic 2026): opciones, no
        // conteo; lo que falta y el avance viven solo en Colecciones (como la TV, `entries.SIGHT_EYEBROW`).
        let sight = await env.repisa.listItems("sight-sound")
        let sightLeft = unseen(sight)
        if !sightLeft.isEmpty {
            found["sight-sound"] = Moment(id: "sight-sound", eyebrow: "Las que nunca fallan", heading: "Las mejores de la historia",
                                          titles: sightLeft)
        }
        // «Lo que veías a los 15 · Los 90»: solo si pusiste tu año (Ajustes › Tu perfil).
        if let decade = Motor.decade(birthYear: services.appSettings.birthYear) {
            let pool = unseen(await env.repisa.listItems("1001-peliculas")).filter { (decade..<decade + 10).contains($0.2) }
            if !pool.isEmpty {
                found["decade"] = Moment(id: "decade", eyebrow: "Lo que veías a los 15", heading: "\(Motor.decadeLabel(decade))",
                                         titles: pool)
            }
        }
        // «Domingo de clásico · Una de Cahiers»: solo domingos en la tarde.
        if Motor.sundayAfternoon(turn) {
            let cahiers = unseen(await env.repisa.listItems("cahiers"))
            if !cahiers.isEmpty {
                found["cahiers-sunday"] = Moment(id: "cahiers-sunday", eyebrow: "Domingo de clásico", heading: "Una de Cahiers",
                                                 titles: cahiers)
            }
        }
        // «Porque te gustó X · Más de <director>»: con TMDB, una vez al día.
        if director?.day != turn.day { director = (turn.day, await directorMoment(watched: watched)) }
        if let d = director?.moment { found[d.id] = d }

        // MO-A dinámico (2A): sin TV, el iPhone arma los de la TV (estudio × década, colecciones, género × década, «Hace N
        // años») con TMDB y tu Trakt, guardados 24 h; salen los que alcanzan, con sus títulos por el motor y por año.
        let built = await DynamicMoments.load(LiveMomentSources(tmdb: services.tmdb, trakt: services.trakt), store: services.caches,
                                              now: services.now())
        let extra = DynamicMoments.turnMoments(built, watched: watched, turn: turn.number,
                                               fatigue: services.forYou.impressions.fatigue(turnStart: turn.start))
        for m in extra where found[m.id] == nil {
            found[m.id] = Moment(id: m.id, eyebrowText: m.eyebrow, headingText: m.title, titles: m.titles.map { ($0.imdb ?? "", $0.title, $0.year ?? 0) })
        }
        let candidates = Motor.eligibleMoments(director: found["director"] != nil, sightSoundLeft: sightLeft.count,
                                               decade: found["decade"] != nil, cahiers: found["cahiers-sunday"] != nil,
                                               day: turn.day, slot: turn.slot, extra: extra.map(\.id).filter { $0 != "director" })
        // `-demo-moment <id>` (solo la demostración): ese momento si se pudo armar, para verlo sin esperar su turno.
        let forced = Demo.isOn ? Demo.value(after: "-demo-moment").flatMap { found[$0] != nil ? $0 : nil } : nil
        self.turn = turn
        pool = (found, forced.map { [$0] } ?? candidates, previousStart)
        let next = choose(taken: [])
        if next?.id != current?.id || next?.titles.map(\.0) != current?.titles.map(\.0) { current = next }
    }

    /// Los momentos armados (con todos sus títulos sin ver), los candidatos y el principio del turno anterior.
    @ObservationIgnored private var pool: (found: [String: Moment], candidates: [String], previousStart: Double)?

    /// Regla de Explorar (Fer, 8 dic 2026): el momento quita lo que ya enseñan las entradas de arriba (`taken`) antes de
    /// recortar a `shown`, y uno al que no le queda nada cede su lugar al siguiente (`Motor.pickMoment` con `filled`, como la
    /// TV, `entries.moment(taken:)`). Antes se recortaba primero y podía salir el título con la fila vacía.
    func choose(taken: Set<String>) -> Moment? {
        func trim(_ m: Moment) -> Moment {
            Moment(id: m.id, eyebrow: m.eyebrow, heading: m.heading, titles: Array(m.titles.filter { !taken.contains($0.0) }.prefix(Self.shown)),
                   progress: m.progress)
        }
        guard let pool, let turn else { return current.map(trim).flatMap { $0.titles.isEmpty ? nil : $0 } }
        let trimmed = pool.found.mapValues(trim)
        let filled = Set(trimmed.filter { !$0.value.titles.isEmpty }.keys)
        let pick = Motor.pickMoment(pool.candidates, turn: turn.number, turnStart: turn.start, previousStart: pool.previousStart,
                                    records: services.forYou.impressions.records(prefix: Self.key), filled: filled)
        return pick.flatMap { trimmed[$0] } ?? Moment.all.first.map(trim).flatMap { $0.titles.isEmpty ? nil : $0 }
    }

    /// Acabó el turno con la pantalla abierta: el momento del turno nuevo.
    func turnOver() async {
        guard let turn, now() >= turn.ends else { return }
        await load()
    }

    /// Se vio: el momento (para no repetirlo en dos semanas). Sus pósters los anota quien lo pinta (`onShown`).
    func noteShown(_ moment: Moment) {
        guard let turn else { return }
        let t = now()
        services.forYou.impressions.shown("moment", ids: [Self.key + moment.id], at: t, turnStart: turn.start,
                                          day: Motor.dayNumber(t, offset: Motor.zone()(t)))
    }

    private func directorMoment(watched: Set<String>) async -> Moment? {
        let tmdb = services.tmdb
        guard tmdb.configured else { return nil }
        let region = services.appSettings.region
        let recent = await services.forYou.recentSeeds().filter { $0.kind == "movie" }.prefix(Motor.seedsMax)
        var seen: [(title: String, directors: [String])] = [], ids: [String: Int] = [:]
        for entry in recent {
            guard let id = try? await tmdb.findID(imdb: entry.imdb, kind: "movie"),
                  let extras = try? await tmdb.extras(kind: "movie", tmdbID: id, region: region) else { continue }
            let crew = extras.crew.filter { $0.role == "Director" }
            for c in crew { ids[c.name] = c.personID }
            seen.append((entry.title, crew.map(\.name)))
        }
        guard let pick = Motor.directorOf(seen), let personID = ids[pick.director],
              let person = try? await tmdb.person(personID) else { return nil }
        var titles: [(String, String, Int)] = []
        for credit in person.credits where credit.kind == "movie" && credit.role == "Director" && titles.count < Self.shown {
            guard let details = try? await tmdb.details(kind: "movie", tmdbID: credit.tmdbID),
                  let imdb = details.imdb, !watched.contains(imdb) else { continue }
            titles.append((imdb, details.title, details.year ?? credit.year ?? 0))
        }
        guard !titles.isEmpty else { return nil }
        return Moment(id: "director", eyebrow: "Porque te gustó \(pick.because)", heading: "Más de \(pick.director)",
                      titles: titles.sorted { $0.2 < $1.2 })
    }
}

struct HomeMoment: View {
    @Environment(\.titleName) private var titleName
    @Environment(AppEnvironment.self) private var env
    /// Al verse: lo anota como impresión «moment» (como la TV), para que canse en el siguiente turno.
    var onShown: ([String]) -> Void = { _ in }

    var body: some View {
        let moments = env.moments
        let _ = moments.current   // se repinta cuando llega el del turno
        Group {
            if let moment = moments.choose(taken: env.repisa.exploreTaken), let first = moment.titles.first {
                // CR-3: el título afuera del marco, como la saga (la misma familia); adentro, solo los pósters.
                VStack(alignment: .leading, spacing: DS.Layout.titleToContent) {
                    DSSectionHead(title: Text(moment.heading), trailing: Text(verbatim: moment.progress ?? moment.span).monospacedDigit(),
                                  eyebrow: Text(moment.eyebrow), quiet: true)
                        .padding(.horizontal, DS.Space.gutter)
                    ScrollView(.horizontal, showsIndicators: false) {
                        LazyHStack(alignment: .top, spacing: DS.Space.s2) {
                            // OE-A: nunca una película que ya enseña una entrada de arriba (ya quitadas en `choose`).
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
                                        Text(verbatim: year > 0 ? String(year) : " ").recipe(.data, color: DS.textMuted)
                                    }
                                    .frame(width: DS.Entrada.momentPoster)
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel(Text(verbatim: year > 0 ? "\(name), \(year)" : name))
                            }
                        }
                        .scrollTargetLayout()
                    }
                    .scrollTargetBehavior(.viewAligned)
                    // El desvanecido solo avisa que hay más (7 dic 2026): lo pone `rowEdge` cuando la fila no cabe; si todas caben, nada.
                    .rowEdge(.inCard)
                    .pagingArrows()   // C4: ‹ › con el puntero
                    .onArt()
                    .artFrame(String(format: ForYou.metahubBackground, first.0), style: .keepsake)
                    .clipShape(RoundedRectangle(cornerRadius: DS.ArtFrame.radius, style: .continuous))
                    .padding(.horizontal, DS.Space.gutter)
                }
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("home-moment")
                .accessibilityValue(Text(verbatim: moment.id))
                .onAppear {
                    moments.noteShown(moment)
                    onShown(moment.titles.map(\.0))
                }
            }
        }
        .task { await moments.load() }
        // El turno cambia con la pantalla abierta (a las 12:00 y a las 19:00): el momento del turno nuevo sin salir.
        .task(id: moments.turn?.number) {
            guard moments.turn != nil else { return }
            do { try await Task.sleep(for: .seconds(moments.secondsToTurnEnd + 1)) } catch { return }
            await moments.turnOver()
        }
    }
}

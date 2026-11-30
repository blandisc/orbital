import Foundation
import OrbitalCore

/// El calendario de «Sale hoy»: lo que sale cada día del mes de las series que sigues (Trakt), para pintarlo por día.
@MainActor
public final class ReleaseCalendarModel: ObservableModel {
    /// El primer día del mes que se ve.
    public private(set) var month: Date { didSet { changed() } }
    public private(set) var days: [Date: [Airing]] = [:] { didSet { changed() } }
    public private(set) var loading = false { didSet { changed() } }
    public var selected: Date { didSet { changed() } }
    /// Trakt no contestó (o no hay red): el mes no está completo y se dice, en vez de enseñarlo como «no sale nada»
    /// (auditoría del 31 oct 2026). nil si llegó todo.
    public private(set) var problem: Degraded? { didSet { if oldValue != problem { changed() } } }
    /// FI-15 (24 nov 2026, igual que la TV): un mes sin estrenos busca el siguiente (hasta tres meses adelante) para ofrecer
    /// «Ir al próximo estreno (14 feb)». nil si el mes tiene algo o no se encontró.
    public private(set) var nextRelease: Date? { didSet { if oldValue != nextRelease { changed() } } }

    private let services: Services
    private let calendar: Calendar
    /// Trakt da hasta 31 días por pedido; el mes se pide en dos mitades (también así cabe el día de antes por la hora universal).
    static let half = 16

    public init(_ services: Services, calendar: Calendar = .current) {
        self.services = services
        self.calendar = calendar
        let today = calendar.startOfDay(for: services.now())
        month = calendar.date(from: calendar.dateComponents([.year, .month], from: today)) ?? today
        selected = today
        super.init()
    }

    public var today: Date { calendar.startOfDay(for: services.now()) }

    /// Los días del mes con sus huecos al principio (la semana empieza según tu región): nil es una casilla vacía.
    public var grid: [Date?] {
        guard let range = calendar.range(of: .day, in: .month, for: month) else { return [] }
        let weekday = calendar.component(.weekday, from: month)
        let leading = (weekday - calendar.firstWeekday + 7) % 7
        return Array(repeating: nil, count: leading) + range.compactMap { calendar.date(byAdding: .day, value: $0 - 1, to: month) }
    }

    public func airings(on day: Date) -> [Airing] { days[calendar.startOfDay(for: day)] ?? [] }

    /// El pedido más nuevo: uno viejo (el mes de antes, si cambiaste rápido) no pisa el mes que estás viendo (30 nov 2026).
    private var turn = 0

    public func load() async {
        turn += 1
        let mine = turn, asked = month
        loading = true
        defer { if mine == turn { loading = false } }
        let count = calendar.range(of: .day, in: .month, for: month)?.count ?? 30
        let skip = calendar.dateComponents([.day], from: today, to: month).day ?? 0
        let forYou = services.forYou, calendar = calendar
        async let first = Self.half(forYou, skip: skip, days: Self.half, calendar: calendar)
        async let second = Self.half(forYou, skip: skip + Self.half, days: count - Self.half, calendar: calendar)
        let firstHalf: Result<[Airing], Error> = await first   // cada espera en su línea (compilador de la CI, 31 oct 2026)
        let secondHalf: Result<[Airing], Error> = await second
        guard mine == turn, asked == month else { return }
        let failure: Error? = [firstHalf, secondHalf].lazy.compactMap { if case .failure(let e) = $0 { e } else { nil } }.first
        problem = failure.map { Degraded.classify($0, service: .trakt, online: services.isOnline()) }
        let all: [Airing] = ((try? firstHalf.get()) ?? []) + ((try? secondHalf.get()) ?? [])
        var grouped: [Date: [Airing]] = [:]
        for a in all { grouped[a.day, default: []].append(a) }
        days = grouped
        nextRelease = nil
        if grouped.isEmpty, failure == nil {
            let found = await findNext(after: skip + count)
            if mine == turn { nextRelease = found }
        }
    }

    /// El primer día con estreno después del mes, en tramos de 31 días (lo más que da Trakt por pedido).
    private func findNext(after skip: Int) async -> Date? {
        let start = max(skip, 0)
        for step in 0..<3 {
            guard case .success(let found) = await Self.half(services.forYou, skip: start + step * 31, days: 31, calendar: calendar) else { return nil }
            if let first = found.map(\.day).filter({ $0 >= today }).min() { return first }
        }
        return nil
    }

    /// Va al mes de un día y lo elige («Ir al próximo estreno»).
    public func jump(to day: Date) async {
        guard let first = calendar.date(from: calendar.dateComponents([.year, .month], from: day)) else { return }
        month = first
        days = [:]
        await load()
        if month == first { selected = calendar.startOfDay(for: day) }   // si ya cambiaste de mes, no te regresa
    }

    private nonisolated static func half(_ forYou: ForYou, skip: Int, days: Int, calendar: Calendar) async -> Result<[Airing], Error> {
        do { return .success(try await forYou.calendar(skip: skip, days: days, calendar: calendar)) } catch { return .failure(error) }
    }

    /// Otro mes (−1 el anterior, +1 el siguiente): se elige su primer día (o hoy, si es este mes).
    public func move(_ step: Int) async {
        guard let next = calendar.date(byAdding: .month, value: step, to: month) else { return }
        month = next
        selected = calendar.isDate(today, equalTo: next, toGranularity: .month) ? today : next
        days = [:]
        await load()
    }
}

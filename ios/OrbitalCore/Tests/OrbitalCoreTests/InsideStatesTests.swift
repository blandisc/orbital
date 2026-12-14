import Foundation
import Testing
@testable import OrbitalCore

struct InsideStatesTests {
    private let dir = URL(fileURLWithPath: "/juegos/emerald/estados", isDirectory: true)

    @Test func newestFirstAndOnlyMoments() {
        let files = ["1000.state", "1000.jpg", "3000.state", "2000.state", "notas.txt", "viejo.state"].map(dir.appendingPathComponent)
        let slots = InsideStates.slots(in: files)
        #expect(slots.map(\.state.lastPathComponent) == ["3000.state", "2000.state", "1000.state"])
        #expect(slots.first?.photo.lastPathComponent == "3000.jpg")
        #expect(slots.first?.date == Date(timeIntervalSince1970: 3))
    }

    /// MO-B: una colección de 12 por juego; la pausa enseña 3.
    @Test func keepsTheLastTwelve() {
        let files = (1...14).map { dir.appendingPathComponent("\($0)000.state") }
        let slots = InsideStates.slots(in: files)
        #expect(InsideStates.extra(slots).map(\.state.lastPathComponent) == ["2000.state", "1000.state"])
        #expect(InsideStates.full(Array(slots.prefix(12))))
        #expect(!InsideStates.full(Array(slots.prefix(11))))
        #expect(InsideStates.inPause == 3)
    }

    @Test func beforeReturnIsNotAMoment() {
        let files = [dir.appendingPathComponent("\(InsideStates.beforeReturn).state"), dir.appendingPathComponent("5000.state")]
        #expect(InsideStates.slots(in: files).map(\.state.lastPathComponent) == ["5000.state"])
    }

    @Test func nameRoundTrips() {
        let now = Date(timeIntervalSince1970: 1_796_000_000.25)
        let url = dir.appendingPathComponent(InsideStates.name(at: now) + ".state")
        #expect(InsideStates.slots(in: [url]).first?.date == now)
    }

    /// La fila de la pausa se completa con huecos hasta tres; con más momentos, ninguno (antes, rango al revés y cierre).
    @Test(arguments: [(0, 3), (1, 2), (3, 0), (4, 0), (12, 0), (13, 0)])
    func pauseGapsNeverGoNegative(count: Int, gaps: Int) {
        #expect(InsideStates.pauseGaps(count) == gaps)
    }
}

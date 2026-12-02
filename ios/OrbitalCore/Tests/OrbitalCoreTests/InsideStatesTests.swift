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

    @Test func keepsTheLastThree() {
        let files = (1...5).map { dir.appendingPathComponent("\($0)000.state") }
        let extra = InsideStates.extra(InsideStates.slots(in: files))
        #expect(extra.map(\.state.lastPathComponent) == ["2000.state", "1000.state"])
    }

    @Test func nameRoundTrips() {
        let now = Date(timeIntervalSince1970: 1_796_000_000.25)
        let url = dir.appendingPathComponent(InsideStates.name(at: now) + ".state")
        #expect(InsideStates.slots(in: [url]).first?.date == now)
    }
}

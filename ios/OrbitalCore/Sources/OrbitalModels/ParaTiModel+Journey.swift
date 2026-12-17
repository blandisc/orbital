import Foundation
import Observation
import OrbitalCore

/// Una sesión compartida entre el muro, la banda y la comparación. No se guarda el trayecto en disco.
@MainActor @Observable public final class ExplorationSession {
    public var journey: Motor.Journey?
    public private(set) var revision = 0
    var turn: Int?
    var blocked = Set<String>()
    public var finalists: [Suggestion] {
        guard let j = journey else { return [] }
        return j.finalists.filter { !j.skipped.contains($0) }.compactMap { j.titles[$0] }
    }
    public func clear() {
        journey = nil; turn = nil; blocked = []; revision += 1
    }
    func exclude(_ id: String) {
        blocked.insert(id); journey = nil; revision += 1
    }
}

extension ParaTiModel {
    public func shownInJourney(_ ids: [String], topic: String) {
        services.watch.journeySignals.show(ids, topic: topic, at: services.now().timeIntervalSince1970)
        noteShown("band", ids: ids)
    }
    private var skippedDates: [String: Double] {
        services.kv.decoded([String: Double].self, DecideModel.skipKey) ?? [:]
    }
    public func skipDiscovery(undo: Bool = false) {
        var dates = skippedDates
        if undo {
            guard exploration.journey?.canUndo == true else { return }
            exploration.journey?.undo()
            if let id = exploration.journey?.scene?.focus { dates.removeValue(forKey: id) }
        } else if let id = exploration.journey?.scene?.focus {
            dates[id] = services.now().timeIntervalSince1970
            exploration.journey?.skip()
        }
        services.kv.setEncoded(DecideModel.skipKey, dates)
    }

    public func prepareJourney(labels: [Motor.Theme], shelf: RepisaModel, collections: CollectionsModel) async {
        guard !isLoading, hasLoaded else { return }
        let session = exploration
        let turn = motorTurn.number, filter = kind, revision = session.revision
        let dismissed = await services.forYou.dismissedIDs()
        let watched = await collections.knownWatchedIDs() ?? collections.localWatchedIDs()
        guard !Task.isCancelled, revision == session.revision, turn == motorTurn.number, filter == kind else { return }
        let now = services.now()
        let skipped = Set(skippedDates.filter { now.timeIntervalSince1970 - $0.value < Motor.day }.keys)
        var blocked = motorWatched.union(watched).union(shelf.watched).union(dismissed).union(services.forYou.notOutYet())
        blocked.formUnion(session.blocked)
        if session.turn == turn, let existing = session.journey, existing.scene != nil || existing.canUndo,
           blocked.isDisjoint(with: existing.titles.keys),
           skipped.subtracting(existing.skipped).isDisjoint(with: existing.titles.keys) { return }
        blocked.formUnion(skipped)
        let shelves = visibleShelves.map { items(for: $0) }
        let similar = because?.items ?? []
        let interests = services.watch.journeySignals.summary(at: now.timeIntervalSince1970).interests
        let connected = labels.filter { interests.contains($0.id) }.flatMap(\.ids)
        let preferred = Set(similar.map(\.motorID)).union(watchlistKeys).union(connected)
        let all = similar + mosaic + newOnPlatforms + shelves.flatMap { $0 } + discoveryReserve
        let elsewhere = Set(shelves.flatMap { $0.prefix(3).map(\.motorID) }).union(platformsAway)
        let year = Calendar.current.component(.year, from: now)
        let groups = shelf.collections.filter { $0.family == .award || ["criterion", "top250"].contains($0.id) }, fatigue = motorFatigue
        let excluded = blocked
        async let pending = Motor.Journey(items: all, labels: labels, collections: groups, year: year, turn: turn,
                          kind: filter, excluded: excluded, affinity: preferred, avoided: elsewhere, fatigue: fatigue)
        let built = await pending
        guard !Task.isCancelled, revision == session.revision, turn == motorTurn.number, filter == kind else { return }
        session.turn = turn
        session.journey = built
    }
}

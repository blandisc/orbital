import Foundation
import os

/// Señales locales de la banda. No escriben historial ni viajan en las impresiones de la TV.
/// Se olvidan al cambiar de cuenta o de servicio y al terminar el proceso.
public final class JourneySignals: Sendable {
    private struct Entry: Sendable {
        let topic: String, shown: Double
        var opened: Double?, saved: Double?, started: Double?, video: String?
        var seconds = 0.0, reached = false, stopped = false
    }
    public struct Summary: Sendable {
        public var exposed = 0, opened = 0, saved = 0, started = 0, sustained = 0, earlyStops = 0, savedThenPlayed = 0
        public var firstPlayDelay: Double?
        public var interests = Set<String>()
    }
    private let entries = OSAllocatedUnfairLock(initialState: [String: Entry]())
    public init() {}
    public func reset() { entries.withLock { $0.removeAll() } }
    public func show(_ ids: [String], topic: String, at now: Double) {
        entries.withLock { rows in
            rows = rows.filter { now - $0.value.shown <= 7 * Motor.day }
            for id in ids {
                // Una nueva exposición vuelve a admitir aperturas sin borrar guardados ni reproducciones.
                if let row = rows[id], row.saved != nil || row.started != nil || now - (row.opened ?? row.shown) <= 1800 { continue }
                rows[id] = Entry(topic: topic, shown: now)
            }
        }
    }
    public func open(_ id: String, at now: Double) {
        entries.withLock { rows in
            guard let row = rows[id], now >= row.shown, now - row.shown <= 1800 || row.saved != nil else { return }
            rows[id]?.opened = now
        }
    }
    public func save(_ id: String, add: Bool, at now: Double) {
        entries.withLock { rows in
            guard let row = rows[id], !add || now - row.shown <= 1800 else { return }
            rows[id]?.saved = add ? now : nil
        }
    }
    public func record(_ e: ProgressEvent, stopped: Bool) {
        guard !e.channel, e.watched.isFinite, e.watched > 0 else { return }
        entries.withLock { rows in
            guard var row = rows[e.metaID], e.at >= row.shown, e.at - row.shown <= 7 * Motor.day,
                  row.video == nil || row.video == e.videoID else { return }
            if row.started == nil {
                guard let touch = row.opened ?? row.saved, e.at >= touch,
                      e.at - touch <= 1800 || row.saved != nil else { return }
                row.started = max(touch, e.at - e.watched)
                row.video = e.videoID
            }
            row.seconds += e.watched
            row.stopped = stopped
            if row.seconds >= 600 || (e.finished && e.duration > 0 && e.duration < 600 && row.seconds >= e.duration * 0.95) {
                row.reached = true
            }
            rows[e.metaID] = row
        }
    }
    public func summary(at now: Double) -> Summary {
        entries.withLock { rows in
            var result = Summary()
            for row in rows.values where now - row.shown <= 7 * Motor.day {
                result.exposed += 1
                if row.opened != nil { result.opened += 1 }
                if row.saved != nil { result.saved += 1 }
                if let start = row.started {
                    result.started += 1
                    result.firstPlayDelay = min(result.firstPlayDelay ?? .infinity, start - row.shown)
                    if let saved = row.saved, start >= saved { result.savedThenPlayed += 1 }
                    if row.reached { result.sustained += 1; result.interests.insert(row.topic) }
                    else if row.stopped { result.earlyStops += 1 }
                }
            }
            return result
        }
    }
}

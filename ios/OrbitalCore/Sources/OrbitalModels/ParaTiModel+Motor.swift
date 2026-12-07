import Foundation
import OrbitalCore

/// Motor fresco en Para ti (MO, 7 dic 2026): el turno (con TV, el de la TV), el cansancio al empezarlo y lo que ya viste. Se
/// calculan al cargar (una vez por turno), no en el cuerpo de las vistas; la banda y el mosaico los leen de aquí.
extension ParaTiModel {
    struct MotorState: Equatable {
        var turn: Motor.Turn = ForYou.localTurn(Date()), fatigue: [String: Int] = [:], watched = Set<String>()
    }
    static let mosaicShownCount = 30

    public var motorTurn: Motor.Turn { motor.turn }
    public var motorFatigue: [String: Int] { motor.fatigue }
    public var motorWatched: Set<String> { motor.watched }

    func modeChanged() {
        if mode == .mosaic { noteShown("mosaic", ids: mosaic.prefix(Self.mosaicShownCount).map(\.imdb)) }   // lo de la primera vista cansa
        changed()
    }

    func refreshMotor(_ forYou: ForYou, console: ConsoleMotor?) async {
        var next = motor
        next.turn = console?.turn ?? ForYou.localTurn(services.now())
        next.fatigue = forYou.impressions.fatigue(turnStart: next.turn.start)
        next.watched = await forYou.motorWatched()
        motor = next
    }

    /// Con TV, el turno y la semilla de «Porque viste» son los de la TV (`motor` de /api/foryou); lo que el iPhone mostró sin
    /// TV se le manda en lote (idempotente).
    func consoleBecause(_ remote: RemoteForYou, _ forYou: ForYou) async -> (seed: TraktEntry, items: [Suggestion])? {
        let console = try? await remote.motor()
        await refreshMotor(forYou, console: console)
        let orbital = services.orbital
        Task(priority: .utility) { await forYou.impressions.flush(to: orbital) }
        return await forYou.becauseYouWatched(console: console)
    }

    /// Lo que estuvo en pantalla en una entrada del motor (mosaico, banda, «Porque viste»): cansa para el siguiente turno.
    public func noteShown(_ entry: String, ids: [String]) {
        let now = services.now()
        services.forYou.impressions.shown(entry, ids: ids, at: now.timeIntervalSince1970, turnStart: motor.turn.start,
                                          day: Motor.dayNumber(now.timeIntervalSince1970, offset: Double(TimeZone.current.secondsFromGMT(for: now))))
    }
}

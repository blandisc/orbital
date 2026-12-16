import Foundation
import OrbitalCore

/// Motor fresco en Para ti (MO, 7 dic 2026): el turno (con TV, el de la TV), el cansancio al empezarlo y lo que ya viste. Se
/// calculan al cargar (una vez por turno), no en el cuerpo de las vistas; la banda y el mosaico los leen de aquí.
/// Lo que depende del turno se vuelve a acomodar al cambiar el turno, también con la app abierta (`turnOver`, como la TV).
extension ParaTiModel {
    struct MotorState: Equatable {
        var turn: Motor.Turn, fatigue: [String: Int] = [:], watched = Set<String>()
        /// Con TV, su diferencia con UTC (nil: la del iPhone). Un solo reloj (`services.now()`) y una sola zona por turno.
        var consoleOffset: Double?
    }
    static let mosaicShownCount = 30

    public var motorTurn: Motor.Turn { motor.turn }
    public var motorFatigue: [String: Int] { motor.fatigue }
    public var motorWatched: Set<String> { motor.watched }

    /// Colecciones ya presentes en la repisa. Solo los destinos del mosaico del perfil son elegibles.
    public func collectionChoices(anchor: String, context: String, shelf: RepisaModel,
                                  exclude: Set<String> = []) -> [Motor.Choice] {
        var query = Motor.Discovery(topics: Motor.collectionTopics(shelf.collections + shelf.weekly))
        query.anchor = anchor
        query.context = context
        query.exclude = exclude.union(shelf.watched)
        return discoveryChoices(query)
    }

    /// Vista previa sobre el mosaico que ya recibió el perfil. No anota impresiones ni mueve las filas.
    public func discoveryChoices(_ request: Motor.Discovery) -> [Motor.Choice] {
        var query = request
        query.exclude.formUnion(motorWatched)
        if query.kind == nil, kind != "all" { query.kind = kind }
        return Motor.discover(mosaic, request: query, turn: motorTurn.number, fatigue: motorFatigue)
    }

    func modeChanged() {
        if mode == .mosaic { noteShown("mosaic", ids: mosaic.prefix(Self.mosaicShownCount).map(\.imdb)) }   // lo de la primera vista cansa
        changed()
    }

    /// La zona del turno: con TV, la de la TV; sin TV, la del iPhone.
    var motorZone: Motor.Zone {
        if let offset = motor.consoleOffset { return { _ in offset } }
        return Motor.zone()
    }

    /// El turno de este momento, con el reloj de la app.
    func currentTurn() -> Motor.Turn { Motor.turn(of: services.now().timeIntervalSince1970, zone: motorZone) }

    /// Segundos para que acabe el turno que se ve (la vista espera eso y llama a `turnOver`).
    public var secondsToTurnEnd: TimeInterval { max(0, motor.turn.ends - services.now().timeIntervalSince1970) }

    /// Acabó el turno con la app abierta (`turnOver` de la TV): se vuelve a acomodar todo lo que depende de él.
    public func turnOver() async {
        guard services.now().timeIntervalSince1970 >= motor.turn.ends else { return }
        await load()
    }

    func refreshMotor(_ forYou: ForYou, console: ConsoleMotor?) async {
        var next = motor
        next.consoleOffset = console?.turn.utcOffset
        // El de la TV mientras siga vigente; si ya acabó (respuesta guardada), el siguiente con su misma zona.
        let now = services.now().timeIntervalSince1970
        if let console, now < console.turn.ends { next.turn = console.turn }
        else { next.turn = Motor.turn(of: now, zone: next.consoleOffset.map { o in { _ in o } } ?? Motor.zone()) }
        next.fatigue = forYou.impressions.fatigue(turnStart: next.turn.start)
        next.watched = await forYou.motorWatched().union(forYou.notOutYet())   // lo que no ha salido solo va en «Llega pronto»
        motor = next
    }

    /// Con TV, el turno y la semilla de «Porque viste» son los de la TV (`motor` de /api/foryou); lo que el iPhone mostró sin
    /// TV se le manda en lote (idempotente).
    func consoleBecause(_ remote: RemoteForYou, _ forYou: ForYou) async -> (seed: TraktEntry, items: [Suggestion])? {
        let console = await services.consoleMotor(remote)
        await refreshMotor(forYou, console: console)
        let orbital = services.orbital
        Task(priority: .utility) { await forYou.impressions.flush(to: orbital) }
        return await forYou.becauseYouWatched(console: console)
    }

    /// Lo que estuvo en pantalla en una entrada del motor (mosaico, banda, «Porque viste»): cansa para el siguiente turno.
    public func noteShown(_ entry: String, ids: [String]) {
        let now = services.now()
        services.forYou.impressions.shown(entry, ids: ids, at: now.timeIntervalSince1970, turnStart: motor.turn.start,
                                          day: Motor.dayNumber(now.timeIntervalSince1970, offset: motorZone(now.timeIntervalSince1970)))
    }
}

extension Services {
    /// El `motor` de la TV (turno, día y semilla de «Porque viste»), si Para ti viene de la TV; nil sin TV o si no contesta.
    func consoleMotor(_ remote: RemoteForYou? = nil) async -> ConsoleMotor? {
        guard forYouFromConsole, orbital.isConfigured else { return nil }
        do { return try await (remote ?? forYouRemote).motor() } catch {
            Log.network.info("El motor de la TV no llegó: \(error.localizedDescription, privacy: .public)")
            return nil
        }
    }
}

/// FR-5 A en la banda «Para esta noche» y en «Decide por mí» (7 dic 2026, la misma regla del mosaico): lo que se sabe que
/// solo está fuera de tus plataformas, según las listas que ya cargó Para ti (el Top 10 de Netflix, las tendencias de cada
/// plataforma, lo popular de TMDB). Lo de tus listas (watchlist, tus series, recomendadas, tus listas de Trakt) nunca baja.
/// Sin plataformas marcadas, nada.
extension ParaTiModel {
    public var platformsAway: Set<String> {
        let platforms = Taste.platforms(services.kv)
        guard !platforms.isEmpty else { return [] }
        let own: Set<String> = ["recs", "watchlist", "mine"]
        let batches = lists.map { list in
            let items = railItems.filter { $0.key.hasPrefix(list.id + ":") }.flatMap(\.value)
                + rankingItems.filter { $0.key.hasPrefix(list.id + ":") }.flatMap(\.value)
            let yours = list.group == .mine || own.contains(list.id) || list.id.hasPrefix("list:")
            return Motor.Batch(top: !yours, items: items, brand: list.brand ?? "", source: list.id)
        }
        return Motor.awayFrom(batches, platforms: platforms)
    }
}

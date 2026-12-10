import Foundation
import OrbitalCore
import OrbitalAddons

/// Tus pedidos a Real-Debrid en la app (R12, R13, D3): la libreta de este aparato, pedir lo que todavía no tiene, cuánto
/// lleva cada uno y avisar cuando queda listo. La ficha, «Seguir viendo», el reproductor y Ajustes leen de aquí.
@MainActor
public final class DebridRequestsModel: ObservableModel {
    /// Los de la libreta que se enseñan (sin las lápidas), el más reciente primero. Trae también los de otra cuenta de
    /// Real-Debrid (los de la TV con otra cuenta): esos se enseñan, pero no se siguen ni se cancelan (`isOtherAccount`).
    public private(set) var requests: [DebridRequest] = [] { didSet { if oldValue != requests { changed() } } }
    /// La cuenta de Real-Debrid de este aparato (su id de usuario), la última que se supo.
    public private(set) var account: String? { didSet { if oldValue != account { changed() } } }
    /// Cuántas descargas tienes a la vez y tu máximo (D3), si se preguntó.
    public private(set) var activeCount: (active: Int, limit: Int)? { didSet { changed() } }

    public let requester: DebridRequester
    /// Otros nombres con que este aparato pidió cosas (el de iOS, antes de ponerle nombre al conectar, IOS-11).
    public var alsoMine: Set<String> = []
    /// R14-B · este aparato también avisa lo que pidió la TV con tu misma cuenta de Real-Debrid. Solo el iPhone (en el iPad y
    /// la Mac no, para que no suene en todos): lo pone `Services`.
    public var notifiesTVRequests = false
    /// Quién es la TV en `by` (`DEVICE` de orbital/rd_requests.py).
    public static let tvDevice = "TV"
    private let lookup: TorrentLookup
    private let addonList: AddonList
    private let finder: @MainActor () -> StreamFinder
    private let hasKey: @MainActor () -> Bool
    private let clock: @Sendable () -> Date
    /// Un pedido quedó listo (R10: el aviso «Ya está…»). Lo pone la app.
    public var onReady: (@MainActor (DebridRequest) -> Void)?
    /// N3-A · «Muchas descargas activas» se volvió a pedir solo y Real-Debrid lo aceptó («Volví a pedir …»). Lo pone la app.
    public var onRetried: (@MainActor (DebridRequest) -> Void)?
    /// Un pedido lleva 24 h sin avanzar (R13: «Sigue sin bajar · ¿probar otra versión?»). Lo pone la app.
    public var onStalled: (@MainActor (DebridRequest) -> Void)?

    init(requester: DebridRequester, lookup: TorrentLookup, addonList: AddonList, finder: @escaping @MainActor () -> StreamFinder,
         hasKey: @escaping @MainActor () -> Bool, clock: @escaping @Sendable () -> Date) {
        self.requester = requester; self.lookup = lookup; self.addonList = addonList; self.finder = finder; self.hasKey = hasKey; self.clock = clock
        super.init()
        reload()
        // Cambiaste de nube o de cuenta: lo de la anterior deja de contar como tuyo al momento (antes, hasta volver a abrir la
        // app; en el iPad y la Mac, hasta cerrarla; revisión del 30 nov 2026).
        notifications.observe(DebridModel.accountChanged) { [weak self] _ in MainActor.assumeIsolated { self?.reload() } }
    }
    let notifications = NotificationTokens()

    /// Los que siguen en camino en tu cuenta (los que se siguen).
    public var active: [DebridRequest] { requests.filter { $0.state.isActive && !isOtherAccount($0) } }

    /// Es de otra cuenta de Real-Debrid: se enseña («Lo pidió la TV · …»), pero no se sigue, no se cancela ni sale como versión.
    public func isOtherAccount(_ request: DebridRequest) -> Bool { request.isOther(account: account) }

    /// El pedido de ese video (película o episodio) en tu cuenta, si hay. `listed`: las huellas que Torrentio da para ese video;
    /// un paquete que pediste con todos sus videos (`all_files`) y que Torrentio lista también para este episodio lo trae,
    /// aunque lo hayas pedido desde otro: «Bajando · 40 %» en E3 del paquete pedido desde E1, nunca «Pedirlo y avisarme» otra
    /// vez (escenarios comunes con la TV, 3 nov). Sin `listed` solo cuenta lo anotado (otra temporada no es de ese paquete).
    public func request(metaID: String, videoID: String?, listed: Set<String> = []) -> DebridRequest? {
        let mine = requests.filter { $0.covers(metaID: metaID, videoID: videoID) && !isOtherAccount($0) }
        if let found = mine.first(where: { $0.state != .refused }) ?? mine.first { return found }
        guard videoID != nil, !listed.isEmpty else { return nil }
        return requests.first { $0.metaID == metaID && $0.coversWholeTorrent && listed.contains($0.hash) && $0.state != .gone
            && $0.state != .refused && !isOtherAccount($0) }
    }

    /// IOS-8 · ¿este aparato avisa de este pedido? Solo el que lo pidió (los demás no prometen «Te aviso»).
    public func isFromHere(_ request: DebridRequest) -> Bool { alsoMine.union([requester.deviceName]).contains(request.device) }

    /// IOS-19 · el pedido de ese video con otra cuenta de Real-Debrid (la TV con la suya), si sigue en camino: la ficha lo
    /// dice («La TV lo está pidiendo con otra cuenta») y aun así deja pedirlo aparte.
    public func otherAccountRequest(metaID: String, videoID: String?) -> DebridRequest? {
        requests.first { $0.covers(metaID: metaID, videoID: videoID) && isOtherAccount($0) && DebridRequestWords.group($0.state) == .pending }
    }

    /// FQ5-A · lo que otra cuenta (la de tu TV) ya tiene listo de ese video: aquí no existe ese enlace, pero se ve en la TV.
    public func otherAccountReady(metaID: String, videoID: String?) -> DebridRequest? {
        requests.first { $0.covers(metaID: metaID, videoID: videoID) && isOtherAccount($0) && $0.state == .ready }
    }

    /// El pedido de ese torrent en tu cuenta (nunca una lápida).
    public func request(hash: String) -> DebridRequest? {
        guard let found = requester.book.find(hash: hash), found.state != .gone, !isOtherAccount(found) else { return nil }
        return found
    }

    /// Tu Torrentio sin Real-Debrid (R4): la base para ver qué torrents existen. nil sin clave o sin Torrentio prendido.
    public var keylessBase: String? {
        guard hasKey() else { return nil }
        let torrentio = addonList.installed.filter { $0.enabled && $0.resources.contains("stream") }
            .compactMap(addonList.resolvedURL).compactMap(AddonCatalog.torrentioWithoutDebrid).first
        // Sin tu lista armada (aún con los de Stremio), el de fábrica con las opciones de siempre.
        return torrentio ?? (addonList.isConfigured ? nil : AddonCatalog.torrentioWithoutDebrid(AddonCatalog.torrentioBase + "/manifest.json"))
    }

    /// Se puede pedir algo a Real-Debrid desde esta app (hay clave y un Torrentio que diga qué torrents existen).
    public var canRequest: Bool { keylessBase != nil }

    /// Los torrents que existen de ese video (R4), del mejor al peor; nil si no se pudo preguntar.
    public func torrents(kind: String, videoID: String, prefs: Preferences) async -> [Source]? {
        guard let base = keylessBase else { return nil }
        // Con el idioma original del título, como la lista de versiones: sin él, la de YTS de una película mexicana era
        // «Inglés» aquí y «Latino (original)» allá (Fernando, 3 nov, con «El viento tiene miedo»).
        let metaID = StreamFinder.metaID(of: videoID)
        let origin = await finder().origin(kind: kind, metaID: metaID)
        return await lookup.torrents(base: base, kind: kind, videoID: videoID, prefs: prefs, origin: origin)
    }

    public enum Outcome: Equatable, Sendable {
        /// Real-Debrid lo aceptó (o ya estaba pedido): este es el pedido, con su estado.
        case requested(DebridRequest)
        /// No se pudo: la causa (tu cuenta, el archivo) o, si no es una causa, el error en palabras.
        case failed(UnavailableCause?, RDRequestError)
        /// No hay ningún torrent de ese video (causa 11).
        case nobodyHasIt
    }

    /// «Pedirlo y avisarme»: el torrent que se sabe (`preferred`, la versión «por bajar» de la lista) o el mejor que exista
    /// en tu idioma. Nunca pide dos veces el mismo.
    public func request(kind: String, metaID: String, videoID: String, title: String, season: Int? = nil, episode: Int? = nil, prefs: Preferences,
                        preferred: TorrentID? = nil, language: String? = nil, release: String? = nil) async -> Outcome {
        if let known = request(metaID: metaID, videoID: videoID), known.state.isActive { return .requested(known) }
        var pick = preferred.map { (torrent: $0, language: language, release: release) }
        if pick == nil {
            guard let found = await torrents(kind: kind, videoID: videoID, prefs: prefs) else { return .failed(nil, .network) }
            let refused = requester.refused(metaID: metaID)
            guard let best = found.first(where: { !refused.contains($0.torrent?.hash ?? "") }), let torrent = best.torrent else { return .nobodyHasIt }
            pick = (torrent, Streams.playingLanguage(best, prefs)?.code, best.release.isEmpty ? nil : best.release)
        }
        guard let pick else { return .nobodyHasIt }
        let wish = DebridWish(hash: pick.torrent.hash, fileIdx: pick.torrent.fileIdx, title: title, kind: kind, metaID: metaID, videoID: videoID,
                              season: season, episode: episode, language: pick.language, release: pick.release)
        do {
            let made = try await requester.request(wish)
            reload()
            await finder().forget(kind: kind, videoID: videoID)
            return .requested(made)
        } catch let error as RDRequestError {
            return .failed(UnavailableCause.from(error), error)
        } catch {
            return .failed(nil, .unexpected)
        }
    }

    /// El reproductor abrió una versión «por bajar»: Torrentio ya se la pidió a Real-Debrid. Se anota para seguirla (R5, R6).
    public func noteOpened(_ source: Source, kind: String, metaID: String, videoID: String, title: String, season: Int?, episode: Int?, language: String?) async {
        guard let torrent = source.torrent else { return }
        await requester.noteOpened(DebridWish(hash: torrent.hash, fileIdx: torrent.fileIdx, title: title, kind: kind, metaID: metaID, videoID: videoID,
                                              season: season, episode: episode, language: language, release: source.release.isEmpty ? nil : source.release))
        reload()
    }

    /// Se junta con la TV y pregunta cuánto lleva cada uno (una sola consulta). Los que quedan listos salen «Al instante» y se
    /// avisan; los atorados 24 h, también (una vez). Avisa el aparato que lo pidió (`by`) y, R14-B, el iPhone también lo que
    /// pidió la TV con tu misma cuenta, una vez y solo si lo vio en camino (lo que ya llegó listo se marca en silencio).
    public func refresh() async {
        await requester.syncWithTV(watchReady: notifiesTVRequests)
        let changed = await requester.refresh()
        reload()
        let me = alsoMine.union([requester.deviceName])
        for request in changed where request.state == .ready && !request.notified && me.contains(request.device) {
            for video in request.videoIDs { await finder().forget(kind: request.kind, videoID: video) }
            await requester.markNotified(hash: request.hash)
            onReady?(request)
        }
        if notifiesTVRequests, let mine = requester.knownAccount, !mine.isEmpty {
            // `knownAccount` lleva la nube («torbox:42»); el pedido, la cuenta sola y su nube aparte (DN1).
            let (cloud, account) = DebridOwner.split(mine)
            for request in requester.book.all where request.device == Self.tvDevice && request.state == .ready && !request.notified
                && request.account == account && (request.service ?? .realDebrid) == cloud {
                for video in request.videoIDs { await finder().forget(kind: request.kind, videoID: video) }
                await requester.markNotified(hash: request.hash)
                onReady?(request)
            }
        }
        await retryWhenFree()
        let now = clock()
        for request in active where request.isStalled(now: now) && !request.nudged && me.contains(request.device) {
            await requester.markNudged(hash: request.hash)
            onStalled?(request)
        }
        reload()
    }

    /// «Cancelar pedido» (queda como lápida y se le dice a la TV). false si Real-Debrid no contestó o es de otra cuenta.
    @discardableResult
    public func cancel(_ request: DebridRequest) async -> Bool {
        guard !isOtherAccount(request) else { return false }
        do { try await requester.cancel(hash: request.hash) } catch { return false }
        reload()
        for video in request.videoIDs { await finder().forget(kind: request.kind, videoID: video) }
        return true
    }

    /// N3-A · «Muchas descargas activas» se vuelve a pedir solo una vez, en el vistazo en que ya hay lugar: cuántas llevas de
    /// tu máximo (`activeCount`, D3) se lee en ese vistazo (si no contesta, vale lo último que se leyó). Si otra vez no hay
    /// lugar, queda «Pedir a la nube» a mano.
    func retryWhenFree() async {
        guard hasKey(), !requester.waitingForSlot(account: requester.knownAccount).isEmpty else { return }
        let waiting = requester.waitingForSlot(account: requester.knownAccount).count
        var slots: (active: Int, limit: Int)?
        if DebridOwner.split(requester.knownAccount).service.countsActive {
            if let fresh = await requester.activeCount() { activeCount = fresh }
            slots = activeCount
        } else {
            slots = (0, waiting)   // TorBox no dice su límite: cada uno se vuelve a intentar una vez, sin preguntar cuántas hay
        }
        guard let slots, slots.active < slots.limit else { return }
        let made = await requester.retryWhenFree(slots: slots)
        guard !made.isEmpty else { return }
        reload()
        for request in made {
            for video in request.videoIDs { await finder().forget(kind: request.kind, videoID: video) }
            if request.state != .tooMany { onRetried?(request) }   // si otra vez no hubo lugar, no se insiste ni se avisa
        }
    }

    /// Lo de este aparato espera lugar para volver a pedirse solo (N3-A).
    public var waitsForSlot: Bool { !requester.waitingForSlot(account: requester.knownAccount).isEmpty }

    /// D3: cuántos van de tu límite.
    public func loadActiveCount() async { activeCount = await requester.activeCount() }

    /// Mientras la app está abierta y algo baja, pregunta cada `every` segundos (R10). Termina al cancelar la tarea.
    public func follow(every: TimeInterval = 20) async {
        var first = notifiesTVRequests   // R14-B: al volver a la app se mira la libreta de la TV aunque aquí no baje nada
        while !Task.isCancelled {
            if !active.isEmpty || first || waitsForSlot { await refresh() }
            first = false
            guard await Task.nap(nanoseconds: UInt64(every * 1_000_000_000)) else { return }
        }
    }

    func reload() {
        account = requester.knownAccount
        let now = requester.book.all
        // Lo que ya no está (lo cancelaste, lo borraste o lo quitó la TV): su «Ya está…» que esperaba la mañana ya no suena
        // (revisión del 30 nov 2026).
        let gone = Set(requests.map(\.hash)).subtracting(now.map(\.hash))
        requests = now
        if !gone.isEmpty { onGone?(Array(gone)) }
    }
    /// Pedidos que dejaron de estar (cancelados o borrados): la app quita sus avisos pendientes.
    public var onGone: (@MainActor ([String]) -> Void)?
    /// La demostración llenó la libreta (`-demo-rd-request`).
    public func reloadForDemo() { reload() }
}

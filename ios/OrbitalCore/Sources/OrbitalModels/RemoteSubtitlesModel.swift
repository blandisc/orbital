import Foundation
import OrbitalCore

/// «Buscar más subtítulos» desde el control del iPhone (Fernando, 30 nov 2026: SB1-A · SB2-B · SB3-A): la lista que tiene la TV
/// para lo que se ve, ponerle uno, «Este no quedó» y «Ajustar tiempo». Cada acción contesta la lista entera, que reemplaza a la
/// de antes. Mientras pone uno (`applying`), lo demás espera: la TV no aguanta dos a la vez.
@MainActor
public final class RemoteSubtitlesModel: ObservableModel {
    public private(set) var list: OrbitalRemote.SubtitleChoices? { didSet { if oldValue != list { changed() } } }
    public private(set) var loading = false { didSet { if oldValue != loading { changed() } } }
    /// La TV es de antes (no tiene la lista) o no hay video (TV en vivo): la hoja enseña las pistas de siempre.
    public private(set) var unavailable = false { didSet { if oldValue != unavailable { changed() } } }
    /// Lo que dijo la TV cuando algo no salió («No pude bajar ese subtítulo (¿sin internet?)»), tal cual.
    public private(set) var problem: String? { didSet { if oldValue != problem { changed() } } }
    /// El que se está poniendo («Poniendo…»).
    public private(set) var applying: String? { didSet { if oldValue != applying { changed() } } }
    /// «Este no quedó» o «Ajustar tiempo» en camino.
    public private(set) var working = false { didSet { if oldValue != working { changed() } } }

    public var busy: Bool { applying != nil || working }

    private let remote: () -> OrbitalRemote

    public init(_ services: Services) {
        remote = { services.orbital }
        super.init()
    }

    /// Para pruebas: una TV fija.
    public init(remote: @escaping () -> OrbitalRemote) {
        self.remote = remote
        super.init()
    }

    /// Pide la lista (al abrir la hoja y al cambiar de capítulo). La primera vez por video la TV busca en internet.
    public func load() async {
        guard !busy else { return }
        let r = remote()
        guard r.supports("subtitle_choices") else { unavailable = true; return }
        loading = list == nil
        defer { loading = false }
        do { list = try await r.subtitles(); unavailable = false; problem = nil }
        catch is CancellationError { return }
        catch let failure as OrbitalRemote.Failure {
            if Task.isCancelled { return }
            // Una TV de antes (o en vivo, o sin video): las pistas de siempre. Sin conexión, la lista de antes se queda.
            if case .refused = failure { list = nil; unavailable = true } else if list == nil { unavailable = true }
        } catch { if list == nil { unavailable = true } }
    }

    /// Lo pone en la TV («no»: sin subtítulos). true: quedó puesto.
    @discardableResult public func apply(_ id: String) async -> Bool {
        guard !busy else { return false }
        applying = id; problem = nil
        defer { applying = nil }
        do {
            list = try await remote().subtitles(action: "apply", id: id)
            return list?.selected == id
        } catch let failure as OrbitalRemote.Failure {
            // Se venció la espera, pero la TV pudo haberlo puesto: se le pregunta antes de decir que no.
            if failure == .unreachable, let fresh = try? await remote().subtitles(), fresh.selected == id { list = fresh; return true }
            problem = failure.description
        } catch { problem = OrbitalRemote.Failure.unreachable.description }
        return false
    }

    /// «Este no quedó»: la TV pone el siguiente y recuerda que ese no sirve para este título.
    public func reject() async { await act("reject") }

    /// «Buscar otra vez» (cuando la búsqueda por internet falló).
    public func search() async { await act("search") }

    /// «Ajustar tiempo»: ±0,5 s; 0 vuelve a tiempo.
    public func delay(_ delta: Double) async { await act("delay", delta: delta) }

    private func act(_ action: String, delta: Double? = nil) async {
        guard !busy else { return }
        working = true; problem = nil
        defer { working = false }
        do { list = try await remote().subtitles(action: action, delta: delta) }
        catch let failure as OrbitalRemote.Failure { problem = failure.description }
        catch { problem = OrbitalRemote.Failure.unreachable.description }
    }

    /// Cambió lo que se ve (otro capítulo): la lista de antes ya no sirve.
    public func forget() { list = nil; problem = nil; unavailable = false }
}

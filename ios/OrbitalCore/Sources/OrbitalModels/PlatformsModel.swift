import Foundation
import OrbitalCore

/// FR-5 A · Ajustes › Cuentas › Tus plataformas (Fernando, 6 dic 2026): las que pagas. Para ti te sugiere primero lo que puedes
/// ver en ellas (`Motor.platformsFirst`). Sin TV se guardan en el iPhone (`Taste.platforms`, las mismas de la guía); con una TV
/// que anuncia «platforms», la TV manda: se leen y se cambian con GET/PUT `/api/foryou/platforms` y se copian al iPhone para
/// cuando no esté.
@MainActor
public final class PlatformsModel: ObservableModel {
    public private(set) var choices: [OrbitalRemote.Platforms.Choice] = Taste.platformChoices { didSet { if oldValue != choices { changed() } } }
    public private(set) var chosen: [String] = [] { didSet { if oldValue != chosen { changed() } } }
    /// No se pudo guardar en la TV: se queda como estaba.
    public private(set) var problem = false { didSet { if oldValue != problem { changed() } } }

    private let remote: () -> OrbitalRemote
    private let kv: KeyValueStore

    public convenience init(_ services: Services) {
        self.init(kv: services.kv) { services.orbital }
    }

    public init(kv: KeyValueStore, remote: @escaping () -> OrbitalRemote) {
        self.kv = kv; self.remote = remote
        super.init()
        chosen = ordered(Taste.platforms(kv))
    }

    /// La TV que manda, si hay: configurada y que ya dijo (en /api/ping o /api/companion) que sabe de plataformas. Una TV de
    /// la que aún no se sabe nada, o una de antes, deja las del iPhone.
    private var tv: OrbitalRemote? {
        let r = remote()
        return r.isConfigured && r.contract.isKnown && r.supports("platforms") ? r : nil
    }

    public func load() async {
        guard let tv else { return }
        do { if let got = try await tv.foryouPlatforms() { take(got) } } catch {}   // sin TV a la mano: las del iPhone
    }

    public func toggle(_ brand: String) async {
        await save(chosen.contains(brand) ? chosen.filter { $0 != brand } : chosen + [brand])
    }

    public func clear() async { await save([]) }

    /// Cuántos guardados van: con toques seguidos, solo la respuesta del último manda. Antes una respuesta vieja que llegaba
    /// después desmarcaba lo que acababas de marcar (7 dic 2026: tres toques rápidos con la TV de la demo dejaban dos
    /// palomitas y la TV con tres).
    private var saves = 0

    private func save(_ brands: [String]) async {
        let next = ordered(brands), before = chosen
        chosen = next; problem = false
        guard let tv else { Taste.setPlatforms(next, kv); return }
        saves += 1
        let mine = saves
        do {
            let got = try await tv.setForyouPlatforms(next)
            guard mine == saves else { return }
            if let got { take(got) } else { Taste.setPlatforms(next, kv) }
        } catch {
            guard mine == saves else { return }
            chosen = before; problem = true
        }
    }

    private func take(_ got: OrbitalRemote.Platforms) {
        if !got.choices.isEmpty { choices = got.choices }
        chosen = ordered(got.platforms)
        Taste.setPlatforms(chosen, kv)
    }

    private func ordered(_ brands: [String]) -> [String] { choices.map(\.brand).filter(brands.contains) }
}

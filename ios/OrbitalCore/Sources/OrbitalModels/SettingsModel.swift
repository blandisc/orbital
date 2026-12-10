import Foundation
import OrbitalCore

@MainActor
public final class SettingsModel: ObservableModel {
    public enum TraktState: Equatable {
        case off                                   // sin aplicación de Trakt configurada
        case unlinked
        case linking(code: String, url: String)
        case linked(String)
        case failed(String)
    }

    public private(set) var settings: AppSettings { didSet { changed() } }
    public private(set) var trakt: TraktState { didSet { changed() } }
    public private(set) var hasTMDBKey: Bool { didSet { changed() } }
    public private(set) var hasOrbitalToken: Bool { didSet { changed() } }
    /// Resultado de «Probar conexión» con tu Orbital: nil sin probar, "" bien, o el problema.
    public private(set) var orbitalCheck: String? { didSet { changed() } }
    public private(set) var checkingOrbital = false { didSet { changed() } }
    /// Lo último que se le contó a Trakt (o por qué no se pudo): se vuelve a leer al abrir Ajustes.
    public private(set) var scrobble = ScrobbleStatus() { didSet { changed() } }
    private let services: Services
    private var linking: Task<Void, Never>?
    private var servicesWatch: ObservableModel.Subscription?
    private var seenGeneration = 0

    public init(_ services: Services) {
        self.services = services
        settings = services.appSettings
        hasTMDBKey = !(services.secrets.get(SecretKey.tmdbKey) ?? "").isEmpty
        hasOrbitalToken = !(services.secrets.get(SecretKey.orbitalToken) ?? "").isEmpty
        trakt = .off
        scrobble = services.scrobbleLog.status
        super.init()
        trakt = computeTraktState()
        seenGeneration = services.generation
        // Emparejar con el QR de la TV mientras Ajustes está abierto trae la clave de TMDB y la sesión de Trakt: la pantalla
        // se pone al día sola (sin salir y volver), y el campo del Client ID no se queda con el valor viejo.
        servicesWatch = services.onChange { [weak self] in self?.servicesChanged() }
    }

    private func servicesChanged() {
        // Un ajuste guardado desde otra página (las temporadas de la dona, los idiomas de Torrentio) se ve al volver: antes el
        // renglón de Ajustes seguía con el valor viejo hasta cerrar y abrir (30 nov 2026).
        if settings != services.appSettings { settings = services.appSettings }
        guard services.generation != seenGeneration else { return }
        seenGeneration = services.generation
        settings = services.appSettings
        hasTMDBKey = !(services.secrets.get(SecretKey.tmdbKey) ?? "").isEmpty
        hasOrbitalToken = !(services.secrets.get(SecretKey.orbitalToken) ?? "").isEmpty
        switch trakt {
        case .linking, .failed: break   // a media conexión o con un error a la vista: se deja como está
        default: trakt = computeTraktState()
        }
    }

    public func refreshScrobble() { scrobble = services.scrobbleLog.status }

    /// «Tus idiomas» (N4-A): se guarda en un solo lugar y de ahí lo leen las versiones, el reproductor y Torrentio.
    public func setLanguages(_ list: [String]) {
        services.setLanguages(list)
        settings = services.appSettings
    }

    /// Tu sesión de Trakt en el iPhone está conectada (con el Client ID incluido en la app o el de Ajustes › Avanzado).
    public var traktLinked: Bool { if case .linked = trakt { return true } else { return false } }

    private func computeTraktState() -> TraktState {
        guard let t = services.trakt else { return .off }
        return t.linked ? .linked("") : .unlinked
    }

    public func update(_ change: (inout AppSettings) -> Void) {
        let before = settings
        services.settings.update(change)
        settings = services.appSettings
        if before.wifiOnlyDownloads != settings.wifiOnlyDownloads { Task { [services] in await services.downloads.reconnect() } }
        if before.traktClientID != settings.traktClientID {
            // También en el Keychain: pegada a mano (sin consola) sobrevive a borrar la app, como la que trae tu Orbital.
            services.secrets.set(SecretKey.traktClientID, settings.traktClientID.isEmpty ? nil : settings.traktClientID)
        }
        // Un solo aviso a la app: rearmar los servicios ya avisa (antes eran dos pasadas seguidas, B7).
        if before.traktClientID != settings.traktClientID || before.uiLanguage != settings.uiLanguage || before.titleLanguage != settings.titleLanguage || before.region != settings.region {
            services.reconfigure()
            trakt = computeTraktState()
        } else {
            services.settingsDidChange()
        }
    }

    public func setOrbitalToken(_ token: String) {
        let trimmed = token.trimmingCharacters(in: .whitespacesAndNewlines)
        services.secrets.set(SecretKey.orbitalToken, trimmed.isEmpty ? nil : trimmed)
        hasOrbitalToken = !trimmed.isEmpty
        orbitalCheck = nil
        services.settingsDidChange()   // el control y lo que suena en la TV se enteran de que ya hay (o ya no hay) token
    }

    /// «Probar conexión»: ¿contesta tu Orbital y acepta el token?
    public func checkOrbital() async {
        checkingOrbital = true
        defer { checkingOrbital = false }
        do { try await services.orbital.check(); orbitalCheck = ""; services.tvLink = .answered(services.now()); await importFromOrbital() }
        catch {
            orbitalCheck = (error as? OrbitalRemote.Failure)?.description ?? "\(error)"
            services.tvLink = services.orbitalAuth.problem != nil ? .unknown : .silent   // IOS-2
        }
    }

    /// Lo que se trajo de tu Orbital la última vez («TMDB y Trakt»), para decirlo en Ajustes.
    public private(set) var importedFromOrbital: [String] = [] { didSet { changed() } }

    /// Trae de tu Orbital la clave de TMDB, la aplicación de Trakt (no la sesión: la tuya se conecta con un código) y el país, sin pisar lo que ya escribiste aquí.
    public func importFromOrbital() async {
        guard let got = try? await services.connectOrbital() else { return }
        importedFromOrbital = got
        settings = services.appSettings
        hasTMDBKey = !(services.secrets.get(SecretKey.tmdbKey) ?? "").isEmpty
        trakt = computeTraktState()
    }

    public func setTMDBKey(_ key: String) {
        let trimmed = key.trimmingCharacters(in: .whitespacesAndNewlines)
        services.secrets.set(SecretKey.tmdbKey, trimmed.isEmpty ? nil : trimmed)
        hasTMDBKey = !trimmed.isEmpty   // la tuya (sin ella vuelve la incluida)
        services.reconfigure()
    }

    public func loadTraktName() async {
        guard let t = services.trakt, t.linked else { return }
        if let (name, id) = try? await t.account() {
            if !id.isEmpty { await forgetIfAnotherAccount(id) }   // sin saber quién eres (un portal de Wi‑Fi), no se compara
            trakt = .linked(name)
            // Sin nombre propio todavía: el primero de tu Trakt («Fernando Iracheta» → «Fernando»); se cambia en tu perfil.
            if settings.displayName.isEmpty, let first = name.split(separator: " ").first, !first.isEmpty { update { $0.displayName = String(first) } }
        }
    }

    /// Conecta Trakt en este iPhone con el código de dispositivo: se muestra un código y se espera a que lo escribas en
    /// trakt.tv/activate. La sesión es solo de aquí (tu Orbital tiene la suya); no hace falta secreto.
    public func linkTrakt() async {
        guard let t = services.trakt else { return trakt = .off }
        // Un segundo toque mientras se pide el código no pide otro (cambiaba el código que ya habías escrito en trakt.tv).
        guard !requestingCode else { return }
        linking?.cancel()
        do {
            requestingCode = true
            let code = try await t.deviceCode()
            requestingCode = false
            // Dos toques seguidos piden dos códigos: el que llegó antes se olvida (si no, al vencer, su espera pisaba la
            // conexión hecha con el código que sí se ve).
            linking?.cancel()
            // La dirección completa, con «https://»: sin ella «Copiar y abrir Trakt» no abría nada (1 dic 2026). La pantalla
            // la enseña sin el «https://» (`DeviceCodeCard.site`).
            trakt = .linking(code: code.userCode, url: code.verificationURL)
            let task = Task { [weak self] in
                var interval = max(code.interval, 1)
                while !Task.isCancelled, (self?.services.now() ?? .distantFuture) < code.expiresAt {
                    guard await Task.nap(nanoseconds: UInt64(interval * 1_000_000_000)) else { return }
                    guard let self, !Task.isCancelled else { return }
                    switch (try? await t.pollDevice(code)) ?? .pending {
                    case .linked: await self.finishLinking(); return
                    case .slow: interval += 5
                    case .expired: self.setTrakt(.failed("El código caducó. Vuelve a intentarlo.")); return
                    case .denied: self.setTrakt(.failed("Rechazaste la conexión en Trakt.")); return
                    case .invalid: self.setTrakt(.failed("Trakt no aceptó el código.")); return
                    case .pending: break
                    }
                }
                // Se acabó el tiempo sin respuesta de Trakt: no se queda esperando para siempre con un código muerto.
                if !Task.isCancelled { self?.setTrakt(.failed("El código caducó. Vuelve a intentarlo.")) }
            }
            linking = task
            await task.value
        } catch { requestingCode = false; trakt = .failed("\(error)") }
    }

    private var requestingCode = false
    private func setTrakt(_ state: TraktState) { trakt = state }
    private func finishLinking() async {
        services.reconfigure()
        await services.forYou.clearCache()
        trakt = .linked("")
        await loadTraktName()
    }

    public func cancelLinking() { linking?.cancel(); trakt = computeTraktState() }

    /// La cuenta de Trakt de la última vez. Si conectas otra, lo de la anterior no se mezcla: se vuelve a leer todo tu historial
    /// (las marcas de sincronización eran de la otra y solo llegaba lo más nuevo) y lo que esperaba subirse a la anterior no se
    /// manda a esta (revisión del 28 nov 2026).
    /// Se guarda quién eres (`Trakt.account().id`), no tu nombre visible. La llave vieja («trakt-account», con el nombre visible)
    /// no se compara: al actualizar se adopta la cuenta sin borrar nada.
    static let accountKey = "trakt-account-id"
    static let legacyAccountKey = "trakt-account"
    func forgetIfAnotherAccount(_ id: String) async {
        guard !id.isEmpty else { return }
        let previous = services.kv.data(Self.accountKey).flatMap { String(data: $0, encoding: .utf8) }
        services.kv.set(Self.accountKey, data: Data(id.utf8))
        services.kv.set(Self.legacyAccountKey, data: nil)
        guard let previous, previous != id else { return }
        NotificationCenter.default.post(name: RatingsModel.traktAccountChanged, object: nil)
        await services.sync.forget()
        services.traktOutbox.queue.store.update { $0 = PendingWork() }
        // Lo que venía de la otra cuenta tampoco se queda (30 nov 2026): lo visto y «Seguir viendo» (al juntar, lo visto se
        // suma), las series escondidas o que dejaste de seguir, lo visto que esconde Decide, lo guardado del mazo y su VIP.
        services.library.clear()
        for key in [ForYou.hiddenKey, ForYou.unfollowedKey, DecideModel.watchedKey, MatchDeckModel.savedKey, NotesModel.vipKey] {
            services.kv.set(key, data: nil)
        }
        // Y lo de Guardado: el orden a mano de sus listas, la que tenías abierta, la foto del tablero (si no, lo que las dos
        // cuentas tienen salía como «cambió solo») y sus listas sin conexión (guardar en ellas llegaba a listas ajenas).
        let saved = [SavedModel.watchlist, SavedModel.favorites] + services.traktOutbox.cachedLists.map { "list:\($0.id)" }
        for id in saved { services.kv.set(SavedModel.orderKey(id), data: nil) }
        services.kv.set(SavedModel.selectedKey, data: nil)
        services.kv.set(SavedModel.snapshotKey, data: nil)
        services.traktOutbox.remember(lists: [])
        await services.resetAccountCaches()
    }

    public func unlinkTrakt() async {
        await services.sync.forget()   // al volver a conectar, se lee todo otra vez
        await services.trakt?.unlink()
        services.scrobbleLog.clear()
        scrobble = services.scrobbleLog.status
        // Lo tuyo del iPhone se queda (historial, Mi lista); lo que solo sabe Trakt no: lo visto que Decide esconde y el VIP
        // de las notas (sin él, las notas vuelven a guardarse en el iPhone y no en una cola que ya no tiene a dónde ir).
        services.kv.set(DecideModel.watchedKey, data: nil)
        services.kv.set(NotesModel.vipKey, data: nil)
        NotificationCenter.default.post(name: RatingsModel.traktAccountChanged, object: nil)
        await services.forYou.clearCache()
        // Los avisos de estrenos salen de las series que sigues en Trakt: sin Trakt ya no llega ninguno, así que se apagan (antes
        // Ajustes seguía diciendo «Avisos: Estrenos»). Al volver a conectar, se encienden a mano (piden permiso del iPhone).
        if settings.releaseAlerts { update { $0.releaseAlerts = false } }
        services.reconfigure()
        trakt = computeTraktState()
    }
}

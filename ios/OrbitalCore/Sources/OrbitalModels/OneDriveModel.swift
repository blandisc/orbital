import Foundation
import OrbitalCore

/// Ajustes › OneDrive: el ID de la aplicación, conectar con un código (microsoft.com/link), elegir la carpeta y revisarla.
@MainActor
public final class OneDriveModel: ObservableModel {
    public enum State: Equatable {
        case off                                  // sin «ID de la aplicación»
        case unlinked
        case linking(code: String, url: String)
        case linked
        case failed(String)
    }

    public private(set) var state: State = .off { didSet { changed() } }
    public private(set) var clientID: String { didSet { changed() } }
    public private(set) var folder: String { didSet { changed() } }
    /// Lo que se reconoció la última vez: cuántos videos con ficha, cuántos sin ella y cuándo.
    public private(set) var index: OneDriveLibrary.Index? { didSet { changed() } }
    public private(set) var scanning = false { didSet { changed() } }
    public private(set) var scanError: String? { didSet { changed() } }

    private let services: Services
    private var linking: Task<Void, Never>?

    public init(_ services: Services) {
        self.services = services
        clientID = services.appSettings.oneDriveClientID
        folder = services.appSettings.oneDriveFolder
        index = services.oneDriveLibrary.saved
        super.init()
        state = computed()
    }

    private func computed() -> State {
        guard services.oneDrive.configured else { return .off }
        return services.oneDrive.linked ? .linked : .unlinked
    }

    /// Al volver a la pantalla: lo que cambió en otro lado (la sesión caducó, Mi media revisó la carpeta). A media conexión se deja.
    public func refresh() {
        clientID = services.appSettings.oneDriveClientID
        folder = services.appSettings.oneDriveFolder
        index = services.oneDriveLibrary.saved
        if case .linking = state { return }
        if case .failed = state { return }
        state = computed()
    }

    /// Cómo se llama tu carpeta: «/» es todo tu OneDrive.
    public static func folderName(_ path: String) -> String? { path == "/" ? nil : (path as NSString).lastPathComponent }

    /// Cuántas películas y episodios: una copia en 4K y otra en 1080p son la misma (revisión del 28 nov 2026).
    public var movies: Int { Set(index?.entries.filter { $0.kind == "movie" }.map(\.imdb) ?? []).count }
    public var episodes: Int {
        Set(index?.entries.filter { $0.kind == "series" }.map { "\($0.imdb)|\($0.file.info.season ?? 0)|\($0.file.info.episode ?? 0)" } ?? []).count
    }

    public func setClientID(_ value: String) {
        let clean = value.trimmingCharacters(in: .whitespacesAndNewlines)
        services.settings.update { $0.oneDriveClientID = clean }
        clientID = clean
        if case .linking = state { return }
        state = computed()
    }

    /// Conecta con el código de dispositivo: se muestra un código y se espera a que lo escribas en microsoft.com/link.
    public func link() async {
        // Dos toques seguidos: el segundo no pide otro código (cambiaba el que ya se veía y Microsoft rechazaba el copiado).
        guard !requestingCode else { return }
        requestingCode = true
        linking?.cancel()
        let drive = services.oneDrive
        do {
            let code = try await drive.deviceCode()
            requestingCode = false
            // Dos toques seguidos piden dos códigos: el que llegó antes se olvida (si no, al vencer, su espera pisaba la
            // conexión hecha con el código que sí se ve).
            linking?.cancel()
            state = .linking(code: code.userCode, url: code.verificationURL)
            let task = Task { [weak self] in
                var interval = max(code.interval, 1)
                while !Task.isCancelled, (self?.services.now() ?? .distantFuture) < code.expiresAt {
                    guard await Task.nap(nanoseconds: UInt64(interval * 1_000_000_000)) else { return }
                    guard let self, !Task.isCancelled else { return }
                    switch (try? await drive.pollDevice(code)) ?? .pending {
                    case .linked: self.state = .linked; if !self.folder.isEmpty { await self.rescan() }; return
                    case .slow: interval += 5
                    case .expired: self.state = .failed("El código caducó. Vuelve a intentarlo."); return
                    case .denied: self.state = .failed("Rechazaste la conexión en Microsoft."); return
                    case .invalid: self.state = .failed("Microsoft no aceptó el código."); return
                    case .pending: break
                    }
                }
                if !Task.isCancelled { self?.state = .failed("El código caducó. Vuelve a intentarlo.") }
            }
            linking = task
            await task.value
        } catch { requestingCode = false; state = .failed("\(error)") }
    }
    private var requestingCode = false

    public func cancelLinking() { linking?.cancel(); state = computed() }

    public func unlink() async {
        services.oneDrive.unlink()
        services.oneDriveLibrary.forget()
        index = nil
        state = computed()
    }

    /// Las subcarpetas de una carpeta (para elegir dónde están tus películas).
    public func folders(_ path: String) async throws -> [OneDriveFolder] { try await services.oneDrive.folders(path) }

    public func choose(_ raw: String) async {
        // Sin «..» ni «.»: solo una ruta dentro de tu OneDrive.
        // «/» es todo tu OneDrive.
        let parts: [String] = raw.split(separator: "/").map { String($0) }
        let kept: [String] = parts.filter { (part: String) -> Bool in !part.isEmpty && part != "." && part != ".." }
        let cleaned: String = kept.joined(separator: "/")
        let path: String = cleaned.isEmpty ? "/" : cleaned
        services.settings.update { $0.oneDriveFolder = path }
        folder = path
        services.oneDriveLibrary.forget()
        index = nil
        await rescan()
    }

    /// Vuelve a revisar la carpeta (lo nuevo que subiste sale como fuente).
    /// Solo la última revisión manda: elegir otra carpeta a media revisión ya no deja «No pude conectar con OneDrive» (la
    /// anterior, cancelada) ni apaga la ruedita antes de tiempo (revisión del 30 nov 2026).
    public func rescan() async {
        guard !folder.isEmpty, services.oneDrive.linked else { return }
        scanTurn += 1
        let mine = scanTurn
        scanning = true; scanError = nil
        defer { if mine == scanTurn { scanning = false } }
        do {
            let found = try await services.oneDriveLibrary.scan()
            if mine == scanTurn { index = found }
        } catch let error as OneDriveError {
            guard mine == scanTurn else { return }
            scanError = error.description
            if case .auth = error { state = computed() }
        } catch { if mine == scanTurn { scanError = "\(error)" } }
    }
    private var scanTurn = 0
}

import OrbitalCore
import OrbitalPartidas
import os
import UIKit

/// Bajar un juego de la TV (NB4 paso 1, 30 nov 2026; fase 4, IN5-A, 1 dic). Orbital baja todo, con `JuegoBajada` (de
/// ios/Engines/OrbitalPartidas), a la carpeta que comparte con las apps de consola (`CarpetaCompartida`): cada juego en la
/// de su app (`Juegos/<motor>/<juego>`), que la lee sin copiar. Ninguna otra app aparece, el avance se ve en vivo y «Quitar»
/// borra de verdad. XeniOS y Delta todavía no leen esa carpeta: se les pasa con «Abrir con…».
@MainActor
enum GameDownloads {
    /// El nombre de la sesión de segundo plano: fijo, o una actualización perdería lo que iba a medias.
    static let identifier = "mx.iracheta.orbital.juegos"
    /// La carpeta compartida; si esta compilación no tiene el grupo (no debería pasar), la de Orbital.
    /// Se calcula cada vez: en la demo es la suya (`CarpetaCompartida.juegos`), y un `let` se quedaba con la que tocara primero.
    static var folder: URL { CarpetaCompartida.juegos ?? URL.documentsDirectory.appendingPathComponent("Juegos", isDirectory: true) }
    static let local: JuegoBajada = {
        moveOldDownloads()
        let bajada = JuegoBajada(carpeta: folder, identificador: identifier)
        bajada.enlaceNube = { tv, archivo in try await cloudLink(tv: tv, archivo: archivo) }
        bajada.enDatos = { Connectivity.shared.isExpensive || Connectivity.shared.isConstrained }
        bajada.redDeCasa = true   // LN1-A: en casa, por la wifi y no por internet (si la TV contesta ahí)
        // Se va la wifi (o vuelve) a media bajada: la ficha dice «espera wifi» o «bajando», no se queda en «Bajando» quieta.
        Connectivity.shared.onChange = { Task { await bajada.revisarRed() } }
        // Al salir de la app: los trozos que faltan se forman de una vez (iOS tarda en arrancar tareas nuevas en segundo
        // plano) y la tarea continua de iOS, la misma de las películas, mantiene la velocidad (1 dic 2026).
        let vista = AppVisible()
        let continua = continuing
        // iOS puede abrir la app en segundo plano para entregar trozos: ahí no está a la vista aunque nadie avisó.
        if Thread.isMainThread { vista.value = MainActor.assumeIsolated { UIApplication.shared.applicationState != .background } }
        bajada.aLaVista = { vista.value }
        bajada.carrilRapido = { vista.value || continua.value }
        let centro = NotificationCenter.default
        centro.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main) { _ in
            vista.value = false
            Task { await bajada.alIrseAlFondo() }
        }
        centro.addObserver(forName: UIApplication.willEnterForegroundNotification, object: nil, queue: .main) { _ in
            vista.value = true
            Task { await bajada.alCarrilRapido() }
        }
        // Al abrir: lo que se quedó sin nada en camino sigue (un momento después, cuando iOS ya devolvió las tareas vivas).
        Task {
            do { try await Task.sleep(for: .seconds(2)) } catch { return }
            await bajada.seguirLasQueIban()
        }
        bajada.cambio = { estado, juego in
            Task { @MainActor in
                onProgress?(juego, titles[juego] ?? juego, estado)
                // CD-B: al terminar, se celebra donde estés (o la notificación del iPhone, con la app cerrada).
                if estado.nota == "listo" { GameReady.shared.finished(phone: juego) }
            }
        }
        return bajada
    }()

    /// Lo que Orbital bajó antes de la fase 4 (en su propia carpeta) pasa a la compartida, en el mismo lugar relativo: así
    /// los pedidos de antes (sin motor) lo siguen encontrando. Una vez; si algo ya está allá, se deja lo de allá.
    private static func moveOldDownloads() {
        let old = URL.documentsDirectory.appendingPathComponent("Juegos", isDirectory: true)
        let files = FileManager.default
        guard old.standardizedFileURL != folder.standardizedFileURL,
              let items = try? files.contentsOfDirectory(at: old, includingPropertiesForKeys: nil) else { return }
        try? files.createDirectory(at: folder, withIntermediateDirectories: true)
        for item in items where !files.fileExists(atPath: folder.appendingPathComponent(item.lastPathComponent).path) {
            try? files.moveItem(at: item, to: folder.appendingPathComponent(item.lastPathComponent))
        }
        if (try? files.contentsOfDirectory(atPath: old.path))?.isEmpty != false { try? files.removeItem(at: old) }
    }

    /// Fase 8: un enlace temporal de Microsoft (~1 h) para un archivo que está en tu OneDrive. Primero se le pide a la TV
    /// (con su sesión); si no contesta, a OneDrive con la sesión de este iPhone (Ajustes › Cuentas › OneDrive).
    nonisolated static func cloudLink(tv: String, archivo: JuegoBajada.Pedido.Archivo) async throws -> URL {
        let (orbital, drive) = await MainActor.run { (AppEnvironment.shared.services.orbital, AppEnvironment.shared.services.oneDrive) }
        do {
            if let url = try await orbital.gameCloudURL(id: tv, path: archivo.path) { return url }
        } catch OrbitalRemote.Failure.unreachable {
            // La TV no contesta: con la sesión de OneDrive de este iPhone. Si contestó que no (otra versión, no subido),
            // no se usa un id viejo: se respeta.
        }
        guard let id = archivo.onedrive else { throw JuegoBajada.Falla.sinTV }
        return try await drive.streamURL(id)
    }

    /// Fase 8: lo que llevas contigo, guardado en este iPhone (la caja de cada juego y su lista de archivos) para verlo y
    /// bajarlo de tu OneDrive con la TV apagada. Solo deja de guardarse lo que la TV dice que ya no llevas: si la TV no
    /// puede revisar su OneDrive (permiso vencido) o está volviendo a subir uno, lo guardado se queda.
    static func keepAway(_ found: [OrbitalRemote.LibraryGame], games: [GameItem], orbital: OrbitalRemote) async {
        guard found.contains(where: { $0.cloudOk == true }) else { return }
        let carried = Set(found.filter { $0.cloud != nil }.map(\.id))
        let ready = found.filter { $0.cloud?.ready == true && $0.file }
        let kept = (GamesCatalog.savedAway() ?? []).filter { old in carried.contains(old.id) && !ready.contains { $0.id == old.id } }
        GamesCatalog.saveAway(ready + kept)
        local.podarListas(dejar: Set(carried.compactMap { id in games.first(where: { $0.id == id })?.phoneGame?.id }))
        await rememberCloudLists(ready.map(\.id), games: games, orbital: orbital)
    }

    /// Al abrir Orbital y al volver a ella (cada media hora si salió bien, cada 5 min si la TV no contestó; nunca dos a la
    /// vez): así, fuera de casa ya está todo aunque no hayas abierto Juegos antes de salir.
    static func keepAwayFresh(orbital: OrbitalRemote) {
        guard GamesTab.isOn, orbital.isConfigured, !Demo.isOn, keeping == nil, Date() >= nextKeep else { return }
        keeping = Task(priority: .utility) {
            defer { keeping = nil }
            guard let found = try? await orbital.games() else { nextKeep = Date().addingTimeInterval(5 * 60); return }
            // Con una copia todavía subiendo, se vuelve a ver en 5 min (si no, quedaría fuera hasta media hora después).
            let uploading = found.contains { $0.cloud != nil && $0.cloud?.ready != true }
            nextKeep = Date().addingTimeInterval((uploading ? 5 : 30) * 60)
            await GameStates.shared.refresh()
            let items = GamesCatalog.items(found, states: GameStates.shared.saves, downloads: GameStates.shared.downloads)
            let full = GamesCatalog.memory.filled(found)
            GamesCatalog.memory.save(full)   // la ficha y el arte quedan en el iPhone aunque no abras Juegos
            GamesCatalog.keepArt(full, items: items)
            await keepAway(found, games: items, orbital: orbital)
        }
    }
    /// Guardaste una copia: la siguiente vez que abras Orbital se revisa, sin esperar la media hora.
    static func keepSoon() { nextKeep = .distantPast }

    /// Quitaste la copia de tu OneDrive: lo guardado para fuera de casa se olvida ya, no en la siguiente revisión.
    static func forgetAway(tv: String, phone: String?) {
        GamesCatalog.saveAway((GamesCatalog.savedAway() ?? []).filter { $0.id != tv })
        if let phone { local.olvidarLista(phone) }
    }
    private static var keeping: Task<Void, Never>?
    private static var nextKeep = Date.distantPast

    /// Fase 8: con la TV prendida, se guarda la lista (con sus ids de OneDrive) de lo que llevas contigo, para bajarlo
    /// después aunque la TV esté apagada.
    static func rememberCloudLists(_ ids: [String], games: [GameItem], orbital: OrbitalRemote) async {
        for id in ids {
            guard let phone = games.first(where: { $0.id == id })?.phoneGame, phone.canDownload,
                  let files = try? await orbital.gameFiles(id: id), files.cloud else { continue }
            // Fase 4: con los paquetes armados igual que al bajar de la TV (los chicos de un juego grande van juntos).
            guard let archivos = try? JuegoBajada.conPaquetes(files.files.map {
                .init(path: $0.path, size: $0.bytes, sha256: $0.sha256, onedrive: $0.onedrive)
            }, files.packs.map { ($0.path, $0.bytes, $0.sha256, $0.onedrive, $0.files) }) else { continue }
            local.guardarLista(.init(juego: phone.id, tv: id, version: files.version, archivos: archivos))
        }
    }

    /// `changed`: se llama en cuanto hay algo que pintar (la TV empezó a preparar), sin esperar a que termine la espera.
    static func perform(_ step: PhoneGame.DownloadStep, _ game: GameItem, changed: @escaping @MainActor () -> Void = {}) async {
        guard let phone = game.phoneGame else { return }
        titles[phone.id] = game.title
        if let cover = game.art.cover { covers[phone.id] = cover.absoluteString }
        let console = String(localized: game.console.name)   // nombres propios («Switch», «GameCube»)
        if consoles[phone.id]?.name != console { consoles[phone.id] = (console, Double(game.console.boxAspect)) }
        switch step {
        case .bajar: await bajar(phone, tv: game.id, soloWifi: nil, changed: changed)   // como iba (un «Reintentar» no cambia tu elección)
        case .bajarConWifi: await bajar(phone, tv: game.id, soloWifi: true, changed: changed)
        case .bajarConDatos: await bajar(phone, tv: game.id, soloWifi: false, changed: changed)
        case .conDatos: await local.conDatos(phone.id)
        case .pausa: await local.pausar(phone.id)
        case .seguir: await local.seguir(phone.id)
        case .quitar: await local.quitar(phone.id, motor: phone.engine.id)
        }
    }

    /// «Bajar»: si la TV todavía calcula la huella del juego (la primera vez, minutos con uno grande), se vuelve a pedir
    /// cada 5 s mientras Orbital esté abierto (hasta 20 min; luego, «No se pudo bajar» con «Reintentar»); la ficha dice «La TV está
    /// preparando el juego» desde el primer intento. Las demás
    /// fallas ya quedaron con su nombre en el estado de la bajada (fase 3) y la ficha ofrece su botón.
    /// Estás con datos ahora (en la demo, `-demo-red datos`): antes de bajar se pregunta si esperar la wifi.
    static var onCellular: Bool { Demo.isOn ? Demo.value(after: "-demo-red") == "datos" : Connectivity.shared.isExpensive }

    private static func bajar(_ phone: PhoneGame, tv: String, soloWifi: Bool?, changed: @escaping @MainActor () -> Void) async {
        // Un solo ciclo de espera por juego: tocar «Bajar» otra vez mientras la TV prepara no arranca otro.
        guard !waiting.contains(phone.id) else { return }
        waiting.insert(phone.id)
        defer { waiting.remove(phone.id) }
        let copias: Int64 = phone.engine.opensWith ? 2 : 1
        for _ in 0..<240 {
            do {
                try await local.bajar(juego: phone.id, tv: tv, motor: phone.engine.id, soloWifi: soloWifi, copias: copias)
                return
            } catch JuegoBajada.Falla.preparando {
                changed()
                _ = await Task.nap(for: .seconds(5))
                if Task.isCancelled { break }
            } catch { return }
        }
        // 20 min sin terminar (o se canceló): queda como problema con «Reintentar», no «preparando» para siempre.
        local.dejarDeEsperar(phone.id)
    }
    private static var waiting: Set<String> = []
    /// El nombre y la portada de cada juego que bajaste (para la actividad en vivo y la tarea de iOS que muestran el avance).
    /// Guardados: una bajada que sigue tras cerrar la app no aparece con su clave («tv-emu-switch-…») en la pantalla bloqueada.
    static var titles: [String: String] {
        get { UserDefaults.standard.dictionary(forKey: "OrbitalJuegos.titulos") as? [String: String] ?? [:] }
        set { UserDefaults.standard.set(newValue, forKey: "OrbitalJuegos.titulos") }
    }
    static var covers: [String: String] {
        get { UserDefaults.standard.dictionary(forKey: "OrbitalJuegos.portadas") as? [String: String] ?? [:] }
        set { UserDefaults.standard.set(newValue, forKey: "OrbitalJuegos.portadas") }
    }
    /// La consola de cada juego que bajaste y la forma de su caja: la actividad en vivo lo dibuja como juego, no como película.
    static var consoles: [String: (name: String, box: Double)] {
        get {
            let raw = UserDefaults.standard.dictionary(forKey: "OrbitalJuegos.sistemas") as? [String: [String: Any]] ?? [:]
            return raw.compactMapValues { d in (d["nombre"] as? String).map { ($0, d["caja"] as? Double ?? 0) } }
        }
        set { UserDefaults.standard.set(newValue.mapValues { ["nombre": $0.name, "caja": $0.box] as [String: Any] }, forKey: "OrbitalJuegos.sistemas") }
    }
    /// ¿Corre la tarea continua de iOS? (la pone `AppEnvironment`): con ella los trozos siguen por el carril rápido.
    static let continuing = AppVisible(false)
    static func continuationChanged(_ running: Bool) {
        continuing.value = running
        guard JuegoBajada.hayPedidos() else { return }
        Task { if running { await local.alCarrilRapido() } else if !local.aLaVista() { await local.alCarrilLento() } }
    }

    /// Al abrir la app: si había bajadas, arranca el que baja (y con él retoma lo que se quedó sin nada en camino).
    static func resume() { if JuegoBajada.hayPedidos() { _ = local } }
    /// Cada cambio de una bajada (lo conecta `AppEnvironment` con la tarea continua y la actividad en vivo).
    static var onProgress: (@MainActor (_ id: String, _ title: String, _ estado: BajadaEstado) -> Void)?

    /// Lo que se le pasa a XeniOS o Delta con «Abrir con…»: el archivo del juego que bajó Orbital (nil si no está aquí).
    static func file(of game: GameItem) -> URL? {
        guard let phone = game.phoneGame, phone.engine.opensWith, let pedido = local.pedido(phone.id),
              pedido.siguiente >= pedido.archivos.count,
              let first = pedido.archivos.first(where: { $0.paquete == nil && !$0.path.contains("/") })
                ?? pedido.archivos.first(where: { $0.paquete == nil }) else { return nil }   // un paquete no es un archivo
        let url = local.raiz(phone.id, motor: pedido.motor).appendingPathComponent(first.path)
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }
}

/// ¿La app está a la vista? Lo leen las bajadas desde su propio hilo.
final class AppVisible: Sendable {
    private let visible: OSAllocatedUnfairLock<Bool>
    init(_ value: Bool = true) { visible = OSAllocatedUnfairLock(initialState: value) }
    var value: Bool {
        get { visible.withLock { $0 } }
        set { visible.withLock { $0 = newValue } }
    }
}

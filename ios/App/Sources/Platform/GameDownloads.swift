import OrbitalCore
import OrbitalPartidas
import UIKit

/// Bajar un juego de la TV (NB4 paso 1, 30 nov 2026). Apple no deja que Orbital escriba dentro de otra app, así que en las
/// apps de consola nuestras (DukeX, iCube, Olympus, MPS, MeloNX) baja la app misma: Orbital se lo pide por su esquema
/// (`PhoneGame.downloadURL`) y lee cómo va del llavero compartido. XeniOS y Delta no son nuestras: baja Orbital a su carpeta
/// (`Juegos/<juego>`) con el mismo motor (`JuegoBajada`, de ios/Engines/OrbitalPartidas) y luego «Abrir con…».
@MainActor
enum GameDownloads {
    /// El nombre de la sesión de segundo plano: fijo, o una actualización perdería lo que iba a medias.
    static let identifier = "mx.iracheta.orbital.juegos"
    static let folder = URL.documentsDirectory.appendingPathComponent("Juegos", isDirectory: true)
    static let local: JuegoBajada = {
        let bajada = JuegoBajada(carpeta: folder, identificador: identifier)
        bajada.enlaceNube = { tv, archivo in try await cloudLink(tv: tv, archivo: archivo) }
        return bajada
    }()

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

    /// Fase 8: con la TV prendida, se guarda la lista (con sus ids de OneDrive) de lo que llevas contigo, para bajarlo
    /// después aunque la TV esté apagada.
    static func rememberCloudLists(_ ids: [String], games: [GameItem], orbital: OrbitalRemote) async {
        // Lo que ya no llevas (o salió de la TV) deja de bajarse de la nube.
        local.podarListas(dejar: Set(ids.compactMap { id in games.first(where: { $0.id == id })?.phoneGame?.id }))
        for id in ids {
            guard let phone = games.first(where: { $0.id == id })?.phoneGame, !phone.engine.ours,
                  let files = try? await orbital.gameFiles(id: id), files.cloud else { continue }
            local.guardarLista(.init(juego: phone.id, tv: id, version: files.version, archivos: files.files.map {
                .init(path: $0.path, size: $0.bytes, sha256: $0.sha256, onedrive: $0.onedrive)
            }))
        }
    }

    /// `changed`: se llama en cuanto hay algo que pintar (la TV empezó a preparar), sin esperar a que termine la espera.
    static func perform(_ step: PhoneGame.DownloadStep, _ game: GameItem, changed: @escaping @MainActor () -> Void = {}) async {
        guard let phone = game.phoneGame else { return }
        if let url = phone.downloadURL(step, tvID: game.id) {
            await UIApplication.shared.open(url)
            return
        }
        switch step {
        case .bajar: await bajar(phone, tv: game.id, changed: changed)
        case .pausa: await local.pausar(phone.id)
        case .seguir: await local.seguir(phone.id)
        case .quitar: await local.quitar(phone.id)
        }
    }

    /// «Bajar»: si la TV todavía calcula la huella del juego (la primera vez, minutos con uno grande), se vuelve a pedir
    /// cada 5 s mientras Orbital esté abierto (hasta 20 min; luego, «No se pudo bajar» con «Reintentar»); la ficha dice «La TV está
    /// preparando el juego» desde el primer intento. Las demás
    /// fallas ya quedaron con su nombre en el estado de la bajada (fase 3) y la ficha ofrece su botón.
    private static func bajar(_ phone: PhoneGame, tv: String, changed: @escaping @MainActor () -> Void) async {
        // Un solo ciclo de espera por juego: tocar «Bajar» otra vez mientras la TV prepara no arranca otro.
        guard !waiting.contains(phone.id) else { return }
        waiting.insert(phone.id)
        defer { waiting.remove(phone.id) }
        let copias: Int64 = phone.engine.opensWith ? 2 : 1
        for _ in 0..<240 {
            do {
                try await local.bajar(juego: phone.id, tv: tv, copias: copias)
                return
            } catch JuegoBajada.Falla.preparando {
                changed()
                try? await Task.sleep(for: .seconds(5))
                if Task.isCancelled { break }
            } catch { return }
        }
        // 20 min sin terminar (o se canceló): queda como problema con «Reintentar», no «preparando» para siempre.
        local.dejarDeEsperar(phone.id)
    }
    private static var waiting: Set<String> = []

    /// Lo que se le pasa a XeniOS o Delta con «Abrir con…»: el archivo del juego que bajó Orbital (nil si no está aquí).
    static func file(of game: GameItem) -> URL? {
        guard let phone = game.phoneGame, !phone.engine.ours, let pedido = local.pedido(phone.id),
              pedido.siguiente >= pedido.archivos.count,
              let first = pedido.archivos.first(where: { !$0.path.contains("/") }) ?? pedido.archivos.first else { return nil }
        let url = folder.appendingPathComponent(phone.id).appendingPathComponent(first.path)
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }
}

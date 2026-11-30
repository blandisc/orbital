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
    static let local = JuegoBajada(carpeta: folder, identificador: identifier)

    static func perform(_ step: PhoneGame.DownloadStep, _ game: GameItem) async {
        guard let phone = game.phoneGame else { return }
        if let url = phone.downloadURL(step, tvID: game.id) {
            await UIApplication.shared.open(url)
            return
        }
        switch step {
        case .bajar: try? await local.bajar(juego: phone.id, tv: game.id)
        case .pausa: await local.pausar(phone.id)
        case .seguir: await local.seguir(phone.id)
        case .quitar: await local.quitar(phone.id)
        }
    }

    /// Lo que se le pasa a XeniOS o Delta con «Abrir con…»: el archivo del juego que bajó Orbital (nil si no está aquí).
    static func file(of game: GameItem) -> URL? {
        guard let phone = game.phoneGame, !phone.engine.ours, let pedido = local.pedido(phone.id),
              pedido.siguiente >= pedido.archivos.count, let first = pedido.archivos.first else { return nil }
        let url = folder.appendingPathComponent(phone.id).appendingPathComponent(first.path)
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }
}

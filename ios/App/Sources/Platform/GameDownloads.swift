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

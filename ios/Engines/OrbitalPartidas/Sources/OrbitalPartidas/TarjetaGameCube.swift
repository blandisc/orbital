import Foundation

/// La partida de un juego de GameCube en Dolphin (iCube): los `.gci` de su código en la tarjeta A de su región, como los
/// arma la TV (`phone_games.auto_saves`, lugar `gc-<código del disco>`). Sirve para cualquier juego: el lugar viene del
/// pedido de Orbital (`PedidoDeJuego.partida`) y los archivos del código del disco (`PedidoDeJuego.abrir`). Nada fijo por
/// juego (Fer, 2 dic 2026: «que si mañana agregamos otros juegos funcione de manera automática»).
public enum TarjetaGameCube {
    /// La región de la tarjeta según la cuarta letra del código (como Dolphin): E Estados Unidos, J Japón, lo demás Europa.
    public static func region(_ disco: String) -> String {
        let letras = Array(disco.uppercased())
        guard letras.count >= 4 else { return "USA" }
        switch letras[3] { case "E": return "USA"; case "J": return "JAP"; default: return "EUR" }
    }

    /// `usuario`: la carpeta de usuario de Dolphin (la que tiene `GC/` y `Wii/`). Un lugar `wii-…` es la carpeta de datos del
    /// juego en la NAND de Wii. nil si el código no es de un disco.
    public static func partida(id: String, disco: String, usuario: URL) -> Partida? {
        let codigo = disco.uppercased()
        guard codigo.count == 6, codigo.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber) }) else { return nil }
        let juego = String(codigo.prefix(4))
        if id.hasPrefix("wii-") {
            // Wii (3 dic 2026, WarioWare): Dolphin guarda cada juego en su NAND, en `Wii/title/00010000/<código en hex>/data`,
            // igual que la TV (`phone_games._auto_save`). Viaja todo lo de esa carpeta.
            let hex = juego.utf8.map { String(format: "%02x", $0) }.joined()
            let datos = usuario.appendingPathComponent("Wii/title/00010000/\(hex)/data", isDirectory: true)
            return Partida(id: id, root: datos, folders: [.init(tv: "", here: "")]) { _ in true }
        }
        let tarjeta = usuario.appendingPathComponent("GC/\(region(codigo))/Card A", isDirectory: true)
        return Partida(id: id, root: tarjeta, folders: [.init(tv: "", here: "")]) { nombre in
            nombre.lowercased().hasSuffix(".gci") && nombre.uppercased().contains("-\(juego)-")
        }
    }
}

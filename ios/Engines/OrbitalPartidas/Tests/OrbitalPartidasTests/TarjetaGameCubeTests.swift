import Foundation
@testable import OrbitalPartidas
import XCTest

/// iCube junta la partida de cualquier juego de GameCube con el lugar que manda Orbital, no uno fijo.
final class TarjetaGameCubeTests: XCTestCase {
    func testCualquierJuegoConSuLugarYSuRegion() throws {
        let usuario = URL(fileURLWithPath: "/tmp/dolphin")
        let pikmin = try XCTUnwrap(TarjetaGameCube.partida(id: "pikmin", disco: "GPIE01", usuario: usuario))
        XCTAssertEqual(pikmin.id, "pikmin")
        XCTAssertEqual(pikmin.root.path, "/tmp/dolphin/GC/USA/Card A")
        XCTAssertTrue(pikmin.match("01-GPIE-pikmin.gci"))
        XCTAssertFalse(pikmin.match("01-GALE-SuperSmashBros.gci"), "solo los de su juego")
        XCTAssertFalse(pikmin.match("01-GPIE-pikmin.sav"))

        let zelda = try XCTUnwrap(TarjetaGameCube.partida(id: "gc-gzlp01", disco: "gzlp01", usuario: usuario))
        XCTAssertEqual(zelda.id, "gc-gzlp01")
        XCTAssertEqual(zelda.root.path, "/tmp/dolphin/GC/EUR/Card A")
        XCTAssertEqual(TarjetaGameCube.region("GZLJ01"), "JAP")
        XCTAssertNil(TarjetaGameCube.partida(id: "x", disco: "../etc", usuario: usuario))
    }

    func testLeeSoloLosDeSuJuego() throws {
        let usuario = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: usuario) }
        let tarjeta = usuario.appendingPathComponent("GC/USA/Card A")
        try FileManager.default.createDirectory(at: tarjeta, withIntermediateDirectories: true)
        try Data("a".utf8).write(to: tarjeta.appendingPathComponent("01-GPIE-pikmin.gci"))
        try Data("b".utf8).write(to: tarjeta.appendingPathComponent("01-GALE-smash.gci"))
        let partida = try XCTUnwrap(TarjetaGameCube.partida(id: "gc-gpie01", disco: "GPIE01", usuario: usuario))
        XCTAssertEqual(Set(try partida.read().keys), ["01-GPIE-pikmin.gci"])
    }

    /// Wii (WarioWare, RODE01): la carpeta de datos del juego en la NAND, como la arma la TV (`wii-rode01`).
    func testUnJuegoDeWiiLeeSuCarpetaDeLaNAND() throws {
        let usuario = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: usuario) }
        let datos = usuario.appendingPathComponent("Wii/title/00010000/524f4445/data")
        try FileManager.default.createDirectory(at: datos, withIntermediateDirectories: true)
        try Data("w".utf8).write(to: datos.appendingPathComponent("save.bin"))
        let otro = usuario.appendingPathComponent("Wii/title/00010000/53423445/data")
        try FileManager.default.createDirectory(at: otro, withIntermediateDirectories: true)
        try Data("o".utf8).write(to: otro.appendingPathComponent("otro.bin"))
        let partida = try XCTUnwrap(TarjetaGameCube.partida(id: "wii-rode01", disco: "RODE01", usuario: usuario))
        XCTAssertEqual(partida.root.standardizedFileURL.path, datos.standardizedFileURL.path)
        XCTAssertEqual(Set(try partida.read().keys), ["save.bin"])
    }

    func testElPedidoTraeElLugar() throws {
        let pedido = PedidoDeJuego(juego: "zelda", abrir: "GZLE01", nombre: "Zelda", partida: "gc-gzle01")
        let vuelta = try JSONDecoder().decode(PedidoDeJuego.self, from: JSONEncoder().encode(pedido))
        XCTAssertEqual(vuelta.partida, "gc-gzle01")
        // Un pedido de un Orbital de antes (sin «partida») se sigue leyendo.
        let viejo = #"{"juego":"pikmin","abrir":"GPIE01","nombre":"Pikmin","fecha":0}"#
        XCTAssertNil(try JSONDecoder().decode(PedidoDeJuego.self, from: Data(viejo.utf8)).partida)
    }

    /// Si el parche de iCube vuelve a dejar un lugar fijo («pikmin», «gc-…»), falla: el lugar sale del pedido.
    func testElParcheDeICubeNoTraeUnLugarFijo() throws {
        let parche = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("docs/producto/emulacion-iphone/parches/icube.patch")
        guard let texto = try? String(contentsOf: parche, encoding: .utf8) else {
            throw XCTSkip("Todavía no hay parches/icube.patch")
        }
        // Solo el código de la app: las pruebas del parche (`…Tests/…`) sí usan lugares de ejemplo («gc-zelda»).
        var archivo = ""
        let agregadas = texto.split(separator: "\n").filter { linea in
            if linea.hasPrefix("+++ ") { archivo = String(linea); return false }
            return linea.hasPrefix("+") && !archivo.contains("Tests/")
        }
        // La única excepción: el lugar de un juego que arrancó sin Orbital sale de su propio disco, no es fijo.
        let deSuDisco = "+    recordar(\"gc-\" + disco.lowercased(), disco: disco, traer: false)"
        let fijas = agregadas.filter {
            ($0.contains("\"pikmin\"") || $0.contains("\"gc-") || $0.contains("GPIE")) && $0 != deSuDisco
        }
        XCTAssertEqual(fijas, [], "el lugar de la partida y el disco vienen del pedido de Orbital")
    }
}

import XCTest
@testable import OrbitalPartidas

/// Fase 7: lo que Orbital baja junto a un juego de Switch queda instalado en MeloNX sin copiarlo, y lo tuyo manda.
final class ExtrasDeSwitchTests: XCTestCase {
    private let orbital = "../../../Shared/AppGroup/G/Juegos/melonx/mk8"
    private func esDeOrbital(_ ruta: String) -> Bool { ruta.hasPrefix("../") }

    func testTheSharedFolderIsReachedFromDocumentsWithDots() {
        let docs = URL(fileURLWithPath: "/private/var/mobile/Containers/Data/Application/A/Documents", isDirectory: true)
        let update = URL(fileURLWithPath: "/private/var/mobile/Containers/Shared/AppGroup/G/Juegos/melonx/mk8/updates/u.nsp")
        let ruta = ExtrasDeSwitch.ruta(desde: docs, hasta: update)
        XCTAssertEqual(ruta, "../../../../Shared/AppGroup/G/Juegos/melonx/mk8/updates/u.nsp")
        XCTAssertEqual(docs.appendingPathComponent(ruta).standardizedFileURL.path, update.path)
    }

    func testOrbitalsUpdateIsChosenUnlessYouPickedYourOwn() {
        let nueva = "\(orbital)/updates/MK8 [UPD] [0100152000022800][v1507328].nsp"
        let vacia = ExtrasDeSwitch.actualizaciones(["selected": "", "paths": []], deOrbital: [nueva], esDeOrbital: esDeOrbital,
                                                  existe: { _ in true })
        XCTAssertEqual(vacia["selected"] as? String, nueva)
        XCTAssertEqual(vacia["paths"] as? [String], [nueva])

        let tuya = "updates/0100152000022000/mia.nsp"
        let conTuya = ExtrasDeSwitch.actualizaciones(["selected": tuya, "paths": [tuya]], deOrbital: [nueva],
                                                    esDeOrbital: esDeOrbital, existe: { _ in true })
        XCTAssertEqual(conTuya["selected"] as? String, tuya)
        XCTAssertEqual(conTuya["paths"] as? [String], [tuya, nueva])

        let borrada = ExtrasDeSwitch.actualizaciones(["selected": tuya, "paths": [tuya]], deOrbital: [nueva],
                                                    esDeOrbital: esDeOrbital, existe: { _ in false })
        XCTAssertEqual(borrada["selected"] as? String, nueva)
    }

    func testTurningOrbitalsUpdateOffStaysOff() {
        let nueva = "\(orbital)/updates/MK8 [v1507328].nsp"
        let apagada = ExtrasDeSwitch.actualizaciones(["selected": "", "paths": [nueva]], deOrbital: [nueva], esDeOrbital: esDeOrbital,
                                                    existe: { _ in true })
        XCTAssertEqual(apagada["selected"] as? String, "")
        let otra = "\(orbital)/updates/MK8 [v1600000].nsp"
        let llegaOtra = ExtrasDeSwitch.actualizaciones(["selected": "", "paths": [nueva]], deOrbital: [otra], esDeOrbital: esDeOrbital,
                                                      existe: { _ in true })
        XCTAssertEqual(llegaOtra["selected"] as? String, otra, "una actualización nueva de la TV sí se elige")
    }

    func testWhatYouRemovedIsRemembered() throws {
        let juego = FileManager.default.temporaryDirectory.appendingPathComponent("extras-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: juego) }
        XCTAssertEqual(ExtrasDeSwitch.quitados(en: juego), [])
        ExtrasDeSwitch.anotarQuitado("../a.nsp", en: juego)
        ExtrasDeSwitch.anotarQuitado("../b.nsp", en: juego)
        XCTAssertEqual(ExtrasDeSwitch.quitados(en: juego), ["../a.nsp", "../b.nsp"])
    }

    func testAnUpdateOrbitalTookAwayLeavesTheList() {
        let vieja = "\(orbital)/updates/MK8 [v1].nsp"
        let sin = ExtrasDeSwitch.actualizaciones(["selected": vieja, "paths": [vieja]], deOrbital: [], esDeOrbital: esDeOrbital,
                                                existe: { _ in true })
        XCTAssertEqual(sin["selected"] as? String, "")
        XCTAssertEqual(sin["paths"] as? [String], [])
        let dos = ExtrasDeSwitch.actualizaciones(nil, deOrbital: ["\(orbital)/updates/a [v65536].nsp", "\(orbital)/updates/b [v1507328].nsp"],
                                                esDeOrbital: esDeOrbital, existe: { _ in true })
        XCTAssertEqual(dos["selected"] as? String, "\(orbital)/updates/b [v1507328].nsp")
    }

    func testExtrasKeepWhatYouTurnedOffAndAddOnlyWhatRyujinxCouldRead() {
        let pase = "\(orbital)/dlc/Booster [0100152000023001][v65536].nsp"
        let roto = "\(orbital)/dlc/Roto.nsp"
        let tuyo = ["path": "dlc/0100152000022000/mio.nsp", "dlc_nca_list": [["title_id": 7, "is_enabled": true]]] as [String: Any]
        let apagado = ["path": pase, "dlc_nca_list": [["title_id": 1, "is_enabled": false]]] as [String: Any]
        let viejo = ["path": "\(orbital)/dlc/ya no.nsp", "dlc_nca_list": []] as [String: Any]
        var leidos: [String] = []
        let salida = ExtrasDeSwitch.descargables([tuyo, apagado, viejo], deOrbital: [pase, roto], esDeOrbital: esDeOrbital) {
            leidos.append($0); return []
        }
        XCTAssertEqual(salida.map { $0["path"] as? String }, ["dlc/0100152000022000/mio.nsp", pase])
        XCTAssertEqual((salida[1]["dlc_nca_list"] as? [[String: Any]])?.first?["is_enabled"] as? Bool, false)
        XCTAssertEqual(leidos, [roto])

        let nuevo = ExtrasDeSwitch.descargables([], deOrbital: [pase], esDeOrbital: esDeOrbital) { _ in
            [["path": "/x.nca", "title_id": 0x0100152000023001, "is_enabled": true]]
        }
        XCTAssertEqual(nuevo.first?["path"] as? String, pase)
    }
}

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
        var registro = ExtrasDeSwitch.Registro()
        var leidos: [String] = []
        let salida = ExtrasDeSwitch.descargables([tuyo, apagado, viejo], deOrbital: [pase, roto], esDeOrbital: esDeOrbital,
                                                 registro: &registro, huella: { _ in "1-1" }) { leidos.append($0); return [] }
        XCTAssertEqual(salida.map { $0["path"] as? String }, ["dlc/0100152000022000/mio.nsp", pase])
        XCTAssertEqual((salida[1]["dlc_nca_list"] as? [[String: Any]])?.first?["is_enabled"] as? Bool, false)
        XCTAssertEqual(leidos, [roto])
        XCTAssertEqual(registro.fallidos, [roto: "1-1"])

        _ = ExtrasDeSwitch.descargables(salida, deOrbital: [pase, roto], esDeOrbital: esDeOrbital, registro: &registro,
                                        huella: { _ in "1-1" }) { leidos.append($0); return [] }
        XCTAssertEqual(leidos, [roto], "uno que no se pudo leer no se reintenta hasta que cambie")

        var limpio = ExtrasDeSwitch.Registro()
        let nuevo = ExtrasDeSwitch.descargables([], deOrbital: [pase], esDeOrbital: esDeOrbital, registro: &limpio) { _ in
            [["path": "/x.nca", "title_id": 0x0100152000023001, "is_enabled": true]]
        }
        XCTAssertEqual(nuevo.first?["path"] as? String, pase)
        var ahoraNo = ExtrasDeSwitch.Registro()
        XCTAssertTrue(ExtrasDeSwitch.descargables([], deOrbital: [pase], esDeOrbital: esDeOrbital, registro: &ahoraNo) { _ in nil }.isEmpty)
        XCTAssertEqual(ahoraNo, ExtrasDeSwitch.Registro(), "si ahora no se pudo intentar, no cuenta como fallido")
    }

    func testAnExtraOrbitalReplacedWithTheSameNameIsReadAgain() {
        let pase = "\(orbital)/dlc/Booster.nsp"
        let viejo: [String: Any] = ["path": pase, "dlc_nca_list": [["path": "/vieja.nca", "title_id": 1, "is_enabled": false]]]
        var registro = ExtrasDeSwitch.Registro()
        registro.huellas[pase] = "100-1"
        var leidos = 0
        let leer: (String) -> [[String: Any]]? = { _ in leidos += 1; return [["path": "/nueva.nca", "title_id": 1, "is_enabled": true]] }
        _ = ExtrasDeSwitch.descargables([viejo], deOrbital: [pase], esDeOrbital: esDeOrbital, registro: &registro, huella: { _ in "100-1" }, leer: leer)
        XCTAssertEqual(leidos, 0, "sin cambios no se vuelve a leer")
        let cambiado = ExtrasDeSwitch.descargables([viejo], deOrbital: [pase], esDeOrbital: esDeOrbital, registro: &registro,
                                                   huella: { _ in "200-2" }, leer: leer)
        let lista = cambiado.first?["dlc_nca_list"] as? [[String: Any]]
        XCTAssertEqual(leidos, 1)
        XCTAssertEqual(lista?.first?["path"] as? String, "/nueva.nca", "se volvió a leer")
        XCTAssertEqual(lista?.first?["is_enabled"] as? Bool, false, "apagado sigue apagado")
        XCTAssertEqual(registro.huellas[pase], "200-2")
    }

    func testAChangedExtraThatCannotBeReadNowLeavesTheListAndComesBackOff() {
        let pase = "\(orbital)/dlc/Booster.nsp"
        let viejo: [String: Any] = ["path": pase, "dlc_nca_list": [["path": "/vieja.nca", "title_id": 1, "is_enabled": false]]]
        var registro = ExtrasDeSwitch.Registro()
        registro.huellas[pase] = "100-1"
        let fuera = ExtrasDeSwitch.descargables([viejo], deOrbital: [pase], esDeOrbital: esDeOrbital, registro: &registro,
                                                huella: { _ in "200-2" }) { _ in nil }
        XCTAssertTrue(fuera.isEmpty, "sus contenidos viejos ya no existen: Ryujinx se caería al montarlo")
        XCTAssertEqual(registro.apagados, [pase])
        let vuelve = ExtrasDeSwitch.descargables(fuera, deOrbital: [pase], esDeOrbital: esDeOrbital, registro: &registro,
                                                 huella: { _ in "200-2" }) { _ in [["path": "/nueva.nca", "title_id": 1, "is_enabled": true]] }
        XCTAssertEqual((vuelve.first?["dlc_nca_list"] as? [[String: Any]])?.first?["is_enabled"] as? Bool, false, "regresa apagado")
        XCTAssertEqual(registro.apagados, [])
        XCTAssertEqual(registro.huellas[pase], "200-2")
    }

    func testAChangedExtraRyujinxCannotReadIsOpenedOnceAndRemembered() {
        let pase = "\(orbital)/dlc/Booster.nsp"
        let viejo: [String: Any] = ["path": pase, "dlc_nca_list": [["path": "/vieja.nca", "title_id": 1, "is_enabled": true]]]
        var registro = ExtrasDeSwitch.Registro()
        registro.huellas[pase] = "100-1"
        var leidos = 0
        let fuera = ExtrasDeSwitch.descargables([viejo], deOrbital: [pase], esDeOrbital: esDeOrbital, registro: &registro,
                                                huella: { _ in "200-2" }) { _ in leidos += 1; return [] }
        XCTAssertTrue(fuera.isEmpty)
        XCTAssertEqual(leidos, 1, "un .nsp de varios GB no se abre dos veces en la misma pasada")
        XCTAssertEqual(registro.fallidos, [pase: "200-2"])
        _ = ExtrasDeSwitch.descargables(fuera, deOrbital: [pase], esDeOrbital: esDeOrbital, registro: &registro,
                                        huella: { _ in "200-2" }) { _ in leidos += 1; return [] }
        XCTAssertEqual(leidos, 1, "y no se reintenta hasta que cambie")
    }

    func testWhatOrbitalTookAwayLeavesTheRecord() {
        let a = "\(orbital)/dlc/A.nsp", b = "\(orbital)/dlc/B.nsp"
        var registro = ExtrasDeSwitch.Registro()
        registro.huellas = [a: "1-1", b: "1-1"]; registro.fallidos = [b: "2-2"]; registro.apagados = [a, b]
        _ = ExtrasDeSwitch.descargables([], deOrbital: [a], esDeOrbital: esDeOrbital, registro: &registro, huella: { _ in "1-1" }) { _ in nil }
        XCTAssertEqual(registro.huellas, [a: "1-1"])
        XCTAssertEqual(registro.fallidos, [:])
        XCTAssertEqual(registro.apagados, [a])
    }

    func testAnExtraFromBeforeTheRecordKeepsItsListAndIsNotReadAgain() {
        let pase = "\(orbital)/dlc/Booster.nsp"
        let antes: [String: Any] = ["path": pase, "dlc_nca_list": [["path": "/x.nca", "title_id": 1, "is_enabled": false]]]
        var registro = ExtrasDeSwitch.Registro()
        var leidos = 0
        let salida = ExtrasDeSwitch.descargables([antes], deOrbital: [pase], esDeOrbital: esDeOrbital, registro: &registro,
                                                 huella: { _ in "5-5" }) { _ in leidos += 1; return [] }
        XCTAssertEqual(leidos, 0)
        XCTAssertEqual((salida.first?["dlc_nca_list"] as? [[String: Any]])?.first?["is_enabled"] as? Bool, false)
        XCTAssertEqual(registro.huellas, [pase: "5-5"], "desde ahora se nota si cambia")
    }

    func testTheRecordLivesInItsOwnFile() {
        let juego = FileManager.default.temporaryDirectory.appendingPathComponent("registro-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: juego) }
        var r = ExtrasDeSwitch.Registro(); r.huellas["a"] = "1-1"; r.fallidos["b"] = "2-2"; r.apagados = ["c"]
        r.guardar(en: juego)
        XCTAssertEqual(ExtrasDeSwitch.Registro.leer(en: juego), r)
    }

}

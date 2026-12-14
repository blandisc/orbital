import Foundation
import XCTest
@testable import OrbitalCore

/// Revisión del 14 dic 2026: una piel «Tuya» que salió de una importada, al retirarla, regresa a la importada (no a la de
/// Orbital).
final class InsideSkinsOriginTests: XCTestCase {
    private var folder: URL!

    override func setUpWithError() throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("pieles-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    override func tearDown() { try? FileManager.default.removeItem(at: folder) }

    /// Un zip sin comprimir, lo mínimo que lee `Zip.entries`.
    private func skin(_ name: String, _ files: [String: String]) throws -> URL {
        var local = Data(), central = Data()
        func u16(_ v: Int) -> Data { Data([UInt8(v & 0xFF), UInt8(v >> 8 & 0xFF)]) }
        func u32(_ v: Int) -> Data { u16(v & 0xFFFF) + u16(v >> 16 & 0xFFFF) }
        for (file, text) in files.sorted(by: { $0.key < $1.key }) {
            let n = Data(file.utf8), d = Data(text.utf8), offset = local.count
            let sizes: [Data] = [u32(0), u32(d.count), u32(d.count), u16(n.count)]   // CRC (no se lee), tamaños y nombre
            local.append(u32(0x0403_4B50)); local.append(u16(20)); local.append(u16(0)); local.append(u16(0)); local.append(u32(0))
            sizes.forEach { local.append($0) }
            local.append(u16(0)); local.append(n); local.append(d)
            central.append(u32(0x0201_4B50)); central.append(u16(20)); central.append(u16(20)); central.append(u16(0))
            central.append(u16(0)); central.append(u32(0))
            sizes.forEach { central.append($0) }
            [u16(0), u16(0), u16(0), u16(0), u32(0), u32(offset), n].forEach { central.append($0) }
        }
        var end = Data()
        [u32(0x0605_4B50), u16(0), u16(0), u16(files.count), u16(files.count), u32(central.count), u32(local.count), u16(0)].forEach { end.append($0) }
        let url = folder.appendingPathComponent(name)
        try (local + central + end).write(to: url)
        return url
    }

    func testAnArrangedSkinGoesBackToTheImportedOneItCameFrom() throws {
        let retro = try skin("retro.deltaskin", ["info.json": "retro", "edgeToEdge_portrait.pdf": "retro parado", "edgeToEdge_landscape.pdf": "retro acostado"])
        _ = try skin("clara.deltaskin", ["info.json": "clara", "edgeToEdge_portrait.pdf": "clara parado", "edgeToEdge_landscape.pdf": "clara acostado"])
        let mine = try skin("orbital-tuya.deltaskin", ["info.json": "tuya", "edgeToEdge_portrait.pdf": "acomodada", "edgeToEdge_landscape.pdf": "retro acostado"])
        let skins = InsideSkins.skins(in: try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil))
        XCTAssertEqual(InsideSkins.origin(of: mine, among: skins)?.lastPathComponent, retro.lastPathComponent)
    }

    func testAnArrangedSkinFromOrbitalsGoesBackToOrbitals() throws {
        _ = try skin("retro.deltaskin", ["info.json": "retro", "edgeToEdge_portrait.pdf": "retro parado"])
        let mine = try skin("orbital-tuya.deltaskin", ["info.json": "tuya", "edgeToEdge_portrait.pdf": "acomodada", "gba_landscape.pdf": "orbital"])
        let skins = InsideSkins.skins(in: try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil))
        XCTAssertNil(InsideSkins.origin(of: mine, among: skins))
    }

    /// El `info.json` de una piel: su consola y una postura por clave (`edgeToEdge/portrait`), cada una con su marca.
    private func info(_ console: String, _ postures: [String: String]) -> String {
        var reps: [String: [String: [String: String]]] = [:]
        for (key, mark) in postures {
            let parts = key.split(separator: "/").map(String.init)
            reps[parts[0], default: [:]][parts[1]] = ["assets": mark]
        }
        let json: [String: Any] = ["gameTypeIdentifier": console, "name": "x", "representations": ["iphone": reps]]
        return String(decoding: (try? JSONSerialization.data(withJSONObject: json, options: [.sortedKeys])) ?? Data(), as: UTF8.self)
    }

    /// Dos importadas de un solo dibujo (el mismo PDF): la «Tuya» redibujó una postura; las otras dicen de cuál salió.
    func testASingleDrawingSkinIsToldApartByItsUntouchedPostures() throws {
        let gba = "com.rileytestut.delta.game.gba"
        let pdf = ["skin.pdf": "un solo dibujo"]
        _ = try skin("clara.deltaskin", pdf.merging(["info.json": info(gba, ["edgeToEdge/portrait": "clara p", "edgeToEdge/landscape": "clara l"])]) { a, _ in a })
        let retro = try skin("retro.deltaskin", pdf.merging(["info.json": info(gba, ["edgeToEdge/portrait": "retro p", "edgeToEdge/landscape": "retro l"])]) { a, _ in a })
        _ = try skin("otra-consola.deltaskin", pdf.merging(["info.json": info("com.rileytestut.delta.game.gbc", ["edgeToEdge/portrait": "acomodada", "edgeToEdge/landscape": "retro l"])]) { a, _ in a })
        let mine = try skin("orbital-tuya.deltaskin", pdf.merging(["info.json": info(gba, ["edgeToEdge/portrait": "acomodada", "edgeToEdge/landscape": "retro l"])]) { a, _ in a })
        let skins = InsideSkins.skins(in: try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil))
        XCTAssertEqual(InsideSkins.origin(of: mine, among: skins)?.lastPathComponent, retro.lastPathComponent)
    }

    func testHalfWrittenLeftoversAreFound() {
        let files = [".\(UUID().uuidString).tmp", "retro.deltaskin", ".DS_Store", "nota.tmp"].map { folder.appendingPathComponent($0) }
        XCTAssertEqual(InsideSkins.leftovers(in: files), [files[0]])
    }
}

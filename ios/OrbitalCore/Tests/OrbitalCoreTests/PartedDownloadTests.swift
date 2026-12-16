import XCTest
import os
@testable import OrbitalCore

/// La lógica de las descargas por pedazos, sin `URLSession`: la junta que se corta a medias, el enlace renovado que conserva lo
/// bajado, la huella del enlace y lo guardado que no se borra si no se puede armar.
final class PartedDownloadTests: XCTestCase {
    var folder: URL!

    override func setUpWithError() throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("parted-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    override func tearDown() { FileManager.default.discard(folder) }

    func part(_ i: Int) -> URL { folder.appendingPathComponent("parts/\(i)") }

    /// Tres pedazos del formato viejo (cada uno con su archivo) y su contexto.
    func legacy() throws -> (PartedDownload.Context, Data) {
        let pieces = [Data(repeating: 1, count: 10), Data(repeating: 2, count: 10), Data(repeating: 3, count: 5)]
        try FileManager.default.createDirectory(at: folder.appendingPathComponent("parts"), withIntermediateDirectories: true)
        var parts: [PartedDownload.Part] = []
        var offset: Int64 = 0
        for (i, data) in pieces.enumerated() {
            try data.write(to: part(i))
            parts.append(.init(start: offset, end: offset + Int64(data.count) - 1))
            offset += Int64(data.count)
        }
        return (PartedDownload.Context(file: "video.mkv", url: "sha256:x", parts: parts, total: offset), pieces.reduce(Data(), +))
    }

    struct Killed: Error {}

    /// La app se cierra justo después de poner el segundo pedazo (antes de borrar su archivo): al volver se sigue desde ahí y
    /// el video queda igual, sin pedazos repetidos.
    func testFastCompletedRangesExposeSlowLastRange() throws {
        let peak = try XCTUnwrap(DownloadPlan.completedRangeRate(bytes: 48_000_000, elapsed: 4))
        XCTAssertEqual(peak, 12_000_000)
        XCTAssertTrue(DownloadPlan.isDripping(rate: 250_000, siblings: [], peak: peak))
        XCTAssertFalse(DownloadPlan.isDripping(rate: 250_000, siblings: [], peak: peak, peers: 2))
        XCTAssertNil(DownloadPlan.completedRangeRate(bytes: 48_000_000, elapsed: 0.1))
        XCTAssertNil(DownloadPlan.completedRangeRate(bytes: 500_000, elapsed: 2))
    }

    func testBlockedTransferRetriesEvenWhenProgressStops() {
        var monitor = DownloadLaneMonitor()
        func tick(_ seconds: Double, ready: Bool = true) -> Bool {
            monitor.sample(id: "film", bytes: seconds == 0 ? 0 : 360_000_000, total: 2_260_000_000,
                           time: seconds, background: seconds >= 7, canTransfer: ready)
        }
        XCTAssertFalse(tick(0))
        XCTAssertFalse(tick(6))
        XCTAssertFalse(tick(7))
        XCTAssertFalse(tick(13))
        XCTAssertFalse(tick(19))
        XCTAssertFalse(tick(25, ready: false))
        XCTAssertTrue(tick(31))
        XCTAssertFalse(tick(37))
    }

    func testLaJuntaCortadaAMediasSigueDondeIba() throws {
        var (context, whole) = try legacy()
        let video = folder.appendingPathComponent("video.mkv")
        XCTAssertThrowsError(try PartedDownload.join(context, partFile: part, destination: video) { i in
            context.assembled = i
            if i == 1 { throw Killed() }
        })
        XCTAssertEqual(context.assembled, 1)
        // Al relanzar: lo que estaba en el disco del pedazo 1 se vuelve a poner (se recorta al inicio del 2 y se sigue).
        try PartedDownload.join(context, partFile: part, destination: video) { context.assembled = $0 }
        XCTAssertEqual(try Data(contentsOf: video), whole)
        XCTAssertEqual(context.assembled, 2)
        XCTAssertFalse(FileManager.default.fileExists(atPath: part(2).path), "los pedazos puestos se borran")
    }

    /// Se cerró entre mover el primer pedazo y anotarlo: el video ya lo tiene y no se borra.
    func testElPrimerPedazoYaMovidoNoSePierde() throws {
        var (context, whole) = try legacy()
        let video = folder.appendingPathComponent("video.mkv")
        try FileManager.default.moveItem(at: part(0), to: video)
        try PartedDownload.join(context, partFile: part, destination: video) { context.assembled = $0 }
        XCTAssertEqual(try Data(contentsOf: video), whole)
    }

    /// Un enlace renovado del mismo archivo conserva los pedazos terminados (y lo que llevaban); con otro tamaño, de cero.
    func testEnlaceRenovadoConservaLoBajado() throws {
        var old = PartedDownload.Context(file: "v", url: PartedDownload.fingerprint(URL(string: "https://a/1")!), total: 100 << 20, layout: PartedDownload.inPlace)
        old.parts = PartedDownload.split(100 << 20)
        old.parts?[0].done = true; old.parts?[1].got = 1234; old.parts?[1].through = 3
        let renewed = URL(string: "https://a/2")!
        XCTAssertFalse(PartedDownload.resumesParts(old, url: renewed), "otro enlace: no se adoptan las tareas viejas")
        XCTAssertTrue(PartedDownload.resumesParts(old, url: URL(string: "https://a/1")!))
        let (same, fresh) = PartedDownload.renewed(existing: old, file: "v", url: renewed, total: 100 << 20, resolved: renewed, token: "T")
        XCTAssertFalse(fresh)
        XCTAssertEqual(same.parts?[0].done, true)
        XCTAssertEqual(same.parts?[1].got, 1234, "lo que llevaba el pedazo se queda (datos para reanudar)")
        XCTAssertNil(same.parts?[1].through, "los rangos de segundo plano se vuelven a armar")
        XCTAssertEqual(same.url, PartedDownload.fingerprint(renewed))
        let (other, startOver) = PartedDownload.renewed(existing: old, file: "v", url: renewed, total: 50 << 20, resolved: renewed, token: "T")
        XCTAssertTrue(startOver)
        XCTAssertEqual(other.parts, PartedDownload.split(50 << 20))
    }

    /// La huella no lleva el enlace (ni la clave de Real-Debrid) y distingue enlaces; lo guardado de antes se migra.
    func testHuellaDelEnlace() {
        let url = URL(string: "https://torrentio.strem.fun/realdebrid=CLAVESECRETA/stream")!
        let print = PartedDownload.fingerprint(url)
        XCTAssertTrue(print.hasPrefix("sha256:"))
        XCTAssertFalse(print.contains("CLAVESECRETA"))
        XCTAssertEqual(print, PartedDownload.fingerprint(url))
        XCTAssertNotEqual(print, PartedDownload.fingerprint(URL(string: "https://torrentio.strem.fun/realdebrid=OTRA/stream")!))
        var saved = ["a": PartedDownload.Context(file: "v", url: url.absoluteString)]
        XCTAssertTrue(PartedDownload.migrateLinks(&saved))
        XCTAssertEqual(saved["a"]?.url, print)
        XCTAssertFalse(PartedDownload.migrateLinks(&saved))
    }

    func testMarcaDeLaTarea() {
        XCTAssertEqual(PartedDownload.parse("id#tok#3")?.part, 3)
        XCTAssertEqual(PartedDownload.parse("id#tok")?.token, "tok")
        XCTAssertNil(PartedDownload.parse("id")?.token)
        XCTAssertNil(PartedDownload.parse(nil))
    }

    /// Lo guardado se lee igual que se escribió; `resolved` (con la dirección de Real-Debrid) nunca va al disco.
    func testContextosGuardadosSinElEnlaceResuelto() {
        let box = OSAllocatedUnfairLock<Data?>(initialState: nil)
        let store = KeyValueDownloadContextStore(read: { box.withLock { $0 } }, write: { new in box.withLock { $0 = new } })
        var context = PartedDownload.Context(file: "v", url: "sha256:x", token: "T", parts: PartedDownload.split(40 << 20), total: 40 << 20)
        context.resolved = "https://rd/secreto"
        store.save(["a": context])
        XCTAssertFalse(String(decoding: box.withLock { $0 } ?? Data(), as: UTF8.self).contains("secreto"))
        var expected = context; expected.resolved = nil
        XCTAssertEqual(store.load()["a"], expected)
    }
}

extension PartedDownloadTests {
    func testRedistributeOnlyTheSlowTailWithoutLosingBytes() throws {
        var parts = PartedDownload.split(240_000_000)
        for i in parts.indices where i != 2 { parts[i].done = true }
        parts[2].got = 13_000_001
        var context = PartedDownload.Context(file: "a", url: "b", parts: parts, layout: PartedDownload.inPlace)
        XCTAssertFalse(PartedDownload.redistributeTail(&context, index: 2, slots: 1))
        XCTAssertTrue(PartedDownload.redistributeTail(&context, index: 2, slots: 4))
        let result = try XCTUnwrap(context.parts)
        XCTAssertEqual(result.filter { !$0.done }.count, 4)
        XCTAssertEqual(result[2].got, 13_000_001)
        XCTAssertEqual(result.filter { !$0.done }.reduce(Int64(0)) { $0 + $1.size - ($1.got ?? 0) }, 34_999_999)
        for (a,b) in zip(result, result.dropFirst()) { XCTAssertEqual(a.end + 1, b.start) }
        XCTAssertEqual(result.last?.end, 239_999_999)
        XCTAssertFalse(PartedDownload.redistributeTail(&context, index: 2, slots: 4))
    }
}

import XCTest

/// Lo que Apple pide para que la app no falle en silencio (revisión de arquitectura AR6, 1 dic 2026): errores que se tragan
/// (`try?`), tipos que juran ser seguros entre hilos sin probarlo y tareas que nadie cancela. Hoy hay muchos; este trinquete
/// solo deja que bajen. Al quitar algunos, baja el tope aquí. Las tareas de una pantalla van en `.task` (se cancelan solas).
final class ConcurrencyRatchetTests: XCTestCase {
    static let ceilings: [String: Int] = [
        "try?": 818,   // 9 dic 2026: las esperas van por `Task.nap` (dice con nombre que la cancelación no importa); 14 dic: las que quedaban
        "@unchecked Sendable": 57,   // 14 dic 2026: lo que solo guarda un valor tras un candado usa `Mutex` u `OSAllocatedUnfairLock`
        "nonisolated(unsafe)": 33,
        "Task.detached": 20,   // 14 dic 2026: fuera de un actor, `Task {}` ya corre aparte
    ]

    func testUnsafeConcurrencyOnlyShrinks() throws {
        var repo = URL(fileURLWithPath: #filePath)
        for _ in 0..<5 { repo.deleteLastPathComponent() }
        var counts: [String: Int] = [:]
        for dir in ["ios/App/Sources", "ios/App/Shared", "ios/OrbitalCore/Sources"] {
            let root = repo.appendingPathComponent(dir)
            let files = try XCTUnwrap(FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil)).allObjects
            for case let file as URL in files where file.pathExtension == "swift" {
                for line in try String(contentsOf: file, encoding: .utf8).components(separatedBy: "\n") {
                    if line.trimmingCharacters(in: .whitespaces).hasPrefix("//") { continue }
                    for key in Self.ceilings.keys where line.contains(key) { counts[key, default: 0] += 1 }
                }
            }
        }
        for (key, ceiling) in Self.ceilings.sorted(by: { $0.key < $1.key }) {
            let now = counts[key, default: 0]
            XCTAssertLessThanOrEqual(now, ceiling, "«\(key)» subió a \(now) (tope \(ceiling)): maneja el error, usa `.task` o un tipo Sendable de verdad")
        }
    }
}

/// Regla: lo que iOS avisa desde otro hilo no se cierra la app (Fernando, 4 dic 2026: Orbital se cerraba al salir del
/// reproductor porque el aviso de error del giro llegaba fuera del hilo principal). Todo aviso de `requestGeometryUpdate`
/// se marca `@Sendable` y vuelve al principal él mismo.
final class SystemCallbackThreadTests: XCTestCase {
    func testGeometryCallbacksAreSendable() throws {
        var repo = URL(fileURLWithPath: #filePath)
        for _ in 0..<5 { repo.deleteLastPathComponent() }
        let root = repo.appendingPathComponent("ios/App/Sources")
        let files = try XCTUnwrap(FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil)).allObjects
        var offenders: [String] = []
        for case let file as URL in files where file.pathExtension == "swift" {
            for (i, line) in try String(contentsOf: file, encoding: .utf8).components(separatedBy: "\n").enumerated()
            where line.contains(".requestGeometryUpdate(") && line.contains("{") && !line.contains("@Sendable") {
                offenders.append("\(file.lastPathComponent):\(i + 1)")
            }
        }
        XCTAssertEqual(offenders, [], "El aviso de requestGeometryUpdate llega en otro hilo: márcalo `{ @Sendable _ in … }`")
    }

    /// Lo mismo con los cierres que la app deja guardados para que otro los llame (`nonisolated(unsafe) static var x: (…) -> …`):
    /// el que los pone suele estar en el hilo principal y el que los llama no (14 dic 2026: `EngineLink.enMemoria` sin
    /// `@Sendable` cerraba la app al «Usar esta partida» de Kirby en la demo). Se marcan `@Sendable`.
    func testStoredClosuresAreSendable() throws {
        var repo = URL(fileURLWithPath: #filePath)
        for _ in 0..<5 { repo.deleteLastPathComponent() }
        var roots = ["ios/App/Sources", "ios/App/Shared", "ios/OrbitalCore/Sources"].map { repo.appendingPathComponent($0) }
        let engines = repo.appendingPathComponent("ios/Engines")
        for engine in (try? FileManager.default.contentsOfDirectory(at: engines, includingPropertiesForKeys: nil)) ?? [] {
            roots.append(engine.appendingPathComponent("Sources"))
        }
        let guardado = #/nonisolated\(unsafe\)[^=]*static var \w+\s*:\s*\(+(?!@Sendable)[^=]*->/#
        XCTAssertTrue("nonisolated(unsafe) public static var x: (() -> Int)?".contains(guardado), "la regla atrapa uno sin la marca")
        XCTAssertFalse("nonisolated(unsafe) public static var x: (@Sendable () -> Int)?".contains(guardado))
        var offenders: [String] = [], revisados = 0
        for root in roots {
            guard let files = FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil)?.allObjects else { continue }
            for case let file as URL in files where file.pathExtension == "swift" {
                revisados += 1
                for (i, line) in try String(contentsOf: file, encoding: .utf8).components(separatedBy: "\n").enumerated()
                where line.contains(guardado) {
                    offenders.append("\(file.lastPathComponent):\(i + 1)")
                }
            }
        }
        XCTAssertGreaterThan(revisados, 100)
        XCTAssertEqual(offenders, [], "Un cierre guardado para otro hilo se marca `@Sendable`")
    }
}

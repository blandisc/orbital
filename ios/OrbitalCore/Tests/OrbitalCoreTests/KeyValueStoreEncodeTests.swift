import XCTest
@testable import OrbitalCore

/// Si un valor no se puede guardar como JSON, lo guardado antes se queda (antes se borraba).
final class KeyValueStoreEncodeTests: XCTestCase {
    func testUnValorQueNoSePuedeArmarNoBorraLoAnterior() {
        let kv = InMemoryKeyValueStore()
        kv.setEncoded("k", [1.5])
        kv.setEncoded("k", [Double.nan])   // JSONEncoder no acepta NaN
        XCTAssertEqual(kv.decoded([Double].self, "k"), [1.5])
    }
}

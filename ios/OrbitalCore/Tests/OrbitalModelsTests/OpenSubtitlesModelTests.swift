import XCTest
@testable import OrbitalCore
@testable import OrbitalModels

/// Conectar OpenSubtitles (la guía y Ajustes › Cuentas): sin usuario no se manda nada, dos toques no mandan dos
/// conexiones y el error de la vez pasada se borra al volver a escribir (revisión del 29 nov 2026).
@MainActor
final class OpenSubtitlesModelTests: XCTestCase {
    let login = "https://api.opensubtitles.com/api/v1/login"

    func makeModel(_ http: FakeHTTP) -> OpenSubtitlesModel {
        OpenSubtitlesModel(api: OpenSubtitlesAPI(http: http, apiKey: "app-key", secrets: InMemorySecrets(), version: "1.2", languages: { ["es"] }))
    }

    func testWithoutAUserNothingIsSent() async {
        let http = FakeHTTP()
        let model = makeModel(http)
        await model.connect(username: "   ", password: "secreta")
        await model.connect(username: "fer", password: "")
        XCTAssertFalse(http.calls.contains(login), "la tecla «Ir» sin usuario no manda el login")
        XCTAssertNil(model.error)
    }

    func testTwoTapsSendOneLogin() async {
        let http = FakeHTTP()
        http.json[login] = ["token": "jwt", "base_url": "api.opensubtitles.com", "status": 200, "user": ["allowed_downloads": 20]]
        http.delays[login] = 200
        let model = makeModel(http)
        async let first = model.connect(username: "fer", password: "secreta")
        async let second = model.connect(username: "fer", password: "secreta")
        let results = await [first, second]
        XCTAssertEqual(http.calls.filter { $0 == login }.count, 1)
        XCTAssertEqual(results.filter { $0 == nil }.count, 1, "solo la que conectó dice «listo»: la otra no avanza la guía")
        XCTAssertTrue(model.connected)
    }

    func testTypingAgainClearsTheOldError() async {
        let http = FakeHTTP()
        http.statuses[login] = 401
        http.json[login] = ["message": "Error"]
        let model = makeModel(http)
        await model.connect(username: "fer", password: "mala")
        XCTAssertNotNil(model.error)
        model.clearError()
        XCTAssertNil(model.error)
        await model.connect(username: "fer", password: "mala")
        await model.refresh()
        XCTAssertNil(model.error, "al volver a abrir, el error de otra vez no sigue en rojo")
    }

    func testWithoutPasswordItIsNotDone() async {
        let model = makeModel(FakeHTTP())
        let reason = await model.connect(username: "fer", password: "")
        XCTAssertNotNil(reason, "sin contraseña no devuelve «listo»")
        XCTAssertFalse(model.connected)
    }
}

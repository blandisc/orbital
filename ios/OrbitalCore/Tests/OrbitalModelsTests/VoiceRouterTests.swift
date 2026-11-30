import XCTest
@testable import OrbitalCore
@testable import OrbitalModels

/// La voz del iPhone: qué atiende el teléfono y qué llega a la consola, contra el corpus compartido con la consola
/// (`tests/fixtures/voice/corpus.json`) y contra frases hechas para romperlo.
final class VoiceRouterTests: XCTestCase {
    func testEveryPhraseOfTheSharedCorpusGoesWhereItShould() throws {
        let corpus = try Fixtures.json("voice/corpus.json")
        let phrases = try XCTUnwrap(corpus["phrases"]?.array)
        XCTAssertGreaterThan(phrases.count, 100)
        for row in phrases {
            let text = try XCTUnwrap(row["text"]?.string)
            let route = VoiceRouter.route(text)
            switch row["phone"]?.string {
            case "download": XCTAssertEqual(route, .download(title: row["title"]?.string), text)
            case "continueHere": XCTAssertEqual(route, .continueHere, text)
            case "key":
                let key = try XCTUnwrap(row["key"]?.string)
                XCTAssertEqual(route, .key(try XCTUnwrap(OrbitalRemote.InputAction(rawValue: key))), text)
            case "console": XCTAssertEqual(route, .console(try XCTUnwrap(row["send"]?.string)), text)
            default:
                // Lo de la TV llega a la consola: sin el ruido del dictado, nunca vacío.
                guard case .console(let sent) = route else { return XCTFail("\(text) → \(route)") }
                XCTAssertFalse(sent.isEmpty, text)
                XCTAssertFalse(sent.lowercased().contains("por favor"), text)
                XCTAssertFalse(sent.lowercased().hasPrefix("orbital"), text)
            }
        }
    }

    func testDictationNoiseIsCleaned() {
        XCTAssertEqual(VoiceRouter.clean("Pon El Viaje De Chihiro, por favor."), "Pon El Viaje De Chihiro")
        XCTAssertEqual(VoiceRouter.clean("Orbital, pon Dune"), "pon Dune")
        XCTAssertEqual(VoiceRouter.clean("Oye Orbital pon Dune"), "pon Dune")
        XCTAssertEqual(VoiceRouter.clean("Por favor pon Dune."), "pon Dune")
        XCTAssertEqual(VoiceRouter.clean("¿Qué estoy viendo?"), "Qué estoy viendo")
        XCTAssertEqual(VoiceRouter.route("   "), .nothing)
        XCTAssertEqual(VoiceRouter.route("Por favor."), .nothing)
    }

    func testPhrasesThatLookLikePhoneOrKeysButAreForTheTV() {
        XCTAssertEqual(VoiceRouter.route("Baja el volumen"), .console("Baja el volumen"), "«baja» sin el teléfono es el volumen de la TV")
        XCTAssertEqual(VoiceRouter.route("Regresa 10 segundos"), .console("Regresa 10 segundos"), "con algo más ya no es la tecla Atrás")
        XCTAssertEqual(VoiceRouter.route("Sigue"), .console("Sigue"), "«sigue» a secas es quitar la pausa en la TV")
        XCTAssertEqual(VoiceRouter.route("Sigue viendo The Office"), .console("Sigue viendo The Office"))
        XCTAssertEqual(VoiceRouter.route("Pon Dune"), .console("Pon Dune"))
        XCTAssertEqual(VoiceRouter.route("Descarga la película de Dune"), .download(title: "dune"))
        XCTAssertEqual(VoiceRouter.route("Bájalo al teléfono"), .download(title: nil))
        XCTAssertEqual(VoiceRouter.route("Síguela en mi celular"), .continueHere)
    }

    func testBasicEnglishBecomesWhatTheConsoleUnderstands() {
        XCTAssertEqual(VoiceRouter.route("Play The Office"), .console("pon the office"))
        XCTAssertEqual(VoiceRouter.route("Pause."), .console("pausa"))
        XCTAssertEqual(VoiceRouter.route("What's playing?"), .console("que estoy viendo"))
        XCTAssertEqual(VoiceRouter.route("Subtitles in English"), .console("subtitulos en ingles"))
        XCTAssertEqual(VoiceRouter.route("Search for Dune"), .console("busca dune"))
    }

    func testLatinAndCastilianSpanishBecomeTheDub() {
        XCTAssertEqual(VoiceRouter.route("In Latin Spanish"), .console("en latino"))
        XCTAssertEqual(VoiceRouter.route("Audio in Castilian"), .console("en castellano"))
        XCTAssertEqual(VoiceRouter.route("In Spanish"), .console("en espanol"), "«español» a secas: cualquiera de los dos")
        XCTAssertEqual(VoiceRouter.route("Subtitles in Spanish"), .console("subtitulos en espanol"))
        XCTAssertEqual(VoiceRouter.route("Subtitles in latino"), .console("subtitulos en latino"))
        XCTAssertEqual(VoiceRouter.route("Play The Simpsons in Castilian Spanish"), .console("pon the simpsons en castellano"))
        XCTAssertEqual(VoiceRouter.route("Play Into the Woods"), .console("pon into the woods"), "«in» dentro del título no es un idioma")
        XCTAssertEqual(VoiceRouter.route("Pon Los Simpson siempre en latino"), .console("Pon Los Simpson siempre en latino"))
    }
}

@MainActor
final class VoiceAssistantTests: XCTestCase {
    private func connected() throws -> ServicesRig {
        let rig = try ServicesRig()
        rig.services.settings.update { $0.orbitalAddress = "tv.example"; $0.orbitalEnabled = true }
        rig.secrets.set(SecretKey.orbitalToken, "tok")
        return rig
    }

    func testConsoleCommandsGoToVoiceAndKeysToInput() async throws {
        let rig = try connected()
        rig.http.json["https://tv.example/api/voice"] = ["ok": true, "speech": "Poniendo El viaje de Chihiro."]
        rig.http.json["https://tv.example/api/companion/input"] = ["ok": true]
        let assistant = VoiceAssistant(services: rig.services, tvNow: TVNowModel(rig.services))
        let played = await assistant.handle("Orbital, pon El viaje de Chihiro, por favor.")
        XCTAssertEqual(played, .init(ok: true, speech: "Poniendo El viaje de Chihiro.", heard: "pon El viaje de Chihiro"))
        XCTAssertEqual(rig.http.bodies("https://tv.example/api/voice").first.flatMap { JSON.parse($0)?["text"]?.string }, "pon El viaje de Chihiro",
                       "a la consola llega limpio")
        _ = await assistant.handle("Atrás")
        XCTAssertEqual(rig.http.bodies("https://tv.example/api/companion/input").first.flatMap { JSON.parse($0)?["action"]?.string }, "back")
    }

    /// «Atrás» o «Pausar la TV» sin que la TV conteste: se dice, no «Listo» ni «En pausa» (revisión del 30 nov 2026).
    func testAKeyOrControlTheTVNeverGotSaysSo() async throws {
        let rig = try connected()
        rig.http.statuses["https://tv.example/api/companion/input"] = 503
        let tvNow = TVNowModel(rig.services)
        let back = await VoiceAssistant(services: rig.services, tvNow: tvNow).handle("Atrás")
        XCTAssertFalse(back.ok)
        XCTAssertEqual(back.speech, "La TV no contesta")
        rig.http.offline = true
        let paused = await tvNow.control("pause")
        XCTAssertFalse(paused, "Siri ya no dice «En pausa»")
    }

    func testPhoneOnlyCommandsWithNothingOnTheTVSaySo() async throws {
        let rig = try connected()
        let assistant = VoiceAssistant(services: rig.services, tvNow: TVNowModel(rig.services))
        let here = await assistant.handle("Ponlo aquí")
        XCTAssertFalse(here.ok); XCTAssertFalse(here.continueHere)
        let download = await assistant.handle("Descárgalo en el iPhone")
        XCTAssertEqual(download, .init(ok: false, speech: "No hay nada en la TV para descargar.", heard: "Descárgalo en el iPhone"))
    }

    /// «Descarga X» baja X o nada: sin red lo dice, otro título no se baja en su lugar, la película gana a la serie que se llama
    /// igual y «esto» es lo de la TV (revisión del 30 nov 2026).
    func testDownloadingByNameNeverTakesAnotherTitle() async throws {
        let rig = try connected()
        let assistant = VoiceAssistant(services: rig.services, tvNow: TVNowModel(rig.services))
        XCTAssertEqual(VoiceRouter.route("Descarga esto"), .download(title: nil))
        XCTAssertEqual(VoiceRouter.route("Bájame lo que estoy viendo"), .download(title: nil))
        let base = "https://v3-cinemeta.strem.io/catalog"
        func meta(_ id: String, _ name: String) -> JSON { ["id": .string(id), "name": .string(name), "poster": ""] }
        rig.http.json["\(base)/movie/top/search=Dune%20parte%20dos.json"] = ["metas": [meta("tt1", "Dune")]]
        rig.http.json["\(base)/series/top/search=Dune%20parte%20dos.json"] = ["metas": []]
        let other = await assistant.handle("Descarga Dune parte dos")
        XCTAssertFalse(other.ok); XCTAssertFalse(other.speech.hasPrefix("Descargando"), "no baja otra película")
        rig.http.json["\(base)/movie/top/search=Fargo.json"] = ["metas": [meta("tt0116282", "Fargo")]]
        rig.http.json["\(base)/series/top/search=Fargo.json"] = ["metas": [meta("tt2802850", "Fargo")]]
        let fargo = await assistant.handle("Descarga Fargo")
        XCTAssertFalse(fargo.speech.contains("es una serie"), "la película que se llama igual")
        rig.http.offline = true
        let offline = await assistant.handle("Descarga Amélie")
        XCTAssertFalse(offline.speech.hasPrefix("No encontré"), "sin red no es culpa del nombre: \(offline.speech)")
        rig.http.offline = false
        rig.http.prefix["\(base)/movie/top/search="] = ["metas": []]; rig.http.prefix["\(base)/series/top/search="] = ["metas": []]
        let missing = await assistant.handle("Descarga Amélie")
        XCTAssertEqual(missing.speech, "No encontré Amélie.", "como se dijo, no «amelie»")
    }

    /// Desde Siri la app está en segundo plano y no sondea: «síguela aquí» pregunta qué se ve en vez de decir que nada.
    func testPhoneCommandsAskWhatIsOnTheTVWhenNotPolling() async throws {
        let rig = try connected()
        let playing: JSON = .object(["kind": .string("movie"), "live": .bool(false), "title": .string("Interstellar"),
                                     "position": .int(10), "duration": .int(100), "paused": .bool(false)])
        rig.http.json["https://tv.example/api/companion/now"] = .object(["playing": playing])
        let tvNow = TVNowModel(rig.services)
        XCTAssertNil(tvNow.now)
        let here = await VoiceAssistant(services: rig.services, tvNow: tvNow).handle("Síguela en mi iPhone")
        XCTAssertTrue(here.continueHere)
        XCTAssertEqual(tvNow.now?.title, "Interstellar")
    }

    /// Lo que entendió la consola gana a lo que mandó el iPhone (ella lo deja más limpio).
    func testHeardComesFromTheConsoleWhenItSendsIt() async throws {
        let rig = try connected()
        rig.http.json["https://tv.example/api/voice"] = ["ok": true, "speech": "Pausado.", "heard": "pausa"]
        let outcome = await VoiceAssistant(services: rig.services, tvNow: TVNowModel(rig.services)).handle("pausa la tele porfa")
        XCTAssertEqual(outcome.heard, "pausa")
    }

    func testAnUnreachableOrbitalIsSaidOutLoud() async throws {
        let rig = try connected()   // /api/voice no contesta (404 en el falso): la consola no está
        let assistant = VoiceAssistant(services: rig.services, tvNow: TVNowModel(rig.services))
        let outcome = await assistant.handle("pausa")
        XCTAssertFalse(outcome.ok)
        XCTAssertFalse(outcome.speech.isEmpty, "siempre se dice algo, nunca silencio")
    }

    /// Dos con el mismo nombre: la consola manda las opciones y tocar una la pone en la TV.
    func testChoicesArriveAndTappingOnePlaysIt() async throws {
        let rig = try connected()
        let dune84: JSON = ["id": "a", "title": "Dune", "subtitle": "Película · 1984", "kind": "movie", "meta_id": "tt0087182"]
        let dune21: JSON = ["id": "b", "title": "Dune", "subtitle": "Película · 2021", "kind": "movie", "meta_id": "tt1160419"]
        rig.http.json["https://tv.example/api/voice"] = ["ok": true, "speech": "Encontré varias.", "choices": .array([dune84, dune21, ["title": "sin id"]])]
        rig.http.json["https://tv.example/api/stremio/play"] = ["ok": true]
        let assistant = VoiceAssistant(services: rig.services, tvNow: TVNowModel(rig.services))
        let asked = await assistant.handle("pon Dune")
        XCTAssertEqual(asked.choices.map(\.metaID), ["tt0087182", "tt1160419"], "sin meta_id no se puede poner: se omite")
        let played = await assistant.choose(asked.choices[1])
        XCTAssertTrue(played.ok)
        let body = rig.http.bodies("https://tv.example/api/stremio/play").first.flatMap { JSON.parse($0) }
        XCTAssertEqual(body?["id"]?.string, "tt1160419")
        XCTAssertEqual(body?["video_id"]?.string, "tt1160419")
    }
}

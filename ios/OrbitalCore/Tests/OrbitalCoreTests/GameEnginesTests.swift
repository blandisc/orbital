import Foundation
import XCTest
@testable import OrbitalCore

final class GameEnginesTests: XCTestCase {
    private func state(aqui: String, acordada: String, at: Double) -> EngineLink.SaveState {
        let json = #"{"aqui":"\#(aqui)","acordada":"\#(acordada)","nota":"","fecha":\#(at)}"#
        return try! JSONDecoder().decode(EngineLink.SaveState.self, from: Data(json.utf8))
    }

    /// Orbital nunca dice «ya está en la TV» con un estado de antes de que abrieras el juego (UX1-B).
    func testNeverClaimsTheTVHasItWithoutProof() {
        let opened = Date(timeIntervalSince1970: 1000)
        XCTAssertEqual(GameSaveNews.from(state(aqui: "a", acordada: "a", at: 900), since: opened), .uploading)
        XCTAssertEqual(GameSaveNews.from(nil, since: opened), .uploading)
        XCTAssertEqual(GameSaveNews.from(state(aqui: "b", acordada: "b", at: 1100), since: opened), .reachedTV)
        XCTAssertEqual(GameSaveNews.from(state(aqui: "b", acordada: "a", at: 1100), since: opened), .waiting)
    }

    func testBeforePlaying() {
        XCTAssertEqual(GameSaveNews.from(state(aqui: "a", acordada: "a", at: 900), since: nil), .agreed(at: Date(timeIntervalSince1970: 900)))
        XCTAssertEqual(GameSaveNews.from(state(aqui: "b", acordada: "a", at: 900), since: nil), .waiting)
        XCTAssertEqual(GameSaveNews.from(nil, since: nil), .unknown)
    }

    /// Cada juego abre un motor conocido, y Orbital puede preguntar por todos (si falta uno en Info.plist, canOpenURL miente).
    func testEveryGameOpensAQueriedEngine() throws {
        for game in PhoneGame.known {
            XCTAssertEqual(game.launch.scheme, game.engine.scheme, game.id)
            XCTAssertTrue(GameEngine.queriedSchemes.contains(game.engine.scheme), game.id)
        }
        let yml = try String(contentsOf: URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().appendingPathComponent("../../../App/project.yml").standardized, encoding: .utf8)
        for scheme in GameEngine.queriedSchemes { XCTAssertTrue(yml.contains(scheme), "Falta \(scheme) en LSApplicationQueriesSchemes") }
    }

    func testMatchesTheTVTitles() {
        XCTAssertEqual(PhoneGame.matching(tvTitle: "Pikmin (USA)")?.id, "pikmin")
        XCTAssertEqual(PhoneGame.matching(tvTitle: "Luigi’s Mansion 3")?.id, "lm3")
        XCTAssertEqual(PhoneGame.matching(tvTitle: "Call of Duty: Black Ops II")?.id, "bo2")
        XCTAssertEqual(PhoneGame.matching(tvTitle: "Pokémon Esmeralda")?.id, "emerald")
        XCTAssertNil(PhoneGame.matching(tvTitle: "Super Smash Bros. Ultimate"))
    }

    /// Las partidas que se juntan solas usan los mismos ids que la TV (orbital/saves.py).
    func testPartidasMatchTheTVSlots() {
        // Fase 6: Esmeralda, Mario Kart 8 y Luigi's Mansion 3 (partidas-mecanismo.md › «Los lugares»).
        let slots: Set = ["pikmin", "xbox360-perfiles", "mario-party-superstars", "god-of-war-3", "xbox-disco",
                          "pokemon-esmeralda", "mario-kart-8", "luigis-mansion-3"]
        for game in PhoneGame.known { if let p = game.partida { XCTAssertTrue(slots.contains(p), p) } }
    }
}

final class LibraryGamesTests: XCTestCase {
    func testReadsTheTVGamesWithTheirArt() throws {
        let json = JSON.parse(Data(#"{"games":[{"id":"emu:switch/Luigi's Mansion 3.nsp","title":"Luigi's Mansion 3","system":"Nintendo Switch","last_played":1000,"playtime":3600,"favorite":true,"hero":true,"logo":false},{"title":"sin id"}]}"#.utf8))
        let games = OrbitalRemote.parseGames(json, base: URL(string: "https://legion.ts.net:8711"))
        XCTAssertEqual(games.count, 1)
        let lm = try XCTUnwrap(games.first)
        XCTAssertEqual(lm.lastPlayed, Date(timeIntervalSince1970: 1000))
        XCTAssertEqual(lm.playtimeSeconds, 3600)
        XCTAssertTrue(lm.favorite)
        XCTAssertNil(lm.logo)
        XCTAssertEqual(lm.hero?.absoluteString, "https://legion.ts.net:8711/api/art/emu:switch%2FLuigi's%20Mansion%203.nsp?kind=hero&w=1920")
    }

    /// NB4 paso 1: lo que pesa un juego, si se puede bajar, y la lista de sus archivos (como la manda la TV:
    /// tests/test_phone_games.py).
    func testReadsTheSizeAndTheFilesToDownload() throws {
        let json = JSON.parse(Data(#"{"games":[{"id":"emu:gba:1","title":"Pokemon - Esmeralda","system":"Game Boy Advance","phone":"emerald","size":16777216,"file":true},{"id":"emu:gba:2","title":"Otro","system":"Game Boy Advance"}]}"#.utf8))
        let games = OrbitalRemote.parseGames(json, base: nil)
        XCTAssertEqual(games.map(\.bytes), [16_777_216, 0])
        XCTAssertEqual(games.map(\.file), [true, false], "una TV de antes no dice nada: no se baja")
        let withEngine = OrbitalRemote.parseGames(JSON.parse(Data(#"{"games":[{"id":"a","title":"Pikmin","system":"gc","engine":"icube","launch":"GPIE01","problem":"demasiados"}]}"#.utf8)), base: nil)
        XCTAssertEqual(withEngine.first?.engine, "icube")
        XCTAssertEqual(withEngine.first?.launch, "GPIE01")
        XCTAssertEqual(withEngine.first?.problem, "demasiados")
        XCTAssertNil(withEngine.first?.update, "sin actualización la TV no manda nada")
        // Fase 7: la ficha dice «Con su actualización · 1 extra» como la TV (`phone_games.extras_of`).
        let mk8 = OrbitalRemote.parseGames(JSON.parse(Data(#"{"games":[{"id":"s","title":"Mario Kart 8 Deluxe","system":"switch","update":"MK8 [UPD] [0100152000022800][v1507328].nsp","dlc":1}]}"#.utf8)), base: nil)
        XCTAssertEqual(mk8.first?.update, "MK8 [UPD] [0100152000022800][v1507328].nsp")
        XCTAssertEqual(mk8.first?.extras, 1)
        let files = try XCTUnwrap(OrbitalRemote.parseGameFiles(JSON.parse(Data(#"{"id":"emu:gba:1","phone":"emerald","size":16777216,"version":"3f2a","files":[{"path":"GOW3/PS3_GAME/EBOOT.BIN","size":16777216,"mtime":1,"sha256":"ab12"}]}"#.utf8))))
        XCTAssertEqual(files.files, [.init(path: "GOW3/PS3_GAME/EBOOT.BIN", bytes: 16_777_216, sha256: "ab12")])
        XCTAssertEqual(files.version, "3f2a")
        XCTAssertNil(OrbitalRemote.parseGameFiles(JSON.parse(Data(#"{"id":"x","version":"v","files":[]}"#.utf8))), "sin archivos no hay nada que bajar")
        // Fase 8: «Llevar conmigo» y cada archivo con su id en tu OneDrive (solo si está completo en esta versión).
        let carried = OrbitalRemote.parseGames(JSON.parse(Data(#"{"games":[{"id":"a","title":"Kirby","system":"gba","cloud":{"carry":true,"state":"subiendo","done":4,"total":10,"how":""}},{"id":"b","title":"Pikmin","system":"gc","cloud":{"carry":false,"state":null}}]}"#.utf8)), base: nil)
        XCTAssertEqual(carried.first?.cloud, OrbitalRemote.Cloud(state: "subiendo", done: 4, total: 10))
        XCTAssertEqual(carried.first?.cloud?.fraction, 0.4)
        XCTAssertNil(carried.last?.cloud, "no lo llevas: nada de nube")
        let inCloud = try XCTUnwrap(OrbitalRemote.parseGameFiles(JSON.parse(Data(#"{"id":"x","version":"v","cloud":true,"files":[{"path":"a.gba","size":4,"onedrive":"id1"}]}"#.utf8))))
        XCTAssertTrue(inCloud.cloud)
        XCTAssertEqual(inCloud.files.first?.onedrive, "id1")
        let half = try XCTUnwrap(OrbitalRemote.parseGameFiles(JSON.parse(Data(#"{"id":"x","version":"v","cloud":true,"files":[{"path":"a","size":4,"onedrive":"id1"},{"path":"b","size":4}]}"#.utf8))))
        XCTAssertFalse(half.cloud, "a un archivo le falta su id: no se baja de la nube")
        let url = try XCTUnwrap(OrbitalRemote.gameFileURL(base: URL(string: "https://legion.ts.net:8711")!, id: "emu:gba:1", path: "GOW3/PS3 GAME/a&b.bin"))
        XCTAssertEqual(url.absoluteString, "https://legion.ts.net:8711/api/companion/games/file?id=emu:gba:1&path=GOW3/PS3%20GAME/a%26b.bin")
    }

    /// Un iPhone recién estrenado (1 dic 2026): sin registro de bajada, la ficha decía «Jugar» y la app abría vacía. Con
    /// la app nueva (lee la carpeta compartida) solo Orbital pone el juego ahí: sin registro, está en la TV y se puede bajar.
    func testWithoutADownloadAGameWithTheNewAppIsNotHere() throws {
        defer { GameEngine.isInstalledNew = { _ in true } }
        GameEngine.isInstalledNew = { _ in true }
        for game in PhoneGame.known where game.readsShared {
            XCTAssertFalse(game.assumedCopiedByHand, "\(game.id): sin bajada no está en el iPhone")
            XCTAssertEqual(PhoneGame.placement(file: true, state: nil, byHand: game.assumedCopiedByHand), .tv(downloadable: true), game.id)
        }
        GameEngine.isInstalledNew = { _ in false }
        let pikmin = try XCTUnwrap(PhoneGame.of("pikmin"))
        XCTAssertTrue(pikmin.assumedCopiedByHand, "con la app de antes, lo copiado a mano sigue contando")
    }

    /// «Jugar» abre el juego, no la app con un aviso: una app ajena (sin buzón) recibe la dirección que su código entiende.
    /// XeniOS con `xenios://` solo decía «enlace no válido» (1 dic 2026); su forma es `launch?title-id=`.
    func testEveryGameOpensStraightIntoTheGame() {
        // Una app que tu Mac arma (nxnative: Luigi's Mansion 3, Mario Kart 8) ES el juego: su esquema solo abre ese juego.
        for game in PhoneGame.known where !game.engine.ours && !game.engine.fromMac {
            XCTAssertNotNil(game.launch.host, "\(game.id): \(game.launch) no dice qué juego abrir")
        }
        for game in PhoneGame.known where game.engine.fromMac {
            XCTAssertEqual(game.launch.scheme, game.engine.scheme, "\(game.id): se abre con el esquema de su propia app")
        }
        let url = GameEngine.xenios.launchURL(hint: "415608c3", title: "Call of Duty")
        XCTAssertEqual(url.absoluteString, "xenios://launch?title-id=415608C3")
        XCTAssertEqual(PhoneGame.of("bo2")?.launchHint, "415608C3")
    }

    /// 11 dic 2026 (Fer: «no reconoce el Mario Party»): Superstars quedó con una app que la Mac no sabía rearmar y la pantalla
    /// de carga mandaba a un botón que no salía. Todo juego de Switch tiene camino: su app es la que arma tu Mac, con el
    /// esquema que la Mac le pone, y el iPhone puede preguntar por ella.
    func testEverySwitchGameHasAWayToGetItsApp() {
        for engine in GameEngine.all where engine.isSwitchApp && engine.id != GameEngine.nxApp.id {
            XCTAssertTrue(engine.fromMac, "\(engine.id): un Switch lo arma tu Mac")
            XCTAssertTrue(engine.scheme.hasPrefix("mx.iracheta.orbital."), "\(engine.id): con el esquema que le pone tu Mac")
            XCTAssertTrue(GameEngine.queriedSchemes.contains(engine.scheme), "\(engine.id): el iPhone sabe si ya está")
        }
        for game in PhoneGame.known where game.engine.isSwitchApp {
            XCTAssertEqual(game.launch.scheme, game.engine.scheme, "\(game.id): abre la app que armó tu Mac")
        }
    }

    /// NB4: la ficha sabe dónde está el juego por lo que dejó quien lo baja en el llavero compartido.
    func testWhereTheGameIsFollowsTheDownload() throws {
        func state(_ nota: String, _ done: Int64 = 50) -> EngineLink.DownloadState { .init(bajado: done, total: 200, nota: nota) }
        XCTAssertEqual(PhoneGame.placement(file: true, state: nil), .phone, "los que se copiaron a mano siguen aquí")
        XCTAssertEqual(PhoneGame.placement(file: true, state: state("bajando")), .downloading(0.25, stopped: false))
        XCTAssertEqual(PhoneGame.placement(file: true, state: state("pausa")), .downloading(0.25, stopped: true))
        XCTAssertEqual(PhoneGame.placement(file: true, state: state("sin red")), .downloading(0.25, stopped: true))
        XCTAssertEqual(PhoneGame.placement(file: true, state: state("listo", 200)), .phone)
        XCTAssertEqual(PhoneGame.placement(file: true, state: state("quitado", 0)), .tv(downloadable: true))
        XCTAssertEqual(PhoneGame.placement(file: false, state: state("quitado", 0)), .tv(downloadable: false), "TV de antes: no hay qué bajar")
        let json = Data(#"{"version":"v","bajado":10,"total":40,"nota":"bajando","fecha":1}"#.utf8)
        let states = EngineLink.decodeDownloads([("bajada.gow3", json), ("estado.pikmin", json), ("bajada.roto", Data("x".utf8))])
        XCTAssertEqual(states.keys.sorted(), ["gow3"])
        XCTAssertEqual(states["gow3"]?.fraction, 0.25)
    }

    /// Fase 4 (IN5-A): Orbital baja todo; las apps nuestras que ya leen la carpeta compartida ofrecen «Bajar», las demás
    /// nuestras todavía no (el juego quedaría donde su app no lo ve), y las de «Abrir con…» siempre.
    func testOrbitalDownloadsEverythingForAppsThatReadTheSharedFolder() throws {
        let gow = try XCTUnwrap(PhoneGame.of("gow3"))
        let pikmin = try XCTUnwrap(PhoneGame.of("pikmin"))
        XCTAssertTrue(pikmin.readsShared)
        XCTAssertTrue(pikmin.canDownload, "iCube lee la carpeta compartida")
        XCTAssertFalse(pikmin.engine.opensWith, "sin copia doble")
        XCTAssertTrue(PhoneGame.of("emerald")?.canDownload ?? false)
        XCTAssertTrue(gow.canDownload, "Olympus ya lee la carpeta compartida")
        XCTAssertFalse(PhoneGame.of("emerald")?.engine.opensWith ?? true, "Delta es nuestra: sin «Abrir con…» ni copia doble")
        XCTAssertTrue(PhoneGame.of("bo2")?.engine.opensWith ?? false, "XeniOS es ajena: «Abrir con…»")
        defer { GameEngine.isInstalledNew = { _ in true } }
        // Con la versión de antes en el iPhone (no dijo nada en la carpeta compartida): sin buzón ni «Bajar» que no haga
        // nada; Delta, mientras, con «Abrir con…».
        GameEngine.isInstalledNew = { $0 == "icube" }
        XCTAssertFalse(gow.canDownload)
        XCTAssertFalse(GameEngine.olympus.usesMailbox)
        XCTAssertEqual(gow.openURL, gow.launch, "con la de antes, la dirección de siempre")
        XCTAssertTrue(GameEngine.icube.usesMailbox)
        XCTAssertTrue(PhoneGame.of("emerald")?.engine.opensWith ?? false)
        XCTAssertTrue(PhoneGame.of("emerald")?.canDownload ?? false)
        XCTAssertFalse(PhoneGame.of("mps")?.canDownload ?? true, "Superstars es un Switch: no se baja, lo arma tu Mac")
        XCTAssertTrue(PhoneGame.enginesReadingShared.isSubset(of: Set(GameEngine.all.filter(\.ours).map(\.id))))
    }

    /// Fase 1 (IN3-A): por consola, no por juego. Un GBA que nadie anotó se juega en Delta; uno de PS2, en la TV.
    func testEveryGameOfAConsoleWithAppAppearsByItself() throws {
        let kirby = try XCTUnwrap(PhoneGame.forTV(id: "emu:gba:Kirby (USA).gba", title: "Kirby", system: "gba"))
        XCTAssertEqual(kirby.engine, .delta)
        XCTAssertEqual(kirby.id, "tv-emu-gba-Kirby--USA--gba")
        XCTAssertFalse(kirby.known)
        XCTAssertNil(kirby.partida)
        XCTAssertEqual(PhoneGame.forTV(id: "x", title: "Kirby", system: "Game Boy Advance")?.engine, .delta, "TV de antes: por el nombre")
        XCTAssertEqual(PhoneGame.forTV(id: "x", title: "Ico", system: "ps2", engine: nil), nil)
        XCTAssertEqual(PhoneGame.forTV(id: "x", title: "Halo", system: "", engine: "dukex")?.engine, .dukex, "manda lo que diga la TV")
        // Los conocidos siguen con su partida, y lo que la TV sabe abre directo en el juego.
        let bf2 = try XCTUnwrap(PhoneGame.forTV(id: "x", title: "Star Wars Battlefront II", system: "xbox", hint: "4C410015"))
        XCTAssertEqual(bf2.partida, "xbox-disco")
        XCTAssertEqual(bf2.launch.absoluteString, "dukex://launch?titleid=4C410015&title=Star%20Wars%20Battlefront%20II")
        let halo = try XCTUnwrap(PhoneGame.forTV(id: "x", title: "Halo", system: "xbox", hint: nil))
        XCTAssertEqual(halo.launch.absoluteString, "dukex://", "sin Title ID, DukeX abre en su lista")
        XCTAssertEqual(PhoneGame.forTV(id: "x", title: "Wind Waker", system: "gc", hint: "GZLE01")?.launch.absoluteString,
                       "dolphinios://play?id=GZLE01")
        // Switch sin emulador (IN-A · MC-A): cada juego es su propia app que arma tu Mac; nada se baja de la TV.
        XCTAssertEqual(PhoneGame.forTV(id: "x", title: "Smash Bros", system: "switch")?.engine, .nxApp)
        XCTAssertFalse(PhoneGame.forTV(id: "x", title: "Smash Bros", system: "switch", engine: "melonx")?.canDownload ?? true,
                       "una TV de antes que todavía dice «melonx» lleva al camino de la Mac")
        XCTAssertEqual(PhoneGame.of("mk8")?.launch.absoluteString, "mx.iracheta.orbital.mk8://")
        XCTAssertEqual(PhoneGame.placement(file: true, state: nil, byHand: false), .tv(downloadable: true),
                       "uno que llegó por su consola está en la TV hasta que lo bajes")
    }

    /// Partidas por consola (2 dic 2026, Kirby bajó sin su partida): la de la TV viene en el renglón y manda sobre la tabla,
    /// Esmeralda incluida; un juego de GBA dentro se junta con esa, nunca con un id inventado aquí («tv-…»).
    func testConsoleGamesUseTheTVSave() throws {
        let json = JSON.parse(Data(#"{"games":[{"id":"emu:gba:Kirby (USA).gba","title":"Kirby & The Amazing Mirror","system":"gba","engine":"delta","partida":"gba-kirby-the-amazing-mirror-usa"},{"id":"emu:gba:Pokemon - Emerald.gba","title":"Pokemon - Esmeralda","system":"gba","partida":"gba-pokemon-emerald"},{"id":"emu:gba:Viejo.gba","title":"Viejo","system":"gba","partida":""}]}"#.utf8))
        let rows = OrbitalRemote.parseGames(json, base: nil)
        XCTAssertEqual(rows.map(\.partida), ["gba-kirby-the-amazing-mirror-usa", "gba-pokemon-emerald", nil])
        let phones = rows.map { PhoneGame.forTV(id: $0.id, title: $0.title, system: $0.system, engine: $0.engine, hint: $0.launch, partida: $0.partida) }
        let kirby = try XCTUnwrap(phones[0])
        XCTAssertEqual(kirby.engine, .delta)
        XCTAssertEqual(InsideGame.partidaID(kirby), "gba-kirby-the-amazing-mirror-usa", "Kirby dentro se junta con su partida de la TV")
        XCTAssertEqual(try XCTUnwrap(phones[1]).partida, "gba-pokemon-emerald", "la de la TV manda sobre la tabla")
        XCTAssertEqual(try XCTUnwrap(phones[1]).id, "emerald", "sigue siendo Esmeralda (su carpeta y su bajada)")
        XCTAssertNil(try XCTUnwrap(phones[2]).partida, "TV de antes: como hoy")
        XCTAssertEqual(PhoneGame.forTV(id: "x", title: "Pokemon - Esmeralda", system: "gba")?.partida, "pokemon-esmeralda",
                       "TV de antes: la de la tabla")
    }

    /// El modo rápido solo lo piden las apps que lo necesitan, y StikDebug se reconoce por su esquema de hoy y el viejo.
    func testOnlyJITEnginesAskForStikDebug() {
        XCTAssertEqual(GameEngine.all.filter(\.needsJIT).map(\.id), ["dukex", "icube", "olympus", "xenios"])
        XCTAssertEqual(GameEngine.stikDebugSchemes, ["stikdebug", "stikjit"])
        XCTAssertTrue(GameEngine.queriedSchemes.contains("stikdebug"))
    }

    /// «Abrir con…» copia el juego a la otra app: un momento hay dos copias, y el aviso de espacio lo cuenta.
    func testOpenWithNeedsRoomForTwoCopies() {
        XCTAssertFalse(GameEngine.delta.opensWith, "Delta es nuestra: su versión nueva lee la carpeta compartida (la vieja, abajo)")
        XCTAssertTrue(GameEngine.xenios.opensWith)
        XCTAssertFalse(GameEngine.icube.opensWith)
    }

    /// Fase 3: lo que detuvo una bajada tiene nombre (la ficha dice qué pasó y qué hace el botón).
    func testDownloadIssuesHaveNames() {
        func issue(_ nota: String) -> EngineLink.DownloadState.Issue? { EngineLink.DownloadState(bajado: 0, total: 1, nota: nota).issue }
        XCTAssertEqual(issue("sin red"), .noNetwork)
        XCTAssertEqual(issue("sin TV"), .tvDown)
        XCTAssertEqual(issue("cambió"), .changed)
        XCTAssertEqual(issue("incompleto"), .incomplete)
        XCTAssertEqual(issue("sin espacio"), .noSpace)
        XCTAssertEqual(issue("falló 500"), .failed)
        XCTAssertNil(issue("bajando"))
        XCTAssertTrue(EngineLink.DownloadState(bajado: 0, total: 1, nota: "preparando").inProgress, "la TV calcula la huella: sigue «bajando»")
        let now = Date().timeIntervalSince1970
        XCTAssertTrue(EngineLink.DownloadState(bajado: 0, total: 1, nota: "preparando", fecha: now).inProgress)
        let left = EngineLink.DownloadState(bajado: 0, total: 1, nota: "preparando", fecha: now - 600)
        XCTAssertFalse(left.inProgress, "nadie la renueva: se cerró la app")
        XCTAssertEqual(left.issue, .failed, "con «Reintentar», no «Bajando» para siempre")
        XCTAssertEqual(issue("sin conexión"), .noNetwork)
    }
}

/// «Un problema siempre trae su arreglo», en las bajadas de juegos (fase 3, 30 nov 2026): toda nota con la que se detiene
/// una bajada (`JuegoBajada`) tiene su problema con nombre (`DownloadState.Issue`), y con eso su mensaje y su botón en la
/// ficha. Si alguien agrega una nota nueva sin nombrarla, la ficha se quedaría muda: esta prueba falla.
final class GameDownloadProblemsTests: XCTestCase {
    func testEveryStopHasANamedProblem() throws {
        var url = URL(fileURLWithPath: #filePath)
        for _ in 0..<5 { url.deleteLastPathComponent() }
        let file = url.appendingPathComponent("ios/Engines/OrbitalPartidas/Sources/OrbitalPartidas/JuegoBajada.swift")
        let text = try String(contentsOf: file, encoding: .utf8)
        // Las notas escritas a mano (`nota: "…"`) y las de cada falla (`case .sinRed: "…"` en `Falla.nota`).
        let regex = try NSRegularExpression(pattern: #"(?:nota: |case \.\w+(?:\([^)]*\))?: )"([^"\\]+)"#)
        let notes = Set(regex.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap {
            Range($0.range(at: 1), in: text).map { String(text[$0]).replacingOccurrences(of: "\\(status)", with: "500") }
        })
        XCTAssertFalse(notes.isEmpty, "no encontré las notas de JuegoBajada")
        // Lo que no es un problema: avanza, se pausó a mano, terminó, se quitó o la TV prepara (la ficha lo dice sin botón).
        let fine: Set<String> = ["bajando", "pausa", "listo", "quitado", "preparando"]
        let mute = notes.subtracting(fine).filter { EngineLink.DownloadState(bajado: 0, total: 1, nota: $0).issue == nil }
        XCTAssertEqual(mute.sorted(), [], "notas sin problema con nombre (dales un caso en DownloadState.Issue y su botón)")
    }

    /// Un juego de Switch es su propia app (nxnative): se abre en ella, nunca en un emulador (3 dic 2026: Switch sin
    /// emulador). La partida es la misma.
    func testOwnAppWinsOverTheEmulatorWhenInstalled() {
        let before = GameEngine.hasApp
        defer { GameEngine.hasApp = before }
        GameEngine.hasApp = { _ in false }
        XCTAssertEqual(PhoneGame.of("lm3")?.engine, .lm3App)
        XCTAssertEqual(PhoneGame.forTV(id: "x", title: "Luigi's Mansion 3", system: "switch")?.engine, .lm3App)
        GameEngine.hasApp = { $0 == GameEngine.lm3App.scheme }
        let lm3 = PhoneGame.forTV(id: "x", title: "Luigi's Mansion 3", system: "switch", hint: "0100dca0064a6000")
        XCTAssertEqual(lm3?.engine, .lm3App)
        XCTAssertEqual(lm3?.openURL.scheme, "mx.iracheta.orbital.lm3")
        XCTAssertEqual(lm3?.partida, "luigis-mansion-3")
        XCTAssertFalse(lm3?.canDownload ?? true, "un juego dentro de su app no se baja")
        XCTAssertFalse(lm3?.engine.needsJIT ?? true)
        XCTAssertEqual(PhoneGame.of("mk8")?.engine, .mk8App, "cada juego mira su propia app")
        for (id, app) in PhoneGame.ownApps {
            XCTAssertNotNil(PhoneGame.of(id), id)
            XCTAssertTrue(app.fromMac, id)
            XCTAssertTrue(GameEngine.queriedSchemes.contains(app.scheme), id)
        }
        XCTAssertEqual(Set(PhoneGame.ownApps.values.map(\.scheme)).count, PhoneGame.ownApps.count, "un esquema por app")
    }

    /// Fer, 4 dic 2026, con lo que su iPhone guardó de la TV: cada juego se abre con su app, no con otra ni «dentro».
    func testEachOfFersGamesOpensInItsOwnApp() throws {
        let bf2 = try XCTUnwrap(PhoneGame.forTV(id: "emu:xbox:820b430a6f68", title: "Star Wars: Battlefront II", system: "xbox", engine: "dukex",
                                                hint: "4C41001A", partida: "xbox-disco"))
        XCTAssertEqual(bf2.engine, .dukex, "Battlefront II es de Xbox: DukeX")
        XCTAssertFalse(InsideGame.plays(engine: bf2.engine.id, console: "xbox", edition: .ultra, catalyst: false, motorConsoles: ["gba", "gb", "gbc", "nds"]),
                       "ningún motor de dentro abre Xbox")
        let bo2 = try XCTUnwrap(PhoneGame.forTV(id: "emu:xbox360:56b22da286d7", title: "Call of Duty: Black Ops II", system: "xbox360", engine: "xenios"))
        XCTAssertEqual(bo2.engine, .xenios)
        let lm3 = try XCTUnwrap(PhoneGame.forTV(id: "emu:switch:a04e1df575fa", title: "Luigi's Mansion 3", system: "switch", engine: "nx-lm3"))
        XCTAssertEqual(lm3.id, "lm3", "Switch: su propia app (nxnative)")
    }
}

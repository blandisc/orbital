import Foundation
import Testing
@testable import OrbitalCore

/// «Traer una partida de otra app» (14 dic 2026) y la espera de la partida de la TV al abrir (Kirby).
struct PartidaDeOtraAppTests {
    private let juegos = [
        PartidaDeOtraApp.Juego(id: "kirby", titulo: "Kirby & The Amazing Mirror", rom: "Kirby & The Amazing Mirror (USA).gba", consola: "gba"),
        PartidaDeOtraApp.Juego(id: "emerald", titulo: "Pokémon Esmeralda", rom: "Pokemon - Emerald Version (USA, Europe).gba", consola: "gba"),
        PartidaDeOtraApp.Juego(id: "ruby", titulo: "Pokémon Ruby", rom: "Pokemon - Ruby Version (USA).gba", consola: "gba"),
        PartidaDeOtraApp.Juego(id: "zelda", titulo: "Zelda: Link's Awakening DX", rom: "Legend of Zelda, The - Link's Awakening DX (USA).gbc", consola: "gbc"),
    ]

    /// El juego se reconoce por el nombre del archivo, como lo exporta Delta (su nombre del juego, con o sin región).
    @Test func findsTheGameByTheFileName() {
        #expect(PartidaDeOtraApp.candidatos(archivo: "Kirby & The Amazing Mirror.sav", juegos: juegos).map(\.id) == ["kirby"])
        #expect(PartidaDeOtraApp.candidatos(archivo: "Kirby & The Amazing Mirror (USA).sav", juegos: juegos).map(\.id) == ["kirby"])
        #expect(PartidaDeOtraApp.candidatos(archivo: "KIRBY AMAZING MIRROR.SAV", juegos: juegos).isEmpty,
                "un nombre que no es ni contiene al del juego no se adivina: se pregunta")
        #expect(PartidaDeOtraApp.candidatos(archivo: "Pokemon Esmeralda.sav", juegos: juegos).map(\.id) == ["emerald"], "sin acentos")
        #expect(PartidaDeOtraApp.candidatos(archivo: "Pokemon.sav", juegos: juegos).map(\.id) == ["emerald", "ruby"],
                "dos posibles: se pregunta «¿De qué juego es?»")
        #expect(PartidaDeOtraApp.candidatos(archivo: "partida.sav", juegos: juegos).isEmpty)
    }

    @Test func acceptsOnlySaveFiles() {
        #expect(PartidaDeOtraApp.acepta(URL(fileURLWithPath: "/tmp/Kirby.sav")))
        #expect(PartidaDeOtraApp.acepta(URL(fileURLWithPath: "/tmp/Mario.SRM")))
        #expect(PartidaDeOtraApp.acepta(URL(fileURLWithPath: "/tmp/Pokemon.dsv")))
        #expect(!PartidaDeOtraApp.acepta(URL(fileURLWithPath: "/tmp/pelicula.mkv")), "un video sigue abriéndose como video")
    }

    /// Solo entra una partida que esa consola puede leer: nada de basura.
    @Test func rejectsWhatIsNotASave() {
        var kirby = Data(repeating: 0xFF, count: 8 * 1024); kirby[0] = 0x01
        #expect(PartidaDeOtraApp.revisar(kirby, consola: "gba") == nil)
        var conReloj = Data(repeating: 0x00, count: 128 * 1024 + 16); conReloj[5] = 7
        #expect(PartidaDeOtraApp.revisar(conReloj, consola: "gba") == nil, "el .sav de mGBA con reloj")
        #expect(PartidaDeOtraApp.revisar(Data("hola".utf8), consola: "gba") == .tamano(4))
        #expect(PartidaDeOtraApp.revisar(Data(repeating: 1, count: 1000), consola: "gba") == .tamano(1000))
        #expect(PartidaDeOtraApp.revisar(Data(repeating: 0xFF, count: 32 * 1024), consola: "gba") == .vacia)
        var gbc = Data(repeating: 0, count: 32 * 1024 + 48); gbc[0] = 9
        #expect(PartidaDeOtraApp.revisar(gbc, consola: "gbc") == nil)
        var ds = Data(repeating: 0, count: 512 * 1024 + 122); ds[0] = 9
        #expect(PartidaDeOtraApp.revisar(ds, consola: "nds") == nil)
        #expect(PartidaDeOtraApp.revisar(Data(repeating: 3, count: 8 * 1024 + 1), consola: "nds") == .tamano(8 * 1024 + 1))
    }

    /// En blanco como la TV (`orbital/saves.py › is_blank`, bc4a55c3): 0x00 y 0xFF mezclados, y sin contar el reloj del
    /// cartucho al final con las medidas de esa consola. Con un byte de avance antes del reloj ya no está en blanco.
    @Test func blankIsLikeTheTV() {
        var mezcla = Data(repeating: 0xFF, count: 32 * 1024); mezcla[0] = 0
        #expect(PartidaDeOtraApp.revisar(mezcla, consola: "gba") == .vacia, "la mezcla de 0x00 y 0xFF")
        let reloj = Data((1...16).map { UInt8($0) })
        #expect(PartidaDeOtraApp.revisar(Data(repeating: 0xFF, count: 128 * 1024) + reloj, consola: "gba") == .vacia)
        #expect(PartidaDeOtraApp.revisar(Data(count: 32 * 1024) + Data(repeating: 7, count: 44), consola: "gbc") == .vacia)
        var conAvance = Data(repeating: 0xFF, count: 128 * 1024); conAvance[conAvance.count - 1] = 0x4B
        #expect(PartidaDeOtraApp.revisar(conAvance + reloj, consola: "gba") == nil, "un byte de avance antes del reloj")
        #expect(PartidaDelMotor.vacia(Data(repeating: 0xFF, count: 128 * 1024) + reloj), "sin consola: las medidas de todas")
    }

    /// `PartidaHash.colasDelReloj` (OrbitalPartidas, que no ve OrbitalCore) es copia de `PartidaDeOtraApp.colasDelReloj`: si
    /// cambia una y no la otra, «en blanco» deja de ser lo mismo en el iPhone y en la app de consola.
    @Test func theEngineUsesTheSameClockTable() throws {
        let ios = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        func tabla(_ ruta: String) throws -> String {
            let texto = try String(contentsOf: ios.appendingPathComponent(ruta), encoding: .utf8)
            let inicio = try #require(texto.range(of: "// reloj-de-la-TV: inicio"))
            let fin = try #require(texto.range(of: "// reloj-de-la-TV: fin", range: inicio.upperBound..<texto.endIndex))
            return String(texto[inicio.lowerBound..<fin.upperBound])
        }
        #expect(try tabla("OrbitalCore/Sources/OrbitalCore/PartidaDeOtraApp.swift")
                == tabla("Engines/OrbitalPartidas/Sources/OrbitalPartidas/Partida.swift"))
    }

    /// Ronda 3: la tabla del reloj (la de la TV, con 2 KB) es solo para «en blanco». Un .sav de 2 KB no es de GBA.
    @Test func twoKilobytesIsNotAGBASave() {
        var dos = Data(count: 2 * 1024); dos[0] = 9
        #expect(PartidaDeOtraApp.revisar(dos, consola: "gba") == .tamano(2 * 1024))
        #expect(PartidaDeOtraApp.revisar(dos, consola: "gb") == nil, "en GB/GBC sí")
    }

    /// Kirby otra vez (14 dic 2026): si la TV contesta, abrir espera a la de la TV como si la hubieras elegido; si no se sabe, la espera corta (JR) y la prórroga de `antesDeJugar(traer:)`.
    @Test func knowingTheTVIsAheadWaitsForIt() {
        #expect(InsideGame.saveWait(curtainLeft: .milliseconds(-2000), choseTV: false, tvAnswers: true) == InsideGame.chosenTVWait)
        #expect(InsideGame.saveWait(curtainLeft: .milliseconds(-2000), choseTV: false, tvAnswers: false) == .milliseconds(300))
    }
}

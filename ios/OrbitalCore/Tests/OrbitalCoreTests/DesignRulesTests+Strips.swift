import XCTest

/// Lo que se desplaza a lo ancho abre mostrando lo importante completo, y dice que hay más (Fernando, 13 nov 2026, sobre
/// «Día por día»: «aparece como rota, o sea, no se ve completa, tienes que darle a la derecha cuando la abres»). Regla en
/// `docs/ios-interfaz.md` § «Lo que se desplaza a lo ancho». Y la de las gráficas: una gráfica, un color; el nombre y el valor
/// en el mismo renglón («Tus géneros», antes una dona de cinco colores).
extension DesignRulesTests {
    /// Lo que va dentro de una tarjeta no se sale de ella (Fernando, 22 nov 2026, en la Mac: «Lo nuevo de lo tuyo… sigue hacia
    /// la derecha», y los pósters de «Por lo que viste» pasaban la orilla de su tarjeta). Cada fila que se desliza dice hasta
    /// dónde llega con `.rowEdge(.bleeds | .inCard)`; nadie usa `scrollClipDisabled()` directo.
    func testRowsSayWhereTheyEnd() throws {
        let files = try sources()
        check(hits(#"\.scrollClipDisabled\(\)"#, in: files, skip: { $0.name == "Surfaces.swift" }),
              "Una fila que se desliza usa `.rowEdge(.bleeds)` (suelta) o `.rowEdge(.inCard)` (dentro de una tarjeta), no `scrollClipDisabled()`")
        for (name, why) in [("Collections.swift", "«Por lo que viste» va dentro de su tarjeta"),
                            ("HomeTimeline.swift", "«Lo nuevo de lo tuyo» en el panel del tablero"),
                            ("WeekStrip.swift", "el mapa «Día por día» va dentro de su tarjeta")] {
            let file = try XCTUnwrap(files.first { $0.name == name }, "falta \(name)")
            XCTAssertTrue(file.lines.contains { $0.contains(".inCard") }, "\(name): \(why) (`.rowEdge(.inCard)`)")
        }
        // En ventana ancha, toda fila suelta termina en el margen (el de su desplazamiento) con el mismo desvanecido.
        let surfaces = try XCTUnwrap(files.first { $0.name == "Surfaces.swift" }).lines.joined(separator: "\n")
        XCTAssertTrue(surfaces.contains("contentInsets.trailing") && surfaces.contains("DS.Size.rowFade"),
                      "`rowEdge` corta las filas en su margen (`contentInsets`) con el desvanecido `DS.Size.rowFade`")
    }

    /// Un puesto en cuadrícula cabe con su cifra: con la celda de dos pósters, en la Mac la tarjeta del Top de un género se salía,
    /// empezaba antes del margen y tapaba el número de la de al lado (22 nov 2026).
    func testRankedGridsMakeRoomForTheirNumber() throws {
        for file in try sources(["Screens"]) where file.lines.contains(where: { $0.contains("RankedPosterCard(") }) {
            for line in file.lines where line.contains("LazyVGrid(") {
                // `DS.Poster.rankedColumns` lo usa por dentro (y en el Duo abierto pone dos por mitad).
                XCTAssertTrue(line.contains("rankedWideMin") || line.contains("DS.Poster.rankedColumns("), "\(file.name): una cuadrícula de puestos usa `DS.Poster.rankedWideMin`")
            }
        }
    }

    /// Una acción, un botón: Canales tenía «+» arriba y «Añadir canal» al final de la fila (Fernando, 22 nov 2026: «tienes dos
    /// botones»). Una fila que termina con su tarjeta de añadir no repite el «+» en su encabezado.
    func testRowsDoNotRepeatTheirAddButton() throws {
        for file in try sources(["Screens"]) where file.lines.contains(where: { $0.contains("private var addCard") }) {
            let doubled = file.lines.contains { $0.contains(#"DSIconButton(symbol: "plus""#) && !$0.contains("ds-exception:") }
            XCTAssertFalse(doubled, "\(file.name): ya tiene su tarjeta de añadir al final; sin «+» en el encabezado")
        }
    }

    /// `defaultScrollAnchor(.trailing…)` no es de fiar con una lista perezosa ni con contenido que crece después (el historial
    /// completo llega tras abrir): el mapa abría en el otro extremo. Para abrir en el final se va por id (`ScrollPosition`).
    func testWideStripsOpenByIDNotByDefaultAnchor() throws {
        let files = try sources()
        check(hits(#"defaultScrollAnchor\(\.trailing"#, in: files), "Lo que abre en su final va por id (`ScrollPosition.scrollTo(id:)`, como `DSWeekStrip`), no con `defaultScrollAnchor(.trailing)`")
    }

    /// Los mapas de semanas (los «Día por día») son una sola pieza, `DSWeekStrip`: nadie arma su propio `ScrollView` de casillas.
    func testWeekMapsUseTheStrip() throws {
        let files = try sources()
        for name in ["LoQueVes.swift", "YearView.swift"] {
            let file = try XCTUnwrap(files.first { $0.name == name }, "falta \(name)")
            XCTAssertTrue(file.lines.contains { $0.contains("DSWeekStrip(") }, "\(name): el mapa día por día va en `DSWeekStrip`")
        }
        let strip = try XCTUnwrap(files.first { $0.name == "WeekStrip.swift" }, "falta Design/WeekStrip.swift")
        let code = strip.lines.joined(separator: "\n")
        for (needle, why) in [
            ("DS.WeekStrip.fit(available:", "las casillas salen del ancho que le queda (semanas enteras, nunca una a medias)"),
            ("scrollTo(id:", "abre en lo de hoy por su id, también cuando llegan más semanas"),
            (".scrollTargetBehavior(.viewAligned)", "se detiene por semanas"),
            (".edgeFade()", "lo que queda atrás se desvanece en la orilla: dice que hay más"),
            (".scrollDisabled(", "si todo cabe, no se desliza"),
        ] { XCTAssertTrue(code.contains(needle), "DSWeekStrip: \(why) (`\(needle)`)") }
    }

    /// «Tus géneros» son barras con el nombre y el valor en su renglón, cada género de su color (Fernando, 14 nov 2026: «dale
    /// un color distinto a cada uno»; antes, del 13 nov, uno solo); nada de donas ni de `Charts` en «Lo que ves».
    func testGenreChartIsBarsWithNameAndValueTogether() throws {
        let file = try XCTUnwrap(try sources(["Design"]).first { $0.name == "LoQueVes.swift" })
        let code = file.lines.joined(separator: "\n")
        XCTAssertFalse(code.contains("SectorMark") || code.contains("import Charts"), "«Tus géneros» va en barras, no en dona")
        XCTAssertTrue(code.contains("DS.Watching.genreColors["), "«Tus géneros»: un color por género, de los tokens (`DS.Watching.genreColors`)")
        XCTAssertTrue(code.contains(".accessibilityValue(Text(share, format: .percent"), "VoiceOver lee el nombre y su parte: «Comedia, 34 %»")
    }
}

/// El desvanecido solo avisa que hay más (Fernando, 7 dic 2026: el marco de «Te faltan N» desvanecía la última película aunque
/// todas cabían). Una máscara que desvanece a lo ancho (`.mask` con `startPoint: .leading`) depende de si queda algo de ese lado (un `?`), como en
/// `rowEdge` y `edgeFade`; nunca va fijo. Regla en `docs/ios-interfaz.md` § «Lo que se desplaza a lo ancho».
extension DesignRulesTests {
    func testHorizontalFadesOnlyWhenThereIsMore() throws {
        var problems: [String] = []
        for file in try sources(["Design", "Screens"]) {
            for (i, line) in file.lines.enumerated() where line.contains("startPoint: .leading") {
                let window = file.lines[max(0, i - 2)...i].joined(separator: " ")
                if window.contains(".mask") && window.contains("LinearGradient(") && !window.contains("?") {
                    problems.append("\(file.path):\(i + 1): \(line.trimmingCharacters(in: .whitespaces).prefix(120))")
                }
            }
        }
        check(problems, "Desvanecido a lo ancho fijo: que dependa de si hay más de ese lado (`.rowEdge`, `.edgeFade()`)")
    }

    /// 11 dic 2026 (Fer, en Duna: «el fade out empieza muy abajo… no como regla de ese folder, sino que vamos a aprender»): la
    /// imagen se desvanecía arriba y su marco también, y en la tarjeta con esquinas se lavaba el tercio de arriba contra el papel.
    /// Las orillas del arte las pone su marco (`BleedArt`), una vez; la imagen recortada (`FocusedFill`) no pone las suyas.
    func testArtEdgesFadeOnceFromTheirFrame() throws {
        var problems: [String] = []
        for file in try sources(["Design", "Screens"]) {
            var inside = false
            for (i, line) in file.lines.enumerated() {
                if line.hasPrefix("struct FocusedFill") || line.hasPrefix("private struct FocusedFill") { inside = true; continue }
                if inside, line.hasPrefix("}") { inside = false }
                if inside, line.contains(".mask"), !line.trimmingCharacters(in: .whitespaces).hasPrefix("//") {
                    problems.append("\(file.path):\(i + 1): \(line.trimmingCharacters(in: .whitespaces).prefix(120))")
                }
            }
        }
        let art = try sources(["Design"]).first { $0.name == "Art.swift" }.map { $0.lines.joined(separator: "\n") } ?? ""
        if !art.contains("fadesTop && !fromTop ? .clear") { problems.append("Art.swift: la portada del Duo volvió a desvanecerse arriba, donde no hay nada detrás (13 dic 2026)") }
        check(problems, "La imagen no se desvanece por su cuenta: la orilla la pone su marco, una vez")
    }

    /// Una fila recortada de Juegos se abre entera con la flecha de su encabezado, la del iPhone y la de la TV por igual, y
    /// «Para bajar» no deja fuera a Switch (Fer, 15 dic 2026: «en la TV también debería estar una flechita… no aparecen los de
    /// Switch»). Regla en `docs/ios-interfaz.md` § «Descargas de juegos, en un solo lugar».
    func testCutGameRowsOpenTheirWholeList() throws {
        let files = try sources(["Screens"])
        func text(_ name: String) throws -> String { try XCTUnwrap(files.first { $0.name == name }, "falta \(name)").lines.joined(separator: "\n") }
        let home = try text("GamesHome.swift")
        for (row, route) in [("En tu iPhone", "GamesPhoneRoute()"), ("En la TV", "GamesTVRoute()")] {
            let head = try XCTUnwrap(home.range(of: "DSSectionHead(title: Text(\"\(row)\")"), "\(row): sin encabezado")
            let before = home[..<head.lowerBound].suffix(400)
            XCTAssertTrue(before.contains("NavigationLink(value: \(route))"), "«\(row)»: su encabezado abre la lista entera")
            XCTAssertTrue(home[head.lowerBound...].prefix(200).contains("chevron: true"), "«\(row)»: con la flecha ›")
        }
        XCTAssertTrue(try text("GamesTVView.swift").contains("consolesByPlay"), "«En la TV» entera va separada por consola")
        let phone = try text("GamesPhoneView.swift")
        let cloud = try XCTUnwrap(phone.components(separatedBy: "\n").first { $0.contains("let cloud =") })
        XCTAssertTrue(cloud.contains(".nintendoSwitch"), "«Para bajar» trae los de Switch (los arma tu Mac)")
    }
}

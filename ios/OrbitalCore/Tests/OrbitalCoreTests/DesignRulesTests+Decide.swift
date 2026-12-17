import XCTest

/// «Decide por mí» pulido (DE1, Fernando, 13 nov 2026: «Construye DE1 y DE2 para ver cómo se ven»). Reglas en
/// `docs/ios-interfaz.md` § «Un filtro que se ve puesto, filtra» y § «Lo que quitas se puede deshacer».
extension DesignRulesTests {
    private func file(_ name: String, in files: [Source]) throws -> String {
        try XCTUnwrap(files.first { $0.name == name }, "falta \(name)").lines.joined(separator: "\n")
    }

    /// Un filtro que se ve puesto, filtra: la baldosa del tiempo se ve elegida solo con el que elegiste (`shownTime`), nunca
    /// con el de la hora (`m.time`), que solo ordena (F3: decía «1 h» y salían películas de tres horas).
    func testAFilterThatLooksOnFilters() throws {
        let files = try sources()
        let pages = try file("DecideFilterPages.swift", in: files)
        XCTAssertTrue(pages.contains("let on = m.shownTime == t"), "La baldosa del tiempo se ve puesta solo con el que elegiste")
        let controls = try file("DecideControls.swift", in: files)
        XCTAssertTrue(controls.contains("let t = m.shownTime"), "la línea de lo puesto dice solo el tiempo que elegiste")
        check(hits(#"timeName\(m\.time\)|selected: m\.timeChosen"#, in: files), "Ningún filtro enseña puesto el tiempo de la hora (no filtra)")
        let words = try file("DecideWords.swift", in: files)
        XCTAssertTrue(words.contains("if let t = m.shownTime"), "«Nada con…» no culpa al tiempo que no elegiste")
    }

    /// Lo que quitas se puede deshacer: «No me interesa» y «Hoy no» de Decide, y «Paso» y «Para hoy» del mazo, avisan con
    /// «Deshacer» (F5). Ninguno llama al modelo sin su aviso.
    func testWhatYouRemoveCanBeUndone() throws {
        let files = try sources()
        let decide = try file("DecideView.swift", in: files)
        // Una sola llamada a cada uno, la de `remove`, que avisa con «Deshacer».
        XCTAssertEqual(decide.components(separatedBy: "m.notInterested()").count - 1, 1, "«No me interesa» pasa por `remove`")
        XCTAssertEqual(decide.components(separatedBy: "m.skipToday()").count - 1, 1, "«Hoy no» pasa por `remove`")
        XCTAssertTrue(decide.contains("private func remove(_ m: DecideModel"))
        XCTAssertTrue(decide.contains("m.undoRemoval()") && decide.contains(#"actionTitle: "Deshacer""#))
        let deck = try file("MatchDeckScreen.swift", in: files)
        XCTAssertFalse(deck.contains("onDiscard: { model.discard($0) }"), "«Paso» avisa con «Deshacer»")
        XCTAssertTrue(deck.contains("model.undoDiscard(s)"), "«Paso · Deshacer» regresa la carta")
        XCTAssertTrue(deck.contains(#"secondTitle: "Deshacer""#) && deck.contains("model.undo(s)"), "«Para hoy · Ver ya · Deshacer»")
    }

    /// Sin huecos ni botones que no hacen nada: los carteles van en `DecideTrioLayout` (centrados, cada uno de un tercio) y
    /// «Barajar» se apaga cuando no hay más (F4).
    func testDecideTrioHasNoHolesNorDeadShuffle() throws {
        let decide = try file("DecideView.swift", in: try sources())
        XCTAssertTrue(decide.contains("DecideTrioLayout {"), "los carteles en su pieza")
        XCTAssertFalse(decide.contains("Color.clear.aspectRatio"), "sin lugares vacíos de relleno")
        XCTAssertTrue(decide.contains("!m.canShuffle"), "«Barajar» se apaga si no hay a qué barajar")
    }

    /// Sin red no se culpa a los filtros: el vacío de Decide sale de `m.empty` (sin conexión, sin sugerencias o filtros) y los
    /// dos primeros ofrecen «Reintentar» (F2); el mazo dice lo mismo (F8).
    func testEmptySaysWhy() throws {
        let files = try sources()
        let decide = try file("DecideView.swift", in: files)
        XCTAssertTrue(decide.contains("m.empty") && decide.contains("case .offline, .nothingSuggested:") && decide.contains("decide-retry"))
        let deck = try file("MatchDeckScreen.swift", in: files)
        XCTAssertTrue(deck.contains("DS.Symbol.offline") && deck.contains("match-retry"), "el mazo sin red: «Sin conexión · Reintentar»")
    }

    /// Una opción en 0 no se toca (F13) y las opciones de «Afinar» llevan ícono o arte, no cápsulas de solo texto.
    func testDeadOptionsAreNotTappableAndChoicesHaveIcons() throws {
        let pages = try file("DecideFilterPages.swift", in: try sources())
        XCTAssertGreaterThanOrEqual(pages.components(separatedBy: "n?.open == true").count - 1, 3, "géneros, épocas y premios se tocan solo si dejan algo (`Tally.open`, como `offered`)")
        XCTAssertTrue(pages.contains("FameQuadrant(selected: m.fame, counts:"), "Fama, el cuadro del filtro avanzado con sus cuentas")
        XCTAssertTrue(pages.contains("FilterLogoChoice("), "Premios con su estatuilla")
        XCTAssertFalse(pages.contains("PanelChip("), "sin cápsulas de solo texto en «Afinar»")
    }

    /// El dado es solo «Decide por mí» (`DS.Symbol.decide`): «Temporadas» de la dona y «Repartido por décadas» tienen el suyo.
    func testTheDiceIsOnlyDecide() throws {
        let files = try sources(["Design", "Screens"])
        let allowed: Set<String> = ["Icons.swift"]
        check(hits(#""dice(\.fill)?""#, in: files, skip: { allowed.contains($0.name) }), "El dado solo para «Decide por mí»: usa DS.Symbol.decide")
        check(hits(#"symbol: "dice"|systemName: "dice""#, in: files, skip: { allowed.contains($0.name) }), "El dado solo para «Decide por mí»")
    }

    /// Una pregunta, una puerta (DE2): «Decide por mí» se abre solo desde `DecideDoor` (Explorar e Inicio), siempre con la
    /// misma hoja (`DecideSheet`, que arma `DecideView` con lo de Explorar) sobre la pantalla donde estás: Inicio ya no te
    /// manda a Explorar (13 nov 2026). Las dos puertas llevan el mismo abanico (`decideFan`). Adentro, «Elige entre tres» y
    /// «Desliza y guarda» son pestañas de la misma hoja y el mazo ya no es su propia pantalla.
    func testOneQuestionOneDoor() throws {
        let files = try sources()
        check(hits(#"DecideView\("#, in: files, skip: { $0.name == "DecideView.swift" }).filter { !$0.hasPrefix("Screens/DecideSheet.swift") },
              "«Decide por mí» se arma solo en `DecideSheet`")
        check(hits(#"DecideSheet\("#, in: files).filter { !$0.hasPrefix("Screens/ParaTiView.swift") },
              "La hoja se abre desde su única puerta, en Explorar (QV-A)")
        check(hits(#"MatchDeckScreen\("#, in: files, skip: { $0.name == "MatchDeckScreen.swift" }).filter { !$0.hasPrefix("Screens/DecideView.swift") },
              "El mazo vive dentro de «Decide por mí» («Desliza y guarda»), no en otra pantalla")
        check(hits(#"MatchTeaser|"¿Qué vemos hoy\?"|DS\.Symbol\.decide\) *\}.*ToolbarItem|ToolbarItem[^\n]*DS\.Symbol\.decide"#, in: files),
              "Sin otra puerta: ni «¿Qué vemos hoy?» ni el dado en la barra")
        let decide = try file("DecideView.swift", in: files)
        XCTAssertTrue(decide.contains(#"Text("Elige entre tres")"#) && decide.contains(#"Text("Desliza y guarda")"#), "las dos pestañas, con los nombres de la TV")
        XCTAssertTrue(decide.contains("m.deckPool()"), "el mazo usa los mismos filtros")
        let paraTi = try file("ParaTiView.swift", in: files)
        XCTAssertFalse(paraTi.contains("fullScreenCover"), "sin la pantalla aparte del mazo")
        let explore = try file("ListsView.swift", in: files)
        XCTAssertTrue(explore.contains("model.decideFan(count: DS.ParaTiB.doorFan)"), "la puerta usa el abanico de la hoja")
        // QV-A (Fernando, 9 dic 2026): una sola tarjeta, arriba de Explorar, como en la TV; Inicio es lo tuyo y no la repite.
        check(hits(#"^(?!\s*//).*DecideDoor\("#, in: files).filter { !$0.hasPrefix("Screens/ListsView.swift") && !$0.hasPrefix("Design/DecideDoor.swift") },
              "«Decide por mí» tiene una sola puerta, en Explorar")
    }

    /// Una hoja, un renglón de controles (Fernando, 13 nov 2026): las dos pestañas usan el mismo `DecideControls`, con el tipo
    /// y un solo botón «Filtros» (`DSFiltersButton`, el mismo número en las dos), que abre una sola hoja de filtros por
    /// secciones (`DecideFilters`). Lo puesto se dice en una línea que solo existe si hay algo puesto. La cuenta va junto al
    /// título.
    func testOneControlRowPerSheet() throws {
        let files = try sources()
        let decide = try file("DecideView.swift", in: files)
        XCTAssertEqual(decide.components(separatedBy: "DecideControls(").count - 1, 1, "un solo renglón de controles, en el encabezado de las dos pestañas")
        XCTAssertFalse(decide.contains("DSCapsuleLabel") || decide.contains("Grid("), "sin rejilla de cápsulas de filtros")
        let controls = try file("DecideControls.swift", in: files)
        XCTAssertFalse(controls.contains("DSCapsuleLabel"), "sin cápsulas de texto")
        XCTAssertEqual(controls.components(separatedBy: "DSFiltersButton(").count - 1, 1, "un solo botón «Filtros»")
        XCTAssertFalse(controls.contains("timeMenu") || controls.contains("ratingMenu"), "sin los menús de cada filtro")
        XCTAssertFalse(controls.contains("deck ? tonight"), "el mismo número en las dos pestañas")
        XCTAssertTrue(controls.contains("if !parts.isEmpty { setLine("), "sin nada puesto, la línea de lo puesto no existe")
        XCTAssertTrue(controls.contains(#"Button("Quitar filtros""#) && controls.contains(#"Button("Cambiar filtros""#), "la línea ofrece quitarlo o cambiarlo")
        let pages = try file("DecideFilterPages.swift", in: files)
        for section in ["Esta noche", "Qué tan buena", "Qué tipo", "De dónde"] {
            XCTAssertTrue(pages.contains(#"DSSectionHead(title: "\#(section)", level: .section)"#), "la hoja de filtros, por secciones: \(section)")
        }
        XCTAssertTrue(pages.contains("DecideChoice(") && pages.contains(#"Text("Quitar filtros")"#) && pages.contains("decide-filters-count"),
                      "baldosas con nombre, «Quitar filtros» y cuántas quedan")
        XCTAssertTrue(pages.contains("m.filtersSignature != opened"), "al salir se baraja solo si cambió algo")
        XCTAssertFalse(pages.contains("LazyVGrid"), "las opciones van en `DecideChoiceGrid` (iguala altos), no en la rejilla perezosa")
        let header = try XCTUnwrap(decide.components(separatedBy: "private func header(").dropFirst().first)
        let title = try XCTUnwrap(header.components(separatedBy: "DSSelector(").first)
        XCTAssertTrue(title.contains("{ countText(m, count); close }"), "la cuenta va junto al título, no en su propio renglón")
        check(hits(#"DSFilterIcon|DSFilterPill"#, in: files), "Sin los cuatro íconos de antes")
    }

    /// Los datos no se enciman con el arte; lo elegido crece (pulido de DE2): la carta del mazo es solo arte del tamaño del
    /// póster, sus datos van debajo (`MatchCardInfo`) en una línea sin cápsulas, «Ver» es el cuarto botón (no flota sobre el
    /// arte) y en «Elige entre tres» la elegida crece con su sombra, sin marco ni las otras apagadas.
    func testDataDoesNotSitOnTheArt() throws {
        let files = try sources()
        let mazo = try file("MazoMatch.swift", in: files)
        let card = try XCTUnwrap(mazo.components(separatedBy: "struct MatchCard: View").dropFirst().first?.components(separatedBy: "struct MatchCardInfo").first)
        for drawn in ["ArtVeil", "recipe(", "DSIconButton", "TraktRatings", "Capsule()"] {
            XCTAssertFalse(card.contains(drawn), "la carta del mazo no lleva \(drawn) encima del arte: los datos van debajo")
        }
        XCTAssertTrue(mazo.contains("w / DS.Poster.aspect"), "la carta mide lo que su póster: el arte la llena, sin franjas")
        XCTAssertTrue(mazo.contains("MatchCardInfo(suggestion:") && mazo.contains("reservesSpace: true"), "los datos debajo, con su lugar apartado")
        XCTAssertTrue(mazo.contains("DS.Match.behindPeek"), "las que siguen asoman")
        XCTAssertFalse(mazo.contains("DS.Motion.spring"), "la carta regresa sin rebote")
        let deck = try file("MatchDeckScreen.swift", in: files)
        XCTAssertEqual(deck.components(separatedBy: "MatchActionButton(").count - 1, 4, "Paso · Para hoy · Guardar · Ver: cuatro círculos iguales")
        XCTAssertTrue(try file("MatchActions.swift", in: files).contains("steady: true"), "del mismo tamaño siempre")
        XCTAssertTrue(deck.contains(#"id: "match-play""#), "«Ver» es un botón de la fila")
        let decide = try file("DecideView.swift", in: files)
        XCTAssertFalse(decide.contains("dsSelectionRing") || decide.contains("DS.Opacity.dimmed"), "sin marco blanco ni las otras apagadas")
        XCTAssertTrue(decide.contains("DS.Motion.grow(reduceMotion)") && decide.contains(".bottomLeading"), "la elegida crece desde su base, hacia adentro")
    }

    /// Un número dice lo de ahora (13 nov 2026: las baldosas de «6+» decían «0» con «33 opciones» arriba). Los números de la
    /// hoja de filtros se calculan en su `body` con `tally` (lo de ahora, y nil mientras no se sabe: nunca un «0» falso), no
    /// dentro de una rejilla perezosa que los guarda de la primera vez; las baldosas de una fila miden lo mismo
    /// (`DecideChoiceGrid`, un `Grid`).
    func testFilterNumbersAreFreshAndRowsEven() throws {
        let files = try sources()
        let pages = try file("DecideFilterPages.swift", in: files)
        XCTAssertFalse(pages.contains("LazyVGrid") || pages.contains(".id(m.genres)") || pages.contains(".id(m.decades)"), "sin rejilla perezosa ni el truco de `.id`")
        XCTAssertGreaterThanOrEqual(pages.components(separatedBy: "DecideChoiceGrid(").count - 1, 8, "todas las filas de opciones en `DecideChoiceGrid`")
        XCTAssertTrue(pages.contains("m.tally(deck: deck)") && pages.contains("?.shown"), "arriba y cada baldosa con `tally`; sin saber, sin número")
        XCTAssertFalse(pages.contains("m.count {"), "ninguna baldosa cuenta a su manera")
        let pieces = try file("DecidePieces.swift", in: files)
        XCTAssertTrue(pieces.contains("struct DecideChoiceGrid") && pieces.contains("Grid(horizontalSpacing"), "la rejilla que iguala altos")
        XCTAssertTrue(pieces.contains("maxHeight: .infinity") && pieces.contains(".opacity(count == nil ? 0 : 1)"), "la baldosa llena su fila y aparta el renglón del número")
    }

    /// Un botón fijo abajo deja ver lo que pasa debajo: va en `safeAreaBar(edge: .bottom)` (lo que se desliza se funde detrás
    /// y el último renglón se puede subir por encima), nunca en `safeAreaInset`, que lo cortaba a medias («Ver 33» tapaba los
    /// logos de «Según»).
    /// Y no tapa a medias (7 dic 2026, «Ver 29» sobre IMDb, Rotten y TMDB): toda lista con botón fijo usa `dsBottomBar`, que
    /// además desvanece lo que se desliza justo arriba del botón.
    func testFixedBottomButtonLetsContentShowThrough() throws {
        check(hits(#"\.safeAreaInset\(edge: \.bottom"#, in: try sources()), "Un botón fijo abajo va en safeAreaBar(edge: .bottom)")
        // La guía y las lecciones son páginas con fondo propio que baja detrás de sus botones, no listas.
        let pages: Set<String> = ["SheetInsets.swift", "Guide.swift", "LessonView.swift"]
        check(hits(#"\.safeAreaBar\(edge: \.bottom"#, in: try sources(), skip: { pages.contains($0.name) }),
              "Un botón fijo abajo va con dsBottomBar (lo de detrás se desvanece, nada queda cortado a la mitad)")
        let insets = try XCTUnwrap(try sources().first { $0.name == "SheetInsets.swift" }).lines.joined(separator: "\n")
        XCTAssertTrue(insets.contains("DS.Size.bottomBarFade"), "el desvanecido es un token")
        // Revisión de PV-A (14 dic 2026): con letra muy grande, «Volver | Seguir» de la pausa de los juegos quedaban al fondo de lo
        // que se deslizaba. Lo que se desliza nunca se lleva los botones fijos: van fuera del ScrollView.
        let pausa = try XCTUnwrap(try sources().first { $0.name == "GamePause.swift" }).lines.joined(separator: "\n")
        let ios = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let consola = try SourceCache.text(ios.appendingPathComponent("Engines/OrbitalPartidas/Sources/OrbitalPartidas/PausaOrbital.swift"))
        for (name, text, fixed) in [("GamePause", pausa, ["actions", "status"]), ("PausaOrbital", consola, ["acciones("])] {
            let scrolls = Self.scrollBodies(text)
            XCTAssertGreaterThanOrEqual(scrolls.count, 2, "\(name): de pie y acostada, lo de arriba se desliza si no cabe")
            // Un solo ScrollView, no dos copias que se turnan: cada copia guarda lo suyo («Tus momentos» se cerraba solo).
            XCTAssertFalse(text.contains("ViewThatFits("), "\(name): un solo ScrollView que se desliza solo si no cabe")
            // Ve a través de los nombres: `ScrollView { sideBar }` se lleva los botones aunque no los nombre.
            for body in scrolls.map({ Self.inlined($0, in: text) }) {
                for word in fixed { XCTAssertFalse(body.contains(word), "\(name): «\(word)» va fijo abajo, fuera de lo que se desliza") }
            }
            // Sobre el juego, todo lo que se desliza recibe el dedo: deslizar en el hueco junto al texto reanudaba el juego.
            XCTAssertEqual(text.components(separatedBy: ".contentShape(Rectangle())   // atrapa el dedo en todo su ancho").count - 1, scrolls.count,
                           "\(name): cada parte que se desliza atrapa el dedo en todo su ancho")
        }
        XCTAssertEqual(Self.scrollBodies("ScrollView { VStack { head; actions } }"), [" VStack { head; actions } "], "la regla ve lo de adentro")
        let named = "var sideBar: some View { VStack { head; actions } }\nScrollView { sideBar }"
        XCTAssertTrue(Self.inlined(" sideBar ", in: named).contains("actions"), "la regla ve a través de un nombre")
        let local = "let columna = VStack { arriba; acciones(deLado: true) }\nScrollView { columna }"
        XCTAssertTrue(Self.inlined(" columna ", in: local).contains("acciones("), "y de un `let` local")
    }

    /// `body` con cada nombre que se define en `text` (`var x: some View {`, `let x = …{`, `func x(`) cambiado por lo que define,
    /// para ver qué se lleva de verdad lo que se desliza.
    static func inlined(_ body: String, in text: String, seen: Set<String> = []) -> String {
        var out = body
        let names = Set(body.split { !($0.isLetter || $0.isNumber || $0 == "_") }.map(String.init)).subtracting(seen)
        for name in names.sorted() {
            for opener in ["var \(name):", "let \(name) =", "func \(name)("] {
                // La llave, en el mismo renglón (`@Environment var letra: …` no define una vista).
                guard let start = text.range(of: opener), let brace = text[start.upperBound...].prefix { $0 != "\n" }.firstIndex(of: "{")
                else { continue }
                var depth = 0, i = brace
                repeat {
                    if text[i] == "{" { depth += 1 } else if text[i] == "}" { depth -= 1 }
                    i = text.index(after: i)
                } while i < text.endIndex && depth > 0
                out += "\n" + inlined(String(text[brace ..< i]), in: text, seen: seen.union(names))
            }
        }
        return out
    }

    /// Lo que va dentro de cada `ScrollView { … }` (hasta su llave de cierre).
    static func scrollBodies(_ text: String) -> [String] {
        var out: [String] = []
        var rest = text[...]
        while let start = rest.range(of: "ScrollView {") {
            var depth = 1, i = start.upperBound
            while i < rest.endIndex, depth > 0 {
                if rest[i] == "{" { depth += 1 } else if rest[i] == "}" { depth -= 1 }
                if depth > 0 { i = rest.index(after: i) }
            }
            out.append(String(rest[start.upperBound ..< min(i, rest.endIndex)]))
            rest = rest[min(i, rest.endIndex)...]
        }
        return out
    }

    /// Un aviso nunca tapa el botón principal (7 dic 2026: «Hoy no · Deshacer» tapaba «Ver» en Decide): en «Elige entre tres»
    /// va sobre los carteles, como el mazo sobre sus botones; nunca al pie de toda la hoja.
    func testNoticeNeverCoversTheMainButton() throws {
        let decide = try XCTUnwrap(try sources().first { $0.name == "DecideView.swift" }).lines.joined(separator: "\n")
        XCTAssertTrue(decide.contains("posters(m, s).overlay(alignment: .bottom) { trioNotices }"), "el aviso va sobre los carteles")
        XCTAssertFalse(decide.contains("if mode == .trio { BannerView()"), "el aviso no va al pie de la hoja, sobre «Ver»")
    }

    /// Una hoja a la medida no cambia de alto al pasar de una propuesta a otra (7 dic 2026: «Otras tres» la subía y bajaba):
    /// lo que reserva renglones nunca queda vacío, porque un texto vacío no reserva nada.
    func testDecideSheetKeepsItsHeight() throws {
        let decide = try XCTUnwrap(try sources().first { $0.name == "DecideView.swift" }).lines.joined(separator: "\n")
        for line in decide.components(separatedBy: "\n") where line.contains("reservesSpace: true") {
            XCTAssertFalse(line.contains("?? \"\")") && !line.contains("isEmpty"), "un renglón reservado con texto vacío: \(line)")
        }
        XCTAssertTrue(decide.contains("facts.isEmpty ? \" \" : facts"), "la línea de datos reserva su renglón aunque no haya datos")
    }

    /// Ninguna tarea sobrevive a su vista (el abort de `completeFuture` tras el congelamiento): Barajar y la carta que vuela se
    /// cancelan al desaparecer, y el modelo de Decide no empieza nada después de `stop()`.
    func testNoTaskOutlivesItsView() throws {
        let files = try sources()
        let decide = try file("DecideView.swift", in: files)
        XCTAssertTrue(decide.contains("shuffling?.cancel()") && decide.contains("guard !Task.isCancelled"), "Barajar se cancela al cerrar")
        let mazo = try file("MazoMatch.swift", in: files)
        XCTAssertTrue(mazo.contains(".onDisappear { flight?.cancel()"), "la carta que vuela se cancela al irse el mazo")
        XCTAssertFalse(mazo.contains("        Task { @MainActor in"), "sin tareas sueltas en el mazo")
        let model = try SourceCache.text(repo.appendingPathComponent("ios/OrbitalCore/Sources/OrbitalModels/DecideModel.swift"))
        XCTAssertTrue(model.contains("guard !stopped else { return }"), "nada empieza después de cerrar la hoja")
    }

    /// Los datos son de la carta que se ve (13 nov 2026): al salir volando una carta, debajo ya dicen los de la que sube a su
    /// lugar (antes «La Oficina» seguía escrita un segundo debajo de «Avengers»).
    func testCardInfoFollowsTheVisibleCard() throws {
        let mazo = try file("MazoMatch.swift", in: try sources())
        XCTAssertTrue(mazo.contains("cards.first(where: { $0.imdb != leaving })"), "los datos saltan la carta que va volando")
        XCTAssertEqual(mazo.components(separatedBy: "leaving = s.imdb").count - 1, 2, "volando y fundiéndose, las dos marcan la que sale")
    }

    /// VoiceOver dice el nombre que se lee (13 nov 2026): el cartel elegido decía «The Office» y debajo se leía «La Oficina».
    func testSpokenTitleIsTheShownTitle() throws {
        let raw = try NSRegularExpression(pattern: #"accessibilityLabel\(Text\(verbatim: (option|s|suggestion|item|card)\.title\)\)"#)
        for source in try sources() {
            let name = source.name, text = source.lines.joined(separator: "\n")
            let hits = raw.numberOfMatches(in: text, range: NSRange(text.startIndex..., in: text))
            XCTAssertEqual(hits, 0, "\(name): el nombre de un título va con titleName, como el que se ve")
        }
    }

    /// Una puerta dice su nombre entero (regla de las puertas, Fernando, 18 nov 2026: DM-A), con la letra de su receta: no se
    /// parte («Decide / por mí»), no se corta y no se achica (15 dic 2026: en el SE el achique no alcanzó y salía «Decide po…»
    /// y «Desliza y g…»). Lo que se acomoda es la tarjeta, según lo que de verdad mide su texto: el abanico de siempre; si no
    /// cabe, uno más chico (el 17 Pro); si tampoco, sin el dado junto al nombre (el SE); si ni así (letra grande), el abanico
    /// arriba y el texto debajo. Las dos maneras van una por renglón. «La temporada» no se parte con guion («Navi-dad») ni se
    /// corta («La tempo…»). En pantalla lo cuidan `TextoCortadoUITests` y las capturas del SE y el 17 Pro.
    func testDoorsSayTheirNameWhole() throws {
        let files = try sources()
        let door = try file("DecideDoor.swift", in: files)
        XCTAssertFalse(door.contains("minimumScaleFactor"), "la puerta no achica su texto: se acomoda la tarjeta")
        // La cuenta del ancho (`room`) es la de la fila: sin un `Spacer` que meta un aire que no cuenta (15 dic 2026, el 17 Pro
        // decía «Decide por…» con 16 pt de menos).
        XCTAssertFalse(door.contains("Spacer("), "la fila de la puerta no lleva un aire que la cuenta del ancho no ve")
        let order = ["room(DS.ParaTiB.doorPoster) >= need.withDice {\n            row(beside, poster: DS.ParaTiB.doorPoster, wraps: false, dice: true)",
                     "room(DS.ParaTiB.doorPosterCompact) >= need.withDice {\n            row(beside, poster: DS.ParaTiB.doorPosterCompact, wraps: false, dice: true)",
                     "room(DS.ParaTiB.doorPosterCompact) >= need.plain {\n            row(beside, poster: DS.ParaTiB.doorPosterCompact, wraps: false, dice: false)",
                     "} else {\n            row(stacked, poster: DS.ParaTiB.doorPoster, wraps: true, dice: true)"]
        let places = order.map { door.range(of: $0)?.lowerBound }
        XCTAssertFalse(places.contains(nil), "junto al abanico, junto a uno más chico, sin el dado o debajo del abanico")
        XCTAssertEqual(places.compactMap { $0 }, places.compactMap { $0 }.sorted(), "en ese orden")
        XCTAssertTrue(door.contains("name(wraps: false, dice: true).fixedSize()") && door.contains("name(wraps: false, dice: false).fixedSize()"),
                      "se mide lo que el texto pide en un renglón, con la letra que tengas (no un número adivinado)")
        XCTAssertTrue(door.contains(#"Text("Elige entre tres")"#) && door.contains(#"Text("Desliza y guarda")"#), "las dos maneras, una por renglón")
        XCTAssertTrue(door.contains("Image(systemName: DS.Symbol.decide).foregroundStyle(DS.brandMoon)"), "el dado sigue junto al nombre donde cabe")
        XCTAssertTrue(door.contains(".padding(DS.Space.s4)   // DM-A"), "la puerta con 16 de aire, no 20")
        let tokens = try file("Tokens+Home.swift", in: files)
        let poster = Double(try XCTUnwrap(tokens.firstMatch(of: /doorPoster: CGFloat = (\d+)/)).1)!
        let compact = Double(try XCTUnwrap(tokens.firstMatch(of: /doorPosterCompact: CGFloat = (\d+)/)).1)!
        XCTAssertLessThan(compact, poster, "el abanico chico es más chico")
        let season = try file("Collections.swift", in: files)
        XCTAssertTrue(season.contains(#".lineLimit(name.contains(" ") ? 2 : 1)"#), "un nombre de una palabra no se parte con guion")
        XCTAssertTrue(season.contains("Eyebrow(text: when, reason: true).minimumScaleFactor"), "«La temporada · ahora» no se corta")
        // Las puertas de las consolas (Juegos): chicas, el nombre en dos renglones y todas del alto que eso pide («Game Boy
        // Adv…» en el SE, 15 dic 2026).
        XCTAssertTrue(try file("GamesView.swift", in: files).contains("title.recipe(.cardTitle).lineLimit(2)"), "el nombre de una consola, entero en dos renglones")
        // Las puertas de Biblioteca (15 dic 2026, el Duo abierto decía «Descarga / ndo» y «Tus películas…»): junto al ícono solo
        // si el nombre cabe en un renglón; si no, el ícono arriba y el texto debajo, sin cortar la línea.
        let library = try file("LibraryHome.swift", in: files)
        XCTAssertTrue(library.contains("ViewThatFits(in: .horizontal)") && library.contains("title.recipe(.cardTitle).fixedSize()"),
                      "la puerta de Biblioteca mide su nombre en un renglón antes de ponerlo junto al ícono")
        XCTAssertFalse(library.contains("detail.recipe(.footnote, color: DS.textMuted).lineLimit"), "la línea de una puerta no se corta")
        // «No me gusta cómo se ve todo el texto abajo» (Fer, 15 dic 2026): lado a lado, en columnas que dejan el nombre junto al
        // ícono; si no caben todas, la fila de abajo.
        XCTAssertTrue(library.contains("DoorGrid(minWidth: doorMin"), "las puertas en columnas con su ancho mínimo, no apretadas en una fila")
    }

    /// Todos los selectores miden lo mismo (SZ1, Fernando, 23 nov 2026: «que todos los selectores sean del mismo tamaño»):
    /// la pastilla de tipo en Inicio, Explorar, el Top 10 y las listas, el calendario de «Lo nuevo de lo tuyo», «Ver en la TV»
    /// de la portada y la cápsula del control y tu foto, 44 de alto. En un capítulo de Explorar se asoma sobre el aire sin
    /// empujarlo, con su línea fina hasta el control.
    func testSelectorsShareOneSize() throws {
        let files = try sources()
        let head = try file("Collections.swift", in: files)
        // El mismo aire arriba y abajo del control: no se asoma sobre el de arriba (chocaba con el póster de encima, 15 dic 2026).
        XCTAssertFalse(head.contains("chapterBleed"), "el control no se asoma sobre el aire de arriba")
        XCTAssertNil(head.firstMatch(of: /accessory\.padding\(\.vertical, *-/), "el control no se asoma sobre el aire de arriba")
        // EC-A (3 dic 2026): sin la línea fina; el control va a la derecha del título.
        XCTAssertTrue(head.contains("if !Self.besideTitle { Spacer(minLength: DS.Space.s2) }\n                        accessory"), "con control, va a la derecha del título")
        // Con mucho ancho, junto a su título: en la otra orilla quedaba lejos, del otro lado de las pestañas (15 dic 2026).
        XCTAssertTrue(head.contains("static var besideTitle: Bool { WindowMetrics.column.width >= WindowMetrics.largeSide }"), "con ancho, el control junto a su título")
        // Un logo redondo no toca su aro: Disney+ va más chico sobre su fondo (Fer, 15 dic 2026).
        let fan = try file("PlatformFan.swift", in: files)
        XCTAssertTrue(fan.contains("scale: DS.PlatformFan.roundScale(brand))"), "el logo redondo usa su escala")
        XCTAssertTrue(try file("Tokens+Home.swift", in: files).contains(#"brand == "disney" ? 0.84"#), "Disney+ no toca su aro")
        let pill = try file("Filters.swift", in: files)
        XCTAssertNil(pill.firstMatch(of: /DS\.KindPill\.(open|closed|dense|chapter)\b/), "la pastilla tiene un solo tamaño")
        let tokens = try file("Tokens+Learn.swift", in: files)
        let cell = Double(try XCTUnwrap(tokens.firstMatch(of: /static var cell: CGFloat \{ Mac\.sized\((\d+)\) \}/)).1)!
        XCTAssertEqual(cell + 4, 44, "con su orilla mide 44, como los demás selectores")
        let timeline = try file("HomeTimeline.swift", in: files)
        XCTAssertTrue(timeline.contains("\"Calendario del mes\", size: .selector"), "el calendario, en el círculo de 44 de los selectores")
        XCTAssertTrue(try file("HomeChannels.swift", in: files).contains("size: .selector"), "Canales, en el círculo de 44")
        let buttons = try file("Buttons.swift", in: files)
        XCTAssertTrue(buttons.contains("controlSize >= .large ? DS.IconButton.largeHeight : DS.Size.touchTarget")
                      && buttons.contains(".frame(minWidth: side, minHeight: side)   // SZ1"),
                      "«Ver en la TV» mide 44; junto a pastillas grandes, lo que ellas (2 dic 2026)")
        let header = try file("Shared.swift", in: files)
        XCTAssertTrue(header.contains(".frame(width: DS.Size.touchTarget, height: DS.Size.touchTarget)"), "cada botón de la cápsula del control y tu foto mide 44")
        let hero = try file("HomeHeroSlide.swift", in: files)
        XCTAssertTrue(hero.contains("ConfirmIconButton(symbol: \"tv.and.mediabox\""), "«Ver en la TV» es el botón redondo de siempre")
    }
}

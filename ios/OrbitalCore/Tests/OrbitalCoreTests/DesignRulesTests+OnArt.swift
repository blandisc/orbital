import XCTest

/// Lo que va escrito sobre arte oscuro se lee en claro (3 dic 2026: en la franja «Para esta noche» y en las tarjetas sin logo
/// el nombre salía oscuro sobre oscuro en modo claro). Un `TitleLogo` de las entradas, si no trae `dark:`, va con `.onArt()`.
extension DesignRulesTests {
    func testTitleOverArtIsLight() throws {
        var problems: [String] = []
        let dir = repo.appendingPathComponent("ios/App/Sources/Design")
        for name in try FileManager.default.contentsOfDirectory(atPath: dir.path) where name.hasPrefix("Entradas") {
            let lines = try String(contentsOf: dir.appendingPathComponent(name), encoding: .utf8).components(separatedBy: "\n")
            for (i, line) in lines.enumerated() where line.contains("TitleLogo(") && !line.contains("dark:") {
                let next = lines[i..<min(i + 4, lines.count)].joined()
                if !next.contains(".onArt()") { problems.append("\(name):\(i + 1)") }
            }
        }
        check(problems, "Un nombre sobre arte va en claro: ponle .onArt() (o dark:) al TitleLogo")
    }
}

/// Una cifra en contorno no enseña sus uniones (3 dic 2026: el «2» del Top 10 se veía cruzado por dentro). Cada letra se
/// une en una sola pieza (`normalized()`) antes de trazarla.
extension DesignRulesTests {
    func testOutlinedDigitsHaveNoSeams() throws {
        let file = repo.appendingPathComponent("ios/App/Sources/Design/Entradas.swift")
        let text = try String(contentsOf: file, encoding: .utf8)
        let problems = text.contains("CTFontCreatePathForGlyph") && !text.contains("glyph.normalized()") ? ["Entradas.swift"] : []
        check(problems, "El contorno de una cifra dibuja sus uniones: une la letra con normalized() antes de trazarla")
    }

    /// NM-A (Fernando, 3 dic 2026): el nombre de una tarjeta se dice una vez. Si va sobre el arte (logo o nombre), el renglón de
    /// abajo trae un dato, no el nombre otra vez.
    func testTheNameIsSaidOnce() throws {
        let problems = hits(#"WideCard\(.*caption: Text\(verbatim: titleName"#, in: try sources(["Screens", "Design"]))
        check(problems, "La tarjeta repite el nombre bajo el arte: abajo va un dato («T2 E6 · Episodio nuevo»)")
    }

    /// TM-A (Fernando, 3 dic 2026): tres tamaños de tarjeta. Los anchos de las piezas de una fila salen de póster, paisaje o
    /// destacado (`DS.Poster`); un ancho propio en cifras ya no entra.
    /// Con el dedo no hay «enfocada»: nada de aro blanco que sigue al deslizar ni de «termina a las…» en las tarjetas
    /// (Fernando, 3 dic 2026: «ese selector blanco… está horrible»; «eso de que a qué hora acaba, no me gusta»).
    func testCardsHaveNoFocusRingNorEndTime() throws {
        let problems = hits(#"entradaFocus|EndsAt\(|onScrollTargetVisibilityChange|Text\("termina a la"#, in: try sources(["Screens", "Design"]))
        XCTAssert(problems.isEmpty, "\(problems)")
    }

    /// «Llega pronto» en pósters (Fernando, 3 dic 2026: «me gustaría que fueran pósters, no la imagen esta horizontal»).
    func testComingSoonIsPosters() throws {
        let problems = hits(#"PosterView\(url: release\.backdrop"#, in: try sources(["Design"]))
        XCTAssert(problems.isEmpty, "\(problems)")
    }

    func testCardsComeInThreeSizes() throws {
        let tokens = try sources(["Design"]).filter { ["Tokens+Entradas.swift", "Tokens+Screens.swift"].contains($0.name) }
        let problems = hits(#"(wideWidth|sagaWideWidth|sagaSmallWidth)[^\n]*CGFloat = \d"#, in: tokens)
        check(problems, "Tarjeta con su propio ancho: usa DS.Poster.railWidth, stillWidth o featuredWidth")
    }

    /// FR-A (Fernando, 3 dic 2026): una franja oscura dentro de una página clara se desvanece arriba y abajo; no corta la página.
    func testDarkBandsFadeIntoThePage() throws {
        let band = try XCTUnwrap(try sources(["Design"]).first { $0.name == "Entradas+ParaTi.swift" }).lines.joined(separator: "\n")
        XCTAssertTrue(band.contains(".verticalFade(DS.Entrada.bandFade)"), "La franja «Para esta noche» se desvanece en sus orillas")
    }
}

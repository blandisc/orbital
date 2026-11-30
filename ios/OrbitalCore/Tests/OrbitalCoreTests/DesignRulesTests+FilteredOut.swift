import XCTest

/// Un filtro nunca deja la pantalla en blanco (revisión de Mi media, 29 nov 2026): con «Sin ver» y todo visto, o «Series» con
/// solo películas, Mi media no enseñaba nada. Toda pantalla que filtra lo que enseña por el tipo elegido (Todo · Películas ·
/// Series) o por «Sin ver» tiene su `DSEmptyState.filteredOut` («Nada de ese tipo» con «Ver todo»), o se lo pasa a la
/// cuadrícula (`showAll:`). Y lo que se carga en una pantalla y falla trae «Reintentar» (la vista de carpetas de Mi media
/// obligaba a salir y volver a entrar). Regla en `docs/ios-interfaz.md` § «Un vacío enseña qué hacer».
extension DesignRulesTests {
    func testAFilterThatLeavesNothingOutSaysSo() throws {
        var missing: [String] = []
        for file in try sources(["Screens"]) {
            let text = file.lines.joined(separator: "\n")
            let filtersByKind = text.contains("kind.isEmpty ?") && text.contains(".kind == kind }")
            let filtersUnwatched = text.contains(".unwatched")
            guard filtersByKind || filtersUnwatched else { continue }
            if !text.contains(".filteredOut") && !text.contains("showAll:") { missing.append(file.path) }
        }
        XCTAssertEqual(missing, [], "Filtra lo que enseña y no dice «Nada de ese tipo»: con el filtro que deja todo fuera queda en blanco")
    }

    func testWhatFailsToLoadOffersRetry() throws {
        var missing: [String] = []
        for file in try sources(["Screens"]) {
            for (i, line) in file.lines.enumerated() where line.contains("catch { self.error =") {
                let text = file.lines.joined(separator: "\n")
                if !text.contains("\"Reintentar\"") { missing.append("\(file.path):\(i + 1)") }
            }
        }
        XCTAssertEqual(missing, [], "Una carga que falla sin «Reintentar»: hay que salir y volver a entrar")
        // La vista de carpetas de Mi media, en especial: su aviso y su «Reintentar» juntos.
        let mimedia = try XCTUnwrap(sources(["Screens"]).first { $0.name == "MiMediaView.swift" })
        let folderView = mimedia.lines.drop { !$0.contains("struct MiMediaFolderView") }.joined(separator: "\n")
        XCTAssertTrue(folderView.contains("Button(\"Reintentar\""), "la vista de carpetas sin «Reintentar»")
    }

    /// «Buscaste hace poco» guarda la búsqueda que contestó (`rememberAnswered`), no el texto del campo, que puede ir una
    /// letra atrás (borrando quedaba «D»).
    func testSearchRemembersWhatWasAnswered() throws {
        let browse = try XCTUnwrap(sources(["Screens"]).first { $0.name == "BrowseView.swift" })
        let raw = browse.lines.enumerated().filter { $0.element.contains("remember(query)") }.map { "\(browse.path):\($0.offset + 1)" }
        XCTAssertEqual(raw, [], "se recuerda el texto del campo: usa `rememberAnswered(stillTyped:)`")
    }

    /// Al regresar de una subcarpeta de Mi media lo de antes se queda a la vista mientras se pide de nuevo: no se borra ni
    /// vuelve arriba (revisión del 30 nov 2026). Solo «Reintentar» lo cambia por la ruedita.
    func testFoldersKeepWhatWasThereWhileTheyRefresh() throws {
        let view = try XCTUnwrap(sources(["Screens"]).first { $0.name == "MiMediaView.swift" }).lines.joined(separator: "\n")
        XCTAssertTrue(view.contains("if again { error = nil; folders = nil }"), "al regresar no se borra la lista")
        XCTAssertTrue(view.contains("await load(again: true)"), "«Reintentar» sí vuelve a empezar")
    }
}

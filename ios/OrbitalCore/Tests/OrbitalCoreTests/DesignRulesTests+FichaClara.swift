import XCTest

/// 5 dic 2026 (Fernando, build 3191): «no me queda claro en qué está guardada», «le picas que ya no avise y no se quita» y «hay una
/// vibración cuando lo abres, como si lo estuvieras guardando». Reglas en `docs/ios-interfaz.md` § «La ficha dice dónde está y no
/// vibra sola».
extension DesignRulesTests {
    /// La vibración es de tu toque, nunca de lo que llega al cargar: ninguna vibración se dispara con un valor que cambia al cargar
    /// lo guardado, lo visto o los favoritos (`saved`, `watched`, `status`, `isFavorite`, `checked`…). Se dispara con un contador
    /// que sube en el toque (`taps`, `saveBuzz`…).
    func testHapticsFireOnTapsNotOnLoadedState() throws {
        let files = try sources(["Design", "Screens"])
        let loaded = #"dsFeedback\(.*trigger:\s*([A-Za-z_.]*\.)?(isFavorite|watched|status|saved|inLibrary|isSaved\(|checked|unfollowed|isFollowing\(|following)\b"#
        check(hits(loaded, in: files),
              "Una vibración no se dispara con lo guardado, visto o favorito que llega al abrir la pantalla: usa un contador que suba en el toque de la persona")
        let mark = try XCTUnwrap(files.first { $0.name == "WatchedMark.swift" })
        XCTAssertFalse(mark.lines.contains { $0.contains(".dsFeedback(") && !$0.trimmingCharacters(in: .whitespaces).hasPrefix("//") },
                       "La palomita de «Visto» no vibra sola: `watched` cambia también al cargar lo que ya viste")
        let estado = try XCTUnwrap(files.first { $0.name == "TitleView+Estado.swift" })
        XCTAssertTrue(estado.lines.contains { $0.contains(".dsFeedback(.success, trigger: saveBuzz)") }, "El botón de estado vibra con tu toque (`saveBuzz`), no con el estado")
    }

    /// Apagar la campana se ve al momento: es un renglón con palomita como los demás (no un `Toggle` del sistema, que dejaba la
    /// campana turquesa y sin palomita), y el ícono sale del estado de `FollowModel`.
    func testTurningOffTheBellChangesItsRow() throws {
        let estado = try XCTUnwrap(sources(["Screens"]).first { $0.name == "TitleView+Estado.swift" })
        let code = estado.lines.filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("//") }
        XCTAssertFalse(code.contains { $0.contains("Toggle(") }, "La campana de la ficha es un renglón con palomita, no un `Toggle`")
        XCTAssertTrue(code.contains { $0.contains("follow.isFollowing(model.metaID)") }, "El renglón de la campana lee si sigues la serie")
        XCTAssertTrue(code.contains { $0.contains(#"following ? "checkmark" : "bell""#) }, "Prendida lleva palomita; apagada, la campana sola")
    }

    /// El botón de estado dice DÓNDE está («En Mi lista», «Viendo», «La dejé»), no solo «Guardada», en series y en películas.
    func testStatusTileSaysWhereItIs() throws {
        let estado = try XCTUnwrap(sources(["Screens"]).first { $0.name == "TitleView+Estado.swift" })
        let text = estado.lines.joined(separator: "\n")
        XCTAssertTrue(text.contains("ActionTileLabel(title: Self.tileTitle(status, inList: model.inLibrary)"), "El mosaico de estado dice dónde está")
        for word in ["En Mi lista", "Viendo", "La dejé"] { XCTAssertTrue(text.contains("Text(\"\(word)\")"), "tileTitle dice «\(word)»") }
    }
}

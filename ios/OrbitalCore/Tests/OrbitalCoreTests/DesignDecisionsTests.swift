import XCTest

/// Las decisiones de Fernando del 2 nov 2026 (canvas «unslop vs Impeccable»), como reglas del sistema de diseño: si una se
/// rompe en cualquier pantalla, esta prueba lo dice. Él lo pidió así: «cuando te pido un cambio, impacta el sistema de diseño
/// y modifica todo lo demás que esté igual». Detalle en docs/sistema-de-diseno.md › «Decisiones del 2 nov 2026».
extension DesignRulesTests {
    /// «Ver todo» es la flecha pegada al título (`DSTitleChevron`), nunca una cápsula de texto.
    func testSeeAllIsTheTitleChevron() throws {
        let files = try sources()
        check(hits(#"DSCapsuleLabel\(title: Text\("Ver "#, in: files), "«Ver …» va como flecha del título (DSTitleChevron), no en cápsula")
        check(hits(#"struct SeeAllLabel"#, in: files), "SeeAllLabel ya no existe: usa DSTitleChevron")
        // Ni un renglón aparte al pie («Ver la lista completa ›») ni una tarjeta al final («Ver todas»): abre el encabezado con su
        // flecha (EX-5 y revisión final, 15 dic 2026). Cualquier variante de «Ver todo/todos/todas/más/la lista…» cuenta; VoiceOver
        // sí dice «Ver todo» (es el nombre de la flecha). Los de abajo hacen otra cosa, no abren «todo» de una sección.
        let otherAction: Set<String> = [
            "HistoryScreen.swift",          // «Ver más»: carga la página siguiente del historial
            "GamesView.swift",              // «Ver todos»: quita el filtro en el vacío
            "Feedback.swift",               // «Ver todo»: el mismo vacío de un filtro, en toda la app
            "VersionList.swift",            // «Ver todas las versiones»: cambia la vista de la misma hoja
            "SubtitlePanel+Dock.swift",     // pista de VoiceOver de la misma hoja de versiones
            "Letterboxd.swift",             // «Ver más en Letterboxd»: enlace afuera de la app
            "AdvancedFilterSheet.swift",    // «Ver más de N resultados»: el botón que aplica el filtro
            "DownloadSeriesViews.swift",    // «Ver todos los capítulos»: sale de lo descargado a la ficha de la serie (Fer, 15 dic 2026)
        ]
        check(hits(#""Ver (todo|todos|todas|más|(la )?lista)\b"#, in: files, skip: { otherAction.contains($0.name) },
                   unless: #"accessibility(Hint|Label)\(.*Text\("Ver todo"\)"#),
              "«Ver …» como renglón, tarjeta o botón: que el encabezado con su flecha abra la sección")
    }

    /// Un solo formato de día y mes en toda la app (15 dic 2026: «17 dic» y «7.ene» en la misma fila): `Strings.date`, que usa
    /// `Vocabulary.dayMonthShort`; nadie arma el suyo con el del sistema.
    func testOneDayMonthFormat() throws {
        let files = try sources(["Design", "Screens"])
        check(hits(#"day\(\)\.month\(\.abbreviated\)"#, in: files, skip: { $0.name == "GamesSettings.swift" }),   // Juegos: pendiente de su agente
              "Día y mes con `Strings.date(…, .dayMonthShort, …)`: un solo formato en toda la app")
    }

    /// Sin reflejos bajo pósters ni tarjetas, en ningún lado.
    func testNoReflections() throws {
        check(hits(#"scaleEffect\(x: 1, y: -1\)|[Rr]eflection\b|reflected\b"#, in: try sources()), "Sin reflejos (se quitaron de toda la app)")
    }

    /// La barra de pestañas se encoge a un botón al bajar y se abre al tocarla (DK-B, Fernando, 27 nov 2026: «vamos con LD1B y
    /// DKB»; antes, desde el 2 nov, siempre completa). La misma en el iPhone normal y en el Duo: es la del sistema. Nunca se esconde,
    /// salvo en el mosaico de Explorar a pantalla completa.
    func testTabBarShrinksOnScroll() throws {
        let files = try sources(["Design", "Screens", "App"])
        check(hits(#"tabBarMinimizeBehavior\("#, in: files, unless: #"\(\.onScrollDown\)"#), "La barra de pestañas se encoge al bajar (.onScrollDown, DK-B)")
        // En la Mac y en el iPad con espacio sí: sus pestañas van en el renglón del logo (`MacTabStrip`, MAC-A, 16 nov 2026; C1, 18 nov).
        // Y el mosaico de Explorar a pantalla completa en el iPhone (Fer, 11 dic 2026: «donde el único botón es para darle para atrás»).
        check(hits(#"for: \.tabBar"#, in: files, unless: #"toolbarVisibility\(TopRow\.tabsInLogoRow( \|\| hidden)? \? \.hidden : \.automatic, for: \.tabBar\)"#), "La barra de pestañas no se esconde")
    }

    /// Nada en mayúsculas en la app: todo en letra normal. La única excepción es el sello del mazo de Match, que imita un
    /// sello físico (Fernando, 2 nov 2026).
    func testNoSpacedCaps() throws {
        check(hits(#"\.dsCaps\(\)"#, in: try sources(), skip: { $0.name.hasPrefix("MazoMatch") }),
              "Sin mayúsculas: todo en letra normal (solo el sello de Match)")
    }

    /// Lo nuevo y lo de hoy van en el turquesa del logo (`DS.fresh`), no en el verde de «listo».
    func testNewAndTodayAreFresh() throws {
        let files = try sources().filter { ["HomeTimeline", "CornerRibbon", "Projection"].contains(($0.name as NSString).deletingPathExtension) }
        check(hits(#"DS\.(success|onSuccess)\b"#, in: files), "«Hoy» y «Nuevo» van en DS.fresh (el turquesa del logo)")
    }

    /// Un solo interruptor: el turquesa de la marca lo pone `DSSwitchStyle` para toda la app; ninguna pantalla lo pinta.
    func testTogglesAreNotTintedPerScreen() throws {
        check(hits(#"\.tint\(DS\.switchOn\)"#, in: try sources(), skip: { $0.name == "Buttons.swift" }), "Los interruptores los pinta DSSwitchStyle, no cada pantalla")
    }

    /// El turquesa es la voz de Orbital (el porqué, lo nuevo, lo encendido o lo que pasa ahora), nunca decoración: no pinta
    /// fondos, orillas ni íconos sueltos (Fernando, 2 nov 2026).
    func testTurquoiseIsNotDecoration() throws {
        check(hits(#"(background|strokeBorder|stroke)\(DS\.(orbitalBlue|brandMoon|eyebrow)\b"#, in: try sources(), skip: isArt),
              "El turquesa no pinta fondos ni orillas")
        check(hits(#"Image\(systemName:[^)]*\)[^\n]*foregroundStyle\(DS\.orbitalBlue\)"#, in: try sources()),
              "El turquesa no pinta íconos sueltos")
    }

    /// De dónde viene una lista lo dice su porqué; el sello de Trakt ya no va junto a un título.
    func testTraktIsNotATitleStamp() throws {
        check(hits(#"source: \.trakt\b"#, in: try sources()), "Trakt va en el porqué («Recomendadas por Trakt»), no como sello del título")
    }
}

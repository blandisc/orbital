import SwiftUI
import OrbitalCore

/// Sistema de diseño de Orbital para iPhone. Los valores salen de `OrbitalCore.DesignTokens` (los mismos de
/// `orbital/web/styles/palette.json`). **Nada se crea suelto**: las pantallas usan `DS.*` y las piezas de `Components.swift`.
/// Una prueba (`DesignTests`) revisa que ninguna pantalla escriba colores, tamaños ni duraciones a mano.
enum DS {
    // MARK: Color
    enum Palette {
        static func color(_ name: String) -> Color {
            guard let hex = DesignTokens.palette[name], let c = rgb(hex: hex) else { return .clear }
            return Color(red: c.r, green: c.g, blue: c.b)
        }

        /// Un color calculado a partir del arte («#rrggbb», p. ej. el tono del póster en el snapshot del widget).
        static func color(hex: String?) -> Color? {
            guard let hex, let c = rgb(hex: hex) else { return nil }
            return Color(red: c.r, green: c.g, blue: c.b)
        }
    }

    /// Un color que cambia con el modo claro u oscuro y con «Aumentar contraste» (`DesignTokens.Role`).
    static func role(_ role: DesignTokens.Role) -> Color {
        adaptive(dark: role.hex.dark, light: role.hex.light, highDark: role.highContrastHex.dark, highLight: role.highContrastHex.light)
    }
    /// Un papel solo del iPhone (`DesignTokens.PhoneRole`), con la misma regla.
    static func role(_ role: DesignTokens.PhoneRole) -> Color {
        adaptive(dark: role.hex.dark, light: role.hex.light, highDark: role.highContrastHex.dark, highLight: role.highContrastHex.light)
    }

    /// Una capa translúcida sobre el color de texto de cada modo (blanco en oscuro, negro en claro).
    static func overlay(_ opacity: Double) -> Color {
        adaptive(dark: DesignTokens.Ink.darkOverlay, light: DesignTokens.Ink.lightOverlay, opacity: opacity)
    }

    /// Con «Aumentar contraste» usa `highDark`/`highLight` (si no se dan, los mismos de siempre).
    static func adaptive(   // la usan también Tokens+Player y Tokens+Screens
dark: String, light: String, highDark: String? = nil, highLight: String? = nil, opacity: Double = 1) -> Color {
        func ui(_ hex: String) -> UIColor {
            let c = rgb(hex: hex) ?? (0, 0, 0)
            return UIColor(red: c.r, green: c.g, blue: c.b, alpha: opacity)
        }
        let (d, l) = (ui(dark), ui(light))
        let (hd, hl) = (ui(highDark ?? dark), ui(highLight ?? light))
        return Color(uiColor: UIColor { traits in
            let high = traits.accessibilityContrast == .high
            return traits.userInterfaceStyle == .light ? (high ? hl : l) : (high ? hd : d)
        })
    }

    // MARK: Papeles (cambian solos con el modo)
    static let bg = role(.background)
    static let surface = role(.surface)
    static let surfaceRaised = role(.surfaceRaised)
    static let text = role(.label)
    /// El texto atenuado y el más tenue: se leen (AA) también sobre el fondo teñido por el arte (`PhoneRole.mutedOnArt`,
    /// revisión del 11 nov), no solo sobre el fondo liso.
    static let textMuted = role(DesignTokens.PhoneRole.mutedOnArt)
    static let textFaint = role(DesignTokens.PhoneRole.faintOnArt)
    static let ink500 = role(.decorative)
    static let primary = role(.primary)
    static let onPrimary = role(.onPrimary)
    static let accent = role(.accent)
    /// «En vivo» (el único teal, como en la TV).
    static let live = role(.live)
    /// La línea del porqué arriba de un encabezado (ámbar, como el «porqué» de las portadas).
    /// Desde el 30 oct 2026 (decisión de Fernando, docs/producto/inicio-benchmark/): el porqué va en el turquesa de Orbital,
    /// el mismo papel que «En vivo» (con su versión oscura en modo claro, que sí se lee sobre el papel). Solo para el porqué
    /// de una sección (`DSSectionHead`): las etiquetas que no son porqué (datos, «Siguiente») siguen en `DS.warning`.
    static let eyebrow = role(.live)
    /// La luna de la marca (turquesa, igual en los dos modos).
    static let brandMoon = role(.brandMoon)
    /// Lo que salió bien o ya está (visto, descargado, conectado): el papel, como la TV.
    static let good = role(.accent)
    /// Todo interruptor prendido de la app: el turquesa de la marca (Fernando, 2 nov 2026, J3: «prendido se ve turquesa;
    /// apagado sigue gris»). Antes, el tinte de la app lo dejaba casi blanco con la bolita blanca y Ajustes usaba el verde.
    /// Lo pone `DSSwitchStyle` en toda la app (`OrbitalApp`), no cada pantalla.
    static let switchOn = brandMoon
    /// Lo que ya está o salió bien («conectado»): cambia con el modo para leerse en los dos (≥ 4.5:1, `DesignTests`).
    static let success = role(.success)
    /// Lo nuevo y lo de hoy («Hoy», el listón «Nuevo», el «Nuevo» del Top 10): el turquesa del puntito del logo (2 nov 2026).
    static let fresh = role(.fresh)
    static let onFresh = role(.onFresh)
    static let warning = role(.warning)
    /// El azul de Orbital: el del puntito del logo (Fernando, 31 oct 2026). Los íconos de los rótulos de Para ti, el
    /// calendario y las horas de «Lo que ves».
    static let orbitalBlue = brandMoon   // el color del puntito del logo (Fernando, 31 oct 2026)
    static let danger = role(.danger)
    static let hairline = overlay(DesignTokens.Opacity.hairline)
    static let fill = overlay(DesignTokens.Opacity.fill)
    static let fillStrong = overlay(DesignTokens.Opacity.fillStrong)
    static let track = overlay(DesignTokens.Opacity.track)
    /// El botón principal sólido de la ficha: negro (el color del texto) en claro y, en oscuro, invertido a blanco, que es lo
    /// que más resalta sobre la sala oscura. La letra va con el color del fondo.
    static let solidPrimary = text
    static let onSolidPrimary = bg

    // MARK: Sobre el arte (siempre la sala oscura, en los dos modos)
    /// El grafito más profundo: el fondo del tono del arte en modo oscuro y la base de los velos.
    static let backdropDeep = Palette.color("ink-1000")
    /// El papel: la base del tono del arte en modo claro.
    static let paper = Palette.color("paper")
    static let scrim = Palette.color("ink-1000").opacity(DesignTokens.Opacity.scrim)
    /// El texto secundario sobre el velo del arte (más claro que `textMuted`: el arte de fondo le quita contraste).
    static let onArtSecondary = Palette.color("paper").opacity(DesignTokens.Opacity.onArtSecondary)
    static let badgeBackground = Palette.color("ink-1000").opacity(DesignTokens.Opacity.badge)
    static let scrimStrong = Palette.color("ink-1000").opacity(DesignTokens.Opacity.scrimStrong)
    static let video = Color.black   // detrás de un video: negro de verdad
    static let subtitleText = Color.white       // subtítulos: blanco puro sobre el video, como cualquier reproductor
    static let subtitleShadow = Color.black.opacity(DesignTokens.Opacity.subtitleShadow)
    static let subtitleBox = Color.black.opacity(DesignTokens.Subtitle.boxOpacity)               // «Caja oscura»
    static let subtitleTranslucent = Color.black.opacity(DesignTokens.Subtitle.translucentOpacity) // «Translúcido»

    // MARK: Elevación (sombras)
    /// Las sombras de las piezas sobre el contenido: color, difuminado y cuánto bajan. Se usan con `.shadow(DS.Elevation.low)`.
    struct Elevation {
        var color: Color, radius: CGFloat, y: CGFloat = 0
        /// Un borde apenas despegado (texto, logos y tarjetas sobre el arte).
        static let low = Elevation(color: DS.scrim, radius: DS.Space.s1)
        /// Una pieza levantada que proyecta hacia abajo.
        static let medium = Elevation(color: DS.scrim, radius: DS.Space.s2, y: DS.Space.s1)
        /// Lo mismo, más marcado.
        static let high = Elevation(color: DS.scrimStrong, radius: DS.Space.s2, y: DS.Space.s1)
        /// La misma sombra con otro color (o `.clear` para quitarla sin mover nada) o con otra caída.
        /// Lo que flota encima de todo (la carta del mazo, el momento de la repisa): la más honda.
        static let floating = Elevation(color: DS.scrimStrong, radius: DS.Space.s4, y: DS.Space.s2)
        func color(_ color: Color) -> Elevation { Elevation(color: color, radius: radius, y: y) }
        func drop(_ y: CGFloat) -> Elevation { Elevation(color: color, radius: radius, y: y) }
    }

    /// Un brillo de color alrededor de una pieza (la cifra de un Top 10, un sello, lo elegido): no es sombra, no baja.
    /// Se usan con `.glow(color, .soft)`. Dos fuerzas, nada en medio.
    enum Glow {
        case soft, strong
        var radius: CGFloat { self == .soft ? DS.Space.s2 : DS.Space.s4 }
    }

    // MARK: Línea y opacidad
    /// Los grosores de toda línea (D5, 31 oct 2026): la fina de un separador, un contorno, lo elegido y el foco. Lo elegido
    /// va siempre en el color del texto (blanco en oscuro), nunca turquesa: `.dsSelectionRing(_:)`.
    enum Stroke {
        static let hairline: CGFloat = 0.5, regular: CGFloat = 1, selected: CGFloat = 2, focus: CGFloat = 3
    }

    /// Las opacidades con papel (D16): no se escribe otra. `disabled` lo que no se puede tocar; `dimmed` lo que aún no
    /// llega o ya pasó (un estreno próximo, un día pasado, las otras opciones); `faint` lo que casi no se ve (un fantasma,
    /// lo descartado); `pressed` al tocar; `selectedFill` el relleno de lo elegido.
    enum Opacity {
        static let disabled = DesignTokens.Opacity.disabled, dimmed = 0.6, faint = 0.35, pressed = DesignTokens.Opacity.pressed
        static let selectedFill = 0.12
        /// El vidrio de la barra de arriba en la Mac: se lee lo que pasa detrás sin que tape las pestañas.
        static let topGlass = 0.45
    }

    // MARK: Espacio y forma
    /// Los cuatro espacios de toda pantalla (Fernando, 31 oct 2026, decisión 2), medidos desde donde termina lo que se ve
    /// (el pie de un póster cuenta): del título a lo suyo, entre subsecciones, entre secciones y al pie.
    /// Arriba de cada pantalla, `titleToContent`. `DesignRulesTests.testScreensKeepTheLayoutRhythm` revisa que el primer contenedor de cada pantalla los use.
    enum Layout {
        static let titleToContent = Space.s2, betweenSubsections = Space.s6, betweenSections = Space.s8, screenBottom = Space.s16
        static let screenTop = Space.s2
    }

    enum Space {
        /// Siete pasos y nada más (D3-B, Fernando, 20 nov 2026): 4 y 8 dentro de un grupo, 16 y 24 entre piezas, 32, 48 y 64
        /// entre grupos. `tests/web/design-parity.test.mjs` falla si aparece otro (12, 20, 40 y 56 ya no existen).
        static let s1 = Mac.fit(DesignTokens.Space.s1), s2 = Mac.fit(DesignTokens.Space.s2), s4 = Mac.fit(DesignTokens.Space.s4)
        static let s6 = Mac.fit(DesignTokens.Space.s6), s8 = Mac.fit(DesignTokens.Space.s8), s12 = Mac.fit(DesignTokens.Space.s12)
        static let s16 = Mac.fit(DesignTokens.Space.s16)
        /// Del título de una hoja a su contenido, en todas las hojas (SD3-A).
        static let sheetHeaderGap = s4
        /// Margen lateral de las pantallas. En la Mac, el de una app de escritorio (17 nov 2026, Fernando: Inicio con el arte y
        /// las tiras pegados a la orilla de la ventana): con 16 pt, al 77 % salía de 12 px. C2: con espacio, `wideGutter`.
        static var gutter: CGFloat { WindowMetrics.roomy ? wideGutter : s4 }
        /// De la orilla de arriba de una hoja (con su asa) al primer título, en toda hoja que arma su propio encabezado
        /// (`dsSheetContent()`). Antes cada una tenía el suyo: 16 el calendario, 20 «Decide por mí», 24 «Tu Orbital». Con 24 el
        /// título quedaba pegado al asa (Fernando, 4 nov 2026, la 1774, la hoja de un pedido: «muy poco espacio arriba»): 32.
        static let sheetTop = s8
        /// Lo último de una hoja que se desplaza queda arriba de la esquina redonda y la barra de inicio (`fittedScrollSheet`).
        static let sheetBottom = s8
    }

    /// Las hojas: lo más que crece una hoja alta (por debajo de la altura completa, que iOS vuelve opaca). En el Duo cerrado
    /// la cápsula de la hora baja junto a la cámara: una hoja a la medida no sube hasta ella (su ✕ quedaba debajo); lo que no
    /// cabe abre completa, con su renglón junto a la hora. En el 17 Pro sigue en 0,86.
    enum Sheet {
        static var maxShare: CGFloat { WindowMetrics.shortPhone ? maxShareShortPhone : 0.86 }
        static let maxShareShortPhone: CGFloat = 0.74, versionStart: CGFloat = 0.6   // versionStart: «Versión» abre a este alto y ahí espera a que lleguen
        /// El alto más grande que se le pide a una hoja a la medida. iOS le suma abajo el margen de la barrita de inicio: en el
        /// Duo cerrado, sin restarlo, «Versión» subía ~40 pt de más y su esquina quedaba bajo la hora (29 nov 2026). En el
        /// 17 Pro no cambia.
        static var maxHeight: CGFloat {
            WindowMetrics.size.height * maxShare - (WindowMetrics.shortPhone ? WindowMetrics.homeIndicator : 0)
        }
    }

    enum Radius {
        static let xs = Mac.fit(DesignTokens.Radius.xs), sm = Mac.fit(DesignTokens.Radius.sm), md = Mac.fit(DesignTokens.Radius.md)
        static let lg = Mac.fit(DesignTokens.Radius.lg), xl = Mac.fit(DesignTokens.Radius.xl), xxl = Mac.fit(DesignTokens.Radius.xxl)
        static let pill = Mac.fit(DesignTokens.Radius.pill)
        /// DS-2 (7 dic 2026): dos esquinas con nombre de papel. `card` (8) para pósters, tarjetas y renglones; `sheet` (16)
        /// para hojas, portadas y arte grande. xs/sm/md valen lo mismo que `card` y lg/xl/xxl que `sheet` (vienen de
        /// design/tokens.json, compartido con la TV: se quedan como alias hasta coordinar el renombre).
        static let card = md, sheet = lg
        /// Las placas chicas de texto o ícono (calidad, fuente, «4K»): una sola esquina (antes 4, 5 y 7).
        static let tag = xs
        /// El logo de una app o plataforma: la esquina del ícono de iOS, en proporción a su lado (antes 4, 8 y 10 fijos).
        static func logo(_ side: CGFloat) -> CGFloat { side * logoShare }
        static let logoShare: CGFloat = 0.225
    }

    // MARK: Tipografía (con Dynamic Type: hace de «Tamaño del texto»)
    enum Typeface {
        case sm, md, lg, xl, xxl, display   // sin xs: nada en 11 pt (OI-5, DesignRulesTests+Legible)
        /// El tope de letra del campo de búsqueda del sistema (con letra de accesibilidad se dibujaba vacío).
        static let searchFieldMax = DynamicTypeSize.xxxLarge
        var style: Font.TextStyle {
            switch self { case .sm: .caption; case .md: .subheadline; case .lg: .headline; case .xl: .title2; case .xxl: .title; case .display: .largeTitle }
        }
    }

    static func font(_ face: Typeface, weight: Font.Weight = .regular) -> Font { DS.styled(face.style).weight(weight) }

    /// Recetas de texto de Proyección: cada pantalla usa estas, no tamaños sueltos. SF Pro con Dynamic Type; los datos
    /// (tiempos, temporadas, tamaños) con cifras tabulares (todas del mismo ancho), como `tabular-nums` en la TV.
    /// Negrita solo en el título más grande de la pantalla (`display`) y en placas y cifras (`badge`, `stat`); los demás títulos
    /// en seminegrita (D2-B, 20 nov 2026: `boldOnly` en design/tokens.json, lo vigila design-parity.test.mjs).
    /// La escala de la app, una por papel (no se escriben tamaños sueltos):
    /// | Papel        | Receta       | Tamaño (Dynamic Type)  | Dónde                                              |
    /// |--------------|--------------|------------------------|----------------------------------------------------|
    /// | Pantalla     | (barra nativa) / `display` | largeTitle, negrita | «Para ti», «Buscar»; las cifras héroe         |
    /// | Título de hoja | `title`    | title, seminegrita     | `DSSheetHeader`                                    |
    /// | Sección      | `groupLabel` | footnote, seminegrita  | `DSSectionHead(level: .section)` (pinta `DSChapterLabel`): agrupa varias cosas |
    /// | Subsección   | `section`    | title2, seminegrita    | `DSSectionHead` de una fila o estante, con su porqué |
    /// | Subsección de descubrir | `sectionQuiet` | title3, seminegrita | en Inicio, las filas que no son tuyas (Sugerencias, Por lo que viste, Top 10): `DSSectionHead(quiet:)` |
    /// | Porqué       | `eyebrow`    | footnote, seminegrita, turquesa | solo arriba de una subsección o de una portada |
    /// | Pieza        | `cardTitle`  | headline               | el nombre en una tarjeta o renglón                 |
    /// | Cuerpo       | `body`       | body                   | lo que explica                                     |
    /// | Secundario   | `secondary`  | subheadline            | datos bajo un título                               |
    /// | Pie          | `footnote`   | footnote               | notas, ayuda                                       |
    /// | Etiqueta     | `caption`    | caption                | placas, «T2 E5», leyendas                          |
    /// | Dato         | `data`       | footnote tabular       | números que se comparan                            |
    /// | Rótulo       | `label`      | footnote, seminegrita  | botones chicos, datos que resaltan                 |
    /// | Rótulo grande| `labelLarge` | subheadline, seminegrita | el valor de un control, un nombre en un renglón  |
    /// | Placa        | `badge`      | caption, negrita       | «4K», «Nuevo», cifras en una placa                 |
    /// | Grupo        | `groupLabel` | footnote, seminegrita  | el rótulo de un grupo (`DSGroupLabel`, en letra normal) |
    /// | Cifra        | `stat`       | largeTitle, gruesa, tabular | las cifras grandes de Lo que ves, el mazo     |
    enum TextRecipe {
        case display, title, section, cardTitle, body, secondary, footnote, caption, eyebrow, data
        /// Las que antes se armaban torciendo otra con `.weight` (D12): un rótulo o botón chico (`label`), uno mediano
        /// (`labelLarge`), una placa (`badge`), el rótulo de un grupo (`groupLabel`, con `DSGroupLabel`) y una
        /// cifra grande (`stat`, tabular).
        case label, labelLarge, badge, groupLabel, stat
        /// Una subsección de descubrir en una pantalla que mezcla lo tuyo con lo que descubres (Inicio): un paso abajo de
        /// `section`, para que lo tuyo pese más (Fernando, 2 nov 2026, C5). Solo del iPhone: la TV no mezcla las dos cosas.
        case sectionQuiet
        var font: Font {
            switch self {
            case .display: DS.styled(.largeTitle, brand: true).weight(.bold)
            case .title: DS.styled(.title, brand: true).weight(.semibold)
            case .section: DS.styled(.title2, brand: true).weight(.semibold)
            case .cardTitle: DS.styled(.headline)
            case .body: DS.styled(.body)
            case .secondary: DS.styled(.subheadline)
            case .footnote: DS.styled(.footnote)
            case .caption: DS.styled(.caption)
            case .eyebrow: DS.styled(.footnote).weight(.semibold)
            case .data: DS.styled(.footnote).monospacedDigit()   // números tabulares, como `tabular-nums` en la TV
            case .label: DS.styled(.footnote).weight(.semibold)
            case .labelLarge: DS.styled(.subheadline).weight(.semibold)
            case .badge: DS.styled(.caption).weight(.bold)
            case .groupLabel: DS.styled(.footnote).weight(.semibold)   // en letra normal desde el 2 nov 2026 (E3)
            case .sectionQuiet: DS.styled(.title3, brand: true).weight(.semibold)
            case .stat: DS.styled(.largeTitle).weight(.heavy).monospacedDigit()
            }
        }
    }

    /// El texto que se recorre cuando no cabe (`MarqueeText`): espera, avanza despacio hasta el final, espera y regresa.
    enum Marquee {
        /// Lo que se queda quieto antes de avanzar y al llegar al final.
        static let rest: Duration = .seconds(3), hold: Duration = .seconds(1.5)
        /// Puntos por segundo: se lee mientras avanza.
        static let speed: Double = 30
        /// El desvanecido de las orillas mientras no se ve entero.
        static let fade = Space.s2
        /// El paso de ida o de regreso: parejo, sin acelerar (se va leyendo).
        static func travel(_ seconds: Double) -> Animation { .linear(duration: seconds) }
    }

    /// La palomita de «Visto» (`WatchedMark`): su tamaño, el grosor del trazo y el aire de la palomita dentro del círculo.
    enum WatchedMark {
        static let size: CGFloat = 24, line: CGFloat = 2, checkInset = DS.Space.s2
    }

    /// Tirar para actualizar (`RefreshOrbit`): la marca, la luna, su órbita (fracción del tamaño, aplastada como el anillo),
    /// lo que tarda una vuelta, cuánto hay que jalar y lo chica que empieza la marca.
    enum Refresh {
        static let mark: CGFloat = 34, moon: CGFloat = 6, orbit: CGFloat = 0.5, orbitSquash: CGFloat = 0.4
        static let lap: Double = 1.1, threshold: CGFloat = 80, startScale: CGFloat = 0.6
        /// Lo menos que gira la luna al actualizar (RF3): una vuelta, aunque la red conteste antes.
        static let minimumSpin: Duration = .milliseconds(1100)
        /// El hueco que se abre arriba mientras actualiza (la marca y su aire).
        static let slot: CGFloat = 50
    }

    /// El arte con cuerpo (`Tiltable`): cuánto hay que mantener antes de inclinar, cuánto movimiento llega al tope, el tope en
    /// grados, la perspectiva, lo que se encoge agarrado y el brillo (opacidad y lo que recorre). Sin hundido en los pósters:
    /// en iOS 27 un estilo de botón propio retenía el dedo y la fila no se deslizaba (HomePicksUITests, 2 nov 2026).
    enum Tilt {
        static let hold: Double = 0.25, reach: CGFloat = 140, maxDegrees: Double = 9, perspective: CGFloat = 0.5, held = DS.Press.soft
        static let shine: Double = 0.28, shineTravel: CGFloat = 160
    }

    /// DS-1 (Fernando, 7 dic 2026): un solo «al presionar», en tres fuerzas, y un solo «levantar». Antes había ocho valores
    /// sueltos (0,98, 0,96, 0,94, 0,92, 0,88; 1,04, 1,05, 1,06). `soft`: superficies grandes (una puerta, un póster que se
    /// agarra); `base`: tarjetas y botones; `firm`: teclas e íconos chicos. `DesignRulesTests+Press` falla si aparece otro.
    enum Press { static let soft: CGFloat = 0.98, base: CGFloat = 0.96, firm: CGFloat = 0.92 }
    /// Lo elegido o bajo el puntero crece: `sm` lo elegido, `md` lo que se levanta al pasar el puntero o en una escena.
    enum Lift { static let sm: CGFloat = 1.04, md: CGFloat = 1.05 }

    /// OF-B (Fernando, 11 dic 2026): el aviso de «Sin conexión» arriba (`DSOfflineBanner`): su ícono, el aire entre ícono y
    /// texto, el relleno de la cápsula y lo que la separa de la barra de arriba. Igual en iPhone, iPad y Mac.
    enum Offline {
        static let symbol = "wifi.slash"
        static let gap = DS.Space.s1, padH = DS.Space.s4, padV = DS.Space.s2
        /// En el iPhone y el iPad, debajo del renglón del logo (bajo la isla).
        static let top = DS.Space.s12 + DS.Space.s1
        /// En la Mac, debajo del renglón del logo y las pestañas (que va dentro de la página).
        static let macTop = DS.Mac.fit(72)
        /// El lugar que deja la página donde iba la tarjeta de «Sin internet», para que el aviso no tape nada.
        static let room = DS.Space.s8 + DS.Space.s1
    }

    // MARK: Movimiento (sin movimiento con «Reducir movimiento»)
    enum Motion {
        /// Lo que tarda el salto de la barra de pestañas: lo que se recarga al volver a una pestaña espera esto.
        static let tabSettle: Duration = .milliseconds(450)
        static func base(_ reduce: Bool) -> Animation? { reduce ? nil : .easeOut(duration: DesignTokens.Motion.base) }
        /// Lo que se va y no debe estorbar (el aviso del ×2 al soltar): la mitad de rápido que `base`.
        static func fast(_ reduce: Bool) -> Animation? { reduce ? nil : .easeOut(duration: DesignTokens.Motion.fast) }
        static func enter(_ reduce: Bool) -> Animation? { reduce ? nil : .easeOut(duration: DesignTokens.Motion.enter) }
        /// El círculo del ×2 fijo que se vacía parejo mientras mantienes para quitarlo; con «Reducir movimiento», sin animar.
        static func unlockRing(_ reduce: Bool) -> Animation? { reduce ? nil : .linear(duration: DS.Timing.fastForwardUnlockAfter) }
        /// El aviso del ×2 al aparecer: resorte con poco rebote; y el vidrio que se parte o se junta al fijar o soltar (más vivo).
        static func speedAppear(_ reduce: Bool) -> Animation? { reduce ? nil : .spring(duration: DesignTokens.Motion.slow, bounce: 0.18) }
        static func speedMorph(_ reduce: Bool) -> Animation? { reduce ? nil : .spring(duration: growDuration, bounce: 0.22) }
        /// El candado del ×2 que se abre al poner el dedo para quitarlo (Fer, 8 dic 2026): el arco sube y gira con el reemplazo
        /// «magic» de SF Symbols y la insignia da un salto corto con rebote (`speedLockPop`). Interrumpible: si sueltas a medias,
        /// el resorte regresa desde donde va. Con «Reducir movimiento», solo un fundido del símbolo y nada se mueve.
        static func lockOpen(_ reduce: Bool) -> Animation? { reduce ? nil : .spring(duration: DesignTokens.Motion.base, bounce: DS.PlayerPanel.speedLockPop) }
        static func lockSymbol(_ reduce: Bool) -> ContentTransition { reduce ? .opacity : .symbolEffect(.replace.magic(fallback: .replace.downUp.byLayer)) }
        static func tint(_ reduce: Bool) -> Animation? { reduce ? nil : .easeInOut(duration: DesignTokens.Motion.tint) }
        /// AV1: el ícono de un aviso salta y la cápsula crece desde él, con rebote (los avisos ya no se piden sin «Reducir
        /// movimiento»: el aviso lo revisa antes).
        static let toastPop = Animation.spring(duration: DS.Toast.iconPop, bounce: DS.Toast.bounce)
        static let toastGrow = Animation.spring(duration: DS.Toast.grow, bounce: DS.Toast.bounce)
        static func spring(_ reduce: Bool) -> Animation? { reduce ? nil : .spring(duration: DesignTokens.Motion.slow, bounce: 0.2) }
        /// Un resorte sin rebote, para lo que cambia de alto y de forma a la vez (el control al estirarse o encogerse, los
        /// sustos al abrirse): sigue a la hoja en lugar de ir por su lado.
        static func smooth(_ reduce: Bool) -> Animation? { reduce ? nil : .smooth(duration: DesignTokens.Motion.slow) }
        /// Una hoja que ya abrió y se acomoda a lo que le llegó (la lista de «Versión»): sin rebote y pausada, para que el alto
        /// cambie como lo hace la hoja al abrir y no de un brinco (Fernando, 4 dic 2026: «la hoja salta demasiado rápido»).
        static func settle(_ reduce: Bool) -> Animation? { reduce ? nil : .smooth(duration: DesignTokens.Motion.enter) }
        /// La puerta entre Explorar y el mosaico: el mismo resorte suave, más pausado (23 nov 2026: «más suave»).
        static func door(_ reduce: Bool) -> Animation? { reduce ? nil : .smooth(duration: DS.ParaTiB.doorSeconds) }
        /// Lo que crece desde donde está y lo que viaja a su lugar (la pastilla de tipo, su círculo blanco): resorte que se
        /// asienta casi sin pasarse, más lento que `fold`. «Lo que crece no choca» (13 nov 2026; antes `morph` rebotaba).
        static func grow(_ reduce: Bool) -> Animation? { reduce ? nil : .spring(duration: growDuration, bounce: growBounce) }
        static let growDuration = 0.42, growBounce = 0.06
        /// Lo que cede su lugar o se recoge (la cápsula de al lado, la pastilla al cerrar): sin rebote y más rápido que `grow`.
        static func fold(_ reduce: Bool) -> Animation? { reduce ? nil : .smooth(duration: DesignTokens.Motion.base) }
        /// Lo que sobra al recogerse se apaga antes de que lo demás se cierre; y el hundido al apretar algo chico.
        static let fadeQuick: Animation = .easeOut(duration: DesignTokens.Motion.fast), press: Animation = .smooth(duration: DesignTokens.Motion.fast)
        /// Un rebote más marcado y corto: elegir un mosaico («Decide por mí» › Afinar).
        static func pop(_ reduce: Bool) -> Animation? { reduce ? nil : .spring(duration: DesignTokens.Motion.base, bounce: 0.45) }
        /// Solo un fundido de opacidad: se vale también con «Reducir movimiento» (no mueve nada). Lo que antes se animaba
        /// con `DS.Motion.…(false)` (cambiar de pestaña de texto, de periodo, de filtro) va con esto.
        static let fade: Animation = .easeInOut(duration: DesignTokens.Motion.base)
        /// Lo que se va de una fila (lo que terminaste de ver) se encoge a esto mientras se desvanece.
        static let leaveScale: CGFloat = 0.85
        /// Los estantes que llegan: suben esto, cada uno este tiempo después del anterior, y a partir del quinto ya no esperan más.
        static let entranceStep: Double = 0.06, entranceMax = 4
        /// Pasado este rato desde lo primero de una pantalla, lo que aparece (deslizando) ya no entra escalonado.
        static let entranceWindow: CFTimeInterval = 1.2
        /// Cuánto hay que empujar más allá de la orilla de una fila para el golpe en la mano, y qué tan fuerte.
        static let edgeOverscroll: CGFloat = 24, edgeIntensity: Double = 0.7
        /// Avance parejo, sin acelerar ni frenar: un anillo de progreso que se llena.
        static let steady: Animation = .linear(duration: DesignTokens.Motion.slow)
        /// Un salto corto y firme, sin rebote: algo que se acomoda en su lugar (una carta que vuelve, un riel que se reordena).
        static func snap(_ reduce: Bool) -> Animation? { reduce ? nil : .snappy(duration: DesignTokens.Motion.base) }
        /// Lo que se descubre despacio (el momento de la repisa, un número que aparece): sale y frena.
        static func reveal(_ reduce: Bool) -> Animation? { reduce ? nil : .easeOut(duration: DesignTokens.Motion.slow) }
        /// Una tarjeta que entra a una lista (Viendo en la TV, Desde la TV): baja un poco con un fundido y se va solo con el
        /// fundido. Con «Reducir movimiento», solo el fundido.
        static func appear(_ reduce: Bool) -> AnyTransition {
            reduce ? .opacity : .asymmetric(insertion: .opacity.combined(with: .offset(y: noticeDrop)), removal: .opacity)
        }
        /// El aviso de pantalla bloqueada entra con un fundido (también con «Reducir movimiento»).
        static func lockNoticeIn() -> Animation { .easeOut(duration: DesignTokens.Motion.base) }
        /// Lo que tarda en encogerse al círculo del candado.
        static let lockShrinkDuration = 0.3
        /// El candado sube y se desvanece. Con «Reducir movimiento» se desvanece en su sitio.
        static let lockRiseDuration = 0.4
        static func lockRise(_ reduce: Bool) -> Animation? { .easeOut(duration: reduce ? DesignTokens.Motion.base : lockRiseDuration) }
        /// Los avisos sobre la barra de pestañas (`Toast`, `BannerView`, la pastilla de calificar): el que llega baja un poco
        /// desde arriba con un fundido, y el que se va solo se desvanece (no brincan desde la orilla de abajo). Con «Reducir
        /// movimiento», solo el fundido.
        static let noticeDrop: CGFloat = -DS.Space.s4
        static func notice(_ reduce: Bool) -> AnyTransition {
            reduce ? .opacity : .asymmetric(insertion: .opacity.combined(with: .offset(y: noticeDrop)), removal: .opacity)
        }
    }

    /// La marca de Orbital (la de la TV: icons.js · mark y status-bar.css «La marca»). Todo en las unidades de su caja de 32
    /// (el planeta y el anillo) o en em de la palabra (la luna, el interletrado, el tamaño de la marca junto a la palabra).
    /// La píldora de una plataforma (`PlatformBadge`): el logo de la app a la izquierda, con sus esquinas.
    enum PlatformBadge { static let logo: CGFloat = 16, logoRadius = Radius.logo(16) }
    enum Brand {
        /// LT-B (11 dic 2026): los títulos en Sora (la del logo); el texto, en la letra del sistema (`DS.styled`), sin archivo.
        static let titleFace = "Sora-SemiBold"   // el nombre interno del archivo: un nombre que no existe cae a Helvetica
        static let box: CGFloat = 32
        static let planetRadius: CGFloat = 7.2, planetStroke: CGFloat = 2.8
        /// El anillo (la marca pulida del 1 nov 2026, la del ícono: scripts/make_icon.py): una pincelada centrada en el planeta e
        /// inclinada `ringTilt` grados, de `ringRadius` de punta a centro; su orilla de abajo baja `ringOuter` y la de arriba
        /// `ringInner` (gruesa al frente, en punta en las orillas). `ringGap`: el hueco que le abre al planeta; `ringReveal`, el
        /// trazo que la descubre al dibujarse.
        static let ringRadius: CGFloat = 14.51, ringOuter: CGFloat = 4.96, ringInner: CGFloat = 2.34, ringTilt: Double = -18.8   // ds-exception: en unidades de la caja de 32 (el dibujo de la marca)
        static let ringGap: CGFloat = 1.8, ringReveal: CGFloat = 5   // ds-exception: en unidades de la caja de 32 (el dibujo de la marca)
        /// La luna: su ancho, lo que sube sobre la línea de base y lo que la separa de la palabra (em).
        static let moon: CGFloat = 0.26, moonRise: CGFloat = 0.62, moonGap: CGFloat = 0.1   // ds-exception: en em de la palabra (la marca)
        /// De dónde cae la luna al aparecer (em) y lo chica que empieza.
        static let moonFromX: CGFloat = -0.9, moonFromY: CGFloat = -0.7, moonFromScale: CGFloat = 0.2
        /// «orbital»: interletrado apretado (em); la marca mide 1.7 veces la letra y va a media letra de ella.
        static let tracking: CGFloat = -0.03, markScale: CGFloat = 1.7, markGap: CGFloat = 0.2   // ds-exception: en em de la palabra (la marca)
        /// Al arrancar: el anillo se dibuja en este tiempo y la luna cae después (s), como en la TV (--duration-land).
        static let drawSeconds = 0.76, moonDelay = 0.76 * 1.7
        /// La letra de «orbital»: Sora SemiBold, la misma de la TV (--font-brand), del tamaño de la marca (Resources/Fonts).
        static func wordFont(_ size: CGFloat) -> Font { .custom("Sora-SemiBold", fixedSize: size) }
    }

    /// Medidas fijas.
    enum Size {
        /// El alto mínimo donde escribes «Tu nota» (gestor ola 3).
        static let noteEditor: CGFloat = 160
        /// Cuánto se desvanece la orilla de una tira horizontal que no cabe (`edgeFade`).
        static let edgeFade: CGFloat = 28
        /// La orilla de una fila de pósters que sigue (`rowEdge`): ancha, para que la tarjeta cortada se funda y no parezca rota.
        static let rowFade: CGFloat = 72
        /// Lo que se desvanece lo que se desliza justo arriba de un botón fijo abajo (`dsBottomBar`): nada queda cortado a la
        /// mitad detrás del botón ni se lee a través de él.
        static let bottomBarFade: CGFloat = 32
        /// La gota de los puntos de un carrusel: cuánto se alarga la activa y su resorte (respuesta y amortiguación).
        static let pageDotStretch: CGFloat = 2.6
        /// El logotipo arriba de Inicio (el tamaño de la letra de «orbital»).
        /// La marca de Inicio. Con 32 (a la par del título grande de Para ti, Descargas y Buscar) la barra no cabía en un iPhone de
        /// 375 pt y el perfil se iba al «···»: en un teléfono angosto va sin el planeta y a `headerWordmarkCompact`.
        static let headerWordmark: CGFloat = 32, headerWordmarkCompact: CGFloat = 28, compactWidth: CGFloat = 400
        /// Lo más ancho que crece un selector segmentado: en el iPad y la Mac no se estira a toda la ventana (como los de Apple).
        /// El iPhone (440 pt como mucho) no lo alcanza.
        static let segmentedMax: CGFloat = 480
        /// Lo más que se encoge un número de «Tu año» para caber en su tarjeta.
        static let statScale: CGFloat = 0.6
        /// Cuántas tarjetas de «En tendencia» se piden de antemano (fondo y logo).
        static let heroPrefetch = 3
        /// Cuánto hay que bajar para que el título grande se encoja (y el de Inicio diga otra cosa).
        static let titleCollapse: CGFloat = 8
        /// Cuánto hay que deslizar en un sentido para que la barra de Buscar se esconda (al bajar) o vuelva (al subir).
        static let barScrollHide: CGFloat = 12
        static let touchTarget = CGFloat(DesignTokens.Size.touchTarget), thumbSmall = CGFloat(DesignTokens.Size.thumbSmall)
        /// Cuánto puede encogerse un título de sección largo («Top 10 en Paramount+») antes de cortarse: así no brinca a dos renglones.
        static let titleShrink: CGFloat = 0.8
        static let cardMax = CGFloat(DesignTokens.Size.cardMax), grabber = CGFloat(DesignTokens.Size.grabber), grabberHeight = CGFloat(DesignTokens.Size.grabberHeight)
        static let logo = CGFloat(DesignTokens.Size.logo)
        /// El planeta solo, junto a un título o en el widget.
        static let markSmall: CGFloat = 22
        /// El planeta junto a «Tu Orbital» en el control: más grande que junto a un título suelto.
        static let markRemote: CGFloat = 34
        /// Lo que una marca redonda (el jitomate) baja de la línea del título: como la «o», que cae un poco abajo de la línea,
        /// así su cuerpo queda centrado con las mayúsculas en vez de verse flotando.
        static let markOvershoot: CGFloat = 1.5
        static let platformLogo = CGFloat(DesignTokens.Size.platformLogo)
        static let rankNumber = CGFloat(DesignTokens.Size.rankNumber)
        /// La cifra de un Top 10: enorme y pesada; no crece con Dynamic Type (es un adorno, el puesto ya se dice en la etiqueta).
        /// Como la TV (`.card-ranked__number`): la letra de siempre en negrita y las cifras juntas (`--tracking-rank: -.08em`).
        static let rankTracking = -rankNumber * 0.08
        static let logoHero = CGFloat(DesignTokens.Size.logoHero) * (ProcessInfo.onMac ? Mac.heroScale : 1)
        /// El anillo de la pieza enfocada del mosaico y la línea fina de las demás.
        static let focusRing: CGFloat = 2.5, hairline = Stroke.hairline
        /// El alto del logo en la franja del mosaico.
        static let captionLogo: CGFloat = 34
        /// El arte redondo del accesorio «En la TV».
        static let accessoryArt: CGFloat = 32   // alto del póster en el accesorio de abajo (como el de Música)
        /// La columna del símbolo en los renglones de una guía («Lo que puedes decir»): alinea los textos.
        static let iconColumn: CGFloat = 24
        /// Cuántos pósters de lo popular se piden al abrir la app (los del Top 10 de Buscar).
        static let searchPrefetch = 10
        /// Pósters vacíos mientras llega una búsqueda: dos filas completas en la Mac (11 columnas), no una a medias.
        static let searchPlaceholders = 22
        /// El mejor resultado de Buscar, en grande.
        static let searchTopHeight: CGFloat = 200
        /// «Los siguientes N episodios» del panel de Descargar.
        static let downloadNext = 3
        /// Los puntos de un carrusel.
        static let pageDot = CGFloat(DesignTokens.Size.pageDot)
    }

    /// El widget «Lo siguiente para ti» (también lo compila la extensión de widgets): barra de avance, miniatura de los renglones,
    /// dónde empieza el velo inferior del póster y cada cuánto se pide recarga si la app no avisa.
    /// N1: el vuelo del póster a Biblioteca al empezar una descarga. Tamaño, de dónde sale (fracción del alto), cuánto crece al
    /// tomarlo y cuánto queda al llegar, tiempos, y dónde está la pestaña (la cápsula izquierda de tres; Buscar a la derecha).
    enum Flight {
        static let poster: CGFloat = 56, startShare: CGFloat = 0.42, grabScale: CGFloat = 1.15, endScale: CGFloat = 0.3
        static let grab: Duration = .milliseconds(160), travel: Duration = .milliseconds(480)
        static let curve = Animation.timingCurve(0.5, 0, 0.2, 1, duration: 0.45)
        static let tabInset = DS.Space.s4, searchReserve: CGFloat = 80, libraryShare: CGFloat = 5.0 / 6, tabFromBottom: CGFloat = 46
    }

    enum Widget {
        static let progressHeight = CGFloat(DesignTokens.Widget.progressHeight), thumbWidth = CGFloat(DesignTokens.Widget.thumbWidth)
        static let scrimStart = DesignTokens.Widget.scrimStart, scrimStartWide = DesignTokens.Widget.scrimStartWide
        static let logoHeight = CGFloat(DesignTokens.Widget.logoHeight), logoWidth = CGFloat(DesignTokens.Widget.logoWidth), textShadowRadius = CGFloat(DesignTokens.Widget.textShadowRadius)
        static let fallbackRefresh = DesignTokens.Widget.fallbackRefreshHours * 3600
        /// La actividad en vivo de descargas: el póster (pixeles con que se guarda, ancho en la pantalla bloqueada y en la isla).
        static let activityPosterPixels: CGFloat = 240, activityPoster: CGFloat = 52, islandPoster: CGFloat = 44
        static let posterRadius = Radius.md
        /// La cuenta regresiva («1:12:24») tiene ancho fijo: un `Text(timerInterval:)` sin él se estira a todo lo que puede (en
        /// la isla compacta salía enorme y en medio). En la compacta, en vez de texto, un anillo chico que se llena solo.
        static let timerWidth: CGFloat = 64, compactRing: CGFloat = 18
        /// «Lo nuevo de lo tuyo» mediano: cuántos pósters caben (y de ellos, cuántos de lo que ya salió) y su ancho.
        static let releasesShown = 5, releasesOut = 2
        static let releasePoster: CGFloat = 50
        /// Lo más que se encoge un rótulo corto antes de cortarse («Madrugada», «Miércoles»).
        static let labelShrink: CGFloat = 0.8
        /// «Aquí» y «En la TV»: el alto (y, solo el ícono, el ancho) de cada botón.
        static let button: CGFloat = 30
        /// «Viendo en la TV»: el alto de cada botón (−10 s, pausa, +10 s; un objetivo táctil entero) y el círculo de la pausa.
        static let tvKey: CGFloat = 44
        /// En la isla abierta (alto fijo de iOS): póster y botones más chicos para que la pausa no se corte.
        static let islandKey: CGFloat = 32, islandTVPoster: CGFloat = 34, islandKeyFill = 0.16
        /// «Viendo en la TV» en la pantalla bloqueada: el póster a todo lo alto de la actividad (2:3, 96 pt de alto).
        static let tvPoster: CGFloat = 64
        /// D3: la barra de la tanda de descargas (alto, separación entre tramos y hasta cuántos tramos; más, una barra seguida).
        static let batchHeight: CGFloat = 6, batchGap = DS.Space.s1, batchSegmentsMax = 8
        /// TV3: el brillo de la luna de Orbital mientras suena.
        static let sealGlow: Double = 0.6
        /// «Los Simpson en la tele»: el ancho de la tele en el mediano, su proporción (con la antena), cuánto del ancho es pantalla,
        /// el marco y la esquina del mueble (fracciones del ancho) y la antena (alto, fracción del ancho; abertura en grados).
        static let simpsonsTV: CGFloat = 150, simpsonsTVAspect: CGFloat = 1.2, simpsonsScreenShare: CGFloat = 0.66
        static let simpsonsGap: CGFloat = 0.06, simpsonsBodyRadius: CGFloat = 0.12   // ds-exception: la tele de Los Simpson se dibuja como el aparato
        static let simpsonsAntenna: CGFloat = 0.22, simpsonsAntennaAngle: Double = 28
        /// «Los Simpson en la tele» cambia de episodio cada `simpsonsTurnMinutes` (a la hora y a la media, como la tele; Fernando,
        /// 4 nov 2026). Se dejan listos `simpsonsTurns` cuadros (seis horas) y, al acabarse, iOS pide los siguientes.
        static let simpsonsTurnMinutes = 30.0, simpsonsTurns = 12
        /// «Mosaico de una lista»: columnas y pósters por columna del muro (mediano y grande), cuánto más ancho que el widget es
        /// el muro (inclinado no deja huecos en las esquinas), cuánto baja una columna sí y una no, y dónde empieza el velo.
        static let listColumnsMedium = 7, listRowsMedium = 3, listColumnsLarge = 6, listRowsLarge = 5
        static let listWallOverscan: CGFloat = 1.25, listStagger: CGFloat = 0.5, listVeilStart = 0.45
        /// El mosaico avanza solo una fila cada `listStepMinutes` (iOS lo anima entre un cuadro y el siguiente; un widget no
        /// puede moverse de forma continua). Se dejan listos `listSteps` cuadros: seis horas.
        static let listStepMinutes = 20.0, listSteps = 18
        /// Los pósters que le faltan al mosaico los baja el widget: cuántos a la vez y cuánto espera cada uno (segundos).
        static let listDownloadsAtOnce = 6, listDownloadTimeout: TimeInterval = 8
    }
}

extension View {
    /// Una sombra del sistema de diseño (`DS.Elevation`).
    func shadow(_ elevation: DS.Elevation) -> some View {
        shadow(color: elevation.color, radius: elevation.radius, y: elevation.y)
    }
}

extension MatchedTransitionSourceConfiguration {
    /// La misma sombra en el origen de un zoom (el póster del que sale la ficha).
    func shadow(_ elevation: DS.Elevation) -> some MatchedTransitionSourceConfiguration {
        shadow(color: elevation.color, radius: elevation.radius, y: elevation.y)
    }
}


/// Regla «Las barras fijas no se salen con letra grande» (26 nov 2026): el renglón de arriba, el dock y el control de la TV
/// crecen hasta la letra más grande que no es de accesibilidad y ahí se quedan (sus textos no se esconden ni se salen); el
/// contenido sigue creciendo sin tope. DesignTests lo vigila.
extension DS {
    static let chromeTypeMax: DynamicTypeSize = .xxxLarge
}

extension View {
    /// Una barra fija: crece con la letra hasta `DS.chromeTypeMax`.
    func dsChromeType() -> some View { dynamicTypeSize(...DS.chromeTypeMax) }
}

/// El peso para resaltar una parte de un texto (el nombre dentro de una frase, la opción elegida). La letra en sí sale de las
/// recetas; esto solo la marca (SD1-A, 26 nov 2026).
extension DS {
    enum Weight {
        static let strong: Font.Weight = .semibold
        static let medium: Font.Weight = .medium
        static let plain: Font.Weight = .regular
        /// Los íconos chicos sobre un color (la palomita, el rayo): más gruesos para que se lean.
        static let bold: Font.Weight = .bold
        static let heavy: Font.Weight = .heavy
        static let hairline: Font.Weight = .ultraLight
    }
}

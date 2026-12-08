import Foundation

/// Los valores de diseño de Orbital, sin SwiftUI (se prueban contra `design/tokens.json`, el mismo archivo que usa la TV;
/// la app los convierte a `Color`).
/// «Nada se crea suelto»: las pantallas usan estos tokens, no colores ni medidas a mano.
public enum DesignTokens {
    // generado: inicio
    // Lo de aquí hasta «generado: fin» lo escribe scripts/generar_tokens.py desde design/tokens.json (lo que comparte con la
    // TV): se cambia allá y se vuelve a generar, no aquí.
    /// Paleta única: los mismos valores que `orbital/web/styles/palette.json`.
    public static let palette: [String: String] = [
        "ink-1000": "#070708", "ink-950": "#0c0c0e", "ink-900": "#131316", "ink-850": "#18181c", "ink-800": "#1e1e23",
        "ink-700": "#2a2a30", "ink-500": "#55555d", "ink-300": "#a3a3ab", "ink-250": "#babac1", "ink-200": "#cdcdd3",
        "paper": "#f5f4f0", "red-400": "#f0574d", "amber-300": "#f4c24d", "amber-700": "#9a6a00", "teal-300": "#5fd6c6",
        "pad-green": "#5cbf6d", "pad-red": "#e2514a", "pad-blue": "#4a8ae8", "pad-yellow": "#eec03a",
        "simpsons-yellow": "#ffd91f",
    ]

    /// El color de cada plataforma («otra»: Apple TV+ y las demás, plata). Igual que `platforms` en design/tokens.json.
    public enum Platform {
        public static let hex: [String: String] = ["netflix": "#e60a14", "disney": "#456eff", "hbo": "#7a3dff",
                                                   "prime": "#00a8e1", "paramount": "#0063ff", "otra": "#c7c7d1"]
        public static func color(_ brand: String) -> String { hex[brand] ?? hex["otra"]! }
    }

    /// Espacio (puntos): 4, 8, 16, 24, 32, 48, 64.
    public enum Space { public static let s1 = 4.0, s2 = 8.0, s4 = 16.0, s6 = 24.0, s8 = 32.0, s12 = 48.0, s16 = 64.0 }
    /// Las esquinas (puntos); la cápsula, `pill`, vive abajo (`extension DesignTokens.Radius`).
    public enum Radius { public static let xs = 8.0, sm = 8.0, md = 8.0, lg = 16.0, xl = 16.0, xxl = 16.0 }
    /// Duraciones en segundos (las de la TV: `design/tokens.json`); con «Reducir movimiento» valen 0.
    public enum Motion { public static let fast = 0.14, base = 0.22, slow = 0.32, enter = 0.52, tint = 0.7 }
    // generado: fin

    /// Los colores por su papel, en modo oscuro (la paleta de la consola) y en modo claro. Las pantallas nunca usan la paleta
    /// directa: usan estos papeles (`DS.bg`, `DS.text`…), que cambian solos con el modo. El claro es «papel»: el mismo
    /// grafito de la consola invertido, con el teal oscurecido para leerse sobre papel (prueba de contraste en `DesignTests`).
    public enum Role: String, CaseIterable, Sendable {
        /// Fondo de pantalla y superficies (tarjetas, renglones agrupados) y la superficie elevada (placeholders, hojas).
        case background, surface, surfaceRaised
        /// Texto principal, secundario y terciario (el terciario también se lee: ≥ 4.5:1, como `--color-text-faint` de la TV,
        /// el blanco al 50 % sobre el fondo).
        case label, secondaryLabel, tertiaryLabel
        /// Solo adornos que no son texto que leer (la cifra grande del Top 10): `--color-decorative` en la TV.
        case decorative
        /// La acción principal (una por pantalla) y el texto sobre ella.
        case primary, onPrimary
        /// Avance, selección y foco: el papel, como la TV (`--color-focus`, las barras de avance). El color lo pone el arte
        /// (`ArtPalette`), no un acento fijo.
        case accent
        /// «En vivo» (TV en vivo): el único uso del teal, como `--color-live` en la TV.
        case live
        /// La luna de la marca (ícono y logotipo «orbital»), como `--color-brand-moon`: fija, la misma en los dos modos.
        case brandMoon
        /// Avisos.
        case warning, danger

        /// «#rrggbb» de cada modo.
        public var hex: (dark: String, light: String) {
            switch self {
            case .background: (palette["ink-950"]!, "#f6f5f1")
            case .surface: (palette["ink-850"]!, "#ffffff")
            case .surfaceRaised: (palette["ink-800"]!, "#ebe9e3")
            case .label: (palette["paper"]!, "#111113")
            case .secondaryLabel: (palette["ink-250"]!, "#4c4c53")   // un paso más legible que ink-300 (2 nov 2026)
            case .tertiaryLabel: ("#868687", "#6b6b72")
            case .decorative: (palette["ink-500"]!, "#9a9aa1")
            case .primary: (palette["paper"]!, "#111113")
            case .onPrimary: (palette["ink-1000"]!, palette["paper"]!)
            case .accent: (palette["paper"]!, "#111113")
            case .live: (palette["teal-300"]!, "#0b7a6e")
            case .brandMoon: (palette["teal-300"]!, palette["teal-300"]!)
            case .warning: (palette["amber-300"]!, "#9a6200")
            case .danger: (palette["red-400"]!, "#c4362c")
            }
        }

        /// «#rrggbb» de cada modo con «Aumentar contraste»: el texto más contrastado y el fondo más separado de las superficies.
        public var highContrastHex: (dark: String, light: String) {
            switch self {
            case .background: ("#000000", "#ecebe5")
            case .surface: (palette["ink-800"]!, "#ffffff")
            case .surfaceRaised: (palette["ink-700"]!, "#dddbd4")
            case .label: ("#ffffff", "#000000")
            case .secondaryLabel: ("#dcdce1", "#34343a")
            case .tertiaryLabel: ("#b4b4bb", "#48484f")
            case .decorative: ("#6e6e76", "#85858c")
            case .primary: ("#ffffff", "#000000")
            case .onPrimary: ("#000000", "#ffffff")
            case .accent: ("#ffffff", "#000000")
            case .live: ("#99f6e4", "#065a51")
            case .brandMoon: hex
            case .warning: ("#fde68a", "#6e4600")
            case .danger: ("#fca5a5", "#9b2219")
            }
        }
    }

    /// Papeles solo del iPhone: no están en `design/tokens.json` (la TV no los usa y ese archivo es de la paridad TV ↔ iPhone,
    /// que vigila tests/web/design-parity.test.mjs sobre `Role`). Mismo contrato que `Role`: oscuro y claro, y con «Aumentar
    /// contraste»; `DesignTests` revisa su contraste en los dos modos.
    public enum PhoneRole: String, CaseIterable, Sendable {
        /// Lo que ya está o ya salió («Hoy» en «Lo nuevo de lo tuyo», el listón «Nuevo», una palomita de «conectado») y el
        /// texto sobre él. En oscuro, el verde de la tecla A del mando; en claro, el mismo verde más oscuro y la letra en
        /// papel, para que se lea sobre el papel (antes era el verde del sistema con letra clara: ≈ 2:1).
        case success, onSuccess
        /// Lo nuevo y lo de hoy («Hoy» y su línea en «Lo nuevo de lo tuyo», el listón «Nuevo», el «Nuevo» del Top 10): el
        /// turquesa del puntito del logo de Orbital, la firma de la app (Fernando, 2 nov 2026, B4 y D3: antes era el verde de
        /// «listo», un segundo acento junto al turquesa de los porqués). En claro, el mismo turquesa oscurecido para leerse.
        case fresh, onFresh
        /// El texto atenuado y el más tenue del iPhone (`DS.textMuted`, `DS.textFaint`). Casi todas las pantallas tiñen su
        /// fondo con el color del arte (`Backdrop`), así que se miden contra el peor tono posible del arte, no solo contra el
        /// fondo liso (revisión del 11 nov: «0 de 22 vistos» daba 3,15:1 sobre la ficha de una serie). En oscuro, un paso más
        /// claros que `secondaryLabel`/`tertiaryLabel` de la TV; en claro, los mismos. `DesignTests` lo vigila (≥ 4.5:1).
        case mutedOnArt, faintOnArt

        public var hex: (dark: String, light: String) {
            switch self {
            case .mutedOnArt: (palette["ink-200"]!, "#4c4c53")
            case .faintOnArt: ("#bcbcc2", "#5f5f66")
            case .success: (palette["pad-green"]!, "#1f7a3a")
            case .onSuccess: (palette["ink-1000"]!, palette["paper"]!)
            case .fresh: (palette["teal-300"]!, "#0b7a6e")
            case .onFresh: (palette["ink-1000"]!, palette["paper"]!)
            }
        }

        public var highContrastHex: (dark: String, light: String) {
            switch self {
            case .success: ("#86efac", "#14532d")
            case .onSuccess: ("#000000", "#ffffff")
            case .fresh: ("#99f6e4", "#065a51")
            case .onFresh: ("#000000", "#ffffff")
            case .mutedOnArt: ("#e4e4e8", "#34343a")
            case .faintOnArt: ("#d4d4d9", "#48484f")
            }
        }
    }

    /// Los tonos con que el arte puede teñir el fondo (`Backdrop.tone`): en oscuro, el `tint` de `ArtPalette`; en claro, su
    /// `accent` mezclado con el papel. Para medir el texto contra todos (un tono cada 3°, saturación baja y alta).
    public static func artBackdrops(light: Bool) -> [String] {
        var out: [String] = []
        for hue in stride(from: 0.0, to: 360, by: 3) {
            for saturation in [0.2, 0.55, 1.0] {
                let (tint, accent) = ArtPalette.palette(for: (hue, saturation))
                if !light { out.append(String(format: "#%02x%02x%02x", tint.r, tint.g, tint.b)); continue }
                let paper = rgb(hex: palette["paper"]!)!, mix = Projection.lightMix
                func blend(_ a: Int, _ b: Double) -> Int { Int((Double(a) * (1 - mix) + b * 255 * mix).rounded()) }
                out.append(String(format: "#%02x%02x%02x", blend(accent.r, paper.r), blend(accent.g, paper.g), blend(accent.b, paper.b)))
            }
        }
        return out
    }

    /// Las capas translúcidas (líneas, rellenos, velos) se calculan sobre el color de texto de cada modo: blanco en oscuro y
    /// negro en claro, con las opacidades de `Opacity`. Los velos sobre el arte son siempre negros (el arte es la sala oscura).
    public enum Ink { public static let darkOverlay = "#ffffff", lightOverlay = "#000000", scrim = "#000000" }

    /// El tono del arte que ilumina la pantalla (Proyección): cuánto se mezcla el color medio del arte con el fondo de cada modo.
    /// En oscuro se hunde hacia el grafito; en claro se vuelve un velo de color muy suave sobre el papel.
    public enum Projection { public static let darkMix = 0.55, lightMix = 0.84, fadeTo = 0.62 }

    /// El color de cada lista (`DS.ListTint`): el de siempre en oscuro y, en claro, el mismo tono más oscuro para que el ícono
    /// se distinga del papel (≥ 3:1 sobre el fondo y la superficie en los dos modos).
    public enum ListTint {
        public static let hex: [String: (dark: String, light: String)] = [
            "watching": ("#ffb547", "#c97800"), "library": ("#59c7fa", "#0793d5"), "bookmark": ("#ff70ad", "#ff388d"),
            "spark": ("#b58cff", "#a16eff"), "calendar": ("#2ec4a6", "#249b83"), "series": ("#7aa3ff", "#4f85ff"),
            "trend": ("#ff7a59", "#ff4719"), "flame": ("#ff9e0a", "#c77800"), "list": ("#9ed16b", "#63982f"),
            "addon": ("#c9a1ff", "#aa69ff"), "chart": ("#ff5e7d", "#ff4064"), "trophy": ("#ffd166", "#b88100"),
        ]
    }

    /// Contraste WCAG entre dos colores «#rrggbb» (1…21).
    public static func contrast(_ a: String, _ b: String) -> Double {
        func luminance(_ hex: String) -> Double {
            guard let c = rgb(hex: hex) else { return 0 }
            func channel(_ v: Double) -> Double { v <= 0.03928 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
            return 0.2126 * channel(c.r) + 0.7152 * channel(c.g) + 0.0722 * channel(c.b)
        }
        let (l1, l2) = (luminance(a), luminance(b))
        return (max(l1, l2) + 0.05) / (min(l1, l2) + 0.05)
    }

    /// Tamaños de letra (se escalan con Dynamic Type, que hace de «Tamaño del texto»).
    /// Sin `xs` (11 pt): nada se escribe en 11 (OI-5, 20 nov 2026); lo más chico es `sm`. `DesignRulesTests+Legible` lo cuida.
    public enum TextSize { public static let sm = 12.5, md = 15.0, lg = 17.0, xl = 22.0, xxl = 28.0, display = 34.0 }
    public enum Opacity {
        public static let hairline = 0.09, fill = 0.10, fillStrong = 0.16, faint = 0.5, track = 0.2, scrim = 0.62
        public static let scrimStrong = 0.92, badge = 0.8, pressed = 0.8, disabled = 0.4, shrink = 0.85, subtitleShadow = 0.9
        /// El texto secundario sobre el velo del arte.
        public static let onArtSecondary = 0.82
        /// Por debajo de esta luminancia media un logo se considera oscuro y se pinta claro sobre el arte.
        public static let darkLogoLuminance = 0.3
        /// …salvo que más de esta parte de sus píxeles tenga color (es un logo de color, no uno negro).
        public static let colorfulLogoShare = 0.08
        /// Por encima de esta luminancia media (y sin color) un logo es pálido: sobre el papel del modo claro no se lee, y la barra
        /// de la ficha dice el nombre en su lugar (AR1, 13 nov 2026). «INTERSTELLAR» (blanco con su brillo) mide 0.68 y «the
        /// office» 0.89; el dorado de El Padrino y el naranja de Dune tienen color y van tal cual.
        public static let paleLogoLuminance = 0.6
    }
    /// Subtítulos sobre el video: letra mínima, cuánto suben con los controles a la vista, espacio entre líneas
    /// (fracción de la letra), margen con el borde del video (fracción de su alto), sombra y contorno (fracción
    /// de la letra, para leerse sobre fondos claros).
    public enum Subtitle {
        public static let minFont = 15.0, liftWithControls = 72.0, lineGap = 0.15, edgeMargin = 0.05, shadowRadius = 0.08, outlineWidth = 0.06
        /// «Más arriba»: el margen de abajo (fracción del alto del video), para videos con letreros abajo o barras de la TV.
        public static let raisedMargin = 0.16
        /// «Caja oscura» y «Translúcido»: la opacidad del fondo detrás de cada línea, su relleno y su esquina (fracción de la letra).
        public static let boxOpacity = 0.75, translucentOpacity = 0.45, boxPaddingH = 0.35, boxPaddingV = 0.1, boxRadius = 0.15
    }
    /// Medidas fijas (puntos): el mínimo táctil de iOS, miniaturas, tarjetas.
    public enum Size {
        public static let touchTarget = 44.0, thumbSmall = 48.0, cardMax = 320.0, grabber = 40.0, grabberHeight = 5.0, logo = 80.0, gaugeScale = 0.45
        /// El logo de una plataforma (Netflix, Disney+…) en un chip o un encabezado: siempre la misma altura, venga el logo
        /// cuadrado o apaisado.
        public static let platformLogo = 18.0
        /// La cifra enorme de un Top 10 (estilo Netflix), detrás del póster.
        public static let rankNumber = 132.0
        /// El logo del título en el destacado de Inicio y en la ficha (en una pieza del mosaico va `logo`): tope de alto; de ancho,
        /// `cardMax`. Es el mismo tope relativo que `.title__logo` en la TV (más grande que el de la ficha lateral).
        public static let logoHero = 96.0
        /// Los puntos de un carrusel (como el control de páginas de iOS).
        public static let pageDot = 7.0
    }
    /// El fondo de pantalla (`Backdrop`, como `--art-tint` y `.backdrop__space` en la TV): hasta dónde se aclara el tono del arte
    /// hacia abajo (mezcla con el grafito), las estrellas del espacio vivo (cuántas, cuánto miden, qué tan tenues) y desde dónde se
    /// funde el arte a sangre con el fondo (fracción de su alto).
    public enum Backdrop {
        public static let scrimStart = 0.0, scrimMid = 0.42
        public static let tintFloor = 0.5, artFadeStart = 0.6
    }
    /// El cielo de fondo (`DS.Sky`, docs/producto/muvy-busqueda-premios/propuesta.html § Cielo): Crepúsculo de noche y Bruma
    /// lunar de día. El tono de arriba, las estrellas (blancas, frías y cálidas) y la franja de luz, en oscuro y en claro. Solo del
    /// iPhone (la TV no tiene cielo): por eso vive aquí y no en el `palette.json` compartido.
    public enum Sky {
        public static let hex: [String: (dark: String, light: String)] = [
            "dusk": ("#1c1730", "#e9e7f1"), "star": ("#f6f3ec", "#3a3c48"), "cold": ("#aac4ff", "#3e4d73"),
            "warm": ("#ffd8a6", "#6e5a44"), "band": ("#9d8fd6", "#ffffff"),
        ]
    }
    /// Relaciones de aspecto de las imágenes.
    public enum Aspect { public static let poster = 2.0 / 3.0, hero = 16.0 / 11.0, still = 16.0 / 9.0 }
    /// Esperas de la interfaz (segundos).
    public enum Timing {
        public static let controlsHide = 4.0, banner = 4.0, searchDebounce = 0.2, tick = 1.0, longPressDelay = 0.4
        /// Cuánto se queda a la vista el indicador de brillo o volumen después de soltar, antes de desvanecerse.
        public static let gestureIndicatorHold = 1.0
    }
    /// Gestos del reproductor (brillo, volumen, buscar arrastrando, 2× manteniendo el dedo), como en Infuse.
    public enum Gesture {
        /// Puntos de arrastre antes de decidir si el gesto es horizontal o vertical (y de que el toque deje de ser toque).
        public static let axisThreshold = 12.0
        /// Arrastrar horizontalmente toda la pantalla vale esta fracción de la duración…
        public static let seekMaxFraction = 0.10
        /// …o este tope en segundos, lo que sea menor.
        public static let seekMaxSeconds = 180.0
    }
    /// El widget «Lo siguiente para ti»: imágenes reducidas (el widget no va a la red y su memoria es corta), cuánto se oscurece el
    /// tono del arte (como `ArtTint`), la calidad del JPEG, cada cuánto se pide recarga si la app no avisa, el alto de la barra de
    /// avance y el ancho de la miniatura de los renglones del widget mediano (puntos).
    public enum Widget {
        /// Con cuánto se guarda cada imagen (lado largo, pixeles): un poco más de lo que pide el hueco más grande donde sale, en
        /// un iPhone Pro Max (× 3). El widget la lee ya recortada al tamaño exacto de su hueco (`WidgetImage.fill`), así que
        /// guardar más no pasa del límite de WidgetKit. Antes todas a 300 px y JPEG 0,7: borrosas (Fernando, 2 nov 2026).
        /// - Póster: el chico lo pinta a lo ancho (170 pt → 510 px de ancho, 765 de alto): el «large» de metahub (780×1170).
        /// - Ancha: el grande la pinta a lo ancho (364 pt → 1092 px): el fondo «medium» de metahub (1920×1080) reducido.
        /// - Logo: hasta 28 pt de alto y ~180 de ancho (540 px).
        public static let posterPixels = 900.0, widePixels = 1280.0, logoPixels = 600.0
        public static let jpegQuality = 0.82, tintMix = 0.55, fallbackRefreshHours = 6.0
        /// Segundos que el app espera antes de preparar el widget (no compite con la pantalla que se está abriendo).
        public static let publishDelay = 2.0
        public static let progressHeight = 3.0, thumbWidth = 44.0
        /// Dónde empieza el velo inferior del póster (fracción de su alto) para que el título se lea.
        public static let scrimStart = 0.25, scrimStartWide = 0.05
        /// Alto del logo del título y radio de la sombra del texto sobre el arte (contraste del dato, como en el destacado de Inicio).
        public static let logoHeight = 28.0, logoWidth = 180.0, textShadowRadius = 3.0
        /// «Los Simpson en la tele»: la imagen del episodio (más grande que un póster: llena el mediano) y cuántos episodios
        /// trae la tanda de cada día (uno cada media hora: ocho horas sin repetir; luego vuelve a empezar hasta que la app
        /// arme la del día siguiente). Cada imagen pesa ~60 KB en el disco; el widget pinta solo la del turno, reducida a la
        /// pantalla de la tele, así que la tanda no cuenta para su límite de memoria.
        /// La imagen del episodio se guarda completa (w780 de TMDB): la pantalla de la tele la deja con franjas.
        public static let simpsonsImagePixels = 780.0, simpsonsEpisodes = 16
        /// «Mosaico de una lista»: los pósters del muro (hasta 24 por lista). En el grande cada uno mide ~73 × 110 pt: se guardan
        /// a 330 px de alto, justo lo que ocupan, y el widget los pinta tal cual (a 450 y recortados ahí, el grande pasaba el
        /// límite de memoria del widget y se quedaba sin imágenes). Antes 220 px, borrosos.
        public static let listImagePixels = 330.0
        /// «Viendo en la TV»: cuánto salta cada botón (lo mismo que el control: 10 s) y cuántos segundos de diferencia con lo
        /// esperado justifican mandar otra actualización.
        public static let tvSkip = 10.0, tvDrift = 5.0
    }
    /// El mosaico de «Para ti» (como `foryou-mosaic.js` en la TV): cuánto se ensancha la columna enfocada,
    /// cuánto se espera quieto antes del ambiente o de «cobrar vida», y a qué ritmo sube sola cada columna.
    public enum Mosaic {
        /// Carriles: 4 en un iPhone a lo alto (2 si es angosto, menos de `compactWidth` puntos), 5 a lo ancho o en iPad; todas
        /// las piezas del mismo tamaño (`uniform`), para que ninguna quede tan chica que no se vea.
        public static let columnsPortrait = 4, columnsCompact = 2, columnsLandscape = 5, compactWidth = 360.0
        public static let uniform = true
        /// La enfocada crece un poco y las demás se apagan (como `.foryou-mosaic` en la TV: opacidad .5 y `saturate(.6)`; en el
        /// teléfono un poco menos apagadas, porque se ven a la vez más cerca).
        public static let focusScale = 1.04, dimmedOpacity = 0.6, dimmedSaturation = 0.6
        public static let growRatio = 1.8
        public static let idleSeconds = 2.0, aliveSeconds = 2.2, driftTick = 1.0
        public static let driftPerSecond = 16.0
        /// Inercia al soltar el mosaico, como una lista de iOS: cuánto de la velocidad queda tras un segundo (0.998 por ms,
        /// la desaceleración normal de `UIScrollView`), cuándo se detiene (pt/s) y cada cuánto se mueve (s).
        public static let flingDecayPerSecond = 0.135, flingStopSpeed = 20.0, flingFrame = 1.0 / 120
        /// Puntos por segundo de cada columna en el ambiente («Marea lenta», Fernando, 1 nov 2026: antes 12 a 19 y dos
        /// columnas se sentían apuradas): casi parejas y a la mitad. Se repite si hay más columnas.
        public static let driftPattern: [Double] = [8, 9, 8.5, 9.5, 8, 9]
        /// Una columna sube y la de al lado baja (las de turno impar): profundidad sin velocidad.
        public static let driftAlternates = true
        /// Al abrir, las columnas van alineadas (se recorre parejo); al empezar el ambiente, las de turno impar suben
        /// esta cantidad de separaciones y desde ahí cada una sigue a su ritmo.
        public static let ambientLiftGaps = 5.0
        /// Cuánto tarda la pieza quieta en acercarse («cobra vida», `--duration-alive` de la TV).
        public static let aliveZoomSeconds = 9.0
        public static let bufferHeight = 360.0
        /// Piezas fuera de pantalla que aún se pintan, × el alto del mosaico (arriba y abajo); el resto no se renderiza.
        public static let cullMargin = 0.5
        /// La fila enfocada, en alto, × el ancho de su columna: con las columnas angostas del iPhone
        /// hace falta más que en la TV (0,64) para que quepan etiqueta + logo + dato sin encimarse.
        public static let focusedRowRatio = 1.6
    }
}

/// La cápsula (como `--radius-pill` de la TV): fuera del bloque generado porque design/tokens.json mide las esquinas en rem.
public extension DesignTokens.Radius { static let pill = 999.0 }

/// Convierte «#rrggbb» en sus componentes 0…1.
public func rgb(hex: String) -> (r: Double, g: Double, b: Double)? {
    var text = hex.trimmingCharacters(in: .whitespaces)
    if text.hasPrefix("#") { text.removeFirst() }
    guard text.count == 6, let value = Int(text, radix: 16) else { return nil }
    return (Double((value >> 16) & 0xff) / 255, Double((value >> 8) & 0xff) / 255, Double(value & 0xff) / 255)
}

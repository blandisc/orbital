import SwiftUI
import OrbitalCore

/// Los tokens de la imagen: el fondo de pantalla, cómo se pide y se muestra el arte, y los pósters. Salieron de `Tokens.swift`
/// (27 nov 2026) para que no pasara de su tope de líneas (`FileBudgetTests`). También los compila el widget.
extension DS {
    /// El fondo de pantalla: tono del arte, estrellas del espacio vivo y el fundido del arte a sangre.
    enum Backdrop {
        /// Cuánto se mezcla el color del arte con el fondo de cada modo, y hasta dónde llega antes de fundirse con el fondo.
        static let lightMix = DesignTokens.Projection.lightMix, fadeTo = DesignTokens.Projection.fadeTo
        static let tintFloor = DesignTokens.Backdrop.tintFloor
        /// Dónde empieza el velo sobre el arte, dónde llega a medio y (al pie) a fondo.
        static let scrimStart = DesignTokens.Backdrop.scrimStart, scrimMid = DesignTokens.Backdrop.scrimMid
        static let artFadeStart = DesignTokens.Backdrop.artFadeStart
        /// VH-A (Fernando, 7 dic 2026): el velo del pie del destacado de Inicio, contado desde abajo. Solo la franja del texto se
        /// oscurece (0,88 al pie, 0,55 al 32 %, nada desde el 62 %); la parte de arriba del arte queda igual. Con el velo parejo
        /// el porqué y los datos quedaban en 4,24:1 sobre pósters claros (A1 pide 4,5). Como el pie del destacado de la TV.
        static let heroFootVeil = (foot: 0.88, mid: 0.55, midAt: 0.32, clearAt: 0.62)
        /// Un segundo brillo del mismo tono, abajo a un lado: lo de debajo del destacado no queda en negro liso.
        static let lowGlow: Double = 0.22
        static let lowGlowCenter = UnitPoint(x: 0.85, y: 0.75)
        static let lowGlowRadius: CGFloat = 420
        /// La ficha inmersiva (como un álbum en Música): toda la pantalla del tono del arte, que se hunde hacia el pie.
        static let immersiveDeep: Double = 0.55, immersiveGlow: Double = 0.35
        /// FC-1: arriba, el color claro del arte muy oscurecido (con el tono oscuro solo, la ficha se veía negra).
        static let immersiveTop: Double = 0.72
        static let immersiveGlowRadius: CGFloat = 520
    }

    /// Tamaño de los pósters (relación 2:3, como en la TV).
    /// A qué tamaño (lado más largo, en puntos) se reduce cada imagen remota al bajarla (`RemoteImage`).
    enum Image {
        /// `bleed`: el arte a sangre (la ficha, «En tendencia»). Un fondo 16:9 que llena un marco alto se dibuja más ancho que la
        /// pantalla (en la ficha de un iPhone, ~800 pt): con 480 se veía agrandado y suave.
        static let card: CGFloat = 200, mosaic: CGFloat = 192, logo: CGFloat = 240, platformLogo: CGFloat = 96
        /// En la Mac el arte a sangre mide la ventana (con 800 la portada se veía pixeleada, 16 nov 2026); iPhone y iPad, 800
        /// (más era casi el triple de memoria por imagen en el iPad sin que se notara).
        static var bleed: CGFloat { ProcessInfo.onMac ? max(bleedPhone, WindowMetrics.column.width) : bleedPhone }
        static let bleedPhone: CGFloat = 800
        /// Pixeles por punto con que se pide el arte a sangre (la pantalla del iPhone es 3×): se pide la versión que alcanza.
        static let bleedScale: CGFloat = 3
        /// Una tarjeta ancha de lado a lado (la portada de un estreno, `CoverCard`): con `card` se pedía la versión chica (480 px).
        static var wide: CGFloat { ProcessInfo.onMac ? max(widePhone, WindowMetrics.column.width / 2) : widePhone }   // en la Mac la tarjeta crece con la columna
        static let widePhone: CGFloat = 420
        /// El desenfoque de la copia que rellena el marco cuando la imagen va completa (`ArtFit.whole`).
        static let wholeBlur: CGFloat = 28
        /// Hasta dónde se ve nítido un fondo ancho completo arriba (`ArtFit.wholeTop`) antes de fundirse en su copia difuminada.
        static let wholeTopFade: CGFloat = 0.7
        /// Basta una miniatura para sacar el color medio del fondo.
        static let tintPixels: CGFloat = 48
        /// La imagen de un aviso («Ya está para ver»): el lado más largo y la calidad del JPEG.
        static let notification = 1000, notificationQuality: CGFloat = 0.82
    }

    enum Poster {
        static let aspect = DesignTokens.Aspect.poster
        static let stillAspect = DesignTokens.Aspect.still
        /// El póster de una tira: 112 pt en el iPhone; en una ventana ancha (iPad, Mac, desde `gridWideWidth`) más grande: con
        /// el tamaño del teléfono se veían diminutos en una pantalla de 13". Se lee al pintar: cambia solo al cambiar la ventana.
        static var railWidth: CGFloat {   // con espacio, C5 (`filling`); si no, sin el panel de la derecha
            // El Duo abierto: tres por mitad, y en reposo el pliegue cae entre dos pósters en toda fila (Biblioteca, Explorar,
            // la ficha), como en Inicio; antes uno quedaba partido («Mi lista», 30 nov 2026).
            if let fold = Fold.cardWidth(perHalf: 3) { return fold }
            let wide = ProcessInfo.onMac ? Mac.railWidth : railWidthWide
            return WindowMetrics.roomy ? filling(target: wide, columns: railColumns) : WindowMetrics.column.width >= gridWideWidth ? wide : railWidthCompact
        }
        static let railWidthCompact: CGFloat = 112, railWidthWide: CGFloat = 148
        static let gridMinimum: CGFloat = 100
        /// `DSPosterGrid`: columnas fijas que llenan el ancho (3; 4 en pantallas anchas; 2 con letra de accesibilidad) y
        /// desde qué ancho de contenido cuenta como ancha (iPhone horizontal, iPad).
        static let gridColumns = 3, gridColumnsWide = 4, gridColumnsLarge = 2
        static let gridWideWidth: CGFloat = 600
        /// Cuántas columnas en `width` (el ancho del contenido, con sus márgenes).
        static func gridColumns(for width: CGFloat) -> Int {
            guard width >= gridWideWidth else { return gridColumns }
            let inner = width - DS.Space.gutter * 2 + DS.Space.s2
            // Los pósters de una cuadrícula miden lo mismo que los de las filas (26 nov 2026: en Buscar, los resultados salían
            // más chicos que «Lo más popular hoy» justo arriba): tantas columnas como quepan del ancho de una fila.
            return max(gridColumnsWide, Int(inner / (railWidth + DS.Space.s2)))
        }
        /// Las cuadrículas «de dos en dos» del iPhone (Top 10 completo, tus listas, Seguir viendo): en una ventana ancha (iPad,
        /// Mac) dos columnas hacían pósters de ~500 pt; ahí van tantas como quepan de al menos `wideMin`. El iPhone (vertical
        /// siempre, menos de `gridWideWidth`) queda igual: dos.
        static func pairColumns(spacing: CGFloat, wideMin: CGFloat = pairWideMin) -> [GridItem] {
            if let fold = Fold.columns(minimum: wideMin, spacing: spacing) { return fold }
            guard WindowMetrics.column.width >= gridWideWidth else { return Array(repeating: GridItem(.flexible(), spacing: spacing), count: 2) }
            return [GridItem(.adaptive(minimum: wideMin), spacing: spacing, alignment: .top)]
        }
        static let pairWideMin: CGFloat = 170, stillWideMin: CGFloat = 280
        static let episodeThumbWidth: CGFloat = 122
        /// Una tarjeta de «Próximos estrenos»: dos y un pedazo (`peek`) de la tercera, en cualquier ancho (con un ancho fijo, en un
        /// iPhone de 375 pt las dos llenaban la pantalla y parecía una cuadrícula que terminaba a 5 pt del borde).
        static let peek: CGFloat = 28
        /// Una pieza ancha (16:9) de un riel: «Todo lo que sigues», episodios nuevos.
        static var stillWidth: CGFloat {   // con espacio, C5 (`filling`)
            WindowMetrics.roomy ? filling(target: stillWidthWide, columns: stillColumns) : WindowMetrics.column.width >= gridWideWidth ? stillWidthWide : stillWidthCompact
        }
        static let stillWidthCompact: CGFloat = 220, stillWidthWide: CGFloat = 280
        /// TM-A (Fernando, 3 dic 2026): tres tamaños de tarjeta en toda la app. Una fila nueva escoge uno de estos, no un ancho propio.
        /// Póster (`railWidth`), paisaje (`stillWidth`) y destacado (`featuredWidth`, la pieza grande de una entrada).
        static let featuredWidth: CGFloat = 300
        static let heroHeight: CGFloat = 300
        /// El póster pequeño de «Viendo en la TV» (misma relación 2:3, más chico que el de la tira).
        static let nowPlayingWidth: CGFloat = 56
        /// La tarjeta «Desde la TV»: arte ancho con su logo, datos y acciones encima.
        static let fromTVHeight: CGFloat = 220
    }

    /// El iPhone Duo a medio abrir con el pliegue vertical (`foldSideways`); abierto del todo no se parte (1 dic 2026). Una cuadrícula ahí va en columnas pares, la mitad
    /// en cada pantalla, y entre las dos de en medio el pliegue con su aire; ninguna tarjeta cae en la bisagra (30 nov 2026).
    enum Fold {
        static var splits: Bool { WindowMetrics.foldSideways && WindowMetrics.column.width > WindowMetrics.duoHalf * 1.5 }
        /// El aire a cada lado del pliegue (el mismo que `DS.TitleAction.duoFoldAir`): el que pide el sistema; sin él, el nuestro.
        static var air: CGFloat { WindowMetrics.foldAir ?? DS.Space.s4 }
        static var gap: CGFloat { air * 2 + WindowMetrics.foldWidth }
        /// Lo que cabe en una mitad, de la orilla al aire del pliegue: el texto y los botones (portada, ficha), que nunca lo cruzan.
        static var half: CGFloat { WindowMetrics.duoHalf - DS.Space.gutter - air }
        /// FD1-B (Fernando, 30 nov 2026: «vamos con la B»): sin franja para el arte. Filas y cuadrículas corren de orilla a orilla
        /// como en el iPad, y en reposo el pliegue cae en el espacio normal entre dos tarjetas (`seam`). Solo el texto y los
        /// botones esquivan el pliegue (`gap`, `half`, `DS.TitleAction.duoFoldGap`).
        static let seam = DS.Space.s2
        /// Lo que mide una mitad de tarjetas: de la orilla a la costura del pliegue.
        /// FD1-B: lo que se recorre el texto de una tarjeta que toca el pliegue (en coordenadas de la ventana) para quedar fuera
        /// de él con su aire; cero si no lo toca o no es el Duo abierto.
        static func textInsets(of frame: CGRect) -> EdgeInsets {
            guard splits else { return EdgeInsets() }
            let start = CGFloat(WindowMetrics.duoHalf) - air, end = CGFloat(WindowMetrics.duoHalf) + WindowMetrics.foldWidth + air
            guard frame.maxX > start, frame.minX < end else { return EdgeInsets() }   // no lo toca
            // El texto se queda del lado con más espacio (una tarjeta que cruza todo el pliegue también; revisión del 30 nov).
            let left = start - frame.minX, right = frame.maxX - end
            return right >= left ? EdgeInsets(top: 0, leading: end - frame.minX, bottom: 0, trailing: 0)
                                 : EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: frame.maxX - start)
        }
        static var cardHalf: CGFloat { (WindowMetrics.column.width - 2 * DS.Space.gutter - seam) / 2 }   // desde la columna: con margen seguro a un lado, la del pliegue se corría (DuoOpenUITests)
        /// Una fila que se desliza en el Duo (nil fuera de él): el ancho de cada tarjeta para que quepan `perHalf` en una mitad.
        /// Con `pause(after:)`, en reposo el pliegue cae entre dos tarjetas, como «Seguir viendo» (Fernando, 30 nov 2026).
        static func cardWidth(perHalf: Int, spacing: CGFloat = DS.Space.s2) -> CGFloat? {
            guard splits else { return nil }
            return (cardHalf - CGFloat(perHalf - 1) * spacing) / CGFloat(perHalf)   // sin redondear: si no, la orilla derecha queda corta
        }
        /// Las columnas de una cuadrícula en el Duo (nil fuera de él): tantas por mitad como quepan de al menos `minimum`.
        static func columns(minimum: CGFloat, spacing: CGFloat, alignment: Alignment? = .top) -> [GridItem]? {
            columns(perHalf: max(1, Int((cardHalf + spacing) / (minimum + spacing) + 0.001)), spacing: spacing, alignment: alignment)   // el mínimo puede ser justo el de `cardWidth`: sin el respiro, 2,9999 daba 2
        }
        /// `count` columnas iguales; en el Duo, la mitad (al menos una) en cada pantalla.
        static func grid(_ count: Int, spacing: CGFloat, alignment: Alignment? = .top) -> [GridItem] {
            columns(perHalf: max(1, count / 2), spacing: spacing, alignment: alignment) ?? Array(repeating: GridItem(.flexible(), spacing: spacing, alignment: alignment), count: count)
        }
        /// Lo mismo con un número fijo por mitad (los seis mosaicos de la búsqueda avanzada: tres y tres).
        static func columns(perHalf: Int, spacing: CGFloat, alignment: Alignment? = .top) -> [GridItem]? {
            guard splits else { return nil }
            return (0..<perHalf * 2).map { GridItem(.flexible(), spacing: $0 == perHalf - 1 ? seam : spacing, alignment: alignment) }
        }
    }
}

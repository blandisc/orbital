import SwiftUI
import OrbitalCore

// Tu avatar, el color de cada lista, el control remoto, el mosaico, lo guardado y la cinta (aparte de Tokens+Screens.swift por su presupuesto de 600 renglones).
extension DS {
    /// Tu avatar: en Inicio (junto al saludo) y en Ajustes.
    enum Avatar {
        /// En la Mac crece con la letra (17 nov 2026): de 34 pt salía de ~26 px junto a las pestañas; DK (22 nov) un paso más.
        static let toolbar: CGFloat = ProcessInfo.onMac ? DS.Mac.sized(38) : 34, picker: CGFloat = 64
        /// La esquina de un ícono de app (la curva de iOS: 22.37 % del lado).
        static let iconCorner: CGFloat = 0.2237
    }

    /// El color de cada lista (su ícono en Inicio y Para ti): fijo, el mismo siempre, para encontrarla de un vistazo. Tonos de
    /// brillo parecido para que ninguno grite más que los demás. En claro, el mismo tono más oscuro (`DesignTokens.ListTint`).
    enum ListTint {
        private static func tint(_ name: String) -> Color {
            guard let hex = DesignTokens.ListTint.hex[name] else { return .clear }
            return adaptive(dark: hex.dark, light: hex.light)
        }
        static let watching = tint("watching")   // ámbar
        static let library = tint("library")     // azul cielo
        static let bookmark = tint("bookmark")   // rosa
        static let spark = tint("spark")         // violeta
        static let calendar = tint("calendar")   // verde agua
        static let series = tint("series")       // azul
        static let trend = tint("trend")         // coral
        static let flame = tint("flame")         // naranja
        static let list = tint("list")           // verde
        static let addon = tint("addon")         // lila
        static let chart = tint("chart")         // frambuesa
        static let trophy = tint("trophy")       // oro
    }

    /// El control completo de la TV (`TouchPad`, `RemoteKey`).
    /// `DSLoadingSheen`: cuánto tarda la luz en recorrer el texto, qué tan ancha va y qué tan tenue queda sin movimiento.
    enum Sheen {
        static let period: Double = 1.8, band: CGFloat = 0.45, dim: Double = 0.55
    }
    enum Remote {
        /// «Cómo lo ves» (IV-A): cuántas versiones enseña.
        static let versionsShown = 8
        /// «Cómo lo ves»: el póster de lo que suena, arriba.
        static let watchPoster: CGFloat = 60
        /// Al tocar: la tecla se hunde a esta escala y la flecha del pad que se mandó crece a esta.
        static let keyPress = DS.Press.firm, arrowFlash: CGFloat = 1.3
        /// Desde qué ancho de ventana el control va en un panel fijo a la derecha (iPad horizontal, Mac) en vez de una
        /// tarjeta: el iPad de pie (de 820 a 1024 pt) se queda con la tarjeta, que no aprieta el contenido.
        /// El iPhone Duo abierto y acostado (951 pt) también lleva panel, aunque mida menos (DU4-A, 26 nov 2026: `duoBook`
        /// en `RootView.remoteAsPanel`): ocupa la mitad derecha, del pliegue a la orilla (`panelWidth`).
        static let panelWindowWidth: CGFloat = 1000
        /// El Duo de pie con el control estirado: el arte de lo que suena mide esta parte de lo que hay arriba del pliegue (≈ 227 pt
        /// de 455). Un alto fijo, no medido: medirlo en la ventana se perseguía con el alto de la hoja (revisión del 30 nov).
        static let duoArtShare: CGFloat = 0.5
        /// El ancho del panel: el de un iPhone, para el que está hecho el control.
        static let panelMin: CGFloat = 360, panelIdeal: CGFloat = 390, panelMax: CGFloat = 440
        /// El ancho del panel: en el Duo abierto, justo la mitad de la derecha (así nada del contenido queda en el pliegue);
        /// en el iPad y la Mac, el de un iPhone.
        static var panelWidth: (min: CGFloat, ideal: CGFloat, max: CGFloat) {
            WindowMetrics.duoBook ? (WindowMetrics.duoHalf, WindowMetrics.duoHalf, WindowMetrics.duoHalf) : (panelMin, panelIdeal, panelMax)
        }
        /// De qué tamaño parte lo que se despliega en el control (los sustos): crece desde arriba a su tamaño.
        static let revealScale: CGFloat = 0.96
        /// Cuánto espera la hoja del control a que su contenido deje de cambiar antes de tomar su nuevo alto (en una sola
        /// animación, en lugar de seguir cada paso).
        static let heightSettle: Double = 0.12
        /// El renglón de la voz (`VoiceRow`): el círculo del micrófono y el alto del renglón abierto. Escuchando y
        /// respondiendo miden lo mismo, así el renglón cambia de alto una vez al abrir y otra al plegarse (no brinca).
        static var voiceMic: CGFloat { tight ? DS.Size.touchTarget : voiceMicRoomy }
        static let voiceMicRoomy: CGFloat = 54
        static let voiceOpenHeight: CGFloat = 196
        /// Cuánto se queda abierta la respuesta antes de plegarse sola, y cuánto se queda después como pista («✓ …»).
        static let replyStays: Double = 6, answerHintStays: Double = 10
        /// Varias coincidencias: el ancho de cada tarjeta del carrusel (lo que sobra deja asomar las de los lados) y su póster.
        static let choiceCardShare: CGFloat = 0.84, choicePoster: CGFloat = 84
        /// La línea de tiempo con sustos: alto de la barra, de la marca leve y de la fuerte; el punto donde vas.
        static let timelineBar: CGFloat = 6, scareMark: CGFloat = 12, scareMarkMajor: CGFloat = 20, scareMarkWidth: CGFloat = 3
        static let playhead: CGFloat = 14
        /// Cuántos segundos antes de un susto vibra (si pediste el aviso) y cada cuánto se revisa.
        static let scareLead: Double = 5, scareTick: Double = 0.5
        /// Tras «mantener», cuánto se ignora el toque de soltar.
        static let holdTapWindow: TimeInterval = 0.8
        /// Cuánto se mantiene una tecla para su segunda acción (mantener «Atrás»: al inicio).
        static let holdSeconds: Double = 0.6
        /// La barra del volumen de la TV; con un video (V4-A), de 0 a 200 con el 100 a dos tercios, y el número de ancho fijo.
        static let volumeBar: CGFloat = 6, volumeTop: CGFloat = 200, volumeNormal: CGFloat = 2.0 / 3.0, volumeMarkWidth: CGFloat = 2, volumeMarkHeight: CGFloat = 16, volumeNumberWidth: CGFloat = 44, volumeDash: CGFloat = 4
        /// Alto del pad táctil y de cada tecla.
        static let padHeight: CGFloat = 170, keyHeight: CGFloat = 60
        /// En un teléfono bajito (SE) el pad y las teclas se encogen: «Atrás» y «Escribir en la TV» caben sin deslizar.
        static let padHeightShort: CGFloat = 116, keyHeightShort: CGFloat = 46, shortScreen: CGFloat = 700
        /// El alto fijo del ícono de una tecla: los nombres quedan en el mismo renglón aunque los símbolos midan distinto.
        static let keyIcon: CGFloat = 24
        static var isShortScreen: Bool { WindowMetrics.size.height < shortScreen }
        /// Cuando la hoja no da el alto (hoy, el Duo cerrado, bajito y ancho; se pregunta por el espacio): el control completo pedía ~640 pt y su hoja da ~480, y se cortaba abajo (Fer, 11 dic
        /// 2026: «que todo quepa… que los botones de arriba y abajo se compriman un poquito»). Ahí se aprieta: cada tecla lleva
        /// su nombre al lado del ícono (la fila de cinco, solo el ícono), la voz y lo que se ve en la TV se encogen, y «Escribir
        /// en la TV» sale cuando la TV tiene dónde escribir (o con «Buscar»). El pad guarda su lugar. Al abrir o cerrar el Duo
        /// una forma se vuelve la otra con una animación (`RemoteSheet`).
        static var tight: Bool { maxHeightFitted < roomyHeight }
        /// Lo que pide el control con las teclas de dos renglones; si la hoja da menos, se aprieta.
        static let roomyHeight: CGFloat = 560
        /// El pad en el Duo cerrado: lo que deja lo demás para que todo quepa sin deslizar.
        static let padHeightTight: CGFloat = 130
        /// Del asa a lo primero del control en el Duo cerrado (en las demás hojas, `sheetTop`).
        static var sheetTop: CGFloat { tight ? DS.Space.s6 : DS.Space.sheetTop }
        /// Aire entre los grupos del control: más junto en pantallas cortas (revisión 2 del 11 nov: en el SE «Escribir en la TV»
        /// quedaba cortado abajo).
        static var groupGap: CGFloat { isShortScreen ? DS.Space.s2 : DS.Space.s4 }
        static var blockGap: CGFloat { isShortScreen ? DS.Space.s2 : DS.Space.s6 }
        /// Lo que se suma al alto del contenido para pedir la hoja completa. La hoja usa también el lugar de la barrita de inicio
        /// (iOS lo suma por su cuenta), así que se le resta: abajo queda el margen del contenido más `sheetFloatFoot`, cerca del
        /// de los lados. Antes solo el Duo abierto lo hacía; en el iPhone se sumaban 24 pt más la barrita y quedaban ~68 pt
        /// muertos abajo contra 16 a los lados (Fer, 11 y 14 dic 2026: el espacio vacío abajo del control).
        static var sheetAllowance: CGFloat { -WindowMetrics.homeIndicator + (WindowMetrics.large ? 0 : sheetFloatFoot) }
        /// La hoja flotante (iPhone) tiene esquinas más redondas que la tarjeta de abajo: un poco más de aire para que no se toquen.
        static let sheetFloatFoot = DS.Space.s2
        /// Lo que la hoja corta suma bajo lo de arriba: el renglón «Estira hacia arriba…», su aire y el pie de la hoja. En la
        /// pantalla grande la hoja no se come nada y sobraba un hueco abajo (Fer, 11 dic 2026).
        static var compactFoot: CGFloat { WindowMetrics.large ? DS.Space.s6 : DS.Space.s12 }
        /// El alto de una tecla y del pad según el teléfono.
        static var keyHeightFitted: CGFloat { tight ? DS.Size.touchTarget : isShortScreen ? keyHeightShort : keyHeight }
        /// Lo que mide el pad con su fila de teclas: el lugar mínimo que guardan los botones del reproductor (y los de en
        /// vivo) para que el cambio al pad no cambie el alto de la hoja.
        static var padModeHeight: CGFloat { padHeightFitted + DS.Space.s4 + keyHeightFitted }
        /// El cambio entre los botones y el pad: lo que se va se encoge un poco y se desenfoca mientras lo otro crece.
        static let morphScale: CGFloat = 0.94, morphBlur: CGFloat = 6
        /// En un SE la hoja estirada puede llegar arriba del todo (opaca) para que quepa el control completo; en el Duo cerrado
        /// (también bajo de 700) no: ahí la cápsula de la hora baja junto a la cámara y la hoja topa como todas (29 nov 2026).
        static var maxHeightFitted: CGFloat { isShortScreen && !WindowMetrics.shortPhone ? WindowMetrics.size.height : DS.Sheet.maxHeight }
        /// Una ventana bajita pero ancha (el Duo cerrado) lleva el pad completo aunque el control se deslice un poco más: ahí es
        /// lo que más se usa (Fer, 11 dic 2026: «más espacio para mover el dedo»). La angosta (el SE) lo sigue encogiendo.
        static let padFullWidth: CGFloat = 420
        static var padHeightFitted: CGFloat {
            if tight { return padHeightTight }
            let width = WindowMetrics.column.width   // acostado tampoco: ahí no cabe
            if isShortScreen && (width < padFullWidth || width > WindowMetrics.size.height) { return padHeightShort }
            return max(padHeight, WindowMetrics.size.height * padShare)
        }
        /// Qué parte del alto de la pantalla toma el pad (en un iPhone grande crece).
        static let padShare: CGFloat = 0.2
        /// El pad con fricción (Fernando, 8 dic 2026: «muy sensible»; `SwipeStepper` en OrbitalCore): lo que se mueve el
        /// dedo antes de decidir; cuánto gana un eje para fijarse (todo el gesto); un paso = un tercio del pad en ese eje,
        /// nunca menos de `swipeStepMin` (≈ 70 vertical, ≈ 120 horizontal en un 17 Pro); los siguientes cuestan 1,3×;
        /// a lo más 4 por gesto. Toque (A): se movió menos de `tapSlop` y duró menos de `tapDuration`.
        static let swipeDeadZone: Double = 20
        static let swipeAxisDominance: Double = 1.5
        static let swipeStepShare: Double = 1.0 / 3
        static let swipeStepMin: Double = 70
        /// Y nunca más que lo que pide un 17 Pro a lo ancho: el Duo abierto o un iPad no piden cruzar media pantalla.
        static let swipeStepMax: Double = 120
        static let swipeRepeatCost: Double = 1.3
        static let swipeMaxSteps = 4
        static let tapSlop: Double = 16
        static let tapDuration: Double = 0.5
        static let swipe = SwipeStepper.Config(deadZone: swipeDeadZone, axisDominance: swipeAxisDominance,
                                               stepShare: swipeStepShare, minStep: swipeStepMin, repeatCost: swipeRepeatCost,
                                               maxSteps: swipeMaxSteps, tapSlop: tapSlop, tapDuration: tapDuration,
                                               maxStep: swipeStepMax)
        /// La luz bajo el dedo en el pad.
        static let touchGlow: CGFloat = 72
        /// Cuánto se espera a que dejes de escribir para mandar el texto a la TV.
        static let typeDebounce = UInt64(0.35 * 1e9)
        /// El panel del iPad con la tele en reposo: cuántos de «Seguir viendo» enseña arriba del control (CT2).
        static let panelContinueCount = 4
        /// La línea de arriba del control (CT-C): el punto de «al día», «sin noticias» o «se cayó».
        static let linkDot: CGFloat = 8
        /// El eco de CT-A en el pad: cuánto después de una tecla cuenta lo que quedó enfocado en la TV, y cuánto se queda a la vista.
        static let echoStays: Double = 1.6
        /// Cuánto se queda ámbar el punto de la línea tras una tecla tirada (no se amontonan).
        static let droppedFlash: Double = 1
        /// Hasta dónde crecen los controles de la línea de arriba: van a su tamaño y, más grandes, ensanchaban la hoja del Duo cerrado.
        static let controllersTypeMax: DynamicTypeSize = .xLarge
    }

    /// El mosaico de «Para ti» (equivalente a `foryou-mosaic` en la TV): columnas, cuánto crece la enfocada
    /// y las esperas de su ambiente y «cobra vida».
    enum Mosaic {
        static let columnsPortrait = DesignTokens.Mosaic.columnsPortrait, columnsLandscape = DesignTokens.Mosaic.columnsLandscape
        static let columnsCompact = DesignTokens.Mosaic.columnsCompact, compactWidth = CGFloat(DesignTokens.Mosaic.compactWidth)
        static let uniform = DesignTokens.Mosaic.uniform
        /// Ventana ancha (iPad, Mac): tantas columnas de este ancho como quepan, no pósters gigantes. De 170 a 210 (Fernando,
        /// 22 nov 2026: «en mosaico… menos hileras un poquito más anchas»).
        static let wideColumn: CGFloat = 210
        static let growRatio = CGFloat(DesignTokens.Mosaic.growRatio)
        static let driftTick = DesignTokens.Mosaic.driftTick
        static let driftPerSecond = CGFloat(DesignTokens.Mosaic.driftPerSecond)
        static let focusedRowRatio = DesignTokens.Mosaic.focusedRowRatio
        /// Cuánto hay que deslizar de lado para regresar a Explorar.
        static let swipeBack: CGFloat = 80
        /// El velo de arriba del mosaico a pantalla completa: la hora y «‹» se leen sobre cualquier póster (15 dic 2026: la hora
        /// caía encima de «CHERNOBYL»).
        static let barVeil: CGFloat = 220
    }

    /// Biblioteca › Guardado en pestañas (GD2, Fernando, 13 nov 2026: «Pestañas, como la tele»; reemplaza el tablero G2-A).
    enum Saved {
        /// Tus listas en mosaico: dos columnas en el iPhone; en ventana ancha (iPad, Mac), las que quepan de `listTileMin`.
        static let listColumns = 2
        static let listTileMin: CGFloat = 180
        /// Un mosaico de lista en la fila de Biblioteca. En el Duo abierto, dos por mitad: con 180 uno quedaba partido por el
        /// pliegue (30 nov 2026).
        static var listTileWidth: CGFloat { DS.Fold.cardWidth(perHalf: 2) ?? listTileMin }
        /// TL-A (Fernando, 23 nov 2026): en Explorar, todas tus listas a la vez en cuadrícula, con portadas en rectángulo 4:3
        /// (aprovechan el ancho sin que dos columnas llenen la pantalla).
        static let gridAspect: CGFloat = 4 / 3
        static func listColumns(forWidth width: CGFloat) -> Int {
            max(listColumns, Int((width - DS.Space.gutter * 2 + DS.Space.s2) / (listTileMin + DS.Space.s2)))
        }
        /// La portada de una lista, cuadrada (dos columnas sin que cada una ocupe media pantalla): cuatro pósters en 2 × 2, dos
        /// lado a lado o uno entero (nunca un hueco).
        static let coverPosters = 4, coverAspect: CGFloat = 1
    }

    /// El listón de la esquina (`DSCornerRibbon`): la caja que recorta la esquina, el largo de la banda, dónde cruza su
    /// centro (en cada eje, desde la esquina) y el interletrado del texto en mayúsculas; el de siempre y el compacto (los
    /// pósters de 50 pt del widget). Los dos con el mismo giro y el mismo brillo.
    enum Ribbon {
        struct Size { let corner: CGFloat, length: CGFloat, center: CGFloat }
        static let regular = Size(corner: 60, length: 104, center: 22)
        static let compact = Size(corner: 42, length: 72, center: 16)   // OI-5: «Nuevo» en 12 pt cabe en la banda
        static let angle: Double = -45, shine: Double = 0.28
    }
}

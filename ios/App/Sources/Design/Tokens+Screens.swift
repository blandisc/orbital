import SwiftUI
import OrbitalCore

/// Tokens de pantallas y piezas concretas (Inicio, Para ti, la ficha, Ajustes, el control remoto…). Los de base
/// (colores, espacios, radios, letra, movimiento, tamaños, imágenes) siguen en `Tokens.swift`.
extension DS {
    /// Lo que va a la derecha del título de una sección («Ver todo ›», «Todo ⌄», «📅 Octubre», el switch Películas · Series):
    /// todo del mismo alto que el segmentado del sistema (32 pt a la vista) y con 44 pt para tocar, como pide Apple.
    /// Las puertas de Biblioteca (Descargando, En este iPhone, Mi media…): lo angosto que puede ser cada una lado a lado (crece
    /// con tu letra). Con menos, pasan a la fila de abajo en vez de partir el nombre o bajar el texto bajo el ícono (Fer, 15 dic
    /// 2026: «no me gusta cómo se ve todo el texto abajo»).
    enum LibraryDoor {
        static let minWidth: CGFloat = 300
    }

    enum HeaderControl {
        static let height: CGFloat = 32, padding = DS.Space.s2, iconGap = DS.Space.s1
    }

    /// El calendario de estrenos (Sale hoy › el mes): cada día pintado con el color del arte de lo que sale.
    enum ReleaseDays {
        static let cell: CGFloat = 50, radius = DS.Radius.md, inset = DS.Space.s1, split: CGFloat = 1.5
        /// Cuántas series se pintan por día (dos: la casilla partida a la mitad); más, con «+N».
        static let maxColors = 2
    }

    /// «Elegir versión» (V1, lista con íconos): el lugar de la ✦ de la recomendada (las calidades quedan en columna aunque no
    /// la lleven), lo ancho de lo que se ve al mantener presionado un renglón y el punto de «cómo sabemos el idioma».
    enum Version {
        static let mark: CGFloat = 16, preview: CGFloat = 320, dot: CGFloat = 8
    }

    /// «Todas las fuentes» (`AllSourcesList`): el punto de qué tan rápido arranca (turquesa: ya está en Real-Debrid; ámbar:
    /// Real-Debrid aún no la tiene), cuántas se ven por calidad antes de «+N más» y lo atenuadas que van las ocultas.
    enum AllSourcesList {
        static let dot: CGFloat = 8
        static let ready = DS.brandMoon, mustDownload = DS.warning
        static let shownPerGroup = 3
    }

    /// Al deslizar la ficha, el arte se recoge (`BleedArt(collapses:)`, aritmética en `OrbitalModels.HeroCollapse`; AR1, 13 nov
    /// 2026): se va con el contenido, se difumina y se desvanece hacia el fondo que de verdad tiene detrás (sin velo de color
    /// encima ni parallax que lo saque de su marco); el logo y la frase se van antes (no se quedan detrás de los datos).
    enum TitleHero {
        /// El arte que respira (ficha y portada de Inicio): espera esto y se acerca a esta escala (3 %, como la TV).
        static let breatheDelay: Double = 1.5, breatheScale: CGFloat = 1.03
        /// Cuánto tarda en acercarse (16 s, parejo, como la TV) y cada cuánto da un paso (`Breathing`): 4 por segundo. El arte
        /// crece ~1.5 pt por segundo, así que cada paso mueve menos de un cuarto de punto por orilla y no se nota; con 20 por
        /// segundo cada paso despertaba a toda la app (13 % del hilo principal con Inicio quieto en la Mac, 23 nov 2026).
        static let breatheDuration: Double = 16, breatheFrame: Double = 1.0 / 4
        /// El velo de arriba de la ficha (el arte llega sólido hasta arriba): cubre el reloj y la barra.
        static let topVeil: CGFloat = 150
        /// El desenfoque máximo (y desde qué progreso) y desde cuándo se desvanece el arte.
        static let blur: Double = 10, blurFrom: Double = 0.3, fadeFrom: Double = 0.6
        /// El logo y la frase: a qué progreso ya se fueron y cuánto se encogen mientras.
        static let contentFadeEnd: Double = 0.35, contentShrink: Double = 0.06
    }

    /// «Guardar en…»: cuántos renglones de tus listas se ven sin desplazar (más, se desplazan dentro de su zona) y cuántos
    /// se apartan la primera vez (sin saber cuántas tienes).
    enum SaveSheet {
        static let visibleRows = 5, fallbackRows = 3
    }

    /// Las acciones de la ficha (Guardar, Descargar, Tráiler, Fuente): el alto del rectángulo y el grueso del anillo de avance. El anillo es el mismo en la fila de un episodio (`ring`).
    enum TitleAction {
        /// El nombre en la barra, entre ‹ y los botones de la derecha: lo que ocupa ‹ y lo que ocupa cada botón de la cápsula
        /// (el nombre ya no se mete debajo de ellos; 31 oct 2026).
        static let barTitleLeading: CGFloat = 72, barButton: CGFloat = 50, barGroupPadding = DS.Space.s6
        /// Recogido el arte, en la barra va el logo de la serie o película (31 oct 2026): su alto (el ancho lo dan ‹ y los botones).
        static let barLogo: CGFloat = 24   // el logo ya recortado (sin su margen vacío): cabe entero en la barra
        /// El aire entre el logo y los botones de la derecha (Fernando, 2 nov 2026, N1: «the office» quedaba a 3 pt de ellos).
        static let barLogoGap = DS.Space.s2
        /// I11 · con letra grande los botones de la barra crecen (y el ‹ también): el lugar del logo crece con ellos, hasta
        /// esta proporción (los íconos de la barra dejan de crecer antes que la letra). Antes un logo ancho chocaba con la cápsula.
        static let barGrowth: CGFloat = 1.35
        /// El ancho máximo de la ficha en ventanas anchas (iPad, Mac): a todo lo ancho, en horizontal el arte llenaba la
        /// pantalla y las acciones quedaban abajo, fuera de la vista. El iPhone (440 pt como mucho) no lo alcanza.
        static let readableWidth: CGFloat = 720
        /// La ficha ancha del iPad y la Mac (FE1, como la TV): lo alto del arte (parte de la pantalla), el ancho de la columna
        /// de la izquierda, el del logo y dónde empieza a oscurecer abajo.
        static let wideHeroShare: CGFloat = 0.82, wideVeilFrom = 0.55, wideVeilSolid = 0.9
        /// En la Mac la columna y el logo crecen como la letra: con 520 los cuatro botones grandes de la Mac iban apretados
        /// y el logo se veía chico sobre un arte de toda la ventana (16 nov 2026).
        static var wideColumn: CGFloat { Mac.sized(520) }
        static var wideLogoWidth: CGFloat { Mac.sized(440) }
        /// Lo que se lee bajo el arte de la ficha ancha (créditos, reseñas): a un ancho de lectura, no de orilla a orilla.
        static var wideReading: CGFloat { Mac.sized(readableWidth) }
        /// El margen de los lados de la ficha ancha, el de la TV (64 px allá; aquí 40 pt).
        static let wideSide = DS.Space.s12
        /// La ficha a la derecha en la Mac (FI-B): cerca de 40 % de la ventana, nunca más angosta que un iPhone grande ni tan
        /// ancha que la ficha de una columna se estire.
        static var sidePanelWidth: CGFloat { min(max(WindowMetrics.size.width * sidePanelShare, sidePanelMin), sidePanelMax) }   // ds-exception: la ficha flota sobre la ventana entera
        static let sidePanelShare: CGFloat = 0.4, sidePanelMin: CGFloat = 460, sidePanelMax: CGFloat = 680
        /// El margen de los lados dentro de esa ficha a la derecha: el de un teléfono grande, no el de la ventana entera. Con el
        /// de la ventana (5 %, ~78 pt) la columna de 460 se quedaba con un tercio vacío y el contenido apretado al centro
        /// (Fernando, 26 nov 2026: «más ancho el contenido; no la columna, pero sí el contenido dentro de ella»).
        static let sidePanelSide = DS.Space.s6
        /// El desvanecido bajo la barra de arriba (además de la barra) y a qué parte del arte ya está completo. Largo (AR1, 13
        /// nov 2026; antes 36): lo que sube se va despacio, sin franja con orilla ni texto cortado a la mitad (el SE).
        static let topFade: CGFloat = 96, fadeAt: CGFloat = 0.85
        /// El nombre en la barra: empieza a salir a esta parte del arte y termina de salir en este tramo.
        static let titleFrom: CGFloat = 0.7, titleSpan: CGFloat = 0.25
        /// Cuánto se oscurece el color del arte en el modo claro (para que se lea sobre el papel).
        static let lightDeepen: Double = 0.45
        /// La letra del color del arte sobre el papel («más» de la sinopsis): más honda, para pasar el AA (4.5:1) aun con un arte
        /// blanco o amarillo puro (con 0.45 quedaba entre 3.2 y 4.4; con 0.6, de 4.95 a 6.9). I13, revisión del 10 nov.
        static let lightTextDeepen: Double = 0.6
        static let ring: CGFloat = 3, ringSmall: CGFloat = 26, ringSmallLine: CGFloat = 2.5
        /// Cuántos renglones de sinopsis antes de «más».
        static let synopsisLines = 3
        /// El alto del arte de la ficha (proporción ancho / alto) y el ancho máximo del logo centrado. 1.1: un poco más
        /// ancho que alto (Fernando, 31 oct 2026, opción B): «Ver», sus botones y la sinopsis se ven sin deslizar.
        static let heroAspect: CGFloat = 1.1, logoWidth: CGFloat = 0.66
        /// En un teléfono bajito (SE) el arte es más ancho que alto: «Ver» y sus botones quedan a la vista sin deslizar.
        static let heroAspectShort: CGFloat = 1.3, shortScreen: CGFloat = 700
        /// Lo más ancho (bajito) que se vuelve el arte para que las acciones queden sobre la barra de pestañas.
        static let heroAspectMax: CGFloat = 1.6
        /// En el iPhone ancho y bajo (el Duo cerrado) el arte cede más, como la portada de Inicio: si no, las acciones de una
        /// serie que vas viendo quedaban debajo de las pestañas (27 nov 2026).
        static let heroAspectMaxShortPhone: CGFloat = 2.8
        /// Con letra de accesibilidad el arte cede más (las acciones ocupan dos renglones).
        static let heroAspectMaxLarge: CGFloat = 3
        /// «Ver» / «Continuar»: el botón sólido de la ficha (con la calidad en un segundo renglón) y su barrita de avance.
        static let primaryHeight: CGFloat = 60
        /// R1 (12 nov 2026): lo menos que mide la barra de avance en su línea con «quedan…» y ↺; si no le queda esto (letra de
        /// accesibilidad), «quedan…» baja de renglón.
        static let resumeBarMin: CGFloat = 72
    }

    /// La entrada de la app (`LaunchSplash`): los mismos tiempos que la TV y la computadora (~1.4 s).
    enum Splash {
        static let wordSize: CGFloat = 52
        /// Pulida el 11 dic 2026 (Fer: «pule muchísimo más la animación de entrada»): planeta, anillo y letras en una sola entrada,
        /// la luna con su rebote, un respiro y el vuelo sin rebote; el fondo se abre cuando el logotipo ya va llegando.
        /// EN-A (Fer, 14 dic 2026: «quiero que me ayudes a pulir la animación de entrada»): los mismos pasos, pero amarrados.
        /// Los tiempos cuentan desde que el reloj arranca, no desde que abre la app: antes Inicio se armaba a la par y se comía
        /// la primera mitad (el logotipo salía ya volando, con las letras a medias).
        /// `start`, `moonAt` y `leaveAt`: cuándo entra el planeta con su anillo y sus letras, cuándo cae la luna y cuándo vuela.
        static let start = 0.05, ring = 0.45, moonAt = 0.25, leaveAt = 0.85, leaveSeconds = 0.8
        static let letterStagger = 0.035, letterRise: CGFloat = 0.22
        static let letterDelay = 0.04, letterSeconds = 0.45
        static let letter = Animation.spring(duration: letterSeconds, bounce: 0.12).delay(letterDelay)
        static let markFrom: CGFloat = 0.82
        static let markIn = Animation.spring(duration: 0.5, bounce: 0.18)
        /// La luna se asienta antes del vuelo (antes rebotaba 0.45 y seguía rebotando al despegar).
        static let moonSeconds = 0.5
        static let moonSpring = Spring(duration: moonSeconds, bounce: 0.3), moon = Animation.spring(moonSpring)   // EN-A; también asienta la luna de `RefreshOrbit`
        static let leave = Animation.spring(duration: 0.6, bounce: 0)
        /// El fondo se abre (y el logotipo que vuela cede su lugar al de Inicio) un poco después de arrancar el vuelo.
        static let reveal = Animation.easeInOut(duration: 0.4).delay(0.2)
        /// Al llegar, el de Inicio ya está debajo, en el mismo lugar, y el que voló se desvanece encima (antes, un cambio seco).
        static let handoff = 0.12
        /// `leaveSeconds`: lo que dura el vuelo hasta el cruce; con 0.62 el resorte aún iba ~6 pt antes de llegar y el cruce brincaba.
        /// Las dos compuertas: el reloj espera a que Inicio esté armado (su logotipo dijo dónde está y llegó lo suyo) y la app
        /// desocupada, y el vuelo, otra vez a Inicio con lo suyo; cada una con su tope, para que una red lenta no deje la marca.
        static let waitMax = 1.2, contentWait = 0.6
        /// Cada cuánto se revisa una compuerta (un cuadro), y cuándo la app está desocupada: tantos cuadros seguidos que llegan
        /// a tiempo (en menos de `onTime` segundos).
        static let poll: Duration = .milliseconds(16)
        static let onTime = 0.034, quietFrames = 3
        /// Con «Reducir movimiento»: quieto desde el primer cuadro, un momento y un fundido a Inicio ya cargado.
        static let still = 0.5, fade = 0.3
    }

    /// La animación de carga del reproductor (`DSLoader`): una órbita delgada con una luna turquesa que la recorre dejando estela.
    /// Del tamaño del botón grande, para ocupar su lugar.
    enum Loader {
        static let size: CGFloat = 56
        static let ringWidth: CGFloat = 1.5, trailWidth: CGFloat = 3, moon: CGFloat = 7
        /// Cuánto tarda una vuelta, qué parte de la órbita ocupa la estela y qué tan visible es su punta.
        static let seconds = 1.4
        static let trail: CGFloat = 0.35, trailOpacity = 0.9
        /// Con «Reducir movimiento» la luna no gira: se queda a esta parte de la vuelta y late entre `pulseMin` y 1.
        static let restTurn = 0.75, pulseMin = 0.55
        /// Dentro del botón grande: qué tan adentro de su orilla corre la luna.
        static let buttonInset = DS.Space.s1
    }

    /// El corazón de la ficha (tus favoritos de Trakt; el mosaico «Favorito» de un juego): lleno en frambuesa (el color de las listas con
    /// puesto, que se lee en claro y en oscuro) y vacío con el color de los demás botones de la barra.
    enum Favorites {
        static let filled = ListTint.chart
        static let symbol = "heart", symbolFilled = "heart.fill"
    }

    /// El mazo de «¿Qué vemos hoy?» (`MatchCard`, `MatchDeck`): el ícono que asoma al arrastrar (desde qué parte
    /// del arrastre y qué tan rápido aparece), cómo se ven las de atrás, el giro, cuánto hay que arrastrar para que vuele y el
    /// alto de un ánimo.
    enum Match {
        /// Cuántas cartas de las que siguen se piden de antemano.
        static let prefetch = 6
        static let hintFrom = 0.15, hintRamp = 3.0
        /// Las de atrás: cuánto más chicas (desde su orilla de abajo) y cuánto asoma cada una por abajo; el giro al arrastrar.
        static let behindShrink: CGFloat = 0.05, behindPeek = DS.Space.s2, tiltDivisor = 22.0
        static let threshold: CGFloat = 0.32, flyOut: Duration = .seconds(DesignTokens.Motion.base)
        /// La carta mide lo que el póster y cede el alto que haga falta a sus datos y a los botones; en el iPad y la Mac no
        /// pasa de este ancho.
        static let cardMax: CGFloat = 440
        /// Si la carta queda más angosta que esto, sus datos van de orilla a orilla del mazo y no a la orilla de la carta.
        static let infoMinWidth: CGFloat = 220
        /// Debajo de la carta: cuántos géneros dice su línea y el logo de Trakt; el sello («Guardar», «Paso»): su giro y su orilla.
        static let genres = 3, ratingLogo: CGFloat = 16
        static let stampTilt: Double = 12, stampLine: CGFloat = 3
        /// Los cuatro botones con su nombre debajo.
        static let actionLabelGap = DS.Space.s2
        /// Cada dirección con su color, como Tinder (Fernando, 1 nov 2026): Paso en rojo, Guardar en verde y «Para hoy» (arriba)
        /// en el azul de Orbital. La carta se tiñe de ese color al arrastrarla, hasta `tintMax`.
        static let pass = DS.danger, keep = DS.success, tonight = DS.orbitalBlue
        static let tintMax = 0.45
    }

    /// Lo que ves y el Wrapped (`WatchingView`, `WatchingBars`, `WatchingDayGrid`, `WatchingGenres`, `WrappedView`): la portada
    /// de la pantalla, las barras, el cuadrito del mapa, los géneros y las historias (cuánto dura cada una, el alto de sus
    /// barritas de avance y el póster grande).
    enum Watching {
        /// De qué escala parte el detalle de un día del mapa al asomarse.
        static let dayFrom: CGFloat = 0.97
        /// Al llegar los números: cada barra crece un poco después de la anterior (s).
        static let barStagger: Double = 0.03
        /// La portada (el arte de lo que más viste): dónde empieza su velo y su alto; cuántos van en «Lo que más viste».
        static let veilFrom = 0.2, heroHeight: CGFloat = 300, topCount = 10
        /// En el iPad y la Mac la portada va en esta proporción (ancho / alto): el arte llena sin bordes (`ArtFit`).
        static let heroAspectWide: CGFloat = 2.3
        /// En ventana ancha el arte toma a lo más el 40 % del alto (revisión 2 del 11 nov: en el iPad acostado era ~60 % y
        /// tus horas quedaban chiquitas abajo).
        static let heroMaxShare: CGFloat = 0.4
        static let barsHeight: CGFloat = 120, barMin: CGFloat = 3
        /// La racha que se dice en la portada (desde 3 días) y el piso del azul del calendario (`DS.orbitalBlue`).
        static let streakShown = 3, dayFloor = 0.35
        /// El mapa de calor (`WatchingZoomMap`, en un `DSWeekStrip`): al menos 53 semanas.
        static let yearWeeks = 53
        /// «Tus géneros» (13 nov 2026): barras de mayor a menor, cuántos géneros se ven (el resto va junto en «Otros») y el
        /// grueso de cada barra y lo más ancho que crecen en el iPad y la Mac (el nombre y su valor no se alejan).
        static let genresShown = 5, genreBar: CGFloat = 8, genresWidth: CGFloat = 560
        /// Un color por género, en orden de mayor a menor (Fernando, 14 nov 2026: «dale un color distinto a cada uno»): los de
        /// las listas, de brillo parecido para que ninguno grite; «Otros» va en gris.
        static let genreColors = [DS.ListTint.series, DS.ListTint.trend, DS.ListTint.calendar, DS.ListTint.watching, DS.ListTint.spark]
        /// El carrusel de «Cómo calificas»: el ancho de cada póster.
        static let starPoster: CGFloat = 92
        static let story: Duration = .milliseconds(6500), storyBar: CGFloat = 3, storyPoster: CGFloat = 180, storyNumber: CGFloat = 96
        static let holdToPause = 0.2, barTrack = 0.3, backdropOpacity = 0.45
        /// La parte izquierda de la pantalla que regresa a la historia anterior (el resto avanza), como en Instagram.
        static let backZone: CGFloat = 0.3
    }

    /// Un mapa de semanas (`DSWeekStrip`): la casilla que se busca en el iPhone, la más chica con la que se ve el año entero
    /// sin deslizar (iPad, Mac) y la más grande; la separación, la columna de las letras de los días y el cuadrito de la
    /// leyenda.
    enum WeekStrip {
        static let cell: CGFloat = 18, minCell: CGFloat = 12, maxCell: CGFloat = 24, gap = DS.Space.s1
        static let dayColumn: CGFloat = 14, swatch: CGFloat = 12

        /// Cuánto mide cada casilla para que quepan semanas enteras en `available`: todas si caben con al menos `minCell`; si
        /// no, las que quepan de unos `cell`, estiradas para llenar el ancho sin dejar una a medias.
        static func fit(available: CGFloat, weeks: Int) -> (cell: CGFloat, width: CGFloat, scrolls: Bool) {
            let room = max(available, cell), count = CGFloat(max(weeks, 1))
            let all = ((room - (count - 1) * gap) / count).rounded(.down)
            if all >= minCell { let c = min(all, maxCell); return (c, count * c + (count - 1) * gap, false) }
            let shown = max(1, ((room + gap) / (cell + gap)).rounded(.down))
            let c = ((room - (shown - 1) * gap) / shown).rounded(.down)
            return (c, shown * c + (shown - 1) * gap, true)
        }
    }

    /// Colecciones, la repisa (`ShelfEmblem`, `ShelfLedge`, `ShelfPoster`, `CollectionsShowcase`): el alto de una estatuilla (en
    /// la repisa, en la tarjeta de Para ti y en el encabezado), las proporciones del disco y la placa de las listas, la luz de
    /// la vitrina, la línea de la repisa, lo apagado de un póster que te falta y la línea de las de 5 estrellas.
    enum Repisa {
        /// La vitrina de Para ti (`CollectionsShowcase`): el alto del objeto, el ancho de cada uno y su barra de avance.
        /// En ventana ancha (iPad, Mac) crecen: a 60 pt se veían diminutos junto a las tarjetas de Premios (Fernando, 22 nov 2026).
        static var showcaseEmblem: CGFloat { WindowMetrics.roomy ? (showcaseWidth * showcaseShape).rounded() : 60 }
        static var showcaseWidth: CGFloat { WindowMetrics.roomy ? (DS.PlatformFan.width * showcaseShare).rounded() : 84 }
        /// En ventana ancha, cada objeto mide una parte de la tarjeta de Premios de al lado (con 156 pt fijos seguía viéndose a la
        /// mitad en la Mac) y su alto guarda la forma de la vitrina del iPhone.
        static let showcaseShare: CGFloat = 0.64, showcaseShape: CGFloat = 0.78
        static let showcaseBar: CGFloat = 4
        static let emblem: CGFloat = 84, header: CGFloat = 64, columns = 5, listEmblem: CGFloat = 64
        /// Cuántas colecciones por repisa en la portada de Colecciones: en el iPhone y en el iPad y la Mac.
        static let shelf = 3, shelfWide = 6
        /// Lo que necesita cada colección de la repisa para que su nombre de una línea no se corte.
        static let shelfSlot: CGFloat = 120
        static let discRatio: CGFloat = 0.92, plaqueWidth: CGFloat = 0.62, plaqueHeight: CGFloat = 0.8
        /// Los objetos dibujados (Criterion, IMDb, el periódico del NYT): el estuche y su disco, el sello y el número de la placa,
        /// su marco, el brillo y el periódico (ancho, alto, renglones, el doblez y su inclinación).
        static let caseSize: CGFloat = 0.72, caseWidth: CGFloat = 0.78, caseLetter: CGFloat = 0.5, discOut: CGFloat = 0.42, discHole: CGFloat = 0.4
        /// El negro de un objeto (el estuche, la placa): un poco más claro arriba, como con luz de vitrina.
        static let objectFill = LinearGradient(colors: [DS.surfaceRaised, DS.backdropDeep], startPoint: .top, endPoint: .bottom)
        static let seal: CGFloat = 0.2, plaqueNumber: CGFloat = 0.3, frame: CGFloat = 2, sheen = 0.35
        static let lamp = DS.paper.opacity(0.07)   // ds-exception: la luz de la vitrina, apenas visible
        static let lampWidth: CGFloat = 1.6, lampHeight: CGFloat = 1.0
        static let line = DS.overlay(0.22)   // ds-exception: la repisa, una línea fina que se lee en los dos modos
        static let lineFade = 0.12
        static let unseenDim: Double = -0.35, favoriteLine: CGFloat = 3
        static let momentPoster: CGFloat = 150, nextPoster: CGFloat = 40, quickHeight: CGFloat = 310
        /// El momento de ponerla en la repisa: el velo del fondo y cuánto se queda antes de irse solo.
        static let momentVeil = 0.72, momentHold: Duration = .seconds(2.4)
        /// El ritual de «Ya la vi» (`ShelfMoment`): el fondo desenfocado, de dónde baja el póster y su escala al bajar, el
        /// destello (su brillo, ancho e inclinación), la estatuilla (tamaño, de qué escala parte, su brillo), la barra, y los
        /// tiempos (cada paso, lo que tarda en revelarse y el resorte de la caída).
        static let momentBlur: CGFloat = 30, momentBackdrop = 0.55, momentDrop: CGFloat = 60, momentLift: CGFloat = 1.06
        static let momentShine = 0.55, momentShineWidth: CGFloat = 0.45, momentShineTilt: Double = 18
        static let momentEmblem: CGFloat = 56, momentEmblemStart: CGFloat = 0.9, momentGlow = 0.6, momentBar: CGFloat = 120
        static let momentBeat: Duration = .milliseconds(200)   // más cortos (Fernando, 31 oct 2026): de ~1,4 s a ~0,8 s hasta «Completaste»
    }


    /// La tarjeta de «Decide por mí» sobre el arte (`Companion`): dónde empieza el velo para que el texto se lea. Lo demás del
    /// carrusel 3D (`Deck`) se borró con él (auditoría del 31 oct 2026, D22).
    enum Deck { static let veilStart: CGFloat = 0.38 }

    /// La ficha rica (como Infuse): caras del reparto, insignias de calidad, calificaciones, tráiler y logos.
    /// Las listas con el rótulo de cada sección como renglón (`listHeadRow`): del rótulo a su tarjeta (Fernando, 2 nov 2026, I2).
    /// `headPad` más los 8 entre renglones y el aire del rótulo dan unos 20 pt (medido en el simulador).
    /// `cornerClear`: aire arriba del rótulo, que la esquina redondeada de su celda no le coma el ícono (4 nov 2026, la 1774).
    enum ListSection { static let headPad = DS.Space.s2, cornerClear = DS.Space.s2 }

    /// El episodio que vas viendo en una lista de episodios (Fernando, 2 nov 2026, O1): la barra de avance más gruesa (el doble
    /// de la de siempre) y el ▶ en vidrio sobre su imagen.
    enum EpisodeRow {
        static let play: CGFloat = 28
        /// La tarjeta de un episodio en la fila del iPad y la Mac (como la TV). En el iPhone Duo abierto, una por mitad, con el
        /// pliegue entre una y otra (`gap`): ninguna lo cruza (30 nov 2026).
        static var cardWidth: CGFloat { DS.Fold.splits ? DS.Fold.cardHalf : 280 }
        static var gap: CGFloat { DS.Fold.splits ? DS.Fold.seam : DS.Space.s4 }
    }

    enum Rich {
        /// En ventana grande (Mac, iPad ancho) el reparto y los videos llenan el ancho: unas nueve caras y tres videos y medio
        /// a la vista (Fernando, 22 nov 2026: «el reparto y equipo debería ser más grande, debería ocupar todo, igual tráileres
        /// y extras»). Con los del iPhone quedaban chiquitos y amontonados a la izquierda.
        static var face: CGFloat { WindowMetrics.roomy ? 120 : 72 }
        static var faceColumn: CGFloat { WindowMetrics.roomy ? 140 : 84 }
        static let badgeStroke = DS.Stroke.regular, badgeRadius = DS.Radius.tag
        static var clipWidth: CGFloat { WindowMetrics.roomy ? 380 : 240 }
        static var trailerPlay: CGFloat { WindowMetrics.roomy ? 60 : 44 }
        static let logo: CGFloat = 36
        static let personPhoto: CGFloat = 120, bioLines = 5
    }

    /// La dirección «Editorial» (A + una portada): espacio entre secciones, la portada y la pieza panorámica.
    enum Editorial {
        /// La tarjeta de un pendiente de tu watchlist (dos renglones que se deslizan juntos).
        /// En la Mac crecen como la letra (la revisión del 22 nov: tarjetas de iPhone apretadas, con el título cortado).
        static var watchlistWidth: CGFloat { Mac.sized(300) }
        static var watchlistPoster: CGFloat { Mac.sized(64) }
        static let watchlistRow: CGFloat = 112, watchlistInRow = 20
        static let coverHeight: CGFloat = 200, veilStart: CGFloat = 0.35
        static var wideWidth: CGFloat { DS.Poster.stillWidth }   // TM-A: paisaje, como el resto

        /// Hasta dónde crece el logo en la portada y en la pieza panorámica.
        static let coverLogo = CGSize(width: 200, height: 60), wideLogo = CGSize(width: 130, height: 34)
    }

    /// Los colores de marca de las calificaciones (IMDb, TMDB, Trakt) para sus logotipos en la ficha.
    /// Las marcas de las calificaciones: los logos oficiales viven como vectores en `Assets.xcassets/Ratings` (IMDb, TMDB,
    /// Trakt), con sus colores de marca (ds-exception: logos de terceros, no se tiñen). Aquí, el rojo de Trakt que usan las
    /// colecciones y el alto común de los tres logos.
    /// Letterboxd: sus tres puntos y el verde de sus estrellas (lo que viene de ahí se nota de dónde viene).
    enum Letterboxd {
        static let ember = Color(red: 1, green: 0.5, blue: 0), leaf = Color(red: 0, green: 0.88, blue: 0.33), sky = Color(red: 0.25, green: 0.74, blue: 0.96)
        /// El borde de la tarjeta de tu reseña en la ficha.
        static let edge: CGFloat = 3
        /// El punto de cada color del logo.
        static let dot: CGFloat = 6
        /// Cuántas reseñas enseña «Lo que ves» (las demás, en Letterboxd) y cuántas de otros la ficha.
        static let shown = 20, publicShown = 3
        /// El póster de una reseña.
        static let poster: CGFloat = 58
    }


    /// «Lo que puedes decir»: el globo con la frase para empezar toma un poco del color de su lugar.
    enum VoiceGuide { static let starterFill = 0.18 }

    /// «Tu año»: el mapa de calor (una columna por semana) y sus colores.
    enum YearMap {
        static let radius: CGFloat = 2   // ds-exception: la esquina de una casilla de un mapa de 365 días
        /// El aro del día elegido y el póster de lo que viste ese día.
        static let ring: CGFloat = 1.5, dayPoster: CGFloat = 40
        /// Los colores de la app (Fernando, 30 oct 2026: el morado y el azul no estaban en ningún otro lado): series en turquesa,
        /// películas en ámbar y las dos en el color del texto.
        static let movies = DS.warning, series = DS.eyebrow, both = DS.text
    }

    /// La barra de espacio de Descargas.
    enum Storage {
        static let height: CGFloat = 14, gap: CGFloat = 2, minSegment: CGFloat = 3, dot: CGFloat = 8   // ds-exception: la rendija entre tramos de la barra de espacio
        /// Por debajo de esta parte libre, el dato se pone en ámbar.
        static let lowFraction = 0.1
    }

    /// Ajustes: los renglones con su ícono de color.
    /// La muestra viva de Ajustes › Idiomas (`LanguagePreview`): el ancho del póster de mentira, su alto (en veces el ancho)
    /// y cuánto espera cada palabra de la barra de juguete tras la anterior.
    enum LanguagePreview {
        static let posterWidth: CGFloat = 64, posterTall: CGFloat = 1.5, step: Double = 0.06
    }

    /// La marca de un idioma (`LanguageMark`): su lado grande (los mosaicos), el relleno y el filo de su color.
    enum LanguageMarkLook {
        static let large: CGFloat = 44, wash = 0.18, ring = 0.45
    }

    enum SettingsLook {
        static let rowIcon: CGFloat = 28, seasonColumns = 6
        /// El alto del ícono de un renglón: todos caben en la misma caja de `rowIcon` × `rowGlyph` (un control o una pieza de
        /// rompecabezas, más anchos, ya no se salen ni se ven más grandes; Fernando, 3 dic 2026, «Juegos» en Ajustes).
        static let rowGlyph: CGFloat = 22
        /// Lo que ocupa la flecha de un renglón que lleva a otra página.
        static let chevronSlot: CGFloat = 20
        static let profileAvatar: CGFloat = 60, editBadge: CGFloat = 22
    }

    /// El color de cada plataforma (su tarjeta en abanico, el brillo de su logo y de los números de sus rankings).
    /// El encabezado de una página de colección (`DSPageHeader`, PP-A): el alto de la foto en la vitrina de una consola y cuánto
    /// color de la consola lleva arriba antes de desvanecerse (unos 260 pt en total con su texto, PC-A).
    enum PageHeader {
        static let showcaseEmblem: CGFloat = 120
        static let showcaseTint = 0.55
        /// «▶ Seguir con…» de la vitrina: el turquesa de Orbital (PC-A), el mismo que se lee sobre el papel en modo claro.
        static let actionInk = DS.live
    }

    enum PlatformTint {
        static func color(_ brand: String) -> Color { Palette.color(hex: DesignTokens.Platform.color(brand)) ?? .clear }   // design/tokens.json › platforms
    }

    /// «Tus plataformas»: la tarjeta con su top 3 en abanico y su página de rankings.
    /// Colecciones (Para ti › Listas): el alto de la estatuilla al frente, su halo y el color de cada premio.
    /// «¿Qué vemos?»: el alto de la hoja corta (la propuesta rápida), la parte de la pantalla de la estirada, el alto de la
    /// propuesta y los mínimos de calificación que se ofrecen.
    enum Decide {
        /// El alto de la hoja corta antes de medirse.
        static let quickHeight: CGFloat = 470
        /// La frase de por qué verla: al menos estos caracteres antes de cortar en el primer punto.
        static let pitchMin = 40
        /// Los carteles apilados de una lista en «De qué listas».
        static let listPoster: CGFloat = 44
        /// Los mosaicos de «Afinar»: alto de un género y de una época, y a qué tamaño se baja su arte.
        static let genreTile: CGFloat = 60, eraTile: CGFloat = 80
        /// Elegir un mosaico o uno de los tres carteles: crece un poco (el mosaico, además, acerca su imagen, anillo con brillo y
        /// los demás pierden color; el cartel, solo crece desde abajo con su sombra).
        static let chosenScale = DS.Lift.sm, artZoom: CGFloat = 1.08, glowOpacity: Double = 0.55
        static let dimSaturation: Double = 0.4, eraTracking: CGFloat = -0.5
    }

    /// Modo acompañante: la tarjeta del juego, las del carrusel, la batería baja (%), las líneas de la nota y los tiempos
    /// del temporizador (minutos).
    enum Companion {
        static let dot: CGFloat = 8, cardHeight: CGFloat = 300, panelHeight: CGFloat = 250
        static let lowBattery = 20, noteLines = 5
        /// Lo que se asoma la tarjeta siguiente del carrusel (una orilla, sin texto a medias): así se lee que se desliza.
        static let peek: CGFloat = 40
        static let timerSteps = [15, 30, 60, 90]
        /// Cuánto antes del cierre automático se avisa (segundos).
        static let closeWarning: TimeInterval = 600
    }

    enum Collections {
        /// Pósters en abanico de cada tarjeta de Estudios, Temporadas y Géneros.
        static let coversPerCard = 3
        /// El emblema del encabezado de una entrada de lista (`ListEntry`, OE-A; antes las tiras de Descubre, DS-A).
        static let stripEmblem: CGFloat = 32
        /// «Por lo que viste» en Inicio (`BecauseCard(artBackdrop:)`): cuánto se desenfoca el póster de fondo y cuánto se ve.
        static let becauseBlur: CGFloat = 30, becauseArtOpacity: Double = 0.9, becauseArtScale: CGFloat = 1.3
        static var emblem: CGFloat { 70 * PlatformFan.scale }   // crece con la tarjeta en la Mac
        static let glow: CGFloat = 16
        /// El sello de dónde viene una lista (Trakt, tus complementos, Rotten Tomatoes, tu Orbital).
        static let addon = Color(red: 0.13, green: 0.47, blue: 0.44), critics = Color(red: 0.78, green: 0.16, blue: 0.07), orbital = Color(red: 0.24, green: 0.48, blue: 0.85)
        static let badgeRadius = DS.Radius.tag
        /// Un renglón de lista (`ListRow`, «Tuyo»): el ancho de sus pósters.
        static let stackPoster: CGFloat = 40
        /// «Porque viste»: el póster de lo que viste y los relacionados.
        static let relatedPoster: CGFloat = 92
        /// Desde este ancho de columna, el mazo y las relacionadas lado a lado (`BecauseCard`), con el mazo en este ancho.
        static let becauseSideFrom: CGFloat = 1300, becauseHeaderWidth: CGFloat = 440
        /// «Porque viste»: cuántos pósters vacíos ocupan el lugar de las relacionadas mientras llegan.
        static let relatedPlaceholders = 4
        /// «Porque viste» en mini pósters: el tamaño de cada uno, el elegido (crece) y qué tan apagados los demás.
        /// «Porque viste» en mazo: la carta de arriba, cuánto se corre y gira cada una de abajo, y cuánto hay que arrastrar.
        static let deckPoster: CGFloat = 112, deckShift: CGFloat = 7, deckTurn: Double = 3, deckShrink: CGFloat = 0.05, deckThrow: CGFloat = 40, deckDepth = 3
        /// Aventar la carta: sale volando de lado en 0.22 s y las de abajo suben con un resorte ágil.
        static let deckFly = DesignTokens.Motion.base, deckFlyDistance: CGFloat = 340
        /// El alto del mazo (la carta y lo que se asoman las de abajo): la columna del nombre mide eso, sea corto o largo.
        static let deckHeight: CGFloat = deckPoster / DesignTokens.Aspect.poster + deckShift * CGFloat(deckDepth - 1)
        /// Lo más que se achica un nombre largo para caber en sus dos renglones.
        static let becauseTitleScale: CGFloat = 0.6
        /// «Por año»: la tarjeta (cuatro pósters) y su número.
        /// En ventana ancha, del ancho de una tarjeta de Premios (Fernando, 22 nov 2026: «años se ve muy chiquito»).
        static var yearWidth: CGFloat { WindowMetrics.roomy ? DS.PlatformFan.width : 150 }   // como Géneros y Premios
        static var yearHeight: CGFloat { yearWidth }
        /// La línea (desde arriba de lo visible, bajo la barra) que decide qué grupo marca el índice.
        static let spyLine: CGFloat = 70

        static let gold = Color(red: 0.83, green: 0.65, blue: 0.25)
        /// El carrusel centrado: cuánto se encogen y apagan las de los lados, y el peso de su color bajo cada tarjeta.
        static let sideShrink: CGFloat = 0.1, sideFade: Double = 0.18
        static let weightTint: Double = 0.35
        /// La línea de tiempo de «Próximas temporadas»: el punto, el grueso y lo tenue de la línea, y desde cuántos días se
        /// dice en meses.
        static let timelineDot: CGFloat = 8, timelineStroke: CGFloat = 2, timelineLine = 0.5, timelineMonths = 45
        /// El halo de los estudios (neutro: cada estudio es de muchos colores).
        static let studio = Color(red: 0.55, green: 0.56, blue: 0.62)
        /// El logo del estudio en su cápsula.
        static let studioLogoWidth: CGFloat = 96, studioLogoHeight: CGFloat = 26
        /// El halo de cada temporada de «Temporadas»: Halloween naranja, Día de Muertos rosa mexicano, Navidad verde, San Valentín
        /// guinda y Verano ámbar.
        static let halloween = Color(red: 0.95, green: 0.47, blue: 0.12), muertos = Color(red: 0.89, green: 0.0, blue: 0.49)
        static let navidad = Color(red: 0.13, green: 0.58, blue: 0.32), sanValentin = Color(red: 0.62, green: 0.11, blue: 0.25)
        static let verano = Color(red: 0.96, green: 0.71, blue: 0.16)
        static func season(_ slug: String) -> Color {
            switch slug { case "halloween": halloween; case "muertos": muertos; case "navidad": navidad; case "sanvalentin": sanValentin; case "verano": verano; default: studio }
        }
        /// El ícono de una temporada o un género al pie de su tarjeta (con su nombre debajo).
        static let iconEmblem: CGFloat = 40   // antes 22: al pie de la tarjeta se perdía (al abrirla, `DS.ListInside.emblem`)
        /// El resplandor detrás del ícono de una temporada o género (cuánto tapa y de qué tamaño).
        static let iconBackdrop = 0.85, iconBackdropScale: CGFloat = 1.3
        /// El halo de un premio: siempre dorado (Fernando, 2 nov 2026; antes el Emmy en plata y BAFTA y Ariel en bronce).
        static func tint(_ award: String) -> Color { gold }
        /// El halo de cada género, su color (Fernando, 2 nov 2026: «en géneros, asignan un color dependiendo del género»; antes
        /// todos en el neutro de los estudios). Uno por género, de lo que evoca: Acción rojo, Terror sangre, Romance rosa…
        static let genreHex: [String: (Double, Double, Double)] = [
            "accion": (0.93, 0.33, 0.22), "aventura": (0.30, 0.68, 0.36), "animacion": (0.98, 0.60, 0.18), "comedia": (0.98, 0.80, 0.20),
            "crimen": (0.36, 0.45, 0.62), "documental": (0.78, 0.66, 0.45), "drama": (0.55, 0.36, 0.75), "familia": (0.55, 0.80, 0.38),
            "fantasia": (0.62, 0.42, 0.95), "terror": (0.70, 0.10, 0.14), "misterio": (0.35, 0.32, 0.75), "romance": (0.93, 0.40, 0.62),
            "ciencia-ficcion": (0.20, 0.72, 0.86), "suspenso": (0.18, 0.52, 0.55), "historia": (0.62, 0.44, 0.28), "belica": (0.50, 0.55, 0.28),
            "western": (0.78, 0.42, 0.20), "musical": (0.85, 0.30, 0.80), "biografia": (0.55, 0.62, 0.78), "deportes": (0.20, 0.55, 0.95),
        ]
        static func genre(_ slug: String) -> Color {
            genreHex[slug].map { Color(red: $0.0, green: $0.1, blue: $0.2) } ?? studio
        }
        /// Los íconos de Temporadas y Géneros que hay en `Assets.xcassets/Collections` (los que puede llevar una lista de «Esta semana»).
        static let artSlugs = ["accion", "animacion", "aventura", "ciencia-ficcion", "comedia", "crimen", "documental", "drama", "familia",
                               "fantasia", "halloween", "misterio", "muertos", "navidad", "romance", "sanvalentin", "suspenso", "terror", "verano"]
        /// El ícono de una lista de «Esta semana» (Fernando, 23 nov 2026: «ponle un color… se ven todos grises»): el que dice la
        /// tabla o, sin él, uno fijo según su id (siempre el mismo para la misma lista).
        static func art(_ slug: String?, id: String) -> String {
            if let slug, artSlugs.contains(slug) { return slug }
            return artSlugs[id.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) & 0xFFFF } % artSlugs.count]
        }
        /// Su color: el de su temporada o su género.
        static func artTint(_ slug: String) -> Color { season(slug) == studio ? genre(slug) : season(slug) }
    }
}

extension DS.TitleAction {
    /// FC-3: el logo sobre el arte arranca en la orilla de los datos (el arte mete su propio margen de ventana).
    @MainActor static var panelArtInset: CGFloat { sidePanelSide - DS.Space.gutter }
}

extension DS {
    /// LI-A «Las listas por dentro» (Fer, 11 dic 2026; como `--list-emblem` y `--list-art-filter` de la TV): el emblema grande, el
    /// arte de fondo (desenfoque, color, cuánto se oscurece en oscuro, hasta dónde llega y a qué tamaño se baja), el velo teñido
    /// del color de la lista arriba (`--list-tint`), cuándo el nombre pasa a la barra y lo más que se achica el nombre.
    enum ListInside {
        static let emblem: CGFloat = 96
        static let artBlur: CGFloat = 40, artSaturation: Double = 1.2, artDim: Double = -0.3, artScale: CGFloat = 1.3
        static let artReach: CGFloat = 0.8, artPoints: CGFloat = 480
        /// El velo de arriba: el fondo con el color de la lista (`tintShare` de color) y cuánto tapa; a media altura, solo el fondo.
        static let tintShare: Double = 0.35, veilTop: Double = 0.85, veilMid: Double = 0.4, veilMidAt: CGFloat = 0.38
        /// A la izquierda, donde va el nombre, un poco más de fondo (como el segundo degradado de la TV).
        static let veilSide: Double = 0.5, veilSideTo: CGFloat = 0.6
        /// Un nombre de más de estos caracteres baja de `display` a `title` (la TV: `list-screen__title--long`).
        static let longTitle = 32
        static let titleMinScale: CGFloat = 0.7
        static let titleAway: CGFloat = 140
        /// El color de una lista sin color propio (Trakt, tus listas, un año): el de Orbital, como `--color-orbital`.
        static let orbital = DS.accent
    }
}

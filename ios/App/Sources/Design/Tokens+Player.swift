import SwiftUI
import OrbitalCore

/// Tokens del reproductor: subtítulos, gestos, el panel de abajo, el iPod, «Viendo en la TV», el toast y los tiempos.
extension DS {
    /// Subtítulos: medidas relativas a la letra o al video (la letra misma sale de Ajustes › Tamaño de subtítulos).
    enum Subtitle {
        static let minFont = CGFloat(DesignTokens.Subtitle.minFont), liftWithControls = CGFloat(DesignTokens.Subtitle.liftWithControls)
        /// Con la píldora «2×» a la vista en horizontal: la línea queda justo por encima de ella (el video va a
        /// sangre y la píldora, dentro del área segura).
        static let liftWithSpeedPill: CGFloat = 120
        /// El aire mínimo entre la línea y los controles o el nombre del título (`SubtitleClearance`).
        static let controlsGap = Space.s2
        static let lineGap = CGFloat(DesignTokens.Subtitle.lineGap), edgeMargin = CGFloat(DesignTokens.Subtitle.edgeMargin)
        static let shadowRadius = CGFloat(DesignTokens.Subtitle.shadowRadius), outlineWidth = CGFloat(DesignTokens.Subtitle.outlineWidth)
        static let raisedMargin = CGFloat(DesignTokens.Subtitle.raisedMargin)
        static let boxPaddingH = CGFloat(DesignTokens.Subtitle.boxPaddingH), boxPaddingV = CGFloat(DesignTokens.Subtitle.boxPaddingV)
        static let boxRadius = CGFloat(DesignTokens.Subtitle.boxRadius)
    }

    /// Brillo, volumen y buscar arrastrando (como Infuse): el umbral que decide el eje (el mismo número que usa
    /// `PlayerGestures`, la aritmética pura) y el tamaño del indicador.
    enum Gesture {
        /// Doble toque: tres zonas parejas (izquierda −10 s, centro pausa, derecha +10 s), como YouTube.
        static let edgeShare: CGFloat = 1.0 / 3.0
        /// Tras un doble toque, cada toque más del mismo lado suma 10 s (+10, +20, +30) mientras no pase este rato.
        static let skipChain: TimeInterval = 0.7
        /// Un arrastre cancelado se limpia este rato después (para que uno normal termine antes con `onEnded`).
        static let cancelSettle: Duration = .milliseconds(80)
        /// ×2: cuánto mover el dedo (arriba o abajo, desde donde lo apoyaste) para llenar el círculo y fijarlo.
        static let fastForwardLockDrag: CGFloat = 60
        /// A cuántos segundos del destino ya se da por llegado un salto (el pulgar vuelve a seguir el avance).
        static let seekArrived: Double = 2
        static let axisThreshold = CGFloat(DesignTokens.Gesture.axisThreshold)
        /// Brillo y volumen: el recorrido de 0 a 1 es el alto del video, con tope de esta parte de la pantalla y este mínimo (`PlayerGestures.verticalTravel`).
        static let verticalTravelShare: Double = 0.5, verticalTravelMin: Double = 120
        /// Cuánto tiempo el brillo que pusimos vale más que el que lee iOS (que anima el cambio): segundos.
        static let brightnessTrustWindow: TimeInterval = 10
        /// Lo más oscuro por debajo del brillo mínimo del sistema: la opacidad de la capa negra sobre el video.
        static let extraDimMax: Double = 0.7
        /// La onda del doble toque: la media luna sale de la orilla y ocupa este tanto del alto del video.
        static let rippleHeight: CGFloat = 1.5
        static let indicatorBarHeight: CGFloat = 120
        /// El indicador de brillo y volumen (11 dic 2026): una columna de vidrio de este ancho y esta curva.
        static let indicatorWidth: CGFloat = 40, indicatorRadius: CGFloat = DS.Radius.sheet
        /// Su orilla oscura: lo que la despega de una escena blanca con el brillo hasta arriba (la columna llena de blanco
        /// se perdía en el fondo; 11 dic 2026).
        static let indicatorRim: Double = 0.45
        /// La marca del mínimo es fina: su orilla oscura va más marcada para leerse sobre blanco.
        static let floorMarkHalo: Double = 0.85
        /// El control de volumen del sistema, escondido (solo para que iOS no enseñe su propio aviso): este tamaño.
        static let hiddenVolumeSize: CGFloat = 4
        /// Dónde queda el mínimo del brillo del iPhone en la columna (lo de abajo es el oscuro extra de Orbital) y qué tan
        /// tenue se pinta esa zona.
        static let extraDimFloorShare: Double = extraDimMax / (1 + extraDimMax), extraDimZone: Double = 0.16
        /// La marca del mínimo del iPhone: su grosor, cuánto sale de la columna y qué tan tenue en reposo.
        static let floorMarkThickness: CGFloat = 2, floorMarkOverhang: CGFloat = 4, floorMarkRest: Double = 0.55
        /// Lo que mide el indicador además de la barra (el ícono y su espacio), y lo más corta que puede quedar.
        static let indicatorChrome: CGFloat = 32
        static let indicatorBarMin: CGFloat = 48
        /// Qué tan lejos de la orilla va (en vertical, casi pegado; en horizontal, fuera de la zona de la cámara y los botones).
        static let indicatorInsetPortrait: CGFloat = DS.Space.s2, indicatorInsetLandscape: CGFloat = DS.Space.s8
        /// Un toque de un dedo y uno de dos tan juntos son el mismo toque (s).
        static let twoFingerTapGuard: TimeInterval = 0.35
        /// Un pellizco que termina este rato después de girar el teléfono es el agarre, no un pellizco (no cambia el zoom).
        static let pinchAfterRotationGuard: TimeInterval = 1.0
        /// Un pellizco tiene que durar al menos esto (un toque con dos dedos es instantáneo) y no contar si hubo un toque con dos
        /// dedos en este rato (iOS los mide como si abrieras los dedos).
        static let pinchMinDuration: TimeInterval = 0.15, pinchTapGuard: TimeInterval = 0.6
        /// La burbuja de buscar no se acerca más que esto a los bordes de la pantalla.
        static let seekBubbleSideMargin: CGFloat = 64
        /// El ancho mínimo del contenido de la burbuja: con su orilla, cabe justo en ese margen y no brinca al cambiar de cifras.
        static let seekBubbleWidth: CGFloat = 88
        /// La imagen del minuto sobre la burbuja (y lo que se le pide al motor, al doble para la pantalla Retina).
        static let seekStillWidth: CGFloat = 160
        /// Cada cuánto (segundos de película) se pide otra imagen mientras arrastras.
        static let seekStillStep: Double = 2
        /// Cuántas veces y cada cuánto se vuelve a pedir la imagen si el motor todavía no la tiene.
        static let seekStillTries = 4, seekStillRetry: Duration = .milliseconds(350)
        /// De la burbuja (su centro) al borde inferior: justo encima de la barra de avance (que vive dentro del
        /// `padding(DS.Space.s6)` de `controls`, con la hilera de tiempos debajo de la barra).
        static let seekBubbleBottomInset: CGFloat = 120   // ds-exception: sobre el video, arriba de la barra de avance
        /// PO-B (6 dic 2026), la regla del aviso «2×» en todas las pantallas y posturas (`SpeedPillPlacement`): centrado sobre
        /// la parte visible del video y con su borde de arriba a esta distancia del borde de arriba de esa parte (acostado en el
        /// iPhone queda en el hueco de la hilera de ✕, que tiene el mismo `padding`; lejos de los subtítulos, que van abajo).
        static let speedPillInset: CGFloat = DS.Space.s6
        /// X2-D (15 dic 2026): de pie con negro bajo el video, el aviso va ahí; este es su aire con el video y con lo de abajo.
        static let speedPillBelowVideo: CGFloat = DS.Space.s4
        /// El cambio de lugar del aviso (bajo el video ↔ adentro): fundido, también con «Reducir movimiento» (nunca viaja).
        static let speedPillSwap = Animation.easeInOut(duration: DesignTokens.Motion.fast)
        /// En una pantalla de pie y chaparra (el Duo cerrado): más pegado al borde de arriba del video.
        static let speedPillInsetSquat: CGFloat = DS.Space.s2
        /// Ancho entre alto a partir del cual una pantalla de pie cuenta como chaparra (un iPhone ronda 0.46; el Duo cerrado, 0.69).
        static let squatScreen: CGFloat = 0.6
        /// Si ahí tocaría un botón de la hilera de arriba (el Duo abierto), baja a esta distancia bajo esa hilera.
        static let speedPillBelowRow: CGFloat = DS.Space.s2
        /// En horizontal, lo que ocupa abajo la barra de avance con sus tiempos (dentro del `padding` de `controls` +
        /// `scrubHit`) y su aire: el indicador de brillo o volumen no baja de ahí.
        static var aboveScrubInset: CGFloat {
            DS.Space.s6 + DS.PlayerPanel.scrubHit + DS.PlayerPanel.scrubTimes + DS.Space.s2
        }
    }

    /// El reproductor: el video en vertical, «Audio y subtítulos» (a la derecha en horizontal, bajo el video en vertical) y los controles.
    enum PlayerPanel {
        /// «Saltar intro» se llena mientras pasa la intro: cada cuánto da la posición el motor (entre uno y otro avanza solo con
        /// el reloj, hasta 4 de estos sin aviso antes de esperar).
        static let skipProgressStep: Double = 0.5
        /// «Audio y subtítulos» entra creciendo un poco desde su orilla (Fernando, 25 nov 2026: «no me encanta» cómo salía).
        static let dockEnterScale: CGFloat = 0.94
        /// Los controles del reproductor en pantallas grandes (Fernando, 16 nov 2026: «hacer más grandes los iconos para tanto
        /// pantalla de Mac como para pantalla de iPad»): en la Mac crecen como la letra (`DS.Mac.typeScale`); en el iPad,
        /// `padScale` (con el tamaño del iPhone se veían chicos en 11 y 13 pulgadas), y también en la pantalla grande de un iPhone
        /// (la de adentro del Duo, `WindowMetrics.large`); en los demás iPhone, igual.
        static let padScale: CGFloat = 1.2
        static func big(_ points: CGFloat) -> CGFloat {
            ProcessInfo.onMac ? Mac.sized(points) : WindowMetrics.large ? points * padScale : points   // por el espacio, no el aparato (1 dic 2026)
        }
        /// El video en vertical, al arrastrarlo: lo más arriba que sube (debajo de la barra de ✕ y el nombre: botón de 44 y
        /// su aire) y lo que deja libre abajo para los controles (la barra, «Saltar intro», ±10, el botón grande y la pista).
        static let portraitTopClearance: CGFloat = 60, portraitControlsReserve: CGFloat = 260
        /// Lo más cuadrado que se le da espacio en vertical (4:3, la tele de antes); algo más angosto ya va con franjas.
        static let portraitMinAspect: Double = 4.0 / 3.0
        /// La agarradera del video en vertical: la rayita, la franja de abajo que la toma (y lo que se mete sobre el video).
        /// «Audio y subtítulos»: cuántos idiomas de otra versión se ofrecen junto a las pistas de este archivo.
        static let otherVersionsShown = 2
        /// Sin conexión, cuántos idiomas más (de los que sí hay) salen junto a Español e Inglés en Subtítulos.
        static let offlineExtraLanguages = 2
        /// La agarradera, montada en el borde de abajo del video (mitad dentro, mitad fuera): la franja que la toma (dentro del
        /// video, desde abajo, y un poco por fuera) y el aire entre el borde de abajo de la cápsula y el nombre del título.
        static let handleGrab: CGFloat = 40, handleBelow: CGFloat = 12, handleGap = DS.Space.s2, handleWidth: CGFloat = 64, handleHeight: CGFloat = 22, handleBar: CGFloat = 36, handleBarHeight: CGFloat = 5, handleLift: CGFloat = 1.1   // la cápsula de vidrio, su rayita y cuánto crece al arrastrar
        static let handleReach: CGFloat = 12
        /// Desde el borde del video hasta donde empiezan los controles: la mitad de la cápsula que cuelga por fuera más su aire
        /// (antes se contaba el aire desde el borde del video y la cápsula quedaba a 1 pt del nombre, 29 oct).
        static var handleClearance: CGFloat { handleHeight / 2 + handleGap }
        /// Cuántas funciones da el video un brinquito (hacia abajo y de regreso) para enseñar que se mueve, y de qué tamaño (parte del alto).
        static let moveHintTimes = 3
        static let moveNudge: Double = 0.025
        /// Al arrastrarlo: la sombra que lo levanta.
        static let liftShadow: CGFloat = 24
        /// VoiceOver: cuánto sube o baja el video cada vez (parte del alto).
        static let voiceOverStep: Double = 0.1
        /// Subtítulos rápidos: ancho máximo del panel.
        static let dockWidth: CGFloat = 560
        /// SI-D1 + SI-D3: el alto de la tarjeta completa de «Audio y subtítulos» con la letra normal (crece con la tuya). Si bajo
        /// un video 16:9 no cabe (el Duo cerrado, el SE), va compacta: con las pestañas «Audio» y «Subtítulos» más bajitas. En el 17 Pro
        /// quedan ~520.
        static let dockCompactBelow: CGFloat = 460
        /// Lo que se aparta alrededor de la tarjeta en vertical: el aire bajo el video y el de abajo (`PlayerScreen+Panel`).
        static let dockMargins: CGFloat = DS.Space.s4 + DS.Space.s2 * 2
        /// iPad de pie, panel fijo: lo que se aparta bajo el video para la barra de avance y sus botones antes de medirlos (al
        /// abrir aún no se han medido).
        static let pinnedControlsMin: CGFloat = 120
        /// El globo del «⋯» entra un poco más chico.
        static let lockScale: CGFloat = 0.9
        /// El aviso de pantalla bloqueada: el círculo al que se encoge el candado, y cuánto sube al irse.
        static let lockNoticeIcon: CGFloat = 36, lockNoticeGlyph: CGFloat = 16, lockUnlockPop: CGFloat = 1.04, lockNoticeRise: CGFloat = 28
        /// El ancho del panel: en la Mac y el iPad crece con los controles (en la Mac, con 420, los renglones se partían en tres).
        static var width: CGFloat { big(420) }
        static let radius = DS.Radius.xxl, rowRadius = DS.Radius.lg, icon: CGFloat = 32
        /// En horizontal, lo más que ocupa el panel de la derecha (parte del ancho), para que en iPhone chicos quede video.
        static let widthShare: CGFloat = 0.55
        /// «Episodios»: el ancho de la imagen de cada episodio y qué tan tenue se ve uno que no se puede poner (sin descargar).
        static let episodeThumb: CGFloat = 112
        /// «Audio y subtítulos» en renglones (S1, Fernando, 11 nov 2026): la columna del ícono o la bandera a la izquierda y la de
        /// la palomita a la derecha. Fijas: con o sin bandera, elegido o no, todos los renglones miden y se alinean igual.
        static let rowLead: CGFloat = 28, rowMark: CGFloat = 24
        /// El panel en horizontal: el aire entre el video y el panel, y del panel a las orillas (o al área segura).
        static let sideGap = DS.Space.s4
        /// En vertical: dónde va el centro del video (parte de la altura; se mueve arrastrando; < 0 es arriba, bajo el área segura).
        /// En el iPad de pie (ancho regular) el video abre a media pantalla: arriba dejaba ~600 pt de negro abajo.
        static let regularCenter = 0.5
        /// DU5-A: a medio abrir, el centro de la mitad de arriba (sin el pliegue): (1 − pliegue/alto) / 4 ≈ 0,24 en 951 pt.
        static var duoTableCenter: Double { Double((1 - WindowMetrics.foldWidth / max(WindowMetrics.size.height, 1)) / 4) }   // ds-exception: depende del alto de la pantalla
        static let portraitCenter: CGFloat = -1
        /// El botón de reproducir, más grande que ±10 (lo que más se toca).
        /// En la Mac y el iPad crecen (`big`): con el tamaño del iPhone se veían chicos (revisión del reproductor, 16 nov 2026).
        static var playButton: CGFloat { big(76) }
        static var playGlyph: CGFloat { big(30) }
        static var sideButton: CGFloat { big(56) }
        /// Los círculos de vidrio de la barra de arriba (cerrar, episodios, audio, AirPlay, «⋯»): el toque mínimo, y en la Mac
        /// crecen (`big`).
        static var circle: CGFloat { big(DS.Size.touchTarget) }
        /// Lo menos que quedan esos botones de la orilla de arriba de la pantalla (no del área segura): sin barra de estado, en el
        /// Duo y el SE el reproductor empieza en la orilla y la barra quedaba a 8 pt (Fer, 14 dic 2026: «muy poco espacio hacia
        /// arriba»). Con la isla del 17 Pro el área segura ya da más y no cambia nada. Lo mismo que acostado (`Space.s6`).
        static let topEdge: CGFloat = DS.Space.s6
        /// ±10: la flecha en círculo, sin fondo (el botón grande es el único con círculo); va en la orilla del video, donde sale la onda del doble toque.
        static var skipGlyph: CGFloat { big(32) }
        /// La barra de avance fina: el riel, la perilla (crece al arrastrar) y el alto que ocupa (se toca en
        /// `DS.Size.touchTarget`: la zona táctil sobresale arriba y abajo).
        static var scrubTrack: CGFloat { big(3) }
        static var scrubTrackActive: CGFloat { big(10) }
        static var scrubHit: CGFloat { big(32) }
        /// El punto de la barra (quieta y arrastrando) y a qué altura sobre la barra va la burbuja del minuto (su centro).
        static var scrubKnob: CGFloat { big(12) }
        static var scrubKnobActive: CGFloat { big(22) }
        static var scrubBubbleLift: CGFloat { big(48) }
        /// Las rayitas del fin de la intro y del inicio de los créditos: su grosor y cuánto sobresalen de la barra; la hilera de
        /// tiempos bajo la barra.
        static let scrubTickWidth: CGFloat = 1.5, scrubTickReach: CGFloat = 3, scrubTimes: CGFloat = 16
        /// Los sustos sobre la barra: el punto de uno fuerte quieta y arrastrando (los leves miden `scareDotMinor` de eso), qué
        /// tan cerca (parte de la película) cuenta como «encima» al arrastrar y el ancho de su nota sobre la burbuja.
        static let scareDot: CGFloat = 7, scareDotActive: CGFloat = 12, scareDotMinor: CGFloat = 0.7
        static let scareReach: Double = 0.006, scareNoteWidth: CGFloat = 220
        /// Cuántas películas con sustos te avisa qué son las marcas (después ya lo sabes).
        static let scareHintTimes = 2
        /// El menú del «⋯»: su ancho.
        static let menuWidth: CGFloat = 272
        /// «Siguiente episodio»: el ancho de la imagen del episodio y el anillo de la cuenta atrás en «Ver ahora».
        static let upNextThumb: CGFloat = 96, ring: CGFloat = 22, ringWidth: CGFloat = 2.5
        /// El aviso del ×2 (10 dic 2026): el líquido turquesa que lo llena (arriba más claro, abajo más hondo: vidrio, no pintura),
        /// lo chico que nace el candado adentro y cuánto rebota la cápsula al estirarse. El aviso cae un poco al aparecer.
        static let speedLiquidTop: Double = 0.22, speedLiquidBottom: Double = 0.42, speedLockBirth: CGFloat = 0.2,
             speedLockPop: Double = 0.25, lockLandBounce: Double = 0.4
        static let speedAppearScale: CGFloat = 0.82, speedAppearDrop: CGFloat = 10
        /// La orilla de luz del líquido del ×2: qué tan prendida, qué tan ancha y desde cuánto lleno se ve (vacío no hay orilla).
        static let speedLiquidEdge: Double = 0.9, speedLiquidEdgeWidth: CGFloat = 2, speedLiquidEdgeFrom = 0.04
        /// Hasta qué tanto lleno el líquido termina de aparecer (antes de eso, un fundido: así no brinca de la nada).
        static let speedLiquidFadeIn = 0.08
        /// Cuánto se mezcla de turquesa el vidrio mismo del ×2 ya lleno (14 dic 2026): el color es del vidrio, hasta su borde, y
        /// sigue hondo para que el candado turquesa se lea encima.
        static let speedGlassTint: Double = 0.3
        /// Desde qué tanto lleno el líquido del ×2 ya va de orilla a orilla (sin media luna de vidrio sin color al final).
        static let speedLiquidFullAt: Double = 0.9
        /// Los chevrones del ×2 (11 dic 2026, como el ▶▶ de X): tres trazos redondos que una ola de luz recorre de izquierda a
        /// derecha cada `cycle` s; prendido, cada uno avanza `push` pt. `dim` es lo apagado; `restGlow`, lo quieto con
        /// «Reducir movimiento». El número rueda de «1×» a «2×» tras `rollDelay` s.
        enum SpeedChevronKeys {
            static let count = 3, spacing: CGFloat = 1.5, width: CGFloat = 5.5, height: CGFloat = 10, stroke: CGFloat = 2   // ds-exception: los chevrones van casi pegados (1,5 pt), como el ▶▶ de X; la escala empieza en 4
            static let cycle: TimeInterval = 0.9, lag = 0.2, spread = 0.38, push: CGFloat = 1.5, dim = 0.32, restGlow = 0.8
            static let fadeIn: TimeInterval = 0.18, rollDelay: TimeInterval = 0.06
            /// Cuánto brilla el chevrón `index` en el instante `t`: una campana suave que pasa por cada uno, con su retraso.
            static func glow(t: TimeInterval, index: Int) -> Double {
                let phase = (t / cycle - Double(index) * lag).truncatingRemainder(dividingBy: 1)
                let p = phase < 0 ? phase + 1 : phase
                guard p < spread else { return 0 }
                return sin(.pi * p / spread)   // sube y baja una vez: de apagado a lleno y de vuelta
            }
        }
        /// El candado del ×2, cuadro por cuadro: cuánto tarda en caer, en aplastarse y en asentarse (s); cuánto se estira al caer
        /// y se aplasta al tocar; desde qué tan arriba y qué tan chico entra; el rebote, el bamboleo y el giro de la llave.
        enum SpeedLockKeys {
            static let fall: TimeInterval = 0.16, squash: TimeInterval = 0.08, settle: TimeInterval = 0.22, fadeShare = 0.6
            static let stretch: CGFloat = 1.18, squashY: CGFloat = 0.84, birth: CGFloat = 0.35, drop: CGFloat = 7, bounce: CGFloat = 1.5
            static let wobble: Double = 8, unlockTilt: Double = -16, unlockRest: Double = 0.6, unlockLift: CGFloat = 1.5, unlockScale: CGFloat = 1.1
        }
        /// El degradado oscuro de arriba (detrás del nombre y el episodio), para leerlos sobre un video claro.
        static let topScrimHeight: CGFloat = 170
        /// El cuadro que se guarda al irse a segundo plano (para tenerlo a la vista al volver): lo más grande que se guarda.
        static let frozenFrameMax = CGSize(width: 1920, height: 1080)
    }

    /// Un `DSIconButton` con marco fijo (`steady`): el símbolo va en una caja cuadrada, así «−» y «+» (o ‹ ›) miden lo mismo
    /// aunque un dibujo sea más bajo que el otro (antes el «−» salía más chico que el «+»).
    enum IconButton {
        static let steadyGlyph: CGFloat = 20
        /// Un dibujo del catálogo (la dona) en el círculo: un poco más que un símbolo, porque trae su propio contorno.
        static let assetSmall: CGFloat = 18, assetRegular: CGFloat = 22, assetLarge: CGFloat = 28
        /// Lo que mide un botón en tamaño grande (cápsula o círculo): la pastilla que pide confirmar lo iguala en una portada.
        static let largeHeight: CGFloat = 50
    }

    /// «Modo iPod» del reproductor vertical: un iPod Classic blanco o negro (la caja, la pantalla con su marco y la rueda).
    /// Colores fijos a propósito: son los del aparato, no cambian con el modo claro u oscuro (se elige la cara).
    enum IPod {
        // La caja.
        static let whiteTop = Color(red: 0.96, green: 0.96, blue: 0.95), whiteBottom = Color(red: 0.88, green: 0.88, blue: 0.87)
        static let blackTop = Color(red: 0.17, green: 0.17, blue: 0.18), blackBottom = Color(red: 0.05, green: 0.05, blue: 0.06)
        // La pantalla: el marco negro, el fondo claro, la barra «Reproduciendo» y el avance azul.
        static let bezelColor = Color(red: 0.06, green: 0.06, blue: 0.06)
        static let lcd = Color(red: 0.97, green: 0.97, blue: 0.97)
        static let lcdText = Color(red: 0.07, green: 0.07, blue: 0.07), lcdMuted = Color(red: 0.28, green: 0.28, blue: 0.28)
        static let barTop = Color(red: 0.99, green: 0.99, blue: 0.99), barBottom = Color(red: 0.79, green: 0.81, blue: 0.84)
        static let barLine = Color(red: 0.55, green: 0.59, blue: 0.63)
        static let fillTop = Color(red: 0.56, green: 0.76, blue: 0.96), fillBottom = Color(red: 0.18, green: 0.5, blue: 0.82)
        /// La pantalla del iPod negro: todo oscuro (para ver de noche), con las letras claras.
        static let lcdDark = Color(red: 0.09, green: 0.09, blue: 0.1)
        static let lcdDarkText = Color(red: 0.93, green: 0.93, blue: 0.93), lcdDarkMuted = Color(red: 0.66, green: 0.66, blue: 0.68)
        static let barDarkTop = Color(red: 0.24, green: 0.24, blue: 0.26), barDarkBottom = Color(red: 0.12, green: 0.12, blue: 0.13)
        static let barDarkLine = Color(red: 0.3, green: 0.3, blue: 0.32)
        // La rueda: la cara, su orilla, el botón del centro y las letras (MENU, ⏮ ⏭ ▶❚❚), en blanco y en negro.
        static let wheelWhiteTop = Color(red: 1, green: 1, blue: 1), wheelWhiteBottom = Color(red: 0.91, green: 0.91, blue: 0.9)
        static let wheelWhiteEdge = Color(red: 0.8, green: 0.8, blue: 0.79), labelWhite = Color(red: 0.45, green: 0.45, blue: 0.45)
        static let centerWhiteTop = Color(red: 0.92, green: 0.92, blue: 0.91), centerWhiteBottom = Color(red: 0.98, green: 0.98, blue: 0.97)
        static let wheelBlackTop = Color(red: 0.23, green: 0.23, blue: 0.24), wheelBlackBottom = Color(red: 0.13, green: 0.13, blue: 0.14)
        static let wheelBlackEdge = Color(red: 0.03, green: 0.03, blue: 0.03), labelBlack = Color(red: 0.8, green: 0.8, blue: 0.8)
        static let centerBlackTop = Color(red: 0.08, green: 0.08, blue: 0.09), centerBlackBottom = Color(red: 0.18, green: 0.18, blue: 0.19)
        // Medidas: margen a los lados, marco, esquinas, la barra de arriba, lo de abajo del video y la rueda.
        static let inset: CGFloat = 12, bezel: CGFloat = 6, bezelRadius: CGFloat = 14, lcdRadius: CGFloat = 8   // ds-exception: el iPod se dibuja como el aparato
        static let statusHeight: CGFloat = 26, infoHeight: CGFloat = 92, progressHeight: CGFloat = 10, line: CGFloat = 1
        /// La rueda nunca baja de este ancho (en veces el del teléfono): hasta ahí puede crecer el video.
        static let wheelMinShare: CGFloat = 0.52
        /// El video del iPod nunca se hace más chico que esto (aunque la rueda pida más).
        static let minVideo: CGFloat = 120
        /// …y nunca aparta más que esto: en una pantalla ancha (el Duo abierto de pie) el 52 % se comía el video 4:3 (1 dic 2026).
        static let wheelMinMax: CGFloat = 220
        /// La rueda: qué parte del ancho ocupa, el botón del centro (parte del diámetro) y dónde van las letras (desde la orilla).
        static let wheelShare: CGFloat = 0.74, centerShare: CGFloat = 0.38, labelReach: CGFloat = 0.11
        /// Cada muesca de la rueda (en grados) busca 10 s; girando rápido (muescas a menos de `fastNotch` s), un minuto.
        static let notchDegrees: Double = 30, fastNotch: Double = 0.06, fastStep: Double = 60
        static let menuTracking: CGFloat = 1.5
    }

    /// «Viendo en la TV»: cada cuánto se vuelve a dibujar la barra de avance mientras se interpola entre sondeos.
    enum NowPlaying {
        static let progressTick = DesignTokens.Timing.tick
        /// Opacidad de un botón mientras su acción sigue en vuelo (sin duplicar el toque).
        static let busyOpacity = CGFloat(DesignTokens.Opacity.faint)
    }

    /// Los avisos (`Toast`).
    enum Toast {
        /// Con letra muy grande el título del aviso toma hasta estos renglones (en dos quedaba «Este juego no ha guardado; hazlo…»).
        static let bigTypeLines = 4
        /// Acostado (el reproductor o un juego), menos: con cuatro tapaba media pantalla; el texto se achica un poco si hace falta.
        static let bigTypeLinesLying = 2
        /// Regla (15 dic 2026): un aviso de varios renglones nunca va en cápsula: su curva recorta el principio y el final del
        /// texto. Con letra muy grande, un rectángulo redondeado; si no, la cápsula de siempre.
        static func shape(bigType: Bool) -> AnyShape { bigType ? AnyShape(.rect(cornerRadius: DS.Radius.sheet, style: .continuous)) : AnyShape(Capsule()) }
        /// AV1: cómo aparece. El ícono salta desde chico, la cápsula crece desde él con rebote y el texto entra al final.
        static let iconStart: CGFloat = 0.3, growStart: CGFloat = 0.96, textSlide: CGFloat = -6, bounce = 0.3
        static let iconPop = 0.3, grow = 0.45
        /// La caja de lo que avisa, del alto de su texto en dos renglones (CD-B).
        static let art: CGFloat = 32
        static let growAfter: Duration = .milliseconds(120), textAfter: Duration = .milliseconds(200)
        /// El borde del que te necesita (ámbar) o del que avisa que algo se perdió (rojo): su color, tenue.
        static let toneStroke = 0.4, strokeWidth: CGFloat = 1
        /// Lo que hay que deslizar hacia abajo para quitarlo, y lo más ancho que se pone (en iPad u horizontal no cruza la pantalla).
        static let swipe: CGFloat = 12, maxWidth: CGFloat = 520
        /// Cuántos avisos esperan detrás del que tiene salida (los de más se descartan: ya no vienen al caso).
        static let queueLimit = 3
        /// Antes de esto (segundos), el aviso de pasar a la TV dice «desde el principio» y no «desde 0:12».
        static let fromStartUnder: Double = 30
        /// Dónde va un aviso de abajo (`Toast`, la pastilla de calificar), regla del sistema de diseño: siempre a `gap` de lo
        /// que tenga debajo —la barra de pestañas, «Viendo en la TV» o lo que la pantalla deje flotando (`AppUI.noticeLift`)—,
        /// nunca a ojo. `tabBarTop`: dónde termina la barra, medido desde la orilla de abajo de la pantalla (no desde la zona
        /// segura: así queda igual en un iPhone con indicador de inicio y en el SE). Lo que sume el accesorio encima de la barra
        /// se mide (`AppUI.barsTop`), no se supone. Se colocan con `dsNoticePlacement(lift:)`; `DesignTests` lo revisa.
        static let gap = DS.Space.s2
        static let tabBarTop: CGFloat = 83
        /// Lo que ocupa el accesorio de la barra («Jugando en la consola», lo que suena en la TV) y su aire hasta ella, para lo
        /// que se acomoda en reposo arriba de las barras (`tabAccessoryRoom`; medido en el 17 Pro y el Duo).
        static let accessoryRoom: CGFloat = 56
        static let clearance = tabBarTop + gap
    }

    /// Esperas de la interfaz (nanosegundos para `Task.sleep`).
    enum Timing {
        /// Lo que cuenta minutos a la vista («Llevas 12 min»): se vuelve a pintar cada minuto, no antes.
        static let minute: TimeInterval = 60
        /// Una imagen que falló se vuelve a pedir tras estos segundos mientras siga en pantalla (`RemoteImage`).
        static let imageRetries: [Double] = [3, 10, 30, 60]
        /// Rayas pintadas a los lados (`PictureBars`): cada cuánto se mira un cuadro del video que suena, y cuántas veces como mucho
        /// (los cuadros todo negros, como un fundido, no cuentan).
        static let pictureBarsGap: Duration = .seconds(4)
        static let pictureBarsTries = 8
        /// De vuelta de segundo plano: cada cuánto se mira si el video ya está para quitar el cuadro guardado.
        static let frozenFramePoll: UInt64 = 100_000_000
        /// Cuánto espera una lista abierta (un premio) antes de dar por hecho que no llegará y mostrar el vacío.
        static let listGiveUp: UInt64 = 15_000_000_000
        /// Lo más que el pulgar espera en el destino de un salto antes de volver al avance real.
        static let seekPatience: UInt64 = 4_000_000_000
        /// Cuánto espera una confirmación («¿Ver en la TV?») antes de cerrarse sola.
        static let confirm: UInt64 = 3_500_000_000
        static let controlsHide = UInt64(DesignTokens.Timing.controlsHide * 1e9), banner = UInt64(DesignTokens.Timing.banner * 1e9)
        /// El giro de la pantalla tarda esto en asentarse. (Cuándo sale la carga lo decide `PlayerPresentation`.)
        static let rotationSettle = UInt64(0.5 * 1e9)
        /// Un toque en este rato después de que los controles empezaron a esconderse los vuelve a mostrar.
        static let controlsFadeGrace: TimeInterval = 0.4
        /// Cuánto se queda un aviso con salida («Ya no te aviso · Deshacer», «Bajando · Otra»): unos segundos y se va (Fernando, 4 dic 2026: a 8 s se sentía pasmado).
        static let toastAction = UInt64(5 * 1e9)
        /// La cola de avisos de arriba revisa así de seguido si el de ahora ya se fue (con el dedo encima, espera; regla «Un aviso
        /// que se va solo te deja tocarlo»).
        static let noticeGonePoll = UInt64(0.1 * 1e9)
        /// Lo que quitas con «Deshacer» sale del aparato (Trakt, la biblioteca) hasta que su aviso ya se fue, con margen.
        static let undoCommit: Duration = .nanoseconds(Int64(toastAction)) + .seconds(2)
        static let searchDebounce = UInt64(DesignTokens.Timing.searchDebounce * 1e9), tick = UInt64(DesignTokens.Timing.tick * 1e9)
        static let longPressDelay = DesignTokens.Timing.longPressDelay
        /// ×2: cuánto mantener el dedo en la mitad derecha para que arranque (casi al instante, como YouTube).
        static let fastForwardStart = 0.3
        /// Ya fijo, cuánto mantener el dedo para quitarlo (su círculo se vacía en ese rato).
        static let fastForwardUnlockAfter = 0.4   // 5 dic 2026: «que sea más rápido que se quite el candado» (antes 0.8)
        /// PO-A: el aviso del ×2 fijo se queda esto al soltar y se va; vuelve con los controles (Fernando, 3 dic 2026: «que
        /// solamente dure un par de segundos y que no tape mucho tiempo»); 5 dic 2026: «dura mucho», a la mitad.
        static let fastForwardNoticeFor: Duration = .milliseconds(700)   // 5 dic 2026: antes 1 s; Fer: «más rápido que se quite»
        /// Cada cuánto, como pronto, le pide iOS a la app mirar en segundo plano lo que dejó la TV (iOS decide si y cuándo corre).
        static let inboxRefresh: TimeInterval = 15 * 60
        /// Con la app abierta y algo bajando en Real-Debrid: cada cuánto se pregunta cuánto lleva (R10; la TV, igual: 20 s).
        static let debridPoll: TimeInterval = 20
        /// Cada cuánto (como mínimo) iOS despierta la app para ver si un estreno ya se puede ver.
        static let releaseRefresh: TimeInterval = 30 * 60
        /// Revisar estrenos: lo más pronto que se pide la siguiente y cuánto después de que sale un episodio (para que ya tenga fuente).
        static let releaseSoonest: TimeInterval = 15 * 60, releaseAfterAiring: TimeInterval = 15 * 60
        /// La imagen del aviso de estreno: lo más que se espera por ella (en segundo plano el tiempo es poco; sin ella igual se avisa).
        static let releaseImageTimeout: TimeInterval = 5
        /// Al bloquear: la cápsula «Pantalla bloqueada» antes de encogerse.
        static let lockNotice: UInt64 = 1_000_000_000
        /// Lo que duran el encogido y la subida del candado (los mismos segundos que `DS.Motion`).
        static var lockNoticeShrink: UInt64 { UInt64(DS.Motion.lockShrinkDuration * 1_000_000_000) }
        static var lockNoticeRise: UInt64 { UInt64(DS.Motion.lockRiseDuration * 1_000_000_000) }
        /// Tras un toque con la pantalla bloqueada: la cápsula con «Desbloquear» antes de encogerse.
        static let unlockPrompt: UInt64 = 3_000_000_000
        /// Cuánto se queda «Desbloqueada» antes de subir.
        static let unlockedNotice: UInt64 = 700_000_000
        /// Cuánto se queda a la vista el indicador de brillo o volumen tras soltar, antes de desvanecerse.
        static let gestureIndicatorHold = UInt64(DesignTokens.Timing.gestureIndicatorHold * 1e9)
        /// Quieto en el mosaico: a los 30 s el ambiente despierta solo; sobre una pieza, a los 2,2 s cobra vida.
        static let mosaicIdle = UInt64(DesignTokens.Mosaic.idleSeconds * 1e9), mosaicAlive = UInt64(DesignTokens.Mosaic.aliveSeconds * 1e9)
        static let mosaicDrift = UInt64(DesignTokens.Mosaic.driftTick * 1e9)
    }
}

extension DS.Motion {
    /// El aviso de pantalla bloqueada: el texto se va primero y la cápsula se cierra un instante después; al desbloquear,
    /// un salto corto.
    static let noticeTextOut = Animation.easeOut(duration: DesignTokens.Motion.fast * 0.7)
    static func noticeClose(_ reduce: Bool, closing: Bool) -> Animation? {
        reduce ? nil : .spring(duration: DesignTokens.Motion.base, bounce: 0.2).delay(closing ? DesignTokens.Motion.fast * 0.6 : 0)
    }
    static func noticeGrow(_ reduce: Bool) -> Animation? { reduce ? nil : .spring(duration: DesignTokens.Motion.base, bounce: 0.3) }
    static func noticeUnlocked(_ reduce: Bool) -> Animation? { reduce ? nil : .spring(duration: DesignTokens.Motion.base, bounce: DS.PlayerPanel.lockLandBounce) }
    /// Un aviso que se va solo (o porque otro toma su lugar) se apaga con un fundido suave, nunca de golpe (Fer, 14 dic 2026:
    /// «desaparece muy rápido y abruptamente»). Es solo opacidad: con «Reducir movimiento» también se funde.
    static func leave(_ reduce: Bool) -> Animation { .easeInOut(duration: DesignTokens.Motion.enter) }
    /// Un aviso que llega: como lo demás que aparece; con «Reducir movimiento», con el mismo fundido (nunca de golpe).
    static func noticeIn(_ reduce: Bool) -> Animation { enter(reduce) ?? leave(reduce) }
}

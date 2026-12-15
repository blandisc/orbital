import GameController
import OrbitalPartidas
import SwiftUI
import OrbitalCore

/// Las medidas de los juegos en el iPhone (Ultra; `docs/producto/emulacion-iphone/plan-pantallas.html`): portadas, mosaicos de
/// consola, la ficha y los botones en pantalla. Todo lo demás sale de los tokens de siempre.
extension DS {
    enum Games {
        /// La caja de un juego sin consola conocida (3:4) y la tarjeta ancha de «Recientes».
        static let boxAspect: CGFloat = 3.0 / 4.0
        /// La forma de la caja de cada consola (ancho entre alto, la del estuche): la portada va completa adentro.
        enum Box {
            static let gameBoy: CGFloat = 1.0            // GBA: casi cuadrada
            static let ds: CGFloat = 0.9                 // DS y 3DS
            static let psp: CGFloat = 0.58               // el estuche del UMD, alto y angosto
            static let nintendoSwitch: CGFloat = 0.62
            static let dvd: CGFloat = 0.71               // GameCube, Wii, Xbox, Xbox 360, PS2
            static let bluRay: CGFloat = 0.8             // PS3, PS4
        }
        static let wideAspect: CGFloat = 16.0 / 10.0
        /// PC-A (Fernando, 3 dic 2026): el color de cada consola, el de su carcasa o su marca, para su vitrina (`DSPageHeader`
        /// `.showcase`). Igual en los dos modos: es el color de un objeto. «Otras», el turquesa de Orbital. Solo en el iPhone: la
        /// TV no tiene página de consola con portada (`docs/producto/paridad-registro.md`).
        enum ConsoleTint {
            static let hex: [String: String] = [
                "switch": "#e60012", "gamecube": "#6a5acd", "wii": "#8ea9c1", "gba": "#4b3aa8", "nds": "#2c4f86", "3ds": "#c8102e",
                "psp": "#5b5f6b", "xbox": "#107c10", "xbox360": "#5dc21e", "ps2": "#2b3a8f", "ps3": "#3d4a63", "ps4": "#003791",
            ]
            static func color(_ console: String) -> Color { Palette.color(hex: hex[console]) ?? DS.accent }
        }
        /// El ancho de una caja en las tiras (Favoritos) y de la tarjeta ancha (Recientes).
        static let boxWidth: CGFloat = 104
        /// La barra de espacio de «Juegos en tu iPhone»: las consolas que van con su color (las demás, juntas) y, en la
        /// muestra, la capacidad de un iPhone de 256 GB.
        static let storageConsoles = 3
        static let demoDiskBytes: Int64 = 256_000_000_000
        /// La foto de dónde te quedaste en la fila «Partidas» de la ficha (fase 6), a lo ancho de dos dedos.
        static let savePhotoWidth: CGFloat = 88
        /// JP-1A: la foto (o el arte) de cada una en «¿Con cuál sigues?» del iPhone, a la izquierda de su nombre: las dos caben sin deslizar.
        static let choicePhotoWidth: CGFloat = 144
        static let wideWidth: CGFloat = 248
        /// La rejilla de una consola: lo mínimo por caja; caben más en el Duo abierto.
        static let gridMin: CGFloat = 104
        /// Con pocos juegos (PB-A), cajas más grandes: dos en el iPhone de pie, tres en el Duo cerrado, más con lo ancho.
        static let gridFewMin: CGFloat = 130
        /// El alto de la puerta de una consola.
        static let consoleHeight: CGFloat = 132
        /// La foto de la consola en su puerta (IC2): hasta este alto, a la izquierda, como en la TV.
        static let doorPhoto: CGFloat = 64
        /// PJ-A: las puertas chicas de la tira de consolas al final de la portada (ancho, alto y foto). El alto deja lugar a un
        /// nombre de dos renglones («Game Boy / Advance»; en uno salía «Game Boy Adv…», 15 dic 2026): todas miden lo mismo.
        static let doorCompactWidth: CGFloat = 136, doorCompactHeight: CGFloat = 120, doorPhotoCompact: CGFloat = 44
        /// Las portadas encimadas de cada consola: el ancho de cada una y cuánto se encima a la anterior.
        static let doorCover: CGFloat = 30, doorOverlap: CGFloat = 10
        /// La portada de la ficha: su alto, parte del ancho de la columna, con tope para el Duo abierto.
        static let heroShare: CGFloat = 0.62
        static let heroMax: CGFloat = 420
        /// En el Duo abierto y acostado, el alto de la portada como parte del alto (669 pt): con 420 «Jugar» quedaba bajo la barra.
        static let duoBookHeroShare: CGFloat = 0.42
        /// El arte que llega de la TV se baja a lo más grande que se ve (la ficha en el Duo abierto) y el logo, a su ancho.
        static let artMaxPoints: CGFloat = 1400   // el fondo a lo ancho del Duo abierto, sin achicarlo de más (1 dic 2026)
        /// Una portada en una caja chica (rejilla, tiras, la puerta de la consola): basta su ancho en el Duo abierto.
        static let boxArtPoints: CGFloat = 240
        static let logoMaxPoints: CGFloat = 220
        static let logoHeight: CGFloat = 72
        /// El logo a la derecha cuando la caja va a la izquierda (QJ-C): lo que queda del ancho de un iPhone chico.
        static let logoBesideBox: CGFloat = 180
        /// La portada de Juegos (HR1): cuántos de tus últimos se deslizan.
        static let heroCount = 3
        /// La portada de Juegos de pie en el iPhone: más alta que la de Inicio (0.78), un póster casi completo; «Jugar» queda arriba
        /// del pliegue (4 dic 2026, Fer: «el póster más grande»). Ancho entre alto.
        static let heroAspect: CGFloat = 0.64
        /// La página de una consola: lo que se baja antes de que su nombre pase a la barra (la vitrina ya salió, PC-A) y hasta
        /// cuántos juegos son «pocos» (sin orden ni filtros, en 2 columnas, PB-A).
        static let consoleTitleAfter: CGFloat = 200
        static let fewGames = 3
        /// JP-A: cuántos de la TV caben en su fila de la portada (el resto, en cada consola).
        static let tvRow = 20
        /// JF-A: las piezas con ícono de la ficha (lo mínimo de ancho de cada una y su cuadro de color).
        static let factMin: CGFloat = 150
        static let factIcon: CGFloat = 36
        /// Cuánto se achica el dato o el nombre de una pieza antes de cortarse (un renglón cada uno, QJ-B).
        static let factShrink: CGFloat = 0.75
        /// JF-A: la caja del juego sobre su fondo, en la ficha.
        /// A la izquierda (QJ-C) no debe tocar el botón de atrás: 112 pt dejan aire bajo él en el 17 Pro y en el SE (Fer, 13
        /// dic 2026: «el icono del póster más grande»; antes 80).
        static let fichaBox: CGFloat = 112
        /// La caja chica que se queda arriba junto al nombre al deslizar la ficha (Fer, 13 dic 2026: «que se quede arriba en el
        /// título cuando hagas scroll»).
        static let pinnedBox: CGFloat = 30
        /// La portada chica de cada renglón de «En tu iPhone».
        static let listCover: CGFloat = 44
        /// «Seguir jugando» en Inicio (UX2-A): lo jugado en estos últimos días.
        static let continueWithin = 14
        /// Lo apagado de un juego que todavía no corre (E6-A).
        static let unavailable = DS.Opacity.dimmed
        /// EJ-A: el círculo de estado en la esquina de una caja, el grueso de su anillo y lo más que se achica el «42» de adentro.
        static let stateRing: CGFloat = 30
        static let stateRingLine: CGFloat = 3
        static let stateRingDigitsScale: CGFloat = 0.6

        /// Los botones en pantalla (sin mando, E2-A): el tamaño de cada uno, la cruceta, la palanca y qué tan transparentes.
        static let padButton: CGFloat = 52
        static let padDpad: CGFloat = 124
        static let padStick: CGFloat = 92
        static let padShoulder = CGSize(width: 76, height: 34)
        static let padSeeThrough = 0.45
        /// La vista previa del control en Ajustes para jugar: un iPhone acostado (19.5 : 9) dibujado a esta escala del de verdad
        /// (844 pt de ancho), así los botones guardan sus proporciones (`padButton`, `padDpad`, `padStick`, `padShoulder`).
        static let previewAspect: CGFloat = 19.5 / 9, previewRefWidth: CGFloat = 844
        /// El gatillo de abajo (LT/RT) es más corto que el bumper; la píldora «Orbital» y la de Start.
        static let previewPill = CGSize(width: 96, height: 30)
        /// Cuánto se achica un botón al tocarlo en la vista previa.
        static let previewPressed = DS.Press.firm
        /// Qué parte del tamaño de verdad ocupa el control en la vista previa (a escala completa se amontonaba) y cuánto se
        /// separan A B X Y para que su vidrio no se funda en uno solo.
        static let previewPadShare: CGFloat = 0.8, previewFaceSpread: CGFloat = 1.2
        /// Lo más que se achica una letra del control para caber en su botón chico.
        static let previewMinText: CGFloat = 0.6
        /// «Qué tanto se ven» en Ajustes › Juegos › Ajustes para jugar (UJ-3): de casi invisibles a sólidos, como `AjustesDeJuego.opacidad`.
        static let padOpacityRange = 0.2...1.0
        /// UJ-2: el arte que Orbital le deja a la app de consola para su telón: lo bastante para verse nítido a 240 pt, y ligero.
        static let curtainArtPixels: CGFloat = 720
        static let curtainArtQuality: CGFloat = 0.8
        /// La pausa (PX-B, 3 dic 2026): sube desde abajo hasta este ancho (en el Duo abierto y el iPad no se estira) y,
        /// acostado, va a la derecha con este ancho; el juego se hace chico a la izquierda.
        static let pauseWidth = CGFloat(PlanDePausa.anchoBarra)
        static let pauseSide = CGFloat(PlanDePausa.anchoLado)
        /// El aire de la pausa alrededor de sus controles (PZ-C, el mismo plan que `PausaOrbital`).
        static let pauseAir = CGFloat(PlanDePausa.aire)
        /// Lo alto hasta donde la pausa junta Trucos, Piel y Botones en «Más» (el Duo cerrado mide 678; el SE, 667).
        static let pauseShort = CGFloat(PlanDePausa.altoCorto)
        /// El botón de Orbital en un juego: de la orilla de la zona segura a lo que se toca (`BotonOrbitalMedida.aire`).
        static let orbitalButtonInset: CGFloat = BotonOrbitalMedida.aire
        /// El alto del botón «Seguir» de la pausa: lo que se toca 9 de cada 10 veces, grande.
        static let pauseResume = CGFloat(PlanDePausa.altoSeguir)
        /// Acostado con letra muy grande: el ícono de «Volver» en su círculo, con tope (`PlanDePausa.iconoVolver`).
        static let pauseBackGlyph = CGFloat(PlanDePausa.iconoVolver)
        /// Y cuánto se achica «Seguir» a su lado antes de cortarse (`PlanDePausa.achicarSeguir`).
        static let pauseResumeShrink = CGFloat(PlanDePausa.achicarSeguir)
        /// Con letra muy grande, lo que se achica el nombre del juego y el de cada tecla: nunca más chico que con la letra
        /// normal (`PlanDePausa.achicarNombre`).
        static let pauseNameShrink = CGFloat(PlanDePausa.achicarNombre)
        /// PV-A: el tinte del vidrio de «Seguir», el mismo de `PausaOrbital` (`PlanDePausa.tinteSeguir`: el fondo con turquesa).
        static let pauseResumeTint = Color(.sRGB, red: PlanDePausa.tinteSeguir.r, green: PlanDePausa.tinteSeguir.g,
                                           blue: PlanDePausa.tinteSeguir.b, opacity: PlanDePausa.tinteSeguir.a)
        /// MO-B: la foto de un momento (la proporción del GBA) y lo mínimo de ancho de cada una en «Tus momentos».
        static let momentAspect: CGFloat = 3.0 / 2.0
        static let momentMin: CGFloat = 76
        /// PV-A: el velo de la pausa va pegado a sus controles (`PlanDePausa.veloAntes`): de pie, empieza esto antes de ellos y
        /// llega pleno en su orilla (acostado se apaga en `pauseSideVeil`).
        static let pauseVeilLead = CGFloat(PlanDePausa.veloAntes)
        /// Acostado: el aire entre la columna y el juego congelado (además del `pauseAir` del juego), y lo que el velo se
        /// apaga más allá de la columna: justo ese hueco, así nunca oscurece la orilla del juego.
        static let pauseSideGap = CGFloat(PlanDePausa.huecoLado)
        static let pauseSideVeil = CGFloat(PlanDePausa.veloLado)
        /// Lo que tarda la pantalla en terminar de girar de un lado al otro: la pausa vuelve a ver dónde quedó la isla.
        static let pauseRotateSettle = PlanDePausa.asentarGiro
        /// PV-A: lo alto de la última foto dentro de la cápsula «Tus momentos»: el círculo menos su aire (`Space.s2` arriba y
        /// abajo), así la foto es concéntrica con la cápsula.
        static var momentChip: CGFloat { PlayerPanel.circle - Space.s2 * 2 }
        /// Cuánto se queda «Volviste a un momento · Deshacer» y el aviso de que se borró el más viejo.
        static let undoFor: Duration = .seconds(6)
        /// CL-C: lo más que «Jugar» espera el color del arte para la pausa de la consola (`GamePauseTint`).
        static let pauseTintWait: Duration = .milliseconds(500)
        static let momentNoticeFor: Duration = .seconds(3)
        /// Al volver a Orbital, cuánto se espera a la TV antes de irse (lo demás sigue por detrás): un vistazo, no una espera.
        static let exitSyncPeek: Duration = .milliseconds(1200)
        static let momentQuality: CGFloat = 0.8
        /// R3: hasta cuántos píxeles (el lado largo) se leen las fotos de los momentos y la de dónde te quedaste: miniaturas
        /// hechas por detrás, no la foto entera decodificada al pintar.
        static let momentThumbPixels = 480
        static let savePhotoPixels = 1600
        /// El juego de una portátil parado: su proporción (GBA 3:2) y la de cada pantalla del DS (4:3).
        static let gbaAspect: CGFloat = 3.0 / 2.0
        static let dsAspect: CGFloat = 4.0 / 3.0
        static let tvAspect: CGFloat = 16.0 / 9.0
        /// Parado, lo más que ocupa el juego del alto (las dos pantallas del DS); lo demás es para los botones.
        static let uprightGameShare: CGFloat = 0.6
        /// Cuánto se queda el aviso al salir de un juego (P23) y el de «Se ve mejor con el Duo abierto» (E5-A).
        static let outerNoticeFor: Duration = .seconds(3)
        /// PM5: cuánto se queda el aviso de «mantén Orbital para ir más rápido» (solo la primera vez).
        static let holdHintFor: Duration = .seconds(4)
        /// Sin motores todavía: lo que tarda en «traer tu partida» y cada paso de la bajada de muestra.
        /// El telón antes de abrir la app de la consola (UX1-B): lo justo para ver el arte y leer cómo va tu partida.
        static let curtain: Duration = .milliseconds(1400)   // desde «Jugar», carga incluida; con tiempo para «Cancelar» si tocaste «Jugar» sin querer
        /// El telón: la caja del juego al centro, el ancho de lo de abajo (botones y líneas) y lo difuminado del fondo.
        static let curtainCover: CGFloat = 168, curtainWidth: CGFloat = 360, curtainBlur: CGFloat = 40
        /// TR-A (Fernando, 3 dic 2026: «que sea como la TV, igual de sofisticada»): la portada en órbita al abrir un juego, con
        /// los mismos tiempos de la TV (launch-overlay.css). Una vuelta del satélite, la inclinación de la órbita, cuánto más
        /// ancha que la caja y qué tan aplastada (alto / ancho), la estela (parte de la vuelta que se ve encendida) y el satélite.
        static let launchOrbitPeriod: Double = 3.4
        static let launchOrbitTilt: Double = -24
        static let launchOrbitExtra: CGFloat = 190
        static let launchOrbitSquash: CGFloat = 0.31
        static let launchTail: Double = 0.375
        static let launchTailLine: CGFloat = 3
        static let launchSatellite: CGFloat = 10
        /// Cuántas veces el tamaño del satélite mide su brillo, en cuántos tramos se dibuja la estela y cuánto color del arte lleva.
        static let launchSatelliteGlow: CGFloat = 2.2
        static let launchTailSteps = 48
        static let launchTailTint = 0.2
        /// Quieta («Reducir movimiento»): el satélite enfrente, abajo a la derecha de la caja.
        static let launchStillTurn: Double = .pi / 4
        /// Profundidad: atrás de la caja el satélite se aleja (chico y tenue); enfrente se acerca y brilla.
        static let launchDepthScale: ClosedRange<CGFloat> = 0.7...1.15
        static let launchDepthOpacity: ClosedRange<Double> = 0.5...1
        /// Flotar: unos pocos puntos arriba y abajo, lento (sin esto, todo se ve pegado a la pantalla).
        static let launchFloat: CGFloat = 6
        static let launchFloatPeriod: Double = 4.5
        @MainActor static func launchFloatMotion(_ still: Bool) -> Animation? { still || !ThisDevice.ambientMotion ? nil : .easeInOut(duration: launchFloatPeriod).repeatForever(autoreverses: true) }
        /// El brillo del color del arte alrededor de la caja.
        static let launchGlow: CGFloat = 64, launchGlowOpacity = 0.45
        /// La barra de carga (no sabemos cuánto falta: un barrido de luz, no un porcentaje), su ancho, grueso y una pasada.
        static let launchBar = CGSize(width: 220, height: 4)
        static let launchSweep: Double = 1.6
        static let launchSweepShare: CGFloat = 0.45
        /// Sin avance en este rato: «Está tardando más de lo normal» (como la TV, a los 8 s).
        static let launchSlowAfter: Duration = .seconds(8)
        /// Listo: la caja se acerca y se va, la órbita se abre y se apaga y todo se funde a negro; la app entra en ese negro.
        static let launchReveal: Duration = .seconds(DesignTokens.Motion.tint)
        static let launchRevealScale: CGFloat = 1.06, launchRevealOrbitScale: CGFloat = 1.18
        static let launchFlashOpacity = 0.22
        /// La entrada al juego (11 dic 2026, Fer: «superpule las animaciones de entrada y salida»): el juego aparece en el
        /// negro del telón y se asienta desde un poco más grande; al volver a Orbital, se aleja un poco y se funde a negro.
        static let enterFromScale: CGFloat = 1.04, leaveToScale: CGFloat = 0.94
        /// El destello llega a lo más en este rato y luego se apaga.
        static let launchFlashPeak: Duration = .milliseconds(240)
        /// Al volver de jugar: cada cuánto se revisa si tu avance ya llegó a la TV y hasta cuándo.
        static let returnCheckEvery: Duration = .seconds(2), returnCheckFor: Duration = .seconds(90)
        /// La app de consola todavía manda tu avance del juego anterior: el telón espera hasta esto antes de pedirle otro
        /// (revisión del 15 dic 2026: el siguiente juego la cerraba a media subida). Después se abre igual.
        static let savingWaitFor: Duration = .seconds(20)
        /// El juego que pediste con otro abierto en su app de consola se abre al cerrarse el otro, si pasa antes de esto.
        static let askedKeepFor: TimeInterval = 10 * 60
        /// Al volver a Orbital: lo que se espera por si llegó `orbital-ios://pausa` (la pausa gana al «volviste de jugar»).
        static let pauseURLGrace: Duration = .milliseconds(400)
        /// Cada cuánto la ficha relee cómo va una bajada (lo escribe quien baja en el llavero).
        static let downloadPoll: Duration = .seconds(1)
        /// Cada cuánto se le pregunta a la TV cómo va lo que tu Mac prepara (Switch, ES-A): la Mac avisa por pasos de minutos.
        static let prepPoll: Duration = .seconds(3)
        /// La velocidad de una bajada: lo que avanzó entre lecturas separadas al menos esto (s), y cuánto pesa la última.
        static let speedSample: TimeInterval = 0.8
        static let speedSmoothing: Double = 0.35
        /// CD-B: cuánto se espera a que terminen otros antes del aviso (uno solo para varios) y cada cuánto se revisa si ya
        /// saliste del reproductor.
        static let readyGather: Duration = .milliseconds(1500)
        /// En la ficha: cuánto se queda la palomita, de qué tamaño (sobre la de «Visto») y cuánto sube el arte.
        static let readyCelebration: Duration = .milliseconds(1800)
        static let readyMarkScale: CGFloat = 2.5
        static let readyLift: CGFloat = 1.03
        /// JT-B: cuánto se lee «No se pudo activar el modo rápido; abriendo como antes» antes de abrir por StikDebug.
        static let rapidFallbackNotice: Duration = .milliseconds(2500)
        /// Cada cuánto se revisa si Orbital ya volvió al frente para poder abrir otra app.
        static let backInFrontPoll: Duration = .milliseconds(300)
        static let demoLaunch: Duration = .milliseconds(1500), demoDownloadStep: Duration = .milliseconds(500)
    }
}

extension GCColor {
    /// La luz del mando (DualSense, DualShock) con un color de la app: el del arte del juego o el acento.
    convenience init(luz color: UIColor) {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        color.getRed(&r, green: &g, blue: &b, alpha: &a)
        self.init(red: Float(r), green: Float(g), blue: Float(b))
    }
}

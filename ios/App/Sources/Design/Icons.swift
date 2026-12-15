import SwiftUI
import OrbitalCore

/// Los íconos propios de Orbital (los mismos de la TV: orbital/web/js/core/icons.js, copiados al catálogo por
/// scripts/list_icons.mjs). Regla de íconos del iPhone: las secciones no llevan ícono (el color lo pone el arte); los
/// renglones de ajustes usan símbolos del sistema en su color; los controles, símbolos del sistema en blanco. Los propios
/// quedan solo como marca (la pestaña «Para ti»).
enum OrbitalIcon: String, CaseIterable {
    case spark, watching, library, bookmark, series, calendar, list, addon, trend, flame, chart, fresh, trophy

    /// Su nombre en el catálogo (para `Tab(_:image:)`).
    var asset: String { "Icons/" + rawValue }
}

extension Image {
    /// Un símbolo de `DS.Symbol`: los propios del catálogo de la app (la dona, la TV con palomita) o los del sistema.
    init(ds name: String) { self = Self.ownSymbols.contains(name) ? Image(name) : Image(systemName: name) }
    private static let ownSymbols: Set<String> = ["simpsons.donut", "tv.checkmark"]
}

/// Los símbolos del sistema que dicen lo mismo en toda la app: uno por idea, para que no cambie de pantalla a pantalla.
extension DS {
    enum Symbol {
        /// Lo que falta: sin arte, una película o serie enseña la cinta; un juego, el control (30 nov 2026).
        static let missingTitle = "film", missingGame = "gamecontroller"
        /// Lo que la app hace sola («Descarga inteligente»): dos flechas en círculo (Fernando, 2 nov 2026, J1). Nunca la chispa,
        /// que es el ícono típico de la IA.
        static let automatic = "arrow.triangle.2.circlepath"
        /// Seguir una descarga en pausa: la flecha hacia abajo, siempre con «Seguir» debajo (`DownloadRingButton`).
        static let resumeDownload = "arrow.down"
        /// PT5 (Fernando, 4 nov 2026): todo lo de Real-Debrid (pedir a la nube, bajando en la nube, tus pedidos) es la nube con
        /// flecha; la flecha en círculo es solo «Descargar» a este aparato. Los estados de un pedido: `DebridRequestWords.Icon`.
        static let cloud = DebridRequestWords.Icon.cloud
        static let cloudFill = DebridRequestWords.Icon.cloud + ".fill"
        static let download = "arrow.down.circle"
        /// Un juego que ya se juega en este iPhone (su caja, su consola, la lista «En tu iPhone» y la tarjeta «En el iPhone» de
        /// su ficha): el iPhone con palomita (JL-B, 15 dic 2026; antes la palomita en círculo, que es «Vista»).
        static let onPhone = "iphone.badge.checkmark"
        /// JP-1A (Fer, 15 dic 2026): tu partida al día con la TV es la TV con palomita, un símbolo propio
        /// (`scripts/tv_check_symbol.py`: SF Symbols no trae una pantalla con palomita); se dibuja con `Image(ds:)`. Nunca la
        /// palomita en círculo, que es «Vista», ni las flechas en círculo, que son `automatic`.
        static let syncedWithTV = "tv.checkmark"
        /// Los demás estados de tu partida con la TV, uno por estado (`GameItem.Save.symbol`): va a la TV al volver a casa, no se
        /// pudo mandar, la consola no comparte, hay que elegir, llega la de la TV, aún no se junta y el juego no ha guardado.
        /// Alerta el ámbar junto con la forma (triángulo, signo, flechas encontradas), nunca el color solo.
        static let saveGoesHome = "house", saveNotSent = "exclamationmark.triangle", saveNotShared = "tv.slash"
        static let saveChoose = "arrow.left.arrow.right.circle", saveFromTV = "arrow.down.to.line", saveNotYet = "circle.dashed"
        static let saveNothing = "exclamationmark.circle"
        /// «La otra no se borra»: el escudo con palomita, arriba de «¿Con cuál sigues?».
        static let keptApart = "checkmark.shield"
        /// Revisión 2 del 11 nov: un ícono por idea, con su tabla en `docs/ios-interfaz.md` § «Íconos» (DesignTests la cuida).
        /// Guardar en una lista: el marcador, relleno cuando ya está en alguna.
        static let save = "bookmark", saved = "bookmark.fill"
        /// VR-A (Fernando, 9 dic 2026): el más es solo «Nueva lista…»; guardar el momento de un juego es su propio ícono (nunca el
        /// marcador de las listas).
        static let newList = "plus", saveState = "square.and.arrow.down"
        /// Quitar de una lista (no borra nada): el menos en círculo. La basura es solo borrar de verdad.
        static let removeFromList = "minus.circle"
        /// Más detalle técnico, escondido detrás de la ⓘ.
        static let info = "info.circle"
        /// Saltar segundos en lo que se reproduce (solo eso: nunca para moverse en una fila).
        static let skipBack = "gobackward.10", skipForward = "goforward.10"
        /// Saltar 5 en la fila de la TV (el control).
        static let rowBack = "arrow.left.square", rowForward = "arrow.right.square"
        /// El teclado del control: tocarlo lo muestra (`keyboardShow`) y, arriba, lo oculta (`keyboardHide`). Un solo botón (14 dic 2026).
        static let keyboardShow = "keyboard", keyboardHide = "keyboard.chevron.compact.down"
        /// Hecho (lo que llegó a la TV, lo que ya viste): la palomita, nunca el carácter «✓».
        static let done = "checkmark"
        /// PT10: cancelar un pedido en camino (⊗) y quitar de tu Real-Debrid lo que ya terminó (basura).
        static let cancelRequest = DebridRequestWords.Icon.cancel
        static let removeRequest = DebridRequestWords.Icon.remove
        /// Aprende (Ajustes, la portada de Aprende): el birrete. Antes era el destello, que es de Explorar (AJ-A, 20 nov 2026).
        static let learn = "graduationcap"
        /// La versión recomendada (el destello): solo eso. La leyenda de «Versión» lo explica la primera vez.
        static let recommended = "sparkles"
        /// Lista al instante (ya está en la nube): el rayo, solo eso.
        static let instant = "bolt.fill"
        /// «¿Otro título?»: el nombre de la versión dice otro año. Una vez explicado arriba de la lista, en cada renglón solo el ícono.
        static let otherTitle = "questionmark.circle"
        /// Cambiar de versión para oír ese idioma (el panel de audio del reproductor): antes «↻» como letra.
        static let switchVersion = "arrow.triangle.swap"
        /// La que estás viendo (una lista de secciones): antes «✓» como letra.
        static let current = "checkmark"
        /// «Audio y subtítulos» del reproductor (S1, 11 nov 2026): un ícono por renglón. Apagados es la burbuja vacía, la misma
        /// del botón de subtítulos con ellos apagados.
        static let subtitlesOff = "character.bubble", otherLanguage = "magnifyingglass", offline = "wifi.slash"
        static let subtitleSync = "timer", syncWithLine = "text.line.first.and.arrowtriangle.forward", resetDelay = "0.circle"
        /// SU-A: «Acomodar solo» (oír la película y poner los subtítulos a tiempo).
        static let autoSync = "waveform"
        static let subtitleSize = "textformat.size", audioTrack = "speaker.wave.2", videoVersion = "square.stack"
        /// Las versiones de subtítulos para sordos y las de solo lo que no se entiende (forzados): ícono y palabra.
        static let hearingImpaired = "ear", forcedSubtitles = "quote.bubble", subtitleVersion = "captions.bubble"
        /// Los botones de los controles de otras consolas, en el acompañante (antes ✕ ○ □ △ ☰ ⧉ como letras).
        static let padCross = "xmark", padCircle = "circle", padSquare = "square", padTriangle = "triangle"
        static let padMenu = "line.3.horizontal", padView = "rectangle.on.rectangle"
        /// F1 (Fernando, 12 nov 2026): marcar como visto (el mosaico «Vista» de la ficha), relleno y en verde cuando ya lo viste.
        static let watched = "checkmark.circle", watchedFill = "checkmark.circle.fill"
        /// R1: volver a empezar lo que ibas viendo («Desde el principio», el botón redondo junto al avance). Su propio ícono, la
        /// flecha a la orilla (20 nov 2026, como la TV): la flecha en círculo es solo «otra vez» y deshacer es la flecha en U.
        static let restart = "backward.end"   // «Desde el principio», como en los reproductores: la flecha a la orilla se leía como «atrás» (11 dic 2026)
        /// «Tu nota»: escribir una (con el más) o la que ya escribiste (botón redondo al final de «Tu calificación»).
        static let addNote = "note.text.badge.plus", note = "note.text"
        /// Calificar (con estrellas): «Calificar la temporada» en el menú de «Vista».
        static let rate = "star"
        /// El dado es solo «Decide por mí», el sorteo (DE1, 13 nov 2026: antes también «Temporadas» de la dona y «Repartido por
        /// décadas»). Las temporadas de la dona son una pila con ▶; repartir por épocas, la línea del tiempo.
        static let decideTrio = "rectangle.split.3x1", decideDeck = "rectangle.portrait.on.rectangle.portrait.angled"
        /// Los filtros de «Decide por mí» (cada uno con su tinte, `DS.DecideLive`): la duración, el ánimo, la calificación (la
        /// misma estrella de calificar) y «Afinar»; y «Barajar» los tres carteles.
        static let filterTime = "clock", filterMood = "face.smiling", filterRating = rate, refine = "slider.horizontal.3", shuffle = "shuffle"
        /// Ordenar (↕, a la izquierda del renglón de una lista) y «Ordenar y filtrar» en la barra de arriba (⊜; lleno si hay algo
        /// puesto). Los usan solo `SortMenuLabel` y `ListFilterGlyph`: ordenar y filtrar se ven igual en toda la app.
        static let sort = "arrow.up.arrow.down", sortFilter = "line.3.horizontal.decrease.circle", sortFilterOn = "line.3.horizontal.decrease.circle.fill"
        /// Las tres salidas de una carta del mazo, en el botón y en su sello: Paso, Guardar y «Para hoy». «Paso» es el pulgar
        /// abajo (OI-8, 20 nov 2026: la ✕ es solo cerrar), «Guardar» el marcador de guardar (♥ es solo favoritos) y «Para hoy»
        /// la tachuela (★ es solo calificar), como en la TV.
        static let matchPass = "hand.thumbsdown.fill", matchKeep = saved, matchTonight = "pin.fill"
        static let decide = "dice", channelSeasons = "rectangle.stack.badge.play", simpsonsDonut = "simpsons.donut", spreadDecades = "calendar.day.timeline.left"
        /// MO1 (Fernando, 13 nov 2026): el mosaico, la cuadrícula de 3×3, solo para él (su puerta en la portada de Explorar).
        /// «Lo que ves» lleva sus barras (antes la misma cuadrícula, rellena) y «Todo» del selector su 2×2 (`KindGlyph.all`).
        static let mosaic = "square.grid.3x3", whatYouWatch = "chart.bar.xaxis"
        /// «Toda la serie» al descargar: las temporadas apiladas (antes la cuadrícula del mosaico).
        static let wholeSeries = "square.stack.3d.up"
        /// Cerrar lo que ocupa toda la pantalla y regresar (el mosaico en el iPad y la Mac, F1; el panel de una ficha).
        static let close = "xmark"
        /// «¿Para el resto de la serie también?» (13 nov 2026): «Sí, desde aquí» (de este episodio en adelante) y «Solo este
        /// episodio» (uno nada más).
        static let fromHereOn = "arrow.right.circle", onlyThisOne = "1.circle"
        /// OI-8 (auditoría del 20 nov 2026): la ✕ es solo cerrar. Quitar algo (de una lista, un filtro, la búsqueda, el
        /// recordatorio de calificar) es el menos; salir (del video en la TV, del reproductor) es la puerta con la flecha.
        /// Quitar todos los filtros del filtro avanzado (LF-A, 15 dic 2026): volver a empezar.
        static let clearFilters = "eraser"   // borrar lo puesto; las flechas en círculo ya son «otra vez» y «deshacer»
        static let remove = "minus", leave = "rectangle.portrait.and.arrow.right"
        /// «¿Sigues viendo?» › «Salir»: dice «Salir», así que lleva la puerta (la ✕ de la barra dice «Cerrar»).
        static let leavePlayer = leave
    }
}

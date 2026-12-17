import SwiftUI
import OrbitalModels

/// Lo que solo pinta la raíz de la app: el reproductor a pantalla completa, los avisos y lo que se pide abrir.
@MainActor
/// `@Observable`: cada vista se vuelve a pintar solo con lo que lee (el aviso no redibuja el reproductor).
@Observable
final class AppUI {
    /// «Viendo en la TV» va junto a la barra minimizada (al desplazar) y no encima de ella: la pastilla de calificar baja.
    var tvAccessoryInline = false
    /// Sube cada vez que regresas a la app después de un rato fuera (la misma regla que refresca Inicio): la pantalla que
    /// dejaste abierta (Explorar, una ficha) se pone al día y no enseña lo de antes (Fernando, 2 nov 2026: «cuando sales y
    /// regresas te muestra una pantalla no actualizada del último lugar donde dejaste la app»).
    var returnedToApp = 0
    var playing: PlayRequest?
    /// La tarjeta de la que nace el reproductor (la pone quien toca «Ver»); se olvida al cerrarlo, ya que regresó a ella.
    var playerSource: PlayerZoomID?
    var pendingTitle: TitleRoute? { didSet { if pendingTitle != nil { cancelDownloadReturn() } } }
    var askFinished: PlayRequest?
    var handoff: AppEnvironment.TVHandoff?
    /// Lo que se está mandando a tu Orbital (su `metaID`): el botón de la tele gira y no se manda dos veces.
    var sendingToTV: String?
    /// Lo que flota sobre la barra de pestañas en la pantalla de ahora (el pie del mosaico): los avisos suben eso para
    /// no taparlo.
    var noticeLift: CGFloat = 0
    /// Explorar con el mosaico a pantalla completa en el iPhone: sin barra de pestañas (solo «atrás»).
    var mosaicFullScreen = false
    /// Hasta dónde llega lo de abajo de la pestaña de ahora (la barra de pestañas y el accesorio «Viendo en la TV» o «Jugando
    /// en la consola»), medido desde la orilla de abajo de la ventana. 0 antes de medir.
    var barsTop: CGFloat = 0
    /// Una pantalla encima de todo (el mazo de «¿Qué vemos hoy?») pinta los avisos ella misma: la raíz no los repite (vibraría
    /// dos veces y VoiceOver los leería dos veces).
    var coverShowsNotices = false
    var openTab: Int? { didSet { if openTab != nil { cancelDownloadReturn() } } }
    /// T10-1 B: lo que Buscar escribe al abrirse (el nombre de un puesto del Top 10 que no se pudo abrir).
    var searchText: String?
    /// Un aviso de descargas, «Ver en Descargas» o «Tus pedidos»: Biblioteca abre en su parte «Descargas» (no donde la dejaste).
    var showDownloads = false
    /// Tocaste el aviso «Ya está…» o «Sigue sin bajar» de un pedido a Real-Debrid: Biblioteca › Descargas abre con la hoja de
    /// ese pedido (su huella).
    var openCloudRequest: String?
    /// N1: una descarga que empezó: su póster vuela a la pestaña Biblioteca (`DownloadFlightLayer`).
    var downloadFlight: DownloadFlight?
    /// Dónde está la pestaña Biblioteca en la ventana de la Mac (en la cápsula de arriba): ahí aterriza el póster de
    /// `downloadFlight`. nil fuera de la Mac (va a la barra de abajo). Sin observar: cambia al acomodar la ventana.
    @ObservationIgnored var libraryTabCenter: CGPoint?
    /// «Otra fecha» del aviso de «Vista» (gestor ola 3): la vista que se acaba de marcar y que pasa a otro día.
    var redate: RedateRequest?
    /// Biblioteca › Descargas está a la vista: la marca de la pestaña no sale (ya lo estás viendo).
    var seeingDownloads = false
    /// Lo que mide «¿Qué tal…?» flotando sobre la barra (0 si no está): Guardado le aparta ese lugar abajo (GD2).
    var ratingReminderHeight: CGFloat = 0
    /// Explorar solicita recoger el aviso sin descartar la calificación pendiente.
    var ratingTuckRequest = 0
    /// Cuántas barras de abajo están a la vista (elegir varios, «Siguiente» de una colección): mientras, «¿Qué tal…?» se aparta.
    var bottomBars = 0
    /// El Centro de control pidió el control de tu Orbital.
    var openRemote = false { didSet { if openRemote { cancelDownloadReturn() } } }
    @ObservationIgnored var remotePlaybackTarget: String?
    /// El regreso sin URL de iOS es una alternativa de último recurso. Una ruta explícita gana aunque ya se consumió.
    @ObservationIgnored var downloadReturn: Task<Void, Never>?
    @ObservationIgnored var mayReturnToDownloads = false
    @ObservationIgnored var remotePresented = false
    func cancelDownloadReturn() {
        mayReturnToDownloads = false
        downloadReturn?.cancel()
        downloadReturn = nil
    }
    func beginBackgroundReturn() {
        cancelDownloadReturn()
        mayReturnToDownloads = !remotePresented && !openRemote
    }
    /// V9: lo que hacen el botón del control de Inicio y abrir una ficha en el panel (iPad, Mac), por ventana (`window`). Las
    /// pone la raíz de cada ventana; el entorno solo lleva datos (`RemoteOpener`, `TitlePanelOpener`), así no se vuelve a
    /// pintar quien lo lee con cada pasada de la raíz.
    @ObservationIgnored var remoteButtons: [Int: () -> Void] = [:]
    @ObservationIgnored var titlePanels: [Int: (TitleRoute, CGRect?) -> Void] = [:]
    @ObservationIgnored private var lastWindow = 0
    /// Un número para cada ventana (lo guarda su raíz en un `@State`).
    func newWindow() -> Int { lastWindow += 1; return lastWindow }
    /// El Centro de control pidió «Un Simpson al azar»: Inicio abre la ruleta.
    var openSimpsons = false
    /// La ruleta de «Un Simpson al azar» a la vista. La abre la raíz, como el reproductor, y no Inicio: lo que abre una pestaña
    /// iOS lo arma de nuevo al mandar la app a segundo plano (iPhone Duo, iOS 27.2), y la ruleta nueva giraba otra vez y
    /// ponía otro episodio (Fer, 8 dic 2026: «cada vez que salgo de la app y regreso, cambia de episodio»).
    var rollingSimpsons = false
    /// De dónde sale la tele (la dona de Inicio) y sobre qué fondo: los pone Inicio al abrirla.
    @ObservationIgnored var simpsonsZoom: Namespace.ID?
    @ObservationIgnored var simpsonsTint: ArtColors?
    /// Abrir Ajustes (desde un aviso, como «Tu sesión de Trakt se cerró · Conectar»).
    var openSettings = false
    /// Una ficha que pidió una pantalla (`openingTitles`): la raíz la pone encima de la pila de la pestaña y la apaga.
    var pushTitle: TitleRoute?
    /// Abrir Ajustes › Tus idiomas (N4-A; la historia «Tus idiomas» de la guía termina aquí). Se apaga sola al abrirla.
    var openLanguages = false
    /// Una lección abierta desde Ajustes › Aprende terminó con un botón de Ajustes: Aprende se cierra (queda el Ajustes de
    /// abajo) y, si era «Ordenar mis idiomas», ese Ajustes abre Tus idiomas.
    var backToSettings: LearnStory.Destination?
    /// El Ajustes que ya está abierto abre Tus idiomas (sin poner otro Ajustes encima, como `openLanguages`).
    var languagesHere = false
    /// La guía de la primera vez a la vista (al abrir la primera vez, o desde Ajustes › Aprende Orbital).
    var showingGuide = false
    /// La guía de práctica (Aprende › «Ver la guía otra vez»): la misma guía, sin tocar tus cuentas ni tus ajustes.
    var practiceGuide = false
    /// Una lección de Aprende a pantalla completa (y en qué pantalla empieza), desde Ajustes, un aviso o un «?».
    var openLesson: LessonRoute?
    /// Abrir la búsqueda avanzada (el botón final de su historia).
    var openAdvancedFilter = false
    /// «Atrás» de la barra de menús (⌘[): regresa una pantalla en la pestaña que ves.
    var goBack = false
    /// Tocaste «Buscar» estando ya en Buscar: se abre el campo con el teclado listo.
    var focusSearch = false
    /// La entrada de la app está a la vista (el logotipo de Inicio espera escondido a que llegue el de la entrada).
    var splashing = false
    /// Dónde está el logotipo de Inicio en la pantalla, si se ve: ahí termina la entrada.
    var homeLogoFrame: CGRect?
    /// Qué partes lleva ese logotipo (sin el planeta en un iPhone angosto): la entrada aterriza esas y las demás se desvanecen.
    var homeLogoParts = LogoParts.full
    /// Inicio ya pidió lo suyo una vez (con o sin contenido): la entrada abre el fondo solo entonces.
    var homeReady = false
    /// La entrada ya se vio en este arranque: el logotipo de Inicio no repite la suya (anillo y luna) al aparecer.
    var brandEntered = false
    /// La entrada tapa Inicio con su fondo opaco (de que arranca hasta que el logotipo despega): Inicio no se pinta debajo.
    /// Pintarlo ahí, sin que nadie lo viera, le quitaba cuadros a la pose (EN-A, 15 dic 2026).
    var splashCovers = false
}

/// La vista recién marcada que pasa a otro día (gestor ola 3).
struct RedateRequest: Identifiable, Equatable {
    var kind: String
    var videoID: String
    var at: Date
    var id: String { "\(videoID)@\(at.timeIntervalSince1970)" }
}

/// La lección abierta (para `fullScreenCover(item:)`): cuál y en qué pantalla empieza.
struct LessonRoute: Identifiable, Equatable {
    let id: String
    var step = 0
    /// Se abrió desde Ajustes › Aprende: su botón final («Conectar Trakt», «Ordenar mis idiomas»…) regresa a ese Ajustes en
    /// vez de poner otro encima (revisión del 30 nov 2026).
    var inSettings = false
}

extension AppUI {
    /// Lo que abría una historia vieja (un aviso, la ficha sin nube) abre su lección; si ya no tiene (los gestos), nada.
    func openLesson(forStory story: String) {
        guard let found = LearnModel.lesson(forStory: story) else { return }
        openLesson = LessonRoute(id: found.id, step: found.step)
    }
}

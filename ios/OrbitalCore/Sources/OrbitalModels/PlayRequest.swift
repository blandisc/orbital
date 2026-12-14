import Foundation
import OrbitalCore
import os

/// Lo que se pide reproducir y lo que el reproductor anuncia: la petición, «Siguiente», los avisos, el audio de otra versión y el episodio local.

/// Qué se va a reproducir. `originalTitle` es el nombre de Cinemeta (lo que se guarda en Stremio);
/// `displayTitle` es el de tu idioma (lo que se muestra).
public struct PlayRequest: Sendable {
    public var kind: String
    public var metaID: String
    public var videoID: String
    public var originalTitle: String
    public var displayTitle: String
    public var episodeLabel: String
    public var poster: String?
    public var year: String?
    public var meta: JSON?                 // la ficha original: de ahí salen el siguiente episodio y las duraciones
    public var fromStart = false
    /// El segundo exacto donde empezar («Seguir en el iPhone» desde la TV); sin él, donde te quedaste.
    public var startPosition: Double?
    public var localFile: URL?             // una descarga: se reproduce sin red
    public var localSubtitles: [URL] = []
    /// Lo que se sabe de los subtítulos guardados con la descarga (fuente, copia, si es para sordos), para nombrarlos.
    public var savedSubtitles: [SavedSubtitle] = []
    public var binge: String?              // el grupo de la fuente anterior (misma calidad e idioma)
    public var sourceIndex: Int?           // una fuente elegida en la lista
    /// La huella de esa fuente (`Source.key`): la lista del reproductor puede venir en otro orden que la de la ficha, y
    /// el mismo número sería otra versión. Si está, manda sobre `sourceIndex`.
    public var sourceKey: String?
    public var audioLanguage: String?      // el idioma que elegiste para solo esta vez («es-419», «en»…); manda sobre la serie
    /// Desde Mi media: primero tu copia de OneDrive (también para el siguiente episodio); si falla, Real-Debrid.
    public var ownCopy = false
    /// La copia de tu OneDrive que elegiste en Mi media (su número es de tu OneDrive). Aparte de `sourceIndex`, que es de la
    /// lista de Real-Debrid: al caer a Real-Debrid, ese número abría otra copia tuya al volver a probar la propia.
    public var ownIndex: Int?
    /// Empieza en vertical (la ruleta de Los Simpson: la tele ya está de pie); girar el teléfono lo acuesta igual.
    public var startPortrait = false
    /// Un canal de Inicio o la ruleta de Los Simpson (V2, Fernando, 13 nov 2026): el canal no desordena tu serie, pero lo que
    /// dejaste a medias siempre se puede retomar. A medias, sale en «Seguir viendo» y en el «Continuar» de la ficha; terminado,
    /// queda visto (aquí y en Trakt) sin mover el siguiente de la serie ni dejar un «siguiente episodio». Trakt recibe su avance
    /// como cualquier otro. Lo que sigue al terminar hereda lo mismo. Ver `LibraryEntry+Channel.swift`.
    public var offTheRecord = false

    public init(kind: String, metaID: String, videoID: String, originalTitle: String, displayTitle: String, episodeLabel: String = "", poster: String? = nil,
                year: String? = nil, meta: JSON? = nil, fromStart: Bool = false, localFile: URL? = nil, localSubtitles: [URL] = [], savedSubtitles: [SavedSubtitle] = [], binge: String? = nil, sourceIndex: Int? = nil) {
        self.kind = kind; self.metaID = metaID; self.videoID = videoID; self.originalTitle = originalTitle; self.displayTitle = displayTitle
        self.episodeLabel = episodeLabel; self.poster = poster; self.year = year; self.meta = meta; self.fromStart = fromStart
        self.localFile = localFile; self.localSubtitles = localSubtitles; self.savedSubtitles = savedSubtitles; self.binge = binge; self.sourceIndex = sourceIndex
    }
}

public struct UpNext: Sendable, Equatable {
    public var videoID: String
    public var label: String           // «T2 · E6»
    public var title: String
    public var secondsLeft: Int
    /// La imagen del episodio (Cinemeta), si la trae.
    public var thumbnail: String? = nil
    /// Real-Debrid lo está bajando (R8): cuánto lleva. Entonces la tarjeta no cuenta hacia atrás: dice «Real-Debrid lo está
    /// bajando · 63 %» con «Avisarme» y «Ver créditos».
    public var downloading: Int? = nil
}

public enum PlayerNotice: Sendable, Equatable {
    /// «Probando otra versión (2 de 3)»: `attempt` es el intento que empieza; `of`, cuántos habrá (solo las que arrancan al
    /// instante, hasta `PlaybackRules.maxSourceRetries + 1`).
    case triedAnotherSource(attempt: Int, of: Int)
    case audioNotInYourLanguage
    /// Esta versión no trae el idioma que quieres (o no su variante: latino) y otra sí: se ofrece cambiar sin perder el punto.
    /// `language` es el código que quieres («es-419»); `have`, lo que trae esta («en», «es-ES»).
    case otherVersionHasYourLanguage(language: String, have: [String], sourceIndex: Int)
    /// Quieres latino y la pista solo dice «español» (puede ser latino o castellano): «No dice si es latino», sin botón (LA1).
    /// Un aviso de idioma no afirma lo que la pista no dice.
    case spanishUnspecified
    /// La versión que elegiste no abrió: se volvió a la que veías, en el mismo segundo.
    case switchFailedBack
    /// SL-1: esta versión se traba seguido y se cambia sola por otra en tu idioma, en el mismo segundo: «Busco otra versión
    /// más rápida» (como el «Cargando» de la TV).
    case lookingForFasterVersion
    /// Real-Debrid aún no tiene esa versión (mandó su video corto de «descargando» en lugar de la película).
    case notReadyOnRealDebrid
    /// Ninguna versión en tu idioma arranca al instante (va la mejor que hay), pero tu idioma existe para pedirlo a la nube
    /// (13 nov, la ruleta de Los Simpson): «No está en latino al instante» con «Versión», donde se pide.
    case yoursOnlyByRequest(language: String)
    /// Un subtítulo de la API de OpenSubtitles no se pudo bajar (sin cuenta, sin cuota de hoy o sin respuesta).
    case openSubtitles(String)
    /// SU-A (como ST2 en la TV): el subtítulo de internet iba corrido y se puso a tiempo solo: «Subtítulos ajustados a tu copia
    /// (+2,5 s)». El valor es lo que se movió.
    case subtitlesAdjusted(Double)
}

/// Un idioma de audio que solo trae otra versión (otro archivo): a cuál iría y qué tan seguro es que lo trae.
public struct OtherVersionAudio: Sendable, Equatable, Identifiable {
    public let code: String          // «es-419»
    public let sourceIndex: Int
    public let quality: String       // «1080p» (vacío si no se sabe)
    public let instant: Bool         // ya está en Real-Debrid
    /// Comprobado, o lo dice el nombre o el sitio. Si no (se supone por el original, o no se sabe): «tal vez».
    public let sure: Bool
    public var id: String { code }
}

/// El siguiente episodio ya descargado (para seguir viendo sin conexión).
public struct LocalEpisode: Sendable, Equatable {
    public var file: URL
    public var subtitles: [URL]
    public var saved: [SavedSubtitle]
    public init(file: URL, subtitles: [URL] = [], saved: [SavedSubtitle] = []) { self.file = file; self.subtitles = subtitles; self.saved = saved }
}

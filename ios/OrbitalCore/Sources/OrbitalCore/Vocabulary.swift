import Foundation

/// El vocabulario de la consola, una sola vez para el iPhone: los mismos resultados que `orbital/foryou.py` (`runtime_text`) y
/// `orbital/watch.py` (`time_left`), el saludo de `core/home.js` y la línea de datos de `factLine` / `detail-panel.js`.
/// Solo devuelve textos neutros; poner «Película» o «quedan» en el idioma de la app es cosa de la interfaz.
public enum Vocabulary {
    /// Horas y minutos que quedan al dividir una cantidad de minutos.
    public static func hoursAndMinutes(_ minutes: Int) -> (hours: Int, minutes: Int) { (minutes / 60, minutes % 60) }

    /// «45 min», «1 h 45 min», «2 h» (nil si no hay duración): como `runtime_text` de la consola.
    public static func runtimeText(minutes: Int?) -> String? {
        guard let minutes, minutes > 0 else { return nil }
        let (h, m) = hoursAndMinutes(minutes)
        return h > 0 && m > 0 ? "\(h) h \(m) min" : h > 0 ? "\(h) h" : "\(m) min"
    }

    /// Minutos enteros que faltan (0 si falta menos de uno).
    public static func minutesLeft(seconds: Double) -> Int { max(0, Int(seconds / 60)) }

    /// «quedan 11 min» / «quedan 1 h 40 min» (vacío si falta menos de un minuto): como `time_left` de la consola.
    public static func timeLeft(seconds: Double) -> String {
        let minutes = minutesLeft(seconds: seconds)
        guard minutes >= 1 else { return "" }
        let (h, m) = hoursAndMinutes(minutes)
        return h > 0 && m > 0 ? "quedan \(h) h \(m) min" : h > 0 ? "quedan \(h) h" : "quedan \(m) min"
    }

    /// A qué hora acabarías si empiezas ahora (redondeado al minuto siguiente: nunca promete terminar antes).
    public static func endTime(minutesLeft: Int, now: Date) -> Date {
        let end = now.addingTimeInterval(Double(max(0, minutesLeft)) * 60)
        let seconds = end.timeIntervalSinceReferenceDate
        return Date(timeIntervalSinceReferenceDate: (seconds / 60).rounded(.up) * 60)
    }

    /// Los datos que hay, unidos con « · » (nunca un punto colgando): `factLine` de la TV.
    public static func factLine(_ parts: [String?]) -> String { parts.compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ") }

    /// La línea de datos de una sugerencia, del más completo al más corto («Película · 2026 · 1 h 45 min», «Película · 1 h 45 min»,
    /// «Película»): si no cabe, se quita el año y luego la duración, nunca se corta un número a medias. `kind` ya viene en el
    /// idioma de la app; `next` es «T2 · E5» si la serie sigue en un episodio.
    public static func factVariants(kind: String, year: Int?, runtime: Int?, next: String?) -> [String] {
        if let next { return [factLine([kind, next]), kind] }
        let time = runtimeText(minutes: runtime)
        var out: [String] = []
        if let year, let time { out.append(factLine([kind, String(year), time])) }
        if let time { out.append(factLine([kind, time])) }
        else if let year { out.append(factLine([kind, String(year)])) }
        return out + [kind]
    }

    /// Hasta cuatro datos de la ficha, en el orden de `detail-panel.js`: año · género · duración · calificación.
    public static func titleFacts(year: String, genres: [String], runtime: String, rating: String) -> [String] {
        let genre = genres.prefix(2).joined(separator: ", ")
        return [year, genre, runtime, rating.isEmpty ? "" : "★ \(rating)"].filter { !$0.isEmpty }
    }

    /// Géneros de Cinemeta (en inglés) en español, con la misma tabla que `genres` de `core/format.js` en la TV; los
    /// desconocidos se dejan igual. Con la clave de TMDB los géneros ya llegan traducidos y pasan sin cambio.
    /// Cinemeta los da con su nombre («Science Fiction», «Sci-Fi») y Trakt como clave en minúsculas («science-fiction»,
    /// «superhero»): antes solo se reconocían los de Cinemeta y en Para ti salía «science-fiction» tal cual.
    public static func genres(_ list: [String], language: String) -> [String] {
        list.map { genre in
            let key = genreKey(genre)
            if language.hasPrefix("es") { return spanishGenres[key] ?? genre }
            // En inglés, la clave de Trakt se escribe como nombre («science-fiction» → «Science Fiction»).
            return genre == genre.lowercased() ? key.split(separator: " ").map { $0.prefix(1).uppercased() + $0.dropFirst() }.joined(separator: " ") : genre
        }
    }

    /// «Science Fiction», «Sci-Fi», «science-fiction» → «science fiction» / «sci fi».
    static func genreKey(_ genre: String) -> String {
        genre.lowercased().replacingOccurrences(of: "-", with: " ").replacingOccurrences(of: "_", with: " ").trimmingCharacters(in: .whitespaces)
    }

    private static let spanishGenres: [String: String] = [
        "action": "Acción", "adventure": "Aventura", "animation": "Animación", "biography": "Biografía", "comedy": "Comedia",
        "crime": "Crimen", "documentary": "Documental", "drama": "Drama", "family": "Familia", "fantasy": "Fantasía",
        "history": "Historia", "horror": "Terror", "music": "Música", "musical": "Musical", "mystery": "Misterio", "romance": "Romance",
        "sci fi": "Ciencia ficción", "science fiction": "Ciencia ficción", "sport": "Deportes", "sports": "Deportes", "thriller": "Suspenso",
        "war": "Bélica", "western": "Western", "reality tv": "Reality", "reality": "Reality", "talk show": "Talk show", "game show": "Concurso",
        "news": "Noticias", "short": "Corto",
        // Los de Trakt.
        "superhero": "Superhéroes", "anime": "Anime", "suspense": "Suspenso", "holiday": "Festivo", "children": "Infantil",
        "indie": "Independiente", "mini series": "Miniserie", "soap": "Telenovela", "sporting events": "Eventos deportivos",
        "special interest": "Interés especial", "home and garden": "Hogar y jardín", "donghua": "Donghua", "fan film": "Hecha por fans",
        "war & politics": "Guerra y política", "action & adventure": "Acción y aventura", "sci fi & fantasy": "Ciencia ficción y fantasía",
        "kids": "Infantil",
    ]

    /// «Buenos días / Buenas tardes / Buenas noches» (`greeting` de `core/home.js`): de 5 a 12 h, de 12 a 20 h y el resto.
    public enum Greeting: Sendable, Equatable { case morning, afternoon, evening }
    public static func greeting(hour: Int) -> Greeting { hour >= 5 && hour < 12 ? .morning : hour >= 12 && hour < 20 ? .afternoon : .evening }

    /// Un día con su mes corto, igual en toda la app (15 dic 2026: en la misma fila salían «17 dic» y «7.ene», según lo que el
    /// sistema decidiera para cada mes): «7 ene», «17 dic»; en inglés, «Jan 7», «Dec 17». Sin puntos ni mayúsculas en español.
    public static func dayMonthShort(day: Int, month: Int, language: String) -> String {
        let english = language.hasPrefix("en")
        let names = english ? ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
                            : ["ene", "feb", "mar", "abr", "may", "jun", "jul", "ago", "sep", "oct", "nov", "dic"]
        let name = names[min(max(month, 1), 12) - 1]
        return english ? "\(name) \(day)" : "\(day) \(name)"
    }
}

/// Dónde están las imágenes de un título (metahub, igual que la TV).
public enum Artwork {
    /// La variante más ligera que aún se ve nítida a `pixels` (lado más largo): un fondo de metahub «medium» pesa
    /// ~770 KB (1920×1080) y el «small» ~19 KB (480×270); en TMDB, w780 pesa ~140 KB contra ~225 KB de w1280.
    /// Las piezas del mosaico, los estrenos y el tono del fondo se ven a menos de 600 px: con esto un Para ti pasa
    /// de ~16 MB a menos de 1 MB.
    public static func variant(_ url: String, pixels: Int) -> String {
        if pixels <= smallBackgroundPixels, url.contains("images.metahub.space/background/medium/") {
            return url.replacingOccurrences(of: "/background/medium/", with: "/background/small/")
        }
        if pixels <= 780, url.contains("image.tmdb.org/t/p/w1280/") {
            return url.replacingOccurrences(of: "/t/p/w1280/", with: "/t/p/w780/")
        }
        return url
    }

    /// El póster de una celda de cuadrícula (Buscar): el «small» de metahub (300×445, ~60 KB) en vez del «medium» (~150 KB),
    /// que además ya no se pide junto con su versión ligera. La celda mide ~115 pt (≈345 px): se ve igual y los diez primeros
    /// pósters de una búsqueda llegan en menos de la mitad del tiempo (`scripts/medir_busqueda.py posters`, 26 nov 2026).
    public static func thumbnail(_ url: String?) -> String? {
        url?.replacingOccurrences(of: "images.metahub.space/poster/medium/", with: "images.metahub.space/poster/small/")
    }

    /// Lo contrario de `variant`, para los widgets (se bajan una vez y se ven a pantalla de iPhone): el póster «large» de metahub
    /// (780×1170) en vez del «medium» (500×750), y de TMDB w780 en vez de w342 o w500, cuando se piden más pixeles de los que
    /// trae la variante de la URL. Lo demás, tal cual.
    public static func sharper(_ url: String, pixels: Int) -> String {
        if pixels > 750, url.contains("images.metahub.space/poster/medium/") || url.contains("images.metahub.space/poster/small/") {
            return url.replacingOccurrences(of: "/poster/medium/", with: "/poster/large/").replacingOccurrences(of: "/poster/small/", with: "/poster/large/")
        }
        if pixels > 600, url.contains("images.metahub.space/background/small/") {
            return url.replacingOccurrences(of: "/background/small/", with: "/background/medium/")
        }
        // El arte grande de arriba (la portada a sangre, ~2400 px en un iPhone): el de TMDB en su tamaño original; con w780 o
        // w1280 se veía estirado y suave (Fernando, 3 dic 2026: «las imágenes grandes que vienen arriba, de más alta resolución»).
        if pixels > 1280 {
            for small in ["/t/p/w342/", "/t/p/w500/", "/t/p/w780/", "/t/p/w1280/"] where url.contains("image.tmdb.org" + small) {
                return url.replacingOccurrences(of: small, with: "/t/p/original/")
            }
        }
        for small in ["/t/p/w342/", "/t/p/w500/"] where url.contains("image.tmdb.org" + small) && pixels > 500 {
            return url.replacingOccurrences(of: small, with: "/t/p/w780/")
        }
        return url
    }

    /// Una versión ligera de la misma imagen para enseñar mientras llega la buena, y su lado más largo: el fondo «medium» de
    /// metahub son 1920×1080 y ~1 MB (el «small», 480×270 y ~20 KB); el póster «medium», 500×750 y ~100 KB (el «small»,
    /// 300×450 y ~20 KB: llega en una fracción). nil si no hay una más ligera.
    public static func preview(_ url: String) -> (url: String, pixels: Int)? {
        if url.contains("images.metahub.space/background/medium/") { return (url.replacingOccurrences(of: "/background/medium/", with: "/background/small/"), 480) }
        for size in ["medium", "large"] where url.contains("images.metahub.space/poster/\(size)/") {
            return (url.replacingOccurrences(of: "/poster/\(size)/", with: "/poster/small/"), 450)
        }
        if url.contains("image.tmdb.org/t/p/original/") {
            return (url.replacingOccurrences(of: "/t/p/original/", with: "/t/p/w780/"), 780)
        }
        return nil
    }

    /// Hasta aquí alcanza el fondo «small» de metahub (480 px de ancho) sin verse borroso en una pieza.
    public static let smallBackgroundPixels = 600

    /// El logo del título; solo hay con un id de IMDb («tt…»).
    public static func logoURL(metaID: String) -> String? {
        metaID.hasPrefix("tt") ? "https://images.metahub.space/logo/medium/\(metaID)/img" : nil
    }

    /// El logo de metahub solo si el nombre que dice (`says`, el de la fuente en inglés) es el que se enseña (`shown`). Un
    /// nombre que ya llegó traducido (el Top 10 de tu país, las fichas de TMDB en tu idioma) no dice qué trae el logo: sin
    /// `says`, nil y va el nombre en letra (7 dic 2026: «The Lord of the Rings» junto a «El Señor de los Anillos»).
    /// Si no, `local` (su logo de TMDB en tu idioma o sin texto, que dice el nombre de TMDB `shown`); nil: nombre en letra.
    public static func logoURL(metaID: String, says: String?, shown: String, local: String? = nil) -> String? {
        guard let says, sameLetters(says, shown) else { return local }
        return logoURL(metaID: metaID)
    }

    /// Sin mayúsculas, acentos, espacios ni signos: «Spider-Man» y «SPIDERMAN» son el mismo letrero.
    public static func sameLetters(_ a: String, _ b: String) -> Bool { letters(a) == letters(b) }

    private static func letters(_ s: String) -> String {
        String(s.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
            .unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) }.map(Character.init))
    }
}

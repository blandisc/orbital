import Foundation
import Synchronization
import OrbitalCore

/// Textos que no pasan por `Text(...)` (SwiftUI ya usa el idioma de la app en los `Text`). Se buscan en el
/// catálogo `Localizable.xcstrings` con el idioma elegido en Ajustes, que puede ser distinto del del sistema.
enum Strings {
    static func tr(_ key: String, language: String) -> String {
        guard let bundle = bundle(language) else { return key }
        return bundle.localizedString(forKey: key, value: key, table: nil)
    }

    /// El paquete de cada idioma, buscado una sola vez (antes se buscaba en disco con cada texto).
    private static let bundles = Mutex<[String: Bundle?]>([:])
    private static func bundle(_ language: String) -> Bundle? {
        bundles.withLock { cache in
            if let hit = cache[language] { return hit }
            let found = Bundle.main.path(forResource: language, ofType: "lproj").flatMap(Bundle.init(path:))
            cache[language] = found
            return found
        }
    }

    /// Un texto que el modelo arma en español (un error, un aviso) en el idioma de la app. Los fijos son su clave; los que
    /// llevan datos («No pude marcarlo: %@», «La descarga falló (código %@).») se reconocen por la forma de su clave en el
    /// catálogo y se vuelven a armar con la traducción (y lo de adentro, también traducido si es otro de estos textos).
    static func message(_ raw: String, language: String) -> String {
        let text = humanize(raw)
        guard !language.hasPrefix("es") else { return text }
        let direct = tr(text, language: language)
        if direct != text { return direct }
        let range = NSRange(text.startIndex..., in: text)
        for form in forms(language) {
            guard let match = form.regex.firstMatch(in: text, range: range) else { continue }
            let parts = (1..<match.numberOfRanges).compactMap { Range(match.range(at: $0), in: text).map { String(text[$0]) } }
            let values: [CVarArg] = zip(form.numbers, parts).map { number, part in number ? (Int(part) ?? 0) as CVarArg : message(part, language: language) }
            return String(format: tr(form.key, language: language), arguments: values)
        }
        return text
    }

    /// Un error en el idioma de la app (F10). Las familias con tipo (red, Trakt, Real-Debrid, descargas: `UserFacingError`)
    /// se traducen por su clave y sus datos; lo demás, como siempre, por la forma de su texto (`message(_:language:)`).
    static func message(_ error: Error, language: String) -> String {
        guard let typed = error as? UserFacingError else { return message("\(error)", language: language) }
        return text(typed.userText, language: language)
    }

    /// Un `UserText` en el idioma de la app: la clave se busca directo en el catálogo y se llena con sus datos. Lo técnico (un
    /// código, un error del sistema) se vuelve antes una frase normal (`humanize`), como siempre.
    static func text(_ t: UserText, language: String) -> String {
        let spanish = t.description
        guard !t.args.isEmpty, !language.hasPrefix("es"), humanize(spanish) == spanish else { return message(spanish, language: language) }
        let values: [CVarArg] = t.args.map { arg in
            switch arg {
            case .text(let s): message(s, language: language)
            case .number(let n): n
            case .nested(let inner): text(inner, language: language)
            }
        }
        return String(format: tr(t.key, language: language), arguments: values)
    }

    /// Lo técnico no llega a la pantalla (ver `UserMessages.humanize`).
    static func humanize(_ text: String) -> String { UserMessages.humanize(text) }

    /// Cuántas letras propias necesita una clave con datos para reconocer un mensaje por su forma.
    private static let minFormLetters = 10
    private struct Form { let key: String; let regex: NSRegularExpression; let numbers: [Bool] }
    nonisolated(unsafe) private static var formCache: [String: [Form]] = [:]
    private static let formLock = NSLock()

    /// Las claves con datos del catálogo, de la más larga a la más corta (la más específica gana).
    private static func forms(_ language: String) -> [Form] {
        formLock.lock(); defer { formLock.unlock() }
        if let cached = formCache[language] { return cached }
        var forms: [Form] = []
        if let url = Bundle.main.url(forResource: "Localizable", withExtension: "strings", subdirectory: nil, localization: language),
           let table = NSDictionary(contentsOf: url) as? [String: String] {
            // Solo frases (avisos, errores): una etiqueta corta como «%@ de %@» o «Ver %@» calzaría con cualquier texto y lo
            // traduciría a medias («Club de Cuervos» → «Club of Cuervos»).
            for key in table.keys where (key.contains("%@") || key.contains("%lld"))
                && key.replacingOccurrences(of: "%lld", with: "").replacingOccurrences(of: "%@", with: "").filter(\.isLetter).count >= minFormLetters {
                var pattern = "^", numbers: [Bool] = [], rest = Substring(key)
                while let hole = rest.range(of: #"%@|%lld"#, options: .regularExpression) {
                    pattern += NSRegularExpression.escapedPattern(for: String(rest[..<hole.lowerBound]))
                    let number = rest[hole] == "%lld"
                    pattern += number ? #"(-?\d+)"# : "(.+?)"
                    numbers.append(number)
                    rest = rest[hole.upperBound...]
                }
                pattern += NSRegularExpression.escapedPattern(for: String(rest)) + "$"
                if let regex = try? NSRegularExpression(pattern: pattern, options: .dotMatchesLineSeparators) { forms.append(Form(key: key, regex: regex, numbers: numbers)) }
            }
        }
        forms.sort { $0.key.count > $1.key.count }
        formCache[language] = forms
        return forms
    }

    /// El episodio de lo que manda la TV en el idioma de la app («T2 E5» / «S2 E5», «Especial · E1» / «Special · E1»). Con los
    /// números de la consola; si no los manda (versión anterior), a partir de su etiqueta en español.
    static func tvEpisode(season: Int?, episode number: Int?, label: String, language: String) -> String {
        guard let number else { return tvEpisode(label, language: language) }
        if season == 0 { return tr("Especial", language: language) + " · " + episode(season: nil, episode: number, language: language) }
        return episode(season: season, episode: number, language: language)
    }

    /// La etiqueta que manda una consola de antes («T2 · E5», «T2 E5», «Especial · E1»; siempre en español) en el idioma de la app.
    static func tvEpisode(_ label: String, language: String) -> String {
        let text = label as NSString
        let range = NSRange(location: 0, length: text.length)
        if let m = tvEpisodePattern.firstMatch(in: label, range: range), let season = Int(text.substring(with: m.range(at: 1))), let number = Int(text.substring(with: m.range(at: 2))) {
            return episode(season: season, episode: number, language: language) + text.substring(from: m.range.upperBound)
        }
        if let m = tvSpecialPattern.firstMatch(in: label, range: range), let number = Int(text.substring(with: m.range(at: 1))) {
            return tr("Especial", language: language) + " · " + episode(season: nil, episode: number, language: language) + text.substring(from: m.range.upperBound)
        }
        return label
    }
    private static let tvEpisodePattern = try! NSRegularExpression(pattern: #"^T(\d+)\s*·?\s*E(\d+)"#)
    private static let tvSpecialPattern = try! NSRegularExpression(pattern: #"^Especial\s*·\s*E(\d+)"#)

    /// «T2 E5» en español, «S2 E5» en inglés (como la TV: el « · » separa datos, no la temporada del episodio).
    static func episode(season: Int?, episode: Int, language: String) -> String {
        guard let season else { return String(format: tr("E%lld", language: language), episode) }
        return String(format: tr("T%lld E%lld", language: language), season, episode)
    }

    /// «quedan 1 h 40 min» / «1 h 40 min left» (los minutos que faltan, con las horas y minutos de `Vocabulary`).
    static func timeLeft(minutes: Int, language: String) -> String {
        let (h, m) = Vocabulary.hoursAndMinutes(minutes)
        if h > 0 && m > 0 { return String(format: tr("quedan %lld h %lld min", language: language), h, m) }
        if h > 0 { return String(format: tr("quedan %lld h", language: language), h) }
        return String(format: tr("quedan %lld min", language: language), m)
    }

    /// «termina a las 23:21» / «ends at 11:21 PM» (como la TV): la hora (en el formato del idioma de la app) en que acabarías si empiezas ahora.
    static func endsAt(minutesLeft: Int, now: Date = Date(), language: String) -> String {
        let end = Vocabulary.endTime(minutesLeft: minutesLeft, now: now)
        let time = clock(end, language: language)
        // «a la 1:05», «a las 2:05» (en español la una va en singular).
        let one = Calendar.current.component(.hour, from: end) % 12 == 1
        return String(format: tr(one ? "termina a la %@" : "termina a las %@", language: language), time)
    }

    /// La hora en 12 horas, como la TV y como se dice en México: «9:05 p. m.» (en inglés, «9:05 PM»).
    static func clock(_ date: Date, language: String) -> String {
        let c = Calendar.current.dateComponents([.hour, .minute], from: date)
        let h = c.hour ?? 0, m = c.minute ?? 0
        let hour = h % 12 == 0 ? 12 : h % 12
        let suffix = language.hasPrefix("en") ? (h < 12 ? "AM" : "PM") : (h < 12 ? "a. m." : "p. m.")
        return String(format: "%d:%02d %@", hour, m, suffix)
    }

    /// «Película» / «Serie» en el idioma de la app.
    static func kind(_ kind: String, language: String) -> String { tr(kind == "movie" ? "Película" : "Serie", language: language) }

    /// «45 min», «1 h», «1 h 12 min» (lo que llevas jugando, cuánto le queda a la batería).
    static func duration(_ minutes: Int) -> String {
        let (h, m) = Vocabulary.hoursAndMinutes(max(0, minutes))
        if h == 0 { return "\(m) min" }
        return m == 0 ? "\(h) h" : "\(h) h \(m) min"
    }

    // MARK: números y fechas (lenguaje de diseño: siempre en el idioma de la app, nunca con el formato del teléfono a mano)

    /// Un conteo para leer: «26», «1,240», «12,500». Los miles con coma, igual que la TV (D-B, Fernando, 3 dic 2026).
    /// `DesignTests` no deja usar `.formatted()` en las pantallas.
    static func count(_ n: Int, language: String) -> String {
        guard abs(n) >= 1000 else { return String(n) }
        return n.formatted(.number.grouping(.automatic).locale(Locale(identifier: "en_US")))
    }

    /// Un día con su año: «18 oct 2005» (para «El día que salió»).
    static func longDay(_ d: Date, language: String) -> String {
        "\(date(d, .dayMonthShort, language: language)) \(Calendar.current.component(.year, from: d))"
    }

    /// Cómo se escribe una fecha: «12 de agosto», «jueves 12 de agosto», «jueves», «agosto de 2026».
    /// La hora sola («21:00», «9:00 p.m.») para lo que sale hoy. Y para los ejes de una gráfica: la inicial del día («L»), el número del día, la inicial del mes, el año en dos cifras.
    enum DateStyle { case dayMonth, dayMonthShort, dayMonthYear, weekdayDayMonth, weekday, monthYear, weekdayInitial, dayNumber, monthInitial, yearShort, time }

    /// Una fecha en el idioma de la app (no en el del teléfono): la misma en Lo que ves, el Wrapped, la ficha y los estrenos.
    static func date(_ date: Date, _ style: DateStyle, language: String) -> String {
        if style == .dayMonthShort || style == .dayMonthYear {   // un solo formato, sin lo que el sistema decida por mes (`Vocabulary.dayMonthShort`)
            let c = Calendar.current.dateComponents([.day, .month, .year], from: date)
            let short = Vocabulary.dayMonthShort(day: c.day ?? 1, month: c.month ?? 1, language: language)
            guard style == .dayMonthYear else { return short }
            return language.hasPrefix("en") ? "\(short), \(c.year ?? 0)" : "\(short) \(c.year ?? 0)"
        }
        let locale = Locale(identifier: language.hasPrefix("en") ? "en_US" : "es_MX")
        let format: Date.FormatStyle = switch style {
        case .dayMonth: .dateTime.day().month(.wide)
        case .dayMonthShort: .dateTime.day().month(.abbreviated)
        case .dayMonthYear: .dateTime.day().month(.abbreviated).year()
        case .weekdayDayMonth: .dateTime.weekday(.wide).day().month(.wide)
        case .weekday: .dateTime.weekday(.wide)
        case .monthYear: .dateTime.month(.wide).year()
        case .weekdayInitial: .dateTime.weekday(.narrow)
        case .dayNumber: .dateTime.day()
        case .monthInitial: .dateTime.month(.narrow)
        case .yearShort: .dateTime.year(.twoDigits)
        case .time: .dateTime.hour().minute()
        }
        return date.formatted(format.locale(locale))
    }
}

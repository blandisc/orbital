import CryptoKit
import Foundation
import Security

/// Bajar un juego de la TV al iPhone (NB4 paso 1, 30 nov 2026). Lo usa la app de cada consola (el juego tiene que quedar
/// dentro de ella: Apple no deja que Orbital escriba en otra app) y Orbital mismo para XeniOS y Delta, que no son nuestras.
///
/// - La TV da la lista de archivos del juego con su huella (`/api/companion/games/files`) y cada archivo por partes
///   (`/api/companion/games/file`, con Range). Ver orbital/phone_games.py.
/// - Se baja con una sesión de segundo plano de iOS: sigue aunque cierres la app o vuelvas a Orbital, y si se corta el wifi
///   sigue donde iba (datos de reanudación de `URLSession`).
/// - Cómo va se deja en el llavero compartido (`BajadaEstado`, cuenta `bajada.<juego>`): así Orbital pinta «Bajando 40 %»
///   sin abrir la app de la consola.
/// - Quitar un juego nunca toca su partida: esa vive en la TV y la junta `OrbitalPartidas`.
public final class JuegoBajada: NSObject, URLSessionDownloadDelegate, @unchecked Sendable {
    /// Un juego pedido: qué archivos, cuál sigue y lo bajado del que va.
    public struct Pedido: Codable, Equatable, Sendable {
        public struct Archivo: Codable, Equatable, Sendable {
            public var path: String, size: Int64
            /// El sha256 que calculó la TV (las TVs de antes no lo mandan): si el juego cambia, lo que tenga el mismo
            /// sha256 no se vuelve a bajar.
            public var sha256: String?
            /// Fase 8: su id en tu OneDrive, si la TV ya lo subió completo («Llevar conmigo»).
            public var onedrive: String?
            public init(path: String, size: Int64, sha256: String? = nil, onedrive: String? = nil) {
                self.path = path; self.size = size; self.sha256 = sha256; self.onedrive = onedrive
            }
        }
        public var juego: String          // id del iPhone (PhoneGame.id): «emerald», «gow3»…
        public var tv: String             // id del juego en la TV
        public var version: String
        public var archivos: [Archivo]
        public var siguiente = 0
        public var pausado = false
        public var reanudar: Data?
        /// Fase 8: se baja de tu OneDrive (con enlaces temporales que se renuevan) y no de la TV.
        public var nube: Bool?
        public var deLaNube: Bool { nube == true }
        /// Se pasó a la nube porque la TV dejó de contestar (no porque se eligió): al empezar el archivo siguiente se vuelve
        /// a probar la TV, así un corte de wifi en casa no manda el resto del juego por internet.
        public var respaldo: Bool?
        /// Fase 4 (IN5-A): la app de consola que lo lee. Con ella, el juego queda en `<carpeta>/<motor>/<juego>` de la carpeta
        /// compartida, y cada app lee solo la suya (un ISO de Xbox no aparece en la lista de iCube). Sin ella (los pedidos de
        /// antes), en `<carpeta>/<juego>`.
        public var motor: String?
        /// Fase 4: elegiste «Bajar con wifi» estando con datos. iOS espera solo a la wifi (sin gastar tu plan) y sigue.
        public var soloWifi: Bool?
        /// Todo el juego tiene su id en tu OneDrive: se puede seguir de ahí si la TV no contesta.
        public var cabeEnLaNube: Bool { !archivos.isEmpty && archivos.allSatisfy { $0.onedrive != nil } }
        public init(juego: String, tv: String, version: String, archivos: [Archivo]) {
            self.juego = juego; self.tv = tv; self.version = version; self.archivos = archivos
        }
        public var total: Int64 { archivos.reduce(0) { $0 + $1.size } }
        public var listos: Int64 { archivos.prefix(siguiente).reduce(0) { $0 + $1.size } }
    }

    /// Lo que puede salir mal, con nombre (fase 3): cada una tiene su mensaje y su botón en la ficha.
    /// `preparando`: la TV calcula la huella del juego la primera vez (se vuelve a pedir en unos segundos).
    /// `demasiados`: el juego trae más archivos de los que la TV manda; `instalaDesdeMac`: va dentro de su app.
    public enum Falla: Error, Equatable {
        case sinTV, sinRed, sinEspacio(falta: Int64), sinArchivo, red(Int), preparando(listo: Int64, total: Int64), demasiados, instalaDesdeMac

        /// La nota que deja en el llavero, para que la ficha diga qué pasó y ofrezca su botón (nunca un toque mudo).
        var nota: String {
            switch self {
            case .sinTV: "sin TV"
            case .sinRed: "sin conexión"
            case .sinEspacio: "sin espacio"
            case .preparando: "preparando"
            case .red(let status): "falló \(status)"
            case .sinArchivo: "falló sin archivo"
            case .demasiados: "falló demasiados"
            case .instalaDesdeMac: "falló mac"
            }
        }
    }

    /// Dónde queda cada juego: `<carpeta>/<motor>/<juego>/<ruta de la TV>` (`raiz`). En Orbital es la carpeta compartida
    /// con las apps de consola (fase 4, IN5-A).
    public let carpeta: URL

    /// La carpeta de un juego: la de su app de consola si se sabe cuál es.
    public func raiz(_ juego: String, motor: String?) -> URL {
        let base = motor.map { carpeta.appendingPathComponent($0, isDirectory: true) } ?? carpeta
        return base.appendingPathComponent(juego, isDirectory: true)
    }
    func raiz(_ pedido: Pedido) -> URL { raiz(pedido.juego, motor: pedido.motor) }
    let defaults: UserDefaults
    let identificador: String
    let lock = NSLock()
    let listasLock = NSLock()
    var pedidos: [String: Pedido] = [:]
    var ultimoAviso: [String: Date] = [:]
    /// Lo pide `application(_:handleEventsForBackgroundURLSession:)`: se llama cuando el sistema termina de entregar.
    public var alTerminarEventos: (() -> Void)?
    /// Para quien pinte el avance dentro de la app (Orbital con Delta y XeniOS).
    public var cambio: (@Sendable (BajadaEstado, String) -> Void)?
    /// En las pruebas, sin llavero.
    var informa = true
    /// Fase 8: un enlace temporal de Microsoft (~1 h) para un archivo que está en tu OneDrive. Orbital lo pide a la TV y,
    /// si no contesta, a OneDrive con la sesión del iPhone. nil: esta app no baja de la nube.
    public var enlaceNube: (@Sendable (_ tv: String, _ archivo: Pedido.Archivo) async throws -> URL)?
    /// Si un juego que ya está en tu OneDrive se baja de ahí aunque la TV conteste (fuera de casa es más rápido: la TV
    /// sube por el internet de la casa). Mientras no se sepa si estás en casa (fase 4), manda la TV: la nube es para
    /// cuando la TV no contesta, y para seguir si deja de contestar a media bajada.
    public var prefiereNube: @Sendable () -> Bool = { false }
    /// Fase 4: ¿el iPhone está con datos ahora? Con «Bajar con wifi», la bajada dice «espera la wifi» y no «bajando».
    public var enDatos: @Sendable () -> Bool = { false }
    var renovados: [String: Int] = [:]
    /// La TV para seguir con el archivo siguiente (en las pruebas, una de mentira).
    var enlaceTV: @Sendable () -> TVLink? = { TVLink.load() }
    /// Antes de volver a la TV tras un tropiezo: ¿contesta ya? Una pregunta corta (3 s), no la bajada misma, que tardaría
    /// hasta un minuto en fallar en cada archivo si ya saliste de casa (revisión del 30 nov).
    var tvContesta: @Sendable (TVLink) async -> Bool = { link in
        guard let url = URL(string: link.base.trimmingCharacters(in: CharacterSet(charactersIn: "/")) + "/api/status") else { return false }
        var req = URLRequest(url: url, timeoutInterval: 3)
        req.setValue("Bearer \(link.key)", forHTTPHeaderField: "Authorization")
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 3
        config.timeoutIntervalForResource = 3
        let session = URLSession(configuration: config)
        defer { session.invalidateAndCancel() }
        guard let (_, resp) = try? await session.data(for: req) else { return false }
        return resp is HTTPURLResponse
    }
    lazy var sesion: URLSession = {
        let config = identificador.isEmpty ? URLSessionConfiguration.default : URLSessionConfiguration.background(withIdentifier: identificador)
        if identificador.isEmpty { config.protocolClasses = Self.protocolosDePrueba + (config.protocolClasses ?? []) }
        config.sessionSendsLaunchEvents = true
        config.isDiscretionary = false
        config.timeoutIntervalForRequest = 60
        return URLSession(configuration: config, delegate: self, delegateQueue: nil)
    }()

    /// `identificador` vacío: sesión normal (pruebas); si no, la de segundo plano con ese nombre (uno por app, fijo).
    public init(carpeta: URL, identificador: String = (Bundle.main.bundleIdentifier ?? "orbital") + ".juegos",
                defaults: UserDefaults = .standard) {
        self.carpeta = carpeta; self.identificador = identificador; self.defaults = defaults
        super.init()
        if let data = defaults.data(forKey: Self.llave), let guardados = try? JSONDecoder().decode([String: Pedido].self, from: data) {
            pedidos = guardados
        }
        _ = sesion   // adopta lo que el sistema siguió bajando con la app cerrada
    }

    static let llave = "OrbitalJuegos.pedidos"
    static let llaveListas = "OrbitalJuegos.listasNube"
    /// En las pruebas: una TV de mentira dentro del proceso (solo con la sesión normal, `identificador` vacío).
    static var protocolosDePrueba: [AnyClass] = []

    public func pedido(_ juego: String) -> Pedido? { lock.withLock { pedidos[juego] } }

    /// Lo que hay que bajar de un juego, según la TV.
    public static func lista(_ tv: String, link: TVLink, session: URLSession = .shared) async throws -> (version: String, archivos: [Pedido.Archivo], nube: Bool) {
        guard var parts = URLComponents(string: link.base.trimmingCharacters(in: CharacterSet(charactersIn: "/")) + "/api/companion/games/files")
        else { throw Falla.sinTV }
        parts.queryItems = [URLQueryItem(name: "id", value: tv)]
        guard let url = parts.url else { throw Falla.sinTV }
        var req = URLRequest(url: url, timeoutInterval: 30)
        req.setValue("Bearer \(link.key)", forHTTPHeaderField: "Authorization")
        let data: Data, response: URLResponse
        do { (data, response) = try await session.data(for: req) } catch {
            // El iPhone sin red no es la TV apagada: cada uno con su mensaje.
            let sinRed: [URLError.Code] = [.notConnectedToInternet, .dataNotAllowed, .internationalRoamingOff, .networkConnectionLost]
            if let error = error as? URLError, sinRed.contains(error.code) { throw Falla.sinRed }
            throw Falla.sinTV
        }
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        struct Problema: Decodable { let code: String?; let done: Int64?; let total: Int64? }
        let problema = try? JSONDecoder().decode(Problema.self, from: data)
        if status == 202 { throw Falla.preparando(listo: problema?.done ?? 0, total: problema?.total ?? 0) }
        if status == 409, problema?.code == "demasiados" { throw Falla.demasiados }
        if status == 404, problema?.code == "mac" { throw Falla.instalaDesdeMac }
        if status == 404 { throw Falla.sinArchivo }
        guard status == 200 else { throw Falla.red(status) }
        struct Lista: Decodable { let version: String; let files: [Pedido.Archivo]; let cloud: Bool? }
        let lista = try JSONDecoder().decode(Lista.self, from: data)
        guard !lista.files.isEmpty, lista.files.allSatisfy({ Self.segura($0.path) }) else { throw Falla.sinArchivo }
        return (lista.version, lista.files, lista.cloud == true && lista.files.allSatisfy { $0.onedrive != nil })
    }

    /// Nada de «..» ni rutas absolutas: el juego no sale de su carpeta.
    static func segura(_ path: String) -> Bool {
        !path.isEmpty && !path.hasPrefix("/") && !path.split(separator: "/").contains { $0 == ".." || $0 == "." }
    }

    /// Cuánto cabe en el iPhone (lo que iOS libera si hace falta cuenta).
    public static func libre(en url: URL) -> Int64 {
        let values = try? url.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
        return values?.volumeAvailableCapacityForImportantUsage ?? Int64.max
    }

    /// «Bajar»: pide la lista a la TV, revisa el espacio y empieza. Si ya iba, sigue donde iba (si el juego no cambió). Si el
    /// juego cambió en la TV, se queda con los archivos que ya tenía y siguen iguales (mismo sha256) y baja solo el resto.
    /// `copias`: cuántas veces cabe el juego (2 con «Abrir con…», que lo copia a la otra app).
    /// `motor`: la app de consola que lo lee (su carpeta dentro de la compartida).
    /// `soloWifi`: con datos, espera a la wifi (nil: como iba).
    public func bajar(juego: String, tv: String, motor: String? = nil, soloWifi: Bool? = nil, link: TVLink? = TVLink.load(),
                      session: URLSession = .shared, copias: Int64 = 1) async throws {
        let version: String, archivos: [Pedido.Archivo], nube: Bool
        do {
            guard let link else { throw Falla.sinTV }
            (version, archivos, nube) = try await Self.lista(tv, link: link, session: session)
            if nube { guardarLista(Pedido(juego: juego, tv: tv, version: version, archivos: archivos)) }
        } catch Falla.sinTV where enlaceNube != nil && (pedido(juego)?.cabeEnLaNube == true || listaGuardada(juego)?.tv == tv) {
            // Fase 8: la TV no contesta (apagada, dormida o fuera de casa sin ella), pero el juego está en tu OneDrive.
            let antes = pedido(juego)
            var desdeNube: Pedido
            if let antes, antes.cabeEnLaNube { desdeNube = antes } else if var guardada = listaGuardada(juego) {
                guardada.motor = motor ?? antes?.motor   // la lista guardada no sabe de qué app es
                desdeNube = reusar(guardada, antes: antes)   // se queda con lo que ya tenía igual
            } else { throw Falla.sinTV }
            if !desdeNube.deLaNube { desdeNube.reanudar = nil }   // lo a medias de la TV no se reanuda en Microsoft
            desdeNube.nube = true; desdeNube.pausado = false
            if motor != nil { desdeNube.motor = motor }
            desdeNube.soloWifi = soloWifi ?? desdeNube.soloWifi ?? true
            try revisarEspacio(desdeNube, juego: juego, copias: copias)
            guardar(desdeNube)
            await arrancar(juego, link: nil)
            return
        } catch Falla.preparando(let listo, let total) {
            avisarPreparando(juego, listo: listo, total: total)
            throw Falla.preparando(listo: listo, total: total)
        } catch let falla as Falla {
            avisar(juego, nota: falla.nota, forzar: true)
            throw falla
        } catch {
            avisar(juego, nota: "falló lista", forzar: true)
            throw error
        }
        var pedido = Pedido(juego: juego, tv: tv, version: version, archivos: archivos)
        pedido.motor = motor ?? self.pedido(juego)?.motor
        if let antes = self.pedido(juego), antes.version == version, antes.tv == tv {
            pedido = antes; pedido.pausado = false
            // Los ids de OneDrive pueden haber llegado después: se copian por nombre, sin cambiar el orden (`reusar` pone
            // primero lo que ya estaba; reordenar movería `siguiente` a otro archivo).
            let ids = Dictionary(archivos.map { ($0.path, $0.onedrive) }, uniquingKeysWith: { a, _ in a })
            pedido.archivos = pedido.archivos.map { var a = $0; a.onedrive = ids[a.path] ?? nil; return a }
        } else {
            pedido = reusar(pedido, antes: self.pedido(juego))
        }
        pedido.nube = nube && enlaceNube != nil && prefiereNube()
        // Sin decir (un «Reintentar», «Reanudar»): como iba; si nunca se dijo, nada de datos sin preguntar.
        pedido.soloWifi = soloWifi ?? self.pedido(juego)?.soloWifi ?? true
        try revisarEspacio(pedido, juego: juego, copias: copias)
        guardar(pedido)
        await arrancar(juego, link: link)
    }

    func revisarEspacio(_ pedido: Pedido, juego: String, copias: Int64) throws {
        let falta = (pedido.total - pedido.listos) + pedido.total * max(0, copias - 1)
        let libre = Self.libre(en: carpeta.deletingLastPathComponent())
        if falta > libre {
            avisar(juego, nota: "sin espacio", forzar: true)
            throw Falla.sinEspacio(falta: falta - libre)
        }
    }

    /// La última lista de un juego que está en tu OneDrive: para bajarlo con la TV apagada. Orbital la guarda al abrir
    /// Juegos con la TV prendida (de los que llevas contigo), y al bajar.
    public func guardarLista(_ lista: Pedido) {
        listasLock.withLock {
            var todas = (defaults.data(forKey: Self.llaveListas).flatMap { try? JSONDecoder().decode([String: Pedido].self, from: $0) }) ?? [:]
            todas[lista.juego] = lista
            defaults.set(try? JSONEncoder().encode(todas), forKey: Self.llaveListas)
        }
    }

    /// Se quedan solo las listas de los juegos que sigues llevando contigo: lo que quitaste ya no se baja de la nube.
    public func podarListas(dejar juegos: Set<String>) {
        listasLock.withLock {
            guard let datos = defaults.data(forKey: Self.llaveListas),
                  let todas = try? JSONDecoder().decode([String: Pedido].self, from: datos) else { return }
            let quedan = todas.filter { juegos.contains($0.key) }
            if quedan.count != todas.count { defaults.set(try? JSONEncoder().encode(quedan), forKey: Self.llaveListas) }
        }
    }

    /// Lo quitaste de tu OneDrive: su lista se olvida en ese momento (no hasta la siguiente revisión con la TV), para que
    /// fuera de casa no se ofrezca bajar algo que ya no está.
    public func olvidarLista(_ juego: String) {
        listasLock.withLock {
            guard let datos = defaults.data(forKey: Self.llaveListas),
                  var todas = try? JSONDecoder().decode([String: Pedido].self, from: datos),
                  todas.removeValue(forKey: juego) != nil else { return }
            defaults.set(try? JSONEncoder().encode(todas), forKey: Self.llaveListas)
        }
    }

    func listaGuardada(_ juego: String) -> Pedido? {
        listasLock.withLock { (defaults.data(forKey: Self.llaveListas).flatMap { try? JSONDecoder().decode([String: Pedido].self, from: $0) })?[juego] }
    }

    /// El juego cambió en la TV: los archivos que ya estaban completos y tienen el mismo sha256 se quedan (van primero en la
    /// lista y cuentan como bajados); lo demás de la carpeta se borra.
    func reusar(_ nuevo: Pedido, antes: Pedido?) -> Pedido {
        let base = raiz(nuevo)
        // Un pedido de antes de la fase 4 (sin app) tiene sus archivos fuera de la carpeta de la app: se mudan.
        if let antes, raiz(antes).standardizedFileURL != base.standardizedFileURL,
           FileManager.default.fileExists(atPath: raiz(antes).path), !FileManager.default.fileExists(atPath: base.path) {
            try? FileManager.default.createDirectory(at: base.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? FileManager.default.moveItem(at: raiz(antes), to: base)
        }
        let completos = antes.map { Array($0.archivos.prefix($0.siguiente)) } ?? []
        let iguales = nuevo.archivos.filter { archivo in
            guard let sha = archivo.sha256 else { return false }
            return completos.contains { $0.path == archivo.path && $0.size == archivo.size && $0.sha256 == sha }
                && FileManager.default.fileExists(atPath: base.appendingPathComponent(archivo.path).path)
        }
        let quedan = Set(iguales.map(\.path))
        // Rutas relativas del enumerador: sin recortar letras de una ruta absoluta (/var contra /private/var).
        if let todos = FileManager.default.enumerator(atPath: base.path) {
            for case let relativa as String in todos where todos.fileAttributes?[.type] as? FileAttributeType == .typeRegular {
                if !quedan.contains(relativa) { try? FileManager.default.removeItem(at: base.appendingPathComponent(relativa)) }
            }
        }
        var pedido = nuevo
        pedido.archivos = iguales + nuevo.archivos.filter { !quedan.contains($0.path) }
        pedido.siguiente = iguales.count
        return pedido
    }

    /// La TV calcula la huella la primera vez (un juego de 51 GB tarda unos minutos): Orbital lo dice y vuelve a pedirlo.
    func avisarPreparando(_ juego: String, listo: Int64, total: Int64) {
        let estado = BajadaEstado(version: "", bajado: listo, total: total, nota: "preparando", fecha: Date().timeIntervalSince1970)
        if informa { estado.save(juego) }
        cambio?(estado, juego)
    }

    /// La TV no terminó de preparar a tiempo (o Orbital dejó de esperar): queda como problema con «Reintentar».
    public func dejarDeEsperar(_ juego: String) {
        avisar(juego, nota: "falló preparando", forzar: true)
    }

    public func pausar(_ juego: String) async {
        guard var pedido = pedido(juego) else { return }
        pedido.pausado = true
        guardar(pedido)
        for task in await sesion.allTasks where task.taskDescription == juego {
            if let bajada = task as? URLSessionDownloadTask {
                let datos = await bajada.cancelByProducingResumeData()
                lock.withLock { pedidos[juego]?.reanudar = datos }
                if let p = self.pedido(juego) { guardar(p) }
            } else { task.cancel() }
        }
        avisar(juego, nota: "pausa")
    }

    public func seguir(_ juego: String, link: TVLink? = TVLink.load()) async {
        guard var pedido = pedido(juego), link != nil || (pedido.cabeEnLaNube && enlaceNube != nil) else { return }
        pedido.pausado = false
        guardar(pedido)
        await arrancar(juego, link: link)
    }

    /// «Quitar del iPhone»: para la descarga y borra el juego. La partida no se toca (vive en la TV).
    /// `motor`: por si ya no queda el pedido (se borra también su carpeta en la de la app de consola).
    public func quitar(_ juego: String, motor: String? = nil) async {
        for task in await sesion.allTasks where task.taskDescription == juego { task.cancel() }
        let antes = lock.withLock { pedidos.removeValue(forKey: juego) }
        persistir()
        for lugar in Set([raiz(juego, motor: antes?.motor ?? motor), raiz(juego, motor: nil)]) {
            try? FileManager.default.removeItem(at: lugar)
        }
        avisar(juego, nota: "quitado", forzar: true)
    }

    // MARK: por dentro

    func guardar(_ pedido: Pedido) {
        lock.withLock { pedidos[pedido.juego] = pedido }
        persistir()
    }

    func persistir() {
        let copia = lock.withLock { pedidos }
        defaults.set(try? JSONEncoder().encode(copia), forKey: Self.llave)
    }

    func peticion(_ pedido: Pedido, link: TVLink) -> URLRequest? {
        guard pedido.siguiente < pedido.archivos.count,
              var parts = URLComponents(string: link.base.trimmingCharacters(in: CharacterSet(charactersIn: "/")) + "/api/companion/games/file")
        else { return nil }
        parts.queryItems = [URLQueryItem(name: "id", value: pedido.tv), URLQueryItem(name: "path", value: pedido.archivos[pedido.siguiente].path)]
        guard let url = parts.url else { return nil }
        var req = URLRequest(url: url)
        req.setValue("Bearer \(link.key)", forHTTPHeaderField: "Authorization")
        Self.red(&req, pedido)
        return req
    }

    func arrancar(_ juego: String, link: TVLink? = TVLink.load()) async {
        guard var pedido = pedido(juego), !pedido.pausado else { return }
        if await sesion.allTasks.contains(where: { $0.taskDescription == juego && $0.state == .running }) { return }
        guard pedido.siguiente < pedido.archivos.count else { avisar(juego, nota: "listo", forzar: true); return }
        if !pedido.deLaNube, link == nil, pedido.cabeEnLaNube, enlaceNube != nil {
            pedido.nube = true; pedido.respaldo = true; pedido.reanudar = nil   // la TV no contesta: sigue de tu OneDrive
            lock.withLock { pedidos[juego]?.reanudar = nil }
            guardar(pedido)
        } else if pedido.deLaNube, pedido.respaldo == true, let link, pedido.reanudar == nil, await tvContesta(link) {
            pedido.nube = false; pedido.respaldo = nil   // archivo nuevo y la TV contesta: de ella otra vez
            guardar(pedido)
        }
        if pedido.deLaNube {
            await arrancarDeLaNube(pedido)
            return
        }
        let task: URLSessionDownloadTask
        if let datos = pedido.reanudar {
            task = sesion.downloadTask(withResumeData: datos)
            lock.withLock { pedidos[juego]?.reanudar = nil }
        } else if let link, let req = peticion(pedido, link: link) {
            task = sesion.downloadTask(with: req)
        } else { avisar(juego, nota: "sin TV", forzar: true); return }
        task.taskDescription = juego
        task.resume()
        avisar(juego, nota: esperaWifi(pedido) ? "espera wifi" : "bajando", forzar: true)
    }

    /// Fase 8: el archivo que sigue, de tu OneDrive. Cada vez con un enlace nuevo (duran ~1 h): si había una parte bajada,
    /// sus datos de reanudar se pasan al enlace nuevo; si no se puede, ese archivo empieza de nuevo.
    func arrancarDeLaNube(_ pedido: Pedido) async {
        let juego = pedido.juego
        let archivo = pedido.archivos[pedido.siguiente]
        guard let enlaceNube, archivo.onedrive != nil else { avisar(juego, nota: "sin nube", forzar: true); return }
        let url: URL
        do { url = try await enlaceNube(pedido.tv, archivo) } catch {
            if pedido.respaldo == true {
                // Tampoco llega a la nube: no había red. Se queda como iba (de la TV) y dice «sin red», con «Seguir».
                lock.withLock { pedidos[juego]?.nube = false; pedidos[juego]?.respaldo = nil }
                persistir()
                avisar(juego, nota: "sin red", forzar: true)
            } else {
                avisar(juego, nota: "sin nube", forzar: true)
            }
            return
        }
        let task: URLSessionDownloadTask
        if let datos = pedido.reanudar, let nuevos = Self.cambiarEnlace(datos, a: url) {
            task = sesion.downloadTask(withResumeData: nuevos)
        } else {
            var req = URLRequest(url: url)   // el enlace ya trae su permiso: sin la llave de la TV
            Self.red(&req, pedido)
            task = sesion.downloadTask(with: req)
        }
        lock.withLock { pedidos[juego]?.reanudar = nil }
        task.taskDescription = juego
        task.resume()
        avisar(juego, nota: esperaWifi(pedido) ? "espera wifi" : "bajando", forzar: true)
    }

    /// «Bajar con wifi»: sin datos (ni el modo de datos bajos). iOS deja la bajada esperando hasta que haya wifi.
    static func red(_ req: inout URLRequest, _ pedido: Pedido) {
        let conDatos = pedido.soloWifi != true
        req.allowsExpensiveNetworkAccess = conDatos
        req.allowsConstrainedNetworkAccess = conDatos
        req.allowsCellularAccess = conDatos
    }

    func esperaWifi(_ pedido: Pedido) -> Bool { pedido.soloWifi == true && enDatos() }

    /// Cambió la red: las bajadas que solo van con wifi dicen si esperan o siguen.
    public func revisarRed() async {
        let activos = Set(await sesion.allTasks.compactMap(\.taskDescription))
        for juego in activos {
            guard let pedido = pedido(juego), pedido.soloWifi == true, !pedido.pausado, pedido.siguiente < pedido.archivos.count else { continue }
            avisar(juego, nota: esperaWifi(pedido) ? "espera wifi" : "bajando", forzar: true)
        }
    }

    /// «Bajar con datos» de un juego que esperaba la wifi: empieza ya. Lo a medias del archivo en curso se vuelve a bajar.
    public func conDatos(_ juego: String, link: TVLink? = TVLink.load()) async {
        guard var pedido = pedido(juego) else { return }
        for task in await sesion.allTasks where task.taskDescription == juego { task.cancel() }
        pedido.soloWifi = false; pedido.pausado = false; pedido.reanudar = nil
        guardar(pedido)
        await arrancar(juego, link: link)
    }

    /// Los datos para reanudar guardan la dirección vieja; con un enlace nuevo de OneDrive se cambia ahí (la parte ya bajada
    /// se conserva). nil si iOS cambió su forma: entonces el archivo empieza de nuevo.
    static func cambiarEnlace(_ datos: Data, a url: URL) -> Data? {
        func cambiar(_ dict: NSMutableDictionary) -> Bool {
            guard dict["NSURLSessionDownloadURL"] != nil else { return false }
            dict["NSURLSessionDownloadURL"] = url.absoluteString
            for llave in ["NSURLSessionResumeCurrentRequest", "NSURLSessionResumeOriginalRequest"] {
                guard let archivada = dict[llave] as? Data, let vieja = Self.leerPeticion(archivada),
                      let nueva = vieja.mutableCopy() as? NSMutableURLRequest else { continue }
                nueva.url = url
                nueva.setValue(nil, forHTTPHeaderField: "Authorization")   // la llave de la TV nunca va a Microsoft
                dict[llave] = try? NSKeyedArchiver.archivedData(withRootObject: nueva, requiringSecureCoding: false)
            }
            return true
        }
        // La forma de siempre: un plist con las llaves arriba.
        if let plist = try? PropertyListSerialization.propertyList(from: datos, format: nil) as? [String: Any], plist["$archiver"] == nil {
            let dict = NSMutableDictionary(dictionary: plist)
            guard cambiar(dict) else { return nil }
            return try? PropertyListSerialization.data(fromPropertyList: dict, format: .binary, options: 0)
        }
        // La de iOS nuevos: el mismo diccionario, archivado.
        let lector = try? NSKeyedUnarchiver(forReadingFrom: datos)
        lector?.requiresSecureCoding = false
        guard let raiz = lector?.decodeObject(forKey: NSKeyedArchiveRootObjectKey) as? NSDictionary,
              let dict = raiz.mutableCopy() as? NSMutableDictionary, cambiar(dict) else { return nil }
        return try? NSKeyedArchiver.archivedData(withRootObject: dict, requiringSecureCoding: false)
    }

    /// La huella de un archivo, por partes (los de un juego pesan gigas).
    static func sha256(de url: URL) -> String? {
        guard let fh = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? fh.close() }
        var hash = SHA256()
        while let parte = try? fh.read(upToCount: 4 << 20), !parte.isEmpty { hash.update(data: parte) }
        return hash.finalize().map { String(format: "%02x", $0) }.joined()
    }

    /// La petición guardada en los datos para reanudar. iOS la archiva sin «secure coding»; se leen las dos formas.
    static func leerPeticion(_ datos: Data) -> NSURLRequest? {
        if let segura = try? NSKeyedUnarchiver.unarchivedObject(ofClass: NSURLRequest.self, from: datos) { return segura }
        guard let lector = try? NSKeyedUnarchiver(forReadingFrom: datos) else { return nil }
        lector.requiresSecureCoding = false
        return lector.decodeObject(forKey: NSKeyedArchiveRootObjectKey) as? NSURLRequest
    }

    func avisar(_ juego: String, nota: String, enCurso: Int64 = 0, forzar: Bool = false) {
        let ahora = Date()
        if !forzar, let antes = lock.withLock({ ultimoAviso[juego] }), ahora.timeIntervalSince(antes) < 1 { return }
        lock.withLock { ultimoAviso[juego] = ahora }
        let pedido = self.pedido(juego)
        let estado = BajadaEstado(version: pedido?.version ?? "", bajado: (pedido?.listos ?? 0) + enCurso,
                                  total: pedido?.total ?? 0, nota: nota, fecha: ahora.timeIntervalSince1970)
        if informa { estado.save(juego) }
        cambio?(estado, juego)
    }

    public func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData _: Int64,
                           totalBytesWritten: Int64, totalBytesExpectedToWrite _: Int64) {
        guard let juego = downloadTask.taskDescription else { return }
        avisar(juego, nota: "bajando", enCurso: totalBytesWritten)
    }

    public func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        guard let juego = downloadTask.taskDescription, var pedido = pedido(juego), pedido.siguiente < pedido.archivos.count,
              let http = downloadTask.response as? HTTPURLResponse, http.statusCode == 200 || http.statusCode == 206 else { return }
        let archivo = pedido.archivos[pedido.siguiente]
        // Fase 1: el juego no cambió en la TV a media bajada y el archivo llegó entero. Si no, no se guarda a medias.
        if let version = http.value(forHTTPHeaderField: "X-Game-Version"), version != pedido.version {
            lock.withLock { pedidos[juego]?.pausado = true; pedidos[juego]?.reanudar = nil }
            persistir()
            avisar(juego, nota: "cambió", forzar: true)
            return
        }
        let llegado = (try? location.resourceValues(forKeys: [.fileSizeKey]))?.fileSize.map(Int64.init) ?? -1
        if llegado != archivo.size {
            lock.withLock { pedidos[juego]?.pausado = true; pedidos[juego]?.reanudar = nil }
            persistir()
            avisar(juego, nota: "incompleto", forzar: true)
            return
        }
        // Fase 8: de OneDrive no llega la versión del juego; la huella de cada archivo dice si es el que la TV subió.
        if pedido.deLaNube, let esperado = archivo.sha256, Self.sha256(de: location) != esperado {
            lock.withLock { pedidos[juego]?.pausado = true; pedidos[juego]?.reanudar = nil }
            persistir()
            avisar(juego, nota: "cambió", forzar: true)
            return
        }
        let destino = raiz(pedido).appendingPathComponent(archivo.path)
        do {
            try FileManager.default.createDirectory(at: destino.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? FileManager.default.removeItem(at: destino)
            try FileManager.default.moveItem(at: location, to: destino)
            var excluir = URLResourceValues(); excluir.isExcludedFromBackup = true   // 51 GB no van a iCloud
            var copia = destino; try? copia.setResourceValues(excluir)
        } catch { return }
        // Mientras bajaba, quizá lo quitaste, lo pausaste o pediste «con datos»: se respeta lo de ahora y solo se avanza.
        let sigue = lock.withLock { () -> Bool in
            guard var ahora = pedidos[juego], ahora.siguiente == pedido.siguiente else { return false }
            ahora.siguiente += 1
            ahora.reanudar = nil
            pedidos[juego] = ahora
            return true
        }
        guard sigue else {
            if self.pedido(juego) == nil { try? FileManager.default.removeItem(at: destino) }
            return
        }
        if let p = self.pedido(juego) { guardar(p) }
    }

    public func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        guard let juego = task.taskDescription, let pedido = pedido(juego) else { return }
        if let error = error as NSError? {
            // Cancelada a propósito (pausa, quitar, «con datos»): no es «sin red».
            if pedido.pausado || (error.domain == NSURLErrorDomain && error.code == NSURLErrorCancelled && error.userInfo[NSURLSessionDownloadTaskResumeData] == nil) { return }
            let datos = error.userInfo[NSURLSessionDownloadTaskResumeData] as? Data
            lock.withLock { pedidos[juego]?.reanudar = datos }
            if let p = self.pedido(juego) { guardar(p) }
            // Primero «sin red» (con «Seguir»): si iOS duerme la app antes de que llegue el enlace de la nube, la ficha no
            // se queda en «Bajando» sin avanzar.
            avisar(juego, nota: "sin red", forzar: true)   // se sigue con «Seguir» o al volver a abrir
            if Self.laTVDejoDeContestar(error), !pedido.deLaNube, pedido.cabeEnLaNube, enlaceNube != nil {
                // Saliste de casa o la TV se durmió a media bajada: sigue sola desde tu OneDrive (si la nube tampoco
                // llega, se queda en «sin red»).
                Task { await arrancar(juego, link: nil) }
            }
            return
        }
        let status = (task.response as? HTTPURLResponse)?.statusCode ?? 0
        if pedido.deLaNube, [401, 403, 410].contains(status) {
            // El enlace de OneDrive caducó (duran ~1 h): uno nuevo y sigue. Tres veces seguidas sin avanzar = falló.
            let veces = lock.withLock { () -> Int in renovados[juego, default: 0] += 1; return renovados[juego]! }
            if veces <= 3 {
                lock.withLock { pedidos[juego]?.reanudar = nil }
                persistir()
                Task { await arrancar(juego, link: nil) }
                return
            }
        }
        if status == 503 {
            // La TV ya no tiene la huella de ese archivo: cambió en la TV. «Bajar la versión nueva» pide la lista otra vez.
            lock.withLock { pedidos[juego]?.pausado = true; pedidos[juego]?.reanudar = nil }
            persistir()
            avisar(juego, nota: "cambió", forzar: true)
            return
        }
        guard status == 200 || status == 206 else { avisar(juego, nota: "falló \(status)", forzar: true); return }
        guard let ahora = self.pedido(juego), !ahora.pausado else { return }   // «cambió» o «incompleto»: lo dice la ficha
        lock.withLock { renovados[juego] = nil }
        let link = enlaceTV()
        Task { await arrancar(juego, link: link) }
    }

    /// La TV no contesta (apagada, dormida o ya no estás en su red), a diferencia de no tener internet: con eso la nube
    /// tampoco llega.
    static func laTVDejoDeContestar(_ error: NSError) -> Bool {
        guard error.domain == NSURLErrorDomain else { return false }
        return [NSURLErrorCannotConnectToHost, NSURLErrorTimedOut, NSURLErrorNetworkConnectionLost,
                NSURLErrorCannotFindHost, NSURLErrorDNSLookupFailed].contains(error.code)
    }

    public func urlSessionDidFinishEvents(forBackgroundURLSession session: URLSession) {
        let listo = alTerminarEventos
        alTerminarEventos = nil
        DispatchQueue.main.async { listo?() }
    }
}

/// Cómo va la bajada de un juego, para que Orbital lo diga sin abrir la app de la consola (`EngineLink.downloadStates`).
/// `nota`: bajando, pausa, sin red, listo, quitado, sin TV o «falló <código>».
public struct BajadaEstado: Codable, Sendable, Equatable {
    public let version: String
    public let bajado: Int64
    public let total: Int64
    public let nota: String
    public let fecha: Double

    static func account(_ juego: String) -> String { "bajada.\(juego)" }

    public func save(_ juego: String) {
        guard let data = try? JSONEncoder().encode(self) else { return }
        var query = TVLink.query
        query[kSecAttrAccount as String] = Self.account(juego)
        if SecItemUpdate(query as CFDictionary, [kSecValueData as String: data] as CFDictionary) == errSecItemNotFound {
            query[kSecValueData as String] = data
            query[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
            SecItemAdd(query as CFDictionary, nil)
        }
    }
}

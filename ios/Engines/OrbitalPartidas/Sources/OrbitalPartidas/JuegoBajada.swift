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
        public struct Archivo: Codable, Equatable, Sendable { public var path: String, size: Int64 }
        public var juego: String          // id del iPhone (PhoneGame.id): «emerald», «gow3»…
        public var tv: String             // id del juego en la TV
        public var version: String
        public var archivos: [Archivo]
        public var siguiente = 0
        public var pausado = false
        public var reanudar: Data?
        public var total: Int64 { archivos.reduce(0) { $0 + $1.size } }
        public var listos: Int64 { archivos.prefix(siguiente).reduce(0) { $0 + $1.size } }
    }

    public enum Falla: Error, Equatable { case sinTV, sinEspacio(falta: Int64), sinArchivo, red(Int) }

    /// Dónde queda cada juego: `<carpeta>/<juego>/<ruta de la TV>`. La app de la consola dice cuál (la que lee su motor).
    public let carpeta: URL
    let defaults: UserDefaults
    let identificador: String
    let lock = NSLock()
    var pedidos: [String: Pedido] = [:]
    var ultimoAviso: [String: Date] = [:]
    /// Lo pide `application(_:handleEventsForBackgroundURLSession:)`: se llama cuando el sistema termina de entregar.
    public var alTerminarEventos: (() -> Void)?
    /// Para quien pinte el avance dentro de la app (Orbital con Delta y XeniOS).
    public var cambio: (@Sendable (BajadaEstado, String) -> Void)?
    /// En las pruebas, sin llavero.
    var informa = true
    lazy var sesion: URLSession = {
        let config = identificador.isEmpty ? URLSessionConfiguration.default : URLSessionConfiguration.background(withIdentifier: identificador)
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

    public func pedido(_ juego: String) -> Pedido? { lock.withLock { pedidos[juego] } }

    /// Lo que hay que bajar de un juego, según la TV.
    public static func lista(_ tv: String, link: TVLink, session: URLSession = .shared) async throws -> (version: String, archivos: [Pedido.Archivo]) {
        guard var parts = URLComponents(string: link.base.trimmingCharacters(in: CharacterSet(charactersIn: "/")) + "/api/companion/games/files")
        else { throw Falla.sinTV }
        parts.queryItems = [URLQueryItem(name: "id", value: tv)]
        guard let url = parts.url else { throw Falla.sinTV }
        var req = URLRequest(url: url, timeoutInterval: 30)
        req.setValue("Bearer \(link.key)", forHTTPHeaderField: "Authorization")
        let (data, response) = try await session.data(for: req)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        if status == 404 { throw Falla.sinArchivo }
        guard status == 200 else { throw Falla.red(status) }
        struct Lista: Decodable { let version: String; let files: [Pedido.Archivo] }
        let lista = try JSONDecoder().decode(Lista.self, from: data)
        guard !lista.files.isEmpty, lista.files.allSatisfy({ Self.segura($0.path) }) else { throw Falla.sinArchivo }
        return (lista.version, lista.files)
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

    /// «Bajar»: pide la lista a la TV, revisa el espacio y empieza. Si ya iba, sigue donde iba (si el juego no cambió).
    public func bajar(juego: String, tv: String, link: TVLink? = TVLink.load(), session: URLSession = .shared) async throws {
        guard let link else { throw Falla.sinTV }
        let (version, archivos) = try await Self.lista(tv, link: link, session: session)
        var pedido = Pedido(juego: juego, tv: tv, version: version, archivos: archivos)
        if let antes = self.pedido(juego), antes.version == version, antes.tv == tv {
            pedido = antes; pedido.pausado = false
        } else {
            try? FileManager.default.removeItem(at: carpeta.appendingPathComponent(juego))   // el juego cambió en la TV
        }
        let falta = pedido.total - pedido.listos
        let libre = Self.libre(en: carpeta.deletingLastPathComponent())
        if falta > libre { throw Falla.sinEspacio(falta: falta - libre) }
        guardar(pedido)
        await arrancar(juego, link: link)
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
        guard var pedido = pedido(juego), let link else { return }
        pedido.pausado = false
        guardar(pedido)
        await arrancar(juego, link: link)
    }

    /// «Quitar del iPhone»: para la descarga y borra el juego. La partida no se toca (vive en la TV).
    public func quitar(_ juego: String) async {
        for task in await sesion.allTasks where task.taskDescription == juego { task.cancel() }
        lock.withLock { pedidos[juego] = nil }
        persistir()
        try? FileManager.default.removeItem(at: carpeta.appendingPathComponent(juego))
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
        return req
    }

    func arrancar(_ juego: String, link: TVLink? = TVLink.load()) async {
        guard let pedido = pedido(juego), !pedido.pausado else { return }
        if await sesion.allTasks.contains(where: { $0.taskDescription == juego && $0.state == .running }) { return }
        guard pedido.siguiente < pedido.archivos.count else { avisar(juego, nota: "listo", forzar: true); return }
        let task: URLSessionDownloadTask
        if let datos = pedido.reanudar {
            task = sesion.downloadTask(withResumeData: datos)
            lock.withLock { pedidos[juego]?.reanudar = nil }
        } else if let link, let req = peticion(pedido, link: link) {
            task = sesion.downloadTask(with: req)
        } else { avisar(juego, nota: "sin TV", forzar: true); return }
        task.taskDescription = juego
        task.resume()
        avisar(juego, nota: "bajando", forzar: true)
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
              let status = (downloadTask.response as? HTTPURLResponse)?.statusCode, status == 200 || status == 206 else { return }
        let archivo = pedido.archivos[pedido.siguiente]
        let destino = carpeta.appendingPathComponent(juego).appendingPathComponent(archivo.path)
        do {
            try FileManager.default.createDirectory(at: destino.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? FileManager.default.removeItem(at: destino)
            try FileManager.default.moveItem(at: location, to: destino)
            var excluir = URLResourceValues(); excluir.isExcludedFromBackup = true   // 51 GB no van a iCloud
            var copia = destino; try? copia.setResourceValues(excluir)
        } catch { return }
        pedido.siguiente += 1
        pedido.reanudar = nil
        guardar(pedido)
    }

    public func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        guard let juego = task.taskDescription, let pedido = pedido(juego) else { return }
        if let error = error as NSError? {
            if pedido.pausado { return }
            let datos = error.userInfo[NSURLSessionDownloadTaskResumeData] as? Data
            lock.withLock { pedidos[juego]?.reanudar = datos }
            if let p = self.pedido(juego) { guardar(p) }
            avisar(juego, nota: "sin red", forzar: true)   // se sigue con «Seguir» o al volver a abrir
            return
        }
        let status = (task.response as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 200 || status == 206 else { avisar(juego, nota: "falló \(status)", forzar: true); return }
        Task { await arrancar(juego) }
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

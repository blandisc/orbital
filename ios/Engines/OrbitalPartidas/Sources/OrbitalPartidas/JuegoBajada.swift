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
            /// Fase 4: es un paquete de archivos chicos (un tar sin comprimir que la TV arma al vuelo) y estos son los
            /// archivos que trae, cada uno con su sha256. El paquete no se guarda: se abre en la carpeta del juego.
            public var paquete: [Archivo]?
            public init(path: String, size: Int64, sha256: String? = nil, onedrive: String? = nil, paquete: [Archivo]? = nil) {
                self.path = path; self.size = size; self.sha256 = sha256; self.onedrive = onedrive; self.paquete = paquete
            }
            /// Lo que queda en el iPhone: el archivo mismo o lo que trae su paquete.
            public var piezas: [Archivo] { paquete ?? [self] }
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
        /// LN1-A: cómo bajarlo por la red de casa (la TV dio un pase por archivo y contestó su saludo en la wifi).
        public var casa: Casa?
        /// La red de casa dejó de contestar a media bajada: el resto va por Funnel hasta el siguiente «Bajar» o «Seguir».
        public var casaFallo: Bool?
        /// Un archivo grande baja en trozos a la vez (ver «Trozos»): los que ya llegaron del archivo `siguiente`.
        public var trozos: [Int]?
        /// El tamaño de trozo con que empezó el archivo de ahora: una versión nueva de la app con otro tamaño lo sigue igual.
        public var tamTrozo: Int64?
        /// D4: OneDrive contestó un trozo con el archivo entero (no acepta `Range`): ese juego sigue de la nube en una
        /// conexión, como antes.
        public var nubeSinRangos: Bool?
        /// Todo el juego tiene su id en tu OneDrive: se puede seguir de ahí si la TV no contesta.
        public var cabeEnLaNube: Bool { !archivos.isEmpty && archivos.allSatisfy { $0.onedrive != nil } }
        public init(juego: String, tv: String, version: String, archivos: [Archivo]) {
            self.juego = juego; self.tv = tv; self.version = version; self.archivos = archivos
        }
        public var total: Int64 { archivos.reduce(0) { $0 + $1.size } }
        public var listos: Int64 { archivos.prefix(siguiente).reduce(0) { $0 + $1.size } }
    }

    /// LN1-A: la TV en la red de casa. `pases`: uno por archivo o paquete de esta versión del juego; ninguno lleva la llave
    /// del aparato (por la red de casa va en claro). `orbital`: el saludo de esa TV (otra red con la misma IP no cuenta).
    public struct Casa: Codable, Equatable, Sendable {
        public var base: String, orbital: String, version: String, vence: Double, pases: [String: String]
        public init(base: String, orbital: String, version: String, vence: Double, pases: [String: String]) {
            self.base = base; self.orbital = orbital; self.version = version; self.vence = vence; self.pases = pases
        }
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
    /// LN1-A: probar la red de casa al tocar «Bajar» o «Seguir» (con la app abierta: ahí iOS puede preguntar el permiso de
    /// la red local). Apagado en las apps de consola; Orbital lo prende.
    public var redDeCasa = false
    /// ¿Contesta la TV en la red de casa con su saludo? Una pregunta corta (3 s).
    var saludaCasa: @Sendable (Casa) async -> Bool = { casa in
        guard let url = URL(string: casa.base + "/hola") else { return false }
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 3
        config.timeoutIntervalForResource = 3
        config.protocolClasses = JuegoBajada.protocolosDePrueba + (config.protocolClasses ?? [])   // vacío fuera de las pruebas
        let session = URLSession(configuration: config)
        defer { session.invalidateAndCancel() }
        guard let (data, resp) = try? await session.data(from: url), (resp as? HTTPURLResponse)?.statusCode == 200 else { return false }
        struct Hola: Decodable { let orbital: String }
        return (try? JSONDecoder().decode(Hola.self, from: data))?.orbital == casa.orbital
    }
    /// ¿Sirve el pase? Un byte (`Range: bytes=0-0`, 3 s) antes de seguir un archivo a medias por la red de casa: si la
    /// red de casa lo rechazara ya en la bajada (la TV se reinició y sus pases vencieron), iOS borra lo ya bajado y el
    /// archivo empezaría de cero por Funnel.
    var paseSirve: @Sendable (URLRequest) async -> Bool = { req in
        var prueba = req
        prueba.setValue("bytes=0-0", forHTTPHeaderField: "Range")
        prueba.timeoutInterval = 3
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 3
        config.timeoutIntervalForResource = 3
        config.protocolClasses = JuegoBajada.protocolosDePrueba + (config.protocolClasses ?? [])
        let session = URLSession(configuration: config)
        defer { session.invalidateAndCancel() }
        guard let (_, resp) = try? await session.data(for: prueba) else { return false }
        return [200, 206].contains((resp as? HTTPURLResponse)?.statusCode ?? 0)
    }
    /// Fase 4: ¿el iPhone está con datos ahora? Con «Bajar con wifi», la bajada dice «espera la wifi» y no «bajando».
    public var enDatos: @Sendable () -> Bool = { false }
    var renovados: [String: Int] = [:]
    /// Los enlaces de la nube que ya caducaron, por juego: solo el primer trozo que tropieza con cada uno lo cambia (todos,
    /// no solo el último: un trozo con uno viejo que llega tarde contaba otra renovación; revisión 13 del 14 dic 2026).
    var caducados: [String: Set<URL>] = [:]
    /// Cuándo se pidieron por última vez pases nuevos de la red de casa tras un tropiezo, por juego (una vez por minuto).
    var reintentosCasa: [String: Date] = [:]
    /// Lo que lleva cada trozo en camino, por juego (para la barra).
    var enCaminoTrozos: [String: [Int: Int64]] = [:]
    /// Lo último que llevaba el archivo de ahora (cuál y cuánto), para que la barra no se vaya a cero al pausar.
    var ultimoTiron: [String: (Int, Int64)] = [:]
    let avisos = NSLock()
    /// Los trozos pedidos que aún no terminan, por juego (se apartan antes de pedirlos).
    var pedidosTrozos: [String: Set<Int>] = [:]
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
        config.httpMaximumConnectionsPerHost = 6   // los trozos de un archivo grande van a la vez
        config.timeoutIntervalForRequest = 60
        return URLSession(configuration: config, delegate: self, delegateQueue: nil)
    }()

    /// El carril rápido: una sesión normal, dentro de la app. La de segundo plano la lleva iOS aparte y, con la app fuera de
    /// la vista, la frena mucho (1 dic 2026: Mario Kart, 5 trozos en 7 minutos con la app en segundo plano). Mientras la app
    /// está a la vista o la tarea continua de iOS la mantiene viva (`carrilRapido`), los trozos van por aquí; si eso se
    /// acaba, `alCarrilLento` los pasa a la de segundo plano.
    private var _rapida: URLSession?
    var rapida: URLSession {
        lock.withLock {
            if let r = _rapida { return r }
            let config = URLSessionConfiguration.default
            config.protocolClasses = Self.protocolosDePrueba + (config.protocolClasses ?? [])
            config.httpMaximumConnectionsPerHost = 6
            config.timeoutIntervalForRequest = 60
            config.waitsForConnectivity = true
            let r = URLSession(configuration: config, delegate: self, delegateQueue: nil)
            _rapida = r
            return r
        }
    }
    /// ¿Va el carril rápido? (la app a la vista, o la tarea continua de iOS viva). Sin decir: solo con la app a la vista.
    public var carrilRapido: (@Sendable () -> Bool)?
    func vaRapido() -> Bool { carrilRapido?() ?? aLaVista() }

    /// Las tareas de los dos carriles.
    func todasLasTareas() async -> [URLSessionTask] {
        let r = lock.withLock { _rapida }
        return await sesion.allTasks + (await r?.allTasks ?? [])
    }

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
        parts.queryItems = [URLQueryItem(name: "id", value: tv), URLQueryItem(name: "packs", value: "1")]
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
        struct Paquete: Decodable { let path: String; let size: Int64; let sha256: String?; let onedrive: String?; let files: [String] }
        struct Lista: Decodable { let version: String; let files: [Pedido.Archivo]; let packs: [Paquete]?; let cloud: Bool? }
        let lista = try JSONDecoder().decode(Lista.self, from: data)
        let archivos = try Self.conPaquetes(lista.files, lista.packs?.map { ($0.path, $0.size, $0.sha256, $0.onedrive, $0.files) } ?? [])
        guard !archivos.isEmpty, archivos.allSatisfy({ Self.segura($0.path) && $0.piezas.allSatisfy { Self.segura($0.path) } })
        else { throw Falla.sinArchivo }
        return (lista.version, archivos, lista.cloud == true && archivos.allSatisfy { $0.onedrive != nil })
    }

    /// Fase 4: los paquetes primero (cada uno con sus archivos y el sha256 de cada uno), luego lo que va solo. Un paquete
    /// que nombra un archivo que no está en la lista es una lista rota.
    public static func conPaquetes(_ files: [Pedido.Archivo],
                            _ paquetes: [(path: String, size: Int64, sha256: String?, onedrive: String?, files: [String])]) throws -> [Pedido.Archivo] {
        guard !paquetes.isEmpty else { return files }
        let porRuta = Dictionary(files.map { ($0.path, $0) }, uniquingKeysWith: { a, _ in a })
        var dentro = Set<String>()
        var out: [Pedido.Archivo] = []
        for p in paquetes {
            let miembros = try p.files.map { ruta -> Pedido.Archivo in
                guard var a = porRuta[ruta], a.sha256 != nil, dentro.insert(ruta).inserted else { throw Falla.sinArchivo }
                a.onedrive = nil
                return a
            }
            guard !miembros.isEmpty else { throw Falla.sinArchivo }
            out.append(Pedido.Archivo(path: p.path, size: p.size, sha256: p.sha256, onedrive: p.onedrive, paquete: miembros))
        }
        return out + files.filter { !dentro.contains($0.path) }
    }

    /// LN1-A: los pases de la red de casa, pedidos por Funnel con la llave del aparato. nil si la TV no comparte en la red de
    /// casa (o es de antes), si la dirección no es de una red de casa, o si es de otra versión del juego.
    static func pedirCasa(_ tv: String, version: String, link: TVLink, session: URLSession = .shared) async -> Casa? {
        guard var parts = URLComponents(string: link.base.trimmingCharacters(in: CharacterSet(charactersIn: "/")) + "/api/companion/games/lan")
        else { return nil }
        parts.queryItems = [URLQueryItem(name: "id", value: tv)]
        guard let url = parts.url else { return nil }
        var req = URLRequest(url: url, timeoutInterval: 15)
        req.setValue("Bearer \(link.key)", forHTTPHeaderField: "Authorization")
        guard let (data, resp) = try? await session.data(for: req), (resp as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        struct Info: Decodable { let base: String; let orbital: String; let version: String; let expires: Double; let passes: [String: String] }
        guard let info = try? JSONDecoder().decode(Info.self, from: data), info.version == version,
              let host = URLComponents(string: info.base)?.host, esDeCasa(host) else { return nil }
        return Casa(base: info.base, orbital: info.orbital, version: info.version, vence: info.expires, pases: info.passes)
    }

    /// Solo una IPv4 de red de casa (10/8, 172.16/12, 192.168/16): nunca otra dirección que diga la TV.
    static func esDeCasa(_ host: String) -> Bool {
        let partes = host.split(separator: ".", omittingEmptySubsequences: false)
        // Cuatro números y nada más: «10.x.1.1.1» no cuenta.
        guard partes.count == 4, partes.allSatisfy({ !$0.isEmpty && $0.count <= 3 && $0.allSatisfy { $0.isASCII && $0.isNumber } })
        else { return false }
        let p = partes.compactMap { Int($0) }
        guard p.count == 4, p.allSatisfy({ (0...255).contains($0) }) else { return false }
        return p[0] == 10 || (p[0] == 172 && (16...31).contains(p[1])) || (p[0] == 192 && p[1] == 168)
    }

    // MARK: Trozos

    /// Rastro de las bajadas en trozos (`Library/Caches/juegos-rastro.log` de la app; se lee desde la Mac con
    /// `devicectl`): qué trozo se pidió, cuál llegó y por qué no contó. Se recorta a 256 KB.
    func rastro(_ texto: String) {
        guard informa else { return }   // las pruebas no escriben en la Mac
        let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first ?? carpeta
        let archivo = caches.appendingPathComponent("juegos-rastro.log")
        try? FileManager.default.createDirectory(at: archivo.deletingLastPathComponent(), withIntermediateDirectories: true)
        let linea = Data("\(ISO8601DateFormatter().string(from: Date())) \(texto)\n".utf8)
        if let tam = (try? archivo.resourceValues(forKeys: [.fileSizeKey]))?.fileSize, tam > 256 << 10 { try? FileManager.default.removeItem(at: archivo) }
        if let fh = try? FileHandle(forWritingTo: archivo) {
            _ = try? fh.seekToEnd(); try? fh.write(contentsOf: linea); try? fh.close()
        } else {
            try? linea.write(to: archivo)
        }
    }

    /// Un archivo grande de la TV baja en trozos de `tamTrozo`, `trozosALaVez` a la vez, cada uno con su `Range`: por la
    /// wifi una sola conexión no pasaba de ~5,7 MB/s aunque la wifi daba ~30 (1 dic 2026). Los trozos se escriben en su
    /// lugar en un archivo aparte (`.trozos/<juego>/<n>.part`, que ninguna app de consola lee) y, completo, va al juego.
    /// Un trozo cortado se vuelve a pedir entero; los que ya llegaron se quedan (también al pausar o cerrar la app).
    nonisolated(unsafe) public static var tamTrozo: Int64 = 128 << 20   // menos arranques entre trozos (cada uno pide conexión nueva)
    nonisolated(unsafe) public static var minimoParaTrozos: Int64 = 256 << 20
    nonisolated(unsafe) public static var trozosALaVez = 6   // 4 daban ~13,5 MB/s por la wifi (1 dic 2026)
    /// D4 (6 dic 2026): de tu OneDrive también va en trozos, con 4 a la vez para empezar (sin medir aún con un juego real).
    nonisolated(unsafe) public static var trozosNubeALaVez = 4
    /// Cuánto se usa el mismo enlace de OneDrive para los trozos de un archivo (duran ~1 h; se pide otro antes). Si aun
    /// así caduca a mitad (401/403/410), se pide otro y el trozo se vuelve a pedir.
    nonisolated(unsafe) public static var vidaEnlaceNube: TimeInterval = 45 * 60
    func aLaVez(_ pedido: Pedido) -> Int { pedido.deLaNube ? Self.trozosNubeALaVez : Self.trozosALaVez }
    /// ¿La app está a la vista? Con la app en segundo plano iOS tarda en arrancar las tareas nuevas: al irse, se forman
    /// de una vez todos los trozos que faltan del archivo en curso (la sesión lleva 6 a la vez) y no se esperan uno por uno.
    public var aLaVista: @Sendable () -> Bool = { true }

    /// El juego de una tarea: «gow3» o «gow3#trozo:7».
    static func juegoDe(_ task: URLSessionTask) -> String? {
        task.taskDescription.map { String($0.split(separator: "#", maxSplits: 1, omittingEmptySubsequences: false)[0]) }
    }

    static func trozoDe(_ task: URLSessionTask) -> Int? {
        guard let d = task.taskDescription, let r = d.range(of: "#trozo:") else { return nil }
        return d[r.upperBound...].split(separator: ":").first.flatMap { Int($0) }
    }

    /// De qué archivo del juego es un trozo (nil en los de antes, que no lo decían).
    static func archivoDeTrozo(_ task: URLSessionTask) -> Int? {
        guard let d = task.taskDescription, let r = d.range(of: "#trozo:") else { return nil }
        let partes = d[r.upperBound...].split(separator: ":")
        return partes.count > 1 ? Int(partes[1]) : nil
    }

    func usaTrozos(_ pedido: Pedido) -> Bool {
        guard pedido.siguiente < pedido.archivos.count else { return false }
        let archivo = pedido.archivos[pedido.siguiente]
        // D4: de la nube también, salvo que OneDrive ya dijera que no acepta rangos.
        if pedido.deLaNube, pedido.nubeSinRangos == true || archivo.onedrive == nil { return false }
        return archivo.paquete == nil && archivo.size >= Self.minimoParaTrozos
    }

    static func cuantosTrozos(_ size: Int64, tam: Int64 = tamTrozo) -> Int { Int((size + tam - 1) / tam) }

    static func rangoTrozo(_ k: Int, de size: Int64, tam: Int64 = tamTrozo) -> (desde: Int64, hasta: Int64) {
        let desde = Int64(k) * tam
        return (desde, min(desde + tam, size) - 1)
    }

    /// El tamaño de trozo del archivo de ahora (el de cuando empezó; uno nuevo, el de esta versión).
    func tam(_ pedido: Pedido) -> Int64 { pedido.tamTrozo ?? Self.tamTrozo }

    func carpetaDeTrozos(_ juego: String) -> URL {
        carpeta.appendingPathComponent(".trozos", isDirectory: true).appendingPathComponent(juego, isDirectory: true)
    }

    func archivoDeTrozos(_ pedido: Pedido) -> URL {
        // El tamaño del trozo va en el nombre: si cambia entre versiones de la app, los trozos de antes no se mezclan con
        // los de ahora (el archivo no está y el archivo empieza limpio).
        carpetaDeTrozos(pedido.juego).appendingPathComponent("\(pedido.siguiente)-\(tam(pedido)).part")
    }

    /// Lo que ya llegó del archivo en curso (para la barra).
    func trozosListos(_ juego: String) -> Int64 {
        guard let pedido = pedido(juego), pedido.siguiente < pedido.archivos.count else { return 0 }
        let size = pedido.archivos[pedido.siguiente].size
        return (pedido.trozos ?? []).reduce(0) { total, k in
            let r = Self.rangoTrozo(k, de: size, tam: tam(pedido))
            return total + r.hasta - r.desde + 1
        }
    }

    func olvidarTrozos(_ pedido: inout Pedido) {
        pedido.trozos = nil
        try? FileManager.default.removeItem(at: carpetaDeTrozos(pedido.juego))
        huellaLock.withLock { huellas[pedido.juego] = nil }
    }

    /// Pide los trozos que faltan hasta tener `trozosALaVez` en camino.
    func arrancarTrozos(_ pedido: Pedido, req: URLRequest) async {
        let juego = pedido.juego
        let archivo = pedido.archivos[pedido.siguiente]
        // Con lo de ahora, no con la copia de quien llamó: un aviso atrasado de un trozo no recrea el archivo de en medio
        // de un archivo que ya terminó (ni le pone trozos al que sigue).
        // Empezar el archivo de en medio va dentro del candado: dos llamadas a la vez no lo crean dos veces (la segunda lo
        // vaciaba con trozos ya escritos).
        let sigue = lock.withLock { () -> Bool in
            guard let ahora = pedidos[juego], ahora.siguiente == pedido.siguiente, !ahora.pausado else { return false }
            let parte = archivoDeTrozos(ahora)
            if ahora.trozos == nil || !FileManager.default.fileExists(atPath: parte.path) {
                try? FileManager.default.createDirectory(at: parte.deletingLastPathComponent(), withIntermediateDirectories: true)
                FileManager.default.createFile(atPath: parte.path, contents: nil)   // sin el archivo, lo hecho no cuenta
                Self.sinRespaldo(parte)
                pedidos[juego]?.trozos = []
                pedidos[juego]?.tamTrozo = tam(ahora)
                pedidosTrozos[juego] = nil
            }
            return true
        }
        guard sigue else { return }
        persistir()
        guard let pedido = self.pedido(juego) else { return }
        let porTrozo = tam(pedido)   // no «tam»: un local que tapa a `tam(_:)` usado antes en el cierre tumbaba Xcode 26.3 (la CI, 2 dic 2026)
        let hechos = Set(pedido.trozos ?? [])
        let trozos = await todasLasTareas().filter { Self.trozoDe($0) != nil && $0.state == .running }
        let enCamino = Set(trozos.filter { Self.juegoDe($0) == juego }.compactMap { Self.trozoDe($0) })
        // Lo pedido y aún sin terminar cuenta como en camino: dos llamadas a la vez no piden el mismo trozo dos veces.
        let reservados = lock.withLock { pedidosTrozos[juego] ?? [] }
        let faltan = (0..<Self.cuantosTrozos(archivo.size, tam: porTrozo)).filter { !hechos.contains($0) && !enCamino.contains($0) && !reservados.contains($0) }
        // Dos juegos a la vez se reparten las conexiones (1 dic 2026: Luigi's Mansion se quedaba en 0 detrás de los trozos que
        // Mario Kart ya tenía formados). Los del otro que ni empezaron, más allá de su parte, se sueltan; se vuelven a pedir
        // cuando les toque. En segundo plano se forman todos (iOS tarda en arrancar tareas nuevas) y no se suelta nada.
        let otros = Set(trozos.compactMap { Self.juegoDe($0) }).subtracting([juego])
        let cuota = max(2, aLaVez(pedido) / (otros.count + 1))
        let rellena = vaRapido()
        if rellena {
            for otro in otros {
                let suyos = trozos.filter { Self.juegoDe($0) == otro }
                let sinEmpezar = suyos.filter { $0.countOfBytesReceived == 0 }.sorted { (Self.trozoDe($0) ?? 0) > (Self.trozoDe($1) ?? 0) }
                for t in sinEmpezar.prefix(max(0, suyos.count - cuota)) {
                    t.cancel()
                    if let k = Self.trozoDe(t) { lock.withLock { _ = pedidosTrozos[otro]?.remove(k) } }
                }
            }
        }
        let ocupados = enCamino.union(reservados).count
        let lugares = rellena ? max(0, (otros.isEmpty ? aLaVez(pedido) : cuota) - ocupados) : faltan.count
        let pedir = lock.withLock { () -> [Int] in
            let ya = pedidosTrozos[juego] ?? []
            let estos = Array(faltan.filter { !ya.contains($0) }.prefix(lugares))
            pedidosTrozos[juego, default: []].formUnion(estos)
            return estos
        }
        rastro("\(juego) pide \(pedir) con \(otros.count) más, hechos \(hechos.count)/\(Self.cuantosTrozos(archivo.size, tam: porTrozo)) en camino \(enCamino.sorted()) rápido \(rellena)")
        for k in pedir {
            let r = Self.rangoTrozo(k, de: archivo.size, tam: porTrozo)
            var trozo = req
            trozo.setValue("bytes=\(r.desde)-\(r.hasta)", forHTTPHeaderField: "Range")
            let task = (rellena ? rapida : sesion).downloadTask(with: trozo)
            // Con el archivo al que pertenece: un trozo atrasado del archivo anterior no se escribe en el que sigue.
            task.taskDescription = "\(juego)#trozo:\(k):\(pedido.siguiente)"
            task.resume()
        }
        avisar(juego, nota: esperaWifi(pedido) ? "espera wifi" : "bajando", enCurso: trozosListos(juego), forzar: true)
    }

    /// Llegó un trozo: se escribe en su lugar. Con el último, el archivo va al juego y se sigue con el siguiente.
    func llegoTrozo(_ k: Int, _ task: URLSessionDownloadTask, _ location: URL) {
        let status = (task.response as? HTTPURLResponse)?.statusCode ?? 0
        guard let juego = Self.juegoDe(task), var pedido = pedido(juego), usaTrozos(pedido), pedido.trozos != nil,
              let http = task.response as? HTTPURLResponse, http.statusCode == 206 else {
            rastro("\(task.taskDescription ?? "?") llegó y no cuenta: status \(status), pedido \(pedido(Self.juegoDe(task) ?? "") != nil)")
            return
        }
        if let de = Self.archivoDeTrozo(task), de != pedido.siguiente {
            rastro("\(juego)#\(k) es del archivo \(de) y va el \(pedido.siguiente): no se escribe")
            return
        }
        let archivo = pedido.archivos[pedido.siguiente]
        if let version = http.value(forHTTPHeaderField: "X-Game-Version"), version != pedido.version {
            olvidarTrozos(&pedido)
            pedido.pausado = true; pedido.reanudar = nil
            guardar(pedido, olvidando: true)
            avisar(juego, nota: "cambió", forzar: true)
            return
        }
        let r = Self.rangoTrozo(k, de: archivo.size, tam: tam(pedido))
        let llegado = (try? location.resourceValues(forKeys: [.fileSizeKey]))?.fileSize.map(Int64.init) ?? -1
        // Solo el trozo pedido, entero y de este archivo (mismo tamaño total; si no, se vuelve a pedir al terminar la tarea).
        guard llegado == r.hasta - r.desde + 1,
              http.value(forHTTPHeaderField: "Content-Range").map({ $0 == "bytes \(r.desde)-\(r.hasta)/\(archivo.size)" }) ?? true else {
            rastro("\(juego)#\(k) tamaño \(llegado) de \(r.hasta - r.desde + 1), rango \(http.value(forHTTPHeaderField: "Content-Range") ?? "-")")
            return
        }
        let parte = archivoDeTrozos(pedido)
        // Un trozo repetido que llega cuando el archivo ya terminó (o se pausó y se quitó): no es «sin espacio».
        guard lock.withLock({ pedidos[juego]?.siguiente == pedido.siguiente && pedidos[juego]?.trozos != nil }),
              FileManager.default.fileExists(atPath: parte.path) else {
            rastro("\(juego)#\(k) atrasado o sin archivo de en medio")
            return
        }
        do {
            let entrada = try FileHandle(forReadingFrom: location)
            defer { try? entrada.close() }
            let salida = try FileHandle(forWritingTo: parte)
            defer { try? salida.close() }
            try salida.seek(toOffset: UInt64(r.desde))
            while let datos = try entrada.read(upToCount: 4 << 20), !datos.isEmpty { try salida.write(contentsOf: datos) }
        } catch {
            lock.withLock { pedidos[juego]?.pausado = true }
            persistir()
            avisar(juego, nota: "sin espacio", forzar: true)
            return
        }
        let completo = lock.withLock { () -> Bool in
            guard var ahora = pedidos[juego], ahora.siguiente == pedido.siguiente, var hechos = ahora.trozos else { return false }
            if !hechos.contains(k) { hechos.append(k) }
            ahora.trozos = hechos
            pedidos[juego] = ahora
            return hechos.count == Self.cuantosTrozos(archivo.size, tam: tam(ahora))
        }
        persistir()
        lock.withLock { renovados[juego] = nil }   // el enlace de la nube sirvió
        rastro("\(juego)#\(k) listo")
        // D6: la huella avanza mientras llegan los trozos en orden (lo recién escrito, sin esperar al final).
        let revisa = pedido.deLaNube ? archivo.sha256 : nil
        if revisa != nil {
            let hechos = Set(lock.withLock { pedidos[juego]?.trozos ?? [] })
            avanzarHuella(juego, archivo: pedido.siguiente, size: archivo.size, tam: tam(pedido), hechos: hechos, parte: parte)
        }
        guard completo else { return }
        var revisarDespues = false
        if let esperado = revisa {
            switch huellaTerminada(juego, archivo: pedido.siguiente, size: archivo.size) {
            case .some(esperado): break
            case .some:
                // De la nube llegó otro archivo (el juego cambió): no se guarda.
                lock.withLock { pedidos[juego]?.pausado = true; pedidos[juego]?.reanudar = nil }
                if var p = self.pedido(juego) { olvidarTrozos(&p); guardar(p, olvidando: true) }
                avisar(juego, nota: "cambió", forzar: true)
                return
            case .none: revisarDespues = true   // la app se cerró a media huella: se revisa aparte, sin frenar lo que sigue
            }
        }
        let destino = raiz(pedido).appendingPathComponent(archivo.path)
        do {
            try FileManager.default.createDirectory(at: destino.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Self.ponerEnSuLugar(parte, en: destino)
            Self.sinRespaldo(destino)
        } catch {
            lock.withLock { pedidos[juego]?.pausado = true }
            persistir()
            avisar(juego, nota: "sin espacio", forzar: true)
            return
        }
        lock.withLock {
            guard var ahora = pedidos[juego], ahora.siguiente == pedido.siguiente else { return }
            ahora.siguiente += 1
            ahora.trozos = nil
            ahora.reanudar = nil
            pedidos[juego] = ahora
            enCaminoTrozos[juego] = nil
            pedidosTrozos[juego] = nil
        }
        try? FileManager.default.removeItem(at: carpetaDeTrozos(juego))
        persistir()
        if revisarDespues, let esperado = revisa { verificarDespues(juego, archivo: pedido.siguiente, en: destino, esperado: esperado) }
    }

    // MARK: Huella (D6)

    /// La huella del archivo en trozos que va, hasta donde llegaron los trozos en orden. Solo en memoria: si la app se
    /// cierra, lo que falte se revisa al final, aparte.
    struct Huella { var archivo: Int; var tam: Int64; var hash = SHA256(); var hasta: Int64 = 0 }
    let huellaLock = NSLock()
    var huellas: [String: Huella] = [:]
    /// Archivos ya guardados cuya huella aún se revisa (el juego no dice «listo» hasta que terminen).
    var verificando: [String: Set<Int>] = [:]

    func avanzarHuella(_ juego: String, archivo indice: Int, size: Int64, tam porTrozo: Int64, hechos: Set<Int>, parte: URL) {
        huellaLock.withLock {
            var h = huellas[juego].flatMap { $0.archivo == indice && $0.tam == porTrozo ? $0 : nil } ?? Huella(archivo: indice, tam: porTrozo)
            // Un archivo empezado antes de cerrar la app: sin lo del principio, la huella ya no se puede seguir aquí.
            guard h.hasta > 0 || hechos.contains(0) else { return }
            guard let fh = try? FileHandle(forReadingFrom: parte) else { huellas[juego] = nil; return }
            defer { try? fh.close() }
            while h.hasta < size, hechos.contains(Int(h.hasta / porTrozo)) {
                let r = Self.rangoTrozo(Int(h.hasta / porTrozo), de: size, tam: porTrozo)
                do { try fh.seek(toOffset: UInt64(r.desde)) } catch { huellas[juego] = nil; return }
                var falta = r.hasta - r.desde + 1
                while falta > 0, let d = try? fh.read(upToCount: Int(min(falta, 4 << 20))), !d.isEmpty {
                    h.hash.update(data: d); falta -= Int64(d.count)
                }
                guard falta == 0 else { huellas[juego] = nil; return }
                h.hasta = r.hasta + 1
            }
            huellas[juego] = h
        }
    }

    /// La huella completa del archivo, si se llevó entera mientras bajaba (nil: hay que leerlo).
    func huellaTerminada(_ juego: String, archivo indice: Int, size: Int64) -> String? {
        huellaLock.withLock {
            defer { huellas[juego] = nil }
            guard let h = huellas[juego], h.archivo == indice, h.hasta == size else { return nil }
            return h.hash.finalize().map { String(format: "%02x", $0) }.joined()
        }
    }

    /// Revisa la huella de un archivo ya guardado sin frenar el siguiente (D6). Si no es la esperada: se borra, la bajada
    /// vuelve a ese archivo en pausa y dice «cambió».
    func verificarDespues(_ juego: String, archivo indice: Int, en destino: URL, esperado: String) {
        lock.withLock { _ = verificando[juego, default: []].insert(indice) }
        Task.detached(priority: .utility) { [self] in
            let bien = Self.sha256(de: destino) == esperado
            await terminoVerificar(juego, archivo: indice, en: destino, bien: bien)
        }
    }

    func terminoVerificar(_ juego: String, archivo indice: Int, en destino: URL, bien: Bool) async {
        lock.withLock { _ = verificando[juego]?.remove(indice); if verificando[juego]?.isEmpty == true { verificando[juego] = nil } }
        guard !bien else {
            // Era lo último que faltaba: ahora sí, «listo».
            if let p = pedido(juego), p.siguiente >= p.archivos.count, !p.pausado { await arrancar(juego, link: nil) }
            return
        }
        let siguia = lock.withLock { () -> Bool in
            guard var ahora = pedidos[juego] else { return false }
            ahora.pausado = true; ahora.reanudar = nil
            if ahora.siguiente > indice { ahora.siguiente = indice; ahora.trozos = nil }
            pedidos[juego] = ahora
            pedidosTrozos[juego] = nil
            return true
        }
        try? FileManager.default.removeItem(at: destino)
        guard siguia else { return }
        for task in await todasLasTareas() where Self.juegoDe(task) == juego { task.cancel() }
        try? FileManager.default.removeItem(at: carpetaDeTrozos(juego))
        persistir()
        avisar(juego, nota: "cambió", forzar: true)
    }

    /// De qué archivo es una bajada de un tirón («gow3#archivo:2»; nil en las de antes).
    static func archivoDeTiron(_ task: URLSessionTask) -> Int? {
        guard let d = task.taskDescription, let r = d.range(of: "#archivo:") else { return nil }
        return Int(d[r.upperBound...])
    }

    /// La app se fue a segundo plano: cada juego que baja en trozos deja formados todos los que le faltan.
    /// ¿Hay bajadas guardadas? (sin abrir la sesión de fondo si no hay nada).
    public static func hayPedidos(_ defaults: UserDefaults = .standard) -> Bool { defaults.data(forKey: llave) != nil }

    /// Al abrir la app o volver a ella: lo que bajaba y no tiene nada en camino (iOS canceló sus tareas al cerrarla a la
    /// fuerza o al actualizarla, o se fue la red) sigue solo, sin tocar «Seguir». Lo pausado y lo terminado no se toca.
    public func seguirLasQueIban() async {
        let juegos = lock.withLock { pedidos.values.filter { !$0.pausado && $0.siguiente < $0.archivos.count }.map(\.juego) }
        guard !juegos.isEmpty else { return }
        let conTareas = Set(await todasLasTareas().filter { $0.state == .running }.compactMap { Self.juegoDe($0) })
        let link = enlaceTV()
        for juego in juegos where !conTareas.contains(juego) {
            rastro("\(juego) sin nada en camino: sigue solo")
            await arrancar(juego, link: link)
        }
    }

    public func alIrseAlFondo() async {
        rastro("la app se fue a segundo plano (carril rápido: \(vaRapido()))")
        if vaRapido() { return }   // la tarea continua la mantiene viva: siguen igual de rápido
        await alCarrilLento()
    }

    /// Volviste a la app (o la tarea continua arrancó): lo formado en segundo plano que ni empezó pasa al carril rápido, y lo
    /// que se quedó sin nada en camino sigue.
    public func alCarrilRapido() async {
        let lentas = await sesion.allTasks.filter { Self.trozoDe($0) != nil && $0.state == .running && $0.countOfBytesReceived == 0 }
        rastro("carril rápido: \(lentas.count) trozos sin empezar vuelven")
        for t in lentas {
            t.cancel()
            if let j = Self.juegoDe(t), let k = Self.trozoDe(t) { lock.withLock { _ = pedidosTrozos[j]?.remove(k) } }
        }
        let juegos = lock.withLock { pedidos.values.filter { !$0.pausado && $0.siguiente < $0.archivos.count }.map(\.juego) }
        let link = enlaceTV()
        for juego in juegos { await arrancar(juego, link: link) }
    }

    /// Se acabó el carril rápido (iOS terminó la tarea continua, o te fuiste sin ella): lo que iba en él pasa a la sesión de
    /// segundo plano, todo formado de una vez. Lo a medias de esos trozos se vuelve a pedir.
    public func alCarrilLento() async {
        let r = lock.withLock { _rapida }
        let suyas = await r?.allTasks ?? []
        rastro("carril lento: \(suyas.count) trozos pasan a segundo plano")
        for t in suyas { t.cancel() }
        let movidos = Set(suyas.compactMap { Self.juegoDe($0) })
        lock.withLock { for j in movidos { pedidosTrozos[j] = nil } }
        let juegos = lock.withLock { pedidos.values.filter { !$0.pausado && $0.trozos != nil }.map(\.juego) }
        let link = enlaceTV()
        for juego in juegos { await arrancar(juego, link: link) }
    }

    /// Tras un tropiezo de la red de casa: pases nuevos si pasó un minuto desde el último intento para este juego (`forzar`:
    /// el pase de lo a medias ya no sirve, y es el primer intento de esta vuelta). true si se volvió a pedir.
    func volverACasa(_ pedido: inout Pedido, link: TVLink?, forzar: Bool = false) async -> Bool {
        guard redDeCasa, !pedido.deLaNube, link != nil else { return false }
        let ahora = Date()
        let toca = lock.withLock { () -> Bool in
            if let antes = reintentosCasa[pedido.juego], ahora.timeIntervalSince(antes) < 60, !forzar { return false }
            if forzar, let antes = reintentosCasa[pedido.juego], ahora.timeIntervalSince(antes) < 1 { return false }
            reintentosCasa[pedido.juego] = ahora
            return true
        }
        guard toca else { return false }
        await revisarCasa(&pedido, link: link, session: .shared)
        return true
    }

    static func esPeticionDeCasa(_ req: URLRequest) -> Bool {
        guard let url = req.url else { return false }
        return url.path == "/archivo" && url.host.map(esDeCasa) == true
    }

    /// Al tocar «Bajar» o «Seguir» (app abierta): ¿se puede bajar por la red de casa? Pide los pases y saluda a la TV ahí.
    func revisarCasa(_ pedido: inout Pedido, link: TVLink?, session: URLSession) async {
        guard redDeCasa, !pedido.deLaNube, let link else { return }
        if let casa = await Self.pedirCasa(pedido.tv, version: pedido.version, link: link, session: session), await saludaCasa(casa) {
            pedido.casa = casa
        } else {
            pedido.casa = nil
        }
        pedido.casaFallo = nil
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
            lock.withLock { renovados[juego] = nil }   // quitar la pausa empieza la cuenta de enlaces desde cero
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
            lock.withLock { renovados[juego] = nil }   // quitar la pausa empieza la cuenta de enlaces desde cero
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
        await revisarCasa(&pedido, link: link, session: session)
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
        // Lo ya bajado, pieza por pieza (un paquete cuenta por los archivos que trae): así un juego que antes vino archivo
        // por archivo y ahora viene en paquetes (o al revés) no se vuelve a bajar.
        struct Pieza: Hashable { let path: String; let size: Int64; let sha256: String }
        let completos = Set((antes.map { Array($0.archivos.prefix($0.siguiente)) } ?? []).flatMap(\.piezas)
            .compactMap { a in a.sha256.map { Pieza(path: a.path, size: a.size, sha256: $0) } })
        let iguales = nuevo.archivos.filter { archivo in
            archivo.piezas.allSatisfy { pieza in
                guard let sha = pieza.sha256 else { return false }
                return completos.contains(Pieza(path: pieza.path, size: pieza.size, sha256: sha))
                    && FileManager.default.fileExists(atPath: base.appendingPathComponent(pieza.path).path)
            }
        }
        let quedan = Set(iguales.flatMap(\.piezas).map(\.path))
        let guardados = Set(iguales.map(\.path))
        // Rutas relativas del enumerador: sin recortar letras de una ruta absoluta (/var contra /private/var).
        if let todos = FileManager.default.enumerator(atPath: base.path) {
            for case let relativa as String in todos where todos.fileAttributes?[.type] as? FileAttributeType == .typeRegular {
                if !quedan.contains(relativa) { try? FileManager.default.removeItem(at: base.appendingPathComponent(relativa)) }
            }
        }
        var pedido = nuevo
        pedido.archivos = iguales + nuevo.archivos.filter { !guardados.contains($0.path) }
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
        for task in await todasLasTareas() where Self.juegoDe(task) == juego {
            // Un trozo se vuelve a pedir entero (es chico); solo una bajada de un tirón guarda lo suyo para reanudar.
            if Self.trozoDe(task) == nil, let bajada = task as? URLSessionDownloadTask {
                let datos = await bajada.cancelByProducingResumeData()
                lock.withLock { pedidos[juego]?.reanudar = datos }
                if let p = self.pedido(juego) { guardar(p) }
            } else { task.cancel() }
        }
        lock.withLock { pedidosTrozos[juego] = nil }
        avisar(juego, nota: "pausa")
    }

    public func seguir(_ juego: String, link: TVLink? = TVLink.load()) async {
        guard var pedido = pedido(juego), link != nil || (pedido.cabeEnLaNube && enlaceNube != nil) else { return }
        pedido.pausado = false
        // «Seguir» empieza la cuenta de enlaces desde cero, también después de «Pausar» o «sin red» a media cuenta
        // (revisión 15 del 14 dic 2026: arrastraba la cuenta y se rendía con un solo enlace nuevo).
        lock.withLock { renovados[juego] = nil }
        await revisarCasa(&pedido, link: link, session: .shared)
        guardar(pedido)
        await arrancar(juego, link: link)
    }

    /// «Quitar del iPhone»: para la descarga y borra el juego. La partida no se toca (vive en la TV).
    /// `motor`: por si ya no queda el pedido (se borra también su carpeta en la de la app de consola).
    public func quitar(_ juego: String, motor: String? = nil) async {
        for task in await todasLasTareas() where Self.juegoDe(task) == juego { task.cancel() }
        let antes = lock.withLock { pedidosTrozos[juego] = nil; return pedidos.removeValue(forKey: juego) }
        persistir()
        for lugar in Set([raiz(juego, motor: antes?.motor ?? motor), raiz(juego, motor: nil)]) {
            try? FileManager.default.removeItem(at: lugar)
        }
        try? FileManager.default.removeItem(at: carpetaDeTrozos(juego))
        avisar(juego, nota: "quitado", forzar: true)
    }

    // MARK: por dentro

    /// Guarda el pedido sin regresar lo bajado: quien llama pudo traer una copia de antes de esperar a la red (pases, la
    /// TV, la nube) y mientras tanto llegaron trozos o acabó un archivo. Solo `olvidando` (cambió el juego, pasa a la nube)
    /// suelta los trozos a propósito. (1 dic 2026: una copia vieja regresaba `siguiente` y el archivo empezaba de cero.)
    func guardar(_ pedido: Pedido, olvidando: Bool = false) {
        lock.withLock {
            var nuevo = pedido
            if let ahora = pedidos[pedido.juego], ahora.version == nuevo.version, ahora.tv == nuevo.tv,
               ahora.archivos.map(\.path) == nuevo.archivos.map(\.path) {
                if ahora.siguiente > nuevo.siguiente {
                    nuevo.siguiente = ahora.siguiente; nuevo.trozos = ahora.trozos; nuevo.reanudar = ahora.reanudar
                    nuevo.tamTrozo = ahora.tamTrozo
                } else if ahora.siguiente == nuevo.siguiente, !olvidando, let hechos = ahora.trozos {
                    nuevo.trozos = Array(Set(hechos).union(nuevo.trozos ?? [])).sorted()
                    nuevo.tamTrozo = ahora.tamTrozo ?? nuevo.tamTrozo
                }
            }
            pedidos[pedido.juego] = nuevo
        }
        persistir()
    }

    /// Dentro del candado: dos escrituras a la vez no dejan guardada la más vieja.
    func persistir() {
        lock.withLock { defaults.set(try? JSONEncoder().encode(pedidos), forKey: Self.llave) }
    }

    func peticion(_ pedido: Pedido, link: TVLink?) -> URLRequest? {
        guard pedido.siguiente < pedido.archivos.count else { return nil }
        if let req = peticionDeCasa(pedido) { return req }
        guard let link,
              var parts = URLComponents(string: link.base.trimmingCharacters(in: CharacterSet(charactersIn: "/")) + "/api/companion/games/file")
        else { return nil }
        parts.queryItems = [URLQueryItem(name: "id", value: pedido.tv), URLQueryItem(name: "path", value: pedido.archivos[pedido.siguiente].path),
                            URLQueryItem(name: "packs", value: "1")]
        guard let url = parts.url else { return nil }
        var req = URLRequest(url: url)
        req.setValue("Bearer \(link.key)", forHTTPHeaderField: "Authorization")
        Self.red(&req, pedido)
        return req
    }

    /// LN1-A: el archivo que sigue por la red de casa, con su pase y sin la llave del aparato. nil: por Funnel (no hay red
    /// de casa, falló en esta bajada, venció o no hay pase para ese archivo).
    func peticionDeCasa(_ pedido: Pedido) -> URLRequest? {
        guard let casa = pedido.casa, pedido.casaFallo != true, casa.version == pedido.version,
              casa.vence > Date().timeIntervalSince1970, pedido.siguiente < pedido.archivos.count else { return nil }
        let archivo = pedido.archivos[pedido.siguiente]
        guard let pase = casa.pases[archivo.path], var parts = URLComponents(string: casa.base + "/archivo") else { return nil }
        parts.queryItems = [URLQueryItem(name: "id", value: pedido.tv), URLQueryItem(name: "path", value: archivo.path),
                            URLQueryItem(name: "v", value: pedido.version), URLQueryItem(name: "pase", value: pase)]
        guard let url = parts.url else { return nil }
        var req = URLRequest(url: url)
        Self.red(&req, pedido)
        return req
    }

    /// La petición iba por la red de casa (para saber si pasar a Funnel cuando falla).
    /// Se ve en la dirección misma (`http://<IPv4 de casa>/archivo`) y no en la de ahora de la TV: si el router le cambió
    /// la dirección a media bajada, el tropiezo de la tarea vieja también pasa a Funnel.
    static func fueDeCasa(_ task: URLSessionTask, _ pedido: Pedido) -> Bool {
        guard let url = (task.originalRequest ?? task.currentRequest)?.url else { return false }
        return url.scheme == "http" && url.path == "/archivo" && url.host.map(esDeCasa) == true
    }

    func arrancar(_ juego: String, link: TVLink? = TVLink.load()) async {
        guard var pedido = pedido(juego), !pedido.pausado else { return }
        // Si va de un tirón, ya va. Si va en trozos, se sigue: hay que llenar los lugares de los que terminaron.
        let corriendo = await todasLasTareas().filter { Self.juegoDe($0) == juego && $0.state == .running }
        if corriendo.contains(where: { Self.trozoDe($0) == nil }) { return }
        guard pedido.siguiente < pedido.archivos.count else {
            // D6: una huella que aún se revisa aparte: «listo» cuando termine (`terminoVerificar`).
            if lock.withLock({ verificando[juego]?.isEmpty == false }) { return }
            avisar(juego, nota: "listo", forzar: true); return
        }
        // D4: la nube también va en trozos del mismo tamaño, así que lo que ya llegó de la TV se queda al pasar a la nube
        // (antes, con mucho bajado en trozos, esperaba a la TV para no tirarlo). La huella de la nube lo revisa al final.
        if !pedido.deLaNube, link == nil, pedido.cabeEnLaNube, enlaceNube != nil {
            pedido.nube = true; pedido.respaldo = true; pedido.reanudar = nil   // la TV no contesta: sigue de tu OneDrive
            lock.withLock { pedidos[juego]?.reanudar = nil }
            guardar(pedido)
        } else if pedido.deLaNube, pedido.respaldo == true, let link, pedido.reanudar == nil, pedido.trozos == nil, await tvContesta(link) {
            pedido.nube = false; pedido.respaldo = nil   // archivo nuevo y la TV contesta: de ella otra vez
            guardar(pedido)
        }
        if pedido.deLaNube {
            // Sin rangos en OneDrive va de un tirón: los trozos no sirven ahí.
            if pedido.trozos != nil, !usaTrozos(pedido) { olvidarTrozos(&pedido); guardar(pedido, olvidando: true) }
            await arrancarDeLaNube(pedido)
            return
        }
        let task: URLSessionDownloadTask
        // La red de casa tropezó (la TV se reinició y sus pases ya no sirven, o se fue la wifi un momento): antes de mandar
        // el resto por Funnel, que va por internet y es mucho más lento, se piden pases nuevos y se saluda a la TV en casa.
        // Una vez por minuto por juego, para no dar vueltas si la red de casa de verdad no está (1 dic 2026).
        if pedido.casaFallo == true, await volverACasa(&pedido, link: link) { guardar(pedido) }
        var req = peticion(pedido, link: link)
        if pedido.reanudar != nil, let r = req, Self.esPeticionDeCasa(r), await !paseSirve(r) {
            if await volverACasa(&pedido, link: link, forzar: true) { guardar(pedido) }
            req = peticion(pedido, link: link)
            if let r = req, Self.esPeticionDeCasa(r), await !paseSirve(r) {
                // Ni con pases nuevos: lo a medias sigue por Funnel donde iba.
                pedido.casaFallo = true
                lock.withLock { pedidos[juego]?.casaFallo = true }
                persistir()
                req = peticion(pedido, link: link)
            }
        }
        if let req, usaTrozos(pedido), pedido.reanudar == nil || pedido.trozos != nil {
            lock.withLock { pedidos[juego]?.reanudar = nil }
            await arrancarTrozos(pedido, req: req)
            return
        }
        if let datos = pedido.reanudar {
            // Sigue donde iba, por donde toca ahora: de la red de casa a Funnel se pone la llave del aparato en los datos de
            // reanudar; de Funnel a la red de casa se quita (LN1-A). Si iOS cambió su forma, sigue como estaba.
            // Si no se pudo cambiar del todo, el archivo empieza de nuevo por donde toca: nunca la llave del aparato por
            // la red de casa ni una dirección que ya no sirve.
            let cambiados = req.flatMap { r in r.url.flatMap { Self.cambiarEnlace(datos, a: $0, autorizacion: r.value(forHTTPHeaderField: "Authorization")) } }
            if let cambiados {
                task = sesion.downloadTask(withResumeData: cambiados)
            } else if let req {
                task = sesion.downloadTask(with: req)
            } else { avisar(juego, nota: "sin TV", forzar: true); return }
            lock.withLock { pedidos[juego]?.reanudar = nil }
        } else if let req {
            task = sesion.downloadTask(with: req)
        } else { avisar(juego, nota: "sin TV", forzar: true); return }
        task.taskDescription = "\(juego)#archivo:\(pedido.siguiente)"
        task.resume()
        avisar(juego, nota: esperaWifi(pedido) ? "espera wifi" : "bajando", forzar: true)
    }

    /// Fase 8: el archivo que sigue, de tu OneDrive. Cada vez con un enlace nuevo (duran ~1 h): si había una parte bajada,
    /// sus datos de reanudar se pasan al enlace nuevo; si no se puede, ese archivo empieza de nuevo.
    func arrancarDeLaNube(_ pedido: Pedido) async {
        let juego = pedido.juego
        let archivo = pedido.archivos[pedido.siguiente]
        guard let enlaceNube, archivo.onedrive != nil else { avisar(juego, nota: "sin nube", forzar: true); return }
        let enTrozos = usaTrozos(pedido) && (pedido.reanudar == nil || pedido.trozos != nil)
        let url: URL
        do {
            url = enTrozos ? try await enlaceVigente(pedido, enlaceNube) : try await enlaceNube(pedido.tv, archivo)
        } catch is EnPausa {
            return   // lo que dice la ficha («falló» o «pausa») se queda
        } catch {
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
        if enTrozos {
            // D4: trozos de 128 MB, `trozosNubeALaVez` a la vez, por el carril rápido si la app está abierta.
            var req = URLRequest(url: url)   // el enlace ya trae su permiso: sin la llave de la TV
            Self.red(&req, pedido)
            lock.withLock { pedidos[juego]?.reanudar = nil }
            await arrancarTrozos(pedido, req: req)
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
        task.taskDescription = "\(juego)#archivo:\(pedido.siguiente)"
        task.resume()
        avisar(juego, nota: esperaWifi(pedido) ? "espera wifi" : "bajando", forzar: true)
    }

    /// Enlaces de OneDrive en uso para los trozos, por juego: todos los trozos de un archivo comparten uno.
    var enlacesNube: [String: (archivo: Int, url: URL, desde: Date)] = [:]

    /// El enlace de la nube del archivo de ahora: el mismo para todos sus trozos mientras dure; uno nuevo si es otro
    /// archivo, si pasó `vidaEnlaceNube` o si caducó (se olvida en `didCompleteWithError`).
    /// Mientras uno pide el enlace nuevo, los demás que lleguen por el mismo archivo esperan ese mismo pedido (14 dic 2026:
    /// dos trozos que tropezaban con el enlace caducado pedían dos enlaces nuevos a la vez).
    var pidiendoEnlace: [String: (archivo: Int, tarea: Task<URL, Error>)] = [:]
    /// La bajada ya está en pausa (o se rindió): no se pide enlace y no se dice nada más.
    struct EnPausa: Error {}

    func enlaceVigente(_ pedido: Pedido, _ pedir: @escaping @Sendable (String, Pedido.Archivo) async throws -> URL) async throws -> URL {
        let juego = pedido.juego, siguiente = pedido.siguiente
        let tv = pedido.tv, archivo = pedido.archivos[siguiente]
        enum Que { case listo(URL), esperar(Task<URL, Error>, nueva: Bool), rendido }
        let que = lock.withLock { () -> Que in
            if let e = enlacesNube[juego], e.archivo == siguiente, Date().timeIntervalSince(e.desde) < Self.vidaEnlaceNube {
                return .listo(e.url)
            }
            if let p = pidiendoEnlace[juego], p.archivo == siguiente { return .esperar(p.tarea, nueva: false) }
            if pedidos[juego]?.pausado == true { return .rendido }   // ya se rindió (o lo pausaste): ningún enlace más
            let tarea = Task<URL, Error> { try await pedir(tv, archivo) }
            pidiendoEnlace[juego] = (siguiente, tarea)
            return .esperar(tarea, nueva: true)
        }
        switch que {
        case .listo(let url):
            return url
        case .rendido:
            throw EnPausa()
        case .esperar(let tarea, let nueva):
            defer { if nueva { lock.withLock { if pidiendoEnlace[juego]?.tarea == tarea { pidiendoEnlace[juego] = nil } } } }
            let url = try await tarea.value
            if nueva { lock.withLock { enlacesNube[juego] = (siguiente, url, Date()) } }
            return url
        }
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
        let activos = Set(await todasLasTareas().compactMap { Self.juegoDe($0) })
        for juego in activos {
            guard let pedido = pedido(juego), pedido.soloWifi == true, !pedido.pausado, pedido.siguiente < pedido.archivos.count else { continue }
            avisar(juego, nota: esperaWifi(pedido) ? "espera wifi" : "bajando", forzar: true)
        }
    }

    /// «Bajar con datos» de un juego que esperaba la wifi: empieza ya. Lo a medias del archivo en curso se vuelve a bajar.
    public func conDatos(_ juego: String, link: TVLink? = TVLink.load()) async {
        guard var pedido = pedido(juego) else { return }
        for task in await todasLasTareas() where Self.juegoDe(task) == juego { task.cancel() }
        pedido.soloWifi = false; pedido.pausado = false; pedido.reanudar = nil
        guardar(pedido)
        await arrancar(juego, link: link)
    }

    /// Los datos para reanudar guardan la dirección vieja; con un enlace nuevo de OneDrive se cambia ahí (la parte ya bajada
    /// se conserva). nil si iOS cambió su forma: entonces el archivo empieza de nuevo.
    static func cambiarEnlace(_ datos: Data, a url: URL, autorizacion: String? = nil) -> Data? {
        func cambiar(_ dict: NSMutableDictionary) -> Bool {
            guard dict["NSURLSessionDownloadURL"] != nil else { return false }
            dict["NSURLSessionDownloadURL"] = url.absoluteString
            for llave in ["NSURLSessionResumeCurrentRequest", "NSURLSessionResumeOriginalRequest"] where dict[llave] != nil {
                // Si está y no se puede cambiar, nada: quedaría la petición vieja (con la llave del aparato o la dirección
                // de antes) y iOS podría usarla.
                guard let (vieja, raiz) = (dict[llave] as? Data).flatMap({ desarchivar($0, NSURLRequest.self) }),
                      let nueva = vieja.mutableCopy() as? NSMutableURLRequest else { return false }
                nueva.url = url
                // La llave de la TV nunca va a Microsoft ni por la red de casa; a Funnel, sí (`autorizacion`).
                nueva.setValue(autorizacion, forHTTPHeaderField: "Authorization")
                dict[llave] = archivar(nueva, raiz)
            }
            // iOS nuevos guardan también la respuesta: con la dirección vieja, ignora lo bajado y empieza de cero.
            if let (vieja, raiz) = (dict["NSURLSessionResumeResponse"] as? Data).flatMap({ desarchivar($0, HTTPURLResponse.self) }),
               let nueva = HTTPURLResponse(url: url, statusCode: vieja.statusCode, httpVersion: "HTTP/1.1",
                                           headerFields: vieja.allHeaderFields as? [String: String]) {
                dict["NSURLSessionResumeResponse"] = archivar(nueva, raiz)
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
        guard let (raiz, llave) = desarchivar(datos, NSDictionary.self), let dict = raiz.mutableCopy() as? NSMutableDictionary,
              cambiar(dict) else { return nil }
        return archivar(dict, llave)
    }

    /// iOS archiva lo de reanudar bajo la llave «NSKeyedArchiveRootObjectKey» (el nombre, no «root», la de
    /// `NSKeyedArchiveRootObjectKey`): con la de siempre no se encontraba nada y el archivo volvía a empezar de cero (1 dic).
    /// Se lee con cualquiera de las dos y se vuelve a guardar con la misma.
    static func desarchivar<T: NSObject>(_ datos: Data, _: T.Type) -> (T, String)? {
        let llaves = ["NSKeyedArchiveRootObjectKey", NSKeyedArchiveRootObjectKey]
        // Primero en modo seguro (la petición y la respuesta solo se abren así); luego como venga (el diccionario de arriba).
        let clases: [AnyClass] = [T.self, NSDictionary.self, NSArray.self, NSString.self, NSNumber.self, NSData.self, NSDate.self]
        if let seguro = try? NSKeyedUnarchiver(forReadingFrom: datos) {
            for llave in llaves where seguro.containsValue(forKey: llave) {
                if let objeto = seguro.decodeObject(of: clases, forKey: llave) as? T { return (objeto, llave) }
            }
        }
        guard let lector = try? NSKeyedUnarchiver(forReadingFrom: datos) else { return nil }
        lector.requiresSecureCoding = false
        for llave in llaves where lector.containsValue(forKey: llave) {
            if let objeto = lector.decodeObject(forKey: llave) as? T { return (objeto, llave) }
        }
        return nil
    }

    static func archivar(_ objeto: Any, _ llave: String) -> Data {
        // En modo seguro: iOS lo lee así, y si no puede, sigue solo con la dirección (sin la llave del aparato).
        let archivo = NSKeyedArchiver(requiringSecureCoding: true)
        archivo.encode(objeto, forKey: llave)
        archivo.finishEncoding()
        return archivo.encodedData
    }

    /// La petición guardada en los datos para reanudar. iOS la archiva sin «secure coding»; se leen las dos formas.
    static func leerPeticion(_ datos: Data) -> NSURLRequest? { desarchivar(datos, NSURLRequest.self)?.0 }

    /// 51 GB no van a iCloud.
    /// Pone el archivo bajado en su lugar de un solo golpe: si ya había uno, se reemplaza sin borrarlo antes (borrar y luego
    /// mover dejaba un hueco: si iOS cerraba la app entre los dos, el juego quedaba sin su archivo; 10 dic 2026).
    static func ponerEnSuLugar(_ nuevo: URL, en destino: URL) throws {
        if FileManager.default.fileExists(atPath: destino.path) {
            _ = try FileManager.default.replaceItemAt(destino, withItemAt: nuevo)
        } else {
            try FileManager.default.moveItem(at: nuevo, to: destino)
        }
    }

    static func sinRespaldo(_ url: URL) {
        var excluir = URLResourceValues(); excluir.isExcludedFromBackup = true
        var copia = url; try? copia.setResourceValues(excluir)
    }

    enum ProblemaPaquete: Error, Equatable { case distinto, escribir }

    /// Fase 4: abre un paquete (tar ustar sin comprimir, como lo arma `orbital/phone_games.py`) en la carpeta del juego.
    /// Cada archivo de adentro tiene que ser uno de `miembros`, con su tamaño y su sha256, y tienen que venir todos; si no,
    /// `.distinto`. Se escribe cada uno a un lado y se cambia al final: nunca queda un archivo a medias con su nombre.
    static func abrirPaquete(_ tar: URL, miembros: [Pedido.Archivo], en base: URL) throws {
        let esperados = Dictionary(miembros.map { ($0.path, $0) }, uniquingKeysWith: { a, _ in a })
        guard let fh = try? FileHandle(forReadingFrom: tar) else { throw ProblemaPaquete.distinto }
        defer { try? fh.close() }
        var vistos = Set<String>()
        while true {
            guard let head = try? fh.read(upToCount: 512), head.count == 512 else { throw ProblemaPaquete.distinto }
            let b = [UInt8](head)
            if b.allSatisfy({ $0 == 0 }) { break }
            func campo(_ at: Int, _ n: Int) -> String {
                let fin = b[at..<(at + n)].firstIndex(of: 0) ?? (at + n)
                return String(decoding: b[at..<fin], as: UTF8.self)
            }
            func octal(_ at: Int, _ n: Int) -> Int64? { Int64(campo(at, n).trimmingCharacters(in: .whitespaces), radix: 8) }
            let suma = b.enumerated().reduce(Int64(0)) { $0 + ((148..<156).contains($1.offset) ? 32 : Int64($1.element)) }
            let prefijo = campo(345, 155), nombre = campo(0, 100)
            let ruta = prefijo.isEmpty ? nombre : "\(prefijo)/\(nombre)"
            guard octal(148, 8) == suma, b[156] == UInt8(ascii: "0") || b[156] == 0, let size = octal(124, 12),
                  let esperado = esperados[ruta], esperado.size == size, segura(ruta), vistos.insert(ruta).inserted
            else { throw ProblemaPaquete.distinto }
            let destino = base.appendingPathComponent(ruta)
            let aparte = destino.deletingLastPathComponent().appendingPathComponent(".\(destino.lastPathComponent).bajando")
            var hash = SHA256()
            do {
                try FileManager.default.createDirectory(at: destino.deletingLastPathComponent(), withIntermediateDirectories: true)
                guard FileManager.default.createFile(atPath: aparte.path, contents: nil) else { throw ProblemaPaquete.escribir }
                let out = try FileHandle(forWritingTo: aparte)
                defer { try? out.close() }
                var falta = size
                while falta > 0 {
                    guard let parte = try fh.read(upToCount: Int(min(falta, 4 << 20))), !parte.isEmpty else {
                        throw ProblemaPaquete.distinto   // el paquete llegó corto
                    }
                    hash.update(data: parte)
                    try out.write(contentsOf: parte)
                    falta -= Int64(parte.count)
                }
                let relleno = (512 - size % 512) % 512
                if relleno > 0 { try fh.seek(toOffset: try fh.offset() + UInt64(relleno)) }
            } catch let p as ProblemaPaquete {
                try? FileManager.default.removeItem(at: aparte); throw p
            } catch {
                try? FileManager.default.removeItem(at: aparte); throw ProblemaPaquete.escribir
            }
            let sha = hash.finalize().map { String(format: "%02x", $0) }.joined()
            guard esperado.sha256 == nil || esperado.sha256 == sha else {
                try? FileManager.default.removeItem(at: aparte); throw ProblemaPaquete.distinto
            }
            do {
                try Self.ponerEnSuLugar(aparte, en: destino)
            } catch { try? FileManager.default.removeItem(at: aparte); throw ProblemaPaquete.escribir }
            sinRespaldo(destino)
        }
        guard vistos.count == esperados.count else { throw ProblemaPaquete.distinto }
    }

    /// La huella de un archivo, por partes (los de un juego pesan gigas).
    static func sha256(de url: URL) -> String? {
        guard let fh = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? fh.close() }
        var hash = SHA256()
        while let parte = try? fh.read(upToCount: 4 << 20), !parte.isEmpty { hash.update(data: parte) }
        return hash.finalize().map { String(format: "%02x", $0) }.joined()
    }



    /// `enCurso`: lo que lleva el archivo de ahora. Sin decirlo, lo que ya está guardado de él: los trozos que llegaron, o lo
    /// que bajó de un tirón si quedó para reanudar (1 dic 2026: al pausar Luigi's Mansion la barra se iba a cero aunque lo
    /// bajado seguía ahí; lo mismo con «sin red» o «espera wifi»).
    func avisar(_ juego: String, nota: String, enCurso: Int64? = nil, forzar: Bool = false) {
        // Uno a la vez: un aviso de bytes que va a la par de «Pausa» no puede llegar después de ella.
        avisos.lock(); defer { avisos.unlock() }
        let ahora = Date()
        let pedido = self.pedido(juego)
        // Un aviso atrasado de un trozo que ya iba en camino no regresa a «bajando» lo que pausaste.
        if nota == "bajando", pedido?.pausado == true { return }
        // Solo los avisos de avance se espacian (uno por segundo); un cambio de estado («pausa», «sin red»…) siempre sale.
        // Fuera del `if`: `withLock` con su cierre dentro de la condición tumba el compilador de Xcode 26.3 (la CI, 1 dic 2026).
        let antes = lock.withLock { ultimoAviso[juego] }
        if !forzar, nota == "bajando", let antes, ahora.timeIntervalSince(antes) < 1 { return }
        lock.withLock { ultimoAviso[juego] = ahora }
        let enCurso = enCurso ?? guardadoDelArchivo(juego)
        let estado = BajadaEstado(version: pedido?.version ?? "", bajado: (pedido?.listos ?? 0) + enCurso,
                                  total: pedido?.total ?? 0, nota: nota, fecha: ahora.timeIntervalSince1970)
        if informa { estado.save(juego) }
        cambio?(estado, juego)
    }

    public func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData _: Int64,
                           totalBytesWritten: Int64, totalBytesExpectedToWrite _: Int64) {
        guard let juego = Self.juegoDe(downloadTask) else { return }
        if let k = Self.trozoDe(downloadTask) {
            let enCamino = lock.withLock { () -> Int64 in
                enCaminoTrozos[juego, default: [:]][k] = totalBytesWritten
                return enCaminoTrozos[juego]!.values.reduce(0, +)
            }
            avisar(juego, nota: "bajando", enCurso: trozosListos(juego) + enCamino)
            return
        }
        if let siguiente = pedido(juego)?.siguiente { lock.withLock { ultimoTiron[juego] = (siguiente, totalBytesWritten) } }
        avisar(juego, nota: "bajando", enCurso: totalBytesWritten)
    }

    /// Lo del archivo de ahora que no se pierde al parar: sus trozos, o lo bajado de un tirón que se guardó para reanudar.
    func guardadoDelArchivo(_ juego: String) -> Int64 {
        guard let pedido = pedido(juego) else { return 0 }
        if pedido.trozos != nil { return trozosListos(juego) }
        guard let datos = pedido.reanudar else { return 0 }
        // Los datos de reanudar dicen cuánto llegó (también tras cerrar la app, cuando no queda nada en memoria).
        if let plist = try? PropertyListSerialization.propertyList(from: datos, format: nil) as? [String: Any],
           let bytes = (plist["NSURLSessionResumeBytesReceived"] as? NSNumber)?.int64Value, bytes > 0 { return bytes }
        return lock.withLock { ultimoTiron[juego].flatMap { $0.0 == pedido.siguiente ? $0.1 : nil } ?? 0 }
    }

    public func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        if let k = Self.trozoDe(downloadTask) { llegoTrozo(k, downloadTask, location); return }
        guard let juego = Self.juegoDe(downloadTask), var pedido = pedido(juego), pedido.siguiente < pedido.archivos.count,
              let http = downloadTask.response as? HTTPURLResponse, http.statusCode == 200 || http.statusCode == 206 else { return }
        // Una bajada atrasada de otro archivo (se volvió a uno anterior tras una huella que no era): no cuenta.
        if let de = Self.archivoDeTiron(downloadTask), de != pedido.siguiente { return }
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
        // (Un paquete se revisa archivo por archivo al abrirlo.) D6: se revisa aparte, ya guardado, sin frenar el
        // siguiente archivo; si no es, se borra y la bajada vuelve a él en pausa con «cambió».
        let revisar = pedido.deLaNube && archivo.paquete == nil ? archivo.sha256 : nil
        let destino = raiz(pedido).appendingPathComponent(archivo.path)
        if let miembros = archivo.paquete {
            // Fase 4: se abre aquí mismo (iOS borra `location` al volver). Si algo de adentro no es lo que dijo la TV, el
            // paquete no cuenta y se pide la lista otra vez; si no se pudo escribir, falta espacio.
            do { try Self.abrirPaquete(location, miembros: miembros, en: raiz(pedido)) } catch let problema as ProblemaPaquete {
                lock.withLock { pedidos[juego]?.pausado = true; pedidos[juego]?.reanudar = nil }
                persistir()
                avisar(juego, nota: problema == .escribir ? "sin espacio" : "cambió", forzar: true)
                return
            } catch { return }
        } else {
            do {
                try FileManager.default.createDirectory(at: destino.deletingLastPathComponent(), withIntermediateDirectories: true)
                try Self.ponerEnSuLugar(location, en: destino)
                Self.sinRespaldo(destino)
            } catch {
                lock.withLock { pedidos[juego]?.pausado = true; pedidos[juego]?.reanudar = nil }
                persistir()
                avisar(juego, nota: "sin espacio", forzar: true)   // antes se quedaba mudo en «Bajando»
                return
            }
        }
        // Mientras bajaba, quizá lo quitaste, lo pausaste o pediste «con datos»: se respeta lo de ahora y solo se avanza.
        let sigue = lock.withLock { () -> Bool in
            guard var ahora = pedidos[juego], ahora.siguiente == pedido.siguiente else { return false }
            ahora.siguiente += 1
            ahora.reanudar = nil
            ahora.trozos = nil
            pedidos[juego] = ahora
            return true
        }
        guard sigue else {
            if self.pedido(juego) == nil {
                for pieza in archivo.piezas { try? FileManager.default.removeItem(at: raiz(pedido).appendingPathComponent(pieza.path)) }
            }
            return
        }
        if let esperado = revisar { verificarDespues(juego, archivo: pedido.siguiente, en: destino, esperado: esperado) }
        if let p = self.pedido(juego) { guardar(p) }
    }

    public func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        guard let juego = Self.juegoDe(task), let pedido = pedido(juego) else { return }
        if let k = Self.trozoDe(task) {
            lock.withLock {
                _ = enCaminoTrozos[juego]?.removeValue(forKey: k)
                // Una cancelada no suelta su lugar aquí: quien la canceló ya lo soltó (y pudo apartarlo otra vez para otra tarea).
                let cancelada = (error as NSError?).map { $0.domain == NSURLErrorDomain && $0.code == NSURLErrorCancelled } ?? false
                if !cancelada, Self.archivoDeTrozo(task) == nil || Self.archivoDeTrozo(task) == pedidos[juego]?.siguiente { _ = pedidosTrozos[juego]?.remove(k) }
            }
            let e = error as NSError?
            rastro("\(juego)#\(k) terminó: status \((task.response as? HTTPURLResponse)?.statusCode ?? 0) error \(e.map { "\($0.domain) \($0.code)" } ?? "ninguno")")
        }
        if let error = error as NSError? {
            // Cancelada a propósito (pausa, quitar, «con datos»): no es «sin red».
            if pedido.pausado || (error.domain == NSURLErrorDomain && error.code == NSURLErrorCancelled && error.userInfo[NSURLSessionDownloadTaskResumeData] == nil) { return }
            // Lo a medias de un trozo no se guarda: se vuelve a pedir ese trozo, y lo demás del archivo se queda.
            let datos = Self.trozoDe(task) == nil ? error.userInfo[NSURLSessionDownloadTaskResumeData] as? Data : nil
            if Self.fueDeCasa(task, pedido), pedido.casaFallo != true {
                // LN1-A: la red de casa dejó de contestar (saliste de casa, cambió la wifi): sigue por Funnel donde iba.
                lock.withLock { pedidos[juego]?.reanudar = datos; pedidos[juego]?.casaFallo = true }
                persistir()
                let link = enlaceTV()
                Task { await arrancar(juego, link: link) }
                return
            }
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
            // D4: los trozos de un archivo comparten enlace; solo el primero que tropieza con él lo cuenta y lo cambia.
            let usado = (task.originalRequest ?? task.currentRequest)?.url
            let veces = lock.withLock { () -> Int in
                // Ya se cambió, o lo cambia otro trozo que tropezó antes con este mismo enlace (el nuevo aún no llega): no se
                // cuenta ni se pide otro, pero devuelve la cuenta que lleva. Con 0 se reiniciaba sin contar: con un enlace que
                // no sirve nunca (archivo borrado de OneDrive) volvía a arrancar después de «falló» y pedía enlaces sin parar
                // (14 dic 2026, revisión 13).
                if Self.trozoDe(task) != nil, let e = enlacesNube[juego], e.url != usado { return renovados[juego, default: 0] }
                if Self.trozoDe(task) != nil, let usado, caducados[juego]?.contains(usado) == true {
                    return renovados[juego, default: 0]
                }
                if let usado { caducados[juego, default: []].insert(usado) }
                enlacesNube[juego] = nil
                renovados[juego, default: 0] += 1; return renovados[juego]!
            }
            if veces <= 3 {
                lock.withLock { pedidos[juego]?.reanudar = nil }
                persistir()
                Task { await arrancar(juego, link: nil) }
                return
            }
            // Se rinde: queda en pausa con «falló» (se sigue con «Seguir»), como un trozo que la nube manda entero. Así un
            // trozo viejo que llega tarde no vuelve a arrancar después de «falló» ni pide otro enlace (revisión 13).
            // La cuenta vuelve a cero aquí: «Reintentar» (que llama a `bajar`) y «Seguir» empiezan con tres enlaces nuevos
            // (revisión 14).
            lock.withLock { pedidos[juego]?.pausado = true; pedidos[juego]?.reanudar = nil; renovados[juego] = nil }
            persistir()
            avisar(juego, nota: "falló \(status)", forzar: true)
            return
        }
        if Self.fueDeCasa(task, pedido), [401, 403, 404, 405].contains(status) {
            // LN1-A: el pase venció o la TV de casa se reinició: el resto por Funnel (lo a medias se probó antes con
            // `paseSirve`; esto es un archivo que empezaba).
            lock.withLock { pedidos[juego]?.reanudar = nil; pedidos[juego]?.casaFallo = true }
            persistir()
            let link = enlaceTV()
            Task { await arrancar(juego, link: link) }
            return
        }
        if status == 503 {
            // La TV ya no tiene la huella de ese archivo: cambió en la TV. «Bajar la versión nueva» pide la lista otra vez.
            lock.withLock { pedidos[juego]?.pausado = true; pedidos[juego]?.reanudar = nil }
            persistir()
            avisar(juego, nota: "cambió", forzar: true)
            return
        }
        guard status == 200 || status == 206 else { avisar(juego, nota: "falló \(status)", forzar: true); return }
        // Un trozo que la TV mandó entero (200, sin rango) no cuenta y volver a pedirlo daría vueltas para siempre: se para y
        // lo dice.
        if Self.trozoDe(task) != nil, status == 200, pedido.deLaNube {
            // D4: OneDrive no aceptó el rango: el archivo sigue de la nube en una conexión, como antes.
            let primero = lock.withLock { () -> Bool in
                guard pedidos[juego]?.nubeSinRangos != true else { return false }
                pedidos[juego]?.nubeSinRangos = true
                pedidosTrozos[juego] = nil
                return true
            }
            rastro("\(juego): OneDrive no acepta rangos, sigue de un tirón")
            Task {
                if primero { for t in await todasLasTareas() where Self.juegoDe(t) == juego && Self.trozoDe(t) != nil { t.cancel() } }
                await arrancar(juego, link: nil)
            }
            return
        }
        if Self.trozoDe(task) != nil, status == 200 {
            lock.withLock { pedidos[juego]?.pausado = true }
            persistir()
            avisar(juego, nota: "falló \(status)", forzar: true)
            return
        }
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

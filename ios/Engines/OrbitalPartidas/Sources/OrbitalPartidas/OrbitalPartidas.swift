import Foundation
import Security
#if canImport(UIKit)
import UIKit
#endif

/// Dónde está tu TV y con qué llave se le habla. Lo escribe Orbital en la carpeta que comparte con las apps de cada consola.
public struct TVLink: Codable, Sendable, Equatable {
    public let base: String
    public let key: String
    public init(base: String, key: String) { self.base = base; self.key = key }

    /// El llavero que comparten Orbital y las apps de cada consola (mismo equipo; el perfil del equipo lo permite sin pedir
    /// nada a Apple, a diferencia de un App Group). Ver `EngineLink` en OrbitalCore: escribe aquí lo mismo.
    public static let accessGroup = "B7KRCF776Z.mx.iracheta.orbital.partidas"
    static let service = "mx.iracheta.orbital.partidas", account = "tv"

    static var query: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service,
         kSecAttrAccount as String: account, kSecAttrAccessGroup as String: accessGroup]
    }

    /// La demostración de Orbital: la TV vive solo en memoria y el llavero compartido (que leen las apps de consola) nunca se
    /// lee ni se escribe (ronda 3 de la revisión del 14 dic 2026: la demo escribía ahí y, sin su TV de mentira, usaba la tuya).
    /// Las tres se tocan desde el hilo principal, la cola de las bajadas y la lectura de Orbital: todas con el mismo candado
    /// (rondas 5 y 6).
    public static var soloEnMemoria: Bool {
        get { candado.withLock { _soloEnMemoria } }
        set { candado.withLock { _soloEnMemoria = newValue } }
    }
    public static var enMemoria: TVLink? {
        get { candado.withLock { _enMemoria } }
        set { candado.withLock { _enMemoria = newValue } }
    }
    /// Con `soloEnMemoria`, lo que iría al llavero compartido (`estado.<id>`, `bajada.<juego>`), por cuenta, en una copia. De
    /// solo lectura: se escribe con `guardar` (una cuenta a la vez, con el candado), nunca reemplazándola entera (ronda 6: un
    /// `memoria[c] = x` desde fuera era leer, cambiar y escribir sin candado, y perdía lo que otro hilo guardó en medio).
    public static var memoria: [String: Data] { candado.withLock { _memoria } }
    /// Para las pruebas: la memoria de la demo, vacía.
    static func vaciarMemoria() { candado.withLock { _memoria = [:] } }
    private static let candado = NSLock()
    nonisolated(unsafe) private static var _soloEnMemoria = false
    nonisolated(unsafe) private static var _enMemoria: TVLink?
    nonisolated(unsafe) private static var _memoria: [String: Data] = [:]
    /// Con `soloEnMemoria`, en lugar de la carpeta compartida (`CarpetaCompartida.juegos`): sus hermanas (`Elecciones/`,
    /// `Fotos/`) caen al lado. En el simulador: `<contenedor de Orbital>/tmp/orbital-demo/Juegos`.
    public static var carpetaDeLaDemo: URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("orbital-demo/Juegos", isDirectory: true)
    }

    /// Una cuenta del llavero compartido (o de la memoria, en la demo).
    static func leer(cuenta: String) -> Data? {
        if soloEnMemoria { return candado.withLock { _memoria[cuenta] } }
        var q = query
        q[kSecAttrAccount as String] = cuenta
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var out: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess else { return nil }
        return out as? Data
    }

    static func guardar(cuenta: String, _ data: Data) {
        if soloEnMemoria { candado.withLock { _memoria[cuenta] = data }; return }
        var q = query
        q[kSecAttrAccount as String] = cuenta
        if SecItemUpdate(q as CFDictionary, [kSecValueData as String: data] as CFDictionary) == errSecItemNotFound {
            q[kSecValueData as String] = data
            q[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
            SecItemAdd(q as CFDictionary, nil)
        }
    }

    public static func load() -> TVLink? {
        if soloEnMemoria { return enMemoria }
        var q = query
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var out: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let data = out as? Data else { return nil }
        return try? JSONDecoder().decode(TVLink.self, from: data)
    }

    /// Lo llama Orbital cada vez que abre con la TV conectada (y con nil al desconectarla); en las pruebas, a mano.
    public static func save(_ link: TVLink?) {
        if soloEnMemoria { enMemoria = link; return }
        guard let link, let data = try? JSONEncoder().encode(link) else { SecItemDelete(query as CFDictionary); return }
        if SecItemUpdate(query as CFDictionary, [kSecValueData as String: data] as CFDictionary) == errSecItemNotFound {
            var add = query
            add[kSecValueData as String] = data
            add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock  // al salir en segundo plano también
            SecItemAdd(add as CFDictionary, nil)
        }
    }
}

/// Cómo quedó la partida de una app de consola después de juntarla, para que Orbital lo diga sin abrirla: la huella de
/// aquí, la última en que estuvo de acuerdo con la TV y qué pasó. Orbital lo lee del mismo llavero (`EngineLink.estados`).
public struct PartidaEstado: Codable, Sendable, Equatable {
    public let aqui: String
    public let acordada: String
    public let nota: String
    public let fecha: Double
    /// Fase 6: la huella que tenía la TV la última vez que se le preguntó, cuándo cambió allá y cuándo se jugó aquí por
    /// última vez (la fecha de los archivos). nil en las apps de antes.
    public var tv: String?
    public var tvFecha: Double?
    public var jugada: Double?

    public init(aqui: String, acordada: String, nota: String, fecha: Double, tv: String? = nil, tvFecha: Double? = nil,
                jugada: Double? = nil) {
        self.aqui = aqui; self.acordada = acordada; self.nota = nota; self.fecha = fecha
        self.tv = tv; self.tvFecha = tvFecha; self.jugada = jugada
    }

    static func account(_ id: String) -> String { "estado.\(id)" }

    /// Lo último que se dejó de esta partida (nil si nunca).
    public static func leer(_ id: String) -> PartidaEstado? {
        TVLink.leer(cuenta: account(id)).flatMap { try? JSONDecoder().decode(PartidaEstado.self, from: $0) }
    }

    public func save(_ id: String) {
        guard let data = try? JSONEncoder().encode(self) else { return }
        TVLink.guardar(cuenta: Self.account(id), data)
    }
}

/// Lo que la TV contesta de una partida.
public struct TVPartida: Decodable, Sendable {
    public let hash: String
    public let updated: Double?
    /// Fase 6: las anteriores que guarda la TV (las últimas 10, la más nueva primero). nil en una TV de antes.
    public let history: [Anterior]?
    /// PH-A, «Partidas honestas» (TV `saves_honest`, 14 dic 2026): de dónde vino la de ahora («tv», «iphone», «restore»),
    /// si está en blanco y las huérfanas (otra del mismo juego junto a la suya con otro nombre). nil en una TV de antes.
    public let origin: String?
    public let blank: Bool?
    public let orphans: [Huerfana]?

    /// Otra partida del mismo juego en la TV con otro nombre (Kirby: «Kirby & the Amazing Mirror.sav», de octubre).
    public struct Huerfana: Decodable, Sendable, Equatable {
        public let name: String
        public let size: Int?
        public let updated: Double?
        public init(name: String, size: Int? = nil, updated: Double? = nil) { self.name = name; self.size = size; self.updated = updated }
    }

    public struct Anterior: Decodable, Sendable, Equatable, Identifiable {
        public let name: String
        public let hash: String
        public let saved: Double
        /// PH-A: la fecha de su contenido y de dónde vino (nil en una TV de antes).
        public var updated: Double? = nil
        public var origin: String? = nil
        public var id: String { name }
        public init(name: String, hash: String, saved: Double) { self.name = name; self.hash = hash; self.saved = saved }
    }

    /// Las anteriores sin la de ahora: al recibir otra, la TV aparta la que tenía (`_backup`), y si luego vuelve a recibirla
    /// la misma queda como «de ahora» y como anterior (ronda 4: «Traer de Archivos» con una que la TV ya tenía).
    public var anteriores: [Anterior] { (history ?? []).filter { $0.hash != hash } }

    /// La TV después de recibir la de aquí: su huella nueva, con fecha de ahora (la de antes pasa a sus anteriores).
    func subida(_ nueva: String) -> TVPartida {
        TVPartida(hash: nueva, updated: Date().timeIntervalSince1970, history: history)
    }

    public init(hash: String, updated: Double?, history: [Anterior]? = nil, origin: String? = nil, blank: Bool? = nil,
                orphans: [Huerfana]? = nil) {
        self.hash = hash; self.updated = updated; self.history = history
        self.origin = origin; self.blank = blank; self.orphans = orphans
    }
}

/// `enBlanco`: no se manda una partida en blanco (`PartidaHash.enBlanco`), ni se pone una en blanco encima de una con datos.
public enum TVFalla: Error, Equatable { case sinTV, jugandoEnTV, conflicto(String), red(Int), enBlanco }

/// Hablar con la TV de partidas (orbital/api/saves.py).
public struct PartidasTV: Sendable {
    let link: TVLink
    let session: URLSession

    public init(link: TVLink, session: URLSession = .shared) { self.link = link; self.session = session }

    private func request(_ path: String, _ method: String = "GET", query: [URLQueryItem] = []) throws -> URLRequest {
        guard var parts = URLComponents(string: link.base.trimmingCharacters(in: CharacterSet(charactersIn: "/")) + path)
        else { throw TVFalla.sinTV }
        if !query.isEmpty { parts.queryItems = query }
        guard let url = parts.url else { throw TVFalla.sinTV }
        var req = URLRequest(url: url, timeoutInterval: 30)
        req.httpMethod = method
        req.setValue("Bearer \(link.key)", forHTTPHeaderField: "Authorization")
        return req
    }

    private func send(_ req: URLRequest, body: Data? = nil) async throws -> (Data, HTTPURLResponse) {
        let (data, response): (Data, URLResponse)
        if let body { (data, response) = try await session.upload(for: req, from: body) } else { (data, response) = try await session.data(for: req) }
        guard let http = response as? HTTPURLResponse else { throw TVFalla.red(0) }
        switch http.statusCode {
        case 200..<300: return (data, http)
        case 423: throw TVFalla.jugandoEnTV
        case 409:
            let detalle = (try? JSONSerialization.jsonObject(with: data) as? [String: Any]).flatMap { $0["detail"] as? [String: Any] }
            // PH-A: la TV no deja que una en blanco pise una con avance, ni con `force` (`reason` «blank»). Es otra
            // pregunta, no un conflicto: solo «Empezar de cero» a propósito repite con `permitirEnBlanco`.
            if detalle?["reason"] as? String == "blank" { throw TVFalla.enBlanco }
            throw TVFalla.conflicto(detalle?["hash"] as? String ?? "")
        default: throw TVFalla.red(http.statusCode)
        }
    }

    public func info(_ id: String) async throws -> TVPartida {
        let (data, _) = try await send(try request("/api/saves/\(id)"))
        return try JSONDecoder().decode(TVPartida.self, from: data)
    }

    /// Fase 6: regresar la TV a una anterior (la de ahora queda guardada). La app de consola la trae la próxima vez.
    public func restaurar(_ id: String, nombre: String) async throws -> String {
        var req = try request("/api/saves/\(id)/restore", "POST")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let (data, _) = try await send(req, body: try JSONSerialization.data(withJSONObject: ["name": nombre]))
        return ((try? JSONSerialization.jsonObject(with: data)) as? [String: Any])?["hash"] as? String ?? ""
    }

    /// Para las pruebas: cada intento de subir, también los que esta misma función rechaza por en blanco (así una prueba ve
    /// si quien llama la cuida o solo se salva por esta red; ronda 6).
    static let intentos = IntentosDeSubida()

    public func bajar(_ id: String) async throws -> [String: Data] {
        let (data, _) = try await send(try request("/api/saves/\(id)/bundle"))
        return try StoredZip.read(data)
    }

    /// `jugada`: cuándo se jugó (la fecha de sus archivos), no cuándo sube: la TV la guarda como la fecha de la partida
    /// (`played_at`, PH-A; una TV de antes no lo lee). `permitirEnBlanco`: solo si elegiste a propósito empezar de cero.
    public func subir(_ id: String, _ files: [String: Data], base: String?, force: Bool = false, jugada: Date? = nil,
                      permitirEnBlanco: Bool = false) async throws -> String {
        Self.intentos.anotar(id, enBlanco: PartidaHash.enBlanco(files))
        // Ni con `force`: una en blanco no es tu avance (la TV con PH-A también la rechaza: es la segunda red).
        guard permitirEnBlanco || !PartidaHash.enBlanco(files) else { throw TVFalla.enBlanco }
        var query = [URLQueryItem(name: "base", value: base ?? "")]
        if force { query.append(URLQueryItem(name: "force", value: "true")) }
        if let jugada { query.append(URLQueryItem(name: "played_at", value: String(Int(jugada.timeIntervalSince1970)))) }
        if permitirEnBlanco { query.append(URLQueryItem(name: "allow_blank", value: "true")) }
        var req = try request("/api/saves/\(id)/bundle", "PUT", query: query)
        req.setValue("application/zip", forHTTPHeaderField: "Content-Type")
        let (data, _) = try await send(req, body: StoredZip.make(files))
        return ((try? JSONSerialization.jsonObject(with: data)) as? [String: Any])?["hash"] as? String ?? PartidaHash.of(files)
    }
}

/// Los intentos de subir de `PartidasTV.subir`, por partida, con candado (las subidas no van en el hilo principal).
final class IntentosDeSubida: @unchecked Sendable {
    private let lock = NSLock()
    private var lista: [(id: String, enBlanco: Bool)] = []
    func anotar(_ id: String, enBlanco: Bool) { lock.withLock { lista.append((id, enBlanco)) } }
    func de(_ id: String) -> [Bool] { lock.withLock { lista.filter { $0.id == id }.map(\.enBlanco) } }
    func vaciar() { lock.withLock { lista = [] } }
}

/// El que junta las partidas de esta app con la TV: al abrir trae (o manda lo pendiente) y al salir manda.
///
/// Cada app lo arranca una vez al abrir: `OrbitalPartidas.start([Partida(...)])`. No necesita a Orbital abierto: solo
/// la llave que Orbital dejó en la carpeta compartida. Sin TV (fuera de casa sin Tailscale, TV apagada) no pasa nada: lo
/// pendiente se manda la siguiente vez.
@MainActor
public final class OrbitalPartidas {
    public static private(set) var shared: OrbitalPartidas?

    public let partidas: [Partida]
    let defaults: UserDefaults
    private var observers: [NSObjectProtocol] = []
    /// Hay una vuelta de juntar en curso (las pruebas la simulan).
    var trabajando = false
    /// Hasta cuándo se puede cambiar la partida de aquí: lo pone `antesDeJugar` también para la corrida que ya iba (la de
    /// `start`), porque pasado ese momento el juego pudo arrancar con la de aquí y escribirla encima la rompería.
    var plazo: ContinuousClock.Instant?
    /// Para quien quiera mostrarlo (y para las pruebas): la última vez que pasó algo.
    public private(set) var ultimo: [String: String] = [:]
    /// Cuando cambiaron las dos: a quién preguntarle. Por omisión, una alerta encima de lo que esté en pantalla.
    /// true: la de la TV · false: la de aquí · nil: no hubo dónde preguntar (se queda pendiente).
    public var preguntar: (_ partida: Partida, _ tvFecha: Date?, _ aquiFecha: Date?) async -> Bool? = { p, tv, aqui in
        await OrbitalPartidas.alerta(p, tv, aqui)
    }

    /// Qué se dice en pantalla cuando algo queda para después (título, detalle). Por omisión, un aviso arriba; las pruebas
    /// lo cambian.
    public var avisar: (_ titulo: String, _ detalle: String) -> Void = { titulo, detalle in
        #if canImport(UIKit)
        AvisoBreve.mostrar(titulo: titulo, detalle: detalle, simbolo: "tv")
        #endif
    }

    /// Pide a iOS tiempo en segundo plano y devuelve con qué soltarlo; `alVencer` corre si iOS lo quita antes (y entonces
    /// hay que soltarlo ahí mismo). Por omisión, `beginBackgroundTask`; las pruebas lo cambian.
    var pedirTiempo: (_ alVencer: @escaping @Sendable () -> Void) -> (@Sendable () -> Void) = { alVencer in
        #if canImport(UIKit)
        let task = UIApplication.shared.beginBackgroundTask(withName: "Partidas con la TV") { alVencer() }
        return { UIApplication.shared.endBackgroundTask(task) }
        #else
        return {}
        #endif
    }

    /// El tiempo de segundo plano de una salida: se pide al instante y se suelta una sola vez, sea al terminar o al
    /// vencerse (quinta revisión del 14 dic 2026: antes no había nada para cuando iOS lo quitaba, y la app moría).
    func tomarTiempo() -> TiempoDeFondo {
        let tiempo = TiempoDeFondo()
        // Primero se corta lo que falta de esta salida (`juntar` ya no escribe nada) y luego se suelta. El corte es de esta
        // salida, no de la sesión: la siguiente, con tiempo, sí manda (sexta revisión del 14 dic 2026).
        tiempo.poner(pedirTiempo { [tiempo] in tiempo.vencer() })
        return tiempo
    }

    /// La pregunta de qué partida que está en pantalla, para quitarla cuando ya no hace falta (`detener`, `alSalir`).
    private var preguntaEnCurso: Task<Bool?, Never>?
    /// Para las pruebas: si hay una pregunta abierta.
    var preguntando: Bool { preguntaEnCurso != nil }

    init(_ partidas: [Partida], defaults: UserDefaults = .standard) { self.partidas = partidas; self.defaults = defaults }

    /// Quita la pregunta abierta (queda pendiente: se pregunta la próxima vez que abras).
    private func cerrarPregunta() { preguntaEnCurso?.cancel() }

    /// La elección de Orbital queda atada a la partida de aquí de ahora (revisión del 14 dic 2026). Al abrir, una recién
    /// elegida que ya no coincide del todo (la app cambió la de aquí después de avisar) pasa a exacta con la de ahora: si la
    /// TV no contesta y juegas, deja de valer. Al salir, si lo de aquí ya no es lo que viste al elegir, se borra. Antes, si la
    /// apertura no alcanzaba a la TV, al volver a abrir antes de 10 min la de la TV pisaba lo que jugaste aquí.
    ///
    /// Solo lee la partida si hay una elección esperando (casi nunca), y fuera del hilo principal: una partida de Switch o
    /// de GameCube pesa decenas de MB y leerla en el principal trababa la app al abrir y al salir (tercera revisión).
    func fijarElecciones(alAbrir: Bool) async {
        let raiz = raizCompartida
        for partida in partidas where Eleccion.pendiente(partida: partida.id, raiz: raiz) != nil {
            guard let aqui = await Self.huellaAparte(partida) else { continue }
            Eleccion.fijar(partida: partida.id, aqui: aqui, alAbrir: alAbrir, raiz: raiz)
        }
    }

    /// La huella de la partida de aquí, leída fuera del hilo principal.
    nonisolated static func huellaAparte(_ partida: Partida) async -> String? {
        await Task.detached(priority: .userInitiated) { (try? partida.read()).map(PartidaHash.of) }.value
    }

    /// Sube cada vez que empieza `alSalir`: la vuelta de `alAbrir` que iba corriendo se corta ahí (lo que falta lo junta
    /// `alSalir`, que ya no espera; antes, al quitar la pregunta, `alAbrir` seguía con la siguiente partida y podía
    /// preguntar otra vez). Tercera revisión del 14 dic 2026.
    private var salidas = 0
    /// Para las pruebas: quién mandó cada partida a la TV (true: `alAbrir`; false: `alSalir`).
    private(set) var quienMando: [String: Bool] = [:]

    /// Ya la reemplazó otro `start`: no vuelve a juntar nada (dos a la vez mandarían o preguntarían dos veces).
    public private(set) var detenida = false

    /// Deja de escuchar al salir. `start` lo hace con la anterior: una app puede llamarlo cada vez que cambian sus juegos.
    public func detener() {
        detenida = true
        plazo = .now   // lo que iba a traer ya no escribe nada aquí (la nueva manda; revisión del 13 dic 2026)
        cerrarPregunta()   // la nueva pregunta lo suyo: nunca dos preguntas a la vez (revisión del 14 dic 2026)
        observers.forEach(NotificationCenter.default.removeObserver)
        observers = []
    }

    /// `juntarAlAbrir` y `escucharSalida` en false para el juego de adentro (DL-A): ahí el emulador abre el `.sav` en
    /// cuanto empieza, así que solo `antesDeJugar` (con plazo) puede traer la de la TV, y la pantalla del juego es la que
    /// decide cuándo guardar y mandar (un solo camino al ir a segundo plano: guarda y luego `alSalir`).
    @discardableResult
    public static func start(_ partidas: [Partida], juntarAlAbrir: Bool = true, escucharSalida: Bool = true) -> OrbitalPartidas {
        shared?.detener()
        let me = OrbitalPartidas(partidas)
        shared = me
        #if canImport(UIKit)
        if escucharSalida {
            let center = NotificationCenter.default
            me.observers.append(center.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil,
                                                   queue: .main) { _ in
                // El tiempo se pide aquí mismo, dentro del aviso (antes, en una tarea que corría después: iOS podía
                // suspender la app antes de pedirlo). Quinta revisión del 14 dic 2026.
                MainActor.assumeIsolated { me.alIrAFondo() }
            })
        }
        #endif
        if juntarAlAbrir { Task { @MainActor in await me.alAbrir() } }
        return me
    }

    /// Las partidas que alguna `OrbitalPartidas` está mandando al salir, por id. Al salir de un juego y volver a entrar
    /// enseguida, la sesión nueva espera a que suba la de la anterior antes de traer nada de la TV (revisión del 14 dic
    /// 2026: las dos juntaban a la vez la misma partida).
    static private(set) var saliendo: [String: Int] = [:]
    private var otraLaManda: Bool { partidas.contains { Self.saliendo[$0.id] != nil } }

    /// Las partidas con una subida forzada en camino («Mandar este»), por id. Esa subida sigue aunque cancelen a quien la
    /// pidió, así que `juntar` espera a que aterrice antes de preguntarle a la TV: si no, aterrizaba después de un `alSalir`
    /// más nuevo y dejaba en la TV (y en lo acordado) un disco más viejo (décima revisión de consolas, 14 dic 2026).
    /// Undécima revisión: guarda la hora límite de la subida (la más tardía si hay varias) y cuántas van; `juntar` espera
    /// hasta esa misma hora.
    static private(set) var forzando: [String: (hasta: ContinuousClock.Instant, van: Int)] = [:]
    /// Lo más que dura una subida forzada; después se corta (y no se acuerda nada). Décima revisión: sin tope, quien la
    /// pidió (la pregunta de DukeX) podía quedarse minutos esperando con el telón puesto.
    public static var topeDeSubidaForzada: Duration = .seconds(20)
    /// Más tiempo por cada MB del disco (undécima revisión: un disco de 25 a 64 MB por una red lenta sí iba avanzando y el
    /// tope fijo lo cortaba).
    public static var topePorMB: Duration = .seconds(1)

    /// El tope de una subida forzada de `bytes`: `topeDeSubidaForzada` + `topePorMB` por MB.
    static func topeDeSubida(bytes: Int) -> Duration {
        topeDeSubidaForzada + topePorMB * Double(bytes) / 1_048_576
    }

    /// Cuánto espera `alSalir` a que termine lo que ya se estaba juntando antes de mandar (así la partida sí sube).
    public static let esperaAlSalir: Duration = .seconds(8)
    /// Cada cuánto se mira si ya terminó lo que se estaba juntando.
    static let sondeo: Duration = .milliseconds(100)

    func acordada(_ id: String) -> String? { defaults.string(forKey: "OrbitalPartidas.\(id)") }
    private func acordar(_ id: String, _ hash: String) {
        defaults.set(hash, forKey: "OrbitalPartidas.\(id)")
        Self.acuerdos[id, default: 0] += 1
    }
    /// Cuántas veces se acordó cada partida en este proceso (todas las sesiones): una sesión vieja que llega tarde sabe si
    /// otra ya la trajo (la nueva suele acordar la misma huella, así que comparar la huella no basta; revisión de ace35574f).
    static private(set) var acuerdos: [String: Int] = [:]
    /// La de aquí ya es la de la TV (`importar` trajo la misma): se acuerda como si se hubiera mandado, con su cuenta, su
    /// `PartidaEstado` y la elección cumplida. `aqui`: lo que quedó aquí (ya leído o recién escrito; no se vuelve a leer).
    func yaEsLaDeLaTV(_ partida: Partida, _ remota: TVPartida, aqui: [String: Data]) {
        acordar(partida.id, remota.hash)
        Eleccion.cumplida(partida: partida.id, raiz: raizCompartida)
        ultimo[partida.id] = "al día"
        informar(partida, remota, aqui: aqui)
    }

    /// Al abrir, cada partida vacía o en blanco aquí olvida lo acordado, antes de hablar con la TV (y aunque no se hable):
    /// si la de la TV no llega por el camino que sea, al salir se pregunta en vez de mandar encima de la buena (Kirby; rondas
    /// 3 y 4 de la revisión del 14 dic 2026). Si llega, `juntar` vuelve a acordar.
    ///
    /// Solo las que no van a `juntar` (que olvida con la lectura que ya hace: las de Switch o GameCube pesan decenas de MB y
    /// leerlas dos veces salía de la espera de 1,4 s; ronda 5), solo con algo acordado, y una que no se pudo leer (protegida
    /// o a medio escribir) no cuenta como vacía.
    func olvidarLasEnBlanco(_ cuales: [Partida]) async {
        for partida in cuales where acordada(partida.id) != nil {
            lecturasParaOlvidar += 1
            let enBlanco = await Task.detached(priority: .userInitiated) { () -> Bool? in
                guard let aqui = try? partida.read() else { return nil }
                return aqui.isEmpty || PartidaHash.enBlanco(aqui)
            }.value
            if enBlanco == true { olvidar(partida.id) }
        }
    }

    /// Para las pruebas: cuántas veces `olvidarLasEnBlanco` leyó una partida entera.
    private(set) var lecturasParaOlvidar = 0

    private func olvidar(_ id: String) { defaults.removeObject(forKey: "OrbitalPartidas.\(id)") }

    /// Al abrir: lo que diga `PartidaPaso` para cada partida.
    /// `hasta`: pasada esa hora ya no se cambia la partida de aquí (el juego pudo haber empezado con ella).
    public func alAbrir(tv: PartidasTV? = TVLink.load().map { PartidasTV(link: $0) }, hasta: ContinuousClock.Instant? = nil) async {
        guard !detenida else { return }
        let salida = salidas
        await fijarElecciones(alAbrir: true)   // antes de hablar con la TV: aunque no conteste
        // Si la TV no está o ya se está juntando, igual: lo jugado desde cero no sube callado (rondas 4 y 5).
        guard let tv, !trabajando, !detenida, salida == salidas else { await olvidarLasEnBlanco(partidas); return }
        trabajando = true
        defer { trabajando = false }
        for (i, partida) in partidas.enumerated() {
            guard salida == salidas, !detenida else {   // empezó `alSalir`: lo demás lo junta él
                await olvidarLasEnBlanco(Array(partidas[i...])); break
            }
            await juntar(partida, tv, alAbrir: true, hasta: hasta)
        }
    }

    /// Fase 2: antes de arrancar un juego que pidió Orbital, se trae la partida de la TV, esperando como mucho `espera`.
    /// Si ya se estaba juntando (al abrir la app), se espera a que termine. Si la TV tarda más, se juega con la de aquí (lo
    /// que cambie se junta al salir, y si cambiaron las dos se pregunta): nunca se queda la pantalla esperando.
    ///
    /// `traer`: si dentro de `espera` la TV contesta que tiene una más nueva (o elegiste la suya), se espera a bajarla hasta
    /// `traer` desde ahora (14 dic 2026, Kirby: con el telón de 1.4 s la TV contestaba a tiempo pero la partida no alcanzaba
    /// a bajar, y el juego abría callado con la vieja del iPhone). Sin TV o con la TV callada se sigue abriendo al instante.
    public func antesDeJugar(espera: Duration = .seconds(5), traer: Duration? = nil,
                             tv: PartidasTV? = TVLink.load().map { PartidasTV(link: $0) }) async {
        let inicio = ContinuousClock.now
        let hasta = inicio + espera
        plazo = hasta
        prorroga = traer.map { inicio + $0 }
        defer { prorroga = nil }   // pasada la espera, una respuesta tardía ya no alarga nada
        let listo = Bandera()
        // El plazo puede alargarse (`alargarPlazo`): se lee cada vez, y `detener`/`cerrarPlazo` lo cortan igual que antes.
        let vigente = { [weak self] in ContinuousClock.now < (self?.plazo ?? hasta) }
        Task { @MainActor in
            while self.trabajando || self.otraLaManda, vigente() { try? await Task.sleep(for: Self.sondeo) }
            await self.alAbrir(tv: tv)
            listo.poner()
        }
        // Si cancelan la espera («No abrir» o ✕ en el telón), se sale ya: con `try?` el ciclo giraba sin pausa en el hilo
        // principal hasta `hasta` (revisión de 998859c69: con la de la TV elegida son hasta 8 s).
        while !listo.puesta, vigente() {
            do { try await Task.sleep(for: .milliseconds(50)) } catch { break }
        }
    }

    /// Hasta cuándo puede alargarse el plazo de `antesDeJugar` para traer la de la TV (nil fuera de esa espera).
    var prorroga: ContinuousClock.Instant?

    /// La TV dijo a tiempo que tiene una partida para traer: el plazo se alarga hasta la prórroga, nunca después de que
    /// venció (pasado el plazo el juego pudo arrancar con la de aquí).
    private func alargarPlazo() {
        guard let prorroga, let plazo, ContinuousClock.now < plazo, prorroga > plazo else { return }
        self.plazo = prorroga
    }

    /// El juego ya arrancó: desde ahora ninguna traída de la TV escribe la partida de aquí (la que va en curso se corta al
    /// terminar de bajar; lo que cambie se junta al salir). iCube la llama al arrancar el juego: si no, `alAbrir` podía poner
    /// los `.gci` de la TV con Dolphin ya corriendo y al salir se mandaba la vieja encima de la nueva (revisión del 13 dic).
    public func cerrarPlazo() { plazo = .now }

    /// Al salir: solo se manda lo que cambió aquí (nunca se escribe mientras el juego puede seguir abierto).
    /// Si ya se estaba juntando (el `alAbrir` de antes de jugar, o el guardado al ir a segundo plano), espera a que
    /// termine, como mucho `espera`; antes se salía sin mandar y la partida no llegaba a la TV.
    public func alSalir(tv: @autoclosure () -> PartidasTV? = TVLink.load().map { PartidasTV(link: $0) },
                        espera: Duration = esperaAlSalir) async {
        let tiempo = tomarTiempo()   // antes que leer la llave de la TV
        await salir(tv: tv(), espera: espera, tiempo: tiempo)
    }

    /// Lo que corre al ir a segundo plano: el tiempo ya, y luego `alSalir` (la llave de la TV se lee ya con el tiempo).
    @discardableResult
    func alIrAFondo(tv: @escaping @MainActor () -> PartidasTV? = { TVLink.load().map { PartidasTV(link: $0) } },
                    espera: Duration = esperaAlSalir) -> Task<Void, Never> {
        let tiempo = tomarTiempo()
        return Task { @MainActor in await self.salir(tv: tv(), espera: espera, tiempo: tiempo) }
    }

    /// `alSalir` con el tiempo de segundo plano ya pedido (lo primero: antes se pedía después de leer la partida y fijar
    /// la elección, y iOS podía suspender la app en medio; cuarta revisión). Se suelta al terminar, una sola vez.
    private func salir(tv: PartidasTV?, espera: Duration, tiempo: TiempoDeFondo) async {
        defer { tiempo.soltar() }
        salidas += 1   // la vuelta de `alAbrir` que iba se corta en la siguiente partida
        // Con la pregunta abierta, lo demás no se mandaba (esperaba a que contestaras): se quita y queda para la próxima.
        cerrarPregunta()
        await fijarElecciones(alAbrir: false)   // aunque no haya TV: lo jugado aquí anula la elección vieja
        guard let tv, !detenida else { return }
        let hasta = ContinuousClock.now + espera
        let ids = partidas.map(\.id)
        for id in ids { Self.saliendo[id, default: 0] += 1 }
        defer {
            for id in ids {
                Self.saliendo[id, default: 1] -= 1
                if Self.saliendo[id] == 0 { Self.saliendo[id] = nil }
            }
        }
        while trabajando, !tiempo.vencido, ContinuousClock.now < hasta { try? await Task.sleep(for: Self.sondeo) }
        // Si mientras esperaba la reemplazó la sesión nueva (`start`), igual manda: la nueva espera a que termine.
        guard !trabajando, !tiempo.vencido else { return }
        trabajando = true
        defer { trabajando = false }
        for partida in partidas {
            guard !tiempo.vencido else { break }   // iOS quitó el tiempo: lo demás, la próxima vez
            await juntar(partida, tv, alAbrir: false, vencido: { tiempo.vencido })
        }
    }

    /// Cumple una elección a la fuerza, sin pasar por `PartidaPaso` (DukeX, sexta revisión de consolas del 14 dic 2026: con
    /// el disco de la Xbox a medio escribir, «Usar el de la TV» o «Mandar este»). `.tv`: trae la de la TV como `juntar`
    /// (respaldo, escribir, fechar y acordar); `.aqui`: la manda con `force` y acuerda la nueva. Así lo que se juegue después
    /// se manda solo (antes, sin acordar, al salir se preguntaba otra vez y elegir la TV perdía lo jugado). false si no se
    /// pudo (sin TV, detenida o la TV sin esa partida): no cambia nada.
    public func forzar(_ partida: Partida, _ cual: Eleccion.Cual,
                       tv: PartidasTV? = TVLink.load().map { PartidasTV(link: $0) }) async -> Bool {
        guard let tv, !detenida else { return false }
        let hasta = ContinuousClock.now + .seconds(8)
        while trabajando, !Task.isCancelled, ContinuousClock.now < hasta { try? await Task.sleep(for: Self.sondeo) }
        guard !trabajando, !detenida, !Task.isCancelled else { return false }
        trabajando = true
        defer { trabajando = false }
        do {
            let aqui = try partida.read()
            let tvAhora: TVPartida
            /// Lo que queda aquí: lo que llegó o lo que se mandó (`informar` no vuelve a leer el disco, con el juego ya corriendo).
            var queda = aqui
            switch cual {
            case .tv:
                let remota = try await tv.info(partida.id)
                let files = try await tv.bajar(partida.id)
                guard !files.isEmpty, !detenida, !Task.isCancelled else { return false }
                try traer(partida, files, respaldo: aqui, fecha: remota.updated, remota: remota)
                queda = files
                tvAhora = remota
                ultimo[partida.id] = "elegiste la de la TV"
            case .aqui:
                // Novena revisión: la subida no hereda la cancelación de quien llama. En DukeX, `seEnciende` cancela la
                // pregunta (y con ella este `forzar`): la cancelación llegaba a la subida, que lanzaba `URLError.cancelled`
                // con la TV ya guardada, y sin acordar salía otra pregunta falsa. La subida acuerda en cuanto la TV la
                // guardó (octava revisión: aunque la hayan detenido o cancelado) y, mientras va, `forzando` hace esperar a
                // `juntar` (décima revisión).
                let id = partida.id
                let jugada = Self.fecha(partida)
                // Undécima revisión: el tope va dentro de la subida (se corta sola también cuando quien la pidió ya se
                // fue) y crece con el disco; su hora queda en `forzando` para que `juntar` espere hasta ella.
                let hastaSubida = ContinuousClock.now + Self.topeDeSubida(bytes: aqui.values.reduce(0) { $0 + $1.count })
                let antes = Self.forzando[id]
                Self.forzando[id] = (max(antes?.hasta ?? hastaSubida, hastaSubida), (antes?.van ?? 0) + 1)
                let lista = Bandera()
                let subida = Task { @MainActor () -> String? in
                    defer {
                        if let f = Self.forzando[id] { Self.forzando[id] = f.van > 1 ? (f.hasta, f.van - 1) : nil }
                        lista.poner()
                    }
                    let carga = Task { @MainActor in try await tv.subir(id, aqui, base: nil, force: true, jugada: jugada) }
                    let vigia = Task { @MainActor in
                        try? await Task.sleep(until: hastaSubida, clock: .continuous)
                        if !Task.isCancelled { carga.cancel() }
                    }
                    defer { vigia.cancel() }
                    guard let nueva = try? await carga.value else { return nil }   // pasó el tope: nada se acuerda
                    self.acordar(id, nueva)
                    return nueva
                }
                while !lista.puesta, !Task.isCancelled { try? await Task.sleep(for: Self.sondeo) }
                // Detenida o cancelada (la Xbox se encendió): false, sin leer el disco otra vez (`informar` lo lee entero y
                // el juego ya corre; décima revisión). La subida sigue, con su tope, y acuerda sola si llega.
                guard !detenida, !Task.isCancelled else { return false }
                guard let nueva = await subida.value else { return false }
                tvAhora = TVPartida(hash: nueva, updated: Date().timeIntervalSince1970)
                ultimo[partida.id] = "elegiste la de aquí"
            }
            Eleccion.cumplida(partida: partida.id, raiz: raizCompartida)
            informar(partida, tvAhora, aqui: queda)
            return true
        } catch {
            return false
        }
    }

    func juntar(_ partida: Partida, _ tv: PartidasTV, alAbrir: Bool, hasta: ContinuousClock.Instant? = nil,
                vencido: @escaping () -> Bool = { false }) async {
        // Una detenida (la reemplazó otro `start`) nunca escribe la partida de aquí: la nueva junta, y con el juego corriendo
        // la vieja ponía los `.gci` de la TV encima (Pikmin abierto directo en iCube y luego desde Orbital).
        let aTiempo = { [hasta, self.plazo].compactMap { $0 }.min().map { ContinuousClock.now < $0 } ?? true }
        let puedeEscribir = { !self.detenida && !vencido() && aTiempo() }
        // Décima revisión: una subida forzada en camino aterriza primero (si no, la vieja pisaba lo que se manda ahora).
        // Undécima revisión: hasta la hora límite que dejó la subida (un poco más, para que su corte se asiente).
        while let f = Self.forzando[partida.id], !vencido(), ContinuousClock.now < f.hasta + .seconds(2),
              hasta.map({ ContinuousClock.now < $0 }) ?? true {
            try? await Task.sleep(for: Self.sondeo)
        }
        guard Self.forzando[partida.id] == nil else {
            // Ronda 6: esta salida temprana también olvida lo acordado si aquí está en blanco (como abrir sin TV); si no, lo
            // que juegues sobre la en blanco subía callado encima de la de la TV.
            if alAbrir { await olvidarLasEnBlanco([partida]) }
            ultimo[partida.id] = "pendiente para la próxima vez que abras"
            return
        }
        /// Los acuerdos al empezar: si otra sesión acuerda mientras esta espera, esta no avisa que «llegó tarde» (ya llegó).
        let acuerdosAntes = Self.acuerdos[partida.id]
        var remota: TVPartida?
        /// Lo que tiene la TV al terminar: tras mandar, la de aquí (no la de antes, que haría creer que hay que elegir).
        var tvAhora: TVPartida?
        /// Una sesión vieja que llega tarde cuando otra ya acordó: no toca nada (ni la nota ni el estado de la nueva; ronda 4).
        var callar = false
        /// Lo que hay aquí, leído una sola vez (y lo que llegó, si se trajo). nil: no se pudo leer (ronda 6).
        var contenido: [String: Data]?
        defer { if !callar { informar(partida, tvAhora ?? remota, aqui: contenido) } }
        do {
            let aqui: [String: Data]
            do { aqui = try partida.read() } catch {
                // Protegida o a medio escribir: no es «sin TV» ni cuenta como vacía; lo acordado y lo informado se quedan.
                ultimo[partida.id] = Self.sinLeerNota
                return
            }
            contenido = aqui
            let hashAqui = PartidaHash.of(aqui)
            // Al abrir sin partida aquí (o en blanco) se olvida lo acordado antes de todo: si la de la TV no llega (tarde, con
            // error, sin TV, la sesión detenida…), lo que juegues y lo de la TV quedan distintos de lo acordado y se pregunta
            // en vez de mandar callado encima de la buena (Kirby, y rondas 2 y 3 de la revisión del 14 dic 2026: olvidarlo
            // solo cuando no llegaba dejaba fuera la sesión detenida, `info` sin TV y `traer` con error). Si llega, se acuerda.
            let enBlancoAqui = aqui.isEmpty || PartidaHash.enBlanco(aqui)
            if alAbrir, enBlancoAqui { olvidar(partida.id) }
            remota = try await tv.info(partida.id)
            guard let remota else { return }
            var paso = PartidaPaso.decidir(aqui: hashAqui, tv: remota.hash, acordada: acordada(partida.id))
            // La de la TV en blanco y la de aquí con avance: no hay nada que cuidar allá, se manda, sin preguntar ni traer la
            // en blanco (que además nunca cae encima de una con datos). Pasa con un juego nuevo abierto sin TV: lo acordado,
            // la en blanco, se olvidó al abrir (ronda 5); y cuando la TV volvió a una en blanco con la de aquí sin cambios
            // (`.traer`; ronda 6, decisión: se manda). Antes de ver una elección: con la TV en blanco no hay qué elegir.
            if remota.blank == true, !enBlancoAqui, paso == .preguntar || paso == .traer {
                acordar(partida.id, remota.hash); paso = .mandar
            }
            // La de aquí en blanco (el núcleo la creó al abrir sin partida, o la de la TV no llegó a tiempo) nunca sube encima
            // de la de la TV: al abrir se trae la de la TV; al salir no se manda nada. Así pasó con Kirby: abrir no esperó,
            // el juego creó una en blanco y al salir `.mandar` la subió (2–12 dic 2026).
            // Las dos en blanco: no hay nada que cuidar; lo que juegues se manda (como si la TV no tuviera).
            if enBlancoAqui, remota.blank == true {
                acordar(partida.id, remota.hash); ultimo[partida.id] = "las dos en blanco"; return
            }
            if paso != .nada, enBlancoAqui, !remota.hash.isEmpty {
                guard alAbrir else { ultimo[partida.id] = Self.enBlancoNota; return }
                paso = .traer
            }
            // Fase 6: ya elegiste en Orbital (con las dos fotos) para estas dos versiones: se hace sin volver a preguntar.
            // Traer la de la TV solo al abrir (al salir el juego podría seguir abierto y pisarla).
            if paso == .preguntar, let eleccion = Eleccion.para(partida: partida.id, aqui: hashAqui, tv: remota.hash, alAbrir: alAbrir,
                                                                raiz: raizCompartida) {
                switch eleccion.cual {
                case .aqui:
                    let nueva = try await tv.subir(partida.id, aqui, base: nil, force: true, jugada: Self.fecha(partida))
                    acordar(partida.id, nueva); tvAhora = remota.subida(nueva)
                    Eleccion.cumplida(partida: partida.id, raiz: raizCompartida)
                    ultimo[partida.id] = "elegiste la de aquí"
                    return
                case .tv where alAbrir:
                    alargarPlazo()
                    let files: [String: Data]
                    do { files = try await tv.bajar(partida.id) } catch {
                        Eleccion.soloExacta(eleccion, aqui: hashAqui, partida: partida.id, raiz: raizCompartida)
                        throw error
                    }
                    guard puedeEscribir() else {
                        Eleccion.soloExacta(eleccion, aqui: hashAqui, partida: partida.id, raiz: raizCompartida)
                        ultimo[partida.id] = "pendiente para la próxima vez que abras"; return
                    }
                    try traer(partida, files, respaldo: aqui, fecha: remota.updated, remota: remota)
                    contenido = files
                    Eleccion.cumplida(partida: partida.id, raiz: raizCompartida)
                    ultimo[partida.id] = "elegiste la de la TV"
                    return
                case .tv:
                    paso = .traer   // queda pendiente para cuando abras
                }
            }
            switch paso {
            case .nada:
                acordar(partida.id, hashAqui); ultimo[partida.id] = "al día"
                Eleccion.cumplida(partida: partida.id, raiz: raizCompartida)   // ya son la misma: no hay nada que elegir
            case .mandar:
                let nueva = try await tv.subir(partida.id, aqui, base: acordada(partida.id), jugada: Self.fecha(partida))
                acordar(partida.id, nueva); tvAhora = remota.subida(nueva)
                ultimo[partida.id] = "mandada a la TV"; quienMando[partida.id] = alAbrir
            case .traer where alAbrir:
                alargarPlazo()
                // No llegó (tarde o con error): se dice (antes, nada; Kirby, 14 dic 2026). No si cerraste el telón (detenida),
                // si iOS quitó el tiempo ni si otra sesión ya la trajo mientras (entonces «juegas la del iPhone» sería falso).
                let noLlego = { [self] (titulo: String) in
                    guard Self.acuerdos[partida.id] == acuerdosAntes else { callar = true; return }
                    ultimo[partida.id] = Self.tvTardeNota
                    if !detenida, !vencido() { avisar(titulo, Textos.tvTardeDetalle) }
                }
                let files: [String: Data]
                do { files = try await tv.bajar(partida.id) } catch {
                    noLlego(Textos.tvNoLlego)
                    break
                }
                guard puedeEscribir() else {
                    noLlego(Textos.tvTarde)
                    break
                }
                try traer(partida, files, respaldo: aqui, fecha: remota.updated, remota: remota)
                contenido = files
                Eleccion.cumplida(partida: partida.id, raiz: raizCompartida)
                ultimo[partida.id] = "traída de la TV"
            case .preguntar where alAbrir:
                // La reemplazó otro `start` mientras hablaba con la TV: la nueva pregunta (nunca dos preguntas). Lo que sí
                // sigue es mandar: una sesión reemplazada igual sube lo que jugaste (la nueva espera a que termine), y
                // escribir aquí ya lo cuida `puedeEscribir`.
                guard !detenida else { return }
                let fechaTV = remota.updated.map { Date(timeIntervalSince1970: $0) }, fechaAqui = Self.fecha(partida)
                let pregunta = Task { @MainActor in await self.preguntar(partida, fechaTV, fechaAqui) }
                preguntaEnCurso = pregunta
                let respuesta = await pregunta.value
                preguntaEnCurso = nil
                switch respuesta {
                case true?:
                    // Elegiste la de la TV cuando el juego ya pudo arrancar con la de aquí (o la TV dejó de contestar): queda
                    // como elección exacta con la de aquí de ahora. Si cierras sin jugar, llega al abrir; si juegas, lo jugado
                    // no se pisa y se vuelve a preguntar (y así se dice: tercera revisión del 14 dic 2026).
                    let elegida = Eleccion(cual: .tv, aqui: hashAqui, tv: remota.hash, fecha: .distantPast)
                    guard puedeEscribir(), let files = try? await tv.bajar(partida.id), puedeEscribir() else {
                        tvLaProxima(elegida, partida); break
                    }
                    try traer(partida, files, respaldo: aqui, fecha: remota.updated, remota: remota)
                    contenido = files
                    ultimo[partida.id] = "elegiste la de la TV"
                case nil:
                    ultimo[partida.id] = "pendiente: se pregunta la próxima vez"
                case false?:
                    let nueva = try await tv.subir(partida.id, aqui, base: nil, force: true, jugada: Self.fecha(partida))
                    acordar(partida.id, nueva); tvAhora = remota.subida(nueva)
                    ultimo[partida.id] = "elegiste la de aquí"
                }
            case .traer, .preguntar:
                ultimo[partida.id] = "pendiente para la próxima vez que abras"
            }
        } catch TVFalla.enBlanco {
            ultimo[partida.id] = Self.enBlancoNota
        } catch TVFalla.conflicto {
            ultimo[partida.id] = "cambió en la TV mientras jugabas: se pregunta al abrir"
        } catch TVFalla.jugandoEnTV {
            ultimo[partida.id] = "se está jugando en la TV: se manda después"
        } catch TVFalla.red(404) {
            // La TV contesta pero no tiene este lugar en `config.yaml › saves`: no es «sin TV», y se dice.
            ultimo[partida.id] = "la TV todavía no guarda esta partida"
        } catch {
            ultimo[partida.id] = "sin TV: se intenta la próxima vez"
        }
    }

    /// Para Orbital (pestaña Juegos): cómo quedó la partida de aquí, en el llavero compartido (`PartidaEstado`). Lo de la
    /// TV, si esta vez no contestó, se queda como lo dejó la anterior.
    var informa = true
    /// Dónde están `Elecciones/` (la carpeta compartida); las pruebas usan otra.
    var raizCompartida: URL? = raizPorOmision
    /// En el iPhone, la carpeta compartida. En la Mac (las pruebas) ninguna: pedirla allá hace que macOS pregunte por los
    /// datos de otras apps y la prueba se queda esperando una respuesta que nadie da.
    static var raizPorOmision: URL? {
        #if canImport(UIKit)
        CarpetaCompartida.juegos
        #else
        nil
        #endif
    }
    /// Lo último que se informó de cada partida (también con `informa` apagado, para las pruebas).
    private(set) var informado: [String: PartidaEstado] = [:]
    /// `contenido`: lo que hay aquí, ya leído (ronda 6: se leía otra vez entera). nil si no se pudo leer: se queda la huella
    /// que se informó antes (decir «sin partida» haría creer a Orbital que no hay nada que cuidar).
    private func informar(_ partida: Partida, _ remota: TVPartida?, aqui contenido: [String: Data]?) {
        let antes = informa ? PartidaEstado.leer(partida.id) : informado[partida.id]
        // En blanco cuenta como sin partida: así Orbital dice «por traer» y no pregunta cuál seguir (ronda 4: preguntaba, y
        // elegir «la del iPhone» no se cumplía porque la en blanco nunca sube).
        // Las dos en blanco sí están juntas (ronda 5: decía «por traer»).
        let aqui = contenido.map { aqui -> String in
            let hash = PartidaHash.of(aqui)
            guard aqui.isEmpty || PartidaHash.enBlanco(aqui) else { return hash }
            if remota?.blank == true, let tv = remota?.hash { return tv }
            return hash == remota?.hash ? hash : ""
        } ?? antes?.aqui ?? ""
        let estado = PartidaEstado(aqui: aqui, acordada: acordada(partida.id) ?? "", nota: ultimo[partida.id] ?? "",
                                   fecha: Date().timeIntervalSince1970, tv: remota?.hash ?? antes?.tv,
                                   tvFecha: remota.map { $0.updated } ?? antes?.tvFecha,
                                   jugada: Self.fecha(partida)?.timeIntervalSince1970)
        informado[partida.id] = estado
        if informa { estado.save(partida.id) }
    }

    /// `fecha`: cuándo se guardó en la TV (segundos). Los archivos quedan con esa fecha: traer la de la TV no es «jugaste
    /// ahora» (antes «Seguir jugando» y la pregunta decían la hora en que llegó; revisión del 14 dic 2026).
    private func traer(_ partida: Partida, _ files: [String: Data], respaldo aqui: [String: Data], fecha: Double?,
                       remota: TVPartida? = nil) throws {
        // Una en blanco de la TV tampoco cae encima de una con datos de aquí (la TV pudo recibirla de una app de antes).
        if PartidaHash.enBlanco(files) || remota?.blank == true, !aqui.isEmpty, !PartidaHash.enBlanco(aqui) {
            throw TVFalla.enBlanco
        }
        Self.respaldar(partida, aqui)
        try partida.write(files)
        if let fecha { partida.fechar(Date(timeIntervalSince1970: fecha)) }
        acordar(partida.id, PartidaHash.of(files))
    }

    /// Elegiste la de la TV pero ya no se podía poner aquí: se guarda tu elección y se dice en pantalla.
    private func tvLaProxima(_ elegida: Eleccion, _ partida: Partida) {
        try? Eleccion.dejar(elegida, partida: partida.id, raiz: raizCompartida)
        ultimo[partida.id] = Self.tvLaProximaNota
        avisar(Textos.tvLaProxima, Textos.tvLaProximaDetalle)
    }
    static let enBlancoNota = "en blanco: no se junta encima de una con datos"
    static let sinLeerNota = "no se pudo leer la partida de aquí: se intenta la próxima vez"
    static let tvTardeNota = "pendiente para la próxima vez que abras"
    static let tvLaProximaNota = "elegiste la de la TV: llega al abrir si no juegas; si juegas, se pregunta otra vez"

    /// Cuántas copias y cuántos bytes en total se guardan por partida (L4): una partida de Switch o GameCube pesa decenas de
    /// MB y diez copias se comían medio GB. La más nueva se queda siempre, aunque sola pase el tope.
    static let respaldosMaximos = 10
    static let respaldosTope: Int64 = 100 * 1024 * 1024

    /// Antes de cambiar la de aquí, una copia (las últimas 10, sin pasar de `respaldosTope`) en Library de esta app.
    static func respaldar(_ partida: Partida, _ files: [String: Data], fm: FileManager = .default, raiz: URL? = nil,
                          tope: Int64 = respaldosTope) {
        guard !files.isEmpty, let lib = raiz ?? fm.urls(for: .libraryDirectory, in: .userDomainMask).first else { return }
        let folder = lib.appendingPathComponent("OrbitalPartidas/\(partida.id)")
        try? fm.createDirectory(at: folder, withIntermediateDirectories: true)
        let stamp = ISO8601DateFormatter().string(from: Date()).replacingOccurrences(of: ":", with: "-")
        try? StoredZip.make(files).write(to: folder.appendingPathComponent("\(stamp)-\(PartidaHash.of(files)).zip"))
        let all = ((try? fm.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []).sorted { $0.path < $1.path }
        for old in all.dropLast(respaldosMaximos) { try? fm.removeItem(at: old) }
        var total: Int64 = 0
        for (i, copia) in all.suffix(respaldosMaximos).reversed().enumerated() {   // de la más nueva a la más vieja
            total += Int64((try? copia.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
            if i > 0, total > tope { try? fm.removeItem(at: copia) }
        }
    }

    static func fecha(_ partida: Partida, fm: FileManager = .default) -> Date? {
        // Solo los archivos de esta partida (`Partida.archivos`): una carpeta o el archivo de otro juego en la misma tarjeta
        // no dicen cuándo jugaste este (tercera revisión del 14 dic 2026).
        partida.archivos(fm).compactMap { try? $0.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate }.max()
    }

    /// Lo más que espera la pregunta de qué partida (después queda pendiente y se pregunta la próxima vez que abras).
    static let topeDePregunta: Duration = .seconds(120)
    #if canImport(UIKit)
    /// Encima del telón (`.alert + 1`) y del botoncito: la pregunta no se va con ellos.
    @MainActor static let nivelDePregunta = UIWindow.Level.alert + 2
    #endif

    static func alerta(_ partida: Partida, _ tv: Date?, _ aqui: Date?) async -> Bool? {
        #if canImport(UIKit)
        let formato = DateFormatter()
        formato.locale = Locale(identifier: Textos.ingles ? "en_US" : "es_MX"); formato.dateStyle = .medium; formato.timeStyle = .short
        let deTV = tv.map { formato.string(from: $0) } ?? Textos.sinFecha, deAqui = aqui.map { formato.string(from: $0) } ?? Textos.sinFecha
        // Al abrir, la pantalla puede no existir todavía: se espera a que haya dónde preguntar (nunca se elige solo).
        for _ in 0..<600 where Escena.actual?.windows.first?.rootViewController == nil {
            if Task.isCancelled { return nil }
            try? await Task.sleep(nanoseconds: 100_000_000)
        }
        // Fer, 13 dic 2026 (revisión): encima del telón, pero en su propia ventana. Antes iba dentro de la del telón y, al
        // quitarse el telón (la app ya corre), la pregunta se iba sin contestar: nunca terminaba y la partida no se mandaba.
        // Y nunca espera para siempre: sin respuesta en `topeDePregunta`, queda pendiente (nil) y la alerta se quita (antes
        // se quedaba en pantalla y contestarla ya no hacía nada; revisión del 14 dic 2026).
        return await Respuesta.conTope(topeDePregunta) { (caja: UnaVez<Bool?>) in
            guard !caja.terminada, let escena = Escena.actual else { caja.dar(nil); return }
            let alert = UIAlertController(
                title: Textos.partidaCambio,
                message: Textos.partidaCambioDetalle(tv: deTV, aqui: deAqui),
                preferredStyle: .alert)
            var ventana: UIWindow? = UIWindow(windowScene: escena)
            let quitar = { ventana?.isHidden = true; ventana = nil }
            alert.addAction(UIAlertAction(title: Textos.seguirConLaDeTV, style: .default) { _ in quitar(); caja.dar(true) })
            alert.addAction(UIAlertAction(title: Textos.quedarmeConLaDeAqui, style: .default) { _ in quitar(); caja.dar(false) })
            caja.alCortar = { [weak alert] in alert?.dismiss(animated: false); quitar() }
            ventana?.windowLevel = Self.nivelDePregunta
            ventana?.rootViewController = UIViewController()
            ventana?.rootViewController?.view.backgroundColor = .clear
            ventana?.isHidden = false
            ventana?.rootViewController?.present(alert, animated: true)
        }
        #else
        return nil
        #endif
    }
}

/// Una respuesta que llega una sola vez y nunca se espera para siempre: pasado el tope, o si quien pregunta ya no la
/// necesita (la tarea se cancela: `detener`, `alSalir`), nil, y lo que se puso en pantalla se quita (`UnaVez.alCortar`).
enum Respuesta {
    static func conTope<T: Sendable>(_ tope: Duration, _ pedir: @escaping @Sendable @MainActor (UnaVez<T?>) -> Void) async -> T? {
        let caja = UnaVez<T?>()
        return await withTaskCancellationHandler {
            await withCheckedContinuation { (fin: CheckedContinuation<T?, Never>) in
                caja.esperar { fin.resume(returning: $0) }
                Task { try? await Task.sleep(for: tope); caja.cortar(nil) }
                Task { @MainActor in pedir(caja) }
            }
        } onCancel: { caja.cortar(nil) }
    }
}

/// Lo primero que llega gana; lo demás se ignora (la respuesta, el tope y la cancelación compiten).
final class UnaVez<T>: @unchecked Sendable {
    private let lock = NSLock()
    private var resultado: [T] = []   // vacío hasta que llega (T puede ser opcional)
    private var alTerminar: ((T) -> Void)?
    /// Lo que quita la pregunta de la pantalla cuando se corta sin respuesta.
    @MainActor var alCortar: (() -> Void)?

    var terminada: Bool { lock.withLock { !resultado.isEmpty } }

    @discardableResult func dar(_ valor: T) -> Bool {
        let fin: ((T) -> Void)?? = lock.withLock {
            guard resultado.isEmpty else { return nil }
            resultado = [valor]
            return .some(alTerminar)
        }
        guard let fin else { return false }
        fin?(valor)
        return true
    }

    /// Quien espera; si ya llegó, se le da en ese momento.
    func esperar(_ fin: @escaping (T) -> Void) {
        let ya: [T] = lock.withLock {
            if resultado.isEmpty { alTerminar = fin }
            return resultado
        }
        if let valor = ya.first { fin(valor) }
    }

    /// Se acabó el tiempo o ya no hace falta: si nadie contestó, `valor` y se quita lo que se puso en pantalla.
    func cortar(_ valor: T) {
        guard dar(valor) else { return }
        Task { @MainActor in self.alCortar?(); self.alCortar = nil }
    }
}

/// Una marca que se pone una vez, para esperar sin quedarse atorado.
final class Bandera: @unchecked Sendable {
    private let lock = NSLock()
    private var valor = false
    func poner() { lock.withLock { valor = true } }
    var puesta: Bool { lock.withLock { valor } }
}

/// El tiempo de segundo plano de una salida, que se suelta una sola vez aunque lo suelten el final de `alSalir` y el aviso
/// de iOS de que se acabó, en cualquier orden y desde cualquier hilo (`NSLock`).
final class TiempoDeFondo: @unchecked Sendable {
    private let cerrojo = NSLock()
    private var soltarlo: (@Sendable () -> Void)?
    private var pedido = false
    private var suelto = false
    private var _vencido = false

    /// iOS quitó este tiempo: lo que falta de esta salida ya no empieza ni escribe (la app se va a suspender).
    var vencido: Bool { cerrojo.lock(); defer { cerrojo.unlock() }; return _vencido }

    /// El aviso de iOS de que se acabó: se marca y se suelta.
    func vencer() {
        cerrojo.lock(); _vencido = true; cerrojo.unlock()
        soltar()
    }

    /// Con qué se suelta. Si ya se pidió soltarlo (iOS lo quitó al instante), se suelta ya.
    func poner(_ soltar: @escaping @Sendable () -> Void) {
        cerrojo.lock()
        guard pedido, !suelto else { soltarlo = soltar; cerrojo.unlock(); return }
        suelto = true
        cerrojo.unlock()
        soltar()
    }

    func soltar() {
        cerrojo.lock()
        pedido = true
        guard !suelto, let soltar = soltarlo else { cerrojo.unlock(); return }
        suelto = true; soltarlo = nil
        cerrojo.unlock()
        soltar()
    }
}

// Pruebas de `App/OrbitalReglas.swift` de DukeX (revisiones del 14 dic 2026). DukeX no tiene objetivo de pruebas: esto se
// compila junto con ese archivo TAL COMO SALE DEL PARCHE (`dukex.patch`; lo saca `tests/test_parches_consolas.py`) y con
// OrbitalPartidas de verdad (`ios/Engines/OrbitalPartidas/Sources/OrbitalPartidas`, lo mismo que `copiar-a-motor.sh` pone
// en DukeX), y se corre:
//   xcrun swiftc -parse-as-library -lz OrbitalReglas.swift <OrbitalPartidas>/*.swift dukex-reglas.swift -o /tmp/x && /tmp/x
// Sale con 1 si algo falla.
import Darwin
import Foundation

@MainActor
final class PartidasFalsas: PartidasDelDisco {
    var inicios: [(juntar: Bool, escuchar: Bool)] = []
    var mandados = 0
    var forzadas: [RespuestaDelDisco] = []
    var forzarDa = true
    /// Lo que pasa mientras se fuerza (séptima revisión: la Xbox se enciende a media subida).
    var alForzar: () -> Void = {}
    func iniciar(juntarAlAbrir: Bool, escucharSalida: Bool) { inicios.append((juntarAlAbrir, escucharSalida)) }
    func mandarYa() { mandados += 1 }
    func forzar(_ respuesta: RespuestaDelDisco) async -> Bool { forzadas.append(respuesta); alForzar(); return forzarDa }
}

/// La TV de mentiras para OrbitalPartidas de verdad: guarda una partida (`archivos`) y contesta como la de Orbital
/// (`/api/saves/<id>`, `/bundle` GET y PUT; sin `force` y con otra base, 409).
final class TVFalsa: URLProtocol {
    nonisolated(unsafe) static var archivos: [String: Data] = [:]
    nonisolated(unsafe) static var apagada = false
    /// Lo que pasa en la TV justo después de guardar una subida y antes de contestar (octava y novena revisión: encender
    /// la Xbox y detener a media subida). Corre en el hilo principal y la respuesta llega un poco después: si en ese rato
    /// cancelan la tarea que sube, URLSession para esta carga (`stopLoading`) y la subida lanza `URLError.cancelled`,
    /// como en la app.
    nonisolated(unsafe) static var alSubir: (@MainActor () -> Void)?
    /// Décima revisión: la subida forzada se guarda tarde (primero corre `alSubir`, la TV guarda `retrasoDeGuardado`
    /// después, si no la cancelaron antes), o nunca contesta (`colgada`: la guarda y no responde, hasta que la cancelen).
    nonisolated(unsafe) static var guardarTarde = false
    nonisolated(unsafe) static var retrasoDeGuardado = 0.3
    /// Cuántas subidas forzadas guardó tarde (duodécima revisión).
    nonisolated(unsafe) static var guardadasTarde = 0
    nonisolated(unsafe) static var colgada = false
    private var parado = false
    static var hash: String { PartidaHash.of(archivos) }

    static func tv() -> PartidasTV {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [TVFalsa.self]
        return PartidasTV(link: TVLink(base: "http://tv.falsa", key: "k"), session: URLSession(configuration: config))
    }

    override class func canInit(with request: URLRequest) -> Bool { request.url?.host == "tv.falsa" }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() { parado = true }

    override func startLoading() {
        let url = request.url!
        if Self.apagada { client?.urlProtocol(self, didFailWithError: URLError(.cannotConnectToHost)); return }
        var status = 200, body = Data()
        if url.path.hasSuffix("/bundle"), request.httpMethod == "PUT" {
            let datos = request.httpBody ?? request.httpBodyStream.map(Self.leer) ?? Data()
            let comp = URLComponents(url: url, resolvingAgainstBaseURL: false)
            let base = comp?.queryItems?.first { $0.name == "base" }?.value ?? ""
            let forzada = comp?.queryItems?.contains { $0.name == "force" && $0.value == "true" } ?? false
            if forzada, Self.colgada {   // guarda y nunca contesta: solo `stopLoading` la termina
                Self.archivos = (try? StoredZip.read(datos)) ?? [:]
                return
            }
            if forzada, Self.guardarTarde, let alSubir = Self.alSubir {
                Self.guardarTarde = false; Self.alSubir = nil   // una sola vez: la salida de después va normal
                DispatchQueue.main.async { MainActor.assumeIsolated { alSubir() } }
                DispatchQueue.global().asyncAfter(deadline: .now() + Self.retrasoDeGuardado) { [self] in
                    guard !parado else { return }
                    Self.guardadasTarde += 1
                    Self.archivos = (try? StoredZip.read(datos)) ?? [:]
                    let respuesta = try! JSONSerialization.data(withJSONObject: ["hash": Self.hash])
                    client?.urlProtocol(self, didReceive: HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil,
                                                                          headerFields: nil)!, cacheStoragePolicy: .notAllowed)
                    client?.urlProtocol(self, didLoad: respuesta)
                    client?.urlProtocolDidFinishLoading(self)
                }
                return
            }
            if !forzada, base != Self.hash {
                status = 409
                body = try! JSONSerialization.data(withJSONObject: ["detail": ["hash": Self.hash]])
            } else {
                Self.archivos = (try? StoredZip.read(datos)) ?? [:]
                body = try! JSONSerialization.data(withJSONObject: ["hash": Self.hash])
                if let alSubir = Self.alSubir {
                    DispatchQueue.main.async { MainActor.assumeIsolated { alSubir() } }
                    let respuesta = body
                    DispatchQueue.global().asyncAfter(deadline: .now() + 0.3) { [self] in
                        guard !parado else { return }   // cancelada: URLSession ya lanzó `URLError.cancelled`
                        client?.urlProtocol(self, didReceive: HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil,
                                                                              headerFields: nil)!, cacheStoragePolicy: .notAllowed)
                        client?.urlProtocol(self, didLoad: respuesta)
                        client?.urlProtocolDidFinishLoading(self)
                    }
                    return
                }
            }
        } else if url.path.hasSuffix("/bundle") {
            body = StoredZip.make(Self.archivos)
        } else {
            body = try! JSONSerialization.data(withJSONObject: ["hash": Self.hash, "updated": 1.0])
        }
        client?.urlProtocol(self, didReceive: HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil)!,
                            cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: body)
        client?.urlProtocolDidFinishLoading(self)
    }

    static func leer(_ stream: InputStream) -> Data {
        stream.open(); defer { stream.close() }
        var out = Data(), buf = [UInt8](repeating: 0, count: 65_536)
        while stream.hasBytesAvailable { let n = stream.read(&buf, maxLength: buf.count); if n <= 0 { break }; out.append(buf, count: n) }
        return out
    }
}

/// El disco contra OrbitalPartidas de verdad: `forzar` es el de la app (`OrbitalPartidas.forzar`) con la TV de mentiras,
/// `juntar` hace lo que haría la siguiente vez que la app abre (`alAbrir`) y `salir` lo de ir a segundo plano (`alSalir`),
/// contando las preguntas.
@MainActor
final class PartidasReales: PartidasDelDisco {
    let partida: Partida
    let op: OrbitalPartidas
    var preguntas = 0
    init(partida: Partida, defaults: UserDefaults) {
        self.partida = partida
        op = OrbitalPartidas([partida], defaults: defaults)
        op.raizCompartida = nil
        op.informa = false
        op.avisar = { _, _ in }
        op.preguntar = { [unowned self] _, _, _ in self.preguntas += 1; return nil }
    }
    func iniciar(juntarAlAbrir: Bool, escucharSalida: Bool) {}
    func mandarYa() {}
    func forzar(_ respuesta: RespuestaDelDisco) async -> Bool {
        await op.forzar(partida, respuesta == .tv ? .tv : .aqui, tv: TVFalsa.tv())
    }
    func juntar() async { await op.alAbrir(tv: TVFalsa.tv()) }
    func salir() async { await op.alSalir(tv: TVFalsa.tv()) }
    func aqui() -> Data? { try? partida.read()["xbox_hdd.qcow2"] }
}

var fallas = 0
/// Espera a que aterricen las subidas forzadas sueltas (como mucho 5 s).
@MainActor func sinSubidasForzadas() async {
    for _ in 0..<250 where !OrbitalPartidas.forzando.isEmpty { try? await Task.sleep(nanoseconds: 20_000_000) }
}

func espera(_ ok: Bool, _ que: String, linea: Int = #line) {
    if !ok { fallas += 1; print("FALLA (línea \(linea)): \(que)") }
}

@main
struct Pruebas {
    @MainActor
    static func main() async {
        // 1. JIT universal: sin zona, CS_DEBUGGED marcado sin depurador pegado no es JIT (así tronaba «lanzar»); con la zona
        // armada sí, aunque el depurador ya se haya soltado (el núcleo lo suelta a propósito al armarla: cuarta revisión,
        // la Xbox no abría nunca).
        espera(!OrbitalReglas.hayJIT(necesitaDepurador: true, zonaLista: false, pegado: false, csDebugged: true),
               "sin zona, CS_DEBUGGED sin depurador pegado no cuenta")
        espera(OrbitalReglas.hayJIT(necesitaDepurador: true, zonaLista: false, pegado: true, csDebugged: true),
               "sin zona y pegado: se puede armar")
        espera(OrbitalReglas.hayJIT(necesitaDepurador: true, zonaLista: true, pegado: false, csDebugged: false),
               "zona lista y depurador suelto: sí hay JIT")
        espera(OrbitalReglas.hayJIT(necesitaDepurador: false, zonaLista: false, pegado: false, csDebugged: true),
               "W^X: basta CS_DEBUGGED")
        espera(!OrbitalReglas.hayJIT(necesitaDepurador: false, zonaLista: false, pegado: false, csDebugged: false),
               "W^X sin nada: no")
        // El segundo juego del mismo proceso: la zona ya está y el depurador suelto; no hay otro viaje a StikDebug.
        espera(!OrbitalReglas.vaAStikDebug(necesitaViaje: true, universal: true, zonaLista: true, modoRapidoLlego: false,
                                           pegado: false, csDebugged: true), "segundo juego, zona lista: sin viaje")
        espera(!OrbitalReglas.vaAStikDebug(necesitaViaje: true, universal: true, zonaLista: true, modoRapidoLlego: true,
                                           pegado: false, csDebugged: true), "modo rápido, segundo juego: sin viaje")
        espera(OrbitalReglas.vaAStikDebug(necesitaViaje: true, universal: true, zonaLista: false, modoRapidoLlego: false,
                                          pegado: false, csDebugged: false), "primer juego sin JIT: a StikDebug")
        espera(!OrbitalReglas.vaAStikDebug(necesitaViaje: true, universal: true, zonaLista: false, modoRapidoLlego: true,
                                           pegado: true, csDebugged: true), "modo rápido con depurador: sin viaje")
        espera(OrbitalReglas.vaAStikDebug(necesitaViaje: true, universal: true, zonaLista: false, modoRapidoLlego: true,
                                          pegado: false, csDebugged: true), "modo rápido ya suelto y sin zona: a StikDebug")
        espera(!OrbitalReglas.vaAStikDebug(necesitaViaje: false, universal: true, zonaLista: false, modoRapidoLlego: false,
                                           pegado: false, csDebugged: false), "sin viaje pedido, no")
        espera(!OrbitalReglas.vaAStikDebug(necesitaViaje: true, universal: true, zonaLista: false, modoRapidoLlego: false,
                                           pegado: true, csDebugged: true), "quinta: universal y pegado ahora, sin viaje")
        // 4 y 5 (quinta revisión). La zona: del tamaño de este arranque; sin `ready`, solo si el depurador quedó suelto.
        let mb64 = 64 << 20
        espera(OrbitalReglas.zona(ready: true, armada: mb64, pedida: mb64, suelta: false) == .lista, "ready y mismo tamaño")
        espera(OrbitalReglas.zona(ready: true, armada: mb64, pedida: 128 << 20, suelta: true) == .otroTamano,
               "armada con otro tamaño: reabrir")
        espera(OrbitalReglas.zona(ready: nil, armada: mb64, pedida: mb64, suelta: true) == .lista, "copia: con tamaño y suelta")
        espera(OrbitalReglas.zona(ready: nil, armada: mb64, pedida: mb64, suelta: false) == .ninguna,
               "copia: con tamaño pero el depurador sigue pegado: no es la universal")
        espera(OrbitalReglas.zona(ready: nil, armada: 0, pedida: mb64, suelta: true) == .ninguna, "sin zona")
        espera(OrbitalReglas.zona(ready: false, armada: mb64, pedida: mb64, suelta: true) == .ninguna, "el núcleo dice que no")
        espera(OrbitalReglas.zona(ready: nil, armada: mb64, pedida: nil, suelta: true) == .lista, "sin tamaño pedido, vale")
        // Este proceso corre sin depurador: P_TRACED tiene que salir en falso (y un pid que no existe, también).
        espera(!OrbitalReglas.depuradorPegado(), "este proceso no tiene depurador pegado")
        espera(!OrbitalReglas.depuradorPegado(pid: 999_999), "un pid que no existe no tiene depurador")

        // El juego en curso (Buzon.jugando, 76f02dde6): solo cuando de verdad arrancó el del pedido.
        espera(OrbitalReglas.enCurso(arrancoUnJuego: true, pedido: "halo") == "halo", "arrancó el juego del pedido")
        espera(OrbitalReglas.enCurso(arrancoUnJuego: false, pedido: "halo") == nil, "el tablero no es el juego del pedido")
        espera(OrbitalReglas.enCurso(arrancoUnJuego: true, pedido: nil) == nil, "un juego de la lista de DukeX: ninguno")

        // 4. Lanzar: el candado de 30 s ya no vale si ese arranque terminó o falló.
        espera(!OrbitalReglas.bloqueaLanzar(corriendo: false, terminado: true, segundosDesdeArranque: 3),
               "un arranque que ya terminó no bloquea")
        espera(OrbitalReglas.bloqueaLanzar(corriendo: false, terminado: false, segundosDesdeArranque: 3),
               "un arranque en camino sí bloquea")
        espera(OrbitalReglas.bloqueaLanzar(corriendo: true, terminado: false, segundosDesdeArranque: 300), "corriendo bloquea")
        espera(!OrbitalReglas.bloqueaLanzar(corriendo: false, terminado: false, segundosDesdeArranque: 31), "después de 30 s no")

        // 6. Qué está abierto.
        func que(_ at: String?, _ pt: String?, _ orb: String?, _ carpeta: String?, _ pide: String, esJuego: Bool = true)
            -> OrbitalReglas.Abierto {
            OrbitalReglas.queHay(esJuego: esJuego, abiertoTitulo: at, pideTitulo: pt, abiertoDeOrbital: orb,
                                 abiertoEnCarpeta: carpeta, pideJuego: pide)
        }
        espera(que("4C410015", "0x4c410015", nil, nil, "halo") == .mismo, "mismo Title ID, escrito distinto")
        espera(que("4C410015", "4D530004", "halo", nil, "halo") == .otro, "Title ID distinto manda aunque el id coincida")
        espera(que(nil, nil, "halo", nil, "halo") == .mismo, "sin Title ID, el que pidió Orbital")
        espera(que(nil, nil, "halo", nil, "fable") == .otro, "sin Title ID y otro juego: antes le cambiaba el nombre")
        espera(que(nil, "4C410015", nil, "fable", "halo") == .otro, "sin Title ID del abierto, por su carpeta")
        espera(que(nil, nil, nil, "halo", "halo") == .mismo, "por carpeta, el mismo")
        espera(que(nil, nil, nil, nil, "halo") == .noSeSabe, "sin nada con qué comparar: no se sabe")
        espera(que(nil, "4C410015", nil, nil, "halo", esJuego: false) == .tablero, "el tablero de la Xbox abierto")
        espera(OrbitalReglas.aviso(.mismo, nombreAbierto: "A", pide: "B") == nil, "el mismo juego no avisa")
        espera(OrbitalReglas.aviso(.otro, nombreAbierto: "Halo", pide: "Fable") == "Cierra «Halo» para abrir «Fable».", "aviso")
        espera(OrbitalReglas.aviso(.tablero, nombreAbierto: "x", pide: "Fable")?.contains("tablero") == true, "aviso del tablero")
        espera(OrbitalReglas.aviso(.noSeSabe, nombreAbierto: "x", pide: "Fable") != nil, "no se sabe también avisa")

        // 2, 3 y 9. El disco: sucio desde que se enciende la Xbox, también tras un cierre de iOS; solo un final con estado 0
        // lo manda; si nunca se encendió, nada cambia.
        let suite = "pruebas-dukex-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        let falsas = PartidasFalsas()
        let disco = DiscoDeXbox(defaults: defaults, partidas: falsas)
        espera(!disco.alAbrirLaApp(), "limpio: no pregunta")
        espera(falsas.inicios.last! == (true, true), "limpio: al abrir trae y escucha la salida")
        // Un .failed antes de invoke (sin JIT, sin juego): ni ensucia ni apaga la sincronización.
        disco.termino(bien: false, vuelveAOrbital: false)
        espera(!disco.sucio && falsas.inicios.count == 1 && falsas.mandados == 0, "falló antes de encender: nada cambia")
        espera(falsas.inicios.last! == (true, true), "disco limpio: sigue sincronizando")
        disco.seEnciende()
        espera(disco.sucio, "al encender queda sucio")
        espera(falsas.inicios.last! == (false, false), "corriendo: ni trae ni manda al ir a segundo plano")
        // iOS cerró la app con la Xbox corriendo (jetsam): al volver a abrirla, la marca sigue, no se manda y pregunta.
        let otraVez = DiscoDeXbox(defaults: defaults, partidas: falsas)
        espera(otraVez.alAbrirLaApp(), "tras un cierre de iOS, pregunta")
        espera(otraVez.sucio && falsas.inicios.last! == (false, false), "tras un cierre de iOS, sucio no se manda")
        otraVez.termino(bien: true, vuelveAOrbital: false)
        espera(otraVez.sucio && falsas.mandados == 0, "un final de otro proceso no limpia lo que no encendió")
        disco.termino(bien: false, vuelveAOrbital: false)
        espera(disco.sucio && falsas.mandados == 0, "terminó mal: sigue sucio y no se manda")
        espera(falsas.inicios.last! == (false, false), "terminó mal: tampoco al ir a segundo plano")
        disco.seEnciende()
        disco.termino(bien: true, vuelveAOrbital: false)
        espera(!disco.sucio && falsas.mandados == 1, "terminó bien: limpio y se manda una vez")
        espera(falsas.inicios.last! == (false, true), "terminó bien: otra vez se manda al ir a segundo plano")
        disco.seEnciende()
        disco.termino(bien: true, vuelveAOrbital: true)
        espera(!disco.sucio && falsas.mandados == 1, "si vuelve a Orbital, se manda al irse, no dos veces")
        // 6 (quinta revisión). Tras encender y apagar la Xbox en este proceso, otro juego pide reabrir DukeX.
        espera(disco.hayQueReabrir, "ya corrió la Xbox: hay que reabrir")
        let nueva = DiscoDeXbox(defaults: defaults, partidas: falsas)
        nueva.termino(bien: false, vuelveAOrbital: false)
        espera(!nueva.hayQueReabrir, "un fallo antes de encender no pide reabrir")

        // 1, 2 y 3 (quinta revisión). La pregunta: una sola a la vez, nunca con la Xbox encendida, al volver al frente una
        // vez por proceso; la respuesta se fuerza y, si no se pudo, sigue sucio y se avisa.
        disco.seEnciende()
        let alVolver = DiscoDeXbox(defaults: defaults, partidas: falsas)
        var preguntas = 0
        var respuesta: RespuestaDelDisco? = .aqui
        alVolver.preguntar = { preguntas += 1; try? await Task.sleep(nanoseconds: 50_000_000); return respuesta }
        var fallidas: [RespuestaDelDisco] = []
        alVolver.avisarFalla = { fallidas.append($0) }
        let t1 = Task { @MainActor in await alVolver.resolver(alVolverAlFrente: true) }
        let t2 = Task { @MainActor in await alVolver.resolver(alVolverAlFrente: false) }
        await t1.value; await t2.value
        espera(preguntas == 1, "dos a la vez (volver al frente y un pedido de Orbital): una sola pregunta")
        espera(falsas.forzadas == [.aqui] && !alVolver.sucio, "«Mandar este» se fuerza y queda limpio")
        espera(falsas.inicios.last! == (false, true), "contestada: no se junta al abrir, se manda al salir")
        let encendida = DiscoDeXbox(defaults: defaults, partidas: falsas)
        encendida.preguntar = { preguntas += 1; return .tv }
        encendida.seEnciende()
        await encendida.resolver(alVolverAlFrente: false)
        espera(preguntas == 1, "con la Xbox encendida no se pregunta")
        let sinRespuesta = DiscoDeXbox(defaults: defaults, partidas: falsas)
        sinRespuesta.preguntar = { preguntas += 1; return nil }
        await sinRespuesta.resolver(alVolverAlFrente: true)
        await sinRespuesta.resolver(alVolverAlFrente: true)
        espera(preguntas == 2 && sinRespuesta.sucio, "sin respuesta: sigue sucio y al volver al frente no se repite")
        respuesta = .tv
        falsas.forzarDa = false
        let sinTV = DiscoDeXbox(defaults: defaults, partidas: falsas)
        sinTV.preguntar = { .tv }
        sinTV.avisarFalla = { fallidas.append($0) }
        await sinTV.resolver(alVolverAlFrente: false)
        espera(sinTV.sucio && fallidas == [.tv], "sin TV: sigue sucio y se avisa")
        falsas.forzarDa = true
        defaults.removeObject(forKey: DiscoDeXbox.clave)

        // 1 y 9 (quinta revisión). Contra OrbitalPartidas de verdad y una TV de mentiras: lo que contestas es lo que queda,
        // aquí y en la TV, y la siguiente vez que la app junta no cambia nada ni pregunta otra vez.
        let carpeta = FileManager.default.temporaryDirectory.appendingPathComponent("dukex-disco-\(UUID().uuidString)")
        let bios = carpeta.appendingPathComponent("BIOS")
        try? FileManager.default.createDirectory(at: bios, withIntermediateDirectories: true)
        // Un id propio: `traer` respalda el de aquí en Library/OrbitalPartidas/<id> (en la Mac, el de quien corre esto).
        let id = "pruebas-dukex-\(UUID().uuidString)"
        let partida = Partida(id: id, root: bios, folders: [.init(tv: "xbox_hdd.qcow2", here: "xbox_hdd.qcow2")])
        let a = Data("disco A".utf8), b = Data("disco B de la TV".utf8), c = Data("disco C a medio escribir".utf8)
        let d2 = Data("disco D2: jugaste después de contestar".utf8)
        /// Contestas; luego, si `juegas`, el disco de aquí cambia y la app va a segundo plano (`alSalir`), como al jugar y salir.
        func escenario(tv: Data, contesta: RespuestaDelDisco, juegas: Bool = false)
            async -> (aqui: Data?, tv: Data?, preguntas: Int, limpio: Bool) {
            let reales = PartidasReales(partida: partida, defaults: defaults)
            TVFalsa.archivos = ["xbox_hdd.qcow2": tv]
            defaults.set(PartidaHash.of(["xbox_hdd.qcow2": a]), forKey: "OrbitalPartidas.\(id)")   // juntas en A
            try? c.write(to: bios.appendingPathComponent("xbox_hdd.qcow2"))
            defaults.set(true, forKey: DiscoDeXbox.clave)
            let d = DiscoDeXbox(defaults: defaults, partidas: reales)
            d.preguntar = { contesta }
            await d.resolver(alVolverAlFrente: true)
            if juegas {
                // Como la app: tras contestar no se junta (`iniciar(juntarAlAbrir: false)`); se juega y se sale.
                try? d2.write(to: bios.appendingPathComponent("xbox_hdd.qcow2"))
                await reales.salir()
            } else {
                await reales.juntar()   // la siguiente vez que abre
            }
            return (reales.aqui(), TVFalsa.archivos["xbox_hdd.qcow2"], reales.preguntas, !d.sucio)
        }
        var r = await escenario(tv: a, contesta: .tv)   // la TV no cambió: antes `PartidaPaso` mandaba el disco a medias
        espera(r.aqui == a && r.tv == a && r.preguntas == 0 && r.limpio, "TV sin cambios + «Usar el de la TV»: queda el de la TV")
        r = await escenario(tv: b, contesta: .tv)
        espera(r.aqui == b && r.tv == b && r.preguntas == 0 && r.limpio, "cambiaron las dos + TV: el de la TV, sin otra pregunta")
        r = await escenario(tv: b, contesta: .aqui)    // antes quedaba pendiente (o preguntaba otra vez)
        espera(r.aqui == c && r.tv == c && r.preguntas == 0 && r.limpio, "cambiaron las dos + «Mandar este»: el de aquí en la TV")
        r = await escenario(tv: a, contesta: .aqui)
        espera(r.aqui == c && r.tv == c && r.preguntas == 0 && r.limpio, "TV sin cambios + «Mandar este»")
        // Sexta revisión: contestas, juegas y sales. Sin acordar la huella al forzar, `PartidaPaso` preguntaba otra vez y la TV
        // quedaba distinta (y elegir la TV perdía lo jugado). Ahora se manda solo.
        for (tv, contesta) in [(b, RespuestaDelDisco.tv), (b, .aqui), (a, .tv), (a, .aqui)] {
            r = await escenario(tv: tv, contesta: contesta, juegas: true)
            espera(r.aqui == d2 && r.tv == d2 && r.preguntas == 0 && r.limpio,
                   "contestas \(contesta), juegas y sales: lo jugado llega a la TV sin otra pregunta")
        }
        TVFalsa.apagada = true
        r = await escenario(tv: b, contesta: .tv)
        espera(r.aqui == c && !r.limpio, "sin TV: no se toca el de aquí y sigue sucio")
        TVFalsa.apagada = false
        // «Usar el de la TV» respalda el de aquí antes de cambiarlo (sexta revisión: antes no).
        let respaldos = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/OrbitalPartidas/\(id)")
        espera(((try? FileManager.default.contentsOfDirectory(atPath: respaldos.path)) ?? []).count > 0,
               "«Usar el de la TV» guarda una copia del de aquí")
        try? FileManager.default.removeItem(at: respaldos)
        try? FileManager.default.removeItem(at: carpeta)

        // 3 (sexta revisión). Modo rápido de Orbital: no se pregunta (Orbital no puede esperar); se juega con el de aquí y,
        // al terminar bien, queda limpio y se manda (`PartidaPaso` decide al salir).
        defaults.set(true, forKey: DiscoDeXbox.clave)
        let rapido = DiscoDeXbox(defaults: defaults, partidas: falsas)
        rapido.sinPreguntar = true
        var preguntasRapido = 0
        rapido.preguntar = { preguntasRapido += 1; return .tv }
        await rapido.resolver(alVolverAlFrente: true)
        await rapido.resolver(alVolverAlFrente: false)
        espera(preguntasRapido == 0 && rapido.sucio, "modo rápido: ni una pregunta")
        let mandadosAntes = falsas.mandados
        rapido.seEnciende()
        rapido.termino(bien: true, vuelveAOrbital: false)
        espera(!rapido.sucio && falsas.mandados == mandadosAntes + 1, "modo rápido: al terminar bien se manda")

        // Séptima revisión: el modo rápido con OrbitalPartidas de verdad. La TV tiene B, lo acordado es A y el de aquí está
        // sucio: no se pregunta, juegas y sales; la TV sigue en B, sin pregunta, y la partida queda pendiente (nada se pisa).
        do {
            let carpetaR = FileManager.default.temporaryDirectory.appendingPathComponent("pruebas-dukex-\(UUID().uuidString)")
            try? FileManager.default.createDirectory(at: carpetaR, withIntermediateDirectories: true)
            let idR = "pruebas-dukex-\(UUID().uuidString)"
            let partidaR = Partida(id: idR, root: carpetaR, folders: [.init(tv: "xbox_hdd.qcow2", here: "xbox_hdd.qcow2")])
            let a = Data("disco A".utf8), b = Data("disco B de la TV".utf8)
            let c = Data("disco C a medio escribir".utf8), d2 = Data("disco D2 jugado".utf8)
            let reales = PartidasReales(partida: partidaR, defaults: defaults)
            TVFalsa.archivos = ["xbox_hdd.qcow2": b]
            defaults.set(PartidaHash.of(["xbox_hdd.qcow2": a]), forKey: "OrbitalPartidas.\(idR)")
            try? c.write(to: carpetaR.appendingPathComponent("xbox_hdd.qcow2"))
            defaults.set(true, forKey: DiscoDeXbox.clave)
            let d = DiscoDeXbox(defaults: defaults, partidas: reales)
            d.sinPreguntar = true
            var preguntasDisco = 0
            d.preguntar = { preguntasDisco += 1; return .tv }
            await d.resolver(alVolverAlFrente: false)
            d.seEnciende()
            try? d2.write(to: carpetaR.appendingPathComponent("xbox_hdd.qcow2"))
            d.termino(bien: true, vuelveAOrbital: false)
            await reales.salir()
            // Al salir no se pregunta (la app va a segundo plano): queda pendiente. La próxima vez que abra, sí pregunta,
            // porque cambiaron las dos (B en la TV, D2 aquí): eso es lo correcto y se comprueba abajo.
            espera(preguntasDisco == 0 && reales.preguntas == 0, "modo rápido de verdad: al salir no pregunta; queda pendiente")
            espera(TVFalsa.archivos["xbox_hdd.qcow2"] == b && reales.aqui() == d2, "modo rápido de verdad: la TV sigue en B")
            espera(reales.op.ultimo[idR]?.contains("pendiente") == true,
                   "modo rápido de verdad: queda pendiente (\(reales.op.ultimo[idR] ?? "nada"))")
            espera(defaults.string(forKey: "OrbitalPartidas.\(idR)") == PartidaHash.of(["xbox_hdd.qcow2": a]),
                   "modo rápido de verdad: lo acordado no se mueve")
            await reales.juntar()
            espera(reales.preguntas == 1 && TVFalsa.archivos["xbox_hdd.qcow2"] == b && reales.aqui() == d2,
                   "modo rápido de verdad: al abrir otra vez pregunta (cambiaron las dos) y no pisa nada")
            try? FileManager.default.removeItem(at: carpetaR)
            try? FileManager.default.removeItem(at: FileManager.default.homeDirectoryForCurrentUser
                .appendingPathComponent("Library/OrbitalPartidas/\(idR)"))
            defaults.removeObject(forKey: DiscoDeXbox.clave)
        }

        // Séptima revisión: la Xbox se enciende mientras se fuerza tu respuesta. El disco sigue sucio y no se escucha la
        // salida como si estuviera limpio (antes `responder` borraba la marca con la Xbox corriendo).
        defaults.set(true, forKey: DiscoDeXbox.clave)
        let aMedias = DiscoDeXbox(defaults: defaults, partidas: falsas)
        falsas.inicios = []
        falsas.forzarDa = true
        falsas.alForzar = { aMedias.seEnciende() }
        var avisosMedias = 0
        aMedias.avisarFalla = { _ in avisosMedias += 1 }
        let respondio = await aMedias.responder(.aqui)
        espera(!respondio && aMedias.sucio, "encendida a media subida: sigue sucio")
        espera(!falsas.inicios.contains { $0.escuchar }, "encendida a media subida: no escucha la salida como limpio")
        var preguntasMedias = 0
        aMedias.preguntar = { preguntasMedias += 1; return .aqui }
        await aMedias.resolver(alVolverAlFrente: false)
        espera(preguntasMedias == 0 && avisosMedias == 0, "encendida: no se pregunta ni se avisa falla")

        // Octava revisión: la detienen justo después de que la TV guardó «Mandar este». Lo acordado ya es lo de la TV, así
        // que lo que juegues después se manda solo al salir (con el OrbitalPartidas nuevo) y al abrir no hay pregunta falsa.
        do {
            let carpetaS = FileManager.default.temporaryDirectory.appendingPathComponent("pruebas-dukex-\(UUID().uuidString)")
            try? FileManager.default.createDirectory(at: carpetaS, withIntermediateDirectories: true)
            let idS = "pruebas-dukex-\(UUID().uuidString)"
            let partidaS = Partida(id: idS, root: carpetaS, folders: [.init(tv: "xbox_hdd.qcow2", here: "xbox_hdd.qcow2")])
            let a = Data("disco A".utf8), b = Data("disco B de la TV".utf8)
            let c = Data("disco C a medio escribir".utf8), d2 = Data("disco D2 jugado".utf8)
            let vieja = PartidasReales(partida: partidaS, defaults: defaults)
            TVFalsa.archivos = ["xbox_hdd.qcow2": b]
            defaults.set(PartidaHash.of(["xbox_hdd.qcow2": a]), forKey: "OrbitalPartidas.\(idS)")
            try? c.write(to: carpetaS.appendingPathComponent("xbox_hdd.qcow2"))
            defaults.set(true, forKey: DiscoDeXbox.clave)
            let d = DiscoDeXbox(defaults: defaults, partidas: vieja)
            // Como en la app (novena revisión): contestas «Mandar este» y, a media subida, la Xbox se enciende (cancela la
            // pregunta y con ella `forzar`) y el OrbitalPartidas se detiene.
            d.preguntar = { .aqui }
            TVFalsa.alSubir = { d.seEnciende(); vieja.op.detener() }
            await d.resolver(alVolverAlFrente: false)
            await sinSubidasForzadas()   // la subida suelta sigue y acuerda sola
            TVFalsa.alSubir = nil
            espera(d.sucio && TVFalsa.archivos["xbox_hdd.qcow2"] == c, "detenida a media subida: la TV ya tiene la de aquí")
            espera(defaults.string(forKey: "OrbitalPartidas.\(idS)") == PartidaHash.of(["xbox_hdd.qcow2": c]),
                   "detenida a media subida: se acuerda igual")
            d.seEnciende()
            try? d2.write(to: carpetaS.appendingPathComponent("xbox_hdd.qcow2"))
            d.termino(bien: true, vuelveAOrbital: false)
            let nueva = PartidasReales(partida: partidaS, defaults: defaults)   // el `start` que la reemplazó
            await nueva.salir()
            espera(TVFalsa.archivos["xbox_hdd.qcow2"] == d2 && nueva.op.ultimo[idS]?.contains("pendiente") != true,
                   "detenida a media subida: lo jugado llega a la TV (\(nueva.op.ultimo[idS] ?? "nada"))")
            await nueva.juntar()
            espera(nueva.preguntas == 0 && vieja.preguntas == 0, "detenida a media subida: al abrir no hay pregunta falsa")
            try? FileManager.default.removeItem(at: carpetaS)
            try? FileManager.default.removeItem(at: FileManager.default.homeDirectoryForCurrentUser
                .appendingPathComponent("Library/OrbitalPartidas/\(idS)"))
            defaults.removeObject(forKey: DiscoDeXbox.clave)
        }
        falsas.alForzar = {}
        defaults.removeObject(forKey: DiscoDeXbox.clave)

        // Décima revisión: la TV guarda la subida forzada DESPUÉS de encender la Xbox, y en medio la sesión nueva sale con
        // lo jugado (D2). La salida espera a que aterrice la forzada: en la TV y en lo acordado queda D2, no el C viejo.
        do {
            let carpetaT = FileManager.default.temporaryDirectory.appendingPathComponent("pruebas-dukex-\(UUID().uuidString)")
            try? FileManager.default.createDirectory(at: carpetaT, withIntermediateDirectories: true)
            let idT = "pruebas-dukex-\(UUID().uuidString)"
            let partidaT = Partida(id: idT, root: carpetaT, folders: [.init(tv: "xbox_hdd.qcow2", here: "xbox_hdd.qcow2")])
            let a = Data("disco A".utf8), b = Data("disco B de la TV".utf8)
            let c = Data("disco C a medio escribir".utf8), d2 = Data("disco D2 jugado".utf8)
            let vieja = PartidasReales(partida: partidaT, defaults: defaults)
            TVFalsa.archivos = ["xbox_hdd.qcow2": b]
            defaults.set(PartidaHash.of(["xbox_hdd.qcow2": a]), forKey: "OrbitalPartidas.\(idT)")
            try? c.write(to: carpetaT.appendingPathComponent("xbox_hdd.qcow2"))
            defaults.set(true, forKey: DiscoDeXbox.clave)
            let d = DiscoDeXbox(defaults: defaults, partidas: vieja)
            d.preguntar = { .aqui }
            var avisosT = 0
            d.avisarFalla = { _ in avisosT += 1 }
            let nueva = PartidasReales(partida: partidaT, defaults: defaults)   // el `start` que reemplaza a la vieja
            var salida: Task<Void, Never>?
            TVFalsa.guardarTarde = true
            TVFalsa.alSubir = {
                d.seEnciende(); vieja.op.detener()
                try? d2.write(to: carpetaT.appendingPathComponent("xbox_hdd.qcow2"))   // juegas
                d.termino(bien: true, vuelveAOrbital: false)
                salida = Task { @MainActor in await nueva.salir() }                    // y sales, con la forzada en camino
            }
            await d.resolver(alVolverAlFrente: false)
            for _ in 0..<100 where salida == nil { try? await Task.sleep(nanoseconds: 10_000_000) }
            await salida?.value
            await sinSubidasForzadas()
            TVFalsa.guardarTarde = false
            TVFalsa.alSubir = nil
            espera(TVFalsa.archivos["xbox_hdd.qcow2"] == d2, "forzada que aterriza tarde: la TV se queda con lo jugado")
            espera(defaults.string(forKey: "OrbitalPartidas.\(idT)") == PartidaHash.of(["xbox_hdd.qcow2": d2]),
                   "forzada que aterriza tarde: lo acordado es lo jugado, no el disco viejo")
            await nueva.juntar()
            espera(nueva.preguntas == 0 && avisosT == 0, "forzada que aterriza tarde: sin pregunta ni aviso")
            try? FileManager.default.removeItem(at: carpetaT)
            try? FileManager.default.removeItem(at: FileManager.default.homeDirectoryForCurrentUser
                .appendingPathComponent("Library/OrbitalPartidas/\(idT)"))
            defaults.removeObject(forKey: DiscoDeXbox.clave)
        }

        // Décima revisión: la subida forzada tiene tope. Si la TV nunca contesta, «Mandar este» se rinde a tiempo (sigue
        // sucio, nada se acuerda y la pregunta no se queda viva).
        do {
            let carpetaU = FileManager.default.temporaryDirectory.appendingPathComponent("pruebas-dukex-\(UUID().uuidString)")
            try? FileManager.default.createDirectory(at: carpetaU, withIntermediateDirectories: true)
            let idU = "pruebas-dukex-\(UUID().uuidString)"
            let partidaU = Partida(id: idU, root: carpetaU, folders: [.init(tv: "xbox_hdd.qcow2", here: "xbox_hdd.qcow2")])
            try? Data("disco C".utf8).write(to: carpetaU.appendingPathComponent("xbox_hdd.qcow2"))
            TVFalsa.archivos = ["xbox_hdd.qcow2": Data("disco B".utf8)]
            defaults.set("huella-A", forKey: "OrbitalPartidas.\(idU)")
            defaults.set(true, forKey: DiscoDeXbox.clave)
            let reales = PartidasReales(partida: partidaU, defaults: defaults)
            let d = DiscoDeXbox(defaults: defaults, partidas: reales)
            d.preguntar = { .aqui }
            d.avisarFalla = { _ in }
            let antes = OrbitalPartidas.topeDeSubidaForzada
            OrbitalPartidas.topeDeSubidaForzada = .milliseconds(300)
            TVFalsa.colgada = true
            let inicio = ContinuousClock.now
            await d.resolver(alVolverAlFrente: false)
            let tardo = ContinuousClock.now - inicio
            await sinSubidasForzadas()
            TVFalsa.colgada = false
            OrbitalPartidas.topeDeSubidaForzada = antes
            espera(tardo < .seconds(3) && d.sucio && OrbitalPartidas.forzando.isEmpty,
                   "TV colgada: «Mandar este» se rinde en el tope (\(tardo))")
            espera(TVFalsa.archivos["xbox_hdd.qcow2"] == Data("disco C".utf8) &&
                   defaults.string(forKey: "OrbitalPartidas.\(idU)") == "huella-A",
                   "TV colgada (guardó y no contestó): nada se acuerda")
            try? FileManager.default.removeItem(at: carpetaU)
            defaults.removeObject(forKey: DiscoDeXbox.clave)
        }

        // Undécima revisión: la subida forzada es más lenta que su tope y en medio sales con lo jugado (D2). La subida se
        // corta sola en su tope (aunque quien la pidió ya se fue), la salida la espera, y nunca aterriza el disco viejo
        // después de D2.
        do {
            let carpetaV = FileManager.default.temporaryDirectory.appendingPathComponent("pruebas-dukex-\(UUID().uuidString)")
            try? FileManager.default.createDirectory(at: carpetaV, withIntermediateDirectories: true)
            let idV = "pruebas-dukex-\(UUID().uuidString)"
            let partidaV = Partida(id: idV, root: carpetaV, folders: [.init(tv: "xbox_hdd.qcow2", here: "xbox_hdd.qcow2")])
            let b = Data("disco B de la TV".utf8), c = Data("disco C viejo".utf8), d2 = Data("disco D2 jugado".utf8)
            let vieja = PartidasReales(partida: partidaV, defaults: defaults)
            TVFalsa.archivos = ["xbox_hdd.qcow2": b]
            defaults.set(PartidaHash.of(["xbox_hdd.qcow2": b]), forKey: "OrbitalPartidas.\(idV)")
            try? c.write(to: carpetaV.appendingPathComponent("xbox_hdd.qcow2"))
            defaults.set(true, forKey: DiscoDeXbox.clave)
            let d = DiscoDeXbox(defaults: defaults, partidas: vieja)
            d.preguntar = { .aqui }
            d.avisarFalla = { _ in }
            let nueva = PartidasReales(partida: partidaV, defaults: defaults)
            var salida: Task<Void, Never>?
            let (topeAntes, porMBAntes) = (OrbitalPartidas.topeDeSubidaForzada, OrbitalPartidas.topePorMB)
            OrbitalPartidas.topeDeSubidaForzada = .milliseconds(400)
            OrbitalPartidas.topePorMB = .zero
            TVFalsa.guardarTarde = true
            // Duodécima revisión: bastante más que el tope (400 ms) y que la espera de `juntar` (tope + 2 s): sin el vigía que
            // corta la carga, la vieja aterrizaría a los 3 s, después de D2.
            TVFalsa.retrasoDeGuardado = 3.0
            TVFalsa.alSubir = {
                d.seEnciende(); vieja.op.detener()
                try? d2.write(to: carpetaV.appendingPathComponent("xbox_hdd.qcow2"))
                d.termino(bien: true, vuelveAOrbital: false)
                salida = Task { @MainActor in await nueva.salir() }
            }
            await d.resolver(alVolverAlFrente: false)
            for _ in 0..<100 where salida == nil { try? await Task.sleep(nanoseconds: 10_000_000) }
            await salida?.value
            await sinSubidasForzadas()
            try? await Task.sleep(for: .seconds(3.5))   // por si la vieja aterrizara tarde
            TVFalsa.guardarTarde = false
            TVFalsa.retrasoDeGuardado = 0.3
            TVFalsa.alSubir = nil
            OrbitalPartidas.topeDeSubidaForzada = topeAntes
            OrbitalPartidas.topePorMB = porMBAntes
            espera(TVFalsa.archivos["xbox_hdd.qcow2"] == d2, "forzada más lenta que su tope: en la TV queda lo jugado")
            espera(defaults.string(forKey: "OrbitalPartidas.\(idV)") == PartidaHash.of(["xbox_hdd.qcow2": d2]),
                   "forzada más lenta que su tope: lo acordado es lo jugado")
            try? FileManager.default.removeItem(at: carpetaV)
            try? FileManager.default.removeItem(at: FileManager.default.homeDirectoryForCurrentUser
                .appendingPathComponent("Library/OrbitalPartidas/\(idV)"))
            defaults.removeObject(forKey: DiscoDeXbox.clave)
        }

        // Duodécima revisión: `forzar` mide su tope con los bytes del disco, y `juntar` espera hasta esa hora (no solo el
        // tope base). Base 300 ms y 10 s por MB con un disco de 512 KB: unos 5.3 s. La forzada guarda a los 3 s (más que
        // la base + 2 s) y en medio sales con D2: la salida la espera y D2 llega después; nada viejo queda encima.
        do {
            let carpetaW = FileManager.default.temporaryDirectory.appendingPathComponent("pruebas-dukex-\(UUID().uuidString)")
            try? FileManager.default.createDirectory(at: carpetaW, withIntermediateDirectories: true)
            let idW = "pruebas-dukex-\(UUID().uuidString)"
            let partidaW = Partida(id: idW, root: carpetaW, folders: [.init(tv: "xbox_hdd.qcow2", here: "xbox_hdd.qcow2")])
            let b = Data("disco B de la TV".utf8), c = Data(repeating: 7, count: 512 * 1024)
            let d2 = Data("disco D2 jugado".utf8)
            let vieja = PartidasReales(partida: partidaW, defaults: defaults)
            TVFalsa.archivos = ["xbox_hdd.qcow2": b]
            defaults.set(PartidaHash.of(["xbox_hdd.qcow2": b]), forKey: "OrbitalPartidas.\(idW)")
            try? c.write(to: carpetaW.appendingPathComponent("xbox_hdd.qcow2"))
            defaults.set(true, forKey: DiscoDeXbox.clave)
            let d = DiscoDeXbox(defaults: defaults, partidas: vieja)
            d.preguntar = { .aqui }
            d.avisarFalla = { _ in }
            let nueva = PartidasReales(partida: partidaW, defaults: defaults)
            var salida: Task<Void, Never>?
            var restante: Duration?
            let (topeAntes, porMBAntes) = (OrbitalPartidas.topeDeSubidaForzada, OrbitalPartidas.topePorMB)
            OrbitalPartidas.topeDeSubidaForzada = .milliseconds(300)
            OrbitalPartidas.topePorMB = .seconds(10)
            TVFalsa.guardarTarde = true
            TVFalsa.retrasoDeGuardado = 3.0
            TVFalsa.guardadasTarde = 0
            TVFalsa.alSubir = {
                restante = OrbitalPartidas.forzando[idW].map { $0.hasta - ContinuousClock.now }
                d.seEnciende(); vieja.op.detener()
                try? d2.write(to: carpetaW.appendingPathComponent("xbox_hdd.qcow2"))
                d.termino(bien: true, vuelveAOrbital: false)
                salida = Task { @MainActor in await nueva.salir() }
            }
            await d.resolver(alVolverAlFrente: false)
            for _ in 0..<100 where salida == nil { try? await Task.sleep(nanoseconds: 10_000_000) }
            await salida?.value
            await sinSubidasForzadas()
            TVFalsa.guardarTarde = false
            TVFalsa.retrasoDeGuardado = 0.3
            TVFalsa.alSubir = nil
            OrbitalPartidas.topeDeSubidaForzada = topeAntes
            OrbitalPartidas.topePorMB = porMBAntes
            espera(restante.map { $0 > .seconds(4.5) && $0 < .seconds(5.4) } == true,
                   "el tope de la forzada cuenta los bytes del disco (quedaban \(String(describing: restante)))")
            espera(TVFalsa.guardadasTarde == 1, "la forzada sí llegó (no la cortó el tope base)")
            espera(TVFalsa.archivos["xbox_hdd.qcow2"] == d2
                   && defaults.string(forKey: "OrbitalPartidas.\(idW)") == PartidaHash.of(["xbox_hdd.qcow2": d2]),
                   "la salida esperó a la forzada hasta su hora: en la TV y en lo acordado queda D2")
            try? FileManager.default.removeItem(at: carpetaW)
            try? FileManager.default.removeItem(at: FileManager.default.homeDirectoryForCurrentUser
                .appendingPathComponent("Library/OrbitalPartidas/\(idW)"))
            defaults.removeObject(forKey: DiscoDeXbox.clave)
        }

        // Undécima revisión: el tope crece con el disco (20 s + 1 s por MB).
        espera(OrbitalPartidas.topeDeSubida(bytes: 64 * 1_048_576) == .seconds(84)
               && OrbitalPartidas.topeDeSubida(bytes: 0) == .seconds(20), "el tope crece 1 s por MB")

        // 4 (sexta revisión). Si la Xbox se enciende con la pregunta abierta, la pregunta se corta (no tapa el juego) y no se
        // dice «no se pudo traer el disco de la TV».
        defaults.set(true, forKey: DiscoDeXbox.clave)
        let abierta = DiscoDeXbox(defaults: defaults, partidas: falsas)
        var cortada = false, avisos = 0
        abierta.preguntar = {
            for _ in 0..<200 where !Task.isCancelled { try? await Task.sleep(nanoseconds: 5_000_000) }
            cortada = Task.isCancelled
            return nil
        }
        abierta.avisarFalla = { _ in avisos += 1 }
        let enCurso = Task { @MainActor in await abierta.resolver(alVolverAlFrente: false) }
        try? await Task.sleep(nanoseconds: 30_000_000)
        abierta.seEnciende()
        await enCurso.value
        espera(cortada && avisos == 0 && abierta.sucio, "al encender, la pregunta se corta y no avisa")
        // Décima revisión: la cortada no detiene al siguiente `resolver`. Aquí la pregunta tarda 1 s en enterarse del corte
        // (como una subida suelta): antes, el siguiente `resolver` esperaba ese segundo con el telón puesto.
        defaults.set(true, forKey: DiscoDeXbox.clave)
        let lenta = DiscoDeXbox(defaults: defaults, partidas: falsas)
        lenta.preguntar = { await Task.detached { try? await Task.sleep(for: .seconds(1)) }.value; return nil }
        lenta.avisarFalla = { _ in avisos += 1 }
        let primera = Task { @MainActor in await lenta.resolver(alVolverAlFrente: false) }
        try? await Task.sleep(nanoseconds: 30_000_000)
        lenta.seEnciende()
        let inicio = ContinuousClock.now
        await lenta.resolver(alVolverAlFrente: false)
        espera(ContinuousClock.now - inicio < .milliseconds(300), "la pregunta cortada no detiene al siguiente resolver")
        await primera.value
        let tarde = DiscoDeXbox(defaults: defaults, partidas: falsas)
        tarde.preguntar = { tarde.seEnciende(); return .tv }   // contestas justo cuando ya se encendió
        tarde.avisarFalla = { _ in avisos += 1 }
        await tarde.resolver(alVolverAlFrente: false)
        espera(avisos == 0 && tarde.sucio, "encendida al contestar: no es una falla de la TV, no avisa")
        defaults.removeObject(forKey: DiscoDeXbox.clave)

        // Sin dejar nada: la suite y su archivo (removePersistentDomain deja el .plist vacío).
        defaults.removePersistentDomain(forName: suite)
        CFPreferencesAppSynchronize(suite as CFString)
        let archivo = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Preferences/\(suite).plist")
        try? FileManager.default.removeItem(at: archivo)
        espera(!FileManager.default.fileExists(atPath: archivo.path), "la suite de prueba se borra")
        print(fallas == 0 ? "dukex-reglas: todo bien" : "dukex-reglas: \(fallas) fallas")
        exit(fallas == 0 ? 0 : 1)
    }
}

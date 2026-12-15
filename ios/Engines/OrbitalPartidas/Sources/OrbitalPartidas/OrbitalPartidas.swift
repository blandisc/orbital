import Foundation
#if canImport(UIKit)
import UIKit
#endif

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
    public internal(set) var ultimo: [String: String] = [:]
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
    var preguntaEnCurso: Task<Bool?, Never>?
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
    ///
    /// Devuelve lo que leyó, por id: `juntar` lo usa en vez de leer otra vez (ronda 7: con una elección esperando, abrir
    /// leía la partida entera dos veces).
    @discardableResult
    func fijarElecciones(alAbrir: Bool) async -> [String: Lectura] {
        let raiz = raizCompartida
        var leidas: [String: Lectura] = [:]
        for partida in partidas where Eleccion.pendiente(partida: partida.id, raiz: raiz) != nil {
            guard let lectura = await Self.leerAparte(partida) else { continue }
            await trasLeerParaElegir?()
            leidas[partida.id] = lectura
            Eleccion.fijar(partida: partida.id, aqui: lectura.huella, alAbrir: alAbrir, raiz: raiz)
        }
        return leidas
    }
    /// Para las pruebas: corre justo después de leer la partida para fijar una elección (lo que pase en el disco mientras).
    var trasLeerParaElegir: (() async -> Void)?

    /// La partida de aquí, leída y con su huella fuera del hilo principal (nil si no se pudo leer). La huella de una de
    /// Switch o de GameCube (decenas de MB) también trababa la app (ronda 8).
    nonisolated static func leerAparte(_ partida: Partida) async -> Lectura? {
        await Task.detached(priority: .userInitiated) { () -> Lectura? in
            // Cómo estaba el disco antes de leer: si cambia mientras, la lectura queda vieja (y se lee otra vez), nunca al revés.
            let escrituras = Partida.escrituras.cuantas(partida), fecha = Self.fecha(partida)
            guard let datos = try? partida.read() else { return nil }
            return Lectura(datos: datos, huella: PartidaHash.of(datos), escrituras: escrituras, fecha: fecha)
        }.value
    }

    /// Sube cada vez que empieza `alSalir`: la vuelta de `alAbrir` que iba corriendo se corta ahí (lo que falta lo junta
    /// `alSalir`, que ya no espera; antes, al quitar la pregunta, `alAbrir` seguía con la siguiente partida y podía
    /// preguntar otra vez). Tercera revisión del 14 dic 2026.
    private var salidas = 0
    /// Para las pruebas: quién mandó cada partida a la TV (true: `alAbrir`; false: `alSalir`).
    internal(set) var quienMando: [String: Bool] = [:]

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
                MainActor.assumeIsolated { _ = me.alIrAFondo() }   // `_ =`: el Xcode de la CI no deduce el tipo si regresa una tarea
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
    static internal(set) var forzando: [String: (hasta: ContinuousClock.Instant, van: Int)] = [:]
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

    /// Acuerda la huella recién subida solo si mientras subía no se olvidó lo acordado (otra sesión abrió y encontró aquí
    /// una en blanco): si no, lo jugado desde cero saldría como «.mandar» encima de la buena. Las cuatro subidas (`forzar` y
    /// las tres de `juntar`) pasan por aquí (rondas 7 y 8). false: se quedó olvidado.
    @discardableResult
    func acordarSiNoSeOlvido(_ id: String, _ nueva: String, olvidosAntes: Int?) -> Bool {
        guard Self.olvidos[id] == olvidosAntes else { return false }
        acordar(id, nueva)
        return true
    }
    func acordada(_ id: String) -> String? { defaults.string(forKey: "OrbitalPartidas.\(id)") }
    func acordar(_ id: String, _ hash: String) {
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
    /// `leidas`: lo que ya se leyó al fijar las elecciones (no se vuelve a leer).
    func olvidarLasEnBlanco(_ cuales: [Partida], leidas: [String: Lectura] = [:]) async {
        for partida in cuales where acordada(partida.id) != nil {
            let aqui: [String: Data]?
            if let ya = leidas[partida.id], ya.vigente(partida) { aqui = ya.datos } else {
                lecturasParaOlvidar += 1
                aqui = await Self.leerAparte(partida)?.datos
            }
            guard let aqui else { continue }   // no se pudo leer: no cuenta como vacía
            if aqui.isEmpty || PartidaHash.enBlanco(aqui) { olvidar(partida.id) }
        }
    }

    /// Para las pruebas: cuántas veces `olvidarLasEnBlanco` leyó una partida entera.
    private(set) var lecturasParaOlvidar = 0

    func olvidar(_ id: String) {
        defaults.removeObject(forKey: "OrbitalPartidas.\(id)")
        Self.olvidos[id, default: 0] += 1
    }
    /// Cuántas veces se olvidó lo acordado de cada partida en este proceso (todas las sesiones, como `acuerdos`): una subida
    /// forzada que aterriza después de un olvido no vuelve a acordar (ronda 7: la en blanco quedaba acordada otra vez y lo
    /// jugado desde cero se mandaba encima de la buena).
    static private(set) var olvidos: [String: Int] = [:]

    /// Al abrir: lo que diga `PartidaPaso` para cada partida.
    /// `hasta`: pasada esa hora ya no se cambia la partida de aquí (el juego pudo haber empezado con ella).
    public func alAbrir(tv: PartidasTV? = TVLink.load().map { PartidasTV(link: $0) }, hasta: ContinuousClock.Instant? = nil) async {
        guard !detenida else { return }
        let salida = salidas
        let leidas = await fijarElecciones(alAbrir: true)   // antes de hablar con la TV: aunque no conteste
        // Si la TV no está o ya se está juntando, igual: lo jugado desde cero no sube callado (rondas 4 y 5).
        guard let tv, !trabajando, !detenida, salida == salidas else {
            await olvidarLasEnBlanco(partidas, leidas: leidas); return
        }
        trabajando = true
        defer { trabajando = false }
        for (i, partida) in partidas.enumerated() {
            guard salida == salidas, !detenida else {   // empezó `alSalir`: lo demás lo junta él
                await olvidarLasEnBlanco(Array(partidas[i...]), leidas: leidas); break
            }
            await juntar(partida, tv, alAbrir: true, hasta: hasta, leida: leidas[partida.id])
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
    func alargarPlazo() {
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
        // Antes de soltar el tiempo (quien lo pidió todavía corre) y una sola vez: el gancho se va con esta salida.
        var completa = false
        defer { let gancho = alTerminarDeSalir; alTerminarDeSalir = nil; gancho?(completa) }
        salidas += 1   // la vuelta de `alAbrir` que iba se corta en la siguiente partida
        // Con la pregunta abierta, lo demás no se mandaba (esperaba a que contestaras): se quita y queda para la próxima.
        cerrarPregunta()
        let leidas = await fijarElecciones(alAbrir: false)   // aunque no haya TV: lo jugado aquí anula la elección vieja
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
            await juntar(partida, tv, alAbrir: false, vencido: { tiempo.vencido }, leida: leidas[partida.id])
        }
        completa = !tiempo.vencido && partidas.allSatisfy { p in informado[p.id].map { $0.aqui == $0.acordada } ?? false }
    }

    /// Lo que corre al terminar una salida (mandó, no había nada que mandar o se acabó el tiempo), todavía con el tiempo de
    /// segundo plano, una sola vez (se quita al correr). `completa`: todo quedó igual que en la TV. DukeX lo usa para decirle
    /// a Orbital cómo quedó (`SalidaDeJuego`) y cerrarse tras volver: así el siguiente juego abre en una app nueva y no pide
    /// «cierra la app» (15 dic 2026).
    public var alTerminarDeSalir: (@MainActor (_ completa: Bool) -> Void)?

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
    internal(set) var informado: [String: PartidaEstado] = [:]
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

    nonisolated static func fecha(_ partida: Partida, fm: FileManager = .default) -> Date? {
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

/// La partida de aquí leída aparte (`leerAparte`), con su huella y cómo estaba el disco al leerla. Si después se escribió
/// (`Partida.escrituras`: `juntar` trajo la de la TV mientras se leía) o cambió su fecha (el juego guardó mientras otra
/// partida esperaba su pregunta), ya no vale: se lee otra vez. Ronda 8: la de antes se mandaba encima de la recién traída.
struct Lectura: Sendable {
    let datos: [String: Data]
    let huella: String
    let escrituras: Int
    let fecha: Date?

    func vigente(_ partida: Partida) -> Bool {
        Partida.escrituras.cuantas(partida) == escrituras && OrbitalPartidas.fecha(partida) == fecha
    }
}

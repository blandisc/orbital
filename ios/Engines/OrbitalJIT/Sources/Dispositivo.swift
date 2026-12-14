import Darwin
import Foundation
import idevice

/// Habla con el propio iPhone por la VPN local de StikDebug: túnel, servidor remoto, depurador y latido. Tomado de
/// StikDebug (`JITEnableContext`, commit 63713ea), con el archivo de emparejamiento en memoria (nunca a disco) y lanzando
/// con `kill_existing`: tras soltarse, una app ya no puede reservar memoria de modo rápido, así que cada juego va en
/// proceso nuevo.
///
/// Un juego nunca deja la pantalla negra esperando (3 dic 2026, tras el cuelgue de la 3004): la app se abre **en marcha,
/// nunca en pausa** (una app abierta en pausa no corre ni una línea y, si Orbital deja de correr, se queda al frente en negro
/// sin poder ni reiniciar el iPhone), y desde que abre la cuida el `Vigilante`: 5 s sin respuesta del depurador y la cierra.
/// `VigilanteTests` falla si alguien vuelve a abrir en pausa o quita el vigilante.
final class Dispositivo {
    struct Fallo: Error, CustomStringConvertible {
        let clave: String   // la palabra que entiende Orbital: «sin-vpn», «emparejamiento», «no-abre», «fallo»
        let detalle: String
        var description: String { "\(clave): \(detalle)" }
    }

    private let emparejamiento: Data
    private let puerto: UInt16

    init(emparejamiento: Data, puerto: UInt16? = nil) {
        self.emparejamiento = emparejamiento
        self.puerto = puerto ?? PuertoRemoto.buscar()
    }

    static func error(_ ffi: UnsafeMutablePointer<IdeviceFfiError>?, _ que: String, clave: String = "fallo") -> Fallo {
        guard let ffi else { return Fallo(clave: clave, detalle: que) }
        defer { idevice_error_free(ffi) }
        let msg = ffi.pointee.message.map { String(cString: $0) } ?? "código \(ffi.pointee.code)"
        return Fallo(clave: clave, detalle: "\(que): \(msg)")
    }

    // MARK: - Túnel

    struct Tunel {
        var adapter: OpaquePointer?
        var handshake: OpaquePointer?
        mutating func cerrar() {
            if let handshake { rsd_handshake_free(handshake); self.handshake = nil }
            if let adapter { adapter_free(adapter); self.adapter = nil }
        }
    }

    func abrirTunel(_ nombre: String) throws -> Tunel {
        var archivo: OpaquePointer?
        let leido = emparejamiento.withUnsafeBytes { raw in
            rp_pairing_file_from_bytes(raw.bindMemory(to: UInt8.self).baseAddress, UInt(emparejamiento.count), &archivo)
        }
        if let leido { throw Self.error(leido, "No se pudo leer el emparejamiento", clave: "emparejamiento") }
        guard let archivo else { throw Fallo(clave: "emparejamiento", detalle: "archivo vacío") }
        defer { rp_pairing_file_free(archivo) }

        var addr = sockaddr_in()
        addr.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        addr.sin_family = sa_family_t(AF_INET)
        addr.sin_port = puerto.bigEndian
        _ = PuertoRemoto.ip.withCString { inet_pton(AF_INET, $0, &addr.sin_addr) }

        var tunel = Tunel()
        let ffi = nombre.withCString { host in
            withUnsafePointer(to: &addr) { p in
                p.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                    tunnel_create_rppairing($0, socklen_t(MemoryLayout<sockaddr_in>.size), host, archivo, nil, nil,
                                            &tunel.adapter, &tunel.handshake)
                }
            }
        }
        if let ffi {
            tunel.cerrar()
            let e = Self.error(ffi, "No se abrió el túnel", clave: "sin-vpn")
            // Un emparejamiento rechazado también falla aquí; se distingue por el mensaje de la librería.
            let rechazo = e.detalle.localizedCaseInsensitiveContains("pair") || e.detalle.localizedCaseInsensitiveContains("auth")
            throw rechazo ? Fallo(clave: "emparejamiento", detalle: e.detalle) : e
        }
        guard tunel.adapter != nil, tunel.handshake != nil else {
            tunel.cerrar()
            throw Fallo(clave: "sin-vpn", detalle: "túnel sin manijas")
        }
        return tunel
    }

    // MARK: - Imagen de desarrollador

    /// Dónde deja Orbital la imagen de desarrollador (la baja al preparar el modo rápido; `DeveloperImage` en la app).
    static var carpetaDeImagen: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("DDI", isDirectory: true)
    }

    /// Tras reiniciar el iPhone, iOS desmonta la imagen de desarrollador y el depurador ya no conecta: antes había que
    /// abrir StikDebug para montarla (10 dic 2026). Ahora se monta aquí, con la manera de iOS 26.4 en adelante (cryptex),
    /// si hace falta y si Orbital ya bajó los archivos. En iOS más viejos no se toca: StikDebug sigue de respaldo.
    func asegurarImagen(_ adapter: OpaquePointer, _ handshake: OpaquePointer, paso: (String) -> Void) throws {
        let v = ProcessInfo.processInfo.operatingSystemVersion
        guard v.majorVersion > 26 || (v.majorVersion == 26 && v.minorVersion >= 4) else { return }
        var instalada: UnsafeMutablePointer<InstalledCryptexC>?
        if cryptexd_installed_ddi(adapter, handshake, &instalada) == nil {
            defer { cryptexd_free_installed_cryptex(instalada) }
            if instalada != nil { return }   // ya está montada: lo normal
        }
        let carpeta = Self.carpetaDeImagen
        let faltan = ["BuildManifest.plist", "Image.dmg", "Image.dmg.trustcache", "Image.dmg.cryptex_info", "Image.dmg.root_hash"]
            .filter { !FileManager.default.fileExists(atPath: carpeta.appendingPathComponent($0).path) }
        guard faltan.isEmpty else { throw Fallo(clave: "sin-imagen", detalle: "faltan \(faltan.joined(separator: ", "))") }
        paso("imagen")
        var paquete: OpaquePointer?
        if let ffi = cryptex1_assets_load(carpeta.path, &paquete) { throw Self.error(ffi, "No se leyó la imagen", clave: "sin-imagen") }
        guard let paquete else { throw Fallo(clave: "sin-imagen", detalle: "imagen vacía") }
        defer { cryptex1_assets_free(paquete) }
        if let ffi = cryptexd_install_ddi(adapter, handshake, paquete, nil) { throw Self.error(ffi, "No se montó la imagen", clave: "sin-imagen") }
    }

    // MARK: - Lanzar y depurar

    /// Abre `bundleID` en marcha (cerrando la que hubiera; queda al frente) y le pasa el depurador a `guion` mientras el latido
    /// mantiene viva la conexión y el vigilante cuida que no se quede detenida. `guion` devuelve si soltó la app: si no, o si
    /// algo falla después de abrirla, la app se cierra (nunca se queda detenida al frente).
    /// Con `pid` (GC-B, 4 dic 2026) no abre nada: se pega a una app que ya corre al frente (Orbital misma, que pidió el modo
    /// rápido para sí); si se atora, el vigilante la cierra igual.
    func depurar(bundleID: String, entorno: [String: String], pid yaAbierta: UInt64? = nil, paso: (String) -> Void,
                 guion: (_ pid: UInt64, _ depurador: OpaquePointer, _ vigilante: Vigilante) -> Bool) throws {
        var tunel = try abrirTunel("OrbitalJIT")
        defer { tunel.cerrar() }
        guard let adapter = tunel.adapter, let handshake = tunel.handshake else { return }
        paso("tunel")

        var remoto: OpaquePointer?
        if let ffi = remote_server_connect_rsd(adapter, handshake, &remoto) {
            throw Self.error(ffi, "No se conectó el servidor remoto", clave: "sin-vpn")
        }
        guard let remoto else { throw Fallo(clave: "fallo", detalle: "servidor remoto vacío") }
        defer { remote_server_free(remoto) }

        try asegurarImagen(adapter, handshake, paso: paso)

        var depurador: OpaquePointer?
        if let ffi = debug_proxy_connect_rsd(adapter, handshake, &depurador) {
            throw Self.error(ffi, "No se conectó el depurador (¿imagen de desarrollador sin montar?)")
        }
        guard let depurador else { throw Fallo(clave: "fallo", detalle: "depurador vacío") }
        defer { debug_proxy_free(depurador) }

        // En marcha, nunca en pausa: si de aquí en adelante algo se atora, la app sigue viva y el vigilante la cierra.
        let lanzada = Date()   // un latido de antes de esta hora es de la apertura anterior (cuarta revisión)
        let pid = try yaAbierta ?? lanzar(bundleID, entorno: entorno, suspendida: false, cerrarOtra: true, remoto: remoto)
        paso("abierta")

        let datos = emparejamiento, puerto = puerto
        let vigilante = Vigilante { Dispositivo.cerrar(pid: pid, emparejamiento: datos, puerto: puerto) }
        vigilante.empezar()
        var soltada = false
        defer {
            vigilante.parar()
            // Sin soltarla bien, la app podría quedar detenida esperando al depurador: se cierra.
            if !soltada, !vigilante.cerro { Dispositivo.cerrar(pid: pid, emparejamiento: datos, puerto: puerto) }
        }

        debug_proxy_send_ack(depurador)
        debug_proxy_send_ack(depurador)
        _ = try? comando("QStartNoAckMode", depurador)
        debug_proxy_set_ack_mode(depurador, 0)
        vigilante.latido()

        let latido = Latido(dispositivo: self)
        latido.empezar()
        defer { latido.parar() }

        paso("preparando")
        guard guion(pid, depurador, vigilante), !vigilante.cerro else {
            if vigilante.cerro { throw Fallo(clave: "vigilante", detalle: "\(Int(Vigilante.espera)) s sin respuesta del depurador") }
            return
        }
        // El guion ya mandó «D»; se confirma que la app de verdad siguió (12 dic 2026: DukeX quedó detenida en
        // `jit26_detach` y iOS la mató). Ya no se manda una interrupción a ciegas: podía volver a detenerla.
        // Y si la app sabe latir (Orbital pasó dónde), que lata después de soltarla: tras «D» el depurador suele cerrar la
        // conexión y «?» ya no dice nada (revisión del 14 dic 2026).
        let deLaApp = entorno[Soltar.variableDelLatido].map { ruta in { Soltar.leerLatido(ruta) } }
        if Soltar.confirmar(CanalReal(dispositivo: self, depurador: depurador, latido: vigilante.latido),
                            latido: vigilante.latido, deLaApp: deLaApp, lanzada: lanzada) != nil {
            throw Fallo(clave: "fallo", detalle: Soltar.detalle)   // el defer la cierra; OrbitalJIT la abre otra vez
        }
        soltada = true
    }

    /// Cierra la app desde un túnel propio: el del depurador puede estar atorado esperando una respuesta que no llega.
    static func cerrar(pid: UInt64, emparejamiento: Data, puerto: UInt16) {
        let dispositivo = Dispositivo(emparejamiento: emparejamiento, puerto: puerto)
        guard var tunel = try? dispositivo.abrirTunel("OrbitalJITVigilante"),
              let adapter = tunel.adapter, let handshake = tunel.handshake else {
            NSLog("OrbitalJIT: el vigilante no pudo abrir su túnel para cerrar %llu", pid); return
        }
        defer { tunel.cerrar() }
        var remoto: OpaquePointer?
        if let ffi = remote_server_connect_rsd(adapter, handshake, &remoto) { idevice_error_free(ffi); return }
        guard let remoto else { return }
        defer { remote_server_free(remoto) }
        var control: OpaquePointer?
        if let ffi = process_control_new(remoto, &control) { idevice_error_free(ffi); return }
        guard let control else { return }
        defer { process_control_free(control) }
        if let ffi = process_control_kill_app(control, pid) { idevice_error_free(ffi) }
        NSLog("OrbitalJIT: el vigilante cerró la app %llu", pid)
    }

    private func lanzar(_ bundleID: String, entorno: [String: String], suspendida: Bool, cerrarOtra: Bool,
                        remoto: OpaquePointer) throws -> UInt64 {
        var control: OpaquePointer?
        if let ffi = process_control_new(remoto, &control) { throw Self.error(ffi, "Sin control de procesos") }
        guard let control else { throw Fallo(clave: "fallo", detalle: "control de procesos vacío") }
        defer { process_control_free(control) }
        var pid: UInt64 = 0
        let variables = entorno.sorted { $0.key < $1.key }.map { "\($0.key)=\($0.value)" }
        var cadenas: [UnsafePointer<CChar>?] = variables.map { UnsafePointer(strdup($0)) }
        defer { cadenas.forEach { free(UnsafeMutablePointer(mutating: $0)) } }
        let ffi = bundleID.withCString { id in
            cadenas.withUnsafeMutableBufferPointer { buf in
                process_control_launch_app(control, id, buf.isEmpty ? nil : buf.baseAddress, UInt(buf.count), nil, 0,
                                           suspendida, cerrarOtra, &pid)
            }
        }
        if let ffi { throw Self.error(ffi, "No se abrió \(bundleID)", clave: "no-abre") }
        return pid
    }

    func comando(_ texto: String, _ depurador: OpaquePointer) throws -> String? {
        guard let cmd = debugserver_command_new(texto, nil, 0) else { throw Fallo(clave: "fallo", detalle: "comando \(texto)") }
        var respuesta: UnsafeMutablePointer<CChar>?
        let ffi = debug_proxy_send_command(depurador, cmd, &respuesta)
        debugserver_command_free(cmd)
        defer { if let respuesta { idevice_string_free(respuesta) } }
        if let ffi { throw Self.error(ffi, "Falló \(texto)") }
        return respuesta.map { String(cString: $0) }
    }
}

/// El latido: mientras se depura, el iPhone pregunta «¿sigues ahí?» cada 2–3 s; sin respuesta corta la sesión y el juego
/// queda detenido. Va en su propio túnel y su propio hilo (StikDebug, `DebugHeartbeatKeepAlive`).
final class Latido {
    private let dispositivo: Dispositivo
    private let cola = DispatchQueue(label: "mx.iracheta.orbital.jit.latido", qos: .utility)
    private let candado = NSLock()
    private var detener = false
    private let parado = DispatchSemaphore(value: 0)

    init(dispositivo: Dispositivo) { self.dispositivo = dispositivo }

    func empezar() { cola.async { [self] in correr() } }

    func parar() {
        candado.lock(); detener = true; candado.unlock()
        _ = parado.wait(timeout: .now() + 4)
    }

    private var debeParar: Bool { candado.lock(); defer { candado.unlock() }; return detener }

    private func correr() {
        defer { parado.signal() }
        guard var tunel = try? dispositivo.abrirTunel("OrbitalJITLatido"),
              let adapter = tunel.adapter, let handshake = tunel.handshake else { return }
        defer { tunel.cerrar() }
        var cliente: OpaquePointer?
        if let ffi = heartbeat_connect_rsd(adapter, handshake, &cliente) { idevice_error_free(ffi); return }
        guard let cliente else { return }
        defer { heartbeat_client_free(cliente) }
        var intervalo: UInt64 = 2
        while !debeParar {
            var sugerido: UInt64 = 0
            if let ffi = heartbeat_get_marco(cliente, intervalo, &sugerido) {
                let msg = ffi.pointee.message.map { String(cString: $0) } ?? ""
                idevice_error_free(ffi)
                if msg.contains("SleepyTime") { return }
                intervalo = 2
                continue
            }
            intervalo = min(max(sugerido, 1), 3)
            if let ffi = heartbeat_send_polo(cliente) { idevice_error_free(ffi); intervalo = 2 }
        }
    }
}

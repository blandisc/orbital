import Darwin
import Foundation
import idevice

/// Habla con el propio iPhone por la VPN local de StikDebug: túnel, servidor remoto, depurador y latido. Tomado de
/// StikDebug (`JITEnableContext`, commit 63713ea), con el archivo de emparejamiento en memoria (nunca a disco) y lanzando
/// con `kill_existing`: tras soltarse, una app ya no puede reservar memoria de modo rápido, así que cada juego va en
/// proceso nuevo.
final class Dispositivo {
    struct Fallo: Error, CustomStringConvertible {
        let clave: String   // la palabra que entiende Orbital: «sin-vpn», «emparejamiento», «no-abre», «fallo»
        let detalle: String
        var description: String { "\(clave): \(detalle)" }
    }

    private let emparejamiento: Data
    private let puerto: UInt16

    init(emparejamiento: Data) {
        self.emparejamiento = emparejamiento
        puerto = PuertoRemoto.buscar()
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

    // MARK: - Lanzar y depurar

    /// Abre `bundleID` en pausa (cerrando la que hubiera), la trae al frente y le pasa el depurador a `guion` mientras
    /// el latido mantiene viva la conexión. Al volver `guion`, interrumpe y suelta lo que quede.
    func depurar(bundleID: String, entorno: [String: String], paso: (String) -> Void,
                 guion: (_ pid: UInt64, _ depurador: OpaquePointer) -> Void) throws {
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

        var depurador: OpaquePointer?
        if let ffi = debug_proxy_connect_rsd(adapter, handshake, &depurador) {
            throw Self.error(ffi, "No se conectó el depurador (¿imagen de desarrollador sin montar?)")
        }
        guard let depurador else { throw Fallo(clave: "fallo", detalle: "depurador vacío") }
        defer { debug_proxy_free(depurador) }

        let pid = try lanzar(bundleID, entorno: entorno, suspendida: true, cerrarOtra: true, remoto: remoto)
        paso("abierta")

        debug_proxy_send_ack(depurador)
        debug_proxy_send_ack(depurador)
        _ = try? comando("QStartNoAckMode", depurador)
        debug_proxy_set_ack_mode(depurador, 0)

        let latido = Latido(dispositivo: self)
        latido.empezar()
        defer { latido.parar() }

        // Al frente y en marcha, como `resume_app` de StikDebug justo antes de su guion: relanzar sin pausa sobre la misma
        // app la trae sin cerrarla. El guion se le pega enseguida (`vAttach`).
        _ = try? lanzar(bundleID, entorno: [:], suspendida: false, cerrarOtra: false, remoto: remoto)
        paso("preparando")
        guion(pid, depurador)

        var corte: UInt8 = 0x03
        if let ffi = debug_proxy_send_raw(depurador, &corte, 1) { idevice_error_free(ffi) }
        usleep(500)
        _ = try? comando("D", depurador)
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

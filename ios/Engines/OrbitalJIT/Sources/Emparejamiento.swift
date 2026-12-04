import Darwin
import dnssd
import Foundation
import idevice

/// SD-A (4 dic 2026): emparejar sin Mac ni StikDebug (iOS 27), probado en el iPhone de Fer. La app se anuncia en la red local
/// como una computadora (`_remotepairing-pairable-host._tcp`); Fer la toca en Ajustes › Privacidad y seguridad › Modo
/// desarrollador y escribe el PIN de 6 cifras. Usa `pairable_host_prepare` y `pairable_host_accept_fd` de idevice (MIT) con un
/// socket y un Bonjour propios (dns_sd: solo pide permiso de red local). El archivo que sale es una credencial: va en memoria
/// hasta `terminado`, nunca a disco ni a bitácoras. Quien mantiene viva la app mientras Fer está en Ajustes es Orbital.
enum Emparejamiento {
    /// Los 5 minutos que se espera a que el iPhone se conecte.
    static let espera: TimeInterval = 300

    private static let candado = NSLock()
    nonisolated(unsafe) private static var ocupado = false
    nonisolated(unsafe) private static var cancelado = false
    nonisolated(unsafe) private static var conexionActual: Int32 = -1

    static func empezar(nombre: String, pin: @escaping (String) -> Void, terminado: @escaping (Data?, String?) -> Void) {
        candado.lock()
        if ocupado { candado.unlock(); terminado(nil, "fallo: ya hay un emparejamiento en curso"); return }
        ocupado = true; cancelado = false; conexionActual = -1
        candado.unlock()
        let hilo = Thread {
            let (datos, problema) = correr(nombre: nombre, pin: pin)
            candado.lock(); ocupado = false; conexionActual = -1; candado.unlock()
            terminado(problema == nil ? datos : nil, problema)
        }
        hilo.name = "mx.iracheta.orbital.emparejamiento"
        hilo.start()
    }

    static func cancelar() {
        candado.lock()
        cancelado = true
        if conexionActual >= 0 { shutdown(conexionActual, SHUT_RDWR) }   // despierta el accept_fd que espera el PIN
        candado.unlock()
    }

    private static var seCancelo: Bool { candado.lock(); defer { candado.unlock() }; return cancelado }

    private static func correr(nombre: String, pin: @escaping (String) -> Void) -> (Data?, String?) {
        var manija: OpaquePointer?
        var servicio: UnsafeMutablePointer<CChar>?
        var txt: UnsafeMutablePointer<UInt8>?
        var txtLargo: UInt = 0
        if let e = pairable_host_prepare(nombre, nil, false, &manija, &servicio, &txt, &txtLargo, nil) {
            return (nil, "fallo: preparar: \(mensaje(e))")
        }
        guard let manija, let servicio, let txt else { return (nil, "fallo: preparar sin datos") }
        defer { pairable_host_free(manija); idevice_string_free(servicio); idevice_data_free(txt, txtLargo) }

        // El socket que escucha, en un puerto libre.
        let escucha = socket(AF_INET, SOCK_STREAM, 0)
        guard escucha >= 0 else { return (nil, "red") }
        defer { close(escucha) }
        var si: Int32 = 1
        setsockopt(escucha, SOL_SOCKET, SO_REUSEADDR, &si, socklen_t(MemoryLayout<Int32>.size))
        var dir = sockaddr_in()
        dir.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        dir.sin_family = sa_family_t(AF_INET)
        dir.sin_addr.s_addr = INADDR_ANY.bigEndian
        dir.sin_port = 0
        var largo = socklen_t(MemoryLayout<sockaddr_in>.size)
        let atado = withUnsafeMutablePointer(to: &dir) { p in
            p.withMemoryRebound(to: sockaddr.self, capacity: 1) { bind(escucha, $0, largo) == 0 && getsockname(escucha, $0, &largo) == 0 }
        }
        guard atado, listen(escucha, 1) == 0 else { return (nil, "red") }
        let puerto = UInt16(bigEndian: dir.sin_port)

        // Bonjour con el TXT que dio la librería (un plist → registros TXT).
        guard let registros = registrosTXT(Data(bytes: txt, count: Int(txtLargo))) else { return (nil, "fallo: TXT ilegible") }
        var ref: DNSServiceRef?
        let r = registros.withUnsafeBytes { raw in
            DNSServiceRegister(&ref, 0, 0, servicio, "_remotepairing-pairable-host._tcp", nil, nil, puerto.bigEndian,
                               UInt16(registros.count), raw.baseAddress, nil, nil)
        }
        guard r == kDNSServiceErr_NoError, let ref else { return (nil, "red") }
        DNSServiceSetDispatchQueue(ref, DispatchQueue(label: "mx.iracheta.orbital.emparejamiento.bonjour"))
        defer { DNSServiceRefDeallocate(ref) }

        // Esperar la conexión, en tramos de 1 s para poder cancelar.
        let limite = Date().addingTimeInterval(espera)
        var conexion: Int32 = -1
        while conexion < 0 {
            if seCancelo { return (nil, "cancelado") }
            if Date() >= limite { return (nil, "tiempo") }
            var lista = pollfd(fd: escucha, events: Int16(POLLIN), revents: 0)
            if poll(&lista, 1, 1000) > 0 {
                conexion = accept(escucha, nil, nil)
                if conexion < 0 && errno != EINTR && errno != EAGAIN { return (nil, "fallo: accept \(errno)") }
            }
        }
        defer { close(conexion) }
        candado.lock(); conexionActual = conexion; let yaCancelado = cancelado; candado.unlock()
        if yaCancelado { return (nil, "cancelado") }

        var archivo: OpaquePointer?
        let aviso: PairableHostPinCb = { texto, contexto in
            guard let texto, let contexto else { return }
            let entrega = Unmanaged<PinEntrega>.fromOpaque(contexto).takeUnretainedValue()
            entrega.pin(String(cString: texto))
        }
        let entrega = PinEntrega(pin)
        let falla = pairable_host_accept_fd(manija, conexion, aviso, Unmanaged.passUnretained(entrega).toOpaque(), nil, &archivo)
        if let falla {
            let texto = mensaje(falla)
            return (nil, seCancelo ? "cancelado" : "fallo: emparejar: \(texto)")
        }
        guard let archivo else { return (nil, "fallo: sin archivo") }
        defer { rp_pairing_file_free(archivo) }
        var bytes: UnsafeMutablePointer<UInt8>?
        var cuantos: UInt = 0
        if let e = rp_pairing_file_to_bytes(archivo, &bytes, &cuantos) { return (nil, "fallo: leer el archivo: \(mensaje(e))") }
        guard let bytes else { return (nil, "fallo: archivo vacío") }
        defer { idevice_data_free(bytes, cuantos) }
        return (Data(bytes: bytes, count: Int(cuantos)), nil)
    }

    private final class PinEntrega {
        let pin: (String) -> Void
        init(_ pin: @escaping (String) -> Void) { self.pin = pin }
    }

    private static func mensaje(_ e: UnsafeMutablePointer<IdeviceFfiError>) -> String {
        defer { idevice_error_free(e) }
        return e.pointee.message.map { String(cString: $0) } ?? "código \(e.pointee.code)"
    }

    /// El TXT viene como diccionario plist; Bonjour lo quiere como «clave=valor» con su largo delante.
    static func registrosTXT(_ plist: Data) -> Data? {
        guard let dic = try? PropertyListSerialization.propertyList(from: plist, format: nil) as? [String: Any] else { return nil }
        var salida = Data()
        for (clave, valor) in dic.sorted(by: { $0.key < $1.key }) {
            var par = Data((clave + "=").utf8)
            if let d = valor as? Data { par.append(d) } else { par.append(Data("\(valor)".utf8)) }
            guard par.count < 256 else { continue }
            salida.append(UInt8(par.count)); salida.append(par)
        }
        return salida
    }
}

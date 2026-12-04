import BackgroundTasks
import Darwin
import dnssd
import Foundation
import idevice
import UserNotifications

/// SD-A, la prueba (4 dic 2026): emparejar sin Mac ni StikDebug (iOS 27). La app se anuncia en la red local como una
/// computadora (`_remotepairing-pairable-host._tcp`); Fer la toca en Ajustes › Privacidad y seguridad › Modo desarrollador y
/// escribe el PIN de 6 cifras que la app avisa con una notificación. El archivo que sale se guarda en el llavero compartido
/// en su propia cuenta (`modo-rapido.emparejamiento-pin`), sin tocar el de StikDebug. Usa `pairable_host_prepare` y
/// `pairable_host_accept_fd` de idevice (MIT) con un Bonjour propio (dns_sd: solo pide permiso de red local).
enum Emparejar {
    static let cuenta = "modo-rapido.emparejamiento-pin"
    static let tarea = (Bundle.main.bundleIdentifier ?? "") + ".pairing.pin"
    nonisolated(unsafe) static var avisar: (String) -> Void = { _ in }

    /// Corre en un hilo propio hasta que el iPhone se empareja, falla o pasan 5 minutos.
    static func correr(_ nota: @escaping (String) -> Void) {
        avisar = nota
        hecho = false
        var bien = false
        defer { terminar(bien) }
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
        mantenerViva()

        var manija: OpaquePointer?
        var servicio: UnsafeMutablePointer<CChar>?
        var txt: UnsafeMutablePointer<UInt8>?
        var txtLargo: UInt = 0
        if let e = pairable_host_prepare("Orbital", nil, false, &manija, &servicio, &txt, &txtLargo, nil) {
            nota("FALLA al preparar: \(mensaje(e))"); return
        }
        guard let manija, let servicio, let txt else { nota("FALLA: preparar sin datos"); return }
        defer { pairable_host_free(manija); idevice_string_free(servicio); idevice_data_free(txt, txtLargo) }

        // El socket que escucha, en un puerto libre.
        let escucha = socket(AF_INET, SOCK_STREAM, 0)
        guard escucha >= 0 else { nota("FALLA: sin socket"); return }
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
        guard atado, listen(escucha, 1) == 0 else { nota("FALLA: no pude escuchar"); return }
        let puerto = UInt16(bigEndian: dir.sin_port)

        // Bonjour con el TXT que dio la librería (un plist XML de texto → registros TXT).
        let datosTXT = Data(bytes: txt, count: Int(txtLargo))
        guard let registros = registrosTXT(datosTXT) else { nota("FALLA: TXT ilegible"); return }
        var ref: DNSServiceRef?
        let r = registros.withUnsafeBytes { raw in
            DNSServiceRegister(&ref, 0, 0, servicio, "_remotepairing-pairable-host._tcp", nil, nil, puerto.bigEndian,
                               UInt16(registros.count), raw.baseAddress, nil, nil)
        }
        guard r == kDNSServiceErr_NoError, let ref else { nota("FALLA: Bonjour \(r)"); return }
        DNSServiceSetDispatchQueue(ref, DispatchQueue(label: "mx.iracheta.orbital.pin.bonjour"))
        defer { DNSServiceRefDeallocate(ref) }
        nota("anunciada como «Orbital» en el puerto \(puerto). Ve a Ajustes › Privacidad y seguridad › Modo desarrollador y toca «Orbital».")
        notificar("Toca «Orbital» en Ajustes › Privacidad y seguridad › Modo desarrollador.")

        // Esperar la conexión (5 minutos).
        var lista = pollfd(fd: escucha, events: Int16(POLLIN), revents: 0)
        guard poll(&lista, 1, 300_000) > 0 else { nota("FALLA: 5 minutos sin que el iPhone se conecte"); return }
        let conexion = accept(escucha, nil, nil)
        guard conexion >= 0 else { nota("FALLA: accept"); return }
        defer { close(conexion) }
        nota("el iPhone se conectó; esperando el PIN…")

        var archivo: OpaquePointer?
        let pin: PairableHostPinCb = { pin, _ in
            let texto = pin.map { String(cString: $0) } ?? "?"
            Emparejar.avisar("PIN: \(texto)")
            Emparejar.mostrarPIN(texto)
            Emparejar.notificar("PIN para emparejar: \(texto)")
        }
        if let e = pairable_host_accept_fd(manija, conexion, pin, nil, nil, &archivo) {
            nota("FALLA al emparejar: \(mensaje(e))"); return
        }
        guard let archivo else { nota("FALLA: sin archivo"); return }
        defer { rp_pairing_file_free(archivo) }
        var bytes: UnsafeMutablePointer<UInt8>?
        var cuantos: UInt = 0
        if let e = rp_pairing_file_to_bytes(archivo, &bytes, &cuantos) { nota("FALLA al leer el archivo: \(mensaje(e))"); return }
        guard let bytes else { nota("FALLA: archivo vacío"); return }
        let datos = Data(bytes: bytes, count: Int(cuantos))
        idevice_data_free(bytes, cuantos)
        bien = guardar(datos)
        nota(bien ? "SALIÓ BIEN: emparejada sin Mac (\(datos.count) bytes en el llavero)" : "FALLA: no se guardó en el llavero")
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

    static func notificar(_ texto: String) {
        let c = UNMutableNotificationContent()
        c.title = "Prueba JIT"; c.body = texto; c.sound = .default
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: UUID().uuidString, content: c, trigger: nil))
    }

    /// Mientras Fer va a Ajustes la app queda atrás: una tarea continua la mantiene viva (si iOS no la da, quedan ~30 s).
    nonisolated(unsafe) private static var registrada = false
    static func mantenerViva() {
        if !registrada { registrada = true; registrar() }
        let pedido = BGContinuedProcessingTaskRequest(identifier: tarea, title: "Emparejando Orbital", subtitle: "Esperando el PIN")
        pedido.strategy = .fail
        do { try BGTaskScheduler.shared.submit(pedido) } catch { avisar("(sin tarea continua: \(error.localizedDescription))") }
    }

    /// La tarea continua viva: iOS la cancela si no avisa avance, así que cada segundo suma uno (de 300, los 5 minutos) y
    /// el PIN se pone en su título, en la burbuja de arriba.
    nonisolated(unsafe) private static var actual: BGContinuedProcessingTask?
    nonisolated(unsafe) private static var hecho = false

    private static func registrar() {
        BGTaskScheduler.shared.register(forTaskWithIdentifier: tarea, using: nil) { t in
            guard let t = t as? BGContinuedProcessingTask else { t.setTaskCompleted(success: false); return }
            actual = t
            t.progress.totalUnitCount = 300
            t.progress.completedUnitCount = 0
            t.expirationHandler = { avisar("(iOS terminó la tarea continua)"); t.setTaskCompleted(success: false) }
            Thread.detachNewThread {
                while !hecho && t.progress.completedUnitCount < 299 {
                    Thread.sleep(forTimeInterval: 1)
                    t.progress.completedUnitCount += 1
                }
            }
        }
    }

    static func mostrarPIN(_ pin: String) {
        actual?.updateTitle("PIN \(pin)", subtitle: "Escríbelo en Modo desarrollador")
    }

    static func terminar(_ bien: Bool) {
        hecho = true
        if let t = actual {
            t.progress.completedUnitCount = t.progress.totalUnitCount
            t.setTaskCompleted(success: bien)
        }
        actual = nil
    }

    static func guardar(_ datos: Data) -> Bool {
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                kSecAttrService as String: "mx.iracheta.orbital.partidas",
                                kSecAttrAccount as String: cuenta,
                                kSecAttrAccessGroup as String: "B7KRCF776Z.mx.iracheta.orbital.partidas"]
        if SecItemUpdate(q as CFDictionary, [kSecValueData as String: datos] as CFDictionary) == errSecSuccess { return true }
        var nuevo = q
        nuevo[kSecValueData as String] = datos
        nuevo[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        return SecItemAdd(nuevo as CFDictionary, nil) == errSecSuccess
    }
}

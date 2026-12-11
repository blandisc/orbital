import Foundation
import Network
import Observation
import os
import OrbitalCore
import UIKit
import SwiftUI

/// Espacio libre para lo que importa (descargas), según iOS.
enum DiskSpace {
    /// Nunca espera al disco en la pantalla: da lo último que se supo y, si ya es viejo (más de `fresh` segundos), lo vuelve a
    /// preguntar por detrás. Preguntar cuesta 10–125 ms en la Mac (CacheDelete recorre los volúmenes); Descargas lo pedía en
    /// cada repintada (17 nov 2026) y la ficha de una serie, al pintar su menú de descargas (22 nov 2026: 125 ms al abrirla).
    static func freeBytes() -> Int64 {
        let last = cache.withLock { $0 }
        guard let last else { return measure() }   // la primera vez (casi siempre ya la midió `warm()` al abrir la app)
        if Date().timeIntervalSince(last.at) >= fresh { warm() }
        return last.bytes
    }

    /// Lo mide por detrás (al abrir la app y cuando lo que se sabe ya es viejo).
    static func warm() {
        guard refreshing.withLock({ busy in defer { busy = true }; return !busy }) else { return }
        Task.detached(priority: .utility) { _ = measure(); refreshing.withLock { $0 = false } }
    }

    private static func measure() -> Int64 {
        let url = URL(fileURLWithPath: NSHomeDirectory())
        let values = try? url.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
        let bytes = values?.volumeAvailableCapacityForImportantUsage ?? 0
        cache.withLock { $0 = (Date(), bytes) }
        return bytes
    }
    private static let fresh: TimeInterval = 5
    private static let cache = OSAllocatedUnfairLock<(at: Date, bytes: Int64)?>(initialState: nil)
    private static let refreshing = OSAllocatedUnfairLock(initialState: false)

    /// La capacidad del iPhone (para la barra de espacio de Descargas): no cambia, se pregunta una vez.
    static func totalBytes() -> Int64 { total }   // la primera vez la pide Descargas; no vuelve a preguntar
    private static let total: Int64 = {
        let values = try? URL(fileURLWithPath: NSHomeDirectory()).resourceValues(forKeys: [.volumeTotalCapacityKey])
        return Int64(values?.volumeTotalCapacity ?? 0)
    }()
}

/// ¿Wi‑Fi o datos móviles? Para avisar antes de usar fuentes grandes y para «descargar solo con Wi‑Fi».
final class Connectivity: @unchecked Sendable {
    static let shared = Connectivity()
    private let monitor = NWPathMonitor()
    private let lock = NSLock()
    private var path: NWPath?
    private var cambio: (@Sendable () -> Void)?
    /// Se llama cuando cambia la red (wifi ↔ datos, modo de datos bajos).
    var onChange: (@Sendable () -> Void)? {
        get { lock.withLock { cambio } }
        set { lock.withLock { cambio = newValue } }
    }

    init() {
        monitor.pathUpdateHandler = { [weak self] path in
            guard let self else { return }
            let avisar = lock.withLock { () -> (@Sendable () -> Void)? in
                let antes = self.path; self.path = path
                return antes?.isExpensive != path.isExpensive || antes?.isConstrained != path.isConstrained ? cambio : nil
            }
            avisar?()
        }
        monitor.start(queue: DispatchQueue(label: "orbital.connectivity"))
    }

    var isCellular: Bool { lock.withLock { path?.usesInterfaceType(.cellular) == true && path?.usesInterfaceType(.wifi) != true } }
    var isOnline: Bool { lock.withLock { path?.status != .unsatisfied } }
    var isExpensive: Bool { lock.withLock { path?.isExpensive == true } }
    var isConstrained: Bool { lock.withLock { path?.isConstrained == true } }
}

/// ¿Hay internet? Para el aviso de «Sin conexión» (OF-B). Su propio `NWPathMonitor` en una cola aparte; publica en el hilo
/// principal solo cuando cambia. En la demostración, `-demo-offline` lo deja sin red.
@MainActor @Observable final class OnlineStatus {
    static let shared = OnlineStatus()
    private(set) var isOnline = true
    @ObservationIgnored private let monitor = NWPathMonitor()

    private init() {
        if Demo.isOn { isOnline = !Demo.offline; return }   // la demostración no mira la red
        monitor.pathUpdateHandler = { [weak self] path in
            let online = path.status != .unsatisfied
            Task { @MainActor in if self?.isOnline != online { self?.isOnline = online } }
        }
        monitor.start(queue: DispatchQueue(label: "orbital.online"))
    }
}

/// Este aparato para tu Orbital: su nombre (desde iOS 16, sin el permiso del nombre, iOS da solo «iPhone» o «iPad»), si
/// es iPhone o iPad y su id por instalación. La TV solo acepta `iphone` e `ipad` (`orbital/companion.py`): la Mac
/// («Diseñada para iPad») se presenta como iPad hasta que la TV conozca `mac` (Etapa 2 de `docs/producto/ipad-y-mac-2026-10.md`).
enum ThisDevice {
    /// Solo el iPhone habla con tu Orbital. La Mac es solo para ver (decisión de Fernando, 29 oct 2026; CX1-B, 3 nov: «La Mac no
    /// se conecta con la TV para nada») y el iPad también (18 nov, confirmada el 23 nov en PA5-A: «El iPad no se conecta a la
    /// TV»): sin control, voz, «Ver en la TV», invitación ni acompañante de juegos. Los dos reciben tu clave de Real-Debrid por
    /// iCloud (CX2-A). `MacNeverTalksToTheTVTests` cuida que esto no cambie.
    static let talksToOrbital = !ProcessInfo.onMac && !runsOnIPad
    /// ¿Es un iPad? Por el modelo del aparato y no por `UIDevice` (que es del hilo principal; esto se lee al armar `Services`).
    private static let runsOnIPad: Bool = {
        if let simulated = ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"] { return simulated.hasPrefix("iPad") }
        var info = utsname()
        uname(&info)
        let machine = withUnsafeBytes(of: &info.machine) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
        return machine.hasPrefix("iPad")
    }()
    /// La Mac («Diseñada para iPad»): sus pestañas van en el renglón del logo y la letra es más grande (MAC-A, 16 nov 2026).
    static let isMac = ProcessInfo.onMac || macLookForDemo
    /// Un iPhone (ni iPad ni Mac).
    static var isPhone: Bool { !isMac && !runsOnIPad }
    /// Un iPad (ni la Mac ni un iPhone, aunque sea ancho como el Duo abierto).
    static var isPad: Bool { !isMac && runsOnIPad }
    /// La ficha ancha con pestañas bajo el arte: solo el iPad. En el iPhone (también el Duo abierto) y en la Mac, una sola
    /// página en filas (Fernando, 4 dic 2026: «como estaba antes»).
    static var titleTabs: Bool { isPad }
    /// Adornos que se mueven solos (el cielo, el muro de Explorar, los canales que se deslizan): en la Mac, quietos. Su pantalla
    /// va a 165 Hz y a todo lo ancho: el compositor de la Mac (WindowServer) se iba a 60–95 % con Orbital en reposo y ni la
    /// ventana se dejaba mover (Fernando, 22 nov 2026: «está inusable»). En la Mac se mueve lo que tocas, nada más.
    /// `DesignRulesTests` cuida que todo adorno en movimiento pregunte por esto.
    /// Con «Modo de bajo consumo» también se quedan quietos (rapidez y batería, 9 dic 2026): se sigue el aviso del sistema y
    /// la vista que lo lee se vuelve a pintar al prenderlo o apagarlo.
    @MainActor static var ambientMotion: Bool { !ProcessInfo.onMac && !LowPower.shared.isOn }
    /// `-demo-mac-look` (solo Debug): el acomodo de la Mac (pestañas en cápsula, ficha en filas, Buscar grande, ▶ ＋) en el
    /// simulador del iPad, para recorrer los flujos de la Mac con XCUITest cuando nadie está frente a la Mac (allí la app de
    /// iPad se queda dormida si no se ve). Solo cambia `isMac`; la letra y los tamaños siguen siendo los del iPad.
    #if DEBUG
    private static let macLookForDemo = Demo.has("-demo-mac-look")
    #else
    private static let macLookForDemo = false
    #endif
    /// Qué trae esta app aquí (D1-B): la versión de la compilación (`ORBITAL_EDITION` → Info.plist › `OrbitalEdition`, leída una
    /// vez; sin ella, Ultra) y si este aparato habla con la TV. Lo que no recibe `Services` (Siri, el menú, la actividad en
    /// vivo) pregunta aquí; lo demás, a `services.capabilities`, que se arma con esto mismo.
    static let capabilities = Capabilities(edition: .bundled(), talksToOrbital: talksToOrbital)
    /// «iphone», «ipad» o «mac»: quién puso la copia compartida de tu clave, y quién quita a quién (CX5).
    @MainActor static var platform: String {
        ProcessInfo.onMac ? "mac" : UIDevice.current.userInterfaceIdiom == .pad ? "ipad" : "iphone"
    }
    /// El símbolo de este aparato («Para ver sin internet», RX1-A).
    @MainActor static var symbol: String { ["mac": "laptopcomputer", "ipad": "ipad"][platform] ?? "iphone" }
    /// Brillo y volumen con el dedo sobre el video (iPhone, iPad). En la Mac no aplican.
    static let hasTouchScreenControls = !ProcessInfo.onMac
    /// Las descargas en la pantalla bloqueada y la Dynamic Island. En la Mac no existen.
    static let supportsLiveActivities = !ProcessInfo.onMac

    /// El nombre de este aparato en lo que se anota (quién pidió algo a Real-Debrid, R12): «iPhone», «iPad» o «Mac».
    @MainActor static var name: String { ProcessInfo.onMac ? "Mac" : UIDevice.current.name }

    @MainActor static var forOrbital: OrbitalRemote.Device {
        let device = UIDevice.current
        return OrbitalRemote.Device(name: device.name, kind: device.userInterfaceIdiom == .pad ? "ipad" : "iphone",
                                    id: device.identifierForVendor?.uuidString ?? "")
    }
}

/// IOS-12 · las frases con «este iPhone» que también ve la Mac (Real-Debrid: quitar tu clave, dónde se guarda, la copia de
/// tus aparatos Apple). Una app de iPad en la Mac («Diseñada para iPad») se presenta como iPad, así que la variante del
/// catálogo le diría «iPad»; aquí la palabra se elige en el código con `ThisDevice.platform`. `DeviceWordsOnMacTests` lo cuida.
enum DeviceWords {
    @MainActor static func text(_ key: LocalizedStringKey, mac: LocalizedStringKey) -> Text {
        ThisDevice.platform == "mac" ? Text(mac) : Text(key)
    }
}

/// «Modo de bajo consumo», observable: los adornos que se mueven solos (cielo, muro, canales, órbita) se detienen con él.
@MainActor
@Observable
final class LowPower {
    static let shared = LowPower()
    private(set) var isOn = ProcessInfo.processInfo.isLowPowerModeEnabled
    @ObservationIgnored private var observer: NSObjectProtocol?

    private init() {
        observer = NotificationCenter.default.addObserver(forName: .NSProcessInfoPowerStateDidChange, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { LowPower.shared.isOn = ProcessInfo.processInfo.isLowPowerModeEnabled }
        }
    }
}

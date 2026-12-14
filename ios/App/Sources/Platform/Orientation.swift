import UIKit
import OrbitalCore

/// El giro de la interfaz. En el iPhone la app es vertical y el reproductor gira (lo pide él con `requestGeometryUpdate`). En
/// el iPad y en la Mac la ventana puede tener cualquier forma (Split View, Stage Manager, una ventana de Mac): el sistema
/// decide y aquí no se fuerza nada. Lo usan `AppDelegate` y el reproductor (`PlayerScreen+CicloDeVida.swift`).
@MainActor
enum Orientation {
    /// ¿La app manda en el giro? Solo en un iPhone de tamaño de iPhone (en la Mac «Diseñada para iPad» el idioma es `.pad`).
    /// En una pantalla grande de iPhone (la de adentro del iPhone Duo, `WindowMetrics.isLarge`) gira libre, como el iPad; al
    /// cerrarlo y pasar a la de afuera vuelve a mandar la app (la raíz avisa del cambio con `refreshSupported`).
    static var isControlled: Bool { isPhone && !WindowMetrics.large }
    private static let isPhone = UIDevice.current.userInterfaceIdiom == .phone

    /// Lo que se permite ahora (en el iPhone: vertical fuera del reproductor). En iPad y Mac, todas; en la pantalla grande de un
    /// iPhone (el Duo abierto), todas menos de cabeza, como pide el Info.plist del iPhone.
    static var mask: UIInterfaceOrientationMask = .portrait
    static var supported: UIInterfaceOrientationMask { isControlled ? mask : isPhone ? .allButUpsideDown : .all }

    /// La orientación del teléfono al abrir el reproductor (con el candado de rotación, la última que iOS conoce).
    static var opening: UIInterfaceOrientationMask {
        UIDevice.current.beginGeneratingDeviceOrientationNotifications()
        switch UIDevice.current.orientation {
        case .portrait: return .portrait
        case .landscapeLeft: return .landscapeRight      // el teléfono a la izquierda deja la interfaz a la derecha
        case .landscapeRight: return .landscapeLeft
        default: return .landscape
        }
    }

    static func beginDeviceNotifications() { UIDevice.current.beginGeneratingDeviceOrientationNotifications() }
    static func endDeviceNotifications() { UIDevice.current.endGeneratingDeviceOrientationNotifications() }
    static let deviceDidRotate = UIDevice.orientationDidChangeNotification
    /// Cómo tienes el teléfono, ya como la orientación de la interfaz que le toca (el teléfono a la izquierda deja la
    /// interfaz a la derecha); nil boca arriba, boca abajo o sin saber.
    static var deviceInterface: UIInterfaceOrientation? {
        switch UIDevice.current.orientation {
        case .landscapeLeft: .landscapeRight
        case .landscapeRight: .landscapeLeft
        case .portrait: .portrait
        default: nil
        }
    }

    /// Sigue al teléfono (solo llega si el candado de rotación del sistema está quitado). Una sola petición, a la
    /// orientación exacta: la preferencia de `requestGeometryUpdate` se queda pegada, así que no basta el giro solo de UIKit.
    static func followDevice() {
        guard isControlled else { return }
        let target: UIInterfaceOrientationMask
        switch UIDevice.current.orientation {
        case .portrait: target = .portrait
        case .landscapeLeft: target = .landscapeRight    // el teléfono a la izquierda deja la interfaz a la derecha
        case .landscapeRight: target = .landscapeLeft
        default: return                                  // boca arriba, boca abajo o de cabeza: se queda como está
        }
        mask = .allButUpsideDown
        guard let scene = refreshSupported() else { return }
        generation += 1                                  // cancela los reintentos de la apertura
        scene.requestGeometryUpdate(.iOS(interfaceOrientations: target)) { @Sendable _ in }   // iOS lo llama fuera del hilo principal
    }

    /// Cada petición nueva invalida los reintentos pendientes de la anterior (no vuelven a forzar el horizontal).
    static var generation = 0

    /// Desde iOS 16 hay que avisar a la vista raíz de que cambiaron las orientaciones permitidas antes de pedir el giro;
    /// si no, la petición se ignora y el video se queda en vertical.
    static func rotate(allowed: UIInterfaceOrientationMask, to target: UIInterfaceOrientationMask) {
        mask = allowed
        guard isControlled else { release(); return }
        guard let scene = refreshSupported() else { return }
        generation += 1
        requestGeometry(scene, target, attemptsLeft: 10, generation: generation)
    }

    /// Donde la app no manda (el Duo abierto, el iPad): suelta la última orientación que se pidió, que se queda pegada. Sin
    /// esto, al cerrar el reproductor (pide vertical) o al abrir el Duo, Inicio seguía en vertical con la pantalla acostada y
    /// ya no giraba (Fernando, 6 dic 2026).
    static func release() {
        guard isPhone, !isControlled, let scene = refreshSupported() else { return }
        generation += 1
        scene.requestGeometryUpdate(.iOS(interfaceOrientations: .allButUpsideDown)) { @Sendable _ in }   // iOS lo llama fuera del hilo principal
    }

    /// Permite girar otra vez (al quitar el bloqueo del reproductor).
    static func allowAll() {
        mask = .allButUpsideDown
        if isControlled { refreshSupported() }
    }

    /// Avisa a la raíz y a todo lo que presenta encima (el reproductor es una pantalla completa presentada) de que
    /// cambiaron las orientaciones permitidas.
    @discardableResult
    static func refreshSupported() -> UIWindowScene? {
        guard let scene = AppWindows.scene else { return nil }
        for window in scene.windows {
            var controller = window.rootViewController
            while let current = controller { current.setNeedsUpdateOfSupportedInterfaceOrientations(); controller = current.presentedViewController }
        }
        return scene
    }

    /// «Bloquear» también congela el giro: solo se permite la orientación de este momento hasta desbloquear.
    static func freeze() {
        guard isControlled, let scene = AppWindows.scene else { return }
        mask = switch scene.effectiveGeometry.interfaceOrientation {
        case .landscapeLeft: .landscapeLeft
        case .landscapeRight: .landscapeRight
        default: .portrait
        }
        refreshSupported()
    }

    /// Mientras la pantalla completa se está presentando, iOS rechaza el giro («Supported: portrait»): se reintenta
    /// en cuanto termina la animación (unas décimas). Cada intento va en otra vuelta, cuando iOS ya leyó las orientaciones nuevas.
    static func requestGeometry(_ scene: UIWindowScene, _ target: UIInterfaceOrientationMask, attemptsLeft: Int, generation: Int) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
            guard generation == Self.generation else { return }
            // iOS 27 avisa del error fuera del hilo principal: el aviso no puede ser del hilo principal (si no, la app se cerraba
            // al salir del reproductor; Fernando, 4 dic 2026). Vuelve a él para reintentar.
            scene.requestGeometryUpdate(.iOS(interfaceOrientations: target)) { @Sendable _ in
                guard attemptsLeft > 1 else { return }
                DispatchQueue.main.async { MainActor.assumeIsolated {
                    guard let scene = AppWindows.scene else { return }
                    requestGeometry(scene, target, attemptsLeft: attemptsLeft - 1, generation: generation) } }
            }
        }
    }
}

/// Las ventanas de la app: la única puerta a `connectedScenes` (AR4, 1 dic 2026). Con varias ventanas (iPad, Mac) manda la
/// que está al frente, no la primera que se abrió.
@MainActor
enum AppWindows {
    /// Todas las escenas de ventana, la que está al frente primero.
    static var scenes: [UIWindowScene] {
        UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            .sorted { ($0.activationState == .foregroundActive ? 0 : 1) < ($1.activationState == .foregroundActive ? 0 : 1) }
    }
    static var scene: UIWindowScene? { scenes.first }
    /// La ventana principal (la que recibe el teclado): para lo que mide o captura la ventana entera (`Perf`).
    static var keyWindow: UIWindow? { scenes.lazy.compactMap(\.keyWindow).first ?? all.first }
    static var all: [UIWindow] { scenes.flatMap(\.windows) }

    /// Pone en la escena el tamaño mínimo de ventana (`WindowMetrics.minimum`): en la Mac y en el iPad. En el iPhone no hace
    /// nada (la ventana es la pantalla).
    static func applyMinimumSize() {
        scene?.sizeRestrictions?.minimumSize = WindowMetrics.minimum
        openWideOnce()
    }

    /// En la app de Mac de verdad la ventana nacía de 1024 × 768 (lo que el sistema le da a una app de iPad): la primera vez
    /// abre de `DS.Mac.firstWindow` (o lo que quepa). Se fija un instante a ese tamaño y se suelta (`requestGeometryUpdate`
    /// tan temprano no hace caso); después la Mac recuerda el tamaño que le dejes.
    private static func openWideOnce() {
        let key = "mac.window.sized"
        guard ProcessInfo.macNative, !UserDefaults.standard.bool(forKey: key), let screen = scene?.screen.bounds.size else { return }
        UserDefaults.standard.set(true, forKey: key)
        let size = CGSize(width: min(DS.Mac.firstWindow.width, (screen.width * 0.9).rounded()),
                          height: min(DS.Mac.firstWindow.height, (screen.height * 0.9).rounded()))
        Task { @MainActor in
            _ = await Task.nap(for: .milliseconds(300))
            guard let limits = scene?.sizeRestrictions else { return }
            limits.maximumSize = size
            limits.minimumSize = size
            _ = await Task.nap(for: .milliseconds(500))
            limits.minimumSize = WindowMetrics.minimum
            limits.maximumSize = CGSize(width: CGFloat.greatestFiniteMagnitude, height: .greatestFiniteMagnitude)
        }
    }

    /// Los márgenes seguros de la ventana principal (el video en horizontal ignora el área segura y no los trae su `GeometryReader`).
    static var safeArea: UIEdgeInsets {
        keyWindow?.safeAreaInsets ?? .zero
    }
}

/// El brillo de la pantalla para el gesto del reproductor. Solo donde la app puede cambiarlo (iPhone y iPad; en la Mac no).
@MainActor
enum ScreenBrightness {
    static let isAdjustable = ThisDevice.hasTouchScreenControls
    /// La pantalla de la ventana de la app (`UIScreen.main` quedó en desuso en iOS 26).
    private static var screen: UIScreen? { AppWindows.scene?.screen }
    /// Lo que pusimos nosotros y cuándo. iOS anima el cambio de brillo y, mientras anima (o mientras el brillo automático
    /// lo corrige), `UIScreen.brightness` devuelve un valor de en medio: al apoyar el dedo otra vez, el gesto arrancaba de
    /// ese valor y el brillo brincaba o no bajaba (Fernando, 10 dic 2026: «cuando bajo el brillo de repente no lo baja bien»).
    @MainActor private static var lastSet: (value: Double, at: Date)?
    @MainActor static var value: Double {
        get {
            if let lastSet, Date().timeIntervalSince(lastSet.at) < DS.Gesture.brightnessTrustWindow { return lastSet.value }
            return Double(screen?.brightness ?? 1)
        }
        set {
            guard isAdjustable else { return }
            lastSet = (newValue, Date())
            screen?.brightness = CGFloat(newValue)
        }
    }
}

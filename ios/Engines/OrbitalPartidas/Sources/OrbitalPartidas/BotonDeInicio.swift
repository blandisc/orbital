import Foundation
#if canImport(UIKit)
import GameController
import SwiftUI
import UIKit

/// Con mando no hay botones en la pantalla: el botón de inicio del mando (el del logotipo) regresa a Orbital, y al conectarlo
/// (o al abrir el juego con él ya conectado) un aviso dice «Para volver a Orbital, pica ⌂» con el dibujo de ese botón (Fer,
/// 11 dic 2026: «un botón que sea como el regresar a Orbital y que salga una notificación que diga para regresar a Orbital
/// pica esto»). Lo mismo que hace Orbital en sus juegos de dentro (`GamePads.onHome`). Cada app de consola lo llama una vez
/// cuando el juego lo abrió Orbital; los juegos que abres desde la app misma no cambian.
@MainActor public enum BotonDeInicio {
    private static var vigilante: NSObjectProtocol?
    private static var ventana: UIWindow?

    public static func empezar() {
        BotonOrbital.poner()
        guard vigilante == nil else { return }
        vigilante = NotificationCenter.default.addObserver(forName: .GCControllerDidConnect, object: nil, queue: .main) { nota in
            MainActor.assumeIsolated { if let mando = nota.object as? GCController { tomar(mando) } }
        }
        // El mando que ya estaba conectado al abrir: se dice una vez.
        if let mando = GCController.controllers().first(where: { $0.extendedGamepad != nil && !$0.isSnapshot }) { tomar(mando) }
    }

    /// Quien vigila el botón de inicio de todos los mandos mientras el juego lo abrió Orbital.
    private static var vigia: VigiaDeInicio?

    /// El juego de Orbital terminó (o falló): se quita el botoncito, el botón de inicio vuelve a ser de iOS y el aviso se va.
    /// Cada app de consola lo llama al salir del juego (`.exited`/`.failed`); antes el botoncito se quedaba en su lista.
    public static func terminar() {
        BotonOrbital.quitar()
        vigia?.soltar(); vigia = nil
        if let v = vigilante { NotificationCenter.default.removeObserver(v); vigilante = nil }
        ventana?.isHidden = true; ventana = nil
    }

    /// Para las pruebas: si hay alguien mirando el botón.
    static var mirando: Bool { vigia != nil || vigilante != nil }

    /// Le pide a iOS el botón de inicio de ese mando (iOS lo usa para su propio menú de juegos) y avisa cómo volver. Al
    /// apretarlo se vuelve a Orbital con su pausa abierta (`PausaOrbital.abrirOrbital(pausa:)`).
    static func tomar(_ mando: GCController) {
        guard let inicio = mando.extendedGamepad?.buttonHome, !mando.isSnapshot else { return }
        if vigia == nil { vigia = VigiaDeInicio { PausaOrbital.abrirOrbital(pausa: true) } }
        avisar(nombre: mando.vendorName ?? "Mando", simbolo: inicio.sfSymbolsName ?? "house.circle")
    }

    static func avisar(nombre: String, simbolo: String) {
        guard let escena = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first else { return }
        ventana?.isHidden = true
        let v = PassthroughWindow(windowScene: escena)
        v.windowLevel = .alert + 1
        let host = UIHostingController(rootView: AvisoDeMando(nombre: nombre, simbolo: simbolo))
        host.view.backgroundColor = .clear
        v.rootViewController = host
        v.isHidden = false
        ventana = v
        UIAccessibility.post(notification: .announcement, argument: "\(nombre) conectado. Para volver a Orbital, pica el botón de inicio del mando")
        DispatchQueue.main.asyncAfter(deadline: .now() + 5) {
            guard ventana === v else { return }
            UIView.animate(withDuration: 0.25, animations: { v.alpha = 0 }) { _ in v.isHidden = true; if ventana === v { ventana = nil } }
        }
    }
}

/// El botón de inicio (el del logotipo) de cualquier mando conectado, mirado 12 veces por segundo (Fer, 13 dic 2026: «el
/// atajo del control a Orbital no funciona»). Antes se le ponía su `pressedChangedHandler`, pero cada botón guarda uno
/// solo y el emulador (DeltaCore, DukeX, iCube) pone los suyos al tomar el mando, a veces después: el nuestro se borraba y
/// el botón no hacía nada. Mirar si está apretado no depende de nadie, y de paso se le vuelve a pedir a iOS cada vez (si el
/// emulador lo regresó al sistema, iOS abría su propio menú de juegos). Lo usan las apps de consola (`BotonDeInicio`) y los
/// juegos de dentro de Orbital (`GamePads.onHome`).
@MainActor public final class VigiaDeInicio {
    public static let cadaCuanto: TimeInterval = 1.0 / 12
    private let alApretar: @MainActor () -> Void
    private var reloj: Timer?
    private var flancos = Flancos()
    /// El manejador que tenía cada botón antes del nuestro: el nuestro lo llama primero (no se lo quita a nadie) y al soltar
    /// se le regresa. Así un toque corto (menos de una vuelta) también cuenta mientras nadie nos lo cambie.
    private var previos: [ObjectIdentifier: (boton: GCControllerButtonInput, manejador: GCControllerButtonValueChangedHandler?)] = [:]

    public init(alApretar: @escaping @MainActor () -> Void) {
        self.alApretar = alApretar
        // En `.common`: también mientras arrastras una lista o un menú (en `.default` el reloj se detenía).
        let reloj = Timer(timeInterval: Self.cadaCuanto, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.mirar() }
        }
        RunLoop.main.add(reloj, forMode: .common)
        self.reloj = reloj
    }

    /// Lo que pasa en cada vuelta: solo el momento en que se aprieta cuenta (mantenerlo no repite).
    func mirar(_ mandos: [GCController] = GCController.controllers()) {
        var ahora: [ObjectIdentifier: Bool] = [:]
        for mando in mandos where !mando.isSnapshot {
            guard let inicio = mando.extendedGamepad?.buttonHome else { continue }
            if inicio.preferredSystemGestureState != .alwaysReceive { inicio.preferredSystemGestureState = .alwaysReceive }
            let id = ObjectIdentifier(mando)
            envolver(inicio, id: id)
            ahora[id] = inicio.isPressed
        }
        if flancos.vuelta(ahora) { alApretar() }
    }

    private func envolver(_ inicio: GCControllerButtonInput, id: ObjectIdentifier) {
        guard previos[id] == nil else { return }
        let previo = inicio.pressedChangedHandler
        previos[id] = (inicio, previo)
        inicio.pressedChangedHandler = { [weak self] boton, valor, apretado in
            previo?(boton, valor, apretado)
            DispatchQueue.main.async { MainActor.assumeIsolated { if self?.flancos.cambio(id, apretado) == true { self?.alApretar() } } }
        }
    }

    /// Deja de mirar y el botón vuelve a ser de iOS (y de quien lo tenía antes).
    public func soltar() {
        reloj?.invalidate(); reloj = nil
        for (_, previo) in previos { previo.boton.pressedChangedHandler = previo.manejador }
        previos = [:]
        for mando in GCController.controllers() where !mando.isSnapshot {
            mando.extendedGamepad?.buttonHome?.preferredSystemGestureState = .enabled
        }
    }
}

/// El botoncito casi invisible para volver a Orbital (Fer, 13 dic 2026: «dejar un botoncito siempre como que oculto a la
/// derecha o abajo, transparente. Que le piques y te lleva a Orbital y te saque el menú de pausa»). Con mando no hay
/// botones en la pantalla, y no todos los mandos traen botón de inicio: este siempre está, abajo a la derecha, donde con
/// mando no hay nada. Sin mando no sale: la piel ya trae su botón «Orbital». Lo pone `BotonDeInicio.empezar()`, que cada
/// app de consola llama cuando Orbital abrió el juego; dentro de Orbital es `GameInsideView` (abre su pausa).
@MainActor public enum BotonOrbital {
    /// Lo que se ve: apenas una marca. Lo que se toca: 44 pt, como cualquier botón.
    public static let lado: CGFloat = 44
    public static let visible: CGFloat = 0.28
    private static var ventana: BotonOrbitalVentana?
    private static var vigilantes: [NSObjectProtocol] = []
    private static var alTocar: @MainActor () -> Void = { PausaOrbital.abrirOrbital(pausa: true) }

    public static func poner(alTocar accion: @escaping @MainActor () -> Void = { PausaOrbital.abrirOrbital(pausa: true) }) {
        alTocar = accion
        if vigilantes.isEmpty {
            for nota in [Notification.Name.GCControllerDidConnect, .GCControllerDidDisconnect] {
                vigilantes.append(NotificationCenter.default.addObserver(forName: nota, object: nil, queue: .main) { _ in
                    MainActor.assumeIsolated { acomodar() }
                })
            }
        }
        acomodar()
    }

    public static func quitar() {
        vigilantes.forEach(NotificationCenter.default.removeObserver)
        vigilantes = []
        ventana?.isHidden = true
        ventana = nil
    }

    static var hayMando: Bool { GCController.controllers().contains { $0.extendedGamepad != nil && !$0.isSnapshot } }

    private static func acomodar() {
        guard hayMando else { ventana?.isHidden = true; return }
        if let ventana { ventana.isHidden = false; return }
        guard let escena = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first else { return }
        let v = BotonOrbitalVentana(windowScene: escena)
        v.windowLevel = .alert   // debajo del telón y del aviso del mando
        v.rootViewController = BotonOrbitalPantalla { alTocar() }
        v.isHidden = false
        ventana = v
    }
}

/// Solo el botón recibe toques; el resto de la pantalla es del juego.
private final class BotonOrbitalVentana: UIWindow {
    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        let vista = super.hitTest(point, with: event)
        return vista is UIButton ? vista : nil
    }
}

private final class BotonOrbitalPantalla: UIViewController {
    private let accion: () -> Void
    init(_ accion: @escaping () -> Void) { self.accion = accion; super.init(nibName: nil, bundle: nil) }
    required init?(coder: NSCoder) { nil }

    override func loadView() {
        view = UIView()
        view.backgroundColor = .clear
        var forma = UIButton.Configuration.plain()
        forma.image = UIImage(systemName: "smallcircle.filled.circle",
                              withConfiguration: UIImage.SymbolConfiguration(pointSize: 20, weight: .semibold))
        forma.baseForegroundColor = .white
        let boton = UIButton(configuration: forma, primaryAction: UIAction { [weak self] _ in self?.accion() })
        boton.alpha = BotonOrbital.visible
        boton.accessibilityLabel = Textos.volver
        boton.accessibilityIdentifier = "boton-orbital"
        boton.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(boton)
        NSLayoutConstraint.activate([
            boton.widthAnchor.constraint(equalToConstant: BotonOrbital.lado),
            boton.heightAnchor.constraint(equalToConstant: BotonOrbital.lado),
            boton.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -4),
            boton.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -4),
        ])
    }

    override var prefersStatusBarHidden: Bool { true }
    override var prefersHomeIndicatorAutoHidden: Bool { true }
}

/// Una ventana que no se queda con los toques: el juego sigue debajo.
private final class PassthroughWindow: UIWindow {
    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? { nil }
}

/// El aviso, como el de Orbital (`DSToastPill` oscuro): arriba al centro, el mando, su nombre y cómo volver.
struct AvisoDeMando: View {
    let nombre: String
    let simbolo: String

    var body: some View {
        VStack {
            HStack(spacing: 10) {
                Image(systemName: "gamecontroller.fill").font(.system(size: 18, weight: .semibold))
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(nombre) conectado").font(.system(size: 15, weight: .semibold))
                    Text("Para volver a Orbital, pica \(Image(systemName: simbolo))").font(.system(size: 13)).opacity(0.8)
                }
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 16).padding(.vertical, 10)
            .background(Capsule().fill(.black.opacity(0.78)))
            .overlay(Capsule().strokeBorder(.white.opacity(0.12)))
            .padding(.top, 12)
            Spacer()
        }
        .frame(maxWidth: .infinity)
        .accessibilityHidden(true)
    }
}
#endif

/// Cuándo se aprieta el botón de inicio, venga del sondeo o del manejador: una sola vez por apretón (mantenerlo no repite y
/// los dos caminos no cuentan doble).
struct Flancos {
    private(set) var apretados: Set<ObjectIdentifier> = []

    /// Una vuelta del sondeo con cómo está cada mando: true si alguno se acaba de apretar.
    mutating func vuelta(_ ahora: [ObjectIdentifier: Bool]) -> Bool {
        var nuevo = false
        for (id, apretado) in ahora where apretado && !apretados.contains(id) { nuevo = true }
        apretados = Set(ahora.filter(\.value).keys)
        return nuevo
    }

    /// El manejador del botón: true si es un apretón nuevo.
    mutating func cambio(_ id: ObjectIdentifier, _ apretado: Bool) -> Bool {
        guard apretado else { apretados.remove(id); return false }
        return apretados.insert(id).inserted
    }
}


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
        ventana?.isHidden = true
        ventana = AvisoBreve.poner(AvisoDeMando(nombre: nombre, simbolo: simbolo),
                                   anuncio: "\(nombre) conectado. Para volver a Orbital, pica el botón de inicio del mando")
    }
}

/// Un aviso corto arriba, que no se queda con los toques y se va solo a los 5 s: el del mando y el de «queda para la
/// próxima» de la partida.
@MainActor enum AvisoBreve {
    private static var ventana: UIWindow?

    static func mostrar(titulo: String, detalle: String, simbolo: String) {
        ventana?.isHidden = true
        ventana = poner(AvisoDeMando(titulo: titulo, detalle: Text(detalle), simbolo: simbolo), anuncio: "\(titulo). \(detalle)")
    }

    static func poner(_ vista: AvisoDeMando, anuncio: String) -> UIWindow? {
        guard let escena = Escena.actual else { return nil }
        let v = PassthroughWindow(windowScene: escena)
        v.windowLevel = .alert + 1
        let host = UIHostingController(rootView: vista)
        host.view.backgroundColor = .clear
        v.rootViewController = host
        v.isHidden = false
        UIAccessibility.post(notification: .announcement, argument: anuncio)
        DispatchQueue.main.asyncAfter(deadline: .now() + 5) {
            UIView.animate(withDuration: 0.25, animations: { v.alpha = 0 }) { _ in v.isHidden = true }
        }
        return v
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
    private var regla: ReglaDeInicio
    /// El manejador que tenía cada botón antes del nuestro: el nuestro lo llama primero (no se lo quita a nadie) y al soltar
    /// se le regresa, solo si nadie puso otro encima. Así un toque corto (menos de una vuelta) también cuenta.
    private var relevos = Relevos<GCControllerButtonInput, GCControllerButtonValueChangedHandler>()

    /// `toma`: por la categoría de cada mando (`productCategory`), si su botón de inicio es nuestro. Dentro de Orbital, el
    /// de los mandos con los que el emulador ya pausa (DeltaCore) no: si no, ese botón pausaba y salía a la vez.
    public init(toma: @escaping (String) -> Bool = { _ in true }, alApretar: @escaping @MainActor () -> Void) {
        self.alApretar = alApretar
        self.regla = ReglaDeInicio(toma: toma)
        // En `.common`: también mientras arrastras una lista o un menú (en `.default` el reloj se detenía).
        let reloj = Timer(timeInterval: Self.cadaCuanto, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.mirar() }
        }
        RunLoop.main.add(reloj, forMode: .common)
        self.reloj = reloj
    }

    /// Lo que pasa en cada vuelta: solo el momento en que se aprieta cuenta (mantenerlo no repite). Cada mando por su lado:
    /// con un mando de Xbox y uno MFi a la vez, solo el MFi es nuestro.
    func mirar(_ mandos: [GCController] = GCController.controllers()) {
        var vistos: [MandoVisto] = []
        for mando in mandos where !mando.isSnapshot {
            guard let inicio = mando.extendedGamepad?.buttonHome else { continue }
            let id = ObjectIdentifier(mando), categoria = mando.productCategory
            if regla.toma(categoria) {
                if inicio.preferredSystemGestureState != .alwaysReceive { inicio.preferredSystemGestureState = .alwaysReceive }
                envolver(inicio, id: id, categoria: categoria)
            }
            vistos.append(MandoVisto(id: id, categoria: categoria, apretado: inicio.isPressed))
        }
        if regla.vuelta(vistos) { alApretar() }
    }

    private func envolver(_ inicio: GCControllerButtonInput, id: ObjectIdentifier, categoria: String) {
        guard !relevos.tiene(id) else { return }
        let previo = inicio.pressedChangedHandler
        inicio.pressedChangedHandler = { [weak self] boton, valor, apretado in
            previo?(boton, valor, apretado)
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    if self?.regla.cambio(id, categoria: categoria, apretado: apretado) == true { self?.alApretar() }
                }
            }
        }
        relevos.tomar(id, boton: inicio, previo: previo, nuestro: Self.manejador(de: inicio))
    }

    private static func manejador(de boton: GCControllerButtonInput) -> AnyObject? { ManejadorDeBoton.actual(boton) }

    /// Deja de mirar y el botón vuelve a ser de iOS (y de quien lo tenía antes, si nadie puso otro manejador encima: el del
    /// emulador que llegó después no se borra; revisión del 14 dic 2026).
    public func soltar() {
        reloj?.invalidate(); reloj = nil
        for (boton, previo) in relevos.soltar(actual: Self.manejador(de:)) { boton.pressedChangedHandler = previo }
        for mando in GCController.controllers() where !mando.isSnapshot && regla.toma(mando.productCategory) {
            mando.extendedGamepad?.buttonHome?.preferredSystemGestureState = .enabled
        }
    }
}

/// El botón de Orbital en las apps de consola (Xbox, GameCube): la misma pieza que dentro de Orbital (`BotonOrbitalVista`).
/// Fer, 13 dic 2026: «dejar un botoncito siempre como que oculto a la derecha o abajo, transparente. Que le piques y te lleva
/// a Orbital y te saque el menú de pausa»; 14 dic: «que siempre aparezca … para quitarle acceso directo en el control».
/// Sale siempre que la piel no enseña su «Orbital»: con mando y también con los botones de la pantalla apagados en Ajustes
/// para jugar (antes solo con mando, y con los botones apagados no quedaba ningún camino a la vista). Con la piel, su
/// «Orbital» es el botón: una acción, un botón. El botón de inicio del mando queda de respaldo (`VigiaDeInicio`). Lo pone
/// `BotonDeInicio.empezar()`, que cada app de consola llama cuando Orbital abrió el juego; dentro de Orbital es
/// `GameOrbitalButton` (abre su pausa).
@MainActor public enum BotonOrbital {
    /// Lo que se toca: 44 pt, como cualquier botón (lo que se ve es más chico: `BotonOrbitalMedida`).
    public static let lado: CGFloat = BotonOrbitalMedida.toque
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

    /// Cuándo sale: siempre que la piel no enseña su «Orbital» (`ReglaDelBotonOrbital`).
    static var seVe: Bool { ReglaDelBotonOrbital.seVe(mando: hayMando, botonesEnPantalla: AjustesDeJuego.leer().botones) }

    /// Lo vuelve a decidir (al conectar o quitar un mando, o cuando la app cambia «Botones» desde su pausa).
    public static func acomodar() {
        guard seVe else { ventana?.isHidden = true; return }
        if let ventana { ventana.isHidden = false; return }
        guard let escena = Escena.actual else { return }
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
        guard let boton = (rootViewController as? BotonOrbitalPantalla)?.boton, !boton.isHidden,
              boton.frame.contains(rootViewController?.view.convert(point, from: self) ?? point) else { return nil }
        return super.hitTest(point, with: event)
    }
}

private final class BotonOrbitalPantalla: UIViewController {
    private let accion: () -> Void
    private(set) var boton: UIView?
    init(_ accion: @escaping () -> Void) { self.accion = accion; super.init(nibName: nil, bundle: nil) }
    required init?(coder: NSCoder) { nil }

    override func loadView() {
        view = UIView()
        view.backgroundColor = .clear
        let accion = accion
        let host = UIHostingController(rootView: BotonOrbitalVista { accion() })
        host.view.backgroundColor = .clear
        host.view.accessibilityIdentifier = "boton-orbital"
        host.view.translatesAutoresizingMaskIntoConstraints = false
        addChild(host)
        view.addSubview(host.view)
        host.didMove(toParent: self)
        let aire = BotonOrbitalMedida.aire
        NSLayoutConstraint.activate([
            host.view.widthAnchor.constraint(equalToConstant: BotonOrbitalMedida.toque),
            host.view.heightAnchor.constraint(equalToConstant: BotonOrbitalMedida.toque),
            host.view.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -aire),
            host.view.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -aire),
        ])
        boton = host.view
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
    let titulo: String
    let detalle: Text
    let simbolo: String

    init(titulo: String, detalle: Text, simbolo: String) { self.titulo = titulo; self.detalle = detalle; self.simbolo = simbolo }
    init(nombre: String, simbolo: String) {
        self.init(titulo: "\(nombre) conectado", detalle: Text("Para volver a Orbital, pica \(Image(systemName: simbolo))"),
                  simbolo: "gamecontroller.fill")
    }

    var body: some View {
        VStack {
            HStack(spacing: 10) {
                Image(systemName: simbolo).font(.system(size: 18, weight: .semibold))
                VStack(alignment: .leading, spacing: 2) {
                    Text(titulo).font(.system(size: 15, weight: .semibold))
                    detalle.font(.system(size: 13)).opacity(0.8)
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

/// Cuándo sale el botón de Orbital en un juego (dentro de Orbital y en las apps de consola): siempre que la piel no enseña su
/// «Orbital» (Fer, 14 dic 2026: «que siempre aparezca»). Con mando la piel se esconde; con «Botones» apagado en Ajustes para
/// jugar, también. Con la piel a la vista su «Orbital» es el botón (una acción, un botón).
public enum ReglaDelBotonOrbital {
    public static func seVe(mando: Bool, botonesEnPantalla: Bool) -> Bool { mando || !botonesEnPantalla }
}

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

/// Un mando en una vuelta del vigía: quién es, de qué tipo (`productCategory`) y si su botón de inicio está apretado.
struct MandoVisto {
    let id: ObjectIdentifier
    let categoria: String
    let apretado: Bool
}

/// Lo que decide el vigía, sin GameController (así se prueba): qué mandos son nuestros, mirados uno por uno en cada vuelta,
/// y cuándo un apretón cuenta (revisión del 14 dic 2026: con un mando de Xbox y uno MFi conectados, el vigía tomaba los dos
/// y el de Xbox pausaba en el emulador y salía a Orbital a la vez).
struct ReglaDeInicio {
    let toma: (String) -> Bool
    private var flancos = Flancos()

    init(toma: @escaping (String) -> Bool) { self.toma = toma }

    mutating func vuelta(_ mandos: [MandoVisto]) -> Bool {
        var ahora: [ObjectIdentifier: Bool] = [:]
        for mando in mandos where toma(mando.categoria) { ahora[mando.id] = mando.apretado }
        return flancos.vuelta(ahora)
    }

    mutating func cambio(_ id: ObjectIdentifier, categoria: String, apretado: Bool) -> Bool {
        toma(categoria) ? flancos.cambio(id, apretado) : false
    }
}

/// Los manejadores que se tomaron y el que se puso encima de cada uno. Al soltar, a cada botón se le regresa el suyo solo
/// si el de ahora sigue siendo el nuestro: si el emulador puso el suyo después, se queda el del emulador.
/// El manejador que tiene un botón ahora, como objeto: el bloque que guarda (GameController lo guarda como bloque de
/// Objective-C, el mismo objeto cada vez que se lee). Así se sabe si sigue siendo el nuestro sin llamarlo.
enum ManejadorDeBoton {
    static let clave = "pressedChangedHandler"
    static func actual(_ boton: NSObject) -> AnyObject? { boton.value(forKey: clave) as AnyObject? }
}

struct Relevos<Boton: AnyObject, Manejador> {
    private var tomados: [ObjectIdentifier: (boton: Boton, previo: Manejador?, nuestro: AnyObject?)] = [:]

    func tiene(_ id: ObjectIdentifier) -> Bool { tomados[id] != nil }

    mutating func tomar(_ id: ObjectIdentifier, boton: Boton, previo: Manejador?, nuestro: AnyObject?) {
        tomados[id] = (boton, previo, nuestro)
    }

    /// A cuáles regresarles su manejador. `actual`: el que tiene cada botón ahora.
    mutating func soltar(actual: (Boton) -> AnyObject?) -> [(Boton, Manejador?)] {
        defer { tomados = [:] }
        return tomados.values.compactMap { t in
            guard let nuestro = t.nuestro, let ahora = actual(t.boton), ahora === nuestro else { return nil }
            return (t.boton, t.previo)
        }
    }
}

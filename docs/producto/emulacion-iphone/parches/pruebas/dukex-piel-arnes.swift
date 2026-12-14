// Arnés de la piel de DukeX en el simulador (Fer, 13 y 14 dic 2026: «cuando lo rotas y regresas se queda roto»; «el control
// de Xbox, cuando está en modo parado, ocupe toda la pantalla»). DukeX no corre en el simulador (su núcleo es solo de
// iPhone), así que esta app chiquita junta el código de su piel tal cual (`Presenter/ManicSkin/*.swift`) con el control de
// Orbital (`Skins/Orbital.manicskin`), y pone un «juego» de colores donde DukeX pondría la imagen de la Xbox
// (`activeGameViewportFrame`, como `NativeMetalPresenterHost`). Se toca, se gira y se captura como la app de verdad.
//
// `-revisar`: en vez de esperar toques, revisa sola y escribe «REVISAR bien» o «REVISAR mal: …» en la consola:
//   - parado, en cada pantalla (17 Pro, SE, Duo cerrado y abierto, con sus áreas seguras): el juego va arriba, a todo lo
//     ancho entre los lados, y los botones llenan lo de abajo (a lo ancho y sin hueco de más entre el juego y ellos);
//   - acostado: el juego y la piel entre los lados, sin salirse;
//   - girar (de pie → acostado → de pie) da lo mismo que abrir así, aunque la escena todavía diga la postura de antes.
// Lo arma y lo corre `dukex-piel.sh`.
import GameController
import UIKit

// MARK: - Lo que la piel usa de otros archivos de DukeX

enum NativeGameplayTouchPhase: Int32 { case began = 0, moved = 1, ended = 2, cancelled = 3 }

enum TouchHapticFeedbackLevel: String, CaseIterable, Identifiable {
    case off, low, medium, high
    var id: String { rawValue }
    static var current: TouchHapticFeedbackLevel { .off }
}

enum NativeMetalDiagnostics {
    /// Con `-bitacora`, lo que DukeX anota al rearmar la piel sale en la consola (`simctl launch --console-pty`).
    static func log(_ category: String, _ message: String) {
        if ProcessInfo.processInfo.arguments.contains("-bitacora"), category.hasPrefix("SKIN_REBUILD") || category == "SKIN_WINDOW" {
            print("\(category) \(message)")
        }
    }
    static func touch(_ touch: UITouch, in view: UIView?) -> String { "" }
    static func objectID(_ object: AnyObject?) -> String { "" }
    static func point(_ point: CGPoint) -> String { "\(Int(point.x)),\(Int(point.y))" }
    static func rect(_ rect: CGRect) -> String { "\(Int(rect.minX)),\(Int(rect.minY)) \(Int(rect.width))x\(Int(rect.height))" }
    static func insets(_ insets: UIEdgeInsets) -> String { "\(Int(insets.top)),\(Int(insets.left)),\(Int(insets.bottom)),\(Int(insets.right))" }
    static func phaseName(_ phase: UITouch.Phase) -> String { "" }
}

/// La piel va descomprimida en la app del arnés: nunca se lee del zip.
final class DukeXZipArchive: NSObject {
    static func data(forEntryNamed: String, inArchiveAtPath: String) throws -> Data { throw NSError(domain: "arnes", code: 1) }
}

// MARK: - La app

let revisar = ProcessInfo.processInfo.arguments.contains("-revisar")
let piel: ManicSkin = {
    guard let url = Bundle.main.url(forResource: "Orbital", withExtension: "manicskin"), let piel = ManicSkin(baseURL: url) else {
        fatalError("Sin Orbital.manicskin en el arnés")
    }
    return piel
}()

/// El «juego»: cuatro franjas de color, como la imagen de la Xbox.
final class JuegoFalso: UIView {
    override init(frame: CGRect) {
        super.init(frame: frame)
        let pila = UIStackView(arrangedSubviews: [0x007378, 0x8b521c, 0x1e7530, 0x3c4488].map { c in
            let v = UIView(); v.backgroundColor = UIColor(red: CGFloat(c >> 16 & 255) / 255, green: CGFloat(c >> 8 & 255) / 255,
                                                         blue: CGFloat(c & 255) / 255, alpha: 1); return v
        })
        pila.axis = .vertical; pila.distribution = .fillEqually; pila.frame = bounds; pila.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        addSubview(pila)
    }
    required init?(coder: NSCoder) { nil }
}

/// Lo que llegó a la «Xbox» (`dukex-piel-nucleo.c`): los botones apretados, los gatillos y las palancas.
func loQueLlega() -> String {
    guard let url = Bundle.main.privateFrameworksURL?.appendingPathComponent("libxemu-ios-core.dylib"),
          let h = dlopen(url.path, RTLD_NOW), let f = dlsym(h, "arnes_estado") else { return "" }
    typealias Estado = @convention(c) () -> UnsafePointer<Int32>
    let e = unsafeBitCast(f, to: Estado.self)()
    let nombres: [(UInt32, String)] = [(1 << 0, "A"), (1 << 1, "B"), (1 << 2, "X"), (1 << 3, "Y"), (1 << 4, "←"), (1 << 5, "↑"),
                                       (1 << 6, "→"), (1 << 7, "↓"), (1 << 8, "Back"), (1 << 9, "Start"), (1 << 10, "LB"),
                                       (1 << 11, "RB"), (1 << 12, "LS"), (1 << 13, "RS")]
    var partes = nombres.filter { UInt32(bitPattern: e[1]) & $0.0 != 0 }.map(\.1)
    if e[2] != 0 { partes.append("LT") }; if e[3] != 0 { partes.append("RT") }
    if e[4] != 0 || e[5] != 0 { partes.append("palanca izq. \(e[4]),\(e[5])") }
    if e[6] != 0 || e[7] != 0 { partes.append("palanca der. \(e[6]),\(e[7])") }
    return partes.joined(separator: " ")
}

final class Pantalla: UIViewController {
    let juego = JuegoFalso()
    let llega = UILabel()
    var ultimo = "—"
    var control: ManicSkinTouchControlsView!
    override var prefersStatusBarHidden: Bool { true }        // como DukeX mientras juegas
    override var prefersHomeIndicatorAutoHidden: Bool { true }
    override var supportedInterfaceOrientations: UIInterfaceOrientationMask { .allButUpsideDown }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        view.addSubview(juego)
        control = ManicSkinTouchControlsView(skin: piel, portraitSkin: piel, landscapeSkin: piel)
        control.frame = view.bounds; control.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        control.onGameViewportFrameChanged = { [weak self] _ in self?.view.setNeedsLayout() }
        control.onMenuRequested = { [weak self] in self?.ultimo = "Orbital" }
        view.addSubview(control)
        // Lo que llega con cada toque, encima del juego (sin tapar el control).
        llega.font = .boldSystemFont(ofSize: 20); llega.textColor = .white; llega.textAlignment = .center
        llega.backgroundColor = UIColor.black.withAlphaComponent(0.6); llega.isUserInteractionEnabled = false
        view.addSubview(llega)
        let reloj = CADisplayLink(target: self, selector: #selector(mirar)); reloj.add(to: .main, forMode: .common)
    }
    @objc func mirar() {
        let ahora = loQueLlega()
        if !ahora.isEmpty { ultimo = ahora }
        llega.text = "Llega: \(ultimo)"
    }
    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        juego.frame = control.activeGameViewportFrame ?? view.bounds
        llega.frame = CGRect(x: juego.frame.midX - 150, y: juego.frame.midY - 20, width: 300, height: 40)
    }
    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        if revisar { DispatchQueue.main.async { Revision.correr(en: self) } }
    }
}

/// El simulador le pasa a la app los controles enlazados a la Mac (la de Fer tiene uno de Xbox), y con un control DukeX
/// esconde la piel, como debe. En el arnés no hay controles: así siempre se ve y se toca.
extension GCController {
    @objc class func arnesSinControles() -> [GCController] { [] }
}
func sinControles() {
    guard let real = class_getClassMethod(GCController.self, #selector(GCController.controllers)),
          let nada = class_getClassMethod(GCController.self, #selector(GCController.arnesSinControles)) else { return }
    method_exchangeImplementations(real, nada)
}

@main
final class Arnes: UIResponder, UIApplicationDelegate, UIWindowSceneDelegate {
    var window: UIWindow?
    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions o: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        setvbuf(stdout, nil, _IOLBF, 0); sinControles(); return true
    }
    func application(_ application: UIApplication, configurationForConnecting s: UISceneSession,
                     options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        let c = UISceneConfiguration(name: nil, sessionRole: s.role); c.delegateClass = Arnes.self; return c
    }
    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options: UIScene.ConnectionOptions) {
        guard let escena = scene as? UIWindowScene else { return }
        let w = UIWindow(windowScene: escena); w.rootViewController = Pantalla(); w.makeKeyAndVisible(); window = w
    }
}

// MARK: - La revisión sola

enum Revision {
    struct Caso { let nombre: String; let tam: CGSize; let seguro: UIEdgeInsets }
    /// Las áreas seguras con la barra de estado escondida (DukeX la esconde): las mismas de `revisar-control.swift`.
    static let parados = [
        Caso(nombre: "iphone-17-pro", tam: CGSize(width: 402, height: 874), seguro: UIEdgeInsets(top: 62, left: 0, bottom: 34, right: 0)),
        Caso(nombre: "iphone-se", tam: CGSize(width: 375, height: 667), seguro: UIEdgeInsets(top: 20, left: 0, bottom: 0, right: 0)),
        Caso(nombre: "duo-cerrado", tam: CGSize(width: 466, height: 678), seguro: UIEdgeInsets(top: 0, left: 0, bottom: 34, right: 84)),
        Caso(nombre: "duo-abierto", tam: CGSize(width: 669, height: 951), seguro: UIEdgeInsets(top: 0, left: 0, bottom: 34, right: 0)),
    ]
    static let acostados = [
        Caso(nombre: "iphone-17-pro", tam: CGSize(width: 874, height: 402), seguro: UIEdgeInsets(top: 0, left: 62, bottom: 21, right: 62)),
        Caso(nombre: "iphone-se", tam: CGSize(width: 667, height: 375), seguro: .zero),
        Caso(nombre: "duo-cerrado", tam: CGSize(width: 678, height: 466), seguro: UIEdgeInsets(top: 0, left: 84, bottom: 34, right: 0)),
        Caso(nombre: "duo-abierto", tam: CGSize(width: 951, height: 669), seguro: UIEdgeInsets(top: 0, left: 0, bottom: 34, right: 84)),
    ]
    /// Lo más que puede quedar sin botones entre el juego y el control, parado (Fer: «ocupe toda la pantalla»).
    static let huecoMaximo: CGFloat = 40

    static func resolver(_ c: Caso, postura: UIInterfaceOrientation?, traits: UITraitCollection) -> ManicSkinResolvedRepresentation? {
        piel.resolvedRepresentation(in: CGRect(origin: .zero, size: c.tam), safeAreaInsets: c.seguro, traitCollection: traits,
                                    interfaceOrientation: postura)
    }

    static func correr(en pantalla: Pantalla) {
        var fallas: [String] = []
        let traits = pantalla.traitCollection
        let cerca = { (a: CGFloat, b: CGFloat) in abs(a - b) <= 1 }
        for c in parados {
            guard let r = resolver(c, postura: .portrait, traits: traits), let juego = r.screenFrame else {
                fallas.append("\(c.nombre) parado: sin piel"); continue
            }
            let lados = c.tam.width - c.seguro.left - c.seguro.right
            let botones = r.items.map(\.frame)
            let arriba = botones.map(\.minY).min() ?? 0, abajo = botones.map(\.maxY).max() ?? 0
            let izq = botones.map(\.minX).min() ?? 0, der = botones.map(\.maxX).max() ?? 0
            if !cerca(juego.width, lados) { fallas.append("\(c.nombre) parado: el juego mide \(Int(juego.width)) de \(Int(lados)) de ancho") }
            if juego.minY > max(24, c.seguro.top) + huecoMaximo { fallas.append("\(c.nombre) parado: el juego no va arriba (y=\(Int(juego.minY)))") }
            if arriba - juego.maxY > huecoMaximo { fallas.append("\(c.nombre) parado: \(Int(arriba - juego.maxY)) puntos sin botones entre el juego y el control") }
            if arriba < juego.maxY - 0.5 { fallas.append("\(c.nombre) parado: un botón tapa el juego") }
            if c.tam.height - abajo > c.seguro.bottom + huecoMaximo { fallas.append("\(c.nombre) parado: \(Int(c.tam.height - abajo)) puntos sin botones abajo") }
            if izq - c.seguro.left > 12 || (c.tam.width - c.seguro.right) - der > 12 {
                fallas.append("\(c.nombre) parado: los botones no llegan a los lados (\(Int(izq))…\(Int(der)) de \(Int(lados)))")
            }
            if r.skinFrame.minX < c.seguro.left - 0.5 || r.skinFrame.maxX > c.tam.width - c.seguro.right + 0.5 {
                fallas.append("\(c.nombre) parado: la piel se mete en el área segura de los lados")
            }
            if let chico = r.items.map({ min($0.hitFrame.width, $0.hitFrame.height) }).min(), chico < 44 - 0.5 {
                fallas.append("\(c.nombre) parado: un toque de \(Int(chico)) puntos")
            }
        }
        for c in acostados {
            guard let r = resolver(c, postura: .landscapeRight, traits: traits), let juego = r.screenFrame else {
                fallas.append("\(c.nombre) acostado: sin piel"); continue
            }
            let lados = CGRect(x: c.seguro.left, y: 0, width: c.tam.width - c.seguro.left - c.seguro.right, height: c.tam.height)
            if !lados.insetBy(dx: -0.5, dy: -0.5).contains(r.skinFrame) { fallas.append("\(c.nombre) acostado: la piel se sale de los lados") }
            if !lados.insetBy(dx: -0.5, dy: -0.5).contains(juego) { fallas.append("\(c.nombre) acostado: el juego se sale de los lados") }
            if r.items.contains(where: { $0.frame.intersects(juego.insetBy(dx: 0.5, dy: 0.5)) }) { fallas.append("\(c.nombre) acostado: un botón tapa el juego") }
            if lados.width - r.skinFrame.width > 1 && c.tam.height - r.skinFrame.height > 1 {
                fallas.append("\(c.nombre) acostado: la piel no llena ni a lo ancho ni a lo alto")
            }
        }
        // Barrido de pie (14 dic 2026), como el del revisor y el de iCube: anchos de 375 a 700, altos de 600 a 1200, arriba 0,
        // 20, 47, 56, 59, 62 y 68, con forma de teléfono o de iPad partido. El juego a lo ancho, a lo más 40 puntos entre él y
        // el control (antes, centrado en lo que sobraba: 73 en el iPhone Air), los botones a los lados y cada brazo de la cruz
        // de 44 (DukeX cuenta una dirección pasado el 28 % del medio lado).
        var barridas = 0
        for w in [375] + Array(stride(from: 380, through: 700, by: 20)) {
            for h in stride(from: 600, through: 1200, by: 25) {
                for arriba in [0, 20, 47, 56, 59, 62, 68] where Double(h) >= Double(w) * (arriba > 20 ? 2.0 : 1.78) {
                    let c = Caso(nombre: "barrido \(w)×\(h) arriba \(arriba)", tam: CGSize(width: w, height: h),
                                 seguro: UIEdgeInsets(top: CGFloat(arriba), left: 0, bottom: arriba > 20 ? 34 : 0, right: 0))
                    guard let r = resolver(c, postura: .portrait, traits: traits), let juego = r.screenFrame else {
                        fallas.append("\(c.nombre): sin piel"); continue
                    }
                    barridas += 1
                    let botones = r.items.map(\.frame)
                    let primero = botones.map(\.minY).min() ?? 0
                    if !cerca(juego.width, c.tam.width) { fallas.append("\(c.nombre): el juego mide \(Int(juego.width))") }
                    if primero - juego.maxY > huecoMaximo { fallas.append("\(c.nombre): \(Int(primero - juego.maxY)) puntos entre el juego y el control") }
                    // Revisión de e0e457793: el juego nunca bajo la isla (375×825 con 68: empezaba en 46) ni el control encima.
                    if juego.minY < max(24, CGFloat(arriba)) - 0.5 { fallas.append("\(c.nombre): el juego empieza en \(Int(juego.minY))") }
                    if primero - juego.maxY < -0.5 { fallas.append("\(c.nombre): el control se mete en el juego") }
                    if (botones.map(\.minX).min() ?? 0) > 12 || c.tam.width - (botones.map(\.maxX).max() ?? 0) > 12 {
                        fallas.append("\(c.nombre): los botones no llegan a los lados")
                    }
                    for item in r.items {
                        guard case .directionalPad = item.kind else { continue }
                        let d = item.frame, t = item.hitFrame
                        let brazo = min(d.midY - t.minY - 0.28 * d.height / 2, t.maxY - d.midY - 0.28 * d.height / 2,
                                        d.midX - t.minX - 0.28 * d.width / 2, t.maxX - d.midX - 0.28 * d.width / 2)
                        if brazo < 44 - 0.5 { fallas.append("\(c.nombre): un brazo de la cruz de \(Int(brazo))") }
                    }
                }
            }
        }
        if barridas < 900 { fallas.append("barrido: solo \(barridas) pantallas") }
        // El dibujo llena la piel (14 dic 2026: en el Duo abierto la piel es más grande que su PDF y el dibujo se quedaba a su
        // tamaño, al centro y encima del juego): lo que se ve llega a las dos orillas de la piel, en cada pantalla y postura.
        for (c, postura) in parados.map({ ($0, UIInterfaceOrientation.portrait) }) + acostados.map({ ($0, .landscapeRight) }) {
            guard let r = resolver(c, postura: postura, traits: traits), let fondo = r.background,
                  let img = ManicSkinPDFRenderer.image(for: fondo, targetSize: r.skinFrame.size, scale: 1)?.cgImage else { continue }
            let (a, b) = orillasDibujadas(img)
            if a > 0.06 || b < 0.94 {
                fallas.append("\(c.nombre) \(postura == .portrait ? "parado" : "acostado"): el dibujo ocupa de \(Int(a * 100)) % a \(Int(b * 100)) % de la piel")
            }
        }
        // Girar: la escena dice la postura de antes mientras la vista ya tiene el tamaño nuevo (así pasa a media vuelta). Lo
        // que se ve tiene que ser lo mismo que abrir ya en esa postura.
        for (desde, hacia) in [(parados[0], acostados[0]), (acostados[0], parados[0]), (parados[2], acostados[2]), (acostados[2], parados[2])] {
            let vieja: UIInterfaceOrientation = desde.tam.width > desde.tam.height ? .landscapeRight : .portrait
            let nueva: UIInterfaceOrientation = hacia.tam.width > hacia.tam.height ? .landscapeRight : .portrait
            let girando = resolver(hacia, postura: vieja, traits: traits), quieta = resolver(hacia, postura: nueva, traits: traits)
            if girando?.key != quieta?.key || girando?.skinFrame != quieta?.skinFrame || girando?.screenFrame != quieta?.screenFrame {
                fallas.append("\(desde.nombre) al girar: \(girando?.key ?? "nada") en vez de \(quieta?.key ?? "nada")")
            }
        }
        // La vista de verdad: de pie → acostada → de pie, con la escena sin girar, queda igual que al principio.
        let v = pantalla.control!, antes = v.activeGameViewportFrame
        let alto = pantalla.view.bounds.size, ancho = CGSize(width: alto.height, height: alto.width)
        for tam in [ancho, alto] { v.frame = CGRect(origin: .zero, size: tam); v.setNeedsLayout(); v.layoutIfNeeded() }
        if v.activeGameViewportFrame != antes { fallas.append("vista al regresar: el juego quedó en \(v.activeGameViewportFrame.map { "\($0)" } ?? "nada") y no en \(antes.map { "\($0)" } ?? "nada")") }
        v.frame = CGRect(origin: .zero, size: ancho); v.setNeedsLayout(); v.layoutIfNeeded()
        if let j = v.activeGameViewportFrame, j.width < j.height || j.maxX > ancho.width + 0.5 {
            fallas.append("vista acostada con la escena de pie: el juego quedó en \(j)")
        }
        v.frame = pantalla.view.bounds; v.setNeedsLayout(); v.layoutIfNeeded()
        print(fallas.isEmpty ? "REVISAR bien" : "REVISAR mal: " + fallas.joined(separator: "; "))
        fflush(stdout)
        exit(fallas.isEmpty ? 0 : 1)
    }
}

/// De qué fracción a qué fracción del ancho hay algo dibujado (alfa > 0) en la imagen.
func orillasDibujadas(_ img: CGImage) -> (CGFloat, CGFloat) {
    let w = img.width, h = img.height
    var px = [UInt8](repeating: 0, count: w * h * 4)
    guard let ctx = CGContext(data: &px, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                              space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return (0, 1) }
    ctx.draw(img, in: CGRect(x: 0, y: 0, width: w, height: h))
    var minX = w, maxX = -1
    for y in stride(from: 0, to: h, by: 2) { for x in 0..<w where px[(y * w + x) * 4 + 3] > 8 { minX = min(minX, x); maxX = max(maxX, x) } }
    return maxX < 0 ? (1, 0) : (CGFloat(minX) / CGFloat(w), CGFloat(maxX + 1) / CGFloat(w))
}

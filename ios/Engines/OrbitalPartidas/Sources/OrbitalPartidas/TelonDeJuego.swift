import Foundation
#if canImport(UIKit)
import SwiftUI
import UIKit
#endif

/// UJ-2 (Fernando, 3 dic 2026): un solo telón. Orbital pone el telón del juego (su arte, su nombre, «Preparando…») y deja el
/// arte junto al pedido; la app de consola abre con el mismo telón encima hasta que el juego enseña su primer cuadro, sin su
/// pantalla de inicio. Así el salto de una app a otra casi no se nota.
extension Buzon {
    static func lugarDelArte(_ motor: String, raiz: URL?) -> URL? {
        lugar(motor, raiz: raiz)?.deletingPathExtension().appendingPathExtension("jpg")
    }

    /// Orbital: el arte del juego (JPEG) junto al pedido. Sin arte, el telón va solo con el nombre.
    public static func dejarArte(_ data: Data?, motor: String, raiz: URL? = CarpetaCompartida.juegos) {
        guard let url = lugarDelArte(motor, raiz: raiz) else { return }
        guard let data, !data.isEmpty else { try? FileManager.default.removeItem(at: url); return }
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: url, options: .atomic)
    }

    /// El pedido de ahora sin tomarlo (para poner el telón antes de que la app lo lea). nil si no hay o es viejo.
    static func ver(motor: String, raiz: URL? = CarpetaCompartida.juegos, ahora: Date = Date()) -> PedidoDeJuego? {
        guard let url = lugar(motor, raiz: raiz), let datos = try? Data(contentsOf: url),
              let pedido = try? JSONDecoder().decode(PedidoDeJuego.self, from: datos),
              abs(ahora.timeIntervalSince1970 - pedido.fecha) <= vigencia else { return nil }
        return pedido
    }

    /// La app de consola: el arte del pedido de ahora, si Orbital lo dejó.
    public static func arte(motor: String, raiz: URL? = CarpetaCompartida.juegos) -> Data? {
        guard let url = lugarDelArte(motor, raiz: raiz) else { return nil }
        return FileManager.default.contents(atPath: url.path)
    }
}

/// Los colores y medidas de Orbital que usan el telón y la pausa en las apps de consola (no tienen el sistema de diseño de
/// Orbital): los mismos valores que `DesignTokens.swift`; `PausaOrbitalTests` revisa que no se desvíen.
public enum MarcaOrbital {
    public static let fondo = (r: 0.075, g: 0.075, b: 0.086)        // ink-900 #131316
    public static let fondoProfundo = (r: 0.027, g: 0.027, b: 0.031) // ink-1000 #070708
    public static let tecla = (r: 0.165, g: 0.165, b: 0.188)        // #2a2a30
    public static let papel = (r: 0.961, g: 0.957, b: 0.941)        // paper #f5f4f0
    public static let luna = (r: 0.373, g: 0.839, b: 0.776)         // teal-300 #5fd6c6
    public static let radioTecla: Double = 16
    public static let altoSeguir: Double = PlanDePausa.altoSeguir
}

/// Las medidas y tiempos de la pantalla de carga de Orbital (`DS.Games.launch*`, que a su vez son los de la TV,
/// `launch-overlay.css`); `PausaOrbitalTests` revisa que no se desvíen.
public enum OrbitaOrbital {
    public static let periodo = 3.4, inclinacion = -24.0, extra = 190.0, achatado = 0.31
    public static let estela = 0.375, estelaLinea = 3.0, satelite = 10.0, brilloSatelite = 2.2, pasos = 48, tinte = 0.2
    public static let quieto = Double.pi / 4
    public static let profundidad = (escala: 0.7...1.15, opacidad: 0.5...1.0)
    public static let flotar = 6.0, flotarPeriodo = 4.5, brillo = 64.0, brilloOpacidad = 0.45
    public static let barra = (ancho: 220.0, alto: 4.0), barrido = 1.6, barridoParte = 0.45
    public static let caja = 168.0, ancho = 360.0, desenfoque = 40.0
}

#if canImport(UIKit)
extension Color {
    init(_ c: (r: Double, g: Double, b: Double), _ a: Double = 1) { self.init(.sRGB, red: c.r, green: c.g, blue: c.b, opacity: a) }
}

/// TR-A en las apps de consola (Fernando, 3 dic 2026: «que se vea igual de sofisticado»): el mismo telón que pone Orbital
/// (`GameLaunchView.curtain`), para que el salto de una app a otra no se note. El arte desenfocado y nítido con velo, la
/// caja en órbita con el brillo de su color, «Preparando…» en ese color, el nombre y la raya que barre.
public struct TelonOrbital: View {
    let nombre: String
    let arte: UIImage?
    @Environment(\.accessibilityReduceMotion) private var reducir

    public init(nombre: String, arte: UIImage?) { self.nombre = nombre; self.arte = arte }

    private var tono: UIColor? { arte.flatMap(Self.colorDe) }
    private var color: Color { tono.map { Color(uiColor: $0) } ?? Color(MarcaOrbital.papel) }
    private var estela: Color {
        guard let tono else { return Color(MarcaOrbital.papel) }
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        tono.getRed(&r, green: &g, blue: &b, alpha: &a)
        let p = MarcaOrbital.papel, t = OrbitaOrbital.tinte
        return Color(.sRGB, red: p.r + (r - p.r) * t, green: p.g + (g - p.g) * t, blue: p.b + (b - p.b) * t)
    }

    public var body: some View {
        ZStack {
            Color(MarcaOrbital.fondoProfundo).ignoresSafeArea()
            if let arte {
                Image(uiImage: arte).resizable().scaledToFill().blur(radius: OrbitaOrbital.desenfoque).ignoresSafeArea()
                // El velo de lectura, más oscuro al centro (ArtVeil + DSGlow de Orbital).
                Color(MarcaOrbital.fondoProfundo, 0.62).ignoresSafeArea()
                RadialGradient(colors: [Color(MarcaOrbital.fondoProfundo, 0.55), .clear], center: .center, startRadius: 0, endRadius: 420)
                    .ignoresSafeArea()
            }
            VStack(spacing: 28) {
                Spacer(minLength: 32)
                OrbitaDelTelon(ancho: OrbitaOrbital.caja, color: color, estela: estela, quieta: reducir) {
                    if let arte {
                        Image(uiImage: arte).resizable().scaledToFill()
                    } else {
                        Color(MarcaOrbital.tecla)
                    }
                }
                VStack(spacing: 8) {
                    Text(Textos.preparando).font(.headline).foregroundStyle(color)
                    Text(nombre).font(.title.weight(.bold)).foregroundStyle(Color(MarcaOrbital.papel)).multilineTextAlignment(.center)
                }
                BarridoDelTelon(quieto: reducir)
                Spacer(minLength: 32)
            }
            .frame(maxWidth: OrbitaOrbital.ancho)
            .padding(.horizontal, 24)
        }
        .environment(\.colorScheme, .dark)
        .accessibilityElement(children: .combine)
    }

    /// El color del arte (su promedio, aclarado si es muy oscuro): el de la órbita y de «Preparando…», como `ArtTint` en Orbital.
    static func colorDe(_ imagen: UIImage) -> UIColor? {
        guard let cg = imagen.cgImage else { return nil }
        var px = [UInt8](repeating: 0, count: 4)
        guard let ctx = CGContext(data: &px, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                                  space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        ctx.interpolationQuality = .medium
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        var h: CGFloat = 0, s: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        UIColor(red: CGFloat(px[0]) / 255, green: CGFloat(px[1]) / 255, blue: CGFloat(px[2]) / 255, alpha: 1).getHue(&h, saturation: &s, brightness: &b, alpha: &a)
        return UIColor(hue: h, saturation: min(s, 0.7), brightness: max(b, 0.82), alpha: 1)
    }

    /// La app de consola: lo pone encima de todo al tomar el pedido; `quitar()` cuando el juego ya se ve.
    @MainActor private static var ventana: UIWindow?
    /// Se puso solo al arrancar la app (`alArrancar`), antes de que la app tomara el pedido: si nadie lo confirma con
    /// `mostrar`, se quita pronto.
    @MainActor private static var porConfirmar = false
    @MainActor private static var vigilante: NSObjectProtocol?
    /// Nunca tapa para siempre: si el juego no avisa que arrancó, se va solo (la regla de Orbital: un juego nunca deja la
    /// pantalla negra esperando, tampoco un telón). DukeX tarda ~20 s en encender la Xbox: antes, a los 25 s se quitaba y
    /// se veía la lista de DukeX con el juego todavía cargando.
    static let tope: TimeInterval = 45
    /// Puesto al arrancar y sin pedido tomado: lo que espera antes de quitarse.
    static let topeSinConfirmar: TimeInterval = 15

    @MainActor public static func mostrar(nombre: String, motor: String) {
        if ventana != nil {   // ya estaba desde el arranque: ahora sí es de un pedido tomado
            if porConfirmar { porConfirmar = false; programarTope(tope) }
            return
        }
        guard let escena = Escena.actual else { return }
        poner(nombre: nombre, motor: motor, en: escena)
        programarTope(tope)
    }

    /// Fer, 13 dic 2026: «que se pule la transición de entrada a Orbital Xbox». Abierta en frío por Orbital, la app pintaba
    /// su propia lista unos segundos (cargando juegos, esperando el modo rápido) antes de tomar el pedido y poner el telón:
    /// del telón de Orbital se pasaba a la lista de DukeX y luego otra vez al telón. Ahora, en cuanto la app tiene pantalla y
    /// hay un pedido de Orbital esperando en el buzón (sin tomarlo), el telón ya está; el arte y el nombre son los mismos.
    /// Lo llama `MotorInfo.anunciar`, que cada app ya llama al arrancar.
    @MainActor static func alArrancar(motor: String) {
        guard ventana == nil, vigilante == nil, let pedido = Buzon.ver(motor: motor) else { return }
        let poner: (UIWindowScene) -> Void = { escena in
            guard ventana == nil else { return }
            porConfirmar = true
            Self.poner(nombre: pedido.nombre, motor: motor, en: escena)
            programarTope(topeSinConfirmar)
        }
        if let escena = Escena.actual { poner(escena); return }
        vigilante = NotificationCenter.default.addObserver(forName: UIScene.willConnectNotification, object: nil, queue: .main) { nota in
            MainActor.assumeIsolated {
                if let v = vigilante { NotificationCenter.default.removeObserver(v); vigilante = nil }
                if let escena = nota.object as? UIWindowScene { poner(escena) }
            }
        }
    }

    @MainActor private static func poner(nombre: String, motor: String, en escena: UIWindowScene) {
        let arte = Buzon.arte(motor: motor).flatMap(UIImage.init(data:))
        let v = UIWindow(windowScene: escena)
        v.windowLevel = .alert + 1
        v.rootViewController = UIHostingController(rootView: TelonOrbital(nombre: nombre, arte: arte))
        v.isHidden = false
        ventana = v
    }

    @MainActor private static func programarTope(_ segundos: TimeInterval) {
        let v = ventana
        DispatchQueue.main.asyncAfter(deadline: .now() + segundos) {
            guard let v, ventana === v else { return }
            if segundos == topeSinConfirmar, !porConfirmar { return }   // ya lo confirmó un pedido: manda su tope
            quitar()
        }
    }

    @MainActor public static func quitar() {
        guard let v = ventana else { return }
        porConfirmar = false
        UIView.animate(withDuration: 0.25, animations: { v.alpha = 0 }) { _ in v.isHidden = true; if ventana === v { ventana = nil } }
    }
}

/// La caja en órbita: `LaunchOrbit` de Orbital, sin su sistema de diseño.
struct OrbitaDelTelon<Caja: View>: View {
    let ancho: Double
    let color: Color
    /// La estela: papel con un poco del color del arte (`DS.paper.mix(with: accent)`; aquí sin `mix`, que pide iOS 18).
    let estela: Color
    var quieta = false
    @ViewBuilder let caja: Caja
    @State private var flotando = false
    private let forma = 0.71     // la caja de un juego (ancho / alto)
    private var orbita: Double { ancho + OrbitaOrbital.extra }

    var body: some View {
        ZStack {
            RadialGradient(colors: [color.opacity(OrbitaOrbital.brilloOpacidad), .clear], center: .center, startRadius: 0,
                           endRadius: ancho / forma / 2 + OrbitaOrbital.brillo)
                .frame(width: ancho + OrbitaOrbital.brillo * 2, height: ancho / forma + OrbitaOrbital.brillo * 2)
            mitad(enfrente: false)
            caja.frame(width: ancho, height: ancho / forma).clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            mitad(enfrente: true)
        }
        .frame(width: orbita, height: max(ancho / forma, orbita * OrbitaOrbital.achatado * 2))
        .offset(y: flotando ? -OrbitaOrbital.flotar : 0)
        .animation(quieta ? nil : .easeInOut(duration: OrbitaOrbital.flotarPeriodo).repeatForever(autoreverses: true), value: flotando)
        .onAppear { flotando = !quieta }
        .accessibilityHidden(true)
    }

    private func mitad(enfrente: Bool) -> some View {
        TimelineView(.animation(paused: quieta)) { contexto in
            let vuelta = quieta ? OrbitaOrbital.quieto
                : contexto.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: OrbitaOrbital.periodo)
                    / OrbitaOrbital.periodo * 2 * .pi - .pi / 2
            Canvas { g, tam in dibujar(&g, tam: tam, vuelta: vuelta, enfrente: enfrente) }
        }
        .frame(width: orbita + OrbitaOrbital.satelite * 4, height: orbita + OrbitaOrbital.satelite * 4)
        .allowsHitTesting(false)
    }

    private func dibujar(_ g: inout GraphicsContext, tam: CGSize, vuelta: Double, enfrente: Bool) {
        let a = orbita / 2, b = a * OrbitaOrbital.achatado
        let centro = CGPoint(x: tam.width / 2, y: tam.height / 2), giro = OrbitaOrbital.inclinacion * .pi / 180
        func punto(_ t: Double) -> CGPoint {
            let x = a * cos(t), y = b * sin(t)
            return CGPoint(x: centro.x + x * cos(giro) - y * sin(giro), y: centro.y + x * sin(giro) + y * cos(giro))
        }
        func fondo(_ t: Double) -> Double { (sin(t) + 1) / 2 }
        func escala(_ d: Double) -> Double { let r = OrbitaOrbital.profundidad.escala; return r.lowerBound + (r.upperBound - r.lowerBound) * d }
        func luz(_ d: Double) -> Double { let r = OrbitaOrbital.profundidad.opacidad; return r.lowerBound + (r.upperBound - r.lowerBound) * d }
        let pasos = OrbitaOrbital.pasos, tramo = OrbitaOrbital.estela * 2 * .pi
        for i in 0..<pasos {
            let de = vuelta - tramo + tramo * Double(i) / Double(pasos), a = vuelta - tramo + tramo * Double(i + 1) / Double(pasos)
            guard (sin((de + a) / 2) >= 0) == enfrente else { continue }
            let apagado = Double(i + 1) / Double(pasos)
            var p = Path(); p.move(to: punto(de)); p.addLine(to: punto(a))
            g.stroke(p, with: .color(estela.opacity(apagado * apagado * luz(fondo(a)))),
                     style: StrokeStyle(lineWidth: OrbitaOrbital.estelaLinea * escala(fondo(a)), lineCap: .butt))
        }
        guard (sin(vuelta) >= 0) == enfrente else { return }
        let d = fondo(vuelta), r = OrbitaOrbital.satelite / 2 * escala(d), p = punto(vuelta)
        func disco(_ radio: Double) -> Path { Path(ellipseIn: CGRect(x: p.x - radio, y: p.y - radio, width: radio * 2, height: radio * 2)) }
        var brillo = g
        brillo.addFilter(.blur(radius: r * OrbitaOrbital.brilloSatelite))
        brillo.fill(disco(r * OrbitaOrbital.brilloSatelite), with: .color(color.opacity(luz(d))))
        g.fill(disco(r), with: .color(Color(MarcaOrbital.papel).opacity(luz(d))))
    }
}

/// La raya que barre (`LaunchSweep`): no sabemos cuánto falta, así que no se finge un porcentaje.
struct BarridoDelTelon: View {
    var quieto = false

    var body: some View {
        let (ancho, alto) = OrbitaOrbital.barra
        let luz = ancho * OrbitaOrbital.barridoParte
        TimelineView(.animation(paused: quieto)) { contexto in
            let t = contexto.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: OrbitaOrbital.barrido) / OrbitaOrbital.barrido
            let suave = t < 0.5 ? 2 * t * t : 1 - pow(-2 * t + 2, 2) / 2
            let x = quieto ? (ancho - luz) / 2 : -luz + (ancho + luz) * suave
            Capsule().fill(Color(MarcaOrbital.papel, 0.15))
                .overlay(alignment: .leading) {
                    Capsule().fill(LinearGradient(colors: [.clear, Color(MarcaOrbital.papel), .clear], startPoint: .leading, endPoint: .trailing))
                        .frame(width: luz).offset(x: x)
                }
                .clipShape(Capsule())
        }
        .frame(width: ancho, height: alto)
        .accessibilityHidden(true)
    }
}
#endif

/// Los textos del telón y de la pausa, en el idioma del iPhone (las apps de consola no tienen el catálogo de Orbital).
enum Textos {
    static var ingles: Bool { (Locale.preferredLanguages.first ?? "es").hasPrefix("en") }
    static var preparando: String { ingles ? "Getting ready…" : "Preparando…" }
    static var seguir: String { ingles ? "Resume" : "Seguir" }
    static var cerrar: String { ingles ? "Close and keep playing" : "Cerrar y seguir jugando" }
    static var volver: String { ingles ? "Back to Orbital" : "Volver a Orbital" }
    /// El segundo botón de un aviso del motor (`AvisoDelMotor`): quedarse en la app de consola.
    static var quedarmeAqui: String { ingles ? "Stay here" : "Quedarme aquí" }
    /// La app de consola cierra el juego para volver a Orbital («Terminar y volver»).
    static var guardandoTitulo: String { ingles ? "Saving…" : "Guardando…" }
    static func guardandoDetalle(_ nombre: String) -> String {
        ingles ? "Closing \(nombre) and going back to Orbital." : "Cerrando «\(nombre)» y volviendo a Orbital."
    }
    /// El botoncito de Orbital (`BotonOrbitalVista`), para VoiceOver.
    static var botonOrbital: String { ingles ? "Orbital pause" : "Pausa de Orbital" }
    static var botonOrbitalPista: String {
        ingles ? "Opens the pause: resume, save or go back to Orbital" : "Abre la pausa: seguir, guardar o volver a Orbital"
    }
    /// La pregunta cuando la partida cambió en la TV y en este aparato (`antesDeJugar`).
    static var partidaCambio: String { ingles ? "Your save changed on the TV and here" : "Tu partida cambió en la TV y aquí" }
    static func partidaCambioDetalle(tv: String, aqui: String) -> String {
        ingles ? "The TV's is from \(tv). This one is from \(aqui). The one you don't pick is kept."
               : "La de la TV es del \(tv). La de aquí es del \(aqui). La que no elijas se guarda."
    }
    static var seguirConLaDeTV: String { ingles ? "Continue with the TV's" : "Seguir con la de la TV" }
    static var quedarmeConLaDeAqui: String { ingles ? "Keep this one" : "Quedarme con la de aquí" }
    static var sinFecha: String { ingles ? "no date" : "sin fecha" }
    /// Contestaste «la de la TV» cuando el juego ya había empezado con la de aquí.
    static var tvLaProxima: String { ingles ? "The TV save didn't make it in time" : "La partida de la TV ya no alcanzó" }
    static var tvLaProximaDetalle: String {
        ingles ? "Close without playing and it comes in next time; if you play, you'll be asked again"
               : "Cierra sin jugar y llega al abrir; si juegas, se te pregunta otra vez"
    }
    /// La TV tenía una más nueva pero no bajó dentro de la espera: el juego ya abrió con la de aquí (Kirby, 14 dic 2026).
    static var tvTarde: String { ingles ? "Your TV save arrived late" : "Tu partida de la TV llegó tarde" }
    /// La TV tenía una más nueva pero no se pudo bajar (se cortó): igual que tarde, con otro título (revisión del 14 dic 2026).
    static var tvNoLlego: String { ingles ? "Your TV save didn't arrive" : "Tu partida de la TV no llegó" }
    static var tvTardeDetalle: String {
        ingles ? "You're playing this phone's. Close without playing and open it again to bring the TV's; if you play, you'll be asked which to keep"
               : "Estás jugando la del iPhone. Cierra sin jugar y ábrelo otra vez para traerla; si juegas, se te pregunta cuál seguir"
    }
    /// «Volver» junto a «Seguir» (VoiceOver dice «Volver a Orbital»).
    static var volverCorto: String { ingles ? "Back" : "Volver" }
    static var mas: String { ingles ? "More" : "Más" }
    static var guardarMomento: String { ingles ? "Save this moment" : "Guardar este momento" }
    static var botones: String { ingles ? "Buttons" : "Botones" }
    static var sonido: String { ingles ? "Sound" : "Sonido" }
    /// La tecla que abre el menú completo de la app (lo propio de esa consola).
    static func masDeLaConsola(_ consola: String) -> String { ingles ? "More \(consola)" : "Más de \(consola)" }
}

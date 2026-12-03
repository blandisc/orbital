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
    public static let tecla = (r: 0.165, g: 0.165, b: 0.188)        // #2a2a30
    public static let papel = (r: 0.961, g: 0.957, b: 0.941)        // paper #f5f4f0
    public static let luna = (r: 0.373, g: 0.839, b: 0.776)         // teal-300 #5fd6c6
    public static let radioTecla: Double = 16
    public static let altoSeguir: Double = 56
}

#if canImport(UIKit)
extension Color {
    init(_ c: (r: Double, g: Double, b: Double), _ a: Double = 1) { self.init(.sRGB, red: c.r, green: c.g, blue: c.b, opacity: a) }
}

/// El telón: el arte del juego en grande sobre su propio color desenfocado, el nombre y «Preparando…» con su raya.
public struct TelonOrbital: View {
    let nombre: String
    let arte: UIImage?
    @State private var avance = 0.55   // Orbital ya iba a la mitad cuando cambió de app

    public init(nombre: String, arte: UIImage?) { self.nombre = nombre; self.arte = arte }

    public var body: some View {
        ZStack {
            Color(MarcaOrbital.fondo).ignoresSafeArea()
            if let arte {
                Image(uiImage: arte).resizable().scaledToFill().blur(radius: 40).opacity(0.45).ignoresSafeArea()
            }
            VStack(spacing: 18) {
                if let arte {
                    Image(uiImage: arte).resizable().scaledToFit().frame(maxWidth: 180, maxHeight: 240)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .shadow(color: .black.opacity(0.5), radius: 24, y: 12)
                }
                Text(nombre).font(.title2.weight(.bold)).foregroundStyle(Color(MarcaOrbital.papel)).multilineTextAlignment(.center)
                Text(Textos.preparando).font(.subheadline).foregroundStyle(Color(MarcaOrbital.papel, 0.6))
                GeometryReader { box in
                    Capsule().fill(Color(MarcaOrbital.papel, 0.15))
                        .overlay(alignment: .leading) { Capsule().fill(Color(MarcaOrbital.luna)).frame(width: box.size.width * avance) }
                }
                .frame(width: 160, height: 4)
            }
            .padding(32)
        }
        .onAppear { withAnimation(.easeOut(duration: 8)) { avance = 0.95 } }
        .accessibilityElement(children: .combine)
    }

    /// La app de consola: lo pone encima de todo al tomar el pedido; `quitar()` cuando el juego ya se ve.
    @MainActor private static var ventana: UIWindow?

    @MainActor public static func mostrar(nombre: String, motor: String) {
        guard ventana == nil, let escena = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first else { return }
        let arte = Buzon.arte(motor: motor).flatMap(UIImage.init(data:))
        let v = UIWindow(windowScene: escena)
        v.windowLevel = .alert + 1
        v.rootViewController = UIHostingController(rootView: TelonOrbital(nombre: nombre, arte: arte))
        v.isHidden = false
        ventana = v
        // Nunca tapa para siempre: si el juego no avisa que arrancó, se va solo (la regla de Orbital: un juego nunca deja
        // la pantalla negra esperando, tampoco un telón).
        DispatchQueue.main.asyncAfter(deadline: .now() + 25) { quitar() }
    }

    @MainActor public static func quitar() {
        guard let v = ventana else { return }
        UIView.animate(withDuration: 0.25, animations: { v.alpha = 0 }) { _ in v.isHidden = true; ventana = nil }
    }
}
#endif

/// Los textos del telón y de la pausa, en el idioma del iPhone (las apps de consola no tienen el catálogo de Orbital).
enum Textos {
    static var ingles: Bool { (Locale.preferredLanguages.first ?? "es").hasPrefix("en") }
    static var preparando: String { ingles ? "Getting ready…" : "Preparando…" }
    static func enPausa(_ juego: String) -> String { ingles ? "\(juego) · paused" : "\(juego) · en pausa" }
    static var seguir: String { ingles ? "Resume" : "Seguir" }
    static var cerrar: String { ingles ? "Close and keep playing" : "Cerrar y seguir jugando" }
    static var volver: String { ingles ? "Back to Orbital" : "Volver a Orbital" }
    static var volverDetalle: String { ingles ? "Your progress goes to the TV" : "Tu avance va a la TV" }
    static var guardarMomento: String { ingles ? "Save this moment" : "Guardar este momento" }
    static var botones: String { ingles ? "Buttons" : "Botones" }
    static var sonido: String { ingles ? "Sound" : "Sonido" }
    /// La tecla que abre el menú completo de la app (lo propio de esa consola).
    static func masDeLaConsola(_ consola: String) -> String { ingles ? "More \(consola)" : "Más de \(consola)" }
}

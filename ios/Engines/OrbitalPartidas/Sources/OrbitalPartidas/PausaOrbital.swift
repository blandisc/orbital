#if canImport(UIKit)
import SwiftUI
import UIKit

/// IJ-A (Fernando, 3 dic 2026): la misma pausa de Orbital en todas las apps de consola, igual a la de los juegos que se
/// juegan dentro (`GamePause` de Orbital): «Seguir» grande arriba, las teclas de un toque y «Volver a Orbital» abajo, en
/// vidrio oscuro. Cada app la abre desde su propio botón de menú y dice qué teclas tiene su motor.
public struct TeclaDePausa: Identifiable {
    public let id: String
    public let nombre: String
    public let simbolo: String
    public var activa: Bool
    /// Una tecla que se prende y se apaga (Sonido, Botones): la pausa cambia su aspecto al tocarla, sin cerrarse.
    public let alterna: Bool
    /// El símbolo cuando está apagada, si cambia (Sonido).
    public let simboloApagada: String?
    public let accion: () -> Void

    public init(_ id: String, nombre: String, simbolo: String, activa: Bool = false, alterna: Bool = false,
                simboloApagada: String? = nil, accion: @escaping () -> Void) {
        self.id = id; self.nombre = nombre; self.simbolo = simbolo; self.activa = activa; self.alterna = alterna
        self.simboloApagada = simboloApagada; self.accion = accion
    }

    /// Las de siempre, con el nombre de Orbital: así todas las apps dicen lo mismo.
    public static func guardarMomento(_ accion: @escaping () -> Void) -> TeclaDePausa {
        TeclaDePausa("momento", nombre: Textos.guardarMomento, simbolo: "bookmark", accion: accion)
    }
    public static func botones(prendidos: Bool, _ accion: @escaping () -> Void) -> TeclaDePausa {
        TeclaDePausa("botones", nombre: Textos.botones, simbolo: "circle.grid.cross", activa: prendidos, alterna: true, accion: accion)
    }
    public static func sonido(prendido: Bool, _ accion: @escaping () -> Void) -> TeclaDePausa {
        TeclaDePausa("sonido", nombre: Textos.sonido, simbolo: "speaker.wave.2.fill", activa: prendido, alterna: true,
                     simboloApagada: "speaker.slash.fill", accion: accion)
    }
}

public struct PausaOrbital: View {
    let juego: String
    let teclas: [TeclaDePausa]
    let seguir: () -> Void
    let volver: () -> Void
    /// La app de verdad congela el juego mientras está abierta. Si no puede (DukeX), el título no dice «en pausa».
    let congela: Bool
    /// Las teclas que se alternaron desde que se abrió la pausa.
    @State private var cambiadas: Set<String> = []

    public init(juego: String, teclas: [TeclaDePausa], congela: Bool = true, seguir: @escaping () -> Void,
                volver: @escaping () -> Void) {
        self.juego = juego; self.teclas = teclas; self.congela = congela; self.seguir = seguir; self.volver = volver
    }

    public var body: some View {
        ZStack(alignment: .bottom) {
            // Tocar el juego congelado cierra la pausa y sigue, como en Orbital.
            Color.black.opacity(0.35).ignoresSafeArea().onTapGesture(perform: seguir)
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text(congela ? Textos.enPausa(juego) : juego).font(.title3.weight(.semibold)).lineLimit(2)
                    Spacer(minLength: 0)
                    Button(action: seguir) { Image(systemName: "xmark").font(.body.weight(.semibold)).frame(width: 44, height: 44) }
                        .background(Circle().fill(Color(MarcaOrbital.tecla))).accessibilityLabel(Textos.cerrar)
                }
                Button(action: seguir) {
                    Label(Textos.seguir, systemImage: "play.fill").font(.title3.weight(.semibold))
                        .frame(maxWidth: .infinity, minHeight: MarcaOrbital.altoSeguir)
                        .foregroundStyle(Color(MarcaOrbital.fondo))
                        .background(Capsule().fill(Color(MarcaOrbital.papel)))
                }
                .accessibilityIdentifier("pausa-seguir")
                if !teclas.isEmpty {
                    HStack(spacing: 12) {
                        ForEach(teclas) { tecla in
                            let activa = tecla.alterna ? tecla.activa != cambiadas.contains(tecla.id) : tecla.activa
                            Button {
                                if tecla.alterna { cambiadas.formSymmetricDifference([tecla.id]) }
                                tecla.accion()
                            } label: {
                                VStack(spacing: 6) {
                                    Image(systemName: activa ? tecla.simbolo : tecla.simboloApagada ?? tecla.simbolo).font(.title3)
                                    Text(tecla.nombre).font(.footnote).lineLimit(2).multilineTextAlignment(.center)
                                }
                                .frame(maxWidth: .infinity, minHeight: 72)
                                .background(RoundedRectangle(cornerRadius: MarcaOrbital.radioTecla, style: .continuous)
                                    .fill(Color(MarcaOrbital.tecla, activa ? 1 : 0.6)))
                            }
                            .accessibilityAddTraits(activa ? .isSelected : [])
                            .accessibilityIdentifier("pausa-\(tecla.id)")
                        }
                    }
                }
                Button(action: volver) {
                    HStack(spacing: 14) {
                        Image(systemName: "arrow.uturn.backward").font(.title3)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(Textos.volver).font(.body.weight(.semibold))
                            Text(Textos.volverDetalle).font(.footnote).foregroundStyle(Color(MarcaOrbital.papel, 0.6))
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(14)
                    .background(RoundedRectangle(cornerRadius: MarcaOrbital.radioTecla, style: .continuous).fill(Color(MarcaOrbital.tecla, 0.6)))
                }
                .accessibilityIdentifier("pausa-volver")
            }
            .buttonStyle(.plain)
            .foregroundStyle(Color(MarcaOrbital.papel))
            .padding(20)
            .background(RoundedRectangle(cornerRadius: 28, style: .continuous).fill(Color(MarcaOrbital.fondo, 0.94)).ignoresSafeArea(edges: .bottom))
            .frame(maxWidth: 520)
            .padding(.horizontal, 8)
        }
        .environment(\.colorScheme, .dark)
    }

    // MARK: Para las apps de UIKit

    @MainActor private static weak var abierta: UIViewController?

    /// La app la abre desde su botón de menú (ya con el juego en pausa). `seguir` y `volver` cierran la pausa solos antes de
    /// llamar a la app.
    @MainActor public static func presentar(sobre base: UIViewController, juego: String, teclas: [TeclaDePausa],
                                            congela: Bool = true, seguir: @escaping () -> Void, volver: @escaping () -> Void) {
        guard abierta == nil else { return }
        var cerrar: () -> Void = {}
        // Las teclas no cierran la pausa (Sonido se prende y se apaga ahí mismo); la que lleva a otra pantalla la cierra con
        // `cerrarAbierta()`.
        let vista = PausaOrbital(juego: juego, teclas: teclas, congela: congela, seguir: { cerrar(); seguir() },
                                 volver: { cerrar(); volver() })
        let host = UIHostingController(rootView: vista)
        host.view.backgroundColor = .clear
        host.modalPresentationStyle = .overFullScreen
        host.modalTransitionStyle = .crossDissolve
        cerrar = { [weak host] in host?.dismiss(animated: true) }
        var arriba = base
        while let siguiente = arriba.presentedViewController { arriba = siguiente }
        arriba.present(host, animated: true)
        abierta = host
    }

    /// Cierra la pausa abierta con `presentar` sin seguir ni volver (para una tecla que abre otra pantalla de la app).
    @MainActor public static func cerrarAbierta() { abierta?.dismiss(animated: true) }

    /// Volver a Orbital desde cualquier app: abre `orbital-ios://`, la dirección de Orbital (la misma que usaban DukeX y MeloNX).
    /// Con `pausa`, Orbital te recibe con la pausa del juego que dejaste abierto (`orbital-ios://pausa`): seguir jugando
    /// está a un toque. Lo usan el botón de inicio del mando y el botón casi invisible (`BotonOrbital`).
    @MainActor public static func abrirOrbital(pausa: Bool = false) {
        guard let url = URL(string: pausa ? DireccionDePausa.para(juego: Buzon.enCurso) : "orbital-ios://") else { return }
        UIApplication.shared.open(url)
    }

    /// La dirección con la que Orbital abre la pausa del juego que está en la app de consola.
    public static let direccionDePausa = DireccionDePausa.base
}
#endif


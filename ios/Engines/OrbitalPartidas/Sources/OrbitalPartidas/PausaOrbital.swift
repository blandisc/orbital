#if canImport(UIKit)
import SwiftUI
import UIKit

/// IJ-A (Fernando, 3 dic 2026) y PU-A (14 dic 2026): la misma pausa de Orbital en todas las apps de consola, igual a la de
/// los juegos que se juegan dentro (`GamePause` de Orbital) y del mismo plan (`PlanDePausa`). Cada app la abre desde su propio
/// botón de menú y dice qué teclas tiene su motor («Más de Xbox» es una tecla más, con su ícono).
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
    /// PZM-A: la línea de tu partida bajo el nombre («Se guarda al salir»); nil si la app no la sabe.
    let linea: String?
    let seguir: () -> Void
    let volver: () -> Void
    /// La app de verdad congela el juego mientras está abierta (DukeX no puede). El título es solo el nombre del juego (PP-1).
    let congela: Bool
    /// Las teclas que se alternaron desde que se abrió la pausa.
    @State private var cambiadas: Set<String> = []
    @Environment(\.verticalSizeClass) private var alto
    @Environment(\.dynamicTypeSize) private var letra

    public init(juego: String, teclas: [TeclaDePausa], linea: String? = nil, congela: Bool = true, seguir: @escaping () -> Void,
                volver: @escaping () -> Void) {
        self.juego = juego; self.teclas = teclas; self.linea = linea; self.congela = congela; self.seguir = seguir; self.volver = volver
    }

    // PU-A (Fer, 14 dic 2026): la misma pausa que la de Orbital (`GamePause`), del mismo plan (`PlanDePausa`). PV-A («Como el
    // reproductor»): el juego a la vista, sin franja ni barra; el nombre arriba sobre un velo, cada tecla en su círculo de
    // vidrio con el nombre debajo, «Volver» y «Seguir» (vidrio con turquesa) en el rincón del pulgar; acostado (GameCube y Xbox
    // casi siempre), una columna angosta del lado contrario a la isla. Sin la ✕ ni el fondo casi negro.
    public var body: some View {
        GeometryReader { caja in
            let forma = PlanDePausa.forma(altoCompacto: alto == .compact && caja.size.width > caja.size.height, islaALaDerecha: islaALaDerecha)
            ZStack {
                // Tocar el juego sigue, como en Orbital.
                Color.clear.contentShape(Rectangle()).onTapGesture(perform: seguir).accessibilityHidden(true)
                velo(forma)
                switch forma {
                case .abajo: dePie
                case .lado(let izquierda): acostada(izquierda: izquierda, ancho: PlanDePausa.anchoDeLado(pantalla: caja.size.width))
                }
            }
        }
        .buttonStyle(.plain)
        .foregroundStyle(Color(MarcaOrbital.papel))
        .environment(\.colorScheme, .dark)
        .background { Button(Textos.cerrar, action: seguir).keyboardShortcut(.cancelAction).hidden() }
    }

    private var islaALaDerecha: Bool { Escena.actual?.interfaceOrientation == .landscapeLeft }
    private var aire: CGFloat { CGFloat(PlanDePausa.aire) }

    /// El velo para leer sobre un juego claro (el `ArtVeil` de Orbital): de pie, arriba suave y abajo firme; de lado, del
    /// lado de las teclas.
    @ViewBuilder private func velo(_ forma: PlanDePausa.Forma) -> some View {
        let arriba = Color(MarcaOrbital.fondoProfundo, PlanDePausa.veloArriba), abajo = Color(MarcaOrbital.fondoProfundo, PlanDePausa.veloAbajo)
        Group {
            switch forma {
            case .abajo:
                LinearGradient(stops: [.init(color: arriba, location: 0), .init(color: .clear, location: PlanDePausa.veloHasta),
                                       .init(color: .clear, location: PlanDePausa.veloDesde), .init(color: abajo, location: PlanDePausa.veloPleno),
                                       .init(color: abajo, location: 1)],
                               startPoint: .top, endPoint: .bottom)
            case .lado(let izquierda):
                LinearGradient(colors: [arriba, .clear], startPoint: izquierda ? .leading : .trailing, endPoint: izquierda ? .trailing : .leading)
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private var dePie: some View {
        VStack(alignment: .leading, spacing: aire) {
            cabeza.frame(maxWidth: .infinity, alignment: .leading)
            Spacer(minLength: 0)
            fila(lista: letra.isAccessibilitySize)
            acciones(deLado: false)
        }
        .padding(aire)
        .frame(maxWidth: PlanDePausa.anchoBarra, maxHeight: .infinity)
        .frame(maxWidth: .infinity)
    }

    private func acostada(izquierda: Bool, ancho: Double) -> some View {
        HStack(spacing: 0) {
            if !izquierda { Spacer(minLength: 0) }
            ScrollView {
                VStack(alignment: .leading, spacing: aire) {
                    cabeza
                    fila(lista: letra.isAccessibilitySize)
                    acciones(deLado: true)
                }
                .padding(aire)
            }
            .frame(width: ancho)
            if izquierda { Spacer(minLength: 0) }
        }
    }

    private var cabeza: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(juego).font(.title3.weight(.semibold)).lineLimit(2)
            if let linea { Text(linea).font(.footnote).foregroundStyle(Color(MarcaOrbital.papel, 0.7)) }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    /// Las teclas: cada una en su círculo de vidrio con el nombre debajo (prendida, en turquesa); con letra grande, en lista
    /// con el nombre al lado. Acostado caben tres por renglón.
    private func fila(lista: Bool) -> some View {
        let orden = lista ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(FlowDePausa(espacio: 8))
        return orden {
            ForEach(teclas) { tecla in
                let activa = tecla.alterna ? tecla.activa != cambiadas.contains(tecla.id) : tecla.activa
                Button {
                    if tecla.alterna { cambiadas.formSymmetricDifference([tecla.id]) }
                    tecla.accion()
                } label: {
                    let circulo = Image(systemName: activa ? tecla.simbolo : tecla.simboloApagada ?? tecla.simbolo)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(activa && tecla.alterna ? Color(MarcaOrbital.luna) : Color(MarcaOrbital.papel))
                        .frame(width: PlanDePausa.circulo, height: PlanDePausa.circulo)
                        .vidrioDePausa(Circle())
                    if lista {
                        HStack(spacing: 12) { circulo; Text(tecla.nombre).font(.subheadline); Spacer(minLength: 0) }
                    } else {
                        VStack(spacing: 4) { circulo; Text(tecla.nombre).font(.caption).lineLimit(2).multilineTextAlignment(.center) }
                            .frame(minWidth: PlanDePausa.circulo)
                    }
                }
                .contentShape(Rectangle())
                .accessibilityAddTraits(activa ? .isSelected : [])
                .accessibilityIdentifier("pausa-\(tecla.id)")
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    /// «Volver» (sale directo; de lado, solo su círculo) y «Seguir», ancho, de vidrio con turquesa, en el rincón del pulgar.
    private func acciones(deLado: Bool) -> some View {
        HStack(spacing: 8) {
            Button(action: volver) {
                Group {
                    if deLado {
                        Image(systemName: "arrow.uturn.backward").font(.body.weight(.semibold))
                            .frame(width: PlanDePausa.circulo, height: PlanDePausa.circulo).vidrioDePausa(Circle())
                    } else {
                        Label(Textos.volverCorto, systemImage: "arrow.uturn.backward").font(.body.weight(.semibold))
                            .padding(.horizontal, 16).frame(minHeight: PlanDePausa.altoSeguir).vidrioDePausa(Capsule())
                    }
                }
                .contentShape(Capsule())
            }
            .accessibilityLabel(Textos.volver)
            .accessibilityIdentifier("pausa-volver")
            Button(action: seguir) {
                Label(Textos.seguir, systemImage: "play.fill").font(.title3.weight(.semibold))
                    .frame(maxWidth: .infinity, minHeight: PlanDePausa.altoSeguir)
                    .vidrioDePausa(Capsule(), tinte: Color(MarcaOrbital.luna, PlanDePausa.turquesa))
                    .contentShape(Capsule())
            }
            .accessibilityIdentifier("pausa-seguir")
        }
    }

    // MARK: Para las apps de UIKit

    @MainActor private static weak var abierta: UIViewController?

    /// La app la abre desde su botón de menú (ya con el juego en pausa). `seguir` y `volver` cierran la pausa solos antes de
    /// llamar a la app.
    @MainActor public static func presentar(sobre base: UIViewController, juego: String, teclas: [TeclaDePausa], linea: String? = nil,
                                            congela: Bool = true, seguir: @escaping () -> Void, volver: @escaping () -> Void) {
        guard abierta == nil else { return }
        var cerrar: () -> Void = {}
        // Las teclas no cierran la pausa (Sonido se prende y se apaga ahí mismo); la que lleva a otra pantalla la cierra con
        // `cerrarAbierta()`.
        let vista = PausaOrbital(juego: juego, teclas: teclas, linea: linea, congela: congela, seguir: { cerrar(); seguir() },
                                 volver: { cerrar(); volver() })
        let host = UIHostingController(rootView: vista)
        host.view.backgroundColor = .clear
        host.modalPresentationStyle = .overFullScreen
        host.modalTransitionStyle = .crossDissolve
        cerrar = { [weak host] in MandoDePausa.soltar(); host?.dismiss(animated: true) }
        // PM-A: con mando, B cierra la pausa y sigue (al soltarla: el juego no la recibe).
        MandoDePausa.tomar { cerrar(); seguir() }
        var arriba = base
        while let siguiente = arriba.presentedViewController { arriba = siguiente }
        arriba.present(host, animated: true)
        abierta = host
    }

    /// Cierra la pausa abierta con `presentar` sin seguir ni volver (para una tecla que abre otra pantalla de la app).
    @MainActor public static func cerrarAbierta() { MandoDePausa.soltar(); abierta?.dismiss(animated: true) }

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

extension View {
    /// El vidrio de un control de la pausa (PV-A: el de los botones del reproductor de Orbital, oscuro por la escena), detrás
    /// del control y recortado a su forma: un tinte llega hasta la orilla, sin aro oscuro (la regla del ×2).
    @ViewBuilder func vidrioDePausa<Forma: Shape>(_ forma: Forma, tinte: Color? = nil) -> some View {
        if #available(iOS 26, *) {
            background {
                forma.fill(.clear)
                    .glassEffect(tinte.map { Glass.regular.tint($0).interactive() } ?? Glass.regular.interactive(), in: forma)
                    .clipShape(forma)
            }
        } else {
            background(forma.fill(tinte ?? Color(MarcaOrbital.tecla, 0.8)).background(forma.fill(.ultraThinMaterial)))
        }
    }
}

/// Las teclas en renglones: las que caben en el ancho, y el resto abajo (acostado, tres por renglón).
struct FlowDePausa: Layout {
    var espacio: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let filas = acomodar(ancho: proposal.width ?? .infinity, subviews: subviews)
        let alto = filas.map { $0.alto }.reduce(0, +) + espacio * CGFloat(max(filas.count - 1, 0))
        return CGSize(width: proposal.width ?? filas.map { $0.ancho }.max() ?? 0, height: alto)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for fila in acomodar(ancho: bounds.width, subviews: subviews) {
            var x = bounds.minX
            for i in fila.indices {
                let tam = subviews[i].sizeThatFits(.unspecified)
                subviews[i].place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(tam))
                x += tam.width + espacio
            }
            y += fila.alto + espacio
        }
    }

    private func acomodar(ancho: CGFloat, subviews: Subviews) -> [(indices: [Int], ancho: CGFloat, alto: CGFloat)] {
        var filas: [(indices: [Int], ancho: CGFloat, alto: CGFloat)] = []
        var actual: [Int] = [], x: CGFloat = 0, alto: CGFloat = 0
        for (i, vista) in subviews.enumerated() {
            let tam = vista.sizeThatFits(.unspecified)
            if !actual.isEmpty, x + espacio + tam.width > ancho {
                filas.append((actual, x, alto)); actual = []; x = 0; alto = 0
            }
            x += (actual.isEmpty ? 0 : espacio) + tam.width; alto = max(alto, tam.height); actual.append(i)
        }
        if !actual.isEmpty { filas.append((actual, x, alto)) }
        return filas
    }
}
#endif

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
    /// CL-C: el vidrio de las teclas y de «Volver», del color del juego (el que Orbital dejó en el pedido); nil, el de siempre.
    let tinte: Color?
    /// Las teclas que se alternaron desde que se abrió la pausa.
    @State private var cambiadas: Set<String> = []
    /// De pie, lo que se mide una vez (no en cada cuadro al deslizar): el marco de lo que se desliza en la pausa (`espacio`),
    /// el alto de su contenido, el del nombre y dónde empiezan los controles dentro del contenido.
    @State private var marcoDeslizable: CGRect = .zero
    @State private var altoContenido: CGFloat = 0
    @State private var altoCabeza: CGFloat = 0
    @State private var desdeControles: CGFloat = 0
    /// De pie, en la pausa: dónde acaba el nombre y dónde empiezan los controles (el velo va pegado a ellos). Si no cabe y se
    /// desliza, el velo va firme desde donde empieza lo que se desliza.
    private var finCabeza: CGFloat { marcoDeslizable.minY + altoCabeza }
    private var inicioControles: CGFloat {
        altoContenido > marcoDeslizable.height + 1 ? marcoDeslizable.minY : marcoDeslizable.minY + desdeControles
    }
    @Environment(\.verticalSizeClass) private var alto
    /// De qué lado quedó la isla; se vuelve a leer al girar (de un lado al otro el tamaño no cambia: la columna se quedaba
    /// junto a la isla, como en Orbital).
    @State private var islaALaDerecha = Self.leerIsla()
    /// El alto de «Volver» y «Seguir», que crece con la letra: con letra muy grande las dos siguen midiendo igual.
    @ScaledMetric(relativeTo: .subheadline) private var altoSeguir = PlanDePausa.altoSeguir
    @Environment(\.dynamicTypeSize) private var letra
    private var achicarCabeza: CGFloat { letra.isAccessibilitySize ? PlanDePausa.achicarNombre : 1 }

    public init(juego: String, teclas: [TeclaDePausa], linea: String? = nil, congela: Bool = true, tinte: [Double]? = Buzon.tinteEnCurso,
                seguir: @escaping () -> Void, volver: @escaping () -> Void) {
        self.juego = juego; self.teclas = teclas; self.linea = linea; self.congela = congela; self.seguir = seguir; self.volver = volver
        self.tinte = tinte.flatMap { $0.count == 4 ? Color(.sRGB, red: $0[0], green: $0[1], blue: $0[2], opacity: $0[3]) : nil }
    }

    // PU-A (Fer, 14 dic 2026): la misma pausa que la de Orbital (`GamePause`), del mismo plan (`PlanDePausa`). PV-A («Como el
    // reproductor»): el juego a la vista, sin franja ni barra; el nombre arriba sobre un velo, cada tecla en su círculo de
    // vidrio con el nombre debajo, «Volver» y «Seguir» (vidrio con turquesa) en el rincón del pulgar; acostado (GameCube y Xbox
    // casi siempre), una columna angosta del lado contrario a la isla. Sin la ✕ ni el fondo casi negro.
    public var body: some View {
        GeometryReader { caja in
            let forma = PlanDePausa.forma(altoCompacto: alto == .compact && caja.size.width > caja.size.height, islaALaDerecha: islaALaDerecha)
            let junta = PlanDePausa.juntaEnMas(letraGrande: letra.isAccessibilitySize, duoCerrado: Double(caja.size.height) <= PlanDePausa.altoCorto,
                                               forma: forma)
            let sueltas = PlanDePausa.sueltas(de: teclas.count, junta: junta)
            ZStack {
                // Tocar el juego sigue, como en Orbital.
                Color.clear.contentShape(Rectangle()).onTapGesture(perform: seguir).accessibilityHidden(true)
                switch forma {
                case .abajo: dePie(sueltas: sueltas)
                case .lado(let izquierda): acostada(izquierda: izquierda, ancho: PlanDePausa.anchoDeLado(pantalla: caja.size.width), sueltas: sueltas)
                }
            }
        }
        .buttonStyle(.plain)
        .foregroundStyle(Color(MarcaOrbital.papel))
        .environment(\.colorScheme, .dark)
        .background { Button(Textos.cerrar, action: seguir).keyboardShortcut(.cancelAction).hidden() }
        .onAppear { UIDevice.current.beginGeneratingDeviceOrientationNotifications() }
        .onDisappear { UIDevice.current.endGeneratingDeviceOrientationNotifications() }
        .onReceive(NotificationCenter.default.publisher(for: UIDevice.orientationDidChangeNotification)) { _ in
            Task { @MainActor in
                islaALaDerecha = Self.leerIsla()
                do { try await Task.sleep(for: PlanDePausa.asentarGiro) } catch { return }   // la pantalla termina de girar después del aviso
                islaALaDerecha = Self.leerIsla()
            }
        }
    }

    /// Donde se miden el nombre, los controles y el velo (no la ventana: no se relee en cada cuadro, como en Orbital).
    nonisolated private static let espacio = "pausa-orbital"
    /// De pie, el contenido de lo que se desliza: ahí se mide dónde empiezan los controles sin releerlo al deslizar.
    nonisolated private static let contenido = "pausa-orbital-contenido"
    /// El ícono de «Volver» en su círculo crece con la letra hasta aquí (como las barras de Orbital, `DS.chromeTypeMax`).
    nonisolated private static let letraDelCirculo = DynamicTypeSize.xxxLarge
    private static func leerIsla() -> Bool { Escena.actual?.interfaceOrientation == .landscapeLeft }
    private var aire: CGFloat { CGFloat(PlanDePausa.aire) }
    private var antes: CGFloat { CGFloat(PlanDePausa.veloAntes) }
    /// Acostado: lo que el velo se apaga más allá de la columna, el hueco hasta el juego (el mismo de Orbital).
    private var lado: CGFloat { CGFloat(PlanDePausa.veloLado) }

    /// El velo para leer sobre un juego claro (el `ArtVeil` de Orbital, con los mismos valores), pegado a lo que deja leer: de
    /// pie, suave bajo el nombre y firme desde `veloAntes` antes de los controles hasta abajo; acostado, del ancho de la columna
    /// y su margen.
    private func velo(_ forma: PlanDePausa.Forma) -> some View {
        let arriba = Color(MarcaOrbital.fondoProfundo, PlanDePausa.veloArriba), abajo = Color(MarcaOrbital.fondoProfundo, PlanDePausa.veloAbajo)
        return GeometryReader { caja in
            let marco = caja.frame(in: .named(Self.espacio))
            switch forma {
            case .abajo:
                ZStack {
                    LinearGradient(stops: [.init(color: arriba, location: 0), .init(color: .clear, location: parte(finCabeza + antes, en: marco))],
                                   startPoint: .top, endPoint: .bottom)
                    if inicioControles > 0 {
                        LinearGradient(stops: [.init(color: .clear, location: parte(inicioControles - antes, en: marco)),
                                               .init(color: abajo, location: parte(inicioControles, en: marco)), .init(color: abajo, location: 1)],
                                       startPoint: .top, endPoint: .bottom)
                    }
                }
            case .lado(let izquierda):
                let pleno = Double(max(marco.width - lado, 0) / max(marco.width, 1))
                LinearGradient(stops: [.init(color: abajo, location: 0), .init(color: abajo, location: pleno), .init(color: .clear, location: 1)],
                               startPoint: izquierda ? .leading : .trailing, endPoint: izquierda ? .trailing : .leading)
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// Dónde cae esta altura de la pantalla en el velo (0 arriba, 1 abajo).
    private func parte(_ y: CGFloat, en marco: CGRect) -> Double {
        Double(min(max((y - marco.minY) / max(marco.height, 1), 0), 1))
    }

    private func dePie(sueltas: Int) -> some View {
        VStack(alignment: .leading, spacing: aire) {
            // Lo que tocas nunca queda fuera: si no cabe (letra muy grande), lo de arriba se desliza y «Volver | Seguir» se
            // quedan fijos abajo, como en Orbital.
            // Un solo `ScrollView`, que solo se desliza si no cabe (no dos copias que se turnan, como en Orbital).
            ScrollView {
                VStack(alignment: .leading, spacing: aire) {
                    cabeza(deLado: false).frame(maxWidth: .infinity, alignment: .leading)
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { altoCabeza = $0 }
                    Spacer(minLength: 0)
                    fila(lista: letra.isAccessibilitySize, sueltas: sueltas)
                        .onGeometryChange(for: CGFloat.self) { $0.frame(in: .named(Self.contenido)).minY } action: { desdeControles = $0 }
                }
                .frame(minHeight: marcoDeslizable.height, alignment: .top)
                .coordinateSpace(name: Self.contenido)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { altoContenido = $0 }
            }
            .rebotaSoloSiNoCabe()
            .contentShape(Rectangle())   // atrapa el dedo en todo su ancho: deslizar en el hueco junto al texto reanudaba el juego
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(Self.espacio)) } action: { marcoDeslizable = $0 }
            acciones(deLado: false)
        }
        .padding(aire)
        .frame(maxWidth: PlanDePausa.anchoBarra, maxHeight: .infinity)
        .frame(maxWidth: .infinity)
        .background { velo(.abajo) }
        .coordinateSpace(name: Self.espacio)   // la de iOS 16 (las apps de consola aún la usan)
    }

    /// Acostado, como en Orbital (PZ-C): la columna de alto completo, el nombre y las teclas arriba y «Volver | Seguir» abajo,
    /// en el rincón del pulgar; si no cabe (letra grande), solo lo de arriba se desliza y «Volver | Seguir» se quedan fijos.
    private func acostada(izquierda: Bool, ancho: Double, sueltas: Int) -> some View {
        let arriba = VStack(alignment: .leading, spacing: aire) {
            cabeza(deLado: true)
            fila(lista: letra.isAccessibilitySize, sueltas: sueltas)
        }
        let columna = VStack(alignment: .leading, spacing: aire) {
            ScrollView { arriba.frame(maxWidth: .infinity, alignment: .leading) }
                .rebotaSoloSiNoCabe().contentShape(Rectangle())   // atrapa el dedo en todo su ancho: deslizar en el hueco junto al texto reanudaba el juego
            acciones(deLado: true)
        }
        .padding(aire)
        return HStack(spacing: 0) {
            if !izquierda { Spacer(minLength: 0) }
            columna
            .frame(width: ancho)
            .frame(maxHeight: .infinity)
            .background { velo(.lado(izquierda: izquierda)).padding(izquierda ? .trailing : .leading, -lado) }
            if izquierda { Spacer(minLength: 0) }
        }
    }

    /// El nombre y la línea de tu partida, con la letra de Orbital (de lado, más chica).
    private func cabeza(deLado: Bool) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            // Con letra muy grande se achican antes de partirse letra por letra (como en Orbital).
            Text(juego).font(deLado ? .subheadline.weight(.semibold) : .headline).lineLimit(2).minimumScaleFactor(achicarCabeza)
            if let linea { Text(linea).font(.footnote).foregroundStyle(Color(MarcaOrbital.papel, 0.7)).lineLimit(letra.isAccessibilitySize ? 2 : nil).minimumScaleFactor(achicarCabeza) }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    private func activa(_ tecla: TeclaDePausa) -> Bool { tecla.alterna ? tecla.activa != cambiadas.contains(tecla.id) : tecla.activa }

    private func tocar(_ tecla: TeclaDePausa) {
        if tecla.alterna { cambiadas.formSymmetricDifference([tecla.id]) }
        tecla.accion()
    }

    /// Las teclas: cada una en su círculo de vidrio con el nombre debajo (prendida, en turquesa), en columnas iguales; las que
    /// no van sueltas, en «Más» (`PlanDePausa.juntaEnMas`, como en Orbital). Con letra grande, en lista con el nombre al lado.
    private func fila(lista: Bool, sueltas: Int) -> some View {
        let orden = lista ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(FlowDePausa(espacio: 8))
        let juntas = Array(teclas.dropFirst(sueltas))
        return orden {
            ForEach(teclas.prefix(sueltas)) { tecla in
                Button { tocar(tecla) } label: {
                    etiqueta(nombre: tecla.nombre, simbolo: activa(tecla) ? tecla.simbolo : tecla.simboloApagada ?? tecla.simbolo,
                             prendida: activa(tecla) && tecla.alterna, lista: lista)
                }
                .contentShape(Rectangle())
                .accessibilityLabel(Text(tecla.nombre))   // el nombre, no el ícono
                .accessibilityAddTraits(activa(tecla) ? .isSelected : [])
                .accessibilityIdentifier("pausa-\(tecla.id)")
            }
            if !juntas.isEmpty {
                Menu {
                    ForEach(juntas) { tecla in
                        if tecla.alterna {
                            // Sonido y Botones también en «Más» dicen si están prendidos (con su palomita, y VoiceOver lo dice).
                            Toggle(isOn: Binding(get: { activa(tecla) }, set: { _ in tocar(tecla) })) {
                                Label(tecla.nombre, systemImage: activa(tecla) ? tecla.simbolo : tecla.simboloApagada ?? tecla.simbolo)
                            }
                        } else {
                            Button { tocar(tecla) } label: { Label(tecla.nombre, systemImage: tecla.simbolo) }
                        }
                    }
                } label: {
                    etiqueta(nombre: Textos.mas, simbolo: "ellipsis", prendida: false, lista: lista)
                }
                .accessibilityLabel(Text(Textos.mas))
                .accessibilityIdentifier("pausa-mas")
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func etiqueta(nombre: String, simbolo: String, prendida: Bool, lista: Bool) -> some View {
        // La letra de los círculos del reproductor de Orbital (`PlayerCircleGlyph`: subheadline seminegrita).
        let circulo = Image(systemName: simbolo)
            .font(.subheadline.weight(.semibold))
            .dynamicTypeSize(...Self.letraDelCirculo)   // con letra muy grande, el ícono no se sale de su círculo (como en Orbital)
            .foregroundStyle(prendida ? Color(MarcaOrbital.luna) : Color(MarcaOrbital.papel))
            .frame(width: PlanDePausa.circulo, height: PlanDePausa.circulo)
            .vidrioDePausa(Circle(), tinte: tinte)
        return Group {
            if lista {
                HStack(spacing: 12) {   // «Sonido» y compañía en un renglón que se achica: se partían letra por letra
                    circulo; Text(nombre).font(.subheadline).lineLimit(1).minimumScaleFactor(PlanDePausa.achicarNombre); Spacer(minLength: 0)
                }
            } else {
                VStack(spacing: 4) { circulo; Text(nombre).font(.caption).lineLimit(2).multilineTextAlignment(.center) }
                    .frame(minWidth: PlanDePausa.circulo)
            }
        }
    }

    /// «Volver» (sale directo; de lado, solo su círculo, del alto de «Seguir») y «Seguir», ancho, de vidrio con el turquesa de
    /// `PlanDePausa.tinteSeguir`, en el rincón del pulgar. Las dos con la misma letra: la jerarquía la da el turquesa.
    private func acciones(deLado: Bool) -> some View {
        // Con letra muy grande, de pie, «Volver» encima de «Seguir», los dos a todo lo ancho (como en Orbital): lado a lado no
        // cabía. Acostada (AX1-B, Fer, 14 dic 2026), «Volver» en su círculo junto a «Seguir», en un renglón.
        let grande = letra.isAccessibilitySize, apiladas = grande && !deLado, alto = grande ? PlanDePausa.altoSeguir : altoSeguir
        let orden = apiladas ? AnyLayout(VStackLayout(spacing: 8)) : AnyLayout(HStackLayout(spacing: 8))
        return orden {
            Button(action: volver) {
                Group {
                    if deLado {   // acostada, también con letra muy grande (AX1-B)
                        Image(systemName: "arrow.uturn.backward").font(.subheadline.weight(.semibold))
                            .dynamicTypeSize(...Self.letraDelCirculo)   // con letra muy grande, el ícono cabe en su círculo
                            .frame(width: alto, height: alto).vidrioDePausa(Circle(), tinte: tinte)
                    } else {
                        Label(Textos.volverCorto, systemImage: "arrow.uturn.backward").font(.subheadline.weight(.semibold))
                            .lineLimit(1).minimumScaleFactor(PlanDePausa.achicar).labelStyle(EtiquetaDeAccion(soloPalabra: grande))
                            .padding(.horizontal, 16).padding(.vertical, apiladas ? 8 : 0)
                            .frame(maxWidth: apiladas ? .infinity : nil, minHeight: alto).vidrioDePausa(Capsule(), tinte: tinte)
                    }
                }
                .contentShape(Capsule())
            }
            .accessibilityLabel(Textos.volver)
            .accessibilityIdentifier("pausa-volver")
            Button(action: seguir) {
                let t = PlanDePausa.tinteSeguir
                Label(Textos.seguir, systemImage: "play.fill").font(.subheadline.weight(.semibold))
                    .lineLimit(1).minimumScaleFactor(grande ? PlanDePausa.achicarSeguir : PlanDePausa.achicar)   // con letra muy grande se partía letra por letra, y luego quedaba «Se…»
                    .labelStyle(EtiquetaDeAccion(soloPalabra: grande))
                    .padding(.horizontal, 16)   // con letra muy grande, la palabra no toca la orilla de la cápsula
                    .padding(.vertical, apiladas ? 8 : 0)
                    .frame(maxWidth: .infinity, minHeight: alto)
                    .vidrioDePausa(Capsule(), tinte: Color(.sRGB, red: t.r, green: t.g, blue: t.b, opacity: t.a))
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
        let vista = PausaOrbital(juego: juego, teclas: teclas, linea: linea, congela: congela, tinte: Buzon.tinteEnCurso, seguir: { cerrar(); seguir() },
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
    /// Lo de arriba de la pausa solo se mueve si no cabe (en iOS 16.0–16.3 siempre rebota un poco).
    @ViewBuilder func rebotaSoloSiNoCabe() -> some View {
        if #available(iOS 16.4, *) { scrollBounceBehavior(.basedOnSize) } else { self }
    }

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
            background(forma.fill(tinte ?? Color(MarcaOrbital.tecla, PlanDePausa.veloAbajo)))
        }
    }
}

/// «Volver» y «Seguir»: con letra muy grande, solo la palabra (el ícono, del tamaño de la letra, no dejaba lugar y la cortaba).
struct EtiquetaDeAccion: LabelStyle {
    let soloPalabra: Bool
    func makeBody(configuration: Configuration) -> some View {
        if soloPalabra { configuration.title } else { Label { configuration.title } icon: { configuration.icon } }
    }
}

/// Las teclas en columnas iguales (los centros quedan parejos aunque un nombre sea más largo, como en Orbital): todas en un
/// renglón mientras quepan con su celda mínima, el nombre partido en dos dentro de su celda, y el resto abajo.
struct FlowDePausa: Layout {
    var espacio: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let (n, celda) = columnas(ancho: proposal.width, subviews: subviews)
        let altos = renglones(n: n, celda: celda, subviews: subviews)
        return CGSize(width: proposal.width ?? (celda * CGFloat(n) + espacio * CGFloat(max(n - 1, 0))),
                      height: altos.reduce(0, +) + espacio * CGFloat(max(altos.count - 1, 0)))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let (n, celda) = columnas(ancho: bounds.width, subviews: subviews)
        let altos = renglones(n: n, celda: celda, subviews: subviews)
        let centros = PlanDePausa.centros(cuantas: n, celda: Double(celda), espacio: Double(espacio))
        var y = bounds.minY
        for (r, alto) in altos.enumerated() {
            for c in 0 ..< n where r * n + c < subviews.count {
                let x = bounds.minX + CGFloat(centros[c])
                subviews[r * n + c].place(at: CGPoint(x: x, y: y), anchor: .top, proposal: ProposedViewSize(width: celda, height: nil))
            }
            y += alto + espacio
        }
    }

    /// Cuántas columnas caben con la celda mínima y lo ancho de cada una (el ancho se reparte parejo).
    func columnas(ancho: CGFloat?, subviews: Subviews) -> (Int, CGFloat) {
        let c = PlanDePausa.columnas(ancho: ancho.map(Double.init), cuantas: subviews.count, espacio: Double(espacio))
        return (c.cuantas, CGFloat(c.celda))
    }

    /// El alto de cada renglón, medido en el ancho de su celda (con el nombre partido, no en una línea: si no, se encimaba).
    private func renglones(n: Int, celda: CGFloat, subviews: Subviews) -> [CGFloat] {
        stride(from: 0, to: subviews.count, by: n).map { inicio in
            subviews[inicio ..< min(inicio + n, subviews.count)].map { $0.sizeThatFits(ProposedViewSize(width: celda, height: nil)).height }.max() ?? 0
        }
    }
}
#endif

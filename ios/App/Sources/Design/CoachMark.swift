import SwiftUI
import OrbitalModels
import OrbitalCore

/// Los avisos sobre la pantalla (F3, Fernando, 3 nov 2026), la primera vez que entras a algo propio de Orbital. Dos formas:
/// con foco (el velo oscurece todo menos el botón señalado, un anillo se dibuja una vez y no late, y la burbuja sube junto
/// a él) para «Ver» en la ficha y la búsqueda avanzada; y el aviso chico, sin oscurecer, abajo, sobre la barra de pestañas. Cada uno
/// dice qué hace, lleva «Ver la lección» (la de esa función en «Aprende», si tiene) y se cierra con «Entendido»; «Saltar avisos» los
/// apaga todos. VoiceOver lo anuncia y se cierra con el gesto de escape. Recibe sus datos: no lee el estado de la app.
struct CoachContent: Equatable {
    let id: String
    let title: LocalizedStringKey
    let detail: LocalizedStringKey
    /// Con foco (oscurece todo menos `id`) o aviso chico.
    let spotlight: Bool
    /// La escena en miniatura con su dedo fantasma (la misma de su historia, en chico).
    var scene: LearnStory.Scene?

    static func == (a: CoachContent, b: CoachContent) -> Bool { a.id == b.id && a.spotlight == b.spotlight }
}

/// Dónde está lo que señala el aviso a la vista, en coordenadas de la ventana. Lo escribe solo lo señalado y solo mientras su
/// aviso está a la vista. Antes era una preferencia (`anchorPreference`) que la raíz juntaba de toda la pantalla: al deslizar
/// Explorar, SwiftUI la recorría en cada fila nueva aunque no hubiera ningún aviso (lo más pesado al deslizar; Fer, 11 dic
/// 2026: «le das scroll para abajo y se atora»).
@MainActor @Observable final class CoachTarget {
    static let shared = CoachTarget()
    var frame: CGRect?
}

extension EnvironmentValues {
    /// El aviso con foco que está a la vista (su id): solo lo que él señala dice dónde está.
    @Entry var coachShowing: String?
}

/// Dice dónde está lo que señala el aviso `id`, solo mientras ese aviso está a la vista.
private struct CoachAnchor: ViewModifier {
    let id: String
    @Environment(\.coachShowing) private var showing

    func body(content: Content) -> some View {
        content.onGeometryChange(for: CGRect?.self) { [on = showing == id] g in on ? g.frame(in: .global) : nil } action: { frame in
            if let frame { CoachTarget.shared.frame = frame }
        }
    }
}

extension View {
    /// Marca lo que señala el aviso `id`.
    func coachAnchor(_ id: String) -> some View { modifier(CoachAnchor(id: id)) }

    /// Pone encima de la pantalla el aviso `coach` (nil: ninguno).
    func coachHost(_ coach: CoachContent?, story: (() -> Void)?, done: @escaping () -> Void, skipAll: @escaping () -> Void) -> some View {
        environment(\.coachShowing, coach?.id)
            .overlay {
                if let coach {
                    GeometryReader { geo in
                        let origin = geo.frame(in: .global).origin
                        CoachOverlay(coach: coach, target: CoachTarget.shared.frame.map { $0.offsetBy(dx: -origin.x, dy: -origin.y) },
                                     size: geo.size, insets: geo.safeAreaInsets, story: story, done: done, skipAll: skipAll)
                    }
                }
            }
            .onChange(of: coach?.id) { CoachTarget.shared.frame = nil }   // otro aviso: lo señalado lo vuelve a decir
    }
}

struct CoachOverlay: View {
    let coach: CoachContent
    let target: CGRect?
    let size: CGSize
    /// El velo llega bajo la hora y las barras (`ignoresSafeArea`): su hueco se corre esto para caer sobre el botón.
    var insets = EdgeInsets()
    let story: (() -> Void)?
    let done: () -> Void
    let skipAll: () -> Void
    @State private var shown = false
    @State private var bubbleHeight: CGFloat = 0
    /// VoiceOver va al título del aviso al salir: antes no decía nada (un anuncio vacío) y el aviso quedaba visto sin oírse.
    @AccessibilityFocusState private var voiceOverOnTitle: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let hole = target?.insetBy(dx: -DS.Coach.hole, dy: -DS.Coach.hole)
        ZStack(alignment: .topLeading) {
            if coach.spotlight, let hole {
                // El velo con el hueco del botón; tocar el velo cierra (como «Entendido»).
                Rectangle().fill(DS.backdropDeep.opacity(DS.Coach.veil))
                    // Fer, 4 nov: «Ver» salía oscurecido y la búsqueda avanzada cortada: el hueco quedaba arriba por lo que mide la barra.
                    .reverseMask { RoundedRectangle(cornerRadius: DS.Radius.lg, style: .continuous).frame(width: hole.width, height: hole.height)
                        .position(x: hole.midX + insets.leading, y: hole.midY + insets.top) }
                    .ignoresSafeArea()
                    .onTapGesture(perform: done)
                    .accessibilityHidden(true)
                RoundedRectangle(cornerRadius: DS.Radius.lg, style: .continuous)
                    .trim(from: 0, to: shown || reduceMotion ? 1 : 0)
                    .stroke(DS.fresh, lineWidth: DS.Coach.ring)
                    .frame(width: hole.width, height: hole.height).position(x: hole.midX, y: hole.midY)
                    .accessibilityHidden(true)
            }
            bubble
                .frame(maxWidth: min(DS.Coach.bubble, size.width - 2 * DS.Space.gutter))
                .onGeometryChange(for: CGFloat.self, of: \.size.height) { bubbleHeight = $0 }
                .position(x: size.width / 2, y: bubbleY(hole))
                .offset(y: shown || reduceMotion ? 0 : DS.Space.s2)
                .opacity(shown || reduceMotion ? 1 : 0)
        }
        .task {
            withAnimation(DS.Motion.enter(reduceMotion)) { shown = true }
            _ = await Task.nap(for: DS.Motion.tabSettle)   // que la burbuja ya esté en su lugar
            voiceOverOnTitle = true
        }
    }

    /// Debajo de lo señalado si cabe; si no, arriba; si tampoco, abajo de la pantalla. El aviso chico va abajo, sobre la barra
    /// de pestañas: arriba tapaba el título y la hora (4 nov). Se acomoda por su alto real, no por un número fijo.
    private func bubbleY(_ hole: CGRect?) -> CGFloat {
        let half = bubbleHeight / 2, gap = DS.Space.s4
        let bottom = size.height - gap - half
        guard let hole else { return bottom }
        if hole.maxY + gap + bubbleHeight <= size.height - gap { return hole.maxY + gap + half }
        if hole.minY - gap - bubbleHeight >= gap { return hole.minY - gap - half }
        return bottom
    }

    private var bubble: some View {
        VStack(alignment: .leading, spacing: DS.Space.s2) {
            // En pantallas chicas (el SE), sin miniatura: con ella la burbuja tapaba lo señalado o el texto (Fer, 4 nov).
            if let scene = coach.scene, size.height + insets.top + insets.bottom >= DS.Coach.roomForScene {
                // La escena se arma a su tamaño de la historia y se encoge entera (antes se apretaba a 130 y cortaba sus textos).
                StorySceneView(scene: scene, tint: DS.ListTint.spark)
                    .frame(width: DS.Scene.maxHeight * DS.Scene.phoneAspect, height: DS.Scene.maxHeight)
                    .scaleEffect(DS.Coach.scene / DS.Scene.maxHeight)
                    .frame(width: DS.Coach.scene * DS.Scene.phoneAspect, height: DS.Coach.scene)
                    .frame(maxWidth: .infinity)
                    .accessibilityHidden(true)
            }
            Text(coach.title).recipe(.cardTitle, color: DS.text).fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader).accessibilityFocused($voiceOverOnTitle)
            Text(coach.detail).recipe(.secondary, color: DS.textMuted).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: DS.Space.s2) {
                if let story {
                    Button("Ver la lección", action: story).buttonStyle(.borderless).foregroundStyle(DS.eyebrow)
                        .accessibilityIdentifier("coach-story")
                }
                Spacer(minLength: 0)
                Button("Entendido", action: done).dsPrimaryButton(size: .small)
                    .accessibilityIdentifier("coach-done")
            }
            Button(action: skipAll) { Text("Saltar avisos").recipe(.footnote, color: DS.textMuted) }.buttonStyle(.borderless)
                .accessibilityIdentifier("coach-skip-all")
        }
        .padding(DS.Space.s4)
        .dsCard(.card)
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(coach.spotlight ? .isModal : [])   // con velo, lo de atrás no se alcanza (como con el dedo)
        .accessibilityAction(.escape, done)
        .accessibilityIdentifier("coach-\(coach.id)")
    }
}

private extension View {
    /// Lo de `mask` queda transparente (el hueco del foco).
    func reverseMask<Mask: View>(@ViewBuilder _ mask: () -> Mask) -> some View {
        self.mask { Rectangle().overlay { mask().blendMode(.destinationOut) }.compositingGroup() }
    }
}

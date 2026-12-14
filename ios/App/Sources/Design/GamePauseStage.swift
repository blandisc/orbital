import OrbitalPartidas
import SwiftUI

// PZ-C · PZH-1 (Fer, 14 dic 2026: «Vamos con tu sugerencia, solamente pule el que es acostado»): dónde va la pausa de un
// juego. El juego se queda a la vista (sin la tarjeta que lo tapaba): la pausa son dos piezas de vidrio oscuro, la franja de
// arriba y la barra de abajo; acostado, una barra angosta a un lado, contrario a la isla, y el juego grande del otro. Las
// medidas y las decisiones son las de `PlanDePausa` (OrbitalPartidas), las mismas que sigue `PausaOrbital` en las apps de
// GameCube y Xbox (PU-A).

/// Cómo va la pausa en esta pantalla: abajo o de lado, y lo ancho de la barra de lado.
struct GamePauseLayout: Equatable {
    var form: PlanDePausa.Forma = .abajo
    var sideWidth: CGFloat = DS.Games.pauseSide
    /// Pantalla baja (el Duo cerrado, 466 × 678; el SE): no caben cinco teclas con su nombre y la barra tapa medio juego, así que lo
    /// de vez en cuando va en «Más».
    var tight = false
}

extension EnvironmentValues {
    @Entry var gamePauseLayout = GamePauseLayout()
    /// El color del juego (su arte): tiñe el vidrio desde la orilla de adentro (11 dic 2026, Fer: «un poquito más de color»).
    @Entry var gamePauseAccent: Color = DS.brandMoon
}

/// Dónde quedó la pausa (abajo, a la izquierda o a la derecha) y, de pie, hasta dónde baja su franja de arriba: los avisos
/// del juego van debajo de la franja y arriba de la barra, nunca bajo el vidrio.
struct GamePauseSpot: Equatable {
    var form: PlanDePausa.Forma = .abajo
    var below: CGFloat = 0
}

struct GamePauseFormKey: PreferenceKey {
    static let defaultValue: GamePauseSpot? = nil
    static func reduce(value: inout GamePauseSpot?, nextValue: () -> GamePauseSpot?) { value = nextValue() ?? value }
}

/// El escenario de la pausa: lee la pantalla, decide la forma (`PlanDePausa.forma`) y deja tocar el juego para seguir.
/// Acostado y con la foto congelada (los juegos de dentro), el juego se ve grande en lo que deja la barra, con aire.
struct GamePauseStage<Panel: View>: View {
    /// El cuadro donde se quedó el juego; sin él (el de muestra y la de regreso), se ve lo que hay atrás.
    var frozen: Image?
    var accent: Color = DS.brandMoon
    let resume: () -> Void
    let panel: Panel
    @Environment(\.verticalSizeClass) private var vertical

    init(frozen: Image? = nil, accent: Color = DS.brandMoon, resume: @escaping () -> Void, @ViewBuilder panel: () -> Panel) {
        self.frozen = frozen; self.accent = accent; self.resume = resume; self.panel = panel()
    }

    /// La isla queda del lado de arriba del aparato: con la pantalla girada a la izquierda, a la derecha.
    private var islandRight: Bool { AppWindows.scene?.effectiveGeometry.interfaceOrientation == .landscapeLeft }

    var body: some View {
        GeometryReader { box in
            let form = PlanDePausa.forma(altoCompacto: vertical == .compact && box.size.width > box.size.height, islaALaDerecha: islandRight)
            let side = CGFloat(PlanDePausa.anchoDeLado(pantalla: box.size.width))
            ZStack {
                // Tocar el juego sigue (antes lo tapaba un velo; ahora se ve tal cual).
                Color.clear.contentShape(Rectangle()).onTapGesture(perform: resume).accessibilityHidden(true)
                if case .lado(let left) = form, let frozen { game(frozen, barLeft: left, side: side) }
                panel
            }
            .environment(\.gamePauseLayout, GamePauseLayout(form: form, sideWidth: side, tight: box.size.height <= DS.Games.pauseShort))
            .environment(\.gamePauseAccent, accent)
        }
        .environment(\.colorScheme, .dark)
    }

    /// Acostado: el juego congelado, grande, en lo que deja la barra, con aire hasta ella (no pegado).
    private func game(_ frozen: Image, barLeft: Bool, side: CGFloat) -> some View {
        HStack(spacing: 0) {
            if barLeft { Color.clear.frame(width: side + DS.Space.s2) }
            ZStack {
                DS.video
                frozen.resizable().scaledToFit().padding(DS.Games.pauseAir).accessibilityLabel(Text("El juego, en pausa"))
            }
            .contentShape(Rectangle())
            .onTapGesture(perform: resume)
            if !barLeft { Color.clear.frame(width: side + DS.Space.s2) }
        }
        .background(DS.video)
        .ignoresSafeArea()
    }
}

/// El vidrio de la pausa: oscuro siempre (el claro no se leía sobre un juego claro) y con el color del juego desde la orilla
/// que da al juego.
private struct GamePauseGlass: ViewModifier {
    let from: UnitPoint
    @Environment(\.gamePauseAccent) private var accent

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: DS.Games.pauseRadius, style: .continuous)
        content
            .background {
                ZStack {
                    // El turquesa de la marca siempre (un arte gris no deja la pausa sin color) y encima el color del juego.
                    RadialGradient(colors: [DS.brandMoon.opacity(DS.Games.pauseGlow), DS.brandMoon.opacity(DS.Games.pauseGlowEnd)],
                                   center: from, startRadius: 0, endRadius: DS.Games.pauseWidth * 0.8)
                    LinearGradient(colors: [accent.opacity(DS.Games.pauseGlow), accent.opacity(DS.Games.pauseGlowEnd)], startPoint: from, endPoint: .center)
                }
                .clipShape(shape)
                .allowsHitTesting(false).accessibilityHidden(true)
            }
            .glassEffect(.regular.tint(DS.scrimStrong), in: shape)
    }
}

extension View {
    /// El vidrio de una pieza de la pausa (la franja, la barra), con el color del juego desde `from`.
    func gamePauseGlass(from: UnitPoint) -> some View { modifier(GamePauseGlass(from: from)) }
}

/// PX-B: la pausa aparece con un fundido (ya no sube una tarjeta: el juego se queda donde está); la barra de abajo sube un
/// poco. Con «Reducir movimiento», solo el fundido.
private struct GamePauseTransition: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    func body(content: Content) -> some View {
        content.transition(reduceMotion ? .opacity : .opacity.combined(with: .offset(y: DS.Space.s4)))
    }
}

extension View {
    /// Cómo entra y sale la pausa de un juego (`GamePauseStage`).
    func gamePauseTransition() -> some View { modifier(GamePauseTransition()) }
}
